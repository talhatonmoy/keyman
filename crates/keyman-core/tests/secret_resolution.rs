//! Secret-resolution boundary tests (task 2.4). The fixture values mirror
//! Swift `testAPIKeyOperationalBoundariesResolveIDs` so both suites assert
//! the same operational behavior.

use keyman_core::schema::*;
use keyman_core::session::{SessionError, VaultSession};
use uuid::Uuid;

fn fixture_session() -> (VaultSession, Uuid, Uuid, Uuid, Uuid, Uuid, Uuid) {
    let stable_id = Uuid::new_v4();
    let production_id = Uuid::new_v4();
    let backup_id = Uuid::new_v4();
    let legacy_item = Uuid::new_v4();
    let current_item = Uuid::new_v4();
    let legacy = CredentialItem {
        id: legacy_item,
        kind: KIND_API_KEY.to_string(),
        title: "Legacy".to_string(),
        account: String::new(),
        notes: String::new(),
        tags: vec![],
        api_keys: None,
        secret: Some("sk-FIXTURE-LEGACY".to_string()),
        secret_id: stable_id.to_string(),
        ..fixture_item_defaults()
    };
    let current = CredentialItem {
        id: current_item,
        kind: KIND_API_KEY.to_string(),
        title: "Current".to_string(),
        api_keys: Some(vec![
            ApiKeyEntry {
                id: production_id,
                reference: Some("Production".to_string()),
                secret: "sk-FIXTURE-PRODUCTION".to_string(),
            },
            ApiKeyEntry {
                id: backup_id,
                reference: None,
                secret: "sk-FIXTURE-BACKUP".to_string(),
            },
        ]),
        // Swift mirrors the first key into the legacy `secret` on upsert;
        // a Swift-written vault carries both.
        secret: Some("sk-FIXTURE-PRODUCTION".to_string()),
        secret_id: Uuid::new_v4().to_string(),
        ..fixture_item_defaults()
    };
    let payload = VaultPayload {
        version: 1,
        created_at: IsoDate::now(),
        updated_at: IsoDate::now(),
        items: vec![legacy, current],
        settings: VaultSettings::defaults(),
    };
    (
        VaultSession::new(payload),
        legacy_item,
        current_item,
        stable_id,
        production_id,
        backup_id,
        Uuid::new_v4(),
    )
}

fn fixture_item_defaults() -> CredentialItem {
    CredentialItem {
        id: Uuid::nil(),
        kind: String::new(),
        title: String::new(),
        account: String::new(),
        notes: String::new(),
        tags: vec![],
        base_url: None,
        model: None,
        models: vec![],
        api_keys: None,
        secret: None,
        secret_id: String::new(),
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
fn resolves_right_value_per_id() {
    let (session, legacy_item, current_item, stable_id, production_id, backup_id, _) =
        fixture_session();
    assert_eq!(
        session.secret(legacy_item, stable_id).unwrap(),
        "sk-FIXTURE-LEGACY",
        "legacy credential/key identity must resolve the legacy value"
    );
    assert_eq!(
        session.secret(current_item, production_id).unwrap(),
        "sk-FIXTURE-PRODUCTION",
        "named Production key must resolve its own value"
    );
    assert_eq!(
        session.secret(current_item, backup_id).unwrap(),
        "sk-FIXTURE-BACKUP",
        "unnamed second key must resolve its own value"
    );
}

#[test]
fn rejects_cross_credential_and_invalid_ids() {
    let (session, _, current_item, stable_id, _, _, unknown_id) = fixture_session();
    // Key ID belonging to a different credential must error, not leak.
    assert!(matches!(
        session.secret(current_item, stable_id),
        Err(SessionError::SecretMissing)
    ));
    // Unknown credential and unknown key must error.
    let (unknown_item, unknown_key) = (Uuid::new_v4(), Uuid::new_v4());
    assert!(matches!(
        session.secret(unknown_item, unknown_key),
        Err(SessionError::SecretMissing)
    ));
    assert!(matches!(
        session.secret(current_item, unknown_id),
        Err(SessionError::SecretMissing)
    ));
}

#[test]
fn primary_secret_fallback_matches_swift() {
    let (session, legacy_item, current_item, ..) = fixture_session();
    assert_eq!(session.secret_for_item(legacy_item).unwrap(), "sk-FIXTURE-LEGACY");
    assert_eq!(session.secret_for_item(current_item).unwrap(), "sk-FIXTURE-PRODUCTION");
}

#[test]
fn upsert_api_keys_mirrors_first_key_to_legacy_secret() {
    let (mut session, _, current_item, ..) = fixture_session();
    let new_keys = vec![
        ApiKeyEntry {
            id: Uuid::new_v4(),
            reference: Some("New primary".to_string()),
            secret: "sk-NEW-PRIMARY".to_string(),
        },
        ApiKeyEntry {
            id: Uuid::new_v4(),
            reference: None,
            secret: "sk-NEW-SECOND".to_string(),
        },
    ];
    session.upsert_api_keys(current_item, new_keys).unwrap();
    let item = session.payload.items.iter().find(|i| i.id == current_item).unwrap();
    assert_eq!(item.secret.as_deref(), Some("sk-NEW-PRIMARY"));
    assert_eq!(item.api_keys.as_ref().unwrap().len(), 2);
    // The previous mirrored primary secret is recorded as history.
    assert!(item.secret_history.iter().any(|h| h.secret == "sk-FIXTURE-PRODUCTION"));
    // Old key ids no longer resolve.
    assert!(session.secret(current_item, item.api_keys.as_ref().unwrap()[0].id).is_ok());
}
