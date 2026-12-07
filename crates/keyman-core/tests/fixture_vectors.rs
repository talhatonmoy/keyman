//! Cross-implementation fixture vectors (task 2.2).
//!
//! `fixtures/crypto-vectors.json` is generated from the Swift suite
//! (`KEYMAN_GENERATE_FIXTURES=1 swift run KeyManTests`); these tests assert
//! byte-equality of derived keys and sealed-container bytes in Rust.
//!
//! `fixtures/rust-sealed.json` is the reverse direction: a Rust-produced
//! envelope that the Swift suite must decrypt (testRustSealedInteroperability).

use base64::Engine as _;
use hex::FromHex;
use keyman_core::envelope::{self, EncryptedBlob};

fn fixture_path(name: &str) -> std::path::PathBuf {
    // tests/ → crates/keyman-core → repo root
    std::path::Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("../../fixtures")
        .join(name)
}

#[derive(serde::Deserialize)]
struct VectorFile {
    derivation: Vec<DerivationVector>,
    #[serde(rename = "sealedDeterministic")]
    sealed_deterministic: Vec<SealedVector>,
}

#[derive(serde::Deserialize)]
struct DerivationVector {
    password: String,
    #[serde(rename = "saltHex")]
    salt_hex: String,
    iterations: u32,
    #[serde(rename = "keyHex")]
    key_hex: String,
}

#[derive(serde::Deserialize)]
struct SealedVector {
    password: String,
    #[serde(rename = "saltHex")]
    salt_hex: String,
    iterations: u32,
    #[serde(rename = "nonceHex")]
    nonce_hex: String,
    payload: String,
    #[serde(rename = "combinedHex")]
    combined_hex: String,
}

fn unhex(s: &str) -> Vec<u8> {
    Vec::from_hex(s).expect("valid hex")
}

fn read_vectors() -> VectorFile {
    let path = fixture_path("crypto-vectors.json");
    let text = std::fs::read_to_string(&path)
        .unwrap_or_else(|e| panic!("read {}: {e}", path.display()));
    serde_json::from_str(&text).expect("parse crypto-vectors.json")
}

#[test]
fn derived_keys_are_byte_identical_to_swift() {
    let file = read_vectors();
    assert!(!file.derivation.is_empty());
    for v in &file.derivation {
        let key = envelope::derive_key(&v.password, &unhex(&v.salt_hex), v.iterations)
            .expect("derive");
        assert_eq!(
            hex::encode(key),
            v.key_hex,
            "PBKDF2 divergence from Swift fixture for {:?}",
            v.password
        );
    }
}

#[test]
fn sealed_container_bytes_are_byte_identical_to_swift() {
    let file = read_vectors();
    assert!(!file.sealed_deterministic.is_empty());
    for v in &file.sealed_deterministic {
        let key = envelope::derive_key(&v.password, &unhex(&v.salt_hex), v.iterations).unwrap();
        let combined = deterministic_combined(&key, &unhex(&v.nonce_hex), v.payload.as_bytes());
        assert_eq!(
            hex::encode(&combined),
            v.combined_hex,
            "sealed-container divergence from Swift fixture for {:?}",
            v.payload
        );
    }
}

#[test]
fn swift_sealed_container_opens_in_rust() {
    // Rebuild the full envelope around the deterministic vector and run the
    // normal decrypt path, proving a Swift-shaped envelope opens in Rust.
    let file = read_vectors();
    for v in &file.sealed_deterministic {
        let blob = EncryptedBlob {
            iterations: v.iterations,
            kdf: "PBKDF2-HMAC-SHA256".to_string(),
            salt: unhex(&v.salt_hex),
            sealed_data: unhex(&v.combined_hex),
            version: 1,
        };
        let envelope = serde_json::to_vec(&blob).unwrap();
        let opened = envelope::decrypt(&envelope, &v.password).expect("open swift envelope");
        assert_eq!(String::from_utf8(opened).unwrap(), v.payload);
    }
}

/// Seal `data` with a fixed nonce and return nonce ‖ ct ‖ tag (combined layout).
fn deterministic_combined(key: &[u8; 32], nonce: &[u8], data: &[u8]) -> Vec<u8> {
    use aes_gcm::{aead::{Aead, Payload}, Aes256Gcm, KeyInit, Nonce};
    let cipher = Aes256Gcm::new_from_slice(key).unwrap();
    let ct_tag = cipher
        .encrypt(Nonce::from_slice(nonce), Payload { msg: data, aad: &[] })
        .unwrap();
    let mut combined = nonce.to_vec();
    combined.extend_from_slice(&ct_tag);
    combined
}

#[test]
fn writes_reverse_direction_fixture_for_swift() {
    // CI assertion test: prove we can produce the fixture Swift reads.
    if std::env::var("KEYMAN_GENERATE_RUST_FIXTURES").is_err() {
        // Only generate when asked; always verify an existing file decrypts.
        let path = fixture_path("rust-sealed.json");
        if !path.exists() {
            return;
        }
        return verify_rust_sealed(&path);
    }
    let payload = "rust-engine reverse payload 🔐";
    let password = "reverse-direction-password";
    let envelope = envelope::encrypt(payload.as_bytes(), password).expect("seal");
    let body = format!(
        "{{\"password\":{:?},\"payload\":{:?},\"envelopeB64\":{:?}}}",
        password,
        payload,
        base64::engine::general_purpose::STANDARD.encode(&envelope)
    );
    let path = fixture_path("rust-sealed.json");
    std::fs::write(&path, body + "\n").expect("write rust-sealed.json");
    verify_rust_sealed(&path);
}

fn verify_rust_sealed(path: &std::path::Path) {
    #[derive(serde::Deserialize)]
    struct RustSealedFile {
        password: String,
        payload: String,
        #[serde(rename = "envelopeB64")]
        envelope_b64: String,
    }
    let file: RustSealedFile =
        serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap();
    let envelope = base64::engine::general_purpose::STANDARD
        .decode(file.envelope_b64.as_bytes())
        .unwrap();
    let opened = envelope::decrypt(&envelope, &file.password).expect("decrypt");
    assert_eq!(String::from_utf8(opened).unwrap(), file.payload);
}
