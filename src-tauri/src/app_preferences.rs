//! Non-secret desktop preferences, persisted independently of the encrypted vault.
//!
//! Missing files select the platform default without creating a file. Malformed
//! or unsupported files return an error and are never silently replaced.
//! Writes use a temporary file in the destination directory followed by an
//! atomic replacement, so readers see either the old or new complete JSON.

use serde::{Deserialize, Serialize};
use std::fs;
use std::fs::OpenOptions;
use std::io::{self, Write};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};
use thiserror::Error;

pub const APP_PREFERENCES_VERSION: u32 = 1;
pub const APP_PREFERENCES_FILE: &str = "app-preferences.json";

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct AppPreferences {
    pub version: u32,
    pub global_shortcut: String,
}

impl AppPreferences {
    pub fn new(global_shortcut: impl Into<String>) -> Self {
        Self {
            version: APP_PREFERENCES_VERSION,
            global_shortcut: global_shortcut.into(),
        }
    }

    pub fn load(path: &Path, default_shortcut: &str) -> Result<Self, PreferenceError> {
        match fs::read_to_string(path) {
            Ok(json) => {
                let preferences: Self =
                    serde_json::from_str(&json).map_err(|source| PreferenceError::Malformed {
                        path: path.to_path_buf(),
                        source,
                    })?;
                if preferences.version != APP_PREFERENCES_VERSION {
                    return Err(PreferenceError::UnsupportedVersion {
                        path: path.to_path_buf(),
                        version: preferences.version,
                    });
                }
                Ok(preferences)
            }
            Err(error) if error.kind() == io::ErrorKind::NotFound => {
                Ok(Self::new(default_shortcut))
            }
            Err(source) => Err(PreferenceError::Read {
                path: path.to_path_buf(),
                source,
            }),
        }
    }

    pub fn save(&self, path: &Path) -> Result<(), PreferenceError> {
        let parent = path.parent().unwrap_or_else(|| Path::new("."));
        fs::create_dir_all(parent).map_err(|source| PreferenceError::Write {
            path: parent.to_path_buf(),
            source,
        })?;

        let json =
            serde_json::to_vec_pretty(self).map_err(|source| PreferenceError::Serialize {
                path: path.to_path_buf(),
                source,
            })?;
        atomic_write(path, parent, &json).map_err(|source| PreferenceError::Write {
            path: path.to_path_buf(),
            source,
        })
    }
}

static NEXT_TEMPORARY_FILE: AtomicU64 = AtomicU64::new(0);

struct RemoveOnDrop(PathBuf);

impl Drop for RemoveOnDrop {
    fn drop(&mut self) {
        let _ = fs::remove_file(&self.0);
    }
}

#[cfg(not(windows))]
fn replace_temporary_file(temporary: &Path, destination: &Path) -> io::Result<()> {
    fs::rename(temporary, destination)
}

#[cfg(windows)]
fn replace_temporary_file(temporary: &Path, destination: &Path) -> io::Result<()> {
    use std::os::windows::ffi::OsStrExt;

    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn MoveFileExW(existing: *const u16, replacement: *const u16, flags: u32) -> i32;
    }
    const MOVEFILE_REPLACE_EXISTING: u32 = 0x1;
    const MOVEFILE_WRITE_THROUGH: u32 = 0x8;

    let temporary: Vec<u16> = temporary
        .as_os_str()
        .encode_wide()
        .chain(std::iter::once(0))
        .collect();
    let destination: Vec<u16> = destination
        .as_os_str()
        .encode_wide()
        .chain(std::iter::once(0))
        .collect();
    // SAFETY: both UTF-16 buffers are NUL-terminated and live for the call;
    // Windows copies their contents before returning.
    let replaced = unsafe {
        MoveFileExW(
            temporary.as_ptr(),
            destination.as_ptr(),
            MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH,
        )
    };
    if replaced == 0 {
        Err(io::Error::last_os_error())
    } else {
        Ok(())
    }
}

fn atomic_write(path: &Path, parent: &Path, contents: &[u8]) -> io::Result<()> {
    let (temporary_path, mut temporary_file) = (0..128)
        .find_map(|_| {
            let suffix = NEXT_TEMPORARY_FILE.fetch_add(1, Ordering::Relaxed);
            let candidate = parent.join(format!(
                ".app-preferences.{}.{suffix}.tmp",
                std::process::id()
            ));
            match OpenOptions::new()
                .write(true)
                .create_new(true)
                .open(&candidate)
            {
                Ok(file) => Some(Ok((candidate, file))),
                Err(error) if error.kind() == io::ErrorKind::AlreadyExists => None,
                Err(error) => Some(Err(error)),
            }
        })
        .unwrap_or_else(|| {
            Err(io::Error::new(
                io::ErrorKind::AlreadyExists,
                "Could not allocate a unique temporary preference file.",
            ))
        })?;
    // path is used in the final replacement below, keeping temporary and final
    // files in one directory so replacement cannot cross filesystems.
    let cleanup = RemoveOnDrop(temporary_path.clone());
    temporary_file.write_all(contents)?;
    temporary_file.sync_all()?;
    drop(temporary_file);
    replace_temporary_file(&temporary_path, path)?;
    std::mem::forget(cleanup);
    Ok(())
}

#[derive(Debug, Error)]
pub enum PreferenceError {
    #[error("Could not read app preferences at {}: {source}", path.display())]
    Read {
        path: PathBuf,
        #[source]
        source: io::Error,
    },
    #[error("App preferences at {} are malformed: {source}", path.display())]
    Malformed {
        path: PathBuf,
        #[source]
        source: serde_json::Error,
    },
    #[error("App preferences at {} use unsupported version {version}", path.display())]
    UnsupportedVersion { path: PathBuf, version: u32 },
    #[error("Could not serialize app preferences for {}: {source}", path.display())]
    Serialize {
        path: PathBuf,
        #[source]
        source: serde_json::Error,
    },
    #[error("Could not write app preferences at {}: {source}", path.display())]
    Write {
        path: PathBuf,
        #[source]
        source: io::Error,
    },
}

#[cfg(test)]
mod tests {
    use super::*;

    struct TestDirectory(PathBuf);

    impl TestDirectory {
        fn new() -> Self {
            let directory = (0..128)
                .find_map(|_| {
                    let suffix = NEXT_TEMPORARY_FILE.fetch_add(1, Ordering::Relaxed);
                    let path = std::env::temp_dir()
                        .join(format!("keyman-prefs-test-{}-{suffix}", std::process::id()));
                    match fs::create_dir(&path) {
                        Ok(()) => Some(Ok(path)),
                        Err(error) if error.kind() == io::ErrorKind::AlreadyExists => None,
                        Err(error) => Some(Err(error)),
                    }
                })
                .unwrap_or_else(|| {
                    Err(io::Error::new(
                        io::ErrorKind::AlreadyExists,
                        "Could not allocate test directory.",
                    ))
                })
                .unwrap();
            Self(directory)
        }

        fn path(&self) -> &Path {
            &self.0
        }
    }

    impl Drop for TestDirectory {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    fn path(directory: &TestDirectory) -> PathBuf {
        directory.path().join(APP_PREFERENCES_FILE)
    }

    #[test]
    fn missing_file_uses_default_without_creating_a_file() {
        let directory = TestDirectory::new();
        let path = path(&directory);

        let loaded = AppPreferences::load(&path, "Ctrl+Shift+K").unwrap();

        assert_eq!(loaded, AppPreferences::new("Ctrl+Shift+K"));
        assert!(!path.exists());
    }

    #[test]
    fn valid_preferences_round_trip_atomically() {
        let directory = TestDirectory::new();
        let path = path(&directory);
        let preferences = AppPreferences::new("CmdOrCtrl+Q");

        preferences.save(&path).unwrap();

        assert_eq!(
            AppPreferences::load(&path, "Ctrl+Shift+K").unwrap(),
            preferences
        );
        assert_eq!(path.file_name().unwrap(), APP_PREFERENCES_FILE);
        assert_eq!(directory.path().read_dir().unwrap().count(), 1);
    }

    #[test]
    fn malformed_preferences_are_reported_and_preserved() {
        let directory = TestDirectory::new();
        let path = path(&directory);
        fs::write(&path, "{not-json").unwrap();

        let error = AppPreferences::load(&path, "Ctrl+Shift+K").unwrap_err();

        assert!(matches!(error, PreferenceError::Malformed { .. }));
        assert_eq!(fs::read_to_string(path).unwrap(), "{not-json");
    }

    #[test]
    fn unsupported_version_is_not_silently_migrated() {
        let directory = TestDirectory::new();
        let path = path(&directory);
        fs::write(&path, r#"{"version":99,"globalShortcut":"Ctrl+Q"}"#).unwrap();

        let error = AppPreferences::load(&path, "Ctrl+Shift+K").unwrap_err();

        assert!(matches!(
            error,
            PreferenceError::UnsupportedVersion { version: 99, .. }
        ));
    }

    #[test]
    fn write_failure_leaves_existing_preferences_unchanged() {
        let directory = TestDirectory::new();
        let path = path(&directory);
        let original = AppPreferences::new("Ctrl+Shift+K");
        original.save(&path).unwrap();

        let blocked_parent = directory.path().join("not-a-directory");
        fs::write(&blocked_parent, "file").unwrap();
        let blocked_path = blocked_parent.join(APP_PREFERENCES_FILE);
        AppPreferences::new("Ctrl+Q")
            .save(&blocked_path)
            .unwrap_err();

        assert_eq!(AppPreferences::load(&path, "").unwrap(), original);
        assert_eq!(fs::read(&blocked_parent).unwrap(), b"file");
    }

    #[test]
    fn persisted_schema_contains_only_version_and_non_secret_shortcut() {
        let json = serde_json::to_value(AppPreferences::new("Ctrl+Shift+K")).unwrap();

        assert_eq!(
            json,
            serde_json::json!({"version": 1, "globalShortcut": "Ctrl+Shift+K"})
        );
        assert_eq!(json.as_object().unwrap().len(), 2);
    }
}
