## Context

The vault model already has a free-form `kind`, `notes`, and a normalized `[String]` of models. The editor currently requires a secret for every new item and has only API Key and Password types. API key URL and model data render inline in each row. General settings already record a toggle shortcut, but `NSEvent.addGlobalMonitorForEvents` is the runtime mechanism.

## Goals / Non-Goals

**Goals:**
- Treat a standalone note as an ordinary vault item, using the existing notes field as its body.
- Preserve old vaults and existing API key model data.
- Centralize expanded-row identity so opening one API key closes the previous one.
- Register the user-selected shortcut as a system-wide hotkey.

**Non-Goals:**
- Adding note attachments, formatting, or encryption outside the existing vault storage.
- Changing the API key model schema or adding model metadata beyond names.
- Adding a shortcut-conflict resolution service.

## Decisions

- Use `Notes` as a built-in `kind`; no vault schema migration is needed because item kinds are stored as strings. Notes use `notes` for body content and an empty secret identifier with no stored secret. Editor validation is kind-aware.
- Store the expanded item UUID in `MainVaultView`, then pass an `isExpanded` value and toggle closure into each row. API details move into an expanded section. Password eye behavior remains secret reveal.
- Use Carbon `RegisterEventHotKey` and unregister/re-register on preference changes. This provides a true global shortcut without a keyboard-monitor permission prompt. Keep the existing shortcut recorder and preference persistence.

## Risks / Trade-offs

- Existing API items with empty model rows are normalized before display → retain the existing normalization behavior and omit blank model rows in expanded details.
- The `Notes` kind could conflict with a user's custom category of the same name → merge it into category display without creating duplicate category chips.
- Carbon callback lifetime mistakes can leave stale registrations → keep the event handler reference and unregister the previous hotkey before registering a new one and at app termination.
