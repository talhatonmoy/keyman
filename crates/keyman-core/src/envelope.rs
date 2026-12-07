//! Container envelope: JSON envelope + PBKDF2-HMAC-SHA256 (210k) + AES-256-GCM.
//!
//! Mirrors Swift `CryptoBox` byte-for-byte:
//! - envelope JSON `{version, kdf, iterations, salt, sealedData}`
//! - `sealedData` = AES-GCM combined representation: 12-byte nonce ‖
//!   ciphertext ‖ 16-byte tag
//! - field order alphabetical to match Swift `.sortedKeys`

use aes_gcm::{
    aead::{Aead, KeyInit, Payload},
    Aes256Gcm, Nonce,
};
use rand::RngCore;
use serde::{Deserialize, Serialize};

/// PBKDF2 iteration count frozen by the interchange contract.
pub const PBKDF2_ITERATIONS: u32 = 210_000;

const KEY_LEN: usize = 32;
const NONCE_LEN: usize = 12;
const TAG_LEN: usize = 16;

mod base64_bytes {
    use base64::Engine as _;
    use serde::{Deserialize, Deserializer, Serializer};
    pub fn serialize<S: Serializer>(v: &[u8], s: S) -> Result<S::Ok, S::Error> {
        let engine = base64::engine::general_purpose::STANDARD;
        s.serialize_str(&engine.encode(v))
    }
    pub fn deserialize<'de, D: Deserializer<'de>>(d: D) -> Result<Vec<u8>, D::Error> {
        let st = String::deserialize(d)?;
        base64::engine::general_purpose::STANDARD
            .decode(st.as_bytes())
            .map_err(serde::de::Error::custom)
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct EncryptedBlob {
    // Field order = Swift .sortedKeys alphabetical order.
    pub iterations: u32,
    pub kdf: String,
    #[serde(with = "base64_bytes")]
    pub salt: Vec<u8>,
    #[serde(with = "base64_bytes", rename = "sealedData")]
    pub sealed_data: Vec<u8>,
    pub version: u32,
}

#[derive(Debug, thiserror::Error)]
pub enum EnvelopeError {
    #[error("Could not derive an encryption key.")]
    KeyDerivationFailed,
    #[error("The encrypted file is invalid or corrupted.")]
    InvalidBlob(String),
}

impl From<serde_json::Error> for EnvelopeError {
    fn from(e: serde_json::Error) -> Self {
        EnvelopeError::InvalidBlob(e.to_string())
    }
}

/// Derive a 32-byte AES key from password + salt + iterations
/// (PBKDF2-HMAC-SHA256; byte-identical to CommonCrypto / CryptoKit path).
pub fn derive_key(password: &str, salt: &[u8], iterations: u32) -> Result<[u8; 32], EnvelopeError> {
    use hmac::Hmac;
    use pbkdf2::pbkdf2;
    use sha2::Sha256;
    let mut out = [0u8; KEY_LEN];
    pbkdf2::<Hmac<Sha256>>(password.as_bytes(), salt, iterations, &mut out)
        .map_err(|_| EnvelopeError::KeyDerivationFailed)?;
    Ok(out)
}

/// 16-byte random salt, same length as Swift `randomSalt()`.
pub fn random_salt() -> Vec<u8> {
    let mut salt = vec![0u8; 16];
    rand::thread_rng().fill_bytes(&mut salt);
    salt
}

/// Encrypt `data` with a fresh salt (Swift `CryptoBox.encrypt(data, password:)`).
pub fn encrypt(data: &[u8], password: &str) -> Result<Vec<u8>, EnvelopeError> {
    let salt = random_salt();
    let key = derive_key(password, &salt, PBKDF2_ITERATIONS)?;
    seal(data, &key, &salt, PBKDF2_ITERATIONS)
}

/// Encrypt with a pre-derived key and pinned salt (Swift `encrypt(_:using:salt:)`).
pub fn seal(data: &[u8], key: &[u8; 32], salt: &[u8], iterations: u32) -> Result<Vec<u8>, EnvelopeError> {
    let cipher = Aes256Gcm::new_from_slice(key).map_err(|_| EnvelopeError::KeyDerivationFailed)?;
    let mut nonce_bytes = vec![0u8; NONCE_LEN];
    rand::thread_rng().fill_bytes(&mut nonce_bytes);
    let nonce = Nonce::from_slice(&nonce_bytes);
    // AES-GCM combined representation: nonce ‖ ciphertext ‖ tag,
    // matching CryptoKit's `sealedBox.combined`. RustCrypto's `encrypt`
    // returns ciphertext ‖ tag only, so the nonce is prefixed here.
    let ct_and_tag = cipher
        .encrypt(nonce, Payload { msg: data, aad: &[] })
        .map_err(|e| EnvelopeError::InvalidBlob(format!("seal failed: {e}")))?;
    let mut sealed_data = nonce_bytes;
    sealed_data.extend_from_slice(&ct_and_tag);
    let blob = EncryptedBlob {
        iterations,
        kdf: "PBKDF2-HMAC-SHA256".to_string(),
        salt: salt.to_vec(),
        sealed_data: sealed_data,
        version: 1,
    };
    Ok(serde_json::to_vec(&blob)?)
}

/// Decrypt an envelope blob with the password (Swift `CryptoBox.decrypt`).
pub fn decrypt(envelope: &[u8], password: &str) -> Result<Vec<u8>, EnvelopeError> {
    let blob: EncryptedBlob = serde_json::from_slice(envelope)?;
    if blob.version != 1 {
        return Err(EnvelopeError::InvalidBlob(format!("version {}", blob.version)));
    }
    let key = derive_key(password, &blob.salt, blob.iterations)?;
    open_sealed(&blob.sealed_data, &key)
}

fn open_sealed(combined: &[u8], key: &[u8; 32]) -> Result<Vec<u8>, EnvelopeError> {
    if combined.len() < NONCE_LEN + TAG_LEN {
        return Err(EnvelopeError::InvalidBlob("sealed data too short".into()));
    }
    let (nonce, rest) = combined.split_at(NONCE_LEN);
    let cipher = Aes256Gcm::new_from_slice(key).map_err(|_| EnvelopeError::KeyDerivationFailed)?;
    cipher
        .decrypt(Nonce::from_slice(nonce), Payload { msg: rest, aad: &[] })
        .map_err(|_| EnvelopeError::InvalidBlob("authentication failed".into()))
}
