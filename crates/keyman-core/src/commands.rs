//! Typed command boundary (task 3.1): the narrow operation surface the
//! frontend can invoke. These pure functions sit under the Tauri
//! `#[tauri::command]` wrappers in the app crate and are unit-tested here
//! — including the privacy invariants: unknown IDs are rejected, and no
//! serialized IPC response ever contains secret material.

use crate::projection::CredentialPublicDetails;
use crate::schema::{CredentialItem, VaultSettings};
use crate::session::SessionError;
use crate::store::{StoreError, VaultStore};
use uuid::Uuid;

#[derive(Debug, thiserror::Error)]
pub enum CommandError {
    #[error("No unlocked vault is available.")]
    NoActiveVault,
    #[error("Invalid credential or key identity.")]
    InvalidIdentity,
    #[error("{0}")]
    Engine(String),
}

impl From<StoreError> for CommandError {
    fn from(e: StoreError) -> Self {
        match e {
            StoreError::NoActiveVault => CommandError::NoActiveVault,
            other => CommandError::Engine(other.to_string()),
        }
    }
}

impl From<SessionError> for CommandError {
    fn from(e: SessionError) -> Self {
        match e {
            SessionError::NoActiveVault => CommandError::NoActiveVault,
            other => CommandError::Engine(other.to_string()),
        }
    }
}

impl From<crate::envelope::EnvelopeError> for CommandError {
    fn from(e: crate::envelope::EnvelopeError) -> Self {
        CommandError::Engine(e.to_string())
    }
}

pub fn cmd_create(store: &mut VaultStore, master_password: &str) -> Result<(), CommandError> {
    // First-run creation must also hold the single-writer lock, otherwise a
    // second instance can write the brand-new vault concurrently. Release it
    // again if creation fails so a failed attempt never leaks the lock.
    store.acquire_lock().map_err(CommandError::from)?;
    match store.create(master_password) {
        Ok(_) => Ok(()),
        Err(error) => {
            store.release_lock();
            Err(CommandError::from(error))
        }
    }
}

pub fn cmd_unlock(store: &mut VaultStore, master_password: &str) -> Result<(), CommandError> {
    // Take the single-writer lock first so a live second instance is refused
    // before any decrypted state exists. A failed password must not leak the
    // lock we just acquired.
    store.acquire_lock().map_err(CommandError::from)?;
    match store.unlock(master_password) {
        Ok(_) => Ok(()),
        Err(error) => {
            store.release_lock();
            Err(CommandError::from(error))
        }
    }
}

/// Break a stale lock after user confirmation. The lock is then released so
/// the next unlock attempt acquires it cleanly (the confirmation flow retries
/// `cmd_unlock` immediately afterwards).
pub fn cmd_break_stale_lock(store: &mut VaultStore) -> Result<(), CommandError> {
    store.break_stale_lock().map_err(CommandError::from)?;
    store.release_lock();
    Ok(())
}

pub fn cmd_lock(store: &mut VaultStore) {
    store.lock();
}

/// The list projection: secret-free public details only.
pub fn cmd_list_public_details(store: &VaultStore) -> Result<Vec<CredentialPublicDetails>, CommandError> {
    let session = store.session().ok_or(CommandError::NoActiveVault)?;
    Ok(session.payload.items.iter().map(CredentialPublicDetails::from).collect())
}

/// Resolve a key's secret server-side. The value crosses no public state;
/// the caller writes it to the clipboard immediately.
pub fn cmd_resolve_key(
    store: &VaultStore,
    credential_id: Uuid,
    key_id: Uuid,
) -> Result<String, CommandError> {
    let session = store.session().ok_or(CommandError::NoActiveVault)?;
    session
        .secret(credential_id, key_id)
        .map_err(|_| CommandError::InvalidIdentity)
}

/// Resolve a whole-item secret (legacy single-secret credentials).
pub fn cmd_resolve_item_secret(
    store: &VaultStore,
    credential_id: Uuid,
) -> Result<String, CommandError> {
    let session = store.session().ok_or(CommandError::NoActiveVault)?;
    session
        .secret_for_item(credential_id)
        .map_err(|_| CommandError::InvalidIdentity)
}

pub fn cmd_upsert(store: &mut VaultStore, item: CredentialItem, secret: String) -> Result<(), CommandError> {
    store.upsert(item, secret).map_err(CommandError::from)
}

pub fn cmd_upsert_api_keys(
    store: &mut VaultStore,
    item_id: Uuid,
    keys: Vec<crate::schema::ApiKeyEntry>,
) -> Result<(), CommandError> {
    store
        .upsert_api_keys(item_id, keys)
        .map_err(CommandError::from)
}

pub fn cmd_delete(store: &mut VaultStore, item_id: Uuid) -> Result<(), CommandError> {
    store.delete_item(item_id).map_err(CommandError::from)
}

pub fn cmd_update_settings(store: &mut VaultStore, settings: VaultSettings) -> Result<(), CommandError> {
    store.update_settings(settings).map_err(CommandError::from)
}

pub fn cmd_change_master_password(store: &mut VaultStore, new_password: &str) -> Result<(), CommandError> {
    store
        .change_master_password(new_password)
        .map_err(CommandError::from)
}

pub fn cmd_settings(store: &VaultStore) -> Result<VaultSettings, CommandError> {
    let session = store.session().ok_or(CommandError::NoActiveVault)?;
    Ok(session.payload.settings.clone())
}

pub fn cmd_has_vault(store: &VaultStore) -> bool {
    store.has_vault()
}

/// First-run setup: generate a 12-word recovery phrase, store its seed hash
/// in settings, and wrap the master password under the seed in the
/// `keyman.recovery` sidecar so the phrase can restore access. The words are
/// displayed exactly once.
///
/// The sidecar is written before the settings hash is committed, and the
/// previous sidecar is restored if committing fails, so the vault never
/// advertises a phrase that the sidecar cannot actually serve.
pub fn cmd_setup_recovery_phrase(store: &mut VaultStore) -> Result<Vec<String>, CommandError> {
    if store.session().is_none() {
        return Err(CommandError::NoActiveVault);
    }
    let previous_settings = store.payload().unwrap().settings.clone();
    let previous_sidecar = store.read_recovery_sidecar_body();
    let had_sidecar = store.recovery_sidecar_exists();

    let mut settings = previous_settings.clone();
    let words = crate::recovery::attach_recovery_phrase(&mut settings);
    let seed = crate::recovery::seed(&words);

    if let Some(seed) = seed.as_ref() {
        if let Err(error) = store.write_recovery_sidecar(seed) {
            store.clear_recovery_sidecar();
            return Err(CommandError::from(error));
        }
    }
    if let Err(error) = store.update_settings(settings) {
        // Roll the sidecar back so settings and sidecar stay consistent.
        match previous_sidecar.as_deref() {
            Some(body) => {
                let _ = store.write_recovery_sidecar_body(body);
            }
            None if had_sidecar => store.clear_recovery_sidecar(),
            None => {}
        }
        return Err(CommandError::from(error));
    }
    Ok(words)
}

/// Unlock with a 12-word recovery phrase (spec: "the vault unlocks using
/// the phrase-derived credential"): unwrap the master password from the
/// seed-wrapped sidecar, falling back to the Swift-era direct seed
/// credential for vaults written by the Swift app. The phrase is validated
/// against the stored seed hash either way.
pub fn cmd_unlock_with_recovery(
    store: &mut VaultStore,
    words: &[String],
) -> Result<(), CommandError> {
    if words.len() != 12 {
        return Err(CommandError::InvalidIdentity);
    }
    let seed = crate::recovery::seed(words).ok_or(CommandError::InvalidIdentity)?;
    let seed_hash = crate::recovery::seed_hash(&seed);

    let mut credential = crate::recovery::master_password_from_seed(&seed);
    if let Some(wrapped) = store.read_recovery_sidecar() {
        if let Some(unwrapped) = crate::recovery::unwrap_master_password(&seed, &wrapped) {
            credential = unwrapped;
        }
    }

    // Validate the phrase against the stored seed hash BEFORE the vault is
    // ever decrypted into a live session. The vault is opened in a detached
    // read first, so a wrong phrase never exposes decrypted secrets or leaves
    // a session behind; only after the hash matches do we call `unlock`.
    let candidate = store
        .read_vault_payload(&credential)
        .map_err(|_| CommandError::InvalidIdentity)?;
    if candidate.0.settings.recovery_seed_hash.as_deref() != Some(seed_hash.as_slice()) {
        return Err(CommandError::InvalidIdentity);
    }
    // Acquire the lock before creating a live session, and release it if the
    // unlock unexpectedly fails so a failed attempt never leaks the lock.
    store.acquire_lock().map_err(CommandError::from)?;
    match store.unlock(&credential) {
        Ok(_) => Ok(()),
        Err(_) => {
            store.release_lock();
            Err(CommandError::InvalidIdentity)
        }
    }
}

// ---------------------------------------------------------------------------
// Credential editor save (task 4.6): the frontend edits secret-free rows;
// this boundary merges with stored values server-side ("leave empty to
// keep"), including Swift's duplicate detection with Add-Anyway / Merge.
// ---------------------------------------------------------------------------

#[derive(Debug, Clone, serde::Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct EditorApiKeyRow {
    /// Stable id of an existing row; `None` = new row.
    #[serde(default)]
    pub existing_id: Option<Uuid>,
    /// Display reference (trimmed; empty → None).
    pub reference: Option<String>,
    /// Replacement value; `None`/empty = keep stored value (existing rows)
    /// or reject (new rows).
    pub replacement_secret: Option<String>,
}

#[derive(Debug, Clone, serde::Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct EditorDraft {
    #[serde(default)]
    pub editing_item_id: Option<Uuid>,
    pub kind: String,
    pub title: String,
    pub account: String,
    pub notes: String,
    /// Editor-UI-only contract (simplify-editor-optional-fields): None means
    /// "keep stored tags" — an editor save without a tags UI must not wipe
    /// the stored list. Some(tags) replaces (an empty list clears).
    #[serde(default)]
    pub tags: Option<Vec<String>>,
    pub base_url: Option<String>,
    #[serde(default)]
    pub models: Vec<String>,
    #[serde(default)]
    pub api_key_rows: Vec<EditorApiKeyRow>,
    /// New/replace value for non-API-key kinds; empty = keep stored.
    #[serde(default)]
    pub primary_secret: Option<String>,
    #[serde(default)]
    pub totp_secret: Option<String>,
    #[serde(default)]
    pub totp_algorithm: Option<crate::schema::TotpAlgorithm>,
    /// Explicit signal that the user wants to clear the stored TOTP secret.
    /// Without this, an empty `totp_secret` means "leave empty to keep".
    #[serde(default)]
    pub totp_clear_requested: bool,
    #[serde(default)]
    pub is_favorite: bool,
}

#[derive(Debug, Clone, PartialEq, serde::Serialize)]
#[serde(rename_all = "camelCase")]
pub struct DuplicateInfo {
    pub existing_id: Uuid,
    pub existing_title: String,
    pub existing_account: String,
}

#[derive(Debug, Clone, PartialEq)]
pub enum SaveEditorOutcome {
    Saved,
    /// Same kind + normalized title + account exists; caller must confirm
    /// Add-Anyway or Merge (Swift parity).
    Duplicate(DuplicateInfo),
}

// The frontend contract is a JSON object: `{"saved": true}` on success or
// `{"duplicate": {...}}` when the caller must resolve a duplicate. A derived
// unit-variant enum would serialize `Saved` as the bare string "saved", which
// makes the frontend's `"duplicate" in outcome` check throw a TypeError.
impl serde::Serialize for SaveEditorOutcome {
    fn serialize<S: serde::Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
        use serde::ser::SerializeMap;
        let mut map = serializer.serialize_map(Some(1))?;
        match self {
            SaveEditorOutcome::Saved => map.serialize_entry("saved", &true)?,
            SaveEditorOutcome::Duplicate(info) => map.serialize_entry("duplicate", info)?,
        }
        map.end()
    }
}

#[derive(Debug, Clone, Copy, PartialEq, serde::Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum DuplicateResolution {
    /// Detect and report duplicates.
    Ask,
    /// Save as a new item anyway.
    AddAnyway,
    /// Merge the draft onto the existing item (keeps its identity).
    Merge,
}

impl EditorDraft {
    fn normalized_title(&self) -> String {
        self.title.trim().to_lowercase()
    }
    fn normalized_account(&self) -> String {
        self.account.trim().to_lowercase()
    }
}

fn editor_duplicate(
    store: &VaultStore,
    draft: &EditorDraft,
) -> Option<DuplicateInfo> {
    let session = store.session()?;
    let new_id = draft.editing_item_id.unwrap_or_else(Uuid::new_v4);
    session
        .payload
        .items
        .iter()
        .find(|i| {
            i.id != new_id
                && i.kind == draft.kind
                && i.title.trim().to_lowercase() == draft.normalized_title()
                && i.account.trim().to_lowercase() == draft.normalized_account()
        })
        .map(|i| DuplicateInfo {
            existing_id: i.id,
            existing_title: i.title.clone(),
            existing_account: i.account.clone(),
        })
}

pub fn cmd_save_editor(
    store: &mut VaultStore,
    draft: EditorDraft,
    resolution: DuplicateResolution,
) -> Result<SaveEditorOutcome, CommandError> {
    if store.session().is_none() {
        return Err(CommandError::NoActiveVault);
    }
    if draft.title.trim().is_empty() {
        return Err(CommandError::Engine("A name is required.".into()));
    }
    // Duplicate detection for new/renamed items (Swift parity).
    if resolution == DuplicateResolution::Ask {
        if let Some(dup) = editor_duplicate(store, &draft) {
            return Ok(SaveEditorOutcome::Duplicate(dup));
        }
    }

    let session = store.session().unwrap();
    let existing = draft
        .editing_item_id
        .and_then(|id| session.payload.items.iter().find(|i| i.id == id).cloned());

    // Build the API-key entries with stored values preserved for
    // empty replacements ("leave empty to keep").
    let mut api_keys: Vec<crate::schema::ApiKeyEntry> = Vec::new();
    for row in &draft.api_key_rows {
        let stored = row
            .existing_id
            .and_then(|id| {
                existing
                    .as_ref()
                    .and_then(|item| item.api_keys.as_ref())
                    .and_then(|keys| keys.iter().find(|k| k.id == id).cloned())
            });
        let secret = match (stored.as_ref(), row.replacement_secret.as_deref()) {
            // (existing key, new value) → replace; the stored secret is
            // deliberately unused here (it's superseded, and history keeps it).
            (Some(_stored), Some(r)) if !r.is_empty() => r.to_string(),
            (Some(stored), _) => stored.secret.clone(),
            (None, Some(r)) if !r.is_empty() => r.to_string(),
            (None, _) => {
                return Err(CommandError::Engine(
                    "A new key row needs a value.".into(),
                ))
            }
        };
        api_keys.push(crate::schema::ApiKeyEntry {
            id: row.existing_id.unwrap_or_else(Uuid::new_v4),
            reference: crate::schema::ApiKeyEntry::normalized_reference(row.reference.as_deref()),
            secret,
        });
    }

    let is_api_key = draft.kind == crate::schema::KIND_API_KEY;
    if is_api_key && api_keys.is_empty() && draft.api_key_rows.is_empty() {
        // Zero-key credentials are allowed (explicit empty), matching the
        // editor's ability to save an empty key list.
    }

    let now = crate::schema::IsoDate::now();
    let mut item = match existing.clone() {
        Some(item) => item,
        None => DefaultItem::default_item(),
    };
    // Merge resolution: build onto the existing duplicate target.
    let merge_target: Option<crate::schema::CredentialItem> = if resolution == DuplicateResolution::Merge {
        editor_duplicate(store, &draft).and_then(|dup| {
            store
                .session()
                .unwrap()
                .payload
                .items
                .iter()
                .find(|i| i.id == dup.existing_id)
                .cloned()
        })
    } else {
        None
    };
    if let Some(mut merged) = merge_target {
        merged.kind = draft.kind.clone();
        merged.title = draft.title.clone();
        merged.account = draft.account.clone();
        merged.notes = draft.notes.clone();
        merged.tags = draft.tags.clone().unwrap_or_else(|| merged.tags.clone());
        merged.base_url = draft.base_url.clone();
        merged.models = crate::schema::normalized_models(&draft.models, draft.base_url.as_deref().map(|_| None).flatten());
        merged.updated_at = now.clone();
        if is_api_key {
            if !draft.api_key_rows.is_empty() {
                let mirror = api_keys
                    .iter()
                    .find(|k| !k.secret.is_empty())
                    .map(|k| k.secret.clone());
                let previous_primary = merged.secret.clone();
                merged.api_keys = Some(api_keys.clone());
                merged.secret = mirror.or(previous_primary);
            }
            // When api_key_rows is empty, preserve existing keys (leave-empty-to-keep).
        } else {
            merged.secret = draft.primary_secret.clone().or(merged.secret.clone());
            if merged.secret.as_deref().map(|s| s.is_empty()).unwrap_or(false) {
                merged.secret = None;
            }
        }
        if draft.totp_clear_requested {
            merged.totp_secret = None;
        } else {
            merged.totp_secret = draft.totp_secret.clone().or(merged.totp_secret.clone());
        }
        merged.totp_algorithm = draft.totp_algorithm.unwrap_or(merged.totp_algorithm);
        merged.is_favorite = draft.is_favorite || merged.is_favorite;
        let secret_arg = merged.secret.clone().unwrap_or_default();
        store.upsert(merged, secret_arg).map_err(CommandError::from)?;
        return Ok(SaveEditorOutcome::Saved);
    }

    item.kind = draft.kind.clone();
    item.title = draft.title.trim().to_string();
    item.account = draft.account.clone();
    item.notes = draft.notes.clone();
    if let Some(tags) = draft.tags.clone() {
        item.tags = tags;
    } // None (editor has no tags UI): keep the stored tags untouched.
    item.base_url = draft.base_url.clone();
    item.models = crate::schema::normalized_models(&draft.models, None);
    item.updated_at = now;
    if is_api_key {
        if !draft.api_key_rows.is_empty() {
            item.api_keys = Some(api_keys);
            let mirror = item
                .api_keys
                .as_ref()
                .unwrap()
                .iter()
                .find(|k| !k.secret.is_empty())
                .map(|k| k.secret.clone());
            item.secret = mirror;
        }
        // When api_key_rows is empty on edit, preserve existing keys.
    } else {
        item.secret = draft.primary_secret.clone().or(item.secret.clone());
        if item.secret.as_deref().map(|s| s.is_empty()).unwrap_or(false) {
            item.secret = None;
        }
    }
    if draft.totp_clear_requested {
        item.totp_secret = None;
    } else {
        item.totp_secret = draft.totp_secret.clone().or(item.totp_secret.clone());
    }
    // None (editor has no TOTP UI): keep the stored algorithm — resetting it
    // to SHA-1 would silently break stored TOTP secrets (simplify-editor-optional-fields).
    if let Some(algorithm) = draft.totp_algorithm {
        item.totp_algorithm = algorithm;
    }
    item.is_favorite = draft.is_favorite;
    let secret_arg = item.secret.clone().unwrap_or_default();
    store.upsert(item, secret_arg).map_err(CommandError::from)?;
    Ok(SaveEditorOutcome::Saved)
}

/// Toggle the favorite flag on an item without touching secrets or keys.
pub fn cmd_toggle_favorite(store: &mut VaultStore, item_id: Uuid) -> Result<(), CommandError> {
    if store.session().is_none() {
        return Err(CommandError::NoActiveVault);
    }
    let session = store.session_mut().unwrap();
    let item = session
        .payload
        .items
        .iter_mut()
        .find(|i| i.id == item_id)
        .ok_or(CommandError::InvalidIdentity)?;
    item.is_favorite = !item.is_favorite;
    item.updated_at = crate::schema::IsoDate::now();
    session.payload.updated_at = crate::schema::IsoDate::now();
    store.save().map_err(CommandError::from)
}

trait DefaultItem {
    fn default_item() -> Self;
}
impl DefaultItem for crate::schema::CredentialItem {
    fn default_item() -> Self {
        use crate::schema::*;
        CredentialItem {
            id: Uuid::new_v4(),
            kind: KIND_API_KEY.to_string(),
            title: String::new(),
            account: String::new(),
            notes: String::new(),
            tags: vec![],
            base_url: None,
            model: None,
            models: vec![],
            api_keys: None,
            secret: None,
            secret_id: Uuid::new_v4().to_string(),
            created_at: IsoDate::now(),
            updated_at: IsoDate::now(),
            totp_secret: None,
            totp_algorithm: TotpAlgorithm::Sha1,
            is_favorite: false,
            last_viewed_at: None,
            last_copied_at: None,
            view_count: 0,
            copy_count: 0,
            secret_history: vec![],
        }
    }
}
