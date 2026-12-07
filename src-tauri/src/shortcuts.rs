//! Serialized global-shortcut state and its non-secret persistence boundary.
//!
//! `main.rs` installs one plugin handler. This module owns registration only;
//! reconfiguration holds one mutex and registers the candidate before removing
//! the old binding. Persistence happens before retiring the old registration,
//! so a write failure leaves both the old active chord and its preference intact.

use crate::app_preferences::{AppPreferences, APP_PREFERENCES_FILE};
use serde::Serialize;
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use tauri_plugin_global_shortcut::{Code, GlobalShortcutExt, Modifiers, Shortcut};

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct GlobalShortcutStatus {
    pub preferred: String,
    pub active: Option<String>,
    pub registration_error: Option<String>,
}

pub fn default_shortcut() -> String {
    if cfg!(target_os = "macos") {
        "CmdOrCtrl+Shift+K".to_string()
    } else {
        "Ctrl+Shift+K".to_string()
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum ShortcutPlatform {
    MacOS,
    Other,
}

fn current_platform() -> ShortcutPlatform {
    if cfg!(target_os = "macos") {
        ShortcutPlatform::MacOS
    } else {
        ShortcutPlatform::Other
    }
}

fn validate_for_platform(candidate: &str, platform: ShortcutPlatform) -> Result<String, String> {
    let candidate = candidate.trim();
    let parsed: Shortcut = candidate
        .parse()
        .map_err(|error| format!("Invalid shortcut: {error}"))?;
    if parsed.mods.is_empty() {
        return Err("A shortcut requires at least one modifier and one non-modifier key.".into());
    }
    if matches!(
        parsed.key,
        Code::CapsLock | Code::NumLock | Code::ScrollLock
    ) {
        return Err("Lock keys cannot be used as the main shortcut key.".into());
    }
    if platform == ShortcutPlatform::MacOS
        && parsed.key == Code::KeyQ
        && parsed.mods.contains(Modifiers::SUPER)
    {
        return Err("Cmd+Q is reserved for Quit on macOS. Choose another shortcut.".into());
    }

    let mut command_or_control = false;
    let mut command = false;
    let mut control = false;
    let mut alt = false;
    let mut shift = false;
    for token in candidate.split('+').map(str::trim) {
        match token.to_uppercase().as_str() {
            "COMMANDORCONTROL" | "COMMANDORCTRL" | "CMDORCTRL" | "CMDORCONTROL" => {
                command_or_control = true
            }
            "COMMAND" | "CMD" | "SUPER" => command = true,
            "CONTROL" | "CTRL" => control = true,
            "OPTION" | "ALT" => alt = true,
            "SHIFT" => shift = true,
            _ => {}
        }
    }

    let mut modifiers = Vec::new();
    if command_or_control {
        modifiers.push("CmdOrCtrl");
    }
    if command {
        modifiers.push("Cmd");
    }
    if control {
        modifiers.push("Ctrl");
    }
    if alt {
        modifiers.push("Alt");
    }
    if shift {
        modifiers.push("Shift");
    }
    // The parser has already guaranteed a main key; this guard makes the
    // modifier requirement explicit even if parser behavior changes.
    if modifiers.is_empty() {
        return Err("A shortcut requires a supported modifier.".into());
    }

    let mut key = format!("{:?}", parsed.key);
    if let Some(letter) = key.strip_prefix("Key") {
        if letter.len() == 1 {
            key = letter.to_string();
        }
    } else if let Some(digit) = key.strip_prefix("Digit") {
        if digit.len() == 1 {
            key = digit.to_string();
        }
    }
    Ok(format!("{}+{key}", modifiers.join("+")))
}

pub fn normalize_shortcut(candidate: &str) -> Result<String, String> {
    validate_for_platform(candidate, current_platform())
}

trait ShortcutRegistry {
    fn register(&mut self, shortcut: &str) -> Result<(), String>;
    fn unregister(&mut self, shortcut: &str) -> Result<(), String>;
}

struct TauriShortcutRegistry {
    app: tauri::AppHandle,
}

impl ShortcutRegistry for TauriShortcutRegistry {
    fn register(&mut self, shortcut: &str) -> Result<(), String> {
        let parsed: Shortcut = shortcut
            .parse()
            .map_err(|error| format!("Invalid shortcut: {error}"))?;
        self.app
            .global_shortcut()
            .register(parsed)
            .map_err(|error| format!("Shortcut conflict: {error}"))
    }

    fn unregister(&mut self, shortcut: &str) -> Result<(), String> {
        let parsed: Shortcut = shortcut
            .parse()
            .map_err(|error| format!("Invalid shortcut: {error}"))?;
        self.app
            .global_shortcut()
            .unregister(parsed)
            .map_err(|error| format!("Could not unregister shortcut: {error}"))
    }
}

trait PreferenceStore {
    fn save(&mut self, preferences: &AppPreferences) -> Result<(), String>;
}

struct FilePreferenceStore {
    path: PathBuf,
}

impl FilePreferenceStore {
    fn new(config_directory: &Path) -> Self {
        Self {
            path: config_directory.join(APP_PREFERENCES_FILE),
        }
    }
}

impl PreferenceStore for FilePreferenceStore {
    fn save(&mut self, preferences: &AppPreferences) -> Result<(), String> {
        preferences
            .save(&self.path)
            .map_err(|error| error.to_string())
    }
}

struct RegistrationMachine<R, P> {
    registry: R,
    preferences: P,
    preferred: String,
    active: Option<String>,
    registration_error: Option<String>,
}

impl<R: ShortcutRegistry, P: PreferenceStore> RegistrationMachine<R, P> {
    fn initialize(
        preferred: String,
        registry: R,
        preferences: P,
        startup_warning: Option<String>,
    ) -> Self {
        let mut machine = Self {
            registry,
            preferences,
            preferred,
            active: None,
            registration_error: startup_warning,
        };
        match normalize_shortcut(&machine.preferred.clone()) {
            Ok(normalized) => {
                machine.preferred = normalized.clone();
                match machine.registry.register(&normalized) {
                    Ok(()) => machine.active = Some(normalized),
                    Err(error) => machine.record_error(format!(
                        "The saved shortcut could not be activated: {error}"
                    )),
                }
            }
            Err(error) => machine.record_error(format!(
                "The saved shortcut is invalid and was not changed: {error}"
            )),
        }
        machine
    }

    fn status(&self) -> GlobalShortcutStatus {
        GlobalShortcutStatus {
            preferred: self.preferred.clone(),
            active: self.active.clone(),
            registration_error: self.registration_error.clone(),
        }
    }

    fn record_error(&mut self, error: String) {
        self.registration_error = Some(match self.registration_error.take() {
            Some(existing) if !existing.is_empty() => format!("{existing} {error}"),
            _ => error,
        });
    }

    fn set(&mut self, candidate: &str) -> Result<String, String> {
        let normalized = match normalize_shortcut(candidate) {
            Ok(normalized) => normalized,
            Err(error) => {
                self.record_error(error.clone());
                return Err(error);
            }
        };
        if self.active.as_deref() == Some(normalized.as_str()) && self.preferred == normalized {
            return Ok(normalized);
        }

        if let Err(error) = self.registry.register(&normalized) {
            let error = format!(
                "Could not activate {normalized}; the previous shortcut remains active: {error}"
            );
            self.record_error(error.clone());
            return Err(error);
        }

        // Persist first: a write error can now roll back only the newly added
        // registration while the old one remains continuously active.
        if let Err(error) = self
            .preferences
            .save(&AppPreferences::new(normalized.clone()))
        {
            let rollback = self.registry.unregister(&normalized);
            let error = format!(
                "Could not save {normalized}; the previous shortcut and preference remain active: {error}"
            );
            if let Err(rollback_error) = rollback {
                self.record_error(format!(
                    "Could not roll back the new registration {normalized}: {rollback_error}"
                ));
            }
            self.record_error(error.clone());
            return Err(error);
        }

        let previous = self.active.clone();
        if let Some(old) = previous.as_deref() {
            if old != normalized {
                if let Err(error) = self.registry.unregister(old) {
                    // The new preference reached disk, so restore the old
                    // preference as well as removing the candidate binding.
                    let unregister_result = self.registry.unregister(&normalized);
                    let restore_result = self
                        .preferences
                        .save(&AppPreferences::new(self.preferred.clone()));
                    let mut message = format!(
                        "Could not retire the previous shortcut; the new binding was rolled back: {error}"
                    );
                    if let Err(error) = unregister_result {
                        message.push_str(&format!(" New registration rollback failed: {error}"));
                    }
                    if let Err(error) = restore_result {
                        message.push_str(&format!(" Preference rollback failed: {error}"));
                    }
                    self.record_error(message.clone());
                    return Err(message);
                }
            }
        }

        self.preferred = normalized.clone();
        self.active = Some(normalized.clone());
        self.registration_error = None;
        Ok(normalized)
    }
}

/// Managed application state. All status reads and changes share one mutex.
pub struct ShortcutManager {
    machine: Mutex<RegistrationMachine<TauriShortcutRegistry, FilePreferenceStore>>,
}

impl ShortcutManager {
    pub fn initialize(app: tauri::AppHandle, config_directory: &Path) -> Self {
        let default = default_shortcut();
        let store = FilePreferenceStore::new(config_directory);
        let (preferences, startup_warning) = match AppPreferences::load(&store.path, &default) {
            Ok(preferences) => (preferences, None),
            Err(error) => (
                AppPreferences::new(default),
                Some(format!(
                    "{error}. The in-memory platform default is being used; the file was not overwritten."
                )),
            ),
        };
        Self {
            machine: Mutex::new(RegistrationMachine::initialize(
                preferences.global_shortcut,
                TauriShortcutRegistry { app },
                store,
                startup_warning,
            )),
        }
    }

    pub fn status(&self) -> Result<GlobalShortcutStatus, String> {
        self.machine
            .lock()
            .map(|machine| machine.status())
            .map_err(|_| "Shortcut state is unavailable after a previous failure.".to_string())
    }

    fn set(&self, shortcut: &str) -> Result<String, String> {
        self.machine
            .lock()
            .map_err(|_| "Shortcut state is unavailable after a previous failure.".to_string())?
            .set(shortcut)
    }
}

#[tauri::command]
pub fn get_global_shortcut_status(
    state: tauri::State<ShortcutManager>,
) -> Result<GlobalShortcutStatus, String> {
    state.status()
}

#[tauri::command]
pub fn set_global_shortcut(
    state: tauri::State<ShortcutManager>,
    shortcut: String,
) -> Result<String, String> {
    state.set(&shortcut)
}

#[tauri::command]
pub fn restore_default_global_shortcut(
    state: tauri::State<ShortcutManager>,
) -> Result<GlobalShortcutStatus, String> {
    state.set(&default_shortcut())?;
    state.status()
}

#[tauri::command]
pub fn get_default_shortcut() -> String {
    default_shortcut()
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashSet;

    #[derive(Default)]
    struct FakeRegistry {
        registered: HashSet<String>,
        register_calls: Vec<String>,
        unregister_calls: Vec<String>,
        fail_register: Option<String>,
        fail_unregister: Option<String>,
    }

    impl ShortcutRegistry for FakeRegistry {
        fn register(&mut self, shortcut: &str) -> Result<(), String> {
            self.register_calls.push(shortcut.to_string());
            if self.fail_register.as_deref() == Some(shortcut) || self.registered.contains(shortcut)
            {
                return Err("platform conflict".to_string());
            }
            self.registered.insert(shortcut.to_string());
            Ok(())
        }

        fn unregister(&mut self, shortcut: &str) -> Result<(), String> {
            self.unregister_calls.push(shortcut.to_string());
            if self.fail_unregister.as_deref() == Some(shortcut) {
                return Err("unregister failed".to_string());
            }
            self.registered.remove(shortcut);
            Ok(())
        }
    }

    struct FakePreferences {
        saved: AppPreferences,
        saves: Vec<String>,
        fail: bool,
    }

    impl FakePreferences {
        fn new(shortcut: &str) -> Self {
            Self {
                saved: AppPreferences::new(shortcut),
                saves: Vec::new(),
                fail: false,
            }
        }
    }

    impl PreferenceStore for FakePreferences {
        fn save(&mut self, preferences: &AppPreferences) -> Result<(), String> {
            self.saves.push(preferences.global_shortcut.clone());
            if self.fail {
                return Err("disk full".to_string());
            }
            self.saved = preferences.clone();
            Ok(())
        }
    }

    fn running_machine() -> RegistrationMachine<FakeRegistry, FakePreferences> {
        RegistrationMachine::initialize(
            "Ctrl+Shift+K".into(),
            FakeRegistry::default(),
            FakePreferences::new("Ctrl+Shift+K"),
            None,
        )
    }

    #[test]
    fn startup_registers_saved_shortcut_without_persisting_or_stacking_handlers() {
        let machine = running_machine();
        assert_eq!(machine.registry.register_calls, ["Ctrl+Shift+K"]);
        assert!(machine.preferences.saves.is_empty());
        assert_eq!(machine.status().active.as_deref(), Some("Ctrl+Shift+K"));
        assert_eq!(machine.status().registration_error, None);
    }

    #[test]
    fn successful_change_registers_and_saves_before_retiring_old() {
        let mut machine = running_machine();

        assert_eq!(machine.set("control+shift+q").unwrap(), "Ctrl+Shift+Q");

        assert_eq!(
            machine.registry.register_calls,
            ["Ctrl+Shift+K", "Ctrl+Shift+Q"]
        );
        assert_eq!(machine.preferences.saves, ["Ctrl+Shift+Q"]);
        assert_eq!(machine.registry.unregister_calls, ["Ctrl+Shift+K"]);
        assert_eq!(
            machine.registry.registered,
            HashSet::from(["Ctrl+Shift+Q".to_string()])
        );
        assert_eq!(machine.preferences.saved.global_shortcut, "Ctrl+Shift+Q");
        assert_eq!(
            machine.status(),
            GlobalShortcutStatus {
                preferred: "Ctrl+Shift+Q".into(),
                active: Some("Ctrl+Shift+Q".into()),
                registration_error: None,
            }
        );
    }

    #[test]
    fn registration_conflict_preserves_old_binding_and_preference() {
        let mut machine = running_machine();
        machine.registry.fail_register = Some("Ctrl+Q".into());

        let error = machine.set("Ctrl+Q").unwrap_err();

        assert!(error.contains("previous shortcut remains active"));
        assert_eq!(machine.registry.unregister_calls, Vec::<String>::new());
        assert_eq!(
            machine.registry.registered,
            HashSet::from(["Ctrl+Shift+K".to_string()])
        );
        assert_eq!(machine.preferences.saved.global_shortcut, "Ctrl+Shift+K");
        assert_eq!(machine.status().preferred, "Ctrl+Shift+K");
        assert_eq!(machine.status().active.as_deref(), Some("Ctrl+Shift+K"));
        assert!(machine.status().registration_error.is_some());
    }

    #[test]
    fn persistence_failure_rolls_back_only_new_registration() {
        let mut machine = running_machine();
        machine.preferences.fail = true;

        let error = machine.set("Ctrl+Q").unwrap_err();

        assert!(error.contains("previous shortcut and preference remain active"));
        assert_eq!(machine.registry.unregister_calls, ["Ctrl+Q"]);
        assert_eq!(
            machine.registry.registered,
            HashSet::from(["Ctrl+Shift+K".to_string()])
        );
        assert_eq!(machine.preferences.saved.global_shortcut, "Ctrl+Shift+K");
        assert_eq!(machine.status().preferred, "Ctrl+Shift+K");
        assert_eq!(machine.status().active.as_deref(), Some("Ctrl+Shift+K"));
    }

    #[test]
    fn old_unregister_failure_rolls_back_registration_and_saved_preference() {
        let mut machine = running_machine();
        machine.registry.fail_unregister = Some("Ctrl+Shift+K".into());

        machine.set("Ctrl+Q").unwrap_err();

        assert_eq!(
            machine.preferences.saves,
            ["Ctrl+Q", "Ctrl+Shift+K"],
            "the durable old preference is restored"
        );
        assert_eq!(machine.preferences.saved.global_shortcut, "Ctrl+Shift+K");
        assert_eq!(
            machine.registry.registered,
            HashSet::from(["Ctrl+Shift+K".to_string()])
        );
        assert_eq!(machine.status().active.as_deref(), Some("Ctrl+Shift+K"));
    }

    #[test]
    fn malformed_input_never_touches_registry_or_preferences() {
        let mut machine = running_machine();
        let registrations = machine.registry.register_calls.len();

        machine.set("not a chord").unwrap_err();
        machine.set("K").unwrap_err();
        machine.set("Ctrl+Shift").unwrap_err();
        machine.set("Ctrl+CapsLock").unwrap_err();

        assert_eq!(machine.registry.register_calls.len(), registrations);
        assert!(machine.preferences.saves.is_empty());
        assert_eq!(machine.status().active.as_deref(), Some("Ctrl+Shift+K"));
    }

    #[test]
    fn macos_command_q_is_reserved_but_control_q_is_allowed() {
        assert!(validate_for_platform("Cmd+Q", ShortcutPlatform::MacOS).is_err());
        assert!(validate_for_platform("CmdOrCtrl+Q", ShortcutPlatform::MacOS).is_err());
        assert_eq!(
            validate_for_platform("Ctrl+Q", ShortcutPlatform::MacOS).unwrap(),
            "Ctrl+Q"
        );
        assert_eq!(
            validate_for_platform("CmdOrCtrl+Q", ShortcutPlatform::Other).unwrap(),
            "CmdOrCtrl+Q"
        );
    }

    #[test]
    fn normalizes_modifier_aliases_order_and_main_key_names() {
        assert_eq!(
            validate_for_platform(" shift + control + keyk ", ShortcutPlatform::Other).unwrap(),
            "Ctrl+Shift+K"
        );
        assert_eq!(
            validate_for_platform("COMMANDORCONTROL+digit1", ShortcutPlatform::Other).unwrap(),
            "CmdOrCtrl+1"
        );
    }

    #[test]
    fn same_active_shortcut_is_a_no_op_not_a_second_registration() {
        let mut machine = running_machine();
        machine.set("ctrl+shift+keyk").unwrap();
        assert_eq!(machine.registry.register_calls, ["Ctrl+Shift+K"]);
        assert!(machine.registry.unregister_calls.is_empty());
        assert!(machine.preferences.saves.is_empty());
    }

    #[test]
    fn restore_default_is_an_explicit_machine_operation() {
        let mut machine = running_machine();
        machine.set("Ctrl+Q").unwrap();
        machine.set(&super::default_shortcut()).unwrap();

        let expected = super::default_shortcut();
        assert_eq!(machine.status().preferred, expected);
        assert_eq!(machine.status().active.as_deref(), Some(expected.as_str()));
        assert_eq!(machine.registry.registered, HashSet::from([expected]));
    }

    #[test]
    fn startup_conflict_exposes_inactive_warning_and_keeps_saved_preference() {
        let mut registry = FakeRegistry::default();
        registry.fail_register = Some("Ctrl+Shift+K".into());
        let machine = RegistrationMachine::initialize(
            "Ctrl+Shift+K".into(),
            registry,
            FakePreferences::new("Ctrl+Shift+K"),
            None,
        );

        assert_eq!(machine.status().preferred, "Ctrl+Shift+K");
        assert_eq!(machine.status().active, None);
        assert!(machine.status().registration_error.is_some());
        assert_eq!(machine.preferences.saved.global_shortcut, "Ctrl+Shift+K");
        assert!(machine.preferences.saves.is_empty());
    }

    #[test]
    fn camel_case_status_contains_no_secret_material() {
        let json = serde_json::to_value(GlobalShortcutStatus {
            preferred: "Ctrl+Shift+K".into(),
            active: Some("Ctrl+Shift+K".into()),
            registration_error: None,
        })
        .unwrap();
        assert_eq!(
            json,
            serde_json::json!({
                "preferred": "Ctrl+Shift+K",
                "active": "Ctrl+Shift+K",
                "registrationError": null
            })
        );
    }
}
