//! Model testing (tasks 4.4/4.5): one bounded, non-streaming OpenAI-
//! compatible chat-completion probe against `{baseURL}/chat/completions`
//! with the selected stored key, mirroring Swift `ModelTestService`.
//! Networking lives in the app crate; this module owns request building,
//! availability validation, response interpretation, and the provider-error
//! redaction algorithm (8–20-char prefix/suffix excerpts, Bearer regex,
//! 1200-char cap).

use serde_json::Value;

pub const REQUEST_TIMEOUT_SECS: u64 = 20;
pub const RESOURCE_TIMEOUT_SECS: u64 = 30;
/// Upper bound for a provider response body. Anything larger is treated as an
/// unreadable response instead of buffering unbounded data in memory.
pub const MAX_RESPONSE_BYTES: u64 = 1_048_576;

#[derive(Debug, Clone, PartialEq, thiserror::Error)]
pub enum ModelTestError {
    #[error("Base URL is not a valid HTTP(S) URL.")]
    InvalidUrl,
    #[error("Request failed (HTTP {0}).")]
    HttpStatus(u16),
    #[error("{message}")]
    ProviderMessage { status: u16, message: String },
    #[error("Request timed out.")]
    Timeout,
    #[error("Could not reach the provider.")]
    TransportFailure,
    #[error("Provider returned an unreadable response.")]
    InvalidResponse,
    #[error("Test cancelled.")]
    Cancelled,
    #[error("No API key is available for this credential.")]
    NoKey,
}

/// The request the app crate sends (pure data; no network here).
#[derive(Debug, PartialEq)]
pub struct BuiltRequest {
    pub url: String,
    pub method: &'static str,
    pub content_type: String,
    pub authorization: String,
    pub body: String,
}

/// Base-URL validation without loading credentials or starting a request.
pub fn is_valid_base_url(value: Option<&str>) -> bool {
    let Some(value) = value else { return false };
    let trimmed = value.trim();
    if trimmed.is_empty() {
        return false;
    }
    let lower = trimmed.to_lowercase();
    let after_scheme = if let Some(rest) = lower.strip_prefix("https://") {
        rest
    } else if let Some(rest) = lower.strip_prefix("http://") {
        rest
    } else {
        return false;
    };
    let host = after_scheme
        .split(['/', '?', '#'])
        .next()
        .unwrap_or_default();
    !host.is_empty() && !host.contains(char::is_whitespace)
}

/// Builds the request (Swift `makeRequest`); no network is performed.
pub fn build_request(base_url: &str, model: &str, key_secret: &str) -> Result<BuiltRequest, ModelTestError> {
    if !is_valid_base_url(Some(base_url)) {
        return Err(ModelTestError::InvalidUrl);
    }
    let mut trimmed = base_url.trim();
    while trimmed.ends_with('/') {
        trimmed = &trimmed[..trimmed.len() - 1];
    }
    let body = serde_json::json!({
        "model": model,
        "messages": [{"role": "user", "content": "Ping"}],
        "stream": false,
        "max_tokens": 1,
    })
    .to_string();
    Ok(BuiltRequest {
        url: format!("{trimmed}/chat/completions"),
        method: "POST",
        content_type: "application/json".to_string(),
        authorization: format!("Bearer {key_secret}"),
        body,
    })
}

/// Extracts only the provider's structured error message, with credential
/// echoes redacted (Swift `providerErrorMessage`).
pub fn provider_error_message(data: &[u8], key_secret: &str) -> Option<String> {
    let json: Value = serde_json::from_slice(data).ok()?;
    let candidate: Option<String> = if let Some(error) = json.get("error") {
        if let Some(message) = error.get("message").and_then(|m| m.as_str()) {
            Some(message.to_string())
        } else if let Some(message) = error.as_str() {
            Some(message.to_string())
        } else {
            None
        }
    } else {
        json.get("message")
            .and_then(|m| m.as_str())
            .or_else(|| json.get("detail").and_then(|d| d.as_str()))
            .map(|s| s.to_string())
    };
    let mut message = candidate?.trim().to_string();
    if message.is_empty() {
        return None;
    }

    // Redact echoes of the stored key, including prefix/suffix excerpts
    // (8–20 chars), longest first so shorter excerpts cannot reappear.
    if !key_secret.is_empty() {
        let mut sensitive: Vec<String> = vec![
            key_secret.to_string(),
            format!("Bearer {key_secret}"),
        ];
        let chars: Vec<char> = key_secret.chars().collect();
        if chars.len() >= 8 {
            let max = 20usize.min(chars.len());
            for length in 8..=max {
                let suffix: String = chars[chars.len() - length..].iter().collect();
                let prefix: String = chars[..length].iter().collect();
                sensitive.push(suffix);
                sensitive.push(prefix);
            }
        }
        sensitive.sort_by(|a, b| b.chars().count().cmp(&a.chars().count()));
        for value in sensitive {
            if !value.is_empty() {
                message = message.replace(&value, "[redacted]");
            }
        }
    }

    // A Bearer value not identical to the stored key is still not public.
    message = redact_bearer(&message);
    Some(message.chars().take(1200).collect())
}

/// `Bearer [^\s,;"]+` → `Bearer [redacted]` (Swift regex parity).
fn redact_bearer(message: &str) -> String {
    let bytes = message.as_bytes();
    let mut out = String::with_capacity(message.len());
    let mut i = 0;
    while i < bytes.len() {
        if message[i..].starts_with("Bearer") {
            let after = &message[i + 6..];
            let mut spaces = 0;
            let mut rest = after;
            while rest.starts_with(' ') {
                spaces += 1;
                rest = &rest[1..];
            }
            if spaces >= 1 {
                // Value runs until whitespace or a terminator.
                let mut end = 0;
                for c in rest.chars() {
                    if c.is_whitespace() || c == ',' || c == ';' || c == '"' {
                        break;
                    }
                    end += c.len_utf8();
                }
                if end > 0 {
                    out.push_str("Bearer ");
                    out.push_str("[redacted]");
                    let consumed = rest[..end].len();
                    i += 6 + spaces + consumed;
                    continue;
                }
            }
        }
        let ch = message[i..].chars().next().unwrap();
        out.push(ch);
        i += ch.len_utf8();
    }
    out
}

/// Interpret a completed response (the `testModel` decision logic minus
/// transport). 2xx with ≥1 choice succeeds.
pub fn interpret_response(status: u16, data: &[u8], key_secret: &str) -> Result<(), ModelTestError> {
    if !(200..300).contains(&status) {
        if let Some(message) = provider_error_message(data, key_secret) {
            return Err(ModelTestError::ProviderMessage { status, message });
        }
        return Err(ModelTestError::HttpStatus(status));
    }
    let decoded: Value = serde_json::from_slice(data).map_err(|_| ModelTestError::InvalidResponse)?;
    let choices = decoded
        .get("choices")
        .and_then(|c| c.as_array())
        .ok_or(ModelTestError::InvalidResponse)?;
    if choices.is_empty() {
        return Err(ModelTestError::InvalidResponse);
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn request_building_matches_swift() {
        let request = build_request("https://api.example.com/v1/", "gpt-example", "sk-test-secret")
            .expect("valid base URL");
        assert_eq!(request.url, "https://api.example.com/v1/chat/completions");
        assert_eq!(request.method, "POST");
        assert_eq!(request.authorization, "Bearer sk-test-secret");
        assert_eq!(request.content_type, "application/json");
        let body: Value = serde_json::from_str(&request.body).unwrap();
        assert_eq!(body["model"], "gpt-example");
        assert_eq!(body["stream"], false);
        assert_eq!(body["max_tokens"], 1);
        let messages = body["messages"].as_array().unwrap();
        assert_eq!(messages.len(), 1);
        assert_eq!(messages[0]["content"], "Ping");
    }

    #[test]
    fn invalid_base_urls_rejected_without_network() {
        for bad in ["not a url", "ftp://x.com", "/relative/only", "", "https:///missing-host"] {
            assert!(
                matches!(build_request(bad, "m", "k"), Err(ModelTestError::InvalidUrl)),
                "invalid base URL {bad:?} must throw"
            );
        }
    }

    #[test]
    fn availability_validation_matches_swift() {
        assert!(is_valid_base_url(Some("https://localhost:443/v1")));
        assert!(is_valid_base_url(Some("http://127.0.0.1:11434/v1/")));
        for value in [None, Some(""), Some("relative"), Some("ftp://example.com"), Some("https:///missing-host")] {
            assert!(
                !is_valid_base_url(value),
                "invalid base URL should not enable testing: {value:?}"
            );
        }
    }

    #[test]
    fn success_and_safe_failures_match_swift() {
        // 2xx with one choice succeeds.
        assert_eq!(
            interpret_response(200, br#"{"choices":[{"delta":{}}]}"#, "sk-1"),
            Ok(())
        );
        // 401 with an echo-like body: only the status surfaces, no key or
        // body text in the message.
        let err = interpret_response(401, b"invalid key sk-1 provided", "sk-1").unwrap_err();
        match err {
            ModelTestError::HttpStatus(401) => {}
            other => panic!("expected httpStatus(401), got {other:?}"),
        }
        // Structured provider diagnostics keep their exact own message.
        let err = interpret_response(
            403,
            br#"{"error":{"type":"permission_error","message":"This model requires verification before use."}}"#,
            "sk-1",
        )
        .unwrap_err();
        match err {
            ModelTestError::ProviderMessage { status, message } => {
                assert_eq!(status, 403);
                assert_eq!(message, "This model requires verification before use.");
            }
            other => panic!("expected providerMessage, got {other:?}"),
        }
        // Unreadable 2xx body.
        assert_eq!(
            interpret_response(200, b"<html>", "sk-1"),
            Err(ModelTestError::InvalidResponse)
        );
    }

    #[test]
    fn redaction_covers_echoes_and_bearer() {
        // Full key echo.
        let m = provider_error_message(
            br#"{"error":{"message":"invalid key sk-abcdef123456 provided by user"}}"#,
            "sk-abcdef123456",
        )
        .unwrap();
        assert!(!m.contains("sk-abcdef123456"), "full key must be redacted: {m}");
        assert!(m.contains("[redacted]"));

        // Prefix/suffix excerpts (8–20 chars) redacted while preserving the
        // provider's own wording.
        let m = provider_error_message(
            br#"{"message":"request failed for bearer sk-abcdef1234 in chain"}"#,
            "sk-abcdef123456",
        )
        .unwrap();
        assert!(!m.contains("sk-abcdef123456"));
        assert!(!m.contains("sk-abcdef1234"), "8-char prefix excerpt must be redacted: {m}");
        assert!(m.contains("request failed for bearer"));

        // A Bearer value not identical to the stored key is still redacted.
        let m = provider_error_message(
            br#"{"message":"Authorization Bearer sk-somebody-else-token rejected"}"#,
            "sk-abcdef123456",
        )
        .unwrap();
        assert_eq!(m, "Authorization Bearer [redacted] rejected");

        // Non-JSON bodies surface no message text.
        assert_eq!(provider_error_message(b"plain text error", "sk-1"), None);
    }

    #[test]
    fn message_capped_at_1200_chars() {
        let long = "x".repeat(2000);
        let body = format!("{{\"message\":\"{long}\"}}");
        let m = provider_error_message(body.as_bytes(), "sk-1").unwrap();
        assert_eq!(m.chars().count(), 1200);
    }
}
