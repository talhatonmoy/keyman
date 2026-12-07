## Why

KeyMan intermittently feels stuck and slow, and its popover UI resets when closed and reopened. The menu-bar popover sometimes shows but refuses keyboard input (focus race). Every save — including cheap settings toggles — re-runs 210k-iteration PBKDF2 key derivation plus a second full re-encrypt for auto-backup, blocking the UI behind a busy overlay. And only the API key itself is copyable; base URL and model — needed to actually use an LLM key — are not stored or copyable at all. This change makes the app reliably smooth, holds UI state across popover close/reopen, and adds copyable base URL/model metadata for API keys without touching existing vault data.

## What Changes

- Cache the derived `SymmetricKey` in `VaultStore` after unlock/create; reuse it for all encrypt/decrypt while unlocked. PBKDF2 runs once per session instead of per save. (~50× faster writes.)
- Stop showing the full-screen `BusyOverlay` for cheap operations. Reserve the blocking overlay for genuinely slow ops (import/export/auto-backup); settings toggles, copy, reveal, and credential saves become non-blocking or near-instant.
- Fix the popover focus race in `AppDelegate`: correct the `NSApp.activate` / `makeKey` sequence and drop the redundant global mouse-down event monitor (`NSPopover` `.transient` already closes on outside click). Eliminates the "popover shows but is dead" case.
- Enlarge the popover and make its size consistent (`AppDelegate.contentSize` currently disagrees with `RootView` frame 520×620 vs 480×560).
- Hold revealed-secret state and the in-progress editor draft in `AppState` (which survives popover close via `AppDelegate`) instead of view-local `@State`, which is torn down on popover close. Cleared on `lock()`.
- Add optional `baseURL` and `model` fields to `CredentialItem` (API keys only). Surface them on API-key rows with inline copy buttons. Not copyable for passwords.
- Minor perf: cache `searchableText` per item; compute header category counts once per render instead of twice.

## Capabilities

### New Capabilities

- `credential-metadata`: Optional base URL and model metadata on API-key credential items, stored in the encrypted vault, with copy-to-clipboard support independent of the secret.
- `ui-state-persistence`: Revealed-secret and editor-draft state held in app-level state so it survives popover close/reopen, scoped by auto-lock boundaries.
- `popover-focus-and-sizing`: Reliable keyboard focus on the menu-bar popover on every open, and a single consistent popover size.

### Modified Capabilities
<!-- None — no existing specs in openspec/specs/. -->

## Impact

- **Code**: `VaultStore` (key caching, save path), `AppState` (state holding, busy gating, copy for new fields), `AppDelegate`/`KeyManApp` (focus fix, monitor removal, popover size), `Views` (inline copy buttons, state hoisting, count caching), `Models` (new optional fields + cached searchableText), `ClipboardManager` (copy target naming unchanged).
- **Data format**: `VaultPayload`/`CredentialItem` gain optional `baseURL`/`model`. Codable decodes missing keys as `nil`, so existing `.keymanbackup` and `keyman.vault` files load unchanged. No version bump, no migration code, no data loss. Secrets remain in Keychain by `secretID`; base URL/model are non-secret metadata stored in the encrypted vault JSON.
- **Security posture**: unchanged — derived key is cached only while unlocked (password already held in memory in the same `VaultStore`). Auto-lock still clears everything. No new persistence of secrets.
- **Tests**: `Tests/CoreTests.swift` covers model encoding/decoding; extend for new optional fields and missing-key decoding.
- **Dependencies**: none added or removed.
