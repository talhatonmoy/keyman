## 1. Model: inline secret field

- [x] 1.1 Add `var secret: String?` to `CredentialItem` (after `model`, before `secretID`); include in the custom `CodingKeys`, `init`, `init(from:)`, `encode(to:)`, and the `==` equality
- [x] 1.2 Add a test in `Tests/CoreTests.swift` decoding a JSON `CredentialItem` with no `secret` key and assert it is `nil`; add a round-trip test that a set `secret` persists
- [x] 1.3 Keep `searchableText` excluding the `secret` (do not index secrets for search)

## 2. VaultStore: read/write inline secrets

- [x] 2.1 Change `VaultStore.secret(for item:)` to return `item.secret` from the in-memory `payload` (no Keychain call); return nil/empty if absent
- [x] 2.2 Change `upsert(item:secret:)` to set `item.secret = secret` inline and stop calling `keychain.save`/`keychain.delete` for the credential
- [x] 2.3 Change `delete(item:)` to remove the item from the payload and stop calling `keychain.delete`; rely on the payload save
- [x] 2.4 Remove or scope down the `keychain` usage in `VaultStore` to the master-password account only (keep the property; credential CRUD stops touching it)

## 3. Migration on unlock

- [x] 3.1 After decoding the payload in `unlock(masterPassword:)`, before returning, call a new `migrateSecretsFromKeychain(into:)` that iterates items where `secret == nil` and attempts `keychain.read(account: item.secretID)`
- [x] 3.2 On success, set `item.secret = value`; collect a count of failures (auth/canceled class via `KeychainServiceError`)
- [x] 3.3 If any items were migrated or any failures occurred, re-save the payload so migrated values persist; return a small migration result (migrated count, lost count) to the caller
- [x] 3.4 If `lostCount > 0`, surface a status message to the user ("N secrets could not be recovered; re-enter or import a backup") via the `AppState` unlock success path

## 4. Backup compatibility

- [x] 4.1 Change `makeBackupPayload(from:)` to populate `BackupPayload.secrets` from `item.secret` (inline) instead of `keychain.read`
- [x] 4.2 Change `importBackup(from:)` to map `backup.secrets` into the inline `item.secret` fields (by `itemID`); stop re-saving each secret to Keychain
- [x] 4.3 Make the "delete current items' Keychain entries" cleanup in `importBackup` best-effort/optional (keep it to tidy old entries; ignore failures)
- [x] 4.4 Add a round-trip test: build a vault with inline secrets, export a backup, import it into a fresh payload, and assert secrets are restored inline

## 5. AppState: reveal/copy from payload

- [x] 5.1 `revealSecret(for:)` reads `item.secret` from `vault`; no Keychain call; cache into `revealedSecrets` as before
- [x] 5.2 `copySecret(for:)` reads `item.secret` from `vault` and copies via `ClipboardManager` with the clear timer; no `run`/Keychain path needed
- [x] 5.3 Handle missing secret (nil) gracefully: show an error/status ("No secret stored for this item") instead of throwing

## 6. KeychainService: scope down

- [x] 6.1 Keep `KeychainService.save/read/delete` for the master-password account; credential-secret usage is removed from `VaultStore`
- [x] 6.2 (Optional) Add a deprecation note/comment on `KeychainService` that credential secrets now live in the vault; keep the API for the master-password account
- [x] 6.3 Do not delete existing per-credential Keychain items during normal operation (migration leaves them inert)

## 7. Build, test, validate

- [x] 7.1 Run `./test.sh` — core tests pass including new inline-secret tests
- [x] 7.2 Run `./build.sh` — app builds clean
- [ ] 7.3 Manual smoke: unlock, add a credential with a secret, reveal/copy it, edit it (leave secret empty to preserve, then change it), close/reopen popover, lock/unlock — secret persists across rebuilds
- [ ] 7.4 Manual migration: with an old `keyman.vault` whose Keychain items are still readable, unlock and confirm secrets migrate inline (reveal works without Keychain)
- [ ] 7.5 Manual recovery: with an old vault whose Keychain items are unreadable (-128), unlock and confirm metadata survives with a "could not be recovered" status; confirm Import Backup restores secrets inline
- [x] 7.6 Run `openspec validate secrets-in-encrypted-vault` and fix any issues
