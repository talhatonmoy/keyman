// Promise-based confirmation helper (ui-ux-quality). Views call
// `await confirmDialog({...})` instead of the native `confirm()`, which
// cannot be themed, cannot be styled for danger, and blocks the UI.

import { writable } from "svelte/store";

export interface ConfirmOptions {
  title: string;
  message: string;
  confirmLabel?: string;
  cancelLabel?: string;
  danger?: boolean;
  /** Extra choices rendered before the confirm action (e.g. "Merge"). */
  extraActions?: { label: string; value: string }[];
}

export interface ConfirmRequest extends ConfirmOptions {
  resolve: (value: string | null) => void;
}

export const confirmRequest = writable<ConfirmRequest | null>(null);

/**
 * Opens the shared confirmation dialog and resolves with the chosen value,
 * or `null` when the user cancels (button, Escape, or backdrop).
 */
export function confirmDialog(options: ConfirmOptions): Promise<string | null> {
  return new Promise((resolve) => {
    confirmRequest.set({ ...options, resolve });
  });
}

/** Resolves the active request with a value (or cancels it). */
export function resolveConfirm(value: string | null) {
  confirmRequest.update((current) => {
    current?.resolve(value);
    return null;
  });
}
