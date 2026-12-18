// Escape-key stack (ui-ux-quality). Only the topmost registered surface
// reacts to Escape, so a confirmation dialog opened from inside a sheet
// does not also trigger the sheet's own close handler.
//
// Usage:
//   const off = pushEscapeHandler(() => { ... });
//   // later: off();

type Handler = (event: KeyboardEvent) => void;

const handlers: Handler[] = [];
let installed = false;

function onKeydown(event: KeyboardEvent) {
  if (event.key !== "Escape") return;
  const top = handlers[handlers.length - 1];
  if (!top) return;
  event.preventDefault();
  // Stop other Escape listeners (including window-level ones) from firing:
  // only the topmost surface may act on Escape.
  event.stopImmediatePropagation();
  top(event);
}

function install() {
  if (installed) return;
  installed = true;
  window.addEventListener("keydown", onKeydown, true);
}

function uninstallIfEmpty() {
  if (!installed || handlers.length > 0) return;
  installed = false;
  window.removeEventListener("keydown", onKeydown, true);
}

export function pushEscapeHandler(handler: Handler): () => void {
  install();
  handlers.push(handler);
  return () => {
    const index = handlers.indexOf(handler);
    if (index >= 0) handlers.splice(index, 1);
    uninstallIfEmpty();
  };
}
