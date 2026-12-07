# workspace-layout Specification

## Purpose

Owns the main workspace shell layout: the collapsible sidebar (collapsed by default, choice persisted) and the vertical density of the workspace header, so credential content is reachable with minimal scrolling on every launch.

## Requirements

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

The workspace header SHALL present the page title, the primary action (Add credential), the search field, the sort control, and the category/tag filters within a consolidated fixed band no taller than 20% of the workspace pane's height on desktop widths (with a small absolute cap in pixels so short windows stay usable), so the scrollable credential content region receives at least 80% of the pane's height.

#### Scenarios

- **Header density**
  - When the workspace is open on a desktop viewport, the page title, primary action, search, sort, and filter controls are all visible within a fixed band that measures at most 20% of the workspace pane's height (subject to an absolute pixel cap), and the credential content region occupies the remaining height without requiring the pane to scroll to reach it.
- **Narrow viewport degradation**
  - When the viewport is narrow, the header degrades gracefully (controls wrap or condense) without horizontal scrolling and keeps the search field reachable; on short windows the absolute pixel cap keeps controls fully visible instead of being clipped by the percentage budget.
