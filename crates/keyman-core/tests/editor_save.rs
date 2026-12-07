//! Credential editor save semantics (task 4.6): leave-empty-to-keep for
//! existing key rows, new-row value requirement, unspecified stored values
//! preserved on edit, and Swift-parity duplicate detection with Merge.

use keyman_core::commands::*;
use keyman_core::schema::*;
use keyman_core::store::VaultStore;
use uuid::Uuid;

fn temp_store(tag: &str) -> VaultStore {
    let dir = std::env::temp_dir().join(format!("keyman-editor-{tag}-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    VaultStore::with_support_dir(&dir)
}

fn row(existing_id: Option<Uuid>, reference: Option<&str>, replacement: Option<&str>) -> EditorApiKeyRow {
    EditorApiKeyRow {
        existing_id,
        reference: reference.map(|s| s.to_string()),
        replacement_secret: replacement.map(|s| s.to_string()),
    }
}

fn draft(kind: &str, title: &str, rows: Vec<EditorApiKeyRow>) -> EditorDraft {
    EditorDraft {
        editing_item_id: None,
        kind: kind.to_string(),
        title: title.to_string(),
        account: "acct".to_string(),
        notes: "n".to_string(),
        tags: Some(vec!["t".to_string()]),
        base_url: Some("https://api.example.com/v1".to_string()),
        models: vec!["m1".to_string()],
        api_key_rows: rows,
        primary_secret: None,
        totp_secret: None,
        totp_algorithm: None,
        totp_clear_requested: false,
        is_favorite: false,
    }
}

#[test]
fn new_item_with_keys_saves_and_mirrors_primary() {
    let mut store = temp_store("new");
    store.create("master-password-1").unwrap();
    let mut d = draft(
        KIND_API_KEY,
        "New API",
        vec![
            row(None, Some("Primary"), Some("sk-new-1")),
            row(None, None, Some("sk-new-2")),
        ],
    );
    d.editing_item_id = None;
    let outcome = cmd_save_editor(&mut store, d.clone(), DuplicateResolution::Ask).unwrap();
    assert_eq!(outcome, SaveEditorOutcome::Saved);
    let payload = store.payload().unwrap().clone();
    assert_eq!(payload.items.len(), 1);
    assert_eq!(payload.items[0].api_keys.as_ref().unwrap().len(), 2);
    assert_eq!(payload.items[0].secret.as_deref(), Some("sk-new-1"));
}

#[test]
fn new_row_without_value_is_rejected() {
    let mut store = temp_store("badrow");
    store.create("master-password-1").unwrap();
    let d = draft(KIND_API_KEY, "Bad", vec![row(None, Some("Ref"), None)]);
    assert!(cmd_save_editor(&mut store, d, DuplicateResolution::Ask).is_err());
}

#[test]
fn edit_keeps_unspecified_stored_values() {
    let mut store = temp_store("edit");
    store.create("master-password-1").unwrap();
    // Create a credential with two keys + a TOTP secret + notes.
    let d = draft(
        KIND_API_KEY,
        "Edit Me",
        vec![
            row(None, Some("First"), Some("sk-keep-1")),
            row(None, Some("Second"), Some("sk-keep-2")),
        ],
    );
    cmd_save_editor(&mut store, d, DuplicateResolution::Ask).unwrap();
    let payload = store.payload().unwrap().clone();
    let item = &payload.items[0];
    let first_id = item.api_keys.as_ref().unwrap()[0].id;
    let second_id = item.api_keys.as_ref().unwrap()[1].id;

    // Edit: rename + replace ONLY the first (primary) key; leave second
    // empty to keep. The mirrored primary changes, so history records it.
    let mut d2 = draft(
        KIND_API_KEY,
        "Edit Me Renamed",
        vec![
            row(Some(first_id), Some("First"), Some("sk-replaced-1")),
            row(Some(second_id), Some("Second"), None),
        ],
    );
    d2.editing_item_id = Some(item.id);
    d2.notes = "edited notes".to_string();
    d2.totp_secret = Some("JBSWY3DPEHPK3PXP".to_string());
    let outcome = cmd_save_editor(&mut store, d2, DuplicateResolution::Ask).unwrap();
    assert_eq!(outcome, SaveEditorOutcome::Saved);

    let payload = store.payload().unwrap().clone();
    let item = payload.items.iter().find(|i| i.title == "Edit Me Renamed").unwrap();
    let keys = item.api_keys.as_ref().unwrap();
    assert_eq!(keys.len(), 2);
    // Replaced value updated; unspecified value preserved.
    assert_eq!(keys[0].secret, "sk-replaced-1");
    assert_eq!(keys[1].secret, "sk-keep-2", "leave-empty-to-keep must keep the stored value");
    // The previous primary (mirrored) secret was recorded as history.
    assert!(item.secret_history.iter().any(|h| h.secret == "sk-keep-1"));
    // Other stored values (models from create) preserved via same-kind edit.
    assert_eq!(item.models, vec!["m1"]);
    assert_eq!(item.totp_secret.as_deref(), Some("JBSWY3DPEHPK3PXP"));
}

#[test]
fn duplicate_detection_and_merge_match_swift() {
    let mut store = temp_store("dup");
    store.create("master-password-1").unwrap();
    let d = draft(KIND_API_KEY, "Dup Target", vec![row(None, Some("K"), Some("sk-dup-1"))]);
    cmd_save_editor(&mut store, d, DuplicateResolution::Ask).unwrap();

    // Same kind + normalized title + account → duplicate surfaced, no save.
    let mut d2 = draft(KIND_API_KEY, "dup target", vec![row(None, Some("K2"), Some("sk-dup-2"))]);
    d2.account = "ACCT".to_string(); // normalized account matches "acct"
    let outcome = cmd_save_editor(&mut store, d2.clone(), DuplicateResolution::Ask).unwrap();
    let info_id = match outcome {
        SaveEditorOutcome::Duplicate(info) => {
            assert_eq!(info.existing_title, "Dup Target");
            assert_eq!(info.existing_account, "acct");
            info.existing_id
        }
        other => panic!("expected duplicate, got {other:?}"),
    };
    assert_eq!(store.payload().unwrap().items.len(), 1, "duplicate must not save");

    // Merge: applies the draft onto the existing item, keeps its identity.
    let outcome = cmd_save_editor(&mut store, d2, DuplicateResolution::Merge).unwrap();
    assert_eq!(outcome, SaveEditorOutcome::Saved);
    let payload = store.payload().unwrap().clone();
    assert_eq!(payload.items.len(), 1, "merge keeps one item");
    let merged = &payload.items[0];
    // Merge keeps the existing item's identity but applies the draft's
    // fields (Swift: merged.title = item.title).
    assert_eq!(merged.title, "dup target", "merge applies the draft's title");
    assert_eq!(merged.id, info_id, "merge keeps the existing identity");
    assert_eq!(merged.api_keys.as_ref().unwrap()[0].secret, "sk-dup-2");

    // Add-Anyway: a separate new item with a fresh identity.
    let mut d3 = draft(KIND_API_KEY, "dup target", vec![row(None, Some("K"), Some("sk-dup-3"))]);
    d3.account = "ACCT".to_string();
    let outcome = cmd_save_editor(&mut store, d3, DuplicateResolution::AddAnyway).unwrap();
    assert_eq!(outcome, SaveEditorOutcome::Saved);
    assert_eq!(store.payload().unwrap().items.len(), 2);
}


#[test]
fn password_item_with_empty_secret_stores_none() {
    let mut store = temp_store("empty-secret");
    store.create("master-password-1").unwrap();
    let mut d = EditorDraft {
        editing_item_id: None,
        kind: KIND_PASSWORD.to_string(),
        title: "My Password".to_string(),
        account: "user@example.com".to_string(),
        notes: "".to_string(),
        tags: None,
        base_url: None,
        models: vec![],
        api_key_rows: vec![],
        primary_secret: None,
        totp_secret: None,
        totp_algorithm: None,
        totp_clear_requested: false,
        is_favorite: false,
    };
    let outcome = cmd_save_editor(&mut store, d, DuplicateResolution::Ask).unwrap();
    assert_eq!(outcome, SaveEditorOutcome::Saved);
    let payload = store.payload().unwrap().clone();
    assert_eq!(payload.items.len(), 1);
    assert!(payload.items[0].secret.is_none(), "empty secret must be stored as None, not an empty string");
}

#[test]
fn totp_can_be_cleared_with_flag() {
    let mut store = temp_store("totp-clear");
    store.create("master-password-1").unwrap();
    // Create item with TOTP
    let mut d = draft(KIND_PASSWORD, "TOTP Item", vec![]);
    d.totp_secret = Some("JBSWY3DPEHPK3PXP".to_string());
    d.primary_secret = Some("my-password".to_string());
    cmd_save_editor(&mut store, d, DuplicateResolution::Ask).unwrap();
    assert_eq!(store.payload().unwrap().items[0].totp_secret.as_deref(), Some("JBSWY3DPEHPK3PXP"));

    // Edit with clear flag
    let item_id = store.payload().unwrap().items[0].id;
    let mut d2 = draft(KIND_PASSWORD, "TOTP Item", vec![]);
    d2.editing_item_id = Some(item_id);
    d2.primary_secret = None;
    d2.totp_secret = None;
    d2.totp_clear_requested = true;
    cmd_save_editor(&mut store, d2, DuplicateResolution::Ask).unwrap();
    assert!(store.payload().unwrap().items[0].totp_secret.is_none(), "TOTP should be cleared");
}

#[test]
fn totp_preserved_without_clear_flag() {
    let mut store = temp_store("totp-keep");
    store.create("master-password-1").unwrap();
    let mut d = draft(KIND_PASSWORD, "TOTP Keep", vec![]);
    d.totp_secret = Some("JBSWY3DPEHPK3PXP".to_string());
    d.primary_secret = Some("my-password".to_string());
    cmd_save_editor(&mut store, d, DuplicateResolution::Ask).unwrap();

    let item_id = store.payload().unwrap().items[0].id;
    let mut d2 = draft(KIND_PASSWORD, "TOTP Keep Renamed", vec![]);
    d2.editing_item_id = Some(item_id);
    d2.primary_secret = None;
    d2.totp_secret = None;
    d2.totp_clear_requested = false;
    cmd_save_editor(&mut store, d2, DuplicateResolution::Ask).unwrap();
    assert_eq!(
        store.payload().unwrap().items[0].totp_secret.as_deref(),
        Some("JBSWY3DPEHPK3PXP"),
        "TOTP should be preserved when clear flag is false"
    );
}

#[test]
fn merge_preserves_keys_when_draft_has_no_key_rows() {
    let mut store = temp_store("merge-keys");
    store.create("master-password-1").unwrap();
    let d = draft(
        KIND_API_KEY,
        "Merge Target",
        vec![
            row(None, Some("K1"), Some("sk-1")),
            row(None, Some("K2"), Some("sk-2")),
        ],
    );
    cmd_save_editor(&mut store, d, DuplicateResolution::Ask).unwrap();

    // Trigger merge with empty key rows
    let mut d2 = draft(KIND_API_KEY, "merge target", vec![]);
    d2.account = "ACCT".to_string();
    let outcome = cmd_save_editor(&mut store, d2, DuplicateResolution::Merge).unwrap();
    assert_eq!(outcome, SaveEditorOutcome::Saved);
    let keys = store.payload().unwrap().items[0].api_keys.as_ref().unwrap();
    assert_eq!(keys.len(), 2, "merge with empty key rows must preserve existing keys");
    assert_eq!(keys[0].secret, "sk-1");
    assert_eq!(keys[1].secret, "sk-2");
}

#[test]
fn toggle_favorite_does_not_affect_secrets() {
    let mut store = temp_store("fav-toggle");
    store.create("master-password-1").unwrap();
    let d = draft(KIND_API_KEY, "Fav Test", vec![row(None, Some("K"), Some("sk-fav"))]);
    cmd_save_editor(&mut store, d, DuplicateResolution::Ask).unwrap();
    let item_id = store.payload().unwrap().items[0].id;
    assert!(!store.payload().unwrap().items[0].is_favorite);

    cmd_toggle_favorite(&mut store, item_id).unwrap();
    let item = &store.payload().unwrap().items[0];
    assert!(item.is_favorite);
    assert_eq!(item.api_keys.as_ref().unwrap()[0].secret, "sk-fav");
    assert_eq!(item.secret.as_deref(), Some("sk-fav"));

    cmd_toggle_favorite(&mut store, item_id).unwrap();
    assert!(!store.payload().unwrap().items[0].is_favorite);
}
