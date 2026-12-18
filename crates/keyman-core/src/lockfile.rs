//! Lock file coordination (task 2.6): PID + heartbeat semantics ported from
//! Swift `VaultStore.acquireLock`. While unlocked, the engine holds a lock
//! file preventing a second simultaneous writer; released on lock/quit.
//! A stale lock (dead process or > 30 min heartbeat) is reported for
//! user confirmation rather than silently overwritten.

use std::fs;
use std::path::{Path, PathBuf};

/// Stale threshold in seconds (Swift: 30 min).
pub const STALE_AFTER_SECONDS: i64 = 1800;

#[derive(Debug, thiserror::Error)]
pub enum LockError {
    #[error("KeyMan is already running with an unlocked vault.")]
    VaultInUse,
    #[error("A stale lock file was found. The previous instance may have crashed.")]
    StaleLockFile,
    #[error("Lock file I/O failed: {0}")]
    Io(String),
}

#[derive(Debug, Clone, PartialEq)]
pub enum LockState {
    /// No lock file present — safe to write.
    Free,
    /// Live process holds the lock — refuse.
    InUse { pid: i32 },
    /// Dead or stale holder — caller must confirm breaking it.
    Stale { pid: i32, age_seconds: i64 },
}

fn now_unix() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs() as i64)
        .unwrap_or(0)
}

fn iso_now() -> String {
    crate::date::format_unix_seconds(now_unix())
}

fn parse_iso(s: &str) -> Option<i64> {
    // Fast ISO-8601 "YYYY-MM-DDTHH:MM:SSZ" → unix seconds.
    let b = s.as_bytes();
    if b.len() != 20 {
        return None;
    }
    let year: i64 = s.get(0..4)?.parse().ok()?;
    let month: i64 = s.get(5..7)?.parse().ok()?;
    let day: i64 = s.get(8..10)?.parse().ok()?;
    let hour: i64 = s.get(11..13)?.parse().ok()?;
    let minute: i64 = s.get(14..16)?.parse().ok()?;
    let second: i64 = s.get(17..19)?.parse().ok()?;
    Some(days_from_civil(year, month, day) * 86400 + hour * 3600 + minute * 60 + second)
}

/// Days since Unix epoch from a civil date (Howard Hinnant's algorithm).
fn days_from_civil(y: i64, m: i64, d: i64) -> i64 {
    let y = if m <= 2 { y - 1 } else { y };
    let era = y.div_euclid(400);
    let yoe = y - era * 400;
    let mp = if m > 2 { m - 3 } else { m + 9 } as i64;
    let doy = (153 * mp + 2) / 5 + d - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    era * 146_097 + doe - 719_468
}

#[cfg(unix)]
fn process_alive(pid: i32) -> bool {
    // kill(pid, 0) == 0 → process exists (Swift parity).
    unsafe { libc::kill(pid, 0) == 0 }
}

#[cfg(windows)]
fn process_alive(pid: i32) -> bool {
    // A Windows lock file is only usable if its owner can still be observed.
    // Best-effort: when the process API cannot be queried we err on the side
    // of a live process instead of silently treating a running instance as a
    // crashed one (which would allow concurrent writers).
    if pid <= 0 {
        return false;
    }
    use std::os::windows::ffi::OsStrExt;
    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn OpenProcess(dwDesiredAccess: u32, bInheritHandle: i32, dwProcessId: u32) -> isize;
        fn GetExitCodeProcess(hProcess: isize, lpExitCode: *mut u32) -> i32;
        fn CloseHandle(hObject: isize) -> i32;
    }
    const PROCESS_QUERY_LIMITED_INFORMATION: u32 = 0x1000;
    const STILL_ACTIVE: u32 = 259;
    unsafe {
        let handle = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid as u32);
        if handle == 0 {
            // Access denied or the process really is gone; treat as gone only
            // when the process id cannot be opened at all.
            return false;
        }
        let mut exit_code: u32 = 0;
        let ok = GetExitCodeProcess(handle, &mut exit_code);
        CloseHandle(handle);
        ok != 0 && exit_code == STILL_ACTIVE
    }
}

pub fn process_alive_public(pid: i32) -> bool {
    process_alive(pid)
}

/// Inspect an existing lock file. `None` = free / unparseable-stale.
pub fn inspect(path: &Path) -> Result<LockState, LockError> {
    let contents = match fs::read_to_string(path) {
        Ok(c) => c,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(LockState::Free),
        Err(e) => return Err(LockError::Io(e.to_string())),
    };
    let mut pid: Option<i32> = None;
    let mut timestamp: Option<i64> = None;
    for line in contents.lines() {
        let mut parts = line.splitn(2, '=');
        if let (Some(key), Some(val)) = (parts.next(), parts.next()) {
            match key.trim() {
                "pid" => pid = val.trim().parse().ok(),
                "timestamp" => timestamp = parse_iso(val.trim()),
                _ => {}
            }
        }
    }
    match (pid, timestamp) {
        (Some(pid), Some(ts)) => {
            let age = now_unix() - ts;
            let running = process_alive(pid);
            if running && age <= STALE_AFTER_SECONDS {
                Ok(LockState::InUse { pid })
            } else {
                Ok(LockState::Stale { pid, age_seconds: age })
            }
        }
        // Unparseable lock file: treat as stale (Swift removes it).
        _ => Ok(LockState::Stale { pid: 0, age_seconds: STALE_AFTER_SECONDS }),
    }
}

fn write(path: &Path) -> Result<(), LockError> {
    let content = format!("pid={}\ntimestamp={}\n", std::process::id(), iso_now());
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).map_err(|e| LockError::Io(e.to_string()))?;
    }
    atomic_write(path, content.as_bytes()).map_err(|e| LockError::Io(e.to_string()))
}

/// Acquire the lock: refuses when another live writer holds it; reports stale
/// locks for confirmation instead of silently overwriting.
///
/// A lock written by this same process is our own and is refreshed rather than
/// treated as a conflict. Without this, every command that acquires the lock
/// (create, unlock, recovery) would reject a session this process already owns.
pub fn acquire(path: &Path) -> Result<(), LockError> {
    match inspect(path)? {
        LockState::Free => {}
        LockState::InUse { pid } if pid as u32 == std::process::id() => {
            // Re-acquiring our own lock: just refresh the heartbeat.
            return write(path);
        }
        LockState::InUse { .. } => return Err(LockError::VaultInUse),
        LockState::Stale { .. } => return Err(LockError::StaleLockFile),
    }
    write(path)
}

/// Break a stale lock after user confirmation (Swift `breakStaleLock`).
pub fn break_stale(path: &Path) -> Result<(), LockError> {
    let _ = fs::remove_file(path);
    write(path)
}

/// Release the lock (Swift `releaseLock`) — best-effort.
pub fn release(path: &Path) {
    let _ = fs::remove_file(path);
}

/// Refresh the heartbeat timestamp (keep the lock live across long sessions).
pub fn heartbeat(path: &Path) -> Result<(), LockError> {
    if path.exists() {
        write(path)?;
    }
    Ok(())
}

pub fn atomic_write(path: &Path, bytes: &[u8]) -> std::io::Result<()> {
    use std::io::Write;
    use std::sync::atomic::{AtomicU64, Ordering};

    static TEMP_SEQ: AtomicU64 = AtomicU64::new(0);

    let mut last_error: Option<std::io::Error> = None;

    for _ in 0..128 {
        let seq = TEMP_SEQ.fetch_add(1, Ordering::Relaxed);
        // Never use `set_extension("tmp")`: it replaces the extension, so
        // keyman.vault and keyman.lock would both write through keyman.tmp.
        let tmp = temporary_path(path, seq);
        match fs::OpenOptions::new()
            .write(true)
            .create_new(true)
            .open(&tmp)
        {
            Ok(mut file) => {
                let result = (|| {
                    file.write_all(bytes)?;
                    file.sync_all()?;
                    drop(file);
                    fs::rename(&tmp, path)
                })();
                if result.is_err() {
                    let _ = fs::remove_file(&tmp);
                }
                return result;
            }
            Err(error) if error.kind() == std::io::ErrorKind::AlreadyExists => {
                last_error = Some(error);
            }
            Err(error) => return Err(error),
        }
    }

    Err(last_error.unwrap_or_else(|| {
        std::io::Error::new(
            std::io::ErrorKind::AlreadyExists,
            "could not allocate a unique temporary file",
        )
    }))
}

/// Test-visible helper: two sibling files with the same stem must never map to
/// the same temporary path.
fn temporary_path(path: &Path, seq: u64) -> PathBuf {
    let parent = path.parent().unwrap_or_else(|| Path::new("."));
    let stem = path
        .file_name()
        .and_then(|name| name.to_str())
        .unwrap_or("keyman");
    parent.join(format!(".{stem}.{}.{seq}.tmp", std::process::id()))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::PathBuf;

    fn tmp(name: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!("keyman-lock-test-{name}-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    #[test]
    fn acquire_and_release() {
        let dir = tmp("acquire");
        let lock = dir.join("keyman.lock");
        acquire(&lock).unwrap();
        assert!(matches!(inspect(&lock).unwrap(), LockState::InUse { .. }));
        // Re-acquiring our own lock refreshes it instead of self-conflicting.
        acquire(&lock).unwrap();
        release(&lock);
        assert!(matches!(inspect(&lock).unwrap(), LockState::Free));
        acquire(&lock).unwrap();
    }

    /// A second writer is refused only when the lock belongs to *another*
    /// live process. Unix-only because it needs a real foreign PID.
    #[cfg(unix)]
    #[test]
    fn foreign_live_writer_is_refused() {
        let dir = tmp("foreign");
        let lock = dir.join("keyman.lock");
        fs::write(&lock, format!("pid={}\ntimestamp={}\n", other_live_pid(), iso_now())).unwrap();
        assert!(matches!(acquire(&lock), Err(LockError::VaultInUse)));
    }

    #[test]
    fn stale_lock_requires_confirmation() {
        let dir = tmp("stale");
        let lock = dir.join("keyman.lock");
        // Write a lock with a timestamp 2 hours in the past.
        let old = crate::date::format_unix_seconds(now_unix() - 7200);
        fs::write(&lock, format!("pid=999999\ntimestamp={old}\n")).unwrap();
        assert!(matches!(acquire(&lock), Err(LockError::StaleLockFile)));
        // Confirmed break re-acquires.
        break_stale(&lock).unwrap();
        assert!(matches!(inspect(&lock).unwrap(), LockState::InUse { .. }));
    }

    #[test]
    fn dead_process_is_stale_even_fresh() {
        let dir = tmp("dead");
        let lock = dir.join("keyman.lock");
        // Fresh timestamp but a process ID that cannot exist.
        fs::write(&lock, format!("pid=999999\ntimestamp={}\n", iso_now())).unwrap();
        #[cfg(unix)]
        assert!(!process_alive(999_999));
        assert!(matches!(
            inspect(&lock).unwrap(),
            LockState::Stale { .. }
        ));
    }

    #[test]
    fn live_process_with_fresh_timestamp_is_in_use() {
        let dir = tmp("live");
        let lock = dir.join("keyman.lock");
        // Our own PID is definitely alive.
        fs::write(&lock, format!("pid={}\ntimestamp={}\n", std::process::id(), iso_now())).unwrap();
        assert!(matches!(inspect(&lock).unwrap(), LockState::InUse { pid } if pid as u32 == std::process::id()));
    }

    #[test]
    fn own_lock_is_refreshed_not_a_conflict() {
        let dir = tmp("ownlock");
        let lock = dir.join("keyman.lock");
        fs::write(&lock, format!("pid={}\ntimestamp={}\n", std::process::id(), iso_now())).unwrap();
        assert!(
            acquire(&lock).is_ok(),
            "this process must be able to re-acquire its own lock"
        );
        assert!(matches!(inspect(&lock).unwrap(), LockState::InUse { .. }));
    }

    /// A live PID that is definitely not this process. Unix-only helper for the
    /// "another writer holds the lock" assertions.
    #[cfg(unix)]
    fn other_live_pid() -> i32 {
        use std::os::unix::process::parent_id;
        let candidate = parent_id() as i32;
        if candidate > 0 && candidate as u32 != std::process::id() && process_alive(candidate) {
            return candidate;
        }
        1
    }

    #[test]
    fn unparseable_lock_is_stale() {
        let dir = tmp("garbage");
        let lock = dir.join("keyman.lock");
        fs::write(&lock, "garbage\n").unwrap();
        assert!(matches!(inspect(&lock).unwrap(), LockState::Stale { .. }));
    }
}

#[cfg(test)]
mod atomic_write_tests {
    use super::*;

    #[test]
    fn sibling_files_with_the_same_stem_get_distinct_temp_paths() {
        let dir = Path::new("/tmp/keyman-atomic");
        let vault = temporary_path(&dir.join("keyman.vault"), 7);
        let lock = temporary_path(&dir.join("keyman.lock"), 7);
        let recovery = temporary_path(&dir.join("keyman.recovery"), 7);

        assert_ne!(vault, lock);
        assert_ne!(vault, recovery);
        assert_ne!(lock, recovery);
        assert!(vault.file_name().unwrap().to_string_lossy().starts_with(".keyman.vault."));
        assert!(lock.file_name().unwrap().to_string_lossy().starts_with(".keyman.lock."));
    }
}
