## ADDED Requirements

### Requirement: Type picker
The editor SHALL present a two-option segmented control letting the user choose the credential type — **API Keys** or **Passwords** — which drives which fields appear.

#### Scenario: Default type on new add
- **WHEN** the user opens the editor to add a new item
- **THEN** the type picker is visible and defaults to the currently selected category (API Keys when none)

#### Scenario: Switching type
- **WHEN** the user switches the type between API Keys and Passwords
- **THEN** the type-specific field (Model Name vs Username/Email) swaps accordingly and the secret field relabels (API Key vs Password)

### Requirement: Minimal type-aware field set
The editor SHALL collect only the fields relevant to the chosen type and no others.

#### Scenario: API Key fields
- **WHEN** the type is API Keys
- **THEN** the form shows Name, Base URL, Model Name, API Key (secret), and Note — and nothing else

#### Scenario: Password fields
- **WHEN** the type is Password
- **THEN** the form shows Name, Base URL, Username/Email, Password (secret), and Note — and nothing else

#### Scenario: Removed fields are absent
- **WHEN** the editor is open (either type)
- **THEN** there is no Category dropdown, TOTP section, Tags field, Favorite toggle, password generator button, password strength bar, Activity section, or Password History section

### Requirement: Secret field visibility toggle
The secret field SHALL provide a show/hide toggle so the user can verify what they typed, without any generator or strength meter.

#### Scenario: Toggle secret visibility
- **WHEN** the user clicks the eye toggle next to the secret field
- **THEN** the secret switches between masked and plain text

### Requirement: Explicit close button
The editor SHALL provide an explicit ✕ close button in its header that dismisses the editor without saving.

#### Scenario: Close with ✕
- **WHEN** the user clicks the ✕ button in the editor header
- **THEN** the editor dismisses and no item is created or modified

### Requirement: Data-preserving save
Saving SHALL NOT erase stored TOTP, tags, or favorite state merely because those fields were removed from the form.

#### Scenario: Edit an item that has TOTP/tags/favorite
- **WHEN** the user edits an existing item that has a TOTP secret, tags, or is favorited, changes only the Name, and saves
- **THEN** the saved item retains its original TOTP secret, tags, and favorite state

#### Scenario: Base URL stored for both types
- **WHEN** the user saves an item (either type) with a Base URL filled in
- **THEN** the Base URL is persisted on the item

#### Scenario: API item clears Reference
- **WHEN** the user saves an API Key item
- **THEN** the account/Reference value is empty (Username/Email applies to Password items only)

### Requirement: Scrollable form
The editor SHALL remain scrollable so the form never overflows the window.

#### Scenario: Form fits
- **WHEN** the form content fits the viewport
- **THEN** no scrolling is required

#### Scenario: Small window
- **WHEN** the window is smaller than the form
- **THEN** the user can scroll to reach the Save button
