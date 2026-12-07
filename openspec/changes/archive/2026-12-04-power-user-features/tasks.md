## 1. TOTP support

- [x] 1.1 Create `TOTPGenerator` utility: `func generate(secret: Data, algorithm: TOTPAlgorithm, digits: Int, timeStep: Int) -> String`
- [x] 1.2 Support SHA-1, SHA-256, SHA-512 via `CryptoKit.HMAC`
- [x] 1.3 Add `totpSecret: String?` and `totpAlgorithm: TOTPAlgorithm` to `CredentialItem` (both optional, default SHA-1)
- [x] 1.4 Add a live TOTP timer in `AppState`: `@Published var totpTick = Date()` updated every second
- [x] 1.5 In `CredentialRow`, when `totpSecret != nil`, render live 6-digit code + circular progress bar
- [x] 1.6 Add TOTP secret field + algorithm picker in `CredentialEditorView` (API keys only, hidden for passwords)
- [x] 1.7 Add TOTP RFC 6238 test vectors to `Tests/`

## 2. Favorites

- [x] 2.1 Add `var isFavorite: Bool = false` to `CredentialItem` (Codable with default `false`)
- [x] 2.2 Update `filteredItems` to split favorites (sorted by `updatedAt` desc) + non-favorites (current sort)
- [x] 2.3 Add star toggle button (☆/★) in `CredentialRow` and checkbox in `CredentialEditorView`
- [x] 2.4 Add visual divider between favorites and non-favorites in the list
- [x] 2.5 Update `VaultStore.upsert` to handle `isFavorite`

## 3. Tag system overhaul

- [x] 3.1 Change `CredentialItem.tags` from `String` to `[String]`; add custom Codable for backward compat
- [x] 3.2 On decode: if stored as string, split by comma → `[String]`; if array, decode directly
- [x] 3.3 Create `TagEditor` component: text field, comma/return adds chip, chips deletable
- [x] 3.4 Add `AppState.allTags: [String]` computed property: unique tags from all items
- [x] 3.5 Add tag autocomplete dropdown in editor (from `allTags`)
- [x] 3.6 Add tag filter chips in `MainVaultView` header (below search bar); toggle `activeTagFilter: String?`
- [x] 3.7 Update `filteredItems` to apply tag filter when `activeTagFilter != nil`

## 4. Import from other managers

- [x] 4.1 Create `ImportParser` utility with methods: `parseBitwarden(Data)`, `parseOnePassword(Data)`, `parseChromeCSV(Data)`, `parseGenericCSV(Data)`
- [x] 4.2 Each parser returns `[ImportedItem]` (title, account, secret, notes, tags, baseURL, kind)
- [x] 4.3 Add "Import from…" button in Settings > Backup section
- [x] 4.4 File picker filtered to `.json`, `.csv`, `.1pux`; parse on background queue
- [x] 4.5 Import preview sheet: list of detected items with checkboxes, duplicate indicators
- [x] 4.6 On confirm: upsert checked items into vault; skip/skip-duplicates logic
- [x] 4.7 Report import results: "Imported N items (M skipped)"

## 5. Duplicate detection

- [x] 5.1 In `AppState.save()`, check for existing item with same normalized `(kind, title, account)`
- [x] 5.2 Show `NSAlert` with "Add Anyway" / "Merge" / "Cancel" if duplicate found
- [x] 5.3 "Merge" updates existing item's fields with draft values (preserving existing `secretID`, `createdAt`, audit fields)
- [x] 5.4 Skip check if editing an existing item and title/account unchanged

## 6. Sort options

- [x] 6.1 Add `enum SortOrder: String, Codable, CaseIterable` with cases: `.updatedAtDesc`, `.nameAsc`, `.nameDesc`, `.createdAtDesc`, `.mostUsed`
- [x] 6.2 Add `var sortOrder: SortOrder` to `VaultSettings` (default `.updatedAtDesc`)
- [x] 6.3 Update `filteredItems` sort logic: switch on `vault.settings.sortOrder`
- [x] 6.4 Add `Picker` in `MainVaultView` header for sort order selection

## 7. Audit log

- [x] 7.1 Add `lastViewedAt: Date?`, `lastCopiedAt: Date?`, `viewCount: Int`, `copyCount: Int` to `CredentialItem` (all with defaults)
- [x] 7.2 Increment `viewCount` + set `lastViewedAt` in `AppState.revealSecret(for:)`
- [x] 7.3 Increment `copyCount` + set `lastCopiedAt` in `AppState.copySecret(for:)`
- [x] 7.4 Display audit fields as read-only "Activity" section in `CredentialEditorView`

## 8. Password history

- [x] 8.1 Add `SecretEntry` struct: `secret: String`, `changedAt: Date`
- [x] 8.2 Add `var secretHistory: [SecretEntry]` to `CredentialItem` (default `[]`)
- [x] 8.3 In `VaultStore.upsert`, when secret differs from current: prepend old secret to history, trim to 5
- [x] 8.4 Add "Password History" disclosure group in `CredentialEditorView` with reveal/copy per entry

## 9. BIP39 recovery seed phrase

- [x] 9.1 Embed BIP39 English wordlist as a static `[String]` constant (2048 words)
- [x] 9.2 Add `RecoveryPhrase` utility: `generate() -> [String]` (128 bits → 12 words), `seed(from: [String]) -> Data` (PBKDF2-HMAC-SHA512, 2048 iterations)
- [x] 9.3 Add `var recoverySeedHash: Data?` to `VaultSettings`
- [x] 9.4 After `createVault` success, if user opts in: generate phrase, derive seed, hash it, store hash, display words
- [x] 9.5 Add "Show recovery phrase" button (shows phrase ONLY immediately after generation, not retrievable later)
- [x] 9.6 Add "Recover from seed phrase" on `UnlockView`: text field for 12 words, validate + unlock
- [x] 9.7 Add warning if user skips recovery: "Without a recovery phrase, a lost master password means permanent data loss"

## 10. Build, test, validate

- [x] 10.1 Add tests: TOTP RFC 6238 vectors, tag migration (string → array), duplicate detection, import parsers, BIP39 encode/decode, password history round-trip
- [x] 10.2 Run `./test.sh` — all tests pass
- [x] 10.3 Run `./build.sh` — app builds clean
- [ ] 10.4 Manual: TOTP code displays live, favorites pin to top, tag chips filter, import previews and imports, duplicate alert fires, sort works, audit counts increment, password history shows old secrets, recovery phrase unlocks vault
- [x] 10.5 Run `openspec validate power-user-features` and fix any issues
