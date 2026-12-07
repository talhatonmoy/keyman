//! `.keymanbackup` interop (task 2.7):
//! - backup-swift.keymanbackup  — produced by the Swift suite; imported here.
//! - backup-rust.keymanbackup   — produced here; the Swift suite loads it.

use keyman_core::schema::*;
use keyman_core::store::VaultStore;
use uuid::Uuid;

fn fixture_path(name: &str) -> std::path::PathBuf {
    std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../fixtures").join(name)
}

fn temp_store(tag: &str) -> (VaultStore, std::path::PathBuf) {
    let dir = std::env::temp_dir().join(format!("keyman-backup-{tag}-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    let store = VaultStore::with_support_dir(&dir);
    let vault = store.vault_path.clone();
    (store, vault)
}

#[test]
fn swift_produced_backup_imports_in_rust() {
    let (mut store, vault_path) = temp_store("swift-import");
    store.create("round-trip-master-pw").unwrap();
    // Seed an item the backup must replace.
    let mut existing = item("To Be Replaced", KIND_NOTE);
    store.upsert(existing.clone(), String::new()).unwrap();
    existing.title = "replaced".into();

    let payload = store
        .import_backup(&fixture_path("backup-swift.keymanbackup"), "round-trip-master-pw")
        .expect("Swift-produced backup imports in Rust");
    assert_eq!(payload.items.len(), 2, "vault replaced by backup contents");
    let modern = payload.items.iter().find(|i| i.title == "Backup Modern API").unwrap();
    assert_eq!(modern.api_keys.as_ref().unwrap().len(), 1);
    assert_eq!(modern.api_keys.as_ref().unwrap()[0].secret, "sk-backup-modern");
    // Per-item secret entries restored into items.
    assert_eq!(modern.secret.as_deref(), Some("sk-backup-modern"));
    // Legacy single-secret API item normalized to first key on import.
    let legacy = payload.items.iter().find(|i| i.title == "Backup Legacy API").unwrap();
    let normalized = legacy.api_keys.as_ref().expect("legacy normalized to first key");
    assert_eq!(normalized.len(), 1);
    assert_eq!(normalized[0].secret, "sk-backup-legacy-single");
    // Reseled under the import password: relock and unlock again.
    store.lock();
    let mut reopened = VaultStore::with_vault_path(&vault_path);
    reopened.unlock("round-trip-master-pw").expect("resealed vault opens");
    assert_eq!(reopened.payload().unwrap().items.len(), 2);
}

#[test]
fn rust_backup_round_trips_within_rust() {
    let (mut store, vault_path) = temp_store("rust-roundtrip");
    store.create("round-trip-master-pw").unwrap();
    let a = item("Rust Backup Modern", KIND_API_KEY);
    store.upsert(a, "sk-rust-backup-modern".into()).unwrap();
    let b = item("Rust Backup Legacy", KIND_API_KEY);
    store.upsert(b, "sk-rust-backup-legacy".into()).unwrap();

    let backup_path = vault_path.with_extension("keymanbackup");
    store.export_backup(&backup_path).unwrap();

    let (mut other, other_vault) = temp_store("rust-roundtrip-2");
    other.create("fresh-master-password").unwrap();
    other.import_backup(&backup_path, "round-trip-master-pw").unwrap();
    assert_eq!(other.payload().unwrap().items.len(), 2);
    other.lock();
    let mut reopened = VaultStore::with_vault_path(&other_vault);
    reopened.unlock("round-trip-master-pw").unwrap();
    assert_eq!(reopened.payload().unwrap().items.len(), 2);
}

#[test]
fn writes_reverse_direction_fixture_for_swift() {
    let path = fixture_path("backup-rust.keymanbackup");
    if std::env::var("KEYMAN_GENERATE_RUST_BACKUP").is_err() {
        // Not generating: verify the committed fixture still decrypts and
        // decodes as a backup payload.
        let encrypted = std::fs::read(&path).unwrap();
        let decrypted = keyman_core::envelope::decrypt(&encrypted, "round-trip-master-pw").unwrap();
        let backup: BackupPayload = serde_json::from_slice(&decrypted).unwrap();
        assert_eq!(backup.vault.items.len(), 2);
        return;
    }
    let (mut store, _) = temp_store("genfixture");
    store.create("round-trip-master-pw").unwrap();
    // Modern item with canonical keys (2 entries, matching the Swift suite's
    // expectations for this fixture).
    let mut modern = item("Rust Backup Modern", KIND_API_KEY);
    modern.api_keys = Some(vec![
        ApiKeyEntry { id: Uuid::new_v4(), reference: Some("First".into()), secret: "sk-rust-backup-modern".into() },
        ApiKeyEntry { id: Uuid::new_v4(), reference: None, secret: "sk-rust-backup-modern-2".into() },
    ]);
    store.upsert(modern, "sk-rust-backup-modern".into()).unwrap();
    // Legacy item: single secret only.
    let legacy = item("Rust Backup Legacy", KIND_API_KEY);
    store.upsert(legacy, "sk-rust-backup-legacy".into()).unwrap();
    store.export_backup(&path).unwrap();
}

// -- helpers -----------------------------------------------------------------

fn item(title: &str, kind: &str) -> CredentialItem {
    CredentialItem {
        id: Uuid::new_v4(),
        kind: kind.to_string(),
        title: title.to_string(),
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
