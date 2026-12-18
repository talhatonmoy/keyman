# KeyMan 0.4.0 — macOS (Apple Silicon)

## Artifact
- **File:** `KeyMan_0.4.0_macos_aarch64.zip` → contains `KeyMan.app`
- **Version:** 0.4.0
- **Bundle ID:** `local.keyman.app.tauri`
- **Architecture:** arm64 (Apple Silicon)
- **SHA-256:** `cc36ea74c755f4346d079a335d1d76e54e7ed6cc8a155a6a5a803bea4b287d18`

## Install
1. Unzip `KeyMan_0.4.0_macos_aarch64.zip`.
2. Move `KeyMan.app` to `/Applications`, replacing the existing copy.
3. Unsigned build: on first launch right-click the app and choose **Open**.

## ⚠️ Vault unlock fix (important if your vault predates this build)

Vaults written by earlier builds stored `recoverySeedHash` as a JSON integer
array. The previous 0.4.0 build only accepted the base64 string form, so the
settings block failed to decode and **unlock failed even with the correct
password**, and the recovery phrase appeared broken too.

This build accepts **both** encodings, so an existing vault opens normally with
its current master password and its existing recovery phrase.

## Included fixes
All issues from the three audit reports are included:

**Critical / High** — vault temp-file collision; editor IPC (camelCase key rows,
save-outcome wire shape, cross-platform `recoverySeedHash`); auto-lock watchdog
and lock heartbeat; stale-lock break flow; recovery phrase survives a
master-password change; Touch ID unlock; removal of secret-bearing raw upsert
IPC commands; Windows command injection in "Open base URL".

**Medium / Low** — clipboard re-arm generation tokens; serialized settings
writes; `createdAtDesc` / `mostUsed` sorting; editor un-favorite; 1 MiB
model-test response cap with plaintext-HTTP warning; breach check no longer
reports "safe" for unchecked passwords; atomic recovery sidecar cleared on
backup import; legacy `recoverySeedHash` decoding (this release).

## Not included
- The **.dmg** could not be produced in this environment (`hdiutil` is blocked
  by the sandbox). The `.app` bundle is complete; use the zip.
- Windows (NSIS/MSI) and Linux (AppImage/deb) builds require those runners via
  `.github/workflows/ci.yml`.
