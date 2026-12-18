//! Schema fixture decode tests (task 2.3): the four fixtures in
//! `fixtures/schema/` must decode identically in Rust and Swift. Expected
//! values below are asserted by the same literals in the Swift suite
//! (testSchemaFixtureDecoding), so both implementations are pinned.

use keyman_core::schema::*;

fn load(name: &str) -> VaultPayload {
    let path = std::path::Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("../../fixtures/schema")
        .join(name);
    let text = std::fs::read_to_string(&path).unwrap();
    serde_json::from_str(&text).unwrap()
}

#[test]
fn current_fixture_decodes() {
    let p = load("current.json");
    assert_eq!(p.version, 1);
    let item = &p.items[0];
    assert_eq!(item.title, "Current Fixture");
    assert_eq!(item.tags, vec!["work", "ai"]);
    // models normalized: declared list plus legacy `model` deduped in order.
    assert_eq!(item.models, vec!["gpt-4o", "mini"]);
    let keys = item.api_keys.as_ref().unwrap();
    assert_eq!(keys.len(), 2);
    assert_eq!(keys[0].reference.as_deref(), Some("primary"));
    assert_eq!(keys[0].secret, "sk-current-1");
    assert_eq!(keys[1].reference, None);
    assert_eq!(item.secret, None);
    assert_eq!(item.totp_secret.as_deref(), Some("JBSWY3DPEHPK3PXP"));
    assert_eq!(item.totp_algorithm, TotpAlgorithm::Sha1);
    assert!(item.is_favorite);
    assert_eq!(item.view_count, 3);
    assert_eq!(item.copy_count, 0);
    // settings decode with explicit values.
    assert_eq!(p.settings.auto_lock_seconds, 300);
    assert_eq!(p.settings.clipboard_clear_seconds, 45);
    assert_eq!(p.settings.custom_categories, vec!["API Keys"]);
    assert_eq!(p.settings.sort_order, SortOrder::NameAsc);
    assert_eq!(p.settings.theme_mode, ThemeMode::Dark);
}

#[test]
fn legacy_fixture_decodes() {
    let p = load("legacy.json");
    let item = &p.items[0];
    // Legacy comma-separated tags decode to the same array Swift produces.
    assert_eq!(item.tags, vec!["alpha", "beta"]);
    // Legacy single secret + UUID secretID normalizes to one stable key.
    assert_eq!(item.api_keys, None);
    let normalized = item.normalized_api_keys().unwrap();
    assert_eq!(normalized.len(), 1);
    assert_eq!(normalized[0].id.to_string(), "33333333-3333-4333-8333-333333333331");
    assert_eq!(normalized[0].secret, "sk-legacy-single");
    assert_eq!(normalized[0].reference, None);
    // models: only the legacy scalar `model` → [legacy-model].
    assert_eq!(item.models, vec!["legacy-model"]);
    assert_eq!(item.model.as_deref(), Some("legacy-model"));
    // Default settings when absent.
    assert_eq!(p.settings.auto_lock_seconds, 600);
    assert_eq!(p.settings.clipboard_clear_seconds, 30);
    assert_eq!(p.settings.theme_mode, ThemeMode::System);
    assert!(!item.is_favorite);
    assert_eq!(item.view_count, 0);
}

#[test]
fn empty_keys_fixture_decodes() {
    let p = load("empty-keys.json");
    let item = &p.items[0];
    // Explicit `apiKeys: []` is canonical (zero-key), NOT legacy fallback.
    assert_eq!(item.api_keys.as_deref(), Some(Vec::new().as_slice()));
    assert_eq!(item.api_keys.as_ref().map(|k| k.len()), Some(0));
    assert_eq!(item.normalized_api_keys(), Some(vec![]));
    // Not a legacy fallback even with an empty stored secret.
    assert_eq!(item.secret, None);
}

#[test]
fn missing_refs_fixture_decodes() {
    let p = load("missing-refs.json");
    let item = &p.items[0];
    let keys = item.api_keys.as_ref().unwrap();
    assert_eq!(keys.len(), 2);
    assert_eq!(keys[0].reference, None);
    assert_eq!(keys[0].secret, "sk-no-ref-1");
    assert_eq!(keys[1].reference.as_deref(), Some("second"));
    // Positional display labels for unnamed entries.
    assert_eq!(keys[0].display_label(1), "Key 1");
    assert_eq!(keys[1].display_label(2), "second");
}

#[test]
fn encode_decode_round_trip_preserves_values() {
    // Encode must skip default fields exactly like Swift, and a round trip
    // must preserve every stored value.
    for name in ["current.json", "legacy.json", "empty-keys.json", "missing-refs.json"] {
        let p = load(name);
        let encoded = serde_json::to_string(&p).unwrap();
        let decoded: VaultPayload = serde_json::from_str(&encoded).unwrap();
        assert_eq!(decoded, p, "round trip failed for {name}");
    }
    // Conditional encoding: defaults are absent from the JSON.
    let p = load("empty-keys.json");
    let encoded = serde_json::to_string(&p).unwrap();
    assert!(!encoded.contains("isFavorite"));
    assert!(!encoded.contains("viewCount"));
    assert!(!encoded.contains("sortOrder"));
    assert!(!encoded.contains("themeMode"));
}

#[test]
fn recovery_seed_hash_uses_swift_base64_wire_shape() {
    let mut settings = VaultSettings::defaults();
    settings.recovery_seed_hash = Some(vec![0xde, 0xad, 0xbe, 0xef]);

    let encoded = serde_json::to_string(&settings).unwrap();
    assert!(
        encoded.contains(r#""recoverySeedHash":"3q2+7w==""#),
        "Rust must encode recoverySeedHash as base64 like Swift Data: {encoded}"
    );
    assert!(!encoded.contains("[222,189,190,239]"));

    let decoded: VaultSettings = serde_json::from_str(&encoded).unwrap();
    assert_eq!(decoded.recovery_seed_hash, Some(vec![0xde, 0xad, 0xbe, 0xef]));

    // A Swift-written settings object uses the same base64 string shape.
    let swift_shape = r#"{
        "autoLockSeconds": 600,
        "clipboardClearSeconds": 30,
        "customCategories": ["API Keys", "Passwords", "Notes"],
        "recoverySeedHash": "3q2+7w=="
    }"#;
    let from_swift: VaultSettings = serde_json::from_str(swift_shape).unwrap();
    assert_eq!(from_swift.recovery_seed_hash, Some(vec![0xde, 0xad, 0xbe, 0xef]));
}

#[test]
fn legacy_integer_array_recovery_seed_hash_still_decodes() {
    // Regression: vaults written by earlier Rust builds encoded
    // `recoverySeedHash` as a default `Vec<u8>` (a JSON integer array). A
    // base64-only decoder rejected those settings, making the whole vault
    // unopenable with the correct master password. Both shapes must decode.
    let legacy = r#"{
        "autoLockSeconds": 600,
        "clipboardClearSeconds": 30,
        "customCategories": ["API Keys", "Passwords", "Notes"],
        "recoverySeedHash": [222, 189, 190, 239]
    }"#;
    let decoded: VaultSettings = serde_json::from_str(legacy)
        .expect("legacy integer-array recoverySeedHash must decode");
    // 222,189,190,239 == 0xde,0xbd,0xbe,0xef == base64 "3q2+7w=="
    assert_eq!(decoded.recovery_seed_hash, Some(vec![0xde, 0xbd, 0xbe, 0xef]));

    // Absent, null and empty-string forms must all mean "no phrase".
    for shape in [
        r#"{"customCategories": []}"#,
        r#"{"customCategories": [], "recoverySeedHash": null}"#,
        r#"{"customCategories": [], "recoverySeedHash": ""}"#,
    ] {
        let settings: VaultSettings = serde_json::from_str(shape).unwrap();
        assert_eq!(settings.recovery_seed_hash, None, "shape {shape}");
    }
}

#[test]
fn real_world_swift_history_shape_decodes() {
    // Regression (found against a real user vault): Swift writes secret
    // history with camelCase `changedAt`. The decoder must accept it — a
    // snake_case-only decoder made every real vault with recorded history
    // fail to unlock even with the correct master password.
    let json = r#"{
        "version": 1,
        "createdAt": "2026-01-01T00:00:00Z",
        "updatedAt": "2026-01-02T00:00:00Z",
        "items": [{
            "id": "99999999-9999-4999-8999-999999999999",
            "kind": "API Keys",
            "title": "History Item",
            "account": "",
            "notes": "",
            "apiKeys": [{"id": "99999999-9999-4999-8999-999999999998", "reference": "K", "secret": "sk-now"}],
            "secret": "sk-now",
            "secretID": "unused",
            "secretHistory": [{"secret": "sk-old", "changedAt": "2025-06-01T12:00:00Z"}],
            "createdAt": "2026-01-01T00:00:00Z",
            "updatedAt": "2026-01-02T00:00:00Z"
        }],
        "settings": {}
    }"#;
    let payload: VaultPayload = serde_json::from_str(json).expect("real-world shape must decode");
    let item = &payload.items[0];
    assert_eq!(item.secret_history.len(), 1);
    assert_eq!(item.secret_history[0].secret, "sk-old");
    assert_eq!(item.secret_history[0].changed_at.as_str(), "2025-06-01T12:00:00Z");
    // Round-trip keeps Swift's field spelling.
    let encoded = serde_json::to_string(&payload).unwrap();
    assert!(encoded.contains("changedAt"), "encoder must emit Swift-compatible camelCase");
    assert!(!encoded.contains("changed_at"));
}
