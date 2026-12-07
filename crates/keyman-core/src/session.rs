//! Unlocked vault session: in-memory payload plus the operation surface
//! mirroring Swift `VaultStore` (secret resolution boundary, CRUD, settings).
//! Persistence/locking live in `store`/`lockfile` modules; this module owns
//! payload state and semantics.

use crate::schema::*;
use uuid::Uuid;

#[derive(Debug, thiserror::Error)]
pub enum SessionError {
    #[error("No vault is currently unlocked.")]
    NoActiveVault,
    #[error("The requested secret is missing.")]
    SecretMissing,
    #[error("The requested credential was not found.")]
    CredentialNotFound,
}

#[derive(Debug, Clone, PartialEq)]
pub struct VaultSession {
    pub payload: VaultPayload,
}

impl VaultSession {
    pub fn new(payload: VaultPayload) -> Self {
        VaultSession { payload }
    }

    fn item(&self, item_id: Uuid) -> Option<&CredentialItem> {
        self.payload.items.iter().find(|i| i.id == item_id)
    }

    /// Swift `secret(for:)` — first stored key / legacy secret fallback.
    pub fn secret_for_item(&self, item_id: Uuid) -> Result<String, SessionError> {
        let item = self.item(item_id).ok_or(SessionError::SecretMissing)?;
        if item.kind == KIND_API_KEY {
            if let Some(keys) = &item.api_keys {
                if let Some(first) = keys.iter().find(|k| !k.secret.is_empty()) {
                    return Ok(first.secret.clone());
                }
            }
        }
        if let Some(secret) = &item.secret {
            if !secret.is_empty() {
                return Ok(secret.clone());
            }
        }
        Err(SessionError::SecretMissing)
    }

    /// Swift `secret(for: keyID:)` — the operational boundary: resolve one
    /// specific stored key by credential/key identity. Invalid combinations
    /// error rather than returning another credential's value.
    pub fn secret(&self, item_id: Uuid, key_id: Uuid) -> Result<String, SessionError> {
        let item = self
            .item(item_id)
            .ok_or(SessionError::SecretMissing)?;
        if item.kind != KIND_API_KEY {
            return Err(SessionError::SecretMissing);
        }
        let keys: Vec<ApiKeyEntry> = match &item.api_keys {
            Some(keys) => keys.clone(),
            None => item.normalized_api_keys().unwrap_or_default(),
        };
        let entry = keys
            .iter()
            .find(|k| k.id == key_id && !k.secret.is_empty())
            .ok_or(SessionError::SecretMissing)?;
        Ok(entry.secret.clone())
    }

    /// Swift `upsertAPIKeys(item:keys:)` — replace canonical entries and
    /// mirror the first key into the legacy `secret` field.
    pub fn upsert_api_keys(&mut self, item_id: Uuid, keys: Vec<ApiKeyEntry>) -> Result<(), SessionError> {
        let item = self
            .payload
            .items
            .iter_mut()
            .find(|i| i.id == item_id)
            .ok_or(SessionError::CredentialNotFound)?;
        let previous_primary_secret = item
            .secret
            .clone();
        item.api_keys = Some(keys.clone());
        item.secret = keys
            .iter()
            .find(|k| !k.secret.is_empty())
            .map(|k| k.secret.clone());
        item.updated_at = IsoDate::now();
        // Record the previous primary secret as history, matching Swift.
        if let Some(previous) = &previous_primary_secret {
            if item.secret.as_deref() != Some(previous.as_str()) {
                let already = item
                    .secret_history
                    .iter()
                    .any(|h| h.secret == *previous);
                if !already {
                    item.secret_history.push(SecretEntry {
                        secret: previous.clone(),
                        changed_at: IsoDate::now(),
                    });
                }
            }
        }
        self.payload.updated_at = IsoDate::now();
        Ok(())
    }

    /// Upsert a whole item by id (create when absent), mirroring the Swift
    /// `upsert` semantics: history entries recorded on secret change.
    pub fn upsert_item(&mut self, mut item: CredentialItem) {
        item.models = normalized_models(&item.models, item.model.as_deref());
        match self.payload.items.iter().position(|i| i.id == item.id) {
            Some(index) => {
                let old = &self.payload.items[index];
                if item.secret.is_some()
                    && old.secret.is_some()
                    && item.secret != old.secret
                {
                    let previous = old.secret.clone().unwrap();
                    let already = item
                        .secret_history
                        .iter()
                        .any(|h| h.secret == previous);
                    if !already {
                        item.secret_history.push(SecretEntry {
                            secret: previous,
                            changed_at: IsoDate::now(),
                        });
                    }
                }
                // Preserve stored values the upsert left unspecified.
                if item.secret.is_none() {
                    item.secret = old.secret.clone();
                }
                if item.api_keys.is_none() {
                    item.api_keys = old.api_keys.clone();
                }
                if item.secret_id.is_empty() {
                    item.secret_id = old.secret_id.clone();
                }
                if item.created_at.as_str().is_empty() {
                    item.created_at = old.created_at.clone();
                }
                self.payload.items[index] = item;
            }
            None => self.payload.items.push(item),
        }
        self.payload.updated_at = IsoDate::now();
    }

    /// Swift `delete(_ item:)`.
    pub fn delete_item(&mut self, item_id: Uuid) {
        self.payload.items.retain(|i| i.id != item_id);
        self.payload.updated_at = IsoDate::now();
    }

    /// Swift `updateSettings`.
    pub fn update_settings(&mut self, settings: VaultSettings) {
        self.payload.settings = settings;
        self.payload.updated_at = IsoDate::now();
    }
}
