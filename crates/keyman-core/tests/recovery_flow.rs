//! Setup→unlock→recover flow on a fixture vault (task 3.2), exercised through
//! the command boundary exactly as the UI drives it.

use keyman_core::commands::*;
use keyman_core::schema::VaultSettings;
use keyman_core::store::VaultStore;

#[test]
fn setup_unlock_recover_flow() {
    let dir = std::env::temp_dir().join(format!("keyman-flow-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();

    // First run: create + one-time recovery phrase.
    let mut store = VaultStore::with_support_dir(&dir);
    assert!(!cmd_has_vault(&store));
    cmd_create(&mut store, "master-password-1").unwrap();
    assert!(cmd_has_vault(&store));

    let words = cmd_setup_recovery_phrase(&mut store).unwrap();
    assert_eq!(words.len(), 12, "one-time phrase is 12 words");
    // Phrase stored its seed hash in settings.
    let settings: VaultSettings = cmd_settings(&store).unwrap();
    assert!(settings.recovery_seed_hash.is_some(), "seed hash attached");

    // Store one item so recovery must return real data.
    cmd_upsert(
        &mut store,
        keyman_core::schema::CredentialItem {
            id: uuid::Uuid::new_v4(),
            kind: "Passwords".to_string(),
            title: "Flow item".to_string(),
            account: String::new(),
            notes: String::new(),
            tags: vec![],
            base_url: None,
            model: None,
            models: vec![],
            api_keys: None,
            secret: None,
            secret_id: uuid::Uuid::new_v4().to_string(),
            created_at: keyman_core::schema::IsoDate::now(),
            updated_at: keyman_core::schema::IsoDate::now(),
            totp_secret: None,
            totp_algorithm: keyman_core::schema::TotpAlgorithm::Sha1,
            is_favorite: false,
            last_viewed_at: None,
            last_copied_at: None,
            view_count: 0,
            copy_count: 0,
            secret_history: vec![],
        },
        "flow-secret".to_string(),
    )
    .unwrap();

    // Lock → password unlock.
    cmd_lock(&mut store);
    assert!(matches!(cmd_list_public_details(&store), Err(CommandError::NoActiveVault)));
    cmd_unlock(&mut store, "master-password-1").unwrap();
    let details = cmd_list_public_details(&store).unwrap();
    assert_eq!(details.len(), 1);
    assert_eq!(details[0].title, "Flow item");

    // Lock → recovery unlock (12 words; phrase validated by seed hash).
    cmd_lock(&mut store);
    cmd_unlock_with_recovery(&mut store, &words).unwrap();
    let details = cmd_list_public_details(&store).unwrap();
    assert_eq!(details.len(), 1, "recovered vault carries stored data");

    // Wrong phrase rejected.
    let mut wrong = words.clone();
    wrong[0] = "zebra".to_string();
    assert!(matches!(
        cmd_unlock_with_recovery(&mut store, &wrong),
        Err(CommandError::InvalidIdentity)
    ));
    // A wrong-length phrase is rejected outright.
    assert!(matches!(
        cmd_unlock_with_recovery(&mut store, &words[..11]),
        Err(CommandError::InvalidIdentity)
    ));
}

#[test]
fn wrong_recovery_phrase_never_leaves_a_session_behind() {
    let dir = std::env::temp_dir().join(format!("keyman-recovery-reject-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    let mut store = VaultStore::with_support_dir(&dir);
    cmd_create(&mut store, "master-password-1").unwrap();
    let words = cmd_setup_recovery_phrase(&mut store).unwrap();
    cmd_lock(&mut store);

    let mut wrong = words.clone();
    wrong[0] = "zebra".to_string();
    assert!(cmd_unlock_with_recovery(&mut store, &wrong).is_err());
    assert!(
        store.session().is_none(),
        "a rejected recovery phrase must not unlock the vault"
    );
    assert!(matches!(
        cmd_list_public_details(&store),
        Err(CommandError::NoActiveVault)
    ));

    // The correct phrase still works afterwards and opens a live session.
    cmd_unlock_with_recovery(&mut store, &words).unwrap();
    assert!(store.session().is_some());
    assert!(cmd_list_public_details(&store).is_ok());
}

#[test]
fn recovery_phrase_still_works_after_master_password_change() {
    let dir = std::env::temp_dir().join(format!("keyman-recovery-rekey-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    let mut store = VaultStore::with_support_dir(&dir);
    cmd_create(&mut store, "master-password-1").unwrap();
    let words = cmd_setup_recovery_phrase(&mut store).unwrap();

    cmd_change_master_password(&mut store, "new-master-password-2").unwrap();
    cmd_lock(&mut store);

    // The old password must be rejected and the new one must work.
    assert!(cmd_unlock(&mut store, "master-password-1").is_err());
    cmd_unlock(&mut store, "new-master-password-2").unwrap();
    cmd_lock(&mut store);

    // Recovery phrase must still unwrap the NEW master password.
    cmd_unlock_with_recovery(&mut store, &words).unwrap();
    assert!(store.session().is_some());
}

#[test]
fn backup_import_clears_the_stale_recovery_sidecar() {
    let dir = std::env::temp_dir().join(format!("keyman-recovery-import-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    let mut store = VaultStore::with_support_dir(&dir);
    cmd_create(&mut store, "master-password-1").unwrap();
    cmd_setup_recovery_phrase(&mut store).unwrap();
    assert!(store.recovery_sidecar_exists());

    let backup_path = dir.join("import.keymanbackup");
    store.export_backup(&backup_path).unwrap();

    // Importing replaces the vault contents (and its recovery seed hash), so
    // the previous sidecar can no longer be trusted to serve any phrase.
    store.import_backup(&backup_path, "master-password-1").unwrap();
    assert!(
        !store.recovery_sidecar_exists(),
        "a backup import must not leave a stale recovery sidecar"
    );
}

#[test]
fn legacy_sidecar_blocks_password_change_until_a_phrase_is_regenerated() {
    let dir = std::env::temp_dir().join(format!("keyman-recovery-legacy-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    let mut store = VaultStore::with_support_dir(&dir);
    cmd_create(&mut store, "master-password-1").unwrap();
    cmd_setup_recovery_phrase(&mut store).unwrap();

    // Rewrite the sidecar in its pre-`wrappedSeed` shape.
    let sidecar = store.vault_path.with_file_name("keyman.recovery");
    let body = std::fs::read_to_string(&sidecar).unwrap();
    let parsed: serde_json::Value = serde_json::from_str(&body).unwrap();
    let legacy = serde_json::json!({
        "wrappedMasterPassword": parsed["wrappedMasterPassword"],
    })
    .to_string();
    std::fs::write(&sidecar, legacy).unwrap();

    // The password must NOT change: doing so would silently kill recovery.
    assert!(cmd_change_master_password(&mut store, "new-master-password-2").is_err());
    cmd_lock(&mut store);
    cmd_unlock(&mut store, "master-password-1").unwrap();

    // Regenerating a phrase restores a re-wrappable sidecar.
    let words = cmd_setup_recovery_phrase(&mut store).unwrap();
    cmd_change_master_password(&mut store, "new-master-password-2").unwrap();
    cmd_lock(&mut store);
    cmd_unlock_with_recovery(&mut store, &words).unwrap();
    assert!(store.session().is_some());
}

/// A vault written by an earlier Rust build stores `recoverySeedHash` as a
/// JSON integer array and its sidecar has no `wrappedSeed`. Both must still
/// unlock: password AND recovery phrase.
#[test]
fn legacy_array_seed_hash_vault_unlocks_with_password_and_phrase() {
    let dir = std::env::temp_dir().join(format!("keyman-legacy-array-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    let mut store = VaultStore::with_support_dir(&dir);
    cmd_create(&mut store, "master-password-1").unwrap();
    let words = cmd_setup_recovery_phrase(&mut store).unwrap();

    // Rewrite the vault payload with the legacy integer-array encoding, and
    // the sidecar without `wrappedSeed`, exactly as an old build produced.
    let seed = keyman_core::recovery::seed(&words).unwrap();
    let seed_hash = keyman_core::recovery::seed_hash(&seed);
    let mut payload = store.payload().unwrap().clone();
    payload.settings.recovery_seed_hash = Some(seed_hash.clone());
    let mut json: serde_json::Value = serde_json::to_value(&payload).unwrap();
    json["settings"]["recoverySeedHash"] =
        serde_json::Value::Array(seed_hash.iter().map(|b| serde_json::json!(b)).collect());
    let sealed = keyman_core::envelope::encrypt(
        &serde_json::to_vec(&json).unwrap(),
        "master-password-1",
    )
    .unwrap();
    std::fs::write(&store.vault_path, sealed).unwrap();

    let sidecar = store.vault_path.with_file_name("keyman.recovery");
    let body = std::fs::read_to_string(&sidecar).unwrap();
    let parsed: serde_json::Value = serde_json::from_str(&body).unwrap();
    std::fs::write(
        &sidecar,
        serde_json::json!({ "wrappedMasterPassword": parsed["wrappedMasterPassword"] }).to_string(),
    )
    .unwrap();

    cmd_lock(&mut store);
    // Correct password must open it.
    cmd_unlock(&mut store, "master-password-1").expect("legacy array vault must unlock");
    assert!(store.session().is_some());
    cmd_lock(&mut store);
    // The recovery phrase must open it too.
    cmd_unlock_with_recovery(&mut store, &words)
        .expect("legacy array vault must recover with its phrase");
    assert!(store.session().is_some());
}
