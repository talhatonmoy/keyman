//! ISO-8601 date passthrough. Swift's `.iso8601` strategy emits strings like
//! `2026-12-03T16:23:00Z`; we carry them verbatim so a decode→encode cycle
//! never mutates stored values, and only format fresh timestamps when Rust
//! creates new records.

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
pub struct IsoDate(pub String);

impl IsoDate {
    /// Current UTC time, Swift `.iso8601` format (second precision).
    pub fn now() -> IsoDate {
        let secs = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_secs())
            .unwrap_or(0) as i64;
        IsoDate(format_unix_seconds(secs))
    }

    pub fn from_unix_seconds(secs: i64) -> IsoDate {
        IsoDate(format_unix_seconds(secs))
    }

    /// Lexicographic comparison is a valid ordering for this format.
    pub fn as_str(&self) -> &str {
        &self.0
    }
}

/// Civil-date conversion (days → y/m/d) per Howard Hinnant's algorithm.
pub fn format_unix_seconds(secs: i64) -> String {
    let days = secs.div_euclid(86400);
    let rem = secs.rem_euclid(86400);
    let (hh, mm, ss) = (rem / 3600, (rem % 3600) / 60, rem % 60);
    // 1970-01-01 = day 0 → offset to 1970-03-01 era
    let z = days + 719_468;
    let era = z.div_euclid(146_097);
    let doe = z.rem_euclid(146_097);
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let y = yoe + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    let y = if m <= 2 { y + 1 } else { y };
    format!("{y:04}-{m:02}-{d:02}T{hh:02}:{mm:02}:{ss:02}Z")
}
