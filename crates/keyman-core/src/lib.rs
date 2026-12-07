//! KeyMan vault engine core.
//!
//! Mirrors the Swift `KeyManCore` surface: encrypted container envelope,
//! payload schema, CRUD, backups, and lock coordination. Milestone 1 lands
//! the envelope and schema here; see the OpenSpec change
//! `tauri-cross-platform-rebuild` for the full plan.

pub mod envelope;
pub mod schema;
pub mod date;
pub mod session;
pub mod store;
pub mod lockfile;
pub mod projection;
pub mod commands;
pub mod recovery;
pub mod modeltest;
pub mod totp;

/// Build metadata mirrored from the workspace.
pub const VERSION: &str = env!("CARGO_PKG_VERSION");
