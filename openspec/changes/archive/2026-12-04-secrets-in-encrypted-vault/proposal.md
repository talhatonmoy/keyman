## Why

KeyMan stores each credential's secret in the macOS Keychain (account = `secretID`). Because the app is adhoc/linker-signed with no Team ID, every rebuild changes its code-signature `cdhash`. macOS attaches an implicit access-control list to each Keychain item bound to the creating app's signature, so a rebuilt app can no longer update or read the secret items created by the prior build: `SecItemUpdate`/`SecItemCopyMatching` return `errSecAuthFailed` or `errSecUserCanceled` (-128), reported by the user as "Keychain returning error 128" when editing and saving an API key. The current build cannot reliably use Keychain across its own rebuilds, which blocks normal use and is a data-loss trap for already-stored secrets. This change moves secrets into the already-encrypted on-disk vault so storage no longer depends on app-signature stability.

## What Changes

- Secrets move from per-item Keychain entries into the encrypted vault payload. Each `CredentialItem` gains an inline `secret: String` field stored inside the AES-GCM-encrypted vault file (which is already keyed by the master password via PBKDF2). The Keychain is no longer the store of record for credential secrets.
- `KeychainService` is retired for credential secrets. The macOS Keychain is kept ONLY for the optional master-password auto-unlock account (`vault-master-password`), which already works across rebuilds and is not signature-bound in practice.
- `VaultStore.upsert/delete` stop calling `keychain.save/delete`; `VaultStore.secret(for:)` reads the inline secret from the in-memory payload instead of the Keychain.
- Backup format: `BackupPayload.secrets` is retained for backward compatibility with existing `.keymanbackup` files, but the live vault file now carries secrets inline. Export still writes secrets into the backup; import reads them back into the inline fields.
- **One-time migration on unlock**: if a payload decodes from an old vault whose items have no inline `secret` (nil) but Keychain entries exist and are still readable, copy each readable secret into the item's inline field and re-save. If a Keychain read fails with auth/canceled (the -128 class of errors), that item's secret is unrecoverable from Keychain and is left nil (metadata preserved, secret flagged as lost). The vault still unlocks and the item is visible; only its secret is gone.
- `CredentialItem.secretID` is kept (stable identifier, used as the backup `itemID`-style key and for any future split-store) but is no longer a Keychain account lookup key for the live vault.
- No change to encryption scheme, iteration count, blob format, or the `VaultPayload.version` (additive optional field). Existing `keyman.vault` and `.keymanbackup` files load unchanged; migration runs opportunistically.

## Capabilities

### New Capabilities
- `secret-storage-in-vault`: Credential secrets are stored inline in the encrypted vault payload (AES-GCM + PBKDF2), not in per-item macOS Keychain entries. Reads and writes go through the in-memory decrypted payload; no app-signature-dependent ACL is involved.

### Modified Capabilities
<!-- None — no existing specs in openspec/specs/ prior to the perf-state-copyable-fields change. The credential-secret storage behavior was previously implicit/undocumented; it is now formalized as the new capability above. -->

## Impact

- **Code**: `Models.swift` (`CredentialItem.secret` inline field), `VaultStore.swift` (`upsert`/`delete`/`secret(for:)`/`makeBackupPayload`/`importBackup`/migration-on-unlock), `KeychainService.swift` (scoped down to master-password account only; credential CRUD removed or deprecated), `AppState.swift` (`revealSecret`/`copySecret` read from payload, no Keychain round-trip), `Tests/CoreTests.swift` (inline secret round-trip; migration-path tests where feasible).
- **Data format**: `CredentialItem` gains `secret: String?` (optional for backward decode). `VaultPayload.version` unchanged. `BackupPayload` unchanged (still carries `secrets`); import maps backup secrets into inline fields. Old vaults with nil inline `secret` migrate on first unlock where Keychain still permits reads.
- **Security posture**: secrets remain encrypted at rest by the same PBKDF2-derived key that already protects the vault metadata. Secrets are resident in memory while unlocked (same as today's Keychain-resident secrets after unlock). The app-signature-dependent Keychain ACL class of failure is eliminated. Trade-off: the OS no longer isolates secrets to Keychain's per-app ACL — acceptable for a personal, adhoc-signed, single-user menu-bar app whose protection boundary is the master password + encrypted vault, not per-app Keychain isolation.
- **Migration risk**: secrets for items whose Keychain entry is already unreadable (errSecAuthFailed / -128) due to the signature drift cannot be recovered from Keychain. Those secrets are lost unless the user has a `.keymanbackup` (import re-creates them) or re-enters them. The vault metadata, categories, base URL/model, notes, and tags survive regardless.
- **Dependencies**: none added or removed.
