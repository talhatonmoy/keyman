# workspace-layout Delta

## ADDED Requirements

### Requirement: Collapsible sidebar with collapsed default

The workspace sidebar SHALL support two presentations — expanded (full width with labels) and collapsed (icon rail, labels hidden) — toggled by a dedicated control. The sidebar SHALL render collapsed at application start. Toggle state SHALL be exposed to assistive technology via `aria-expanded` on the toggle and `aria-label`s (or tooltips) on all collapsed icon-only items.

#### Scenarios

- **Starts collapsed**
  - When the application starts, the sidebar renders in collapsed (icon rail) form without any user interaction.
- **Expand and collapse**
  - When the user activates the collapse toggle, the sidebar switches between the rail and expanded presentations without changing the main content width abruptly (animated via transform/opacity-compatible transitions).
- **Collapsed items remain operable**
  - When collapsed, every sidebar destination (Credentials, Settings), the lock control, and the vault status remain reachable and operable; icon-only items expose their name via aria-label or tooltip.
- **Persistence**
  - When the user expands or collapses the sidebar, the choice is persisted to local UI state and restored on the next launch instead of resetting to the default.

### Requirement: Compact workspace header

The workspace header SHALL present the page title, the primary action (Add credential), the search field, the sort control, and the category/tag filters within a consolidated region no taller than two rows on desktop widths, so credential content begins within the first ~120px of the workspace pane.

#### Scenarios

- **Header density**
  - When the workspace is open on a desktop viewport, the page title, primary action, search, sort, and filter controls are all visible without requiring vertical scrolling of the workspace pane beyond two header rows.
- **Narrow viewport degradation**
  - When the viewport is narrow, the header degrades gracefully (controls wrap or condense) without horizontal scrolling and keeps the search field reachable.
