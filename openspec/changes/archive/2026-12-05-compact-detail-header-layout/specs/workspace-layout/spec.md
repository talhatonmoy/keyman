# workspace-layout Delta

## MODIFIED Requirements

### Requirement: Compact workspace header

The workspace header SHALL present the page title, the primary action (Add credential), the search field, the sort control, and the category/tag filters within a consolidated fixed band no taller than 20% of the workspace pane's height on desktop widths (with a small absolute cap in pixels so short windows stay usable), so the scrollable credential content region receives at least 80% of the pane's height.

#### Scenarios

- **Header density**
  - When the workspace is open on a desktop viewport, the page title, primary action, search, sort, and filter controls are all visible within a fixed band that measures at most 20% of the workspace pane's height (subject to an absolute pixel cap), and the credential content region occupies the remaining height without requiring the pane to scroll to reach it.
- **Narrow viewport degradation**
  - When the viewport is narrow, the header degrades gracefully (controls wrap or condense) without horizontal scrolling and keeps the search field reachable; on short windows the absolute pixel cap keeps controls fully visible instead of being clipped by the percentage budget.
