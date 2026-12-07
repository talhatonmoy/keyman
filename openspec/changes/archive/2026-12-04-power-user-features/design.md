## Context

KeyMan serves a user who is accumulating dozens of credentials. The current feature set — search, copy, two categories, basic tags — doesn't scale beyond ~20 items. This proposal adds the features that power users of password managers expect: TOTP, favorites, structured tags, import from competitors, duplicate detection, flexible sorting, an audit trail, password history, and a recovery seed phrase. These features are individually medium-complexity (50–200 lines each) and collectively transform KeyMan's utility.

## Goals / Non-Goals

**Goals:**
- Display live TOTP codes for credentials that have 2FA, using only `CryptoKit.HMAC`.
- Let users pin favorite items to the top of the list.
- Upgrade tags from a comma-separated string to a structured, autocompleted, filterable array.
- Support importing credentials from Bitwarden, 1Password, Chrome, and generic CSV.
- Warn when a duplicate credential is being saved.
- Support sorting the credential list by name, date, and usage.
- Track when each item was last viewed/copied and how many times.
- Retain the last 5 secrets per item as a rolling history for accidental overwrite recovery.
- Offer an optional BIP39 recovery seed phrase at vault creation as an alternative unlock path.

**Non-Goals:**
- No TOTP QR code scanning (manual secret entry only).
- No favorite ordering beyond float-to-top (no drag-to-reorder).
- No tag hierarchy or color coding.
- No import from every imaginable format (the four listed cover >90% of the market).
- No fuzzy duplicate detection (exact match on normalized title + account + kind only).
- No sort animation or sections (simple reorder).
- No export of audit log or per-item statistics.
- No password history compaction or archival beyond 5 entries.
- No BIP39 passphrase support (seed only, no additional passphrase).
- No integration with hardware security keys.

## Decisions

### D1 — TOTP using `CryptoKit.HMAC`

Store `totpSecret: String?` (base32-encoded) on `CredentialItem`. A new `TOTPGenerator` utility produces 6-digit codes from the secret using RFC 6238 (TOTP) with SHA-1 (default for Google Authenticator compatibility), SHA-256, and SHA-512 support. Default time step: 30 seconds.

**Display:** in `CredentialRow`, when `totpSecret != nil`, render the current code and a circular progress bar showing remaining validity. Code updates every second via a `Timer` in `AppState`. The timer fires on a 1-second interval and updates an `@Published var currentTime = Date()`; `CredentialRow` computes the code from `totpSecret` + `currentTime`. The code is never stored — computed from time and secret.

**Why SHA-1 default, not SHA-256:** most services issue TOTP secrets for Google Authenticator, which uses SHA-1. A `totpAlgorithm` field on `CredentialItem` defaults to `.sha1` for backward compat. Supporting SHA-256/512 covers services that specify a different algorithm.

**Why `CryptoKit.HMAC`, not `CommonCrypto`:** `CryptoKit` is already linked (used for AES-GCM). It's Swift-native, no bridging needed. HMAC + SHA-1/SHA-256 are directly available.

### D2 — Favorites

Add `var isFavorite: Bool = false` to `CredentialItem`. In `AppState.filteredItems`, split the list into favorites (sorted by `updatedAt` desc) and non-favorites (sorted by the current sort order), then concatenate. A subtle divider line separates the groups.

**Toggle:** star button in `CredentialRow` (☆/★). Also a checkbox in the editor. Toggle calls `app.toggleFavorite(for: item)` which updates the item in the vault and re-saves.

**Why a computed split in `filteredItems`, not a separate section:** keeps the existing `ForEach` loop structure. The divider is a conditional `Divider()` inserted after the last favorite item.

### D3 — Tags as `[String]`

Change `CredentialItem.tags` from `String` to `[String]`. On decode, if the stored value is a string (old format), split by comma and trim whitespace; if it's an array (new format), decode directly. On encode, always write as a JSON array (`["tag1", "tag2"]`).

**Tag autocomplete:** in `CredentialEditorView`, the tags field becomes a custom `TagEditor` component: a text field that, on comma or return, adds the current token to a list of chips. Autocomplete dropdown sourced from `app.allTags` (a computed property: `Set(vault.items.flatMap { $0.tags })`).

**Tag filtering:** below the search bar in `MainVaultView`, render clickable tag chips for the `allTags` set. Clicking a chip toggles a filter: `app.activeTagFilter: String?`. When set, `filteredItems` further filters to items containing that tag. Tag chips show count in parentheses. Active filter chip is highlighted.

**Why `[String]` stored as JSON array, not comma-separated string with escaping:** proper array encoding avoids escaping edge cases (tags containing commas). `Codable` handles it natively. The migration code path is a one-time check on decode.

### D4 — Import parsers

Create a standalone `ImportParser` utility (pure functions, no state) that converts foreign formats to `[CredentialItem]`:

- **Bitwarden JSON:** parse the top-level `items` array. Map `type` 1 (login) → `.password`, type 2 (secure note) → `.password` with notes, type 3 (card) → metadata in notes. Extract `login.username` / `login.password` / `name` / `login.uris[0].uri` / `notes` / `fields[].{name,value}`.
- **1Password 1PUX:** parse the zip structure, extract `.1pux/item/` files, map `details.loginFields[]` to account+secret, `overview.title` → title, `overview.url` → baseURL.
- **Chrome CSV:** parse columns: `name,url,username,password`. Map to `.password` kind.
- **Generic CSV:** columns: `kind,title,account,secret,notes,tags,baseURL,model`. Parse kind string → `String` (category). Optional columns default to empty/nil.

**Import UX:** Settings → "Import from…" → file picker filtered to supported types → parse → show preview list with checkboxes → "Import N items" button. Preview shows: kind icon, title, account, duplicate indicator (⚠ if matching existing). User can uncheck items they don't want to import. On confirm, items are upserted (skip duplicates, add new).

**Why async off-main-thread:** parsing thousands of items can take a second. Use `DispatchQueue.global` with progress reporting via `workingMessage`.

### D5 — Duplicate detection

Before `AppState.save()`, check the normalized key: `(draft.kind, draft.title.lowercased().trimmingCharacters(in: .whitespaces), draft.account.lowercased().trimmingCharacters(in: .whitespaces))`. If an existing item matches (excluding the item being edited), show `NSAlert` with three buttons: "Add Anyway" (save new item), "Merge" (update the existing item's fields with the draft values), "Cancel" (close alert, stay in editor). Alert shows both items' titles and accounts.

**Why `NSAlert` and not an overlay:** the save path is triggered from a sheet (editor); another sheet on top is the standard macOS pattern. An overlay would need a third window layer.

**Why lowercased trimmed match, not fuzzy:** exact match catches the common case (re-adding the same service). Fuzzy matching creates false positives (e.g., "OpenAI Production" vs "OpenAI Staging" — different, but fuzzy would flag). Users can ignore the warning for genuinely different items.

### D6 — Sort options

Add `enum SortOrder: String, Codable, CaseIterable { case updatedAtDesc, nameAsc, nameDesc, createdAtDesc, mostUsed }`. Store in `VaultSettings.sortOrder` (default `.updatedAtDesc`). `AppState.filteredItems` applies the sort after filtering:

- `.updatedAtDesc`: current behavior.
- `.nameAsc` / `.nameDesc`: `title.localizedCaseInsensitiveCompare`.
- `.createdAtDesc`: `createdAt` descending.
- `.mostUsed`: `viewCount + copyCount` descending (both audit fields from D8), fallback to `.updatedAtDesc` for ties.

**UI:** a `Picker` in the main vault header, next to the search bar. Label: "Sort: Recently Updated" / "Sort: Name A–Z" etc.

**Why no custom order (drag-to-reorder):** adds significant UX complexity (drag handles, persistence of order indices). Pinning + sort covers the organizational needs without the implementation cost.

### D7 — Audit fields

Add to `CredentialItem`:
- `var lastViewedAt: Date?` — updated when `revealSecret(for:)` succeeds.
- `var lastCopiedAt: Date?` — updated when `copySecret(for:)` succeeds.
- `var viewCount: Int = 0` — incremented on reveal.
- `var copyCount: Int = 0` — incremented on copy.

All four are optional/additive with defaults (`nil`, `0`). Displayed in the editor view under a read-only "Activity" section: "Viewed: 12 times (last: Jul 28, 2026)" / "Copied: 5 times (last: Jul 29, 2026)".

**Why `viewCount`/`copyCount` instead of a full audit log:** a counter is cheap (<8 bytes) and sufficient for the use case (identifying unused/stale credentials). A full log (timestamp + action per event) would grow unboundedly and add complexity.

**Why these are non-sensitive:** view/copy timestamps and counts reveal usage patterns but no secret content. They're stored in the same encrypted vault so they're protected at rest.

### D8 — Password history

Add `var secretHistory: [SecretEntry]` to `CredentialItem`. `SecretEntry` has `secret: String` and `changedAt: Date`. When `upsert` is called with a new secret that differs from the current `item.secret`:
- Prepend `SecretEntry(secret: currentSecret, changedAt: Date())` to `secretHistory`.
- Trim to last 5 entries (`secretHistory.prefix(5)`).

Display in editor: a disclosure group "Password History (N)" that expands to show dated entries with reveal/copy buttons. Each historical secret is obscured by default (••••••••) with an eye toggle. Copy copies the historical secret to clipboard with the same clear timer.

**Why rolling 5, not unbounded:** balances recovery value against vault size. 5 secrets × ~100 chars each × 100 items = ~50KB. Negligible.

**Why no history on create:** only on edit (when a prior secret exists). The first secret has no history.

### D9 — BIP39 recovery seed phrase

At vault creation (`SetupView` → "Create Vault"):
1. After successful `createVault`, generate 128 bits from `SecRandomCopyBytes`.
2. Encode to 12 BIP39 words using the standard wordlist.
3. Derive a 256-bit seed from the mnemonic via PBKDF2-HMAC-SHA512 with `"mnemonic" + passphrase` (empty passphrase) and 2048 iterations (BIP39 standard).
4. Store the derived seed's SHA-256 hash in `VaultSettings.recoverySeedHash: Data` (NOT the seed or mnemonic itself).
5. Display the 12 words on screen with a "Write these down" prompt. Show only once. "I've saved my recovery phrase" button dismisses.
6. The vault is created with both the user-chosen master password AND the recovery phrase — either can unlock.

**Unlock with recovery phrase:** on `UnlockView`, a "Recover from seed phrase" link opens a text field accepting 12 space-separated words. On submit: derive seed from mnemonic, SHA-256 hash, compare to `VaultSettings.recoverySeedHash`. If match, use the derived seed as the PBKDF2 password for vault decryption (salt + iterations from the encrypted blob). This works because the salt is stored in the blob header.

**Why PBKDF2 the seed, not use seed as encryption key directly:** the vault's key derivation uses PBKDF2-HMAC-SHA256 with 210k iterations on the password. A BIP39 seed is already 64 bytes of derived key material; using it directly as the `SymmetricKey` would bypass the iteration budget. Instead, treat the seed as the "password" input to the existing `deriveKey` path — this preserves the 210k iteration hardening for both password and recovery unlocks.

**Why hash, not encrypt the recovery seed:** we never store the seed itself. The hash is a one-way check. If the hash is exposed (e.g., from a backup), an attacker must brute-force the 128-bit entropy space — computationally infeasible.

**Opt-in:** the seed phrase step is shown after vault creation. User can skip it (no recovery path). The setting `hasRecoveryPhrase: Bool` tracks opt-in status. Skipping shows a one-time warning: "Without a recovery phrase, a lost master password means permanent data loss."

## Risks / Trade-offs

- **[TOTP secret stored alongside credential secret]** → Mitigation: both are encrypted at rest by the same vault key. If the vault is unlocked, both are accessible — same as any password manager.
- **[TOTP clock drift]** → TOTP uses `Date()` (system time). If the system clock is wrong, codes won't match. The 30-second window and the progress bar help diagnose clock issues.
- **[Tag migration: comma-separated tags with commas in tag values]** → Existing tags are free-text; a tag like `"api, prod"` was a single entry with a comma in the name. On migration, splitting by comma would break this. **Decision:** on first decode, check if stored value is a string. If so, split by comma and trim. Accept that old multi-word tags with intentional commas will be split. This is an edge case; the user can re-merge them in the new UI. Document the migration behavior.
- **[Import from 1PUX: format changes over time]** → 1PUX is a documented format but 1Password may change it. The parser handles failures gracefully: skip unparseable items, report skipped count.
- **[Audit fields increase vault size]** → 4 fields × ~20 bytes = 80 bytes per item. 100 items = 8KB. Negligible.
- **[Password history: secrets stored multiple times]** → Encryption cost unchanged (still AES-GCM on a slightly larger plaintext). The history provides a safety net that justifies the marginal size increase.
- **[Recovery seed: user loses both password and seed phrase]** → Same as any password manager. The seed phrase is an additional recovery path, not a replacement for the password. Both are needed for maximum safety; losing both means permanent data loss. This is clearly communicated.
- **[Recovery seed: 12 words = 128 bits, not 256 bits]** → 128 bits of entropy is sufficient for a personal vault. Bitcoin wallets use 128 bits for BIP39. 24 words (256 bits) is overkill for a password manager. If the user wants more, they can extend by choosing a 24-word phrase — but we default to 12 for usability.

## Migration Plan

1. All new fields are additive with defaults (`nil`, `false`, `[]`, `0`). Existing vaults load unchanged; existing items get defaults.
2. Tag migration: on first unlock, detect old `String` tags → split by comma → store as `[String]`. Save the migrated vault.
3. `CredentialKind` migration: if Tier 1 (`quick-wins-ux-polish`) was applied first, `kind` is already `String` and no migration needed. If not, `kind` is still `CredentialKind` enum; the TOTP feature doesn't depend on the kind change.
4. Rollback: revert to prior build. New fields (totpSecret, isFavorite, tags array, audit fields, history, recovery seed hash) are decoded as unknown keys by old Codable and ignored. Data loss: tag format reversion means tags decode as empty string (since old decoder expects `String`). Mitigation: old decoder's `init(from:)` for tags should fallback gracefully. **Decision:** keep `tags` decoding as `String` in old code, but emit a migration warning on the first save after rollback.

## Open Questions

- TOTP algorithm: SHA-1 default, store algorithm per-item? Decision: SHA-1 default with optional override field.
- Favorites divider: should it show count? Decision: yes — "★ Favorites (3)" above the divider.
- Tag migration edge case: user has `"api, prod"` as a single tag meaning "api, prod" (not two tags "api" and "prod"). Decision: document the split behavior; users can re-tag after migration.
- Import: should we preserve original `.keymanbackup` on import? Decision: import is additive, not destructive. Existing vault is not overwritten; imported items are upserted.
- Recovery seed: should we allow re-deriving the seed phrase (view it again)? Decision: no. The seed phrase is shown once. If lost, the password is the sole unlock method. This is the standard security model for recovery phrases.
