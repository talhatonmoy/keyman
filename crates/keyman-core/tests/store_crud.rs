//! CRUD persistence round-trips (task 2.5) and lock coordination (2.6).
//! Cross-implementation fixture vaults live in fixtures/:
//! - vault-swift.vault  — produced by the Swift suite; unlocked here.
//! - vault-rust.vault  — produced here; the Swift suite unlocks it.

use keyman_core::schema::*;
use keyman_core::store::VaultStore;
use uuid::Uuid;

fn temp_store(tag: &str) -> VaultStore {
    let dir = std::env::temp_dir().join(format!(
        "keyman-store-test-{tag}-{}-{}",
        std::process::id(),
        line!()
    ));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    VaultStore::with_support_dir(&dir)
}

fn item(title: &str, kind: &str, secret: &str) -> CredentialItem {
    CredentialItem {
        id: Uuid::new_v4(),
        kind: kind.to_string(),
        title: title.to_string(),
        account: "acct".to_string(),
        notes: String::new(),
        tags: vec!["t1".to_string()],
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

#[test]
fn create_upsert_unlock_round_trip() {
    let mut store = temp_store("roundtrip");
    let vault_path = store.vault_path.clone();
    let (id, second_id) = (Uuid::new_v4(), Uuid::new_v4());

    store.create("master-password-1").unwrap();
    let mut first = item("First", KIND_PASSWORD, "pw-first");
    first.id = id;
    store.upsert(first.clone(), "pw-first".to_string()).unwrap();
    let mut second = item("Second", KIND_API_KEY, "");
    second.id = second_id;
    second.api_keys = Some(vec![ApiKeyEntry {
        id: Uuid::new_v4(),
        reference: Some("Prod".to_string()),
        secret: "sk-second-1".to_string(),
    }]);
    // Swift upsert(item:secret:) mirrors the primary key via the `secret`
    // parameter for API-key credentials.
    store.upsert(second, "sk-second-1".to_string()).unwrap();
    store.lock();

    // Re-unlock and verify persisted state.
    store.unlock("master-password-1").unwrap();
    let payload = store.payload().unwrap().clone();
    assert_eq!(payload.items.len(), 2);
    // New items are inserted at position 0 (Swift parity).
    assert_eq!(payload.items[0].title, "Second");
    assert_eq!(payload.items[0].secret.as_deref(), Some("sk-second-1"));
    assert_eq!(payload.items[0].api_keys.as_ref().unwrap()[0].secret, "sk-second-1");
    assert_eq!(payload.items[1].title, "First");
    assert_eq!(payload.items[1].secret.as_deref(), Some("pw-first"));

    // Secret resolution works after unlock.
    assert_eq!(
        store.session().unwrap().secret(second_id, payload.items[0].api_keys.as_ref().unwrap()[0].id).unwrap(),
        "sk-second-1"
    );

    // Upsert edit: secret change records history (newest first, cap 5).
    let mut edited = payload.items[1].clone();
    edited.title = "First edited".to_string();
    store.upsert(edited, "pw-first-2".to_string()).unwrap();
    let payload = store.payload().unwrap().clone();
    let edited_item = payload.items.iter().find(|i| i.id == id).unwrap();
    assert_eq!(edited_item.title, "First edited");
    assert_eq!(edited_item.secret.as_deref(), Some("pw-first-2"));
    assert_eq!(edited_item.secret_history[0].secret, "pw-first");
    // createdAt/secretID preserved on edit.
    store.lock();
    store.unlock("master-password-1").unwrap();
    let payload2 = store.payload().unwrap().clone();
    let after = payload2.items.iter().find(|i| i.id == id).unwrap();
    assert_eq!(after.created_at, edited_item.created_at);
    assert_eq!(after.secret_id, edited_item.secret_id);
}

#[test]
fn delete_and_settings_round_trip() {
    let mut store = temp_store("delete");
    store.create("master-password-1").unwrap();
    let a = item("A", KIND_NOTE, "n/a");
    let b = item("B", KIND_NOTE, "n/a");
    store.upsert(a.clone(), "x".to_string()).unwrap();
    store.upsert(b, "y".to_string()).unwrap();
    store.delete_item(a.id).unwrap();

    let mut settings = VaultSettings::defaults();
    settings.auto_lock_seconds = 900;
    settings.theme_mode = ThemeMode::Dark;
    settings.custom_categories = vec!["API Keys".to_string()];
    store.update_settings(settings.clone()).unwrap();
    store.lock();

    store.unlock("master-password-1").unwrap();
    let payload = store.payload().unwrap().clone();
    assert_eq!(payload.items.len(), 1);
    assert_eq!(payload.items[0].title, "B");
    assert_eq!(payload.settings.auto_lock_seconds, 900);
    assert_eq!(payload.settings.theme_mode, ThemeMode::Dark);
    assert_eq!(payload.settings.custom_categories, vec!["API Keys"]);
}

#[test]
fn rekey_reencrypts_under_new_password() {
    let mut store = temp_store("rekey");
    store.create("master-password-1").unwrap();
    let a = item("Secret item", KIND_PASSWORD, "pw");
    store.upsert(a, "pw".to_string()).unwrap();
    store.change_master_password("new-master-password").unwrap();
    store.lock();

    // Old password must no longer open the vault.
    let mut probe = VaultStore::with_support_dir(
        store.vault_path.parent().unwrap().parent().unwrap(),
    );
    assert!(probe.unlock("master-password-1").is_err());
    probe.unlock("new-master-password").unwrap();
    assert_eq!(probe.payload().unwrap().items.len(), 1);
}

#[test]
fn weak_password_rejected() {
    let mut store = temp_store("weak");
    assert!(matches!(
        store.create("short"),
        Err(keyman_core::store::StoreError::WeakMasterPassword)
    ));
}

#[test]
fn backup_rotation_writes_bak_files() {
    let mut store = temp_store("rotation");
    store.create("master-password-1").unwrap();
    let vault_path = store.vault_path.clone();
    store.upsert(item("A", KIND_NOTE, "x"), "x".to_string()).unwrap();
    store.upsert(item("B", KIND_NOTE, "y"), "y".to_string()).unwrap();
    assert!(vault_path.exists());
    assert!(vault_path.with_extension("vault.bak").exists());
    assert!(vault_path.with_extension("vault.bak.1").exists());
}

#[test]
fn unlock_normalizes_legacy_api_key_records() {
    let mut store = temp_store("normalize");
    store.create("master-password-1").unwrap();
    // Legacy item: no apiKeys, only a single secret.
    let mut legacy = item("Legacy", KIND_API_KEY, "");
    legacy.secret_id = Uuid::new_v4().to_string();
    let legacy_id = legacy.id;
    store.upsert(legacy, "sk-legacy".to_string()).unwrap();
    store.lock();

    store.unlock("master-password-1").unwrap();
    let payload = store.payload().unwrap().clone();
    let item = payload.items.iter().find(|i| i.id == legacy_id).unwrap();
    // Upsert mirrors the secret; unlock normalizes legacy → canonical entries.
    let normalized = item.api_keys.clone().unwrap();
    assert_eq!(normalized.len(), 1);
    assert_eq!(normalized[0].secret, "sk-legacy");
}

#[test]
fn lock_file_prevents_second_writer() {
    let mut store = temp_store("lockfile");
    store.create("master-password-1").unwrap();
    store.acquire_lock().unwrap();
    // Re-acquiring our own lock is a heartbeat refresh, not a conflict.
    store.acquire_lock().unwrap();

    // A second writer owned by a *different* live process is refused.
    let second = VaultStore::with_support_dir(
        store.vault_path.parent().unwrap().parent().unwrap(),
    );
    let foreign = std::os::unix::process::parent_id();
    std::fs::write(
        &second.lock_path,
        format!("pid={foreign}\ntimestamp={}\n", keyman_core::date::format_unix_seconds(
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_secs() as i64,
        )),
    )
    .unwrap();
    assert!(matches!(
        second.acquire_lock(),
        Err(keyman_core::store::StoreError::VaultInUse)
    ));
    // Release on lock.
    store.lock();
    assert!(!store.lock_path.exists());
    second.acquire_lock().unwrap();
    second.release_lock();
}

// -- Cross-implementation fixture vaults -------------------------------------

fn fixture_vault_path(name: &str) -> std::path::PathBuf {
    std::path::Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("../../fixtures")
        .join(name)
}

#[test]
fn swift_written_vault_opens_in_rust() {
    let path = fixture_vault_path("vault-swift.vault");
    let mut store = VaultStore::with_vault_path(&path);
    store
        .unlock("round-trip-master-pw")
        .expect("Swift-written vault must open in Rust");
    let payload = store.payload().unwrap();
    assert_eq!(payload.items.len(), 2);
    let swift_item = payload
        .items
        .iter()
        .find(|i| i.title == "Swift Written Password")
        .expect("swift password item");
    assert_eq!(swift_item.secret.as_deref(), Some("swift-written-secret"));
    assert!(swift_item.kind == KIND_PASSWORD);
    let swift_api = payload
        .items
        .iter()
        .find(|i| i.title == "Swift Written API Key")
        .expect("swift api item");
    let keys = swift_api.api_keys.as_ref().unwrap();
    assert_eq!(keys.len(), 2);
    assert_eq!(keys[0].secret, "sk-swift-1");
    assert_eq!(
        store
            .session()
            .unwrap()
            .secret(swift_api.id, keys[1].id)
            .unwrap(),
        "sk-swift-2"
    );
    assert_eq!(payload.settings.auto_lock_seconds, 777);
}

#[test]
fn writes_reverse_direction_fixture_for_swift() {
    let path = fixture_vault_path("vault-rust.vault");
    if std::env::var("KEYMAN_GENERATE_RUST_VAULT").is_err() {
        // Not generating: still verify the committed fixture round-trips.
        let mut store = VaultStore::with_vault_path(&path);
        store.unlock("round-trip-master-pw").expect("fixture opens");
        assert_eq!(store.payload().unwrap().items.len(), 2);
        return;
    }
    let mut store = temp_store("genfixture");
    store.create("round-trip-master-pw").unwrap();
    let a = item("Rust Written Password", KIND_PASSWORD, "");
    store.upsert(a, "rust-written-secret".to_string()).unwrap();
    let mut b = item("Rust Written API Key", KIND_API_KEY, "");
    b.api_keys = Some(vec![
        ApiKeyEntry { id: Uuid::new_v4(), reference: Some("First".to_string()), secret: "sk-rust-1".to_string() },
        ApiKeyEntry { id: Uuid::new_v4(), reference: None, secret: "sk-rust-2".to_string() },
    ]);
    store.upsert(b, "sk-rust-1".to_string()).unwrap();
    let mut settings = VaultSettings::defaults();
    settings.auto_lock_seconds = 777;
    store.update_settings(settings).unwrap();
    std::fs::copy(&store.vault_path, &path).unwrap();
}

#[test]
fn export_backup_requires_an_unlocked_master_password() {
    let dir = std::env::temp_dir().join(format!(
        "keyman-backup-locked-{}-{}",
        std::process::id(),
        line!()
    ));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();

    let mut store = VaultStore::with_support_dir(&dir);
    let backup_path = dir.join("locked.keymanbackup");
    // No session/password: export must fail closed instead of encrypting
    // under an empty password.
    assert!(matches!(
        store.export_backup(&backup_path),
        Err(keyman_core::store::StoreError::NoActiveVault)
    ));
    assert!(!backup_path.exists());

    store.create("master-password-1").unwrap();
    store.export_backup(&backup_path).unwrap();
    assert!(backup_path.exists());
}
