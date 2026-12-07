//! Auto-lock idle timer + in-memory secret clearing (task 2.8).

use keyman_core::schema::*;
use keyman_core::store::VaultStore;
use uuid::Uuid;

#[test]
fn auto_lock_fires_after_idle_period() {
    let dir = std::env::temp_dir().join(format!("keyman-autolock-{}-l{}", std::process::id(), line!()));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    let mut store = VaultStore::with_support_dir(&dir);
    store.create("master-password-1").unwrap();

    // Default 600s idle: not expired with fresh activity.
    store.note_activity();
    assert!(!store.should_auto_lock());
    assert!(!store.auto_lock_if_idle());

    // Tighten the idle period to 0-second semantics: any elapsed time locks.
    let mut settings = VaultSettings::defaults();
    settings.auto_lock_seconds = 0; // disabled
    store.update_settings(settings).unwrap();
    assert!(!store.should_auto_lock(), "0 disables auto-lock");

    let mut settings = VaultSettings::defaults();
    settings.auto_lock_seconds = 1;
    store.update_settings(settings).unwrap();
    store.note_activity();
    assert!(!store.should_auto_lock(), "fresh activity prevents lock");
    std::thread::sleep(std::time::Duration::from_millis(1100));
    assert!(store.should_auto_lock(), "idle beyond the period must lock");

    // Locking clears in-memory secrets and requires the master password.
    assert!(store.auto_lock_if_idle());
    assert!(store.session().is_none(), "session payload cleared");
    assert!(!store.is_unlocked());
    assert!(store.payload().is_none(), "in-memory secret state cleared");
    // Requires the master password to continue.
    store.unlock("master-password-1").unwrap();
    assert!(store.is_unlocked());
    store.lock();
}

#[test]
fn explicit_lock_clears_state_immediately() {
    let dir = std::env::temp_dir().join(format!("keyman-lockclear-{}-l{}", std::process::id(), line!()));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    let mut store = VaultStore::with_support_dir(&dir);
    store.create("master-password-1").unwrap();
    let mut item = keyman_core::schema::CredentialItem {
        id: Uuid::new_v4(),
        kind: "API Keys".to_string(),
        title: "secret-bearing".to_string(),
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
    };
    item.secret = Some("sensitive".to_string());
    store.upsert(item, "sensitive".to_string()).unwrap();
    store.lock();
    assert!(store.session().is_none(), "lock clears the in-memory payload");
    assert!(store.payload().is_none());
}
