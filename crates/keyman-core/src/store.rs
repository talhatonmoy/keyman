//! Vault persistence (tasks 2.5/2.7): create/unlock/save/upsert/delete/
//! settings/re-key with atomic writes, backup rotation, and `.keymanbackup`
//! export/import — mirroring Swift `VaultStore` semantics.

use crate::envelope;
use crate::lockfile;
use crate::schema::*;
use crate::session::VaultSession;
use std::path::{Path, PathBuf};

#[derive(Debug, thiserror::Error)]
pub enum StoreError {
    #[error("No unlocked vault is available.")]
    NoActiveVault,
    #[error("Use a master password with at least 8 characters.")]
    WeakMasterPassword,
    #[error("No secret is stored for this item. Re-enter it or import a backup.")]
    SecretMissing,
    #[error("KeyMan is already running with an unlocked vault.")]
    VaultInUse,
    #[error("A stale lock file was found. The previous instance may have crashed.")]
    StaleLockFile,
    #[error(transparent)]
    Envelope(#[from] envelope::EnvelopeError),
    #[error(transparent)]
    Session(#[from] crate::session::SessionError),
    #[error("Vault file I/O failed: {0}")]
    Io(String),
}

impl From<std::io::Error> for StoreError {
    fn from(e: std::io::Error) -> Self {
        StoreError::Io(e.to_string())
    }
}

impl From<serde_json::Error> for StoreError {
    fn from(e: serde_json::Error) -> Self {
        StoreError::Io(format!("vault payload decode: {e}"))
    }
}

/// Application support directory (Swift `appSupportDirectory`, with the
/// same `KEYMAN_APP_SUPPORT` test override).
pub fn app_support_directory() -> PathBuf {
    if let Ok(override_dir) = std::env::var("KEYMAN_APP_SUPPORT") {
        if !override_dir.is_empty() {
            return PathBuf::from(override_dir).join("KeyMan");
        }
    }
    let home = std::env::var("HOME").unwrap_or_default();
    if home.is_empty() {
        return PathBuf::from("KeyMan");
    }
    if cfg!(target_os = "macos") {
        PathBuf::from(home).join("Library/Application Support/KeyMan")
    } else {
        // XDG data home (Linux) / local AppData convention elsewhere.
        let xdg = std::env::var("XDG_DATA_HOME").unwrap_or_default();
        if !xdg.is_empty() {
            PathBuf::from(xdg).join("KeyMan")
        } else if cfg!(windows) {
            PathBuf::from(home).join("AppData/Local/KeyMan")
        } else {
            PathBuf::from(home).join(".local/share/KeyMan")
        }
    }
}

impl Default for VaultStore {
    fn default() -> Self {
        VaultStore::new()
    }
}

pub struct VaultStore {
    pub vault_path: PathBuf,
    pub lock_path: PathBuf,
    session: Option<VaultSession>,
    password: Option<String>,
    cached_key: Option<[u8; 32]>,
    cached_salt: Option<Vec<u8>>,
    last_activity: Option<std::time::Instant>,
}

impl VaultStore {
    /// Note user interaction (heartbeat) for the auto-lock idle timer.
    pub fn note_activity(&mut self) {
        self.last_activity = Some(std::time::Instant::now());
    }

    /// True when the configured idle period elapsed with no interaction and
    /// the engine should auto-lock (clearing in-memory secrets). A
    /// non-positive `auto_lock_seconds` disables the timer.
    pub fn should_auto_lock(&self) -> bool {
        let seconds = match self.session.as_ref() {
            Some(s) => s.payload.settings.auto_lock_seconds,
            None => return false,
        };
        if seconds <= 0 {
            return false;
        }
        match self.last_activity {
            Some(at) => at.elapsed().as_secs() >= seconds as u64,
            // Unlocked without a recorded activity stamp counts from unlock.
            None => self.session.is_some(),
        }
    }

    /// Auto-lock when the idle period elapsed: clears in-memory secret
    /// state (session, password, cached key) and releases the lock file.
    /// Returns true when the lock fired.
    pub fn auto_lock_if_idle(&mut self) -> bool {
        if !self.should_auto_lock() {
            return false;
        }
        self.lock();
        true
    }
}

impl VaultStore {
    pub fn new() -> VaultStore {
        let dir = app_support_directory();
        VaultStore {
            vault_path: dir.join("keyman.vault"),
            lock_path: dir.join("keyman.lock"),
            session: None,
            password: None,
            cached_key: None,
            cached_salt: None,
            last_activity: None,
        }
    }

    /// Store rooted at an explicit directory (tests, custom vault locations).
    pub fn with_support_dir(dir: impl AsRef<Path>) -> VaultStore {
        let dir = dir.as_ref().join("KeyMan");
        VaultStore {
            vault_path: dir.join("keyman.vault"),
            lock_path: dir.join("keyman.lock"),
            session: None,
            password: None,
            cached_key: None,
            cached_salt: None,
            last_activity: None,
        }
    }

    /// Store rooted directly at a vault file path (fixture loading).
    pub fn with_vault_path(vault_path: impl Into<PathBuf>) -> VaultStore {
        let vault_path = vault_path.into();
        let lock_path = vault_path.with_file_name("keyman.lock");
        VaultStore {
            vault_path,
            lock_path,
            session: None,
            password: None,
            cached_key: None,
            cached_salt: None,
            last_activity: None,
        }
    }

    pub fn has_vault(&self) -> bool {
        self.vault_path.exists()
    }

    pub fn is_unlocked(&self) -> bool {
        self.session.is_some()
    }

    pub fn payload(&self) -> Option<&VaultPayload> {
        self.session.as_ref().map(|s| &s.payload)
    }

    pub fn session(&self) -> Option<&VaultSession> {
        self.session.as_ref()
    }

    pub fn session_mut(&mut self) -> Option<&mut VaultSession> {
        self.session.as_mut()
    }

    // -- Lock coordination --------------------------------------------------

    pub fn acquire_lock(&self) -> Result<(), StoreError> {
        lockfile::acquire(&self.lock_path).map_err(map_lock)
    }

    pub fn break_stale_lock(&self) -> Result<(), StoreError> {
        lockfile::break_stale(&self.lock_path).map_err(map_lock)
    }

    pub fn release_lock(&self) {
        lockfile::release(&self.lock_path);
    }

    // -- Recovery sidecar --------------------------------------------------------
    //
    // `keyman.recovery` next to the vault: the master password wrapped
    // (AES-GCM) under the recovery-seed key, so a 12-word phrase can restore
    // access although the vault envelope accepts exactly one password. The
    // payload schema stays frozen; the sidecar is engine metadata.

    fn recovery_sidecar_path(&self) -> PathBuf {
        self.vault_path.with_file_name("keyman.recovery")
    }

    pub fn write_recovery_sidecar(&self, seed: &[u8]) -> Result<(), StoreError> {
        let password = self
            .password
            .as_deref()
            .ok_or(StoreError::NoActiveVault)?;
        let wrapped = crate::recovery::wrap_master_password(seed, password);
        let wrapped_seed = crate::recovery::wrap_seed_with_password(seed, password)
            .ok_or_else(|| StoreError::Io("could not wrap the recovery seed".into()))?;
        let body = serde_json::json!({
            "wrappedMasterPassword": wrapped,
            "wrappedSeed": wrapped_seed,
        })
        .to_string();
        lockfile::atomic_write(&self.recovery_sidecar_path(), body.as_bytes())?;
        Ok(())
    }

    /// Seed wrapping written by `write_recovery_sidecar`, recoverable only
    /// with the master password that was current at write time. Used to
    /// re-wrap the recovery sidecar when the master password changes.
    pub fn read_recovery_seed(&self, master_password: &str) -> Option<Vec<u8>> {
        let body = std::fs::read_to_string(self.recovery_sidecar_path()).ok()?;
        let parsed: serde_json::Value = serde_json::from_str(&body).ok()?;
        let wrapped = parsed.get("wrappedSeed")?.as_str()?;
        crate::recovery::unwrap_seed_with_password(wrapped, master_password)
    }

    pub fn read_recovery_sidecar(&self) -> Option<String> {
        let body = std::fs::read_to_string(self.recovery_sidecar_path()).ok()?;
        let parsed: serde_json::Value = serde_json::from_str(&body).ok()?;
        parsed
            .get("wrappedMasterPassword")?
            .as_str()
            .map(|s| s.to_string())
    }

    /// Raw sidecar contents, used to restore the previous sidecar if a
    /// recovery setup fails halfway through.
    pub fn read_recovery_sidecar_body(&self) -> Option<String> {
        std::fs::read_to_string(self.recovery_sidecar_path()).ok()
    }

    /// Restore a previously captured sidecar body (rollback helper).
    pub fn write_recovery_sidecar_body(&self, body: &str) -> Result<(), StoreError> {
        lockfile::atomic_write(&self.recovery_sidecar_path(), body.as_bytes())?;
        Ok(())
    }

    pub fn recovery_sidecar_exists(&self) -> bool {
        self.recovery_sidecar_path().exists()
    }

    /// Remove the recovery sidecar. Used when it can no longer be valid, e.g.
    /// after a backup import replaced the vault and its recovery seed hash.
    pub fn clear_recovery_sidecar(&self) {
        let _ = std::fs::remove_file(self.recovery_sidecar_path());
    }

    // -- Vault lifecycle ----------------------------------------------------

    pub fn create(&mut self, master_password: &str) -> Result<VaultPayload, StoreError> {
        if master_password.len() < 8 {
            return Err(StoreError::WeakMasterPassword);
        }
        std::fs::create_dir_all(
            self.vault_path.parent().ok_or_else(|| StoreError::Io("no parent".into()))?,
        )?;
        let salt = envelope::random_salt();
        let key = envelope::derive_key(master_password, &salt, envelope::PBKDF2_ITERATIONS)?;
        let payload = VaultPayload {
            version: 1,
            created_at: IsoDate::now(),
            updated_at: IsoDate::now(),
            items: Vec::new(),
            settings: VaultSettings::defaults(),
        };
        self.password = Some(master_password.to_string());
        self.cached_salt = Some(salt);
        self.cached_key = Some(key);
        self.last_activity = Some(std::time::Instant::now());
        self.session = Some(VaultSession::new(payload));
        self.save()?;
        Ok(self.session.as_ref().unwrap().payload.clone())
    }

    pub fn unlock(&mut self, master_password: &str) -> Result<VaultPayload, StoreError> {
        let (mut payload, salt, iterations) = self.read_vault_payload(master_password)?;
        self.password = Some(master_password.to_string());
        self.cached_salt = Some(salt.clone());
        self.cached_key = Some(envelope::derive_key(
            master_password,
            &salt,
            iterations,
        )?);

        // Migrate legacy customCategories (Swift unlock parity).
        if payload.settings.custom_categories.is_empty() {
            let mut merged = built_in_categories();
            for item in &payload.items {
                if !merged.contains(&item.kind) {
                    merged.push(item.kind.clone());
                }
            }
            payload.settings.custom_categories = merged;
        }

        // Normalize legacy API-key records to canonical entries (Swift
        // normalizeAPIKeyEntries) and persist once.
        let mut normalized = false;
        for item in payload.items.iter_mut() {
            if item.kind == KIND_API_KEY && item.api_keys.is_none() {
                item.api_keys = Some(item.normalized_api_keys().unwrap_or_default());
                normalized = true;
            }
        }
        // Idle timer counts from unlock (Swift parity: unlock counts as activity).
        self.last_activity = Some(std::time::Instant::now());
        self.session = Some(VaultSession::new(payload));
        if normalized {
            self.save()?;
        }
        Ok(self.session.as_ref().unwrap().payload.clone())
    }

    /// Decrypt the on-disk vault without mutating unlocked state. Used by
    /// recovery to validate a phrase BEFORE the vault is ever decrypted into a
    /// live session.
    pub(crate) fn read_vault_payload(
        &self,
        master_password: &str,
    ) -> Result<(VaultPayload, Vec<u8>, u32), StoreError> {
        let encrypted = std::fs::read(&self.vault_path)?;
        let decrypted = envelope::decrypt(&encrypted, master_password)?;
        let payload: VaultPayload = serde_json::from_slice(&decrypted)?;
        let blob: envelope::EncryptedBlob = serde_json::from_slice(&encrypted)?;
        Ok((payload, blob.salt, blob.iterations))
    }

    pub fn lock(&mut self) {
        self.release_lock();
        self.password = None;
        self.cached_key = None;
        self.cached_salt = None;
        self.session = None;
    }

    /// Re-key the vault under a new master password (vault-engine spec:
    /// old password no longer opens it).
    ///
    /// Fails closed when a recovery sidecar exists that cannot be re-wrapped
    /// (e.g. a sidecar written before the `wrappedSeed` field existed): the
    /// password is NOT changed, so the caller can regenerate the phrase first
    /// instead of silently losing recovery.
    pub fn change_master_password(&mut self, new_password: &str) -> Result<(), StoreError> {
        if new_password.len() < 8 {
            return Err(StoreError::WeakMasterPassword);
        }
        if self.session.is_none() {
            return Err(StoreError::NoActiveVault);
        }
        // Decide up front whether the sidecar can follow the re-key, before
        // any state changes, so a failure leaves nothing half-done.
        let recoverable_seed = match self.password.clone() {
            Some(old) => self.read_recovery_seed(&old),
            None => None,
        };
        if self.recovery_sidecar_exists() && recoverable_seed.is_none() {
            return Err(StoreError::Io(
                "The saved recovery phrase cannot be re-secured for a new password. \
                 Generate a new recovery phrase first, then change the password."
                    .into(),
            ));
        }
        let salt = envelope::random_salt();
        let key = envelope::derive_key(new_password, &salt, envelope::PBKDF2_ITERATIONS)?;
        self.password = Some(new_password.to_string());
        self.cached_salt = Some(salt);
        self.cached_key = Some(key);
        self.save()?;
        // Re-wrap the recovery sidecar under the new password. Without this,
        // recovery unlock would unwrap the stale old password and fail forever
        // after a password change.
        if let Some(seed) = recoverable_seed {
            self.write_recovery_sidecar(&seed)?;
        }
        Ok(())
    }

    // -- Persistence ----------------------------------------------------------

    fn rotate_backups(&self) {
        let bak = self.vault_path.with_extension("vault.bak");
        let bak1 = self.vault_path.with_extension("vault.bak.1");
        let bak2 = self.vault_path.with_extension("vault.bak.2");
        if bak1.exists() {
            let _ = std::fs::rename(&bak1, &bak2);
        }
        if bak.exists() {
            let _ = std::fs::rename(&bak, &bak1);
        }
        if self.vault_path.exists() {
            let _ = std::fs::copy(&self.vault_path, &bak);
        }
    }

    pub fn save(&mut self) -> Result<(), StoreError> {
        if self.session.is_none() {
            return Err(StoreError::NoActiveVault);
        }
        let dir = self
            .vault_path
            .parent()
            .ok_or_else(|| StoreError::Io("no parent".into()))?;
        std::fs::create_dir_all(dir)?;
        self.session.as_mut().unwrap().payload.updated_at = IsoDate::now();
        let data = serde_json::to_vec_pretty(&self.session.as_ref().unwrap().payload)?;

        self.rotate_backups();

        let encrypted = match (&self.cached_key, &self.cached_salt) {
            (Some(key), Some(salt)) => envelope::seal(&data, key, salt, envelope::PBKDF2_ITERATIONS)?,
            _ => match &self.password {
                Some(password) => envelope::encrypt(&data, password)?,
                None => return Err(StoreError::NoActiveVault),
            },
        };
        lockfile::atomic_write(&self.vault_path, &encrypted)?;
        Ok(())
    }

    // -- CRUD -----------------------------------------------------------------

    /// Swift `upsert(item:secret:)`: history on secret change (max 5, newest
    /// first), createdAt/secretID preserved on edit, new items inserted first.
    pub fn upsert(&mut self, mut item: CredentialItem, secret: String) -> Result<(), StoreError> {
        if self.session.is_none() {
            return Err(StoreError::NoActiveVault);
        }
        let session = self.session.as_mut().unwrap();
        // Mirror the primary API key into the legacy secret field on write.
        if item.kind == KIND_API_KEY {
            if let Some(keys) = &item.api_keys {
                if !keys.is_empty() {
                    if let Some(first) = keys.iter().find(|k| !k.secret.is_empty()) {
                        item.secret = Some(first.secret.clone());
                    }
                }
            }
        }
        item.updated_at = IsoDate::now();
        let now = IsoDate::now();
        match session.payload.items.iter().position(|i| i.id == item.id) {
            Some(index) => {
                let existing = session.payload.items[index].clone();
                if let Some(old_secret) = &existing.secret {
                    // Record history when the stored secret changes or is removed.
                    let changed = !old_secret.is_empty() && old_secret.as_str() != secret.as_str();
                    if changed {
                        let mut history = existing.secret_history.clone();
                        history.insert(
                            0,
                            SecretEntry { secret: old_secret.clone(), changed_at: now },
                        );
                        history.truncate(5);
                        item.secret_history = history;
                    } else {
                        item.secret_history = existing.secret_history.clone();
                    }
                } else {
                    item.secret_history = existing.secret_history.clone();
                }
                item.created_at = existing.created_at.clone();
                item.secret_id = existing.secret_id.clone();
                // Bug 1 fix: for non-API-Key items, an empty secret is
                // treated as absent (None), never Some("").
                item.secret = if item.kind != KIND_API_KEY && secret.is_empty() {
                    None
                } else {
                    Some(secret)
                };
                session.payload.items[index] = item;
            }
            None => {
                // Bug 1 fix: for non-API-Key items, an empty secret is
                // treated as absent (None), never Some("").
                item.secret = if item.kind != KIND_API_KEY && secret.is_empty() {
                    None
                } else {
                    Some(secret)
                };
                session.payload.items.insert(0, item);
            }
        }
        self.save()?;
        self.auto_backup_if_enabled()
    }

    /// Swift `upsertAPIKeys`.
    pub fn upsert_api_keys(
        &mut self,
        item_id: uuid::Uuid,
        keys: Vec<ApiKeyEntry>,
    ) -> Result<(), StoreError> {
        if self.session.is_none() {
            return Err(StoreError::NoActiveVault);
        }
        let session = self.session.as_mut().unwrap();
        let index = session
            .payload
            .items
            .iter()
            .position(|i| i.id == item_id)
            .ok_or(StoreError::SecretMissing)?;
        let existing = session.payload.items[index].clone();
        let mut updated = existing.clone();
        updated.api_keys = Some(keys.clone());
        updated.secret = keys.iter().find(|k| !k.secret.is_empty()).map(|k| k.secret.clone());
        updated.updated_at = IsoDate::now();
        if existing.secret != updated.secret {
            if let Some(old) = existing.secret.clone() {
                if !old.is_empty() && Some(old.as_str()) != updated.secret.as_deref() {
                    let mut history = vec![SecretEntry { secret: old, changed_at: IsoDate::now() }];
                    history.extend(existing.secret_history);
                    history.truncate(5);
                    updated.secret_history = history;
                }
            }
        }
        session.payload.items[index] = updated;
        self.save()?;
        self.auto_backup_if_enabled()
    }

    pub fn delete_item(&mut self, item_id: uuid::Uuid) -> Result<(), StoreError> {
        if self.session.is_none() {
            return Err(StoreError::NoActiveVault);
        }
        let session = self.session.as_mut().unwrap();
        session.delete_item(item_id);
        self.save()?;
        self.auto_backup_if_enabled()
    }

    pub fn update_settings(&mut self, settings: VaultSettings) -> Result<(), StoreError> {
        if self.session.is_none() {
            return Err(StoreError::NoActiveVault);
        }
        self.session.as_mut().unwrap().update_settings(settings);
        self.save()
    }

    // -- Backups (task 2.7) -----------------------------------------------------

    /// Swift `exportBackup(to:)` — envelope + BackupPayload with per-item
    /// secret entries, sealed under the master password.
    pub fn export_backup(&self, to: &Path) -> Result<(), StoreError> {
        let session = self.session.as_ref().ok_or(StoreError::NoActiveVault)?;
        let payload = &session.payload;
        let secrets = payload
            .items
            .iter()
            .filter_map(|item| {
                item.secret
                    .as_ref()
                    .map(|s| BackupSecret { item_id: item.id, secret: s.clone() })
            })
            .collect::<Vec<_>>();
        let backup = BackupPayload {
            version: 1,
            exported_at: IsoDate::now(),
            vault: payload.clone(),
            secrets,
        };
        let data = serde_json::to_vec_pretty(&backup)?;
        let password = self.password.as_deref().ok_or(StoreError::NoActiveVault)?;
        let encrypted = envelope::encrypt(&data, password)?;
        lockfile::atomic_write(to, &encrypted)?;
        Ok(())
    }

    /// Swift `importBackup(from:masterPassword:)` — vault replaced by the
    /// backup's contents, per-item secrets restored, legacy single-secret
    /// API-key items normalized to first-key entries, resealed under the
    /// new master password (fresh salt).
    pub fn import_backup(&mut self, from: &Path, master_password: &str) -> Result<VaultPayload, StoreError> {
        let encrypted = std::fs::read(from)?;
        let decrypted = envelope::decrypt(&encrypted, master_password)?;
        let backup: BackupPayload = serde_json::from_slice(&decrypted)?;

        let mut vault = backup.vault;
        for item in vault.items.iter_mut() {
            if let Some(secret) = backup.secrets.iter().find(|s| s.item_id == item.id) {
                item.secret = Some(secret.secret.clone());
            }
        }
        self.password = Some(master_password.to_string());
        // Restore legacy backup secrets as first-key entries for API credentials.
        for item in vault.items.iter_mut() {
            if item.kind == KIND_API_KEY && item.api_keys.is_none() {
                item.api_keys = Some(item.normalized_api_keys().unwrap_or_default());
            }
        }
        let salt = envelope::random_salt();
        self.cached_salt = Some(salt);
        self.cached_key = Some(envelope::derive_key(
            master_password,
            self.cached_salt.as_ref().unwrap(),
            envelope::PBKDF2_ITERATIONS,
        )?);
        self.session = Some(VaultSession::new(vault));
        self.last_activity = Some(std::time::Instant::now());
        self.save()?;
        // The imported vault carries its own recovery seed hash, so any
        // sidecar left from the previous vault wraps the wrong password under
        // the wrong seed. Drop it: the user must generate a new phrase.
        self.clear_recovery_sidecar();
        self.auto_backup_if_enabled()?;
        Ok(self.session.as_ref().unwrap().payload.clone())
    }

    /// Swift `autoBackupIfEnabled` — export to the settings folder when set.
    pub fn auto_backup_if_enabled(&self) -> Result<(), StoreError> {
        let session = match self.session.as_ref() {
            Some(s) => s,
            None => return Ok(()),
        };
        let folder = match session.payload.settings.backup_folder_path.as_deref() {
            Some(p) if !p.is_empty() => PathBuf::from(p),
            _ => return Ok(()),
        };
        std::fs::create_dir_all(&folder)?;
        let stamp = IsoDate::now().0.replace(['-', ':', 'T'], "").replace("Z", "");
        // yyyy-MM-dd-HHmmss filename shape (Swift DateFormatter).
        let file_name = format!("keyman-backup-{stamp}.keymanbackup");
        self.export_backup(&folder.join(file_name))?;
        prune_backups(&folder)?;
        Ok(())
    }
}

fn prune_backups(folder: &Path) -> Result<(), StoreError> {
    let mut backups: Vec<(std::time::SystemTime, PathBuf)> = std::fs::read_dir(folder)?
        .filter_map(|e| e.ok())
        .filter(|e| e.path().extension().map(|x| x == "keymanbackup").unwrap_or(false))
        .filter_map(|e| {
            let meta = e.metadata().ok()?;
            Some((meta.created().or_else(|_| meta.modified()).ok()?, e.path()))
        })
        .collect();
    backups.sort_by(|a, b| b.0.cmp(&a.0));
    for (_, path) in backups.iter().skip(10) {
        let _ = std::fs::remove_file(path);
    }
    Ok(())
}

fn map_lock(e: lockfile::LockError) -> StoreError {
    match e {
        lockfile::LockError::VaultInUse => StoreError::VaultInUse,
        lockfile::LockError::StaleLockFile => StoreError::StaleLockFile,
        other => StoreError::Io(other.to_string()),
    }
}
