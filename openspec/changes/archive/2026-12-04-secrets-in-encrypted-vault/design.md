## Context

KeyMan is a personal macOS menu-bar app, adhoc/linker-signed (no Team ID). Credential secrets are currently stored in the macOS Keychain under per-item accounts keyed by `secretID`. On rebuild, `swiftc` produces a new `cdhash`; macOS's implicit Keychain ACL binds each item to the creating app's signature, so a rebuilt app fails `SecItemUpdate`/`SecItemCopyMatching` with `errSecAuthFailed` / `errSecUserCanceled` (-128). The user hit this while editing+saving an API key. The encrypted vault file (`keyman.vault`, AES-GCM keyed by PBKDF2-derived master password) already protects all non-secret metadata; the backup format already carries secrets inline in `BackupPayload.secrets`. The Keychain is also used for one optional auto-unlock account (`vault-master-password`), which reads fine across rebuilds.

## Goals / Non-Goals

**Goals:**
- Make credential-secret storage independent of app-signature stability so rebuilds never break reads/writes.
- Keep secrets encrypted at rest by the existing master-password-derived key.
- Preserve existing vault and backup files; unlock existing vaults without data loss where Keychain still permits reads.
- Keep the optional master-password auto-unlock Keychain entry (it works).

**Non-Goals:**
- No new encryption scheme, iteration count, or blob format.
- No `VaultPayload.version` bump (additive optional field, opportunistic migration).
- No reintroduction of per-app Keychain isolation; the protection boundary stays master password + encrypted vault.
- No cloud/sync.
- No recovery of secrets already trapped behind an unreadable Keychain ACL — those are lost unless a backup exists.

## Decisions

### D1 — Store secrets inline in the encrypted vault payload

Add `var secret: String?` to `CredentialItem` (optional, Codable, decodes `nil` for old vaults). `VaultStore.secret(for:)` returns `item.secret` from the in-memory payload. `upsert` sets `item.secret = secret` directly. No Keychain calls for credential secrets.

**Why inline-in-vault over permissive Keychain ACL (`SecAccessCreate` with empty ACL):**
- Inline storage has zero app-signature dependency; the ACL bug class disappears entirely.
- Backup format already proves the model: `BackupPayload.secrets` carries secrets in the encrypted file and round-trips fine.
- `SecAccessCreate` empty-ACL is fiddly C interop, still Keychain-coupled, and the permissive ACL weakens isolation for no benefit over the encrypted file (which already protects at rest via master password).
- Memory exposure is unchanged: today's secrets are Keychain-resident and pulled into app memory on reveal/copy; inline secrets are payload-resident after unlock. Same in-memory class.

**Why keep Keychain for the master password only:** that entry already reads across rebuilds (observed), it is the auto-unlock convenience, and removing it would force manual unlock every launch — a regression. Scope `KeychainService` down to that one account.

### D2 — Opportunistic one-time migration on unlock

On `unlock`, after decoding `VaultPayload`, walk items: if `item.secret == nil`, attempt `keychain.read(account: item.secretID)`. On success, set `item.secret = value` and mark the payload dirty (re-save on next `save()` or immediately). On failure of the auth/canceled class (`errSecAuthFailed`, `errSecUserCanceled`), leave `item.secret = nil` and surface a non-blocking status ("N secrets could not be recovered; re-enter or import a backup") — the item still appears with its metadata; only the secret is missing.

**Why opportunistic, not a forced migration step:** users with working Keychain (no rebuild drift yet) get transparent migration on next unlock; users already broken get a clear message and the metadata intact. No forced "migration wizard".

**Why not delete the old Keychain item on successful migration:** harmless to leave it; deleting risks a `SecItemDelete` auth failure that would abort the unlock. Leave stale items; they are inert. Optionally clean up in a later change.

### D3 — Backup compatibility

- Export (`exportBackup`/`makeBackupPayload`): populate `BackupPayload.secrets` from `item.secret` (inline) instead of Keychain reads. Same wire format as before, so old `.keymanbackup` files and new ones are interchangeable.
- Import (`importBackup`): read `backup.secrets`, map to `item.secret` inline. Stop re-saving each secret to Keychain. The existing "delete current items' Keychain entries" cleanup becomes a best-effort no-op (or removed).

**Result:** a vault exported from the new app imports into the old app (old app ignores the inline `secret` key and reads `BackupPayload.secrets` — which still carries them — into Keychain). New app imports old backups (reads `BackupPayload.secrets` into inline `secret`). Bidirectional.

### D4 — `secretID` retained

Keep `CredentialItem.secretID` as a stable per-item identifier (used as `BackupSecret.itemID` mapping key). It is no longer a Keychain account for the live vault but stays meaningful for backup mapping and future use. Do not repurpose or remove it.

### D5 — `AppState` reveal/copy path

`revealSecret(for:)` and `copySecret(for:)` read `item.secret` from the payload (already in `AppState.vault`). No Keychain round-trip, no `run`, no error path except missing-secret (nil). `revealedSecrets` cache still works (cache the inline value). This also makes reveal/copy strictly cheaper than before.

## Risks / Trade-offs

- **[Secrets resident in decrypted payload while unlocked]** → Mitigation: identical to today's model (Keychain reads pull secret into memory on reveal/copy; auto-unlock already holds master password in `VaultStore.password`). `lock()` clears `payload` (and thus inline secrets) exactly as it clears the keychain-backed secrets today. No new exposure.
- **[Trapped secrets under old Keychain ACL cannot be recovered]** → Mitigation: D2 surfaces a clear status; metadata survives; `.keymanbackup` import (D3) restores secrets if the user has one. Document this in the proposal; it is unavoidable given the ACL was bound to a signature that no longer exists.
- **[Larger encrypted vault file]** → Mitigation: vault file grows by the secret bytes; negligible for a personal app (tens to low hundreds of items). Encryption/decryption cost unchanged (AES-GCM on a slightly larger plaintext; PBKDF2 — the expensive part — unchanged, and already cached per the perf change).
- **[Stale Keychain items left after migration]** → Mitigation: inert; ignored. Optional cleanup in a later change. No correctness impact.
- **[Removing Keychain reduces "lockdown" feel]** → Mitigation: the real boundary is the master password + encrypted vault; Keychain per-app ACL never protected against an attacker with the login keychain unlocked (the master-password item read from the CLI proved that). No real loss for the personal-app trust model.

## Migration Plan

1. Ship the change. On first unlock of an existing vault: D2 migrates readable secrets inline; unreadable ones flagged.
2. Users with a `.keymanbackup`: Settings → Import Backup restores all secrets inline (D3). Recommended recovery path for fully-broken vaults.
3. Users with neither readable Keychain nor a backup: metadata survives; secrets must be re-entered via Edit.
4. Rollback: revert to the prior build. Old build reads its Keychain items if its `cdhash` matches the ACL (only the build that created them). In practice rollback does not recover already-broken items either; the safe rollback is "import a backup into the old build". No data-format hazard because the inline `secret` key is optional and ignored by the old Codable.

## Open Questions

- Should D2 clean up (delete) successfully-migrated Keychain items to avoid stale entries? Decision: no, defer to a later cleanup change to keep unlock failure-proof.
- Status message wording for partial migration loss — finalize during implementation.
