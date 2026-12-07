//! Command-boundary tests (task 3.1): unknown identities rejected, and the
//! serialized IPC projection carries no secret material.

use keyman_core::commands::*;
use keyman_core::schema::*;
use keyman_core::store::VaultStore;
use uuid::Uuid;

fn temp_store(tag: &str) -> VaultStore {
    let dir = std::env::temp_dir().join(format!("keyman-cmd-{tag}-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    VaultStore::with_support_dir(&dir)
}

fn api_item(title: &str, secrets: &[&str]) -> CredentialItem {
    CredentialItem {
        id: Uuid::new_v4(),
        kind: KIND_API_KEY.to_string(),
        title: title.to_string(),
        account: "acct@example.com".to_string(),
        notes: "note text".to_string(),
        tags: vec!["ai".to_string()],
        base_url: Some("https://api.example.com/v1".to_string()),
        model: None,
        models: vec!["gpt-4o".to_string()],
        api_keys: Some(
            secrets
                .iter()
                .enumerate()
                .map(|(i, s)| ApiKeyEntry {
                    id: Uuid::new_v4(),
                    reference: if i == 0 { Some("Primary".to_string()) } else { None },
                    secret: s.to_string(),
                })
                .collect(),
        ),
        secret: None,
        secret_id: Uuid::new_v4().to_string(),
        created_at: IsoDate::now(),
        updated_at: IsoDate::now(),
        totp_secret: None,
        totp_algorithm: TotpAlgorithm::Sha1,
        is_favorite: true,
        last_viewed_at: None,
        last_copied_at: None,
        view_count: 0,
        copy_count: 0,
        secret_history: vec![],
    }
}

#[test]
fn projection_never_serializes_secrets() {
    let mut store = temp_store("privacy");
    cmd_create(&mut store, "master-password-1").unwrap();
    let item = api_item("Secret Holder", &["sk-TOTALLY-SECRET-TOKEN-XYZ", "sk-SECOND-SECRET-ABC"]);
    let id = item.id;
    let key_id = item.api_keys.as_ref().unwrap()[0].id;
    cmd_upsert(&mut store, item, "sk-TOTALLY-SECRET-TOKEN-XYZ".to_string()).unwrap();

    // Serialize every IPC response type and scan for secret material.
    let list = cmd_list_public_details(&store).unwrap();
    let json = serde_json::to_string(&list).unwrap();
    for token in [
        "sk-TOTALLY-SECRET-TOKEN-XYZ",
        "sk-SECOND-SECRET-ABC",
        "TOTALLY-SECRET",
        "SECOND-SECRET",
    ] {
        assert!(
            !json.contains(token),
            "secret material leaked into IPC projection: {token}"
        );
    }
    // Sanity: public fields are present.
    assert!(json.contains("Secret Holder"));
    assert!(json.contains("Primary"));
    assert!(json.contains("gpt-4o"));
    assert!(json.contains("https://api.example.com/v1"));

    // Resolution still works by stable ID at the boundary.
    assert_eq!(cmd_resolve_key(&store, id, key_id).unwrap(), "sk-TOTALLY-SECRET-TOKEN-XYZ");
}

#[test]
fn rejects_unknown_credentials_and_keys() {
    let mut store = temp_store("reject");
    cmd_create(&mut store, "master-password-1").unwrap();
    let item = api_item("Known", &["sk-known-1"]);
    let _ = item.id;
    cmd_upsert(&mut store, item, "sk-known-1".to_string()).unwrap();
    // Unknown credential.
    assert!(matches!(
        cmd_resolve_key(&store, Uuid::new_v4(), Uuid::new_v4()),
        Err(CommandError::InvalidIdentity)
    ));
    // Valid credential, unknown key.
    let id = store.payload().unwrap().items[0].id;
    assert!(matches!(
        cmd_resolve_key(&store, id, Uuid::new_v4()),
        Err(CommandError::InvalidIdentity)
    ));
    // Locked store: no active vault.
    cmd_lock(&mut store);
    assert!(matches!(
        cmd_list_public_details(&store),
        Err(CommandError::NoActiveVault)
    ));
    assert!(matches!(
        cmd_resolve_key(&store, id, Uuid::new_v4()),
        Err(CommandError::NoActiveVault)
    ));
}

#[test]
fn secondary_summary_matches_swift_shape() {
    let mut store = temp_store("summary");
    cmd_create(&mut store, "master-password-1").unwrap();
    let one = api_item("One", &["sk-1"]);
    cmd_upsert(&mut store, one, "sk-1".to_string()).unwrap();
    let list = cmd_list_public_details(&store).unwrap();
    assert_eq!(list[0].secondary_summary(), "1 key · 1 model");

    let two = api_item("Two", &["sk-a", "sk-b"]);
    cmd_upsert(&mut store, two, "sk-a".to_string()).unwrap();
    let list = cmd_list_public_details(&store).unwrap();
    let two = list.iter().find(|p| p.title == "Two").unwrap();
    assert_eq!(two.secondary_summary(), "2 keys · 1 model");
    // Unnamed keys get positional labels.
    assert_eq!(two.keys[1].label, "Key 2");
    assert_eq!(two.keys[1].copy_accessibility_label(), "Copy Key 2");
}
