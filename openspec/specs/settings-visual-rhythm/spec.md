# settings-visual-rhythm Specification

## Purpose

Owns the visual rhythm of the full-window Settings surface: consistent vertical spacing across sections, readable helper text, section-card grouping, native pickers for backup locations, and a consistent action hierarchy, so every settings section reads as one coherent surface.

## Requirements

### Requirement: Consistent vertical rhythm across settings sections

Every settings section SHALL use the shared spacing scale for vertical rhythm: controls inside a group separated by 8px (`--km-space-2`), groups separated by at least 16px (`--km-space-4`), and the section content separated from its heading by the same scale as the editor sheet body. No settings section SHALL introduce one-off spacing values outside the 4/8px token scale.

#### Scenarios

- **Uniform group spacing**
  - WHEN any settings section (Appearance, Shortcut, Security, Categories, Backups, Recovery) renders its control groups
  - THEN the vertical gap between groups is identical across all sections and derives from the shared spacing tokens

- **Uniform control spacing**
  - WHEN a control group renders a label, input, helper text, action row, and feedback
  - THEN the gaps between these elements use the shared spacing tokens, matching the editor sheet's control rhythm

### Requirement: Readable helper text

Helper text (`.hint`) SHALL render at the 12px minimum body size with a 1.5 line-height in every surface that uses it (settings sections, editor sheet, dialogs), keeping WCAG-readable body text.

#### Scenarios

- **Hint size floor**
  - WHEN any helper text renders in Settings or the editor
  - THEN its font size is at least 12px with 1.5 line-height
### Requirement: Section-card grouping

Each logical control group in a settings section SHALL present as a raised-surface card (subtle border, shared radius, consistent padding) so related controls read as one unit, matching the workspace's grouped-section treatment. Sensitive groups (import, recovery, change-password) SHALL remain visually distinct via the existing danger-tinted accent while using the same card geometry.

#### Scenarios

- **Groups render as cards**
  - WHEN a settings section renders its control groups
  - THEN each group shows the shared card surface (border, radius, padding) with consistent geometry between normal and sensitive groups

### Requirement: Native pickers for backup locations

The Backups section SHALL offer native system pickers alongside its path fields: a directory picker for the backup folder, a save-file dialog for export, and an open-file dialog for import. Picking a result SHALL populate the corresponding existing path field so the typed path remains editable and the existing save/export/import handlers stay authoritative.

#### Scenarios

- **Folder picker populates the backup folder**
  - WHEN the user activates the backup-folder browse control and chooses a directory
  - THEN the backup-folder input is filled with the chosen path and the existing Save handler remains the only way the value persists

- **Save dialog populates the export path**
  - WHEN the user activates the export browse control and chooses a destination
  - THEN the export input is filled with the chosen path and the existing Export handler remains authoritative

- **Open dialog populates the import path**
  - WHEN the user activates the import browse control and chooses a file
  - THEN the import input is filled with the chosen file path

- **Picker failure degrades gracefully**
  - WHEN a picker fails or is cancelled
  - THEN the fields keep their current values and the user can still type a path manually

### Requirement: Consistent action hierarchy

Each settings section SHALL present exactly one emphasized action per operation group, chosen by operation type: accent-styled primary for save operations, danger-styled for destructive operations (import, quit, phrase regeneration), and ghost styling for auxiliary actions (retry, restore, cancel). The emphasized action SHALL be separated from its controls by the shared spacing scale.

#### Scenarios

- **Save actions are emphasized consistently**
  - WHEN a section offers a save operation (categories, backup folder, master password)
  - THEN the save action uses the accent primary styling in every section that offers one

- **Destructive actions stay danger-styled**
  - WHEN a section offers a destructive operation (vault import, quit, phrase regeneration)
  - THEN the action uses the danger styling, visually separated from save/auxiliary actions

- **Auxiliary actions stay subordinate**
  - WHEN a section offers retry, restore, or cancel operations
  - THEN those actions render as ghost buttons and never as the group's emphasized action
