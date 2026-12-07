# ui-state-persistence Specification

## Purpose

TBD — the originating change did not author a purpose statement for this capability.

## Requirements

### Requirement: Revealed-secret state survives popover close and reopen

The system SHALL hold the set of currently-revealed secrets in app-level state that persists across popover close and reopen, keyed by credential item identifier. Revealing a secret SHALL populate the entry from the Keychain; toggling the eye affordance SHALL add or remove the entry. The entry SHALL NOT persist to disk.

#### Scenario: Revealed secret remains visible after popover close and reopen

- **WHEN** the user reveals an item's secret, then closes the popover, then reopens it without locking
- **THEN** the previously revealed secret SHALL remain visible in that item's row

#### Scenario: Revealed secrets clear on lock

- **WHEN** the user locks the vault (manual lock or auto-lock timer firing)
- **THEN** all revealed-secret entries SHALL be cleared and no secret SHALL be visible on the next unlock

#### Scenario: Revealed secrets clear on app termination

- **WHEN** the app terminates while the vault is unlocked
- **THEN** revealed-secret state SHALL not persist to any on-disk location

### Requirement: In-progress editor draft survives popover close and reopen

The system SHALL hold the in-progress credential editor draft (all editable fields plus the identifier of the item being edited, if any) in app-level state that persists across popover close and reopen. Opening the editor for a new item SHALL initialize a fresh draft; opening the editor for an existing item SHALL initialize the draft from that item. Closing the popover (without locking) SHALL NOT discard the draft.

#### Scenario: Draft fields restore after popover close and reopen

- **WHEN** the user opens the editor, types values into some fields, closes the popover, then reopens it without locking and reopens the editor for the same context
- **THEN** the previously typed field values SHALL be restored in the editor

#### Scenario: Draft clears on lock

- **WHEN** the vault locks
- **THEN** the editor draft SHALL be cleared and reopening the editor SHALL present a fresh draft

#### Scenario: Saving the editor clears the draft

- **WHEN** the user saves the editor
- **THEN** the draft SHALL be cleared after the save is applied

#### Scenario: New item draft is fresh

- **WHEN** the user opens the editor to add a new item and no prior new-item draft exists
- **THEN** all editable fields SHALL be empty
