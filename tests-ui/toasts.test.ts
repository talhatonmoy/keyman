// Toast store behaviour (ui-ux-quality): messages are announced, dismiss
// themselves after a delay, and identical consecutive messages refresh the
// existing toast instead of stacking up.

import { test, expect, vi, beforeEach, afterEach } from "vitest";
import { get } from "svelte/store";
import {
  pushToast,
  toasts,
  dismissToast,
  clearToasts,
  TOAST_DURATION_MS,
} from "../src/lib/ui/toasts";

beforeEach(() => {
  clearToasts();
  vi.useFakeTimers();
});

afterEach(() => {
  vi.useRealTimers();
  clearToasts();
});

test("a pushed toast appears with its message and kind", () => {
  pushToast("Copied Primary", "success");
  const list = get(toasts);
  expect(list).toHaveLength(1);
  expect(list[0].message).toBe("Copied Primary");
  expect(list[0].kind).toBe("success");
});

test("toasts auto-dismiss after the configured duration", () => {
  pushToast("Saved", "success");
  expect(get(toasts)).toHaveLength(1);
  vi.advanceTimersByTime(TOAST_DURATION_MS + 10);
  expect(get(toasts)).toHaveLength(0);
});

test("identical consecutive messages refresh instead of stacking", () => {
  pushToast("Copied Primary", "success");
  pushToast("Copied Primary", "success");
  expect(get(toasts)).toHaveLength(1);

  // The second push reset the timer, so the toast survives the first window.
  vi.advanceTimersByTime(TOAST_DURATION_MS - 100);
  expect(get(toasts)).toHaveLength(1);
  vi.advanceTimersByTime(200);
  expect(get(toasts)).toHaveLength(0);
});

test("different messages stack", () => {
  pushToast("Copied Primary", "success");
  pushToast("Copied Secondary", "success");
  expect(get(toasts)).toHaveLength(2);
});

test("a toast can be dismissed manually", () => {
  pushToast("Saved", "success");
  dismissToast(get(toasts)[0].id);
  expect(get(toasts)).toHaveLength(0);
});
