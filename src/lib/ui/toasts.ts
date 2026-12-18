// Transient feedback store (ui-ux-quality): success and error messages are
// announced through a live region, never steal keyboard focus, and dismiss
// themselves. Identical consecutive messages reset their timer instead of
// stacking up.

import { writable } from "svelte/store";

export type ToastKind = "success" | "error" | "info";

export interface Toast {
  id: number;
  kind: ToastKind;
  message: string;
}

export const TOAST_DURATION_MS = 3000;

export const toasts = writable<Toast[]>([]);

let nextId = 1;
const timers = new Map<number, ReturnType<typeof setTimeout>>();

function scheduleDismiss(id: number) {
  const existing = timers.get(id);
  if (existing) clearTimeout(existing);
  timers.set(
    id,
    setTimeout(() => dismissToast(id), TOAST_DURATION_MS)
  );
}

/** Shows a toast. Duplicate consecutive messages refresh the existing one. */
export function pushToast(message: string, kind: ToastKind = "success") {
  let id: number | null = null;
  toasts.update((list) => {
    const last = list[list.length - 1];
    if (last && last.message === message && last.kind === kind) {
      id = last.id;
      return [...list];
    }
    const toast: Toast = { id: nextId++, kind, message };
    id = toast.id;
    return [...list, toast];
  });
  if (id !== null) scheduleDismiss(id);
}

/** Removes a toast immediately. */
export function dismissToast(id: number) {
  const timer = timers.get(id);
  if (timer) {
    clearTimeout(timer);
    timers.delete(id);
  }
  toasts.update((list) => list.filter((toast) => toast.id !== id));
}

/** Removes every toast (used when the vault locks). */
export function clearToasts() {
  for (const timer of timers.values()) clearTimeout(timer);
  timers.clear();
  toasts.set([]);
}
