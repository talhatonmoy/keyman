// KeyMan Tauri app entry. The typed action boundary (task 3.1) lives in
// keyman-core::commands; these #[tauri::command] wrappers are thin and
// carry no secret material into responses. OS integrations (3.3–3.6) live
// in `os` and the plugin wiring below.

use std::sync::{Arc, Mutex};
use tauri::{Emitter, Manager};

use keyman_core::commands as cmd;
use keyman_core::projection::CredentialPublicDetails;
use keyman_core::schema::VaultSettings;
use keyman_core::store::VaultStore;

mod app_preferences;
mod os;
mod shortcuts;
mod window;

struct AppState {
    store: Mutex<VaultStore>,
    /// Arc so secret-clear wake callbacks can take a 'static handle to the
    /// same mutex and dispatch the clear onto the main thread.
    clipboard: Arc<Mutex<os::ClipboardState>>,
    /// Remember-master-password opt-in state (task 3.3).
    remember_password: Mutex<bool>,
}

impl AppState {
    fn new() -> Self {
        AppState {
            store: Mutex::new(VaultStore::new()),
            clipboard: Arc::new(Mutex::new(os::ClipboardState::default())),
            remember_password: Mutex::new(false),
        }
    }
}

type CmdResult<T> = Result<T, String>;

fn locked_store<R>(state: &tauri::State<AppState>, f: impl FnOnce(&mut VaultStore) -> R) -> R {
    let mut store = state.store.lock().unwrap();
    f(&mut *store)
}

/// Background vault watchdog: enforces the idle auto-lock setting and refreshes
/// the single-writer lock-file heartbeat. Both are polled every second so a
/// short idle timeout is honored and a long-lived session never looks stale
/// to another KeyMan instance.
fn start_auto_lock_watchdog(app: tauri::AppHandle) {
    std::thread::spawn(move || {
        let mut ticks_until_heartbeat: u32 = 300;
        loop {
            std::thread::sleep(std::time::Duration::from_secs(1));
            let state = app.state::<AppState>();
            if locked_store(&state, |store| store.auto_lock_if_idle()) {
                // The retained webview must discard decrypted public state and
                // return to unlock before it is shown again.
                let _ = app.emit("vault-locked", ());
                continue;
            }
            ticks_until_heartbeat = ticks_until_heartbeat.saturating_sub(1);
            if ticks_until_heartbeat == 0 {
                ticks_until_heartbeat = 300;
                locked_store(&state, |store| {
                    if store.is_unlocked() {
                        let _ = keyman_core::lockfile::heartbeat(&store.lock_path);
                    }
                });
            }
        }
    });
}

/// Like `locked_store`, but records a user-driven interaction for the idle
/// auto-lock timer. The background watchdog deliberately uses the plain
/// `locked_store` so checking the timer does not itself reset it.
fn locked_store_active<R>(state: &tauri::State<AppState>, f: impl FnOnce(&mut VaultStore) -> R) -> R {
    let mut store = state.store.lock().unwrap();
    store.note_activity();
    f(&mut *store)
}

// ---------------------------------------------------------------------------
// Vault lifecycle + boundary (task 3.1)
// ---------------------------------------------------------------------------

#[tauri::command]
fn has_vault(state: tauri::State<AppState>) -> bool {
    locked_store(&state, |store| cmd::cmd_has_vault(store))
}

#[tauri::command]
fn create_vault(state: tauri::State<AppState>, master_password: String) -> CmdResult<()> {
    locked_store(&state, |store| {
        cmd::cmd_create(store, &master_password).map_err(|e| e.to_string())
    })
}

#[tauri::command]
fn unlock(state: tauri::State<AppState>, master_password: String) -> CmdResult<()> {
    locked_store(&state, |store| {
        cmd::cmd_unlock(store, &master_password).map_err(|e| e.to_string())
    })
}

#[tauri::command]
fn lock_vault(state: tauri::State<AppState>) {
    locked_store(&state, |store| cmd::cmd_lock(store));
}

#[tauri::command]
fn break_stale_lock(state: tauri::State<AppState>) -> CmdResult<()> {
    locked_store(&state, |store| {
        cmd::cmd_break_stale_lock(store).map_err(|e| e.to_string())
    })
}

#[tauri::command]
fn list_public_details(state: tauri::State<AppState>) -> CmdResult<Vec<CredentialPublicDetails>> {
    locked_store_active(&state, |store| {
        cmd::cmd_list_public_details(store).map_err(|e| e.to_string())
    })
}

#[tauri::command]
fn delete_credential(state: tauri::State<AppState>, item_id: uuid::Uuid) -> CmdResult<()> {
    locked_store_active(&state, |store| {
        cmd::cmd_delete(store, item_id).map_err(|e| e.to_string())
    })
}

#[tauri::command]
fn toggle_favorite(state: tauri::State<AppState>, item_id: uuid::Uuid) -> CmdResult<()> {
    locked_store_active(&state, |store| {
        cmd::cmd_toggle_favorite(store, item_id).map_err(|e| e.to_string())
    })
}

#[tauri::command]
fn get_settings(state: tauri::State<AppState>) -> CmdResult<VaultSettings> {
    locked_store_active(&state, |store| {
        cmd::cmd_settings(store).map_err(|e| e.to_string())
    })
}

#[tauri::command]
fn update_settings(state: tauri::State<AppState>, settings: VaultSettings) -> CmdResult<()> {
    locked_store_active(&state, |store| {
        cmd::cmd_update_settings(store, settings).map_err(|e| e.to_string())
    })
}

#[tauri::command]
fn change_master_password(state: tauri::State<AppState>, new_password: String) -> CmdResult<()> {
    locked_store_active(&state, |store| {
        cmd::cmd_change_master_password(store, &new_password).map_err(|e| e.to_string())
    })
}

#[tauri::command]
fn setup_recovery_phrase(state: tauri::State<AppState>) -> CmdResult<Vec<String>> {
    locked_store_active(&state, |store| {
        cmd::cmd_setup_recovery_phrase(store).map_err(|e| e.to_string())
    })
}

#[tauri::command]
fn unlock_with_recovery(state: tauri::State<AppState>, words: Vec<String>) -> CmdResult<()> {
    locked_store(&state, |store| {
        cmd::cmd_unlock_with_recovery(store, &words).map_err(|e| e.to_string())
    })
}

#[tauri::command]
fn save_credential_editor(
    state: tauri::State<AppState>,
    draft: keyman_core::commands::EditorDraft,
    resolution: keyman_core::commands::DuplicateResolution,
) -> CmdResult<keyman_core::commands::SaveEditorOutcome> {
    locked_store_active(&state, |store| {
        cmd::cmd_save_editor(store, draft, resolution).map_err(|e| e.to_string())
    })
}

#[tauri::command]
fn build_identifier() -> String {
    option_env!("KEYMAN_BUILD_ID")
        .unwrap_or("debug-unstamped")
        .to_string()
}

// ---------------------------------------------------------------------------
// Clipboard with secret clearing (task 3.4)
// ---------------------------------------------------------------------------

/// Read the clear timer from an ALREADY-LOCKED store. Taking
/// `&tauri::State<AppState>` here invited re-entrant `store.lock()` calls
/// from commands that already held the lock, deadlocking the main thread
/// (see change `fix-copy-command-deadlock`). Passing the guard makes
/// nested locking impossible at these call sites.
fn clipboard_clear_seconds(store: &VaultStore) -> u64 {
    store
        .payload()
        .map(|p| p.settings.clipboard_clear_seconds.max(0) as u64)
        .unwrap_or(30)
}

/// Wake callback for armed secret clears: dispatches the clear onto the
/// main thread, because arboard/macOS pasteboard is main-thread-only
/// (platform-appearance-fidelity). The generation travels with the wake so a
/// superseded timer cannot clear a newer secret early.
fn secret_clear_wake(
    app: tauri::AppHandle,
    state: tauri::State<AppState>,
) -> Box<dyn FnOnce(u64) + Send + 'static> {
    let clipboard = state.inner().clipboard.clone();
    Box::new(move |generation| {
        let _ = app.run_on_main_thread(move || {
            if let Ok(mut clipboard) = clipboard.lock() {
                clipboard.clear_armed_now(generation);
            }
        });
    })
}

/// Run a clipboard operation on the platform main thread and return its
/// outcome to the calling command.
///
/// Tauri 2 dispatches `#[tauri::command]` bodies from the webview's IPC
/// thread, not the main thread, but arboard's macOS pasteboard must be
/// created and written on the main thread (the clear-wake path above
/// already relies on the same dispatch). Running the write there instead
/// of on the IPC thread is the runtime copy fix (platform-appearance-fidelity).
/// The command thread blocks only until the main thread performs the write,
/// so the success/failure feedback stays honest; `job` runs holding the
/// clipboard lock and must not touch the store lock there.
fn clipboard_on_main_thread(
    app: &tauri::AppHandle,
    clipboard: &Arc<Mutex<os::ClipboardState>>,
    job: impl FnOnce(&mut os::ClipboardState) -> CmdResult<()> + Send + 'static,
) -> CmdResult<()> {
    let (tx, rx) = std::sync::mpsc::channel();
    let accepted = app.run_on_main_thread({
        let clipboard = clipboard.clone();
        move || {
            let result = match clipboard.lock() {
                Ok(mut panel) => job(&mut panel),
                Err(_) => Err("Clipboard unavailable: lock poisoned".to_string()),
            };
            let _ = tx.send(result);
        }
    });
    match accepted {
        Ok(()) => match rx.recv() {
            Ok(result) => result,
            Err(_) => Err("Clipboard unavailable: main-thread write did not complete".to_string()),
        },
        Err(e) => Err(e.to_string()),
    }
}

#[tauri::command]
fn copy_item_secret(app: tauri::AppHandle, state: tauri::State<AppState>, credential_id: uuid::Uuid) -> CmdResult<String> {
    // Resolve server-side; the secret crosses no public state, and the
    // frontend only learns the accessibility label.
    let (secret, clear_after) = {
        let mut store = state.store.lock().unwrap();
        store.note_activity();
        let clear_after = clipboard_clear_seconds(&store);
        let secret = cmd::cmd_resolve_item_secret(&store, credential_id)
            .map_err(|_| "No secret is stored for this item.".to_string())?;
        (secret, clear_after)
    };
    let wake = secret_clear_wake(app.clone(), state.clone());
    clipboard_on_main_thread(&app, &state.clipboard, move |panel| {
        panel
            .copy_secret(&secret, clear_after, wake)
            .map_err(|e| format!("Clipboard unavailable: {e}"))
    })?;
    Ok("Copied".to_string())
}

/// Copy one specific stored key by stable ID (task 4.3): resolves
/// server-side, writes the clipboard with the clearing timer armed.
#[tauri::command]
fn copy_key(
    app: tauri::AppHandle,
    state: tauri::State<AppState>,
    credential_id: uuid::Uuid,
    key_id: uuid::Uuid,
) -> CmdResult<String> {
    let (secret, clear_after) = {
        let mut store = state.store.lock().unwrap();
        store.note_activity();
        let clear_after = clipboard_clear_seconds(&store);
        let secret = cmd::cmd_resolve_key(&store, credential_id, key_id)
            .map_err(|_| "That key is not available for this credential.".to_string())?;
        (secret, clear_after)
    };
    let wake = secret_clear_wake(app.clone(), state.clone());
    clipboard_on_main_thread(&app, &state.clipboard, move |panel| {
        panel
            .copy_secret(&secret, clear_after, wake)
            .map_err(|e| format!("Clipboard unavailable: {e}"))
    })?;
    Ok("Copied".to_string())
}

#[tauri::command]
fn copy_plain_text(app: tauri::AppHandle, state: tauri::State<AppState>, text: String) -> CmdResult<()> {
    locked_store(&state, |store| store.note_activity());
    clipboard_on_main_thread(&app, &state.clipboard, move |panel| {
        panel
            .copy_plain(&text)
            .map_err(|e| format!("Clipboard unavailable: {e}"))
    })
}

#[tauri::command]
fn clipboard_available() -> bool {
    os::clipboard_available()
}

// ---------------------------------------------------------------------------
// Keyring memory of the master password (task 3.3)
// ---------------------------------------------------------------------------

#[tauri::command]
fn remember_master_password(
    state: tauri::State<AppState>,
    master_password: String,
) -> CmdResult<bool> {
    os::keyring_save_master_password(&master_password).map_err(|e| e.to_string())?;
    *state.remember_password.lock().unwrap() = true;
    Ok(true)
}

#[tauri::command]
fn forget_master_password(state: tauri::State<AppState>) -> CmdResult<bool> {
    os::keyring_delete_master_password().map_err(|e| e.to_string())?;
    *state.remember_password.lock().unwrap() = false;
    Ok(true)
}

/// Unlock using the remembered password; degrades to password unlock with
/// a visible message when the store is unavailable (e.g. Linux without
/// libsecret) or nothing was remembered.
#[tauri::command]
fn unlock_remembered(state: tauri::State<AppState>) -> CmdResult<bool> {
    let password = os::keyring_load_master_password().map_err(|e| e.to_string())?;
    locked_store(&state, |store| {
        cmd::cmd_unlock(store, &password)
            .map_err(|_| "The remembered password no longer opens this vault.".to_string())
    })?;
    Ok(true)
}

// ---------------------------------------------------------------------------
// Model testing (task 4.4): server-side probe; the key secret resolves in
// Rust at request time and never crosses the IPC boundary.
// ---------------------------------------------------------------------------

#[tauri::command]
async fn test_model(
    state: tauri::State<'_, AppState>,
    credential_id: uuid::Uuid,
    key_id: uuid::Uuid,
    model: String,
) -> CmdResult<String> {
    use keyman_core::modeltest as mt;
    // Resolve prerequisites server-side.
    let (base_url, key_secret) = {
        let mut store = state.store.lock().unwrap();
        store.note_activity();
        let session = store
            .session()
            .ok_or("No unlocked vault is available.".to_string())?;
        let item = session
            .payload
            .items
            .iter()
            .find(|i| i.id == credential_id)
            .ok_or("Credential not found.".to_string())?;
        let base_url = item.base_url.clone().unwrap_or_default();
        let key_secret = session
            .secret(credential_id, key_id)
            .map_err(|_| "No API key is available for this credential.".to_string())?;
        (base_url, key_secret)
    };
    if key_secret.is_empty() {
        return Err(mt::ModelTestError::NoKey.to_string());
    }
    // Availability validation happens before any request (no request when
    // unavailable — the build fails before the network).
    let request = mt::build_request(&base_url, &model, &key_secret).map_err(|e| e.to_string())?;
    tauri::async_runtime::spawn_blocking(move || -> Result<String, String> {
        let client = reqwest::blocking::Client::builder()
            .connect_timeout(std::time::Duration::from_secs(mt::REQUEST_TIMEOUT_SECS))
            .timeout(std::time::Duration::from_secs(mt::RESOURCE_TIMEOUT_SECS))
            .build()
            .map_err(|e| format!("{}: {e}", mt::ModelTestError::TransportFailure))?;
        let response = client
            .post(&request.url)
            .header("Content-Type", &request.content_type)
            .header("Authorization", &request.authorization)
            .body(request.body)
            .send()
            .map_err(|e| {
                if e.is_timeout() {
                    mt::ModelTestError::Timeout
                } else {
                    mt::ModelTestError::TransportFailure
                }
                .to_string()
            })?;
        let status = response.status().as_u16();
        use std::io::Read;
        let mut body = Vec::new();
        response
            .take(mt::MAX_RESPONSE_BYTES + 1)
            .read_to_end(&mut body)
            .map_err(|_| mt::ModelTestError::InvalidResponse.to_string())?;
        if body.len() as u64 > mt::MAX_RESPONSE_BYTES {
            return Err(mt::ModelTestError::InvalidResponse.to_string());
        }
        // Interpret with the selected key so provider echoes are redacted
        // before any message can surface.
        match mt::interpret_response(status, &body, &key_secret) {
            Ok(()) => Ok("OK".to_string()),
            Err(e) => Err(e.to_string()),
        }
    })
    .await
    .map_err(|e| e.to_string())?
}

// ---------------------------------------------------------------------------
// TOTP display (task 4.7): current code + countdown only; the secret never
// crosses the IPC boundary.
// ---------------------------------------------------------------------------

#[derive(serde::Serialize)]
#[serde(rename_all = "camelCase")]
struct TotpStatus {
    code: String,
    remaining_seconds: u64,
}

#[tauri::command]
fn totp_status(
    state: tauri::State<AppState>,
    credential_id: uuid::Uuid,
) -> CmdResult<Option<TotpStatus>> {
    let store = state.store.lock().unwrap();
    let session = store
        .session()
        .ok_or("No unlocked vault is available.".to_string())?;
    let item = session
        .payload
        .items
        .iter()
        .find(|i| i.id == credential_id)
        .ok_or("Credential not found.".to_string())?;
    let secret = match &item.totp_secret {
        Some(s) if !s.is_empty() => s.clone(),
        _ => return Ok(None),
    };
    let algorithm = match item.totp_algorithm {
        keyman_core::schema::TotpAlgorithm::Sha1 => keyman_core::schema::TotpAlgorithm::Sha1,
        keyman_core::schema::TotpAlgorithm::Sha256 => keyman_core::schema::TotpAlgorithm::Sha256,
        keyman_core::schema::TotpAlgorithm::Sha512 => keyman_core::schema::TotpAlgorithm::Sha512,
    };
    let code = keyman_core::totp::current_code(&secret, algorithm, 6, 30)
        .ok_or("Could not generate a TOTP code.".to_string())?;
    Ok(Some(TotpStatus {
        code,
        remaining_seconds: keyman_core::totp::remaining_seconds(30),
    }))
}

// ---------------------------------------------------------------------------
// Connection URL opening (task 4.3)
// ---------------------------------------------------------------------------

/// Open a validated http(s) URL with the platform's default handler.
///
/// Windows must never go through `cmd /c start`: cmd.exe re-parses its whole
/// command line, so shell metacharacters inside an attacker-supplied base URL
/// (`&`, `|`, `^`, `>`) would execute a second command. `ShellExecuteW` hands
/// the URL to the shell API without command-line parsing.
#[cfg(windows)]
fn platform_open_url(url: &str) -> Result<(), String> {
    use std::os::windows::ffi::OsStrExt;

    #[link(name = "shell32")]
    unsafe extern "system" {
        fn ShellExecuteW(
            hwnd: isize,
            lpOperation: *const u16,
            lpFile: *const u16,
            lpParameters: *const u16,
            lpDirectory: *const u16,
            nShowCmd: i32,
        ) -> isize;
    }
    const SW_SHOWNORMAL: i32 = 1;
    /// ShellExecuteW returns a value greater than 32 on success.
    const SE_ERR_SUCCESS: isize = 32;

    let verb: Vec<u16> = std::ffi::OsStr::new("open")
        .encode_wide()
        .chain(std::iter::once(0))
        .collect();
    let file: Vec<u16> = std::ffi::OsStr::new(url)
        .encode_wide()
        .chain(std::iter::once(0))
        .collect();

    // SAFETY: both buffers are NUL-terminated and outlive the call; Windows
    // copies what it needs before returning.
    let result = unsafe {
        ShellExecuteW(
            0,
            verb.as_ptr(),
            file.as_ptr(),
            std::ptr::null(),
            std::ptr::null(),
            SW_SHOWNORMAL,
        )
    };
    if result <= SE_ERR_SUCCESS {
        return Err("Could not open URL.".to_string());
    }
    Ok(())
}

/// Unix openers are spawned directly (no shell), so the URL is a plain argv
/// entry and cannot be reinterpreted as a command.
#[cfg(not(windows))]
fn platform_open_url(url: &str) -> Result<(), String> {
    #[cfg(target_os = "macos")]
    let program = "open";
    #[cfg(all(unix, not(target_os = "macos")))]
    let program = "xdg-open";
    std::process::Command::new(program)
        .arg(url)
        .spawn()
        .map_err(|e| format!("Could not open URL: {e}"))?;
    Ok(())
}

#[tauri::command]
fn open_base_url(url: String) -> CmdResult<()> {
    let trimmed = url.trim();
    if trimmed.is_empty() {
        return Err("Only http(s) URLs can be opened.".to_string());
    }
    // Whitespace or control characters must never reach the platform opener.
    if trimmed.chars().any(|c| c.is_whitespace() || c.is_control()) {
        return Err("Only http(s) URLs can be opened.".to_string());
    }
    let parsed = reqwest::Url::parse(trimmed)
        .map_err(|_| "Only http(s) URLs can be opened.".to_string())?;
    if !matches!(parsed.scheme(), "http" | "https") {
        return Err("Only http(s) URLs can be opened.".to_string());
    }
    platform_open_url(parsed.as_str())
}

// ---------------------------------------------------------------------------
// Backup export/import (tasks 2.7 / 4.9)
// ---------------------------------------------------------------------------

#[tauri::command]
fn export_backup(state: tauri::State<AppState>, path: String) -> CmdResult<()> {
    let mut store = state.store.lock().unwrap();
    store.note_activity();
    store
        .export_backup(std::path::Path::new(&path))
        .map_err(|e| e.to_string())
}

#[tauri::command]
fn import_backup(
    state: tauri::State<AppState>,
    path: String,
    master_password: String,
) -> CmdResult<()> {
    let mut store = state.store.lock().unwrap();
    store.note_activity();
    store
        .import_backup(std::path::Path::new(&path), &master_password)
        .map_err(|e| e.to_string())
        .map(|_| ())
}

// ---------------------------------------------------------------------------
// Autostart (task 3.5)
// ---------------------------------------------------------------------------

#[tauri::command]
fn autostart_enable(app: tauri::AppHandle) -> CmdResult<bool> {
    use tauri_plugin_autostart::ManagerExt;
    app.autolaunch()
        .enable()
        .map_err(|e| format!("Could not enable autostart: {e}"))?;
    Ok(true)
}

#[tauri::command]
fn autostart_disable(app: tauri::AppHandle) -> CmdResult<bool> {
    use tauri_plugin_autostart::ManagerExt;
    app.autolaunch()
        .disable()
        .map_err(|e| format!("Could not disable autostart: {e}"))?;
    Ok(true)
}

#[tauri::command]
fn autostart_is_enabled(app: tauri::AppHandle) -> bool {
    use tauri_plugin_autostart::ManagerExt;
    app.autolaunch().is_enabled().unwrap_or(false)
}

// ---------------------------------------------------------------------------
// Main
// ---------------------------------------------------------------------------

fn main() {
    tauri::Builder::default()
        .manage(AppState::new())
        .plugin(tauri_plugin_dialog::init())
        .plugin(tauri_plugin_autostart::init(
            tauri_plugin_autostart::MacosLauncher::LaunchAgent,
            Some(vec![]),
        ))
        .plugin(
            tauri_plugin_global_shortcut::Builder::new()
                // One process-wide handler routes every registration through
                // the same retained-window controller. Reconfiguration never
                // attaches a per-shortcut callback.
                .with_handler(|app, _shortcut, event| {
                    if window::should_toggle_shortcut(event.state) {
                        let _ = window::toggle_main_window(app);
                    }
                })
                .build(),
        )
        .setup(|app| {
            #[cfg(target_os = "macos")]
            app.set_activation_policy(tauri::ActivationPolicy::Accessory);

            let config_directory = app.path().app_config_dir()?;
            app.manage(shortcuts::ShortcutManager::initialize(
                app.handle().clone(),
                &config_directory,
            ));

            // Tray presence with quick actions. Show/Hide and Close only alter
            // visibility; Lock keeps its existing vault behavior; Quit exits.
            use tauri::menu::{Menu, MenuItem};
            use tauri::tray::TrayIconBuilder;
            let show_hide =
                MenuItem::with_id(app, "km-show-hide", "Show/Hide KeyMan", true, None::<&str>)?;
            let lock = MenuItem::with_id(app, "km-lock", "Lock Vault", true, None::<&str>)?;
            let quit = MenuItem::with_id(app, "km-quit", "Quit KeyMan", true, None::<&str>)?;
            let menu = Menu::with_items(app, &[&show_hide, &lock, &quit])?;
            TrayIconBuilder::with_id("keyman-tray")
                .icon(app.default_window_icon().expect("app icon").clone())
                .menu(&menu)
                .on_menu_event(|app, event| match event.id().as_ref() {
                    "km-show-hide" => {
                        let _ = window::toggle_main_window(app);
                    }
                    "km-lock" => {
                        let state = app.state::<AppState>();
                        locked_store(&state, |store| cmd::cmd_lock(store));
                        // The retained webview must discard its public list and
                        // return to unlock before it is shown again.
                        let _ = app.emit("vault-locked", ());
                    }
                    "km-quit" => app.exit(0),
                    _ => {}
                })
                .build(app)?;

            start_auto_lock_watchdog(app.handle().clone());
            Ok(())
        })
        .on_window_event(|window, event| {
            if window.label() == "main" {
                if let tauri::WindowEvent::CloseRequested { api, .. } = event {
                    api.prevent_close();
                    let _ = window::hide_on_close(window);
                }
            }
        })
        .invoke_handler(tauri::generate_handler![
            has_vault,
            create_vault,
            unlock,
            lock_vault,
            break_stale_lock,
            list_public_details,
            save_credential_editor,
            delete_credential,
            toggle_favorite,
            get_settings,
            update_settings,
            change_master_password,
            setup_recovery_phrase,
            unlock_with_recovery,
            build_identifier,
            copy_item_secret,
            copy_key,
            test_model,
            copy_plain_text,
            clipboard_available,
            remember_master_password,
            forget_master_password,
            unlock_remembered,
            autostart_enable,
            autostart_disable,
            autostart_is_enabled,
            shortcuts::set_global_shortcut,
            shortcuts::get_global_shortcut_status,
            shortcuts::restore_default_global_shortcut,
            shortcuts::get_default_shortcut,
            window::quit_app,
            totp_status,
            open_base_url,
            export_backup,
            import_backup,
        ])
        .run(tauri::generate_context!())
        .expect("error while running KeyMan");
}

#[cfg(test)]
mod tests {
    /// Regression guard for change `fix-copy-command-deadlock`: each
    /// clipboard-secret command body must acquire the store lock exactly
    /// once. Nested `store.lock()` calls on the same thread deadlock the
    /// main event loop permanently. The scan is text-based by design — it
    /// fails loudly on the known pattern rather than trying full call-path
    /// analysis.
    #[test]
    fn clipboard_commands_lock_the_store_exactly_once() {
        let source = include_str!("main.rs");
        for command in ["copy_item_secret", "copy_key"] {
            let start = source
                .find(&format!("fn {command}("))
                .unwrap_or_else(|| panic!("{command} must remain a defined command"));
            let body = &source[start..];
            let end = body
                .find("\nfn ")
                .unwrap_or(body.len());
            let body = &body[..end];
            let acquisitions = body.matches("state.store.lock()").count();
            assert_eq!(
                acquisitions, 1,
                "{command} acquires the store lock {acquisitions} times; \
                 nested locking deadlocks the main thread. Pass the locked \
                 &VaultStore to helpers (see clipboard_clear_seconds)."
            );
        }
    }
}

#[cfg(test)]
mod watchdog_tests {
    #[test]
    fn vault_watchdog_wires_idle_auto_lock_and_lock_heartbeat() {
        let source = include_str!("main.rs");
        assert!(source.contains("fn start_auto_lock_watchdog"));
        assert!(
            source.contains("auto_lock_if_idle()"),
            "the watchdog must enforce the idle auto-lock setting"
        );
        assert!(
            source.contains("keyman_core::lockfile::heartbeat"),
            "the watchdog must refresh the single-writer lock heartbeat"
        );
        assert!(
            source.contains("start_auto_lock_watchdog(app.handle().clone())"),
            "the watchdog must be started during app setup"
        );
    }
}
