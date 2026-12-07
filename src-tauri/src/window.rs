//! The single native visibility controller for tray, shortcut, and close paths.
//!
//! Callers operate on the existing `main` window; no path destroys or recreates
//! its webview, so frontend navigation and vault session state survive hiding.

use tauri::{Manager, WebviewWindow, Window};
use tauri_plugin_global_shortcut::ShortcutState;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum VisibilityAction {
    Toggle,
    Hide,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum VisibilityTransition {
    Shown,
    Hidden,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct VisibilityDecision {
    pub transition: VisibilityTransition,
    pub focus: bool,
}

pub fn decide_visibility(action: VisibilityAction, is_visible: bool) -> VisibilityDecision {
    let show = match action {
        VisibilityAction::Toggle => !is_visible,
        VisibilityAction::Hide => false,
    };
    VisibilityDecision {
        transition: if show {
            VisibilityTransition::Shown
        } else {
            VisibilityTransition::Hidden
        },
        focus: show,
    }
}

pub fn should_toggle_shortcut(state: ShortcutState) -> bool {
    state == ShortcutState::Pressed
}

trait VisibilityTarget {
    fn is_visible(&self) -> Result<bool, String>;
    fn show(&self) -> Result<(), String>;
    fn hide(&self) -> Result<(), String>;
    fn set_focus(&self) -> Result<(), String>;
}

impl VisibilityTarget for WebviewWindow {
    fn is_visible(&self) -> Result<bool, String> {
        WebviewWindow::is_visible(self).map_err(|error| error.to_string())
    }

    fn show(&self) -> Result<(), String> {
        WebviewWindow::show(self).map_err(|error| error.to_string())
    }

    fn hide(&self) -> Result<(), String> {
        WebviewWindow::hide(self).map_err(|error| error.to_string())
    }

    fn set_focus(&self) -> Result<(), String> {
        WebviewWindow::set_focus(self).map_err(|error| error.to_string())
    }
}

impl VisibilityTarget for Window {
    fn is_visible(&self) -> Result<bool, String> {
        Window::is_visible(self).map_err(|error| error.to_string())
    }

    fn show(&self) -> Result<(), String> {
        Window::show(self).map_err(|error| error.to_string())
    }

    fn hide(&self) -> Result<(), String> {
        Window::hide(self).map_err(|error| error.to_string())
    }

    fn set_focus(&self) -> Result<(), String> {
        Window::set_focus(self).map_err(|error| error.to_string())
    }
}

fn apply_visibility<T: VisibilityTarget>(
    window: &T,
    action: VisibilityAction,
) -> Result<VisibilityTransition, String> {
    let decision = decide_visibility(action, window.is_visible()?);
    match decision.transition {
        VisibilityTransition::Shown => {
            window.show()?;
            if decision.focus {
                window.set_focus()?;
            }
        }
        VisibilityTransition::Hidden => window.hide()?,
    }
    Ok(decision.transition)
}

pub fn toggle_main_window(app: &tauri::AppHandle) -> Result<VisibilityTransition, String> {
    let window = app
        .get_webview_window("main")
        .ok_or_else(|| "The main KeyMan window is unavailable.".to_string())?;
    apply_visibility(&window, VisibilityAction::Toggle)
}

pub fn hide_on_close(window: &Window) -> Result<VisibilityTransition, String> {
    apply_visibility(window, VisibilityAction::Hide)
}

/// Explicit termination is intentionally separate from every visibility path.
#[tauri::command]
pub fn quit_app(app: tauri::AppHandle) {
    app.exit(0);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[derive(Default)]
    struct FakeWindow {
        identity: u64,
        visible: std::cell::Cell<bool>,
        shows: std::cell::Cell<usize>,
        hides: std::cell::Cell<usize>,
        focuses: std::cell::Cell<usize>,
    }

    impl VisibilityTarget for FakeWindow {
        fn is_visible(&self) -> Result<bool, String> {
            Ok(self.visible.get())
        }

        fn show(&self) -> Result<(), String> {
            self.visible.set(true);
            self.shows.set(self.shows.get() + 1);
            Ok(())
        }

        fn hide(&self) -> Result<(), String> {
            self.visible.set(false);
            self.hides.set(self.hides.get() + 1);
            Ok(())
        }

        fn set_focus(&self) -> Result<(), String> {
            self.focuses.set(self.focuses.get() + 1);
            Ok(())
        }
    }

    #[test]
    fn toggle_decisions_are_pure_and_focus_only_when_showing() {
        assert_eq!(
            decide_visibility(VisibilityAction::Toggle, false),
            VisibilityDecision {
                transition: VisibilityTransition::Shown,
                focus: true,
            }
        );
        assert_eq!(
            decide_visibility(VisibilityAction::Toggle, true),
            VisibilityDecision {
                transition: VisibilityTransition::Hidden,
                focus: false,
            }
        );
        assert_eq!(
            decide_visibility(VisibilityAction::Hide, false).transition,
            VisibilityTransition::Hidden
        );
    }

    #[test]
    fn each_action_applies_exactly_one_transition_and_retains_identity() {
        let window = FakeWindow {
            identity: 42,
            ..FakeWindow::default()
        };

        assert_eq!(
            apply_visibility(&window, VisibilityAction::Toggle).unwrap(),
            VisibilityTransition::Shown
        );
        assert_eq!(
            (window.shows.get(), window.hides.get(), window.focuses.get()),
            (1, 0, 1)
        );
        assert_eq!(
            apply_visibility(&window, VisibilityAction::Toggle).unwrap(),
            VisibilityTransition::Hidden
        );
        assert_eq!(
            (window.shows.get(), window.hides.get(), window.focuses.get()),
            (1, 1, 1)
        );
        assert_eq!(
            apply_visibility(&window, VisibilityAction::Hide).unwrap(),
            VisibilityTransition::Hidden
        );
        assert_eq!(
            (window.shows.get(), window.hides.get(), window.focuses.get()),
            (1, 2, 1)
        );
        assert_eq!(window.identity, 42);
    }

    #[test]
    fn only_pressed_shortcut_events_toggle() {
        assert!(should_toggle_shortcut(ShortcutState::Pressed));
        assert!(!should_toggle_shortcut(ShortcutState::Released));
    }
}
