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
