//! Secret-free public projection (task 3.1 / secret-privacy capability):
//! mirrors Swift `CredentialPublicDetails`. These types cross the Tauri IPC
//! boundary; they carry public key IDs + labels only, never secret values,
//! keychain accounts, or secret prefixes.

use crate::schema::{ApiKeyEntry, CredentialItem, KIND_API_KEY, KIND_NOTE};
use serde::Serialize;
use uuid::Uuid;

#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct PublicApiKeyEntry {
    pub id: Uuid,
    pub reference: Option<String>,
    pub label: String,
}

impl PublicApiKeyEntry {
    pub fn copy_accessibility_label(&self) -> String {
        format!("Copy {}", self.label)
    }
}

#[derive(Debug, Clone, PartialEq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct CredentialPublicDetails {
    pub id: Uuid,
    pub kind: String,
    pub title: String,
    pub account: String,
    pub base_url: Option<String>,
    pub models: Vec<String>,
    pub keys: Vec<PublicApiKeyEntry>,
    pub notes: String,
    pub tags: Vec<String>,
    pub created_at: String,
    pub updated_at: String,
    pub is_favorite: bool,
    pub view_count: i64,
    pub copy_count: i64,
    /// Secret-free TOTP metadata: whether a TOTP secret is stored.
    pub has_totp: bool,
    /// The stored TOTP algorithm as its wire string (e.g. "SHA-1").
    pub totp_algorithm: String,
}

impl From<&CredentialItem> for CredentialPublicDetails {
    fn from(item: &CredentialItem) -> Self {
        let entries: Vec<ApiKeyEntry> = match item.api_keys.as_deref() {
            Some(keys) => keys.to_vec(),
            None => item.normalized_api_keys().unwrap_or_default(),
        };
        CredentialPublicDetails {
            id: item.id,
            kind: item.kind.clone(),
            title: item.title.clone(),
            account: item.account.clone(),
            base_url: item.base_url.clone(),
            models: item.models.clone(),
            keys: entries
                .iter()
                .enumerate()
                .map(|(index, entry)| PublicApiKeyEntry {
                    id: entry.id,
                    reference: entry.reference.clone(),
                    label: entry.display_label(index + 1),
                })
                .collect(),
            notes: item.notes.clone(),
            tags: item.tags.clone(),
            created_at: item.created_at.0.clone(),
            updated_at: item.updated_at.0.clone(),
            is_favorite: item.is_favorite,
            view_count: item.view_count,
            copy_count: item.copy_count,
            has_totp: item.totp_secret.as_deref().map_or(false, |s| !s.is_empty()),
            totp_algorithm: item.totp_algorithm.as_str().to_string(),
        }
    }
}

impl CredentialPublicDetails {
    pub fn is_api_key(&self) -> bool {
        self.kind == KIND_API_KEY
    }

    pub fn has_usable_keys(&self) -> bool {
        !self.keys.is_empty()
    }

    /// Swift `secondarySummary`: "2 keys · 2 models" for API keys, the
    /// account / note text otherwise.
    pub fn secondary_summary(&self) -> String {
        if self.is_api_key() {
            let key_label = if self.keys.len() == 1 { "key" } else { "keys" };
            let model_label = if self.models.len() == 1 { "model" } else { "models" };
            return format!("{} {} · {} {}", self.keys.len(), key_label, self.models.len(), model_label);
        }
        if !self.account.is_empty() {
            return self.account.clone();
        }
        if self.kind == KIND_NOTE && !self.notes.is_empty() {
            return self.notes.clone();
        }
        String::new()
    }

    /// Public text mirrored in selection/accessibility inspection. Raw
    /// secrets and storage identifiers are deliberately absent.
    pub fn public_text(&self) -> String {
        let key_labels = self.keys.iter().map(|k| k.label.clone()).collect::<Vec<_>>().join(" ");
        [
            &self.title,
            &self.account,
            self.base_url.as_deref().unwrap_or(""),
            &self.models.join(" "),
            &key_labels,
            &self.notes,
            &self.tags.join(" "),
        ]
        .join(" ")
    }
}
