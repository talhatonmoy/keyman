// Focus-trap action (ui-ux-quality): keeps keyboard focus inside a modal
// surface, places initial focus on a sensible first element, and restores
// focus to the invoking control when the surface closes.
//
// Nested traps (a confirm dialog opened from inside a sheet) are supported
// through a stack: only the topmost trap reacts to Tab.

const FOCUSABLE = [
  "a[href]",
  "button:not([disabled])",
  "input:not([disabled]):not([type='hidden'])",
  "select:not([disabled])",
  "textarea:not([disabled])",
  "[tabindex]:not([tabindex='-1'])",
].join(",");

const trapStack: symbol[] = [];

function isVisible(el: HTMLElement): boolean {
  if (el.hasAttribute("hidden")) return false;
  if (el.getAttribute("aria-hidden") === "true") return false;
  if (el.closest("[hidden]")) return false;
  // `checkVisibility` is unavailable in some environments (and jsdom has no
  // layout, so offsetParent/getClientRects are always empty there).
  const anyEl = el as HTMLElement & { checkVisibility?: () => boolean };
  if (typeof anyEl.checkVisibility === "function") {
    return anyEl.checkVisibility();
  }
  const style = typeof window !== "undefined" ? window.getComputedStyle(el) : null;
  if (style && (style.display === "none" || style.visibility === "hidden")) {
    return false;
  }
  return true;
}

function focusableWithin(root: HTMLElement): HTMLElement[] {
  return Array.from(root.querySelectorAll<HTMLElement>(FOCUSABLE)).filter(isVisible);
}

/**
 * Svelte action. Usage: `use:focusTrap={{ initialFocus: "#name" }}`.
 */
export function focusTrap(
  node: HTMLElement,
  options: { initialFocus?: string | null; enabled?: boolean } = {}
) {
  let opts = options;
  const previouslyFocused = document.activeElement as HTMLElement | null;
  const token = Symbol("focus-trap");

  function focusInitial() {
    const target = opts.initialFocus
      ? (node.querySelector<HTMLElement>(opts.initialFocus) ?? null)
      : null;
    const fallback = focusableWithin(node)[0] ?? node;
    const chosen = target ?? fallback;
    // Nodes without layout (jsdom) still accept focus().
    chosen.focus?.();
  }

  function onKeydown(event: KeyboardEvent) {
    if (event.key !== "Tab") return;
    if (trapStack[trapStack.length - 1] !== token) return; // not the topmost trap
    const items = focusableWithin(node);
    if (items.length === 0) {
      event.preventDefault();
      return;
    }
    const first = items[0];
    const last = items[items.length - 1];
    const active = document.activeElement as HTMLElement | null;
    if (event.shiftKey) {
      if (active === first || !node.contains(active)) {
        event.preventDefault();
        last.focus();
      }
    } else if (active === last || !node.contains(active)) {
      event.preventDefault();
      first.focus();
    }
  }

  function activate() {
    if (opts.enabled === false) return;
    trapStack.push(token);
    node.addEventListener("keydown", onKeydown);
    focusInitial();
  }

  function deactivate() {
    node.removeEventListener("keydown", onKeydown);
    const index = trapStack.indexOf(token);
    if (index >= 0) trapStack.splice(index, 1);
    // Restore focus to whatever opened the surface, when it still exists.
    if (previouslyFocused && typeof previouslyFocused.focus === "function") {
      previouslyFocused.focus?.();
    }
  }

  activate();

  return {
    update(next: { initialFocus?: string | null; enabled?: boolean }) {
      opts = next;
    },
    destroy() {
      deactivate();
    },
  };
}
