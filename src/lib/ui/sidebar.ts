// Sidebar collapse state (workspace-layout): the sidebar renders collapsed
// at app start and the user's choice is kept in a privacy-safe localStorage
// cache — the same pattern as the theme cache in theme.ts.
const SIDEBAR_STATE_KEY = "keyman.sidebarCollapsed";

/** Collapsed is the default when no stored choice (or any failure) exists. */
export function loadSidebarCollapsed(): boolean {
  try {
    return localStorage.getItem(SIDEBAR_STATE_KEY) !== "0";
  } catch {
    return true;
  }
}

export function saveSidebarCollapsed(collapsed: boolean) {
  try {
    localStorage.setItem(SIDEBAR_STATE_KEY, collapsed ? "1" : "0");
  } catch {
    /* Privacy-safe optional cache; ignore storage failures. */
  }
}
