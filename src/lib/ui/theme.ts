export type ThemeMode = "System" | "Light" | "Dark" | string;
const THEME_CACHE_KEY = "keyman.themeMode";

// "System" resolves the OS light preference here so the single :root.light
// block in app.css is the only source of truth for the light theme (there is
// no @media (prefers-color-scheme) duplicate to drift from it).
function resolveLightPref(): MediaQueryList | null {
  try {
    return typeof window !== "undefined" && typeof window.matchMedia === "function"
      ? window.matchMedia("(prefers-color-scheme: light)")
      : null;
  } catch {
    return null;
  }
}
const lightPref = resolveLightPref();

function isLight(mode: ThemeMode): boolean {
  if (mode === "Light") return true;
  if (mode === "Dark") return false;
  return lightPref ? lightPref.matches : false;
}

let systemListenerInstalled = false;
function installSystemListener() {
  if (systemListenerInstalled || !lightPref) return;
  lightPref.addEventListener("change", () => {
    let mode: ThemeMode = "System";
    try { mode = localStorage.getItem(THEME_CACHE_KEY) ?? mode; } catch { /* keep System */ }
    if (mode === "System") applyTheme("System", false);
  });
  systemListenerInstalled = true;
}

export function applyTheme(mode: ThemeMode, cache = true) {
  document.documentElement.classList.toggle("light", isLight(mode));
  document.documentElement.classList.toggle("dark", mode === "Dark");
  if (mode === "System") installSystemListener();
  if (cache && (mode === "System" || mode === "Light" || mode === "Dark")) {
    try { localStorage.setItem(THEME_CACHE_KEY, mode); } catch { /* Privacy-safe optional cache. */ }
  }
}

export function applyCachedTheme() {
  let mode = "System";
  try { mode = localStorage.getItem(THEME_CACHE_KEY) ?? mode; } catch { /* System fallback. */ }
  applyTheme(mode, false);
}
