export type ShortcutKeyEvent = Pick<
  KeyboardEvent,
  "key" | "metaKey" | "ctrlKey" | "shiftKey" | "altKey"
>;

const modifierKeys = new Set([
  "Alt",
  "AltGraph",
  "Control",
  "Meta",
  "OS",
  "Shift",
  "Fn",
  "FnLock",
  "Hyper",
  "Super",
  "Symbol",
  "SymbolLock",
]);

const lockKeys = new Set(["CapsLock", "NumLock", "ScrollLock"]);

export function isIgnoredShortcutKey(event: ShortcutKeyEvent): boolean {
  return modifierKeys.has(event.key) || lockKeys.has(event.key);
}

/** Normalize only the deliberately supported letter/number + modifier chords. */
export function normalizeShortcutChord(event: ShortcutKeyEvent): string | null {
  if (isIgnoredShortcutKey(event) || event.key.length !== 1 || !/^[a-z0-9]$/i.test(event.key)) {
    return null;
  }
  if (!(event.metaKey || event.ctrlKey || event.shiftKey || event.altKey)) return null;

  const modifiers: string[] = [];
  if (event.metaKey || event.ctrlKey) modifiers.push("CmdOrCtrl");
  if (event.shiftKey) modifiers.push("Shift");
  if (event.altKey) modifiers.push("Alt");
  return [...modifiers, event.key.toUpperCase()].join("+");
}

export function isMacPlatform(platform: string): boolean {
  return /mac/i.test(platform);
}

/** DOM Ctrl+Q stays available on macOS; the physical Command+Q chord does not. */
export function isReservedMacQuit(event: ShortcutKeyEvent, normalized: string): boolean {
  return (
    typeof navigator !== "undefined" &&
    isMacPlatform(navigator.platform) &&
    event.metaKey &&
    normalized === "CmdOrCtrl+Q"
  );
}
