//! TOTP display (task 4.7): RFC 6238 code generation with per-algorithm
//! countdown, mirroring Swift `TOTPGenerator`. The secret never crosses the
//! IPC boundary; the frontend receives only the current code + countdown.

use crate::schema::TotpAlgorithm;

const BASE32_ALPHABET: &[u8] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";

/// Swift `base32Decode` parity: uppercase, strip '=', ignore non-alphabet.
pub fn base32_decode(string: &str) -> Option<Vec<u8>> {
    let cleaned: String = string
        .to_uppercase()
        .replace('=', "")
        .chars()
        .filter(|c| BASE32_ALPHABET.contains(&(*c as u8)))
        .collect();
    if cleaned.is_empty() {
        return None;
    }
    let mut bits = 0usize;
    let mut value: u32 = 0;
    let mut result = Vec::new();
    for char in cleaned.chars() {
        let idx = BASE32_ALPHABET.iter().position(|&b| b == char as u8)?;
        value = (value << 5) | idx as u32;
        bits += 5;
        if bits >= 8 {
            bits -= 8;
            result.push(((value >> bits) & 0xff) as u8);
        }
    }
    if result.is_empty() {
        None
    } else {
        Some(result)
    }
}

fn hmac(algorithm: TotpAlgorithm, key: &[u8], message: &[u8]) -> Vec<u8> {
    use hmac::{Hmac, Mac};
    use sha2::{Sha256, Sha512};
    fn sign<M: Mac>(key: &[u8], message: &[u8]) -> Vec<u8>
    where
        M: hmac::Mac + hmac::digest::KeyInit,
        M::OutputSize: hmac::digest::generic_array::ArrayLength<u8>,
    {
        let mut mac = <M as hmac::Mac>::new_from_slice(key).expect("hmac key");
        mac.update(message);
        mac.finalize().into_bytes().to_vec()
    }
    match algorithm {
        TotpAlgorithm::Sha1 => {
            use sha1::Sha1;
            sign::<Hmac<Sha1>>(key, message)
        }
        TotpAlgorithm::Sha256 => sign::<Hmac<Sha256>>(key, message),
        TotpAlgorithm::Sha512 => sign::<Hmac<Sha512>>(key, message),
    }
}

/// Generate a TOTP code for an explicit counter (RFC 6238 test path).
pub fn code_for_counter(
    secret_base32: &str,
    algorithm: TotpAlgorithm,
    digits: usize,
    counter: u64,
) -> Option<String> {
    let key = base32_decode(secret_base32)?;
    let mut big_counter = counter.to_be_bytes();
    let hash = hmac(algorithm, &key, &big_counter);
    big_counter.fill(0); // keep the borrow honest; not security-relevant
    let offset = (hash.last()? & 0x0f) as usize;
    let bin_code = ((hash[offset] & 0x7f) as u32) << 24
        | (hash[offset + 1] as u32) << 16
        | (hash[offset + 2] as u32) << 8
        | hash[offset + 3] as u32;
    let modulus = 10u32.pow(digits as u32);
    Some(format!("{:0width$}", bin_code % modulus, width = digits))
}

/// Current code for a time step (Swift `generate`).
pub fn current_code(secret_base32: &str, algorithm: TotpAlgorithm, digits: usize, time_step: u64) -> Option<String> {
    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0);
    let counter = now / time_step;
    code_for_counter(secret_base32, algorithm, digits, counter)
}

/// Remaining seconds in the current time step (Swift `remainingSeconds`).
pub fn remaining_seconds(time_step: u64) -> u64 {
    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0);
    time_step - (now % time_step)
}

#[cfg(test)]
mod tests {
    use super::*;

    // RFC 4648 test vectors (Swift suite parity).
    #[test]
    fn base32_vectors() {
        // Swift: base32Decode("MY") == "f"
        assert_eq!(base32_decode("MY"), Some(b"f".to_vec()));
        assert_eq!(base32_decode("JBSWY3DPEHPK3PXP").map(|d| d.len()), Some(10));
        assert_eq!(base32_decode(""), None);
        assert_eq!(base32_decode("===="), None);
    }

    // RFC 6238 test vectors (SHA1, base32 of "12345678901234567890").
    #[test]
    fn rfc6238_sha1_vectors() {
        let secret = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ";
        // Canonical RFC 6238 Appendix B vectors (8 digits, SHA1).
        let expected: [(u64, &str); 6] = [
            (59, "94287082"),
            (1111111109, "07081804"),
            (1111111111, "14050471"),
            (1234567890, "89005924"),
            (2000000000, "69279037"),
            (20000000000, "65353130"),
        ];
        for (t, code) in expected {
            let counter = t / 30;
            assert_eq!(
                code_for_counter(secret, TotpAlgorithm::Sha1, 8, counter).as_deref(),
                Some(code),
                "counter {counter} (t={t})"
            );
        }
        // 6-digit shape used by the Swift UI suite.
        assert_eq!(
            code_for_counter(secret, TotpAlgorithm::Sha1, 6, 0).as_deref(),
            Some("755224")
        );
    }

    #[test]
    fn current_code_is_six_digits_and_matches_counter() {
        let secret = "JBSWY3DPEHPK3PXP";
        let code = current_code(secret, TotpAlgorithm::Sha1, 6, 30).unwrap();
        assert_eq!(code.len(), 6);
        assert!(code.chars().all(|c| c.is_ascii_digit()));
        let now_counter = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_secs()
            / 30;
        assert_eq!(
            code,
            code_for_counter(secret, TotpAlgorithm::Sha1, 6, now_counter).unwrap()
        );
    }

    #[test]
    fn remaining_seconds_in_range() {
        let r = remaining_seconds(30);
        assert!(r >= 1 && r <= 30);
    }
}
