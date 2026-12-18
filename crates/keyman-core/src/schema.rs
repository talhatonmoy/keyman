//! Vault payload schema — mirrors Swift `KeyManCore` Codable rules exactly.
//!
//! Interchange contract (frozen): `VaultPayload` JSON with `CredentialItem`
//! custom coding (legacy tags-as-string, absent/empty `apiKeys` semantics,
//! models normalization, conditional encoding of non-default fields) and
//! `VaultSettings` custom coding with defaults.
//!
//! Dates are carried as ISO-8601 strings (Swift `.iso8601` strategy); they
//! are passed through verbatim so round-trips never mutate stored values.

use serde::{Deserialize, Serialize};
use uuid::Uuid;

pub use crate::date::IsoDate;

/// Vault settings carry `recoverySeedHash: Data?`. Swift's `Data` Codable
/// representation is a base64 string, so that is the canonical wire shape and
/// what Rust now writes.
///
/// Decoding must also accept the legacy JSON integer array that earlier Rust
/// builds wrote (a default `Vec<u8>`), otherwise every vault created before
/// this field was aligned fails to decode its settings and the vault becomes
/// unopenable — the password is correct, the payload is intact, and only the
/// settings block is rejected.
mod base64_opt {
    use base64::Engine as _;
    use serde::Deserialize;

    pub fn encode(bytes: &[u8]) -> String {
        base64::engine::general_purpose::STANDARD.encode(bytes)
    }

    pub fn deserialize<'de, D: serde::Deserializer<'de>>(
        deserializer: D,
    ) -> Result<Option<Vec<u8>>, D::Error> {
        // Accept null, the canonical base64 string, and the legacy array.
        let value = Option::<serde_json::Value>::deserialize(deserializer)?;
        match value {
            None | Some(serde_json::Value::Null) => Ok(None),
            Some(serde_json::Value::String(text)) => {
                if text.is_empty() {
                    return Ok(None);
                }
                base64::engine::general_purpose::STANDARD
                    .decode(text.as_bytes())
                    .map(Some)
                    .map_err(serde::de::Error::custom)
            }
            Some(serde_json::Value::Array(items)) => {
                let mut bytes = Vec::with_capacity(items.len());
                for item in items {
                    let byte = item
                        .as_u64()
                        .filter(|value| *value <= u8::MAX as u64)
                        .ok_or_else(|| {
                            serde::de::Error::custom("recoverySeedHash array must hold bytes")
                        })?;
                    bytes.push(byte as u8);
                }
                Ok(Some(bytes))
            }
            Some(_) => Err(serde::de::Error::custom(
                "recoverySeedHash must be a base64 string or a byte array",
            )),
        }
    }
}

/// Built-in credential kinds (legacy `CredentialKind`).
pub const KIND_API_KEY: &str = "API Keys";
pub const KIND_PASSWORD: &str = "Passwords";
pub const KIND_NOTE: &str = "Notes";

pub fn built_in_categories() -> Vec<String> {
    vec![
        KIND_API_KEY.to_string(),
        KIND_PASSWORD.to_string(),
        KIND_NOTE.to_string(),
    ]
}

// ---------------------------------------------------------------------------
// APIKeyEntry
// ---------------------------------------------------------------------------

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ApiKeyEntry {
    pub id: Uuid,
    /// Optional user-supplied label; `None` for unnamed keys.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub reference: Option<String>,
    pub secret: String,
}

impl ApiKeyEntry {
    /// Swift `normalizedReference`: trimmed, empty → None.
    pub fn normalized_reference(value: Option<&str>) -> Option<String> {
        let trimmed = value?.trim();
        if trimmed.is_empty() {
            None
        } else {
            Some(trimmed.to_string())
        }
    }

    /// Swift `displayLabel(position:)`.
    pub fn display_label(&self, position: usize) -> String {
        match &self.reference {
            Some(r) => r.clone(),
            None => format!("Key {position}"),
        }
    }
}

// ---------------------------------------------------------------------------
// SecretEntry / SecretID
// ---------------------------------------------------------------------------

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SecretEntry {
    pub secret: String,
    pub changed_at: IsoDate,
}

// ---------------------------------------------------------------------------
// TOTP / sort / theme enums (raw values mirror Swift)
// ---------------------------------------------------------------------------

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum TotpAlgorithm {
    #[serde(rename = "SHA-1")]
    Sha1,
    #[serde(rename = "SHA-256")]
    Sha256,
    #[serde(rename = "SHA-512")]
    Sha512,
}

impl Default for TotpAlgorithm {
    fn default() -> Self {
        TotpAlgorithm::Sha1
    }
}

impl TotpAlgorithm {
    /// Wire string form, matching the serde renames.
    pub fn as_str(&self) -> &'static str {
        match self {
            TotpAlgorithm::Sha1 => "SHA-1",
            TotpAlgorithm::Sha256 => "SHA-256",
            TotpAlgorithm::Sha512 => "SHA-512",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum SortOrder {
    #[serde(rename = "updatedAtDesc")]
    UpdatedAtDesc,
    #[serde(rename = "nameAsc")]
    NameAsc,
    #[serde(rename = "nameDesc")]
    NameDesc,
    #[serde(rename = "createdAtDesc")]
    CreatedAtDesc,
    #[serde(rename = "mostUsed")]
    MostUsed,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum ThemeMode {
    #[serde(rename = "System")]
    System,
    #[serde(rename = "Light")]
    Light,
    #[serde(rename = "Dark")]
    Dark,
}

// ---------------------------------------------------------------------------
// VaultSettings
// ---------------------------------------------------------------------------

#[derive(Debug, Clone, PartialEq)]
pub struct VaultSettings {
    pub backup_folder_path: Option<String>,
    pub auto_lock_seconds: i64,
    pub clipboard_clear_seconds: i64,
    pub custom_categories: Vec<String>,
    pub sort_order: SortOrder,
    /// Swift `Data` — base64 in JSON.
    pub recovery_seed_hash: Option<Vec<u8>>,
    pub breach_check_enabled: bool,
    pub last_breach_check: Option<IsoDate>,
    pub icloud_sync_enabled: bool,
    pub touch_id_enabled: bool,
    pub theme_mode: ThemeMode,
}

impl Default for VaultSettings {
    fn default() -> Self {
        Self::defaults()
    }
}

impl VaultSettings {
    pub fn defaults() -> Self {
        VaultSettings {
            backup_folder_path: None,
            auto_lock_seconds: 600,
            clipboard_clear_seconds: 30,
            custom_categories: built_in_categories(),
            sort_order: SortOrder::UpdatedAtDesc,
            recovery_seed_hash: None,
            breach_check_enabled: false,
            last_breach_check: None,
            icloud_sync_enabled: false,
            touch_id_enabled: false,
            theme_mode: ThemeMode::System,
        }
    }
}

mod settings_serde {
    use super::*;
    use serde::ser::SerializeMap;

    #[derive(Deserialize)]
    #[serde(rename_all = "camelCase")]
    struct Raw {
        backup_folder_path: Option<String>,
        #[serde(default = "d600")]
        auto_lock_seconds: i64,
        #[serde(default = "d30")]
        clipboard_clear_seconds: i64,
        custom_categories: Option<Vec<String>>,
        sort_order: Option<SortOrder>,
        #[serde(default, with = "base64_opt")]
        recovery_seed_hash: Option<Vec<u8>>,
        #[serde(default)]
        breach_check_enabled: bool,
        last_breach_check: Option<IsoDate>,
        #[serde(default)]
        icloud_sync_enabled: bool,
        #[serde(default)]
        touch_id_enabled: bool,
        theme_mode: Option<ThemeMode>,
    }
    fn d600() -> i64 { 600 }
    fn d30() -> i64 { 30 }

    impl<'de> Deserialize<'de> for VaultSettings {
        fn deserialize<D: serde::Deserializer<'de>>(d: D) -> Result<Self, D::Error> {
            let raw = Raw::deserialize(d)?;
            Ok(VaultSettings {
                backup_folder_path: raw.backup_folder_path,
                auto_lock_seconds: raw.auto_lock_seconds,
                clipboard_clear_seconds: raw.clipboard_clear_seconds,
                custom_categories: raw.custom_categories.unwrap_or_else(built_in_categories),
                sort_order: raw.sort_order.unwrap_or(SortOrder::UpdatedAtDesc),
                recovery_seed_hash: raw.recovery_seed_hash,
                breach_check_enabled: raw.breach_check_enabled,
                last_breach_check: raw.last_breach_check,
                icloud_sync_enabled: raw.icloud_sync_enabled,
                touch_id_enabled: raw.touch_id_enabled,
                theme_mode: raw.theme_mode.unwrap_or(ThemeMode::System),
            })
        }
    }

    impl Serialize for VaultSettings {
        fn serialize<S: serde::Serializer>(&self, s: S) -> Result<S::Ok, S::Error> {
            // Mirrors Swift's conditional encoding: defaults are omitted.
            let mut map = s.serialize_map(None)?;
            if let Some(p) = &self.backup_folder_path {
                map.serialize_entry("backupFolderPath", p)?;
            }
            map.serialize_entry("autoLockSeconds", &self.auto_lock_seconds)?;
            map.serialize_entry("clipboardClearSeconds", &self.clipboard_clear_seconds)?;
            map.serialize_entry("customCategories", &self.custom_categories)?;
            if self.sort_order != SortOrder::UpdatedAtDesc {
                map.serialize_entry("sortOrder", &self.sort_order)?;
            }
            if let Some(h) = &self.recovery_seed_hash {
                map.serialize_entry("recoverySeedHash", &base64_opt::encode(h))?;
            }
            if self.breach_check_enabled {
                map.serialize_entry("breachCheckEnabled", &self.breach_check_enabled)?;
            }
            if let Some(t) = &self.last_breach_check {
                map.serialize_entry("lastBreachCheck", t)?;
            }
            if self.icloud_sync_enabled {
                map.serialize_entry("icloudSyncEnabled", &self.icloud_sync_enabled)?;
            }
            if self.touch_id_enabled {
                map.serialize_entry("touchIDEnabled", &self.touch_id_enabled)?;
            }
            if self.theme_mode != ThemeMode::System {
                map.serialize_entry("themeMode", &self.theme_mode)?;
            }
            map.end()
        }
    }
}

// ---------------------------------------------------------------------------
// CredentialItem
// ---------------------------------------------------------------------------

#[derive(Debug, Clone, PartialEq)]
pub struct CredentialItem {
    pub id: Uuid,
    pub kind: String,
    pub title: String,
    pub account: String,
    pub notes: String,
    pub tags: Vec<String>,
    pub base_url: Option<String>,
    pub model: Option<String>,
    pub models: Vec<String>,
    /// None = legacy/absent; Some(vec) = canonical (empty allowed).
    pub api_keys: Option<Vec<ApiKeyEntry>>,
    pub secret: Option<String>,
    pub secret_id: String,
    pub created_at: IsoDate,
    pub updated_at: IsoDate,
    pub totp_secret: Option<String>,
    pub totp_algorithm: TotpAlgorithm,
    pub is_favorite: bool,
    pub last_viewed_at: Option<IsoDate>,
    pub last_copied_at: Option<IsoDate>,
    pub view_count: i64,
    pub copy_count: i64,
    pub secret_history: Vec<SecretEntry>,
}

/// Swift `CredentialItem.normalizedModels(values, legacyModel:)`.
pub fn normalized_models(values: &[String], legacy_model: Option<&str>) -> Vec<String> {
    let mut seen = std::collections::HashSet::new();
    let mut result = Vec::new();
    for value in values.iter().map(|s| s.as_str()).chain([legacy_model.unwrap_or("")]) {
        let trimmed = value.trim();
        if !trimmed.is_empty() && seen.insert(trimmed.to_string()) {
            result.push(trimmed.to_string());
        }
    }
    result
}

impl CredentialItem {
    /// Swift `normalizedAPIKeys()`: canonical wins (even explicit empty);
    /// otherwise a legacy non-empty `secret` on an API-key item becomes a
    /// single entry reusing a UUID-form `secretID`.
    pub fn normalized_api_keys(&self) -> Option<Vec<ApiKeyEntry>> {
        if let Some(keys) = &self.api_keys {
            return Some(keys.clone());
        }
        if self.kind == KIND_API_KEY {
            if let Some(secret) = &self.secret {
                if !secret.is_empty() {
                    let legacy_id = Uuid::parse_str(&self.secret_id).unwrap_or_else(|_| Uuid::new_v4());
                    return Some(vec![ApiKeyEntry {
                        id: legacy_id,
                        reference: None,
                        secret: secret.clone(),
                    }]);
                }
            }
        }
        None
    }

    /// Swift `searchableText`.
    pub fn searchable_text(&self) -> String {
        let tag_text = self.tags.join(" ");
        let model_text = self
            .model
            .as_deref()
            .unwrap_or("")
            .to_string()
            + " "
            + &self.models.join(" ");
        let key_reference_text = self
            .api_keys
            .as_deref()
            .unwrap_or(&[])
            .iter()
            .filter_map(|k| k.reference.clone())
            .collect::<Vec<_>>()
            .join(" ");
        [
            &self.kind,
            &self.title,
            &self.account,
            &self.notes,
            &tag_text,
            self.base_url.as_deref().unwrap_or(""),
            &model_text,
            &key_reference_text,
        ]
        .join(" ")
        .to_lowercase()
    }
}

mod item_serde {
    use super::*;
    use serde::ser::SerializeMap;

    impl<'de> Deserialize<'de> for CredentialItem {
        fn deserialize<D: serde::Deserializer<'de>>(d: D) -> Result<Self, D::Error> {
            let value = serde_json::Value::deserialize(d)?;
            let mut map: serde_json::Map<String, serde_json::Value> = match value {
                serde_json::Value::Object(m) => m,
                _ => return Err(D::Error::custom("credential item must be an object")),
            };
            use serde::de::Error as _;

            fn str_field(
                map: &mut serde_json::Map<String, serde_json::Value>,
                key: &str,
            ) -> Result<String, String> {
                match map.remove(key) {
                    Some(serde_json::Value::String(s)) => Ok(s),
                    Some(_) => Err(format!("expected string for {key}")),
                    None => Err(format!("missing {key}")),
                }
            }
            fn opt_str(
                map: &mut serde_json::Map<String, serde_json::Value>,
                key: &str,
            ) -> Result<Option<String>, String> {
                match map.remove(key) {
                    Some(serde_json::Value::String(s)) => Ok(Some(s)),
                    Some(serde_json::Value::Null) => Ok(None),
                    None => Ok(None),
                    Some(_) => Err(format!("expected {key} string")),
                }
            }
            fn iso(
                map: &mut serde_json::Map<String, serde_json::Value>,
                key: &str,
            ) -> Result<IsoDate, String> {
                Ok(IsoDate(str_field(map, key)?))
            }
            fn opt_iso(
                map: &mut serde_json::Map<String, serde_json::Value>,
                key: &str,
            ) -> Result<Option<IsoDate>, String> {
                Ok(match map.remove(key) {
                    Some(serde_json::Value::String(s)) => Some(IsoDate(s)),
                    _ => None,
                })
            }
            fn int(
                map: &mut serde_json::Map<String, serde_json::Value>,
                key: &str,
            ) -> Result<i64, String> {
                Ok(match map.remove(key) {
                    Some(serde_json::Value::Number(n)) => n
                        .as_i64()
                        .ok_or_else(|| format!("expected int for {key}"))?,
                    _ => 0,
                })
            }

            let id = Uuid::parse_str(&str_field(&mut map, "id").map_err(D::Error::custom)?)
                .map_err(|e| D::Error::custom(format!("bad id: {e}")))?;
            let kind = str_field(&mut map, "kind").map_err(D::Error::custom)?;
            let title = str_field(&mut map, "title").map_err(D::Error::custom)?;
            let account = str_field(&mut map, "account").map_err(D::Error::custom)?;
            let notes = str_field(&mut map, "notes").map_err(D::Error::custom)?;

            // Tags: [String] or legacy comma-separated String; absent → [].
            let tags = match map.remove("tags") {
                Some(serde_json::Value::Array(a)) => {
                    let mut out = Vec::new();
                    for v in a {
                        if let serde_json::Value::String(s) = v {
                            out.push(s);
                        }
                    }
                    out
                }
                Some(serde_json::Value::String(s)) => s
                    .split(',')
                    .map(|p| p.trim().to_string())
                    .filter(|p| !p.is_empty())
                    .collect(),
                _ => Vec::new(),
            };

            let base_url = opt_str(&mut map, "baseURL").map_err(D::Error::custom)?;
            let model = opt_str(&mut map, "model").map_err(D::Error::custom)?;
            let models_raw = match map.remove("models") {
                Some(serde_json::Value::Array(a)) => a
                    .into_iter()
                    .filter_map(|v| if let serde_json::Value::String(s) = v { Some(s) } else { None })
                    .collect::<Vec<_>>(),
                _ => Vec::new(),
            };
            let models = normalized_models(&models_raw, model.as_deref());

            // Canonical apiKeys wins whenever the key is present; explicit
            // null decodes as None (legacy), explicit [] as Some([]).
            let api_keys = match map.remove("apiKeys") {
                Some(serde_json::Value::Null) => None,
                Some(serde_json::Value::Array(a)) => {
                    let entries: Result<Vec<ApiKeyEntry>, String> = a
                        .into_iter()
                        .map(|v| {
                            serde_json::from_value(v)
                                .map_err(|e| format!("bad apiKeys entry: {e}"))
                        })
                        .collect();
                    Some(entries.map_err(D::Error::custom)?)
                }
                Some(_) => return Err(D::Error::custom("apiKeys must be array or null")),
                None => None,
            };

            let secret = opt_str(&mut map, "secret").map_err(D::Error::custom)?;
            let secret_id = str_field(&mut map, "secretID").map_err(D::Error::custom)?;
            let created_at = iso(&mut map, "createdAt").map_err(D::Error::custom)?;
            let updated_at = iso(&mut map, "updatedAt").map_err(D::Error::custom)?;
            let totp_secret = opt_str(&mut map, "totpSecret").map_err(D::Error::custom)?;
            let totp_algorithm = match map.remove("totpAlgorithm") {
                Some(v) => serde_json::from_value::<TotpAlgorithm>(v)
                    .map_err(|e| D::Error::custom(format!("bad totpAlgorithm: {e}")))?,
                None => TotpAlgorithm::Sha1,
            };
            let is_favorite = match map.remove("isFavorite") {
                Some(serde_json::Value::Bool(b)) => b,
                _ => false,
            };
            let last_viewed_at = opt_iso(&mut map, "lastViewedAt").map_err(D::Error::custom)?;
            let last_copied_at = opt_iso(&mut map, "lastCopiedAt").map_err(D::Error::custom)?;
            let view_count = int(&mut map, "viewCount").map_err(D::Error::custom)?;
            let copy_count = int(&mut map, "copyCount").map_err(D::Error::custom)?;
            let secret_history = match map.remove("secretHistory") {
                Some(serde_json::Value::Array(a)) => {
                    let entries: Result<Vec<SecretEntry>, String> = a
                        .into_iter()
                        .map(|v| {
                            serde_json::from_value(v)
                                .map_err(|e| format!("bad secretHistory entry: {e}"))
                        })
                        .collect();
                    entries.map_err(D::Error::custom)?
                }
                _ => Vec::new(),
            };

            Ok(CredentialItem {
                id,
                kind,
                title,
                account,
                notes,
                tags,
                base_url,
                model,
                models,
                api_keys,
                secret,
                secret_id,
                created_at,
                updated_at,
                totp_secret,
                totp_algorithm,
                is_favorite,
                last_viewed_at,
                last_copied_at,
                view_count,
                copy_count,
                secret_history,
            })
        }
    }

    impl Serialize for CredentialItem {
        fn serialize<S: serde::Serializer>(&self, s: S) -> Result<S::Ok, S::Error> {
            // Mirrors Swift's conditional encoding: non-defaults only.
            let mut map = s.serialize_map(None)?;
            map.serialize_entry("id", &self.id.to_string())?;
            map.serialize_entry("kind", &self.kind)?;
            map.serialize_entry("title", &self.title)?;
            map.serialize_entry("account", &self.account)?;
            map.serialize_entry("notes", &self.notes)?;
            map.serialize_entry("tags", &self.tags)?;
            if let Some(b) = &self.base_url {
                map.serialize_entry("baseURL", b)?;
            }
            if let Some(m) = &self.model {
                map.serialize_entry("model", m)?;
            }
            if !self.models.is_empty() {
                map.serialize_entry("models", &self.models)?;
            }
            if let Some(keys) = &self.api_keys {
                map.serialize_entry("apiKeys", keys)?;
            }
            if let Some(sec) = &self.secret {
                map.serialize_entry("secret", sec)?;
            }
            map.serialize_entry("secretID", &self.secret_id)?;
            map.serialize_entry("createdAt", &self.created_at)?;
            map.serialize_entry("updatedAt", &self.updated_at)?;
            if let Some(t) = &self.totp_secret {
                map.serialize_entry("totpSecret", t)?;
            }
            if self.totp_algorithm != TotpAlgorithm::Sha1 {
                map.serialize_entry("totpAlgorithm", &self.totp_algorithm)?;
            }
            if self.is_favorite {
                map.serialize_entry("isFavorite", &self.is_favorite)?;
            }
            if let Some(t) = &self.last_viewed_at {
                map.serialize_entry("lastViewedAt", t)?;
            }
            if let Some(t) = &self.last_copied_at {
                map.serialize_entry("lastCopiedAt", t)?;
            }
            if self.view_count > 0 {
                map.serialize_entry("viewCount", &self.view_count)?;
            }
            if self.copy_count > 0 {
                map.serialize_entry("copyCount", &self.copy_count)?;
            }
            if !self.secret_history.is_empty() {
                map.serialize_entry("secretHistory", &self.secret_history)?;
            }
            map.end()
        }
    }
}

// ---------------------------------------------------------------------------
// VaultPayload / backup payloads
// ---------------------------------------------------------------------------

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct VaultPayload {
    pub version: i64,
    pub created_at: IsoDate,
    pub updated_at: IsoDate,
    pub items: Vec<CredentialItem>,
    pub settings: VaultSettings,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct BackupSecret {
    #[serde(rename = "itemID")]
    pub item_id: Uuid,
    pub secret: String,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BackupPayload {
    pub version: i64,
    pub exported_at: IsoDate,
    pub vault: VaultPayload,
    pub secrets: Vec<BackupSecret>,
}
