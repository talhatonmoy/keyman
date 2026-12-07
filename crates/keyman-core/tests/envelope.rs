//! Round-trip tests for the container envelope (task 2.1).

use keyman_core::envelope::*;

fn fixture_blobs() -> Vec<(Vec<u8>, Vec<u8>, &'static str)> {
    // (payload, salt, password)
    vec![
        (b"{}".to_vec(), vec![1; 16], "fixture-password-1"),
        (
            br#"{"items":[],"settings":{}}"#.to_vec(),
            (0u8..16).collect(),
            "fixture-password-2",
        ),
        ("unicode payload: 🔐 passcode".as_bytes().to_vec(), vec![0xAB; 16], "pässwörd"),
    ]
}

#[test]
fn round_trips_encrypt_decrypt() {
    for (payload, salt, password) in fixture_blobs() {
        let key = derive_key(password, &salt, PBKDF2_ITERATIONS).unwrap();
        let sealed = seal(&payload, &key, &salt, PBKDF2_ITERATIONS).unwrap();

        // The envelope must carry the pinned salt + parameters.
        let blob: EncryptedBlob = serde_json::from_slice(&sealed).unwrap();
        assert_eq!(blob.salt, salt);
        assert_eq!(blob.iterations, PBKDF2_ITERATIONS);
        assert_eq!(blob.kdf, "PBKDF2-HMAC-SHA256");
        assert_eq!(blob.version, 1);

        let opened = decrypt(&sealed, password).unwrap();
        assert_eq!(opened, payload, "payload must round-trip");

        // Wrong password must fail, not return garbage.
        assert!(decrypt(&sealed, "wrong").is_err());
    }
}

#[test]
fn sealed_data_is_combined_nonce_ct_tag() {
    let key = derive_key("pw", &[7; 16], PBKDF2_ITERATIONS).unwrap();
    let sealed = seal(b"abc", &key, &[7; 16], PBKDF2_ITERATIONS).unwrap();
    let blob: EncryptedBlob = serde_json::from_slice(&sealed).unwrap();
    // 12 nonce + ciphertext(3) + 16 tag
    assert_eq!(blob.sealed_data.len(), 12 + 3 + 16);
}

#[test]
fn rejects_bad_envelopes() {
    assert!(decrypt(b"not json", "pw").is_err());
    assert!(decrypt(b"{\"version\":2}", "pw").is_err());
}

#[test]
fn derive_key_is_deterministic() {
    let a = derive_key("same", &[9; 16], 1000).unwrap();
    let b = derive_key("same", &[9; 16], 1000).unwrap();
    assert_eq!(a, b);
    // A different salt must derive a different key.
    let c = derive_key("same", &[8; 16], 1000).unwrap();
    assert_ne!(a, c);
}
