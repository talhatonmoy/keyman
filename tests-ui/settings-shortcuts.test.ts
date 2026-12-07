import { render, screen, fireEvent, waitFor, cleanup } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import SettingsView from "../src/features/settings/SettingsView.svelte";
import {
  isIgnoredShortcutKey,
  normalizeShortcutChord,
} from "../src/features/settings/shortcutRecorder";
import { baseVaultSettings } from "./settings-fixtures";

let setImplementation: (shortcut: string) => Promise<string> = async (shortcut) => shortcut;
let statusImplementation = async () => ({
  preferred: "Ctrl+Shift+K",
  active: "Ctrl+Shift+K" as string | null,
  registrationError: null as string | null,
});
let restoreImplementation = statusImplementation;

const invoke = vi.fn(async (cmd: string, args?: any) => {
  switch (cmd) {
    case "get_settings": return structuredClone(baseVaultSettings);
    case "autostart_is_enabled": return false;
    case "get_global_shortcut_status": return statusImplementation();
    case "set_global_shortcut": return setImplementation(args.shortcut);
    case "restore_default_global_shortcut": return restoreImplementation();
    default: return undefined;
  }
});
vi.mock("@tauri-apps/api/core", () => ({ invoke: (cmd: string, args?: any) => invoke(cmd, args) }));

async function openShortcutSection() {
  render(SettingsView, { onclose: vi.fn() });
  await fireEvent.click(await screen.findByTestId("settings-section-shortcut"));
  return screen.findByTestId("settings-record-shortcut");
}

beforeEach(() => {
  invoke.mockClear();
  setImplementation = async (shortcut) => shortcut;
  statusImplementation = async () => ({
    preferred: "Ctrl+Shift+K",
    active: "Ctrl+Shift+K",
    registrationError: null,
  });
  restoreImplementation = statusImplementation;
});
afterEach(() => cleanup());

describe("shortcut chord normalization", () => {
  test("supports Ctrl+Q and orders combined modifiers consistently", () => {
    expect(normalizeShortcutChord({ key: "q", ctrlKey: true, metaKey: false, shiftKey: false, altKey: false }))
      .toBe("CmdOrCtrl+Q");
    expect(normalizeShortcutChord({ key: "a", ctrlKey: true, metaKey: false, shiftKey: true, altKey: true }))
      .toBe("CmdOrCtrl+Shift+Alt+A");
  });

  test("ignores modifiers and lock keys and rejects an unmodified letter", () => {
    for (const key of ["Control", "Shift", "Alt", "Meta", "CapsLock", "NumLock", "ScrollLock"]) {
      const event = { key, ctrlKey: key === "Control", metaKey: false, shiftKey: key === "Shift", altKey: key === "Alt" };
      expect(isIgnoredShortcutKey(event)).toBe(true);
      expect(normalizeShortcutChord(event)).toBeNull();
    }
    expect(normalizeShortcutChord({ key: "q", ctrlKey: false, metaKey: false, shiftKey: false, altKey: false }))
      .toBeNull();
  });
});

test("displays live preferred/inactive status, registration errors, and restores explicitly", async () => {
  statusImplementation = async () => ({
    preferred: "CmdOrCtrl+Q",
    active: null,
    registrationError: "The preferred chord is already in use.",
  });
  restoreImplementation = async () => ({
    preferred: "Ctrl+Shift+K",
    active: "Ctrl+Shift+K",
    registrationError: null,
  });
  await openShortcutSection();

  expect(screen.getByTestId("settings-shortcut-current")).toHaveTextContent("CmdOrCtrl+Q");
  expect(screen.getByTestId("settings-shortcut-registration-error")).toHaveTextContent("already in use");
  expect(screen.getByText("Not active")).toBeInTheDocument();

  await fireEvent.click(screen.getByTestId("settings-restore-shortcut"));
  await waitFor(() => expect(invoke).toHaveBeenCalledWith("restore_default_global_shortcut", undefined));
  expect(await screen.findByTestId("settings-shortcut-status")).toHaveTextContent("Default shortcut restored");
  expect(screen.getByTestId("settings-shortcut-current")).toHaveTextContent("Ctrl+Shift+K");
});

test("modifier-only and lock-key presses wait; Escape cancels with no mutation", async () => {
  await openShortcutSection();
  await fireEvent.click(screen.getByTestId("settings-record-shortcut"));

  await fireEvent.keyDown(window, { key: "Control", ctrlKey: true });
  await fireEvent.keyDown(window, { key: "CapsLock" });
  expect(screen.getByTestId("settings-shortcut-recording")).toBeInTheDocument();
  expect(screen.getByTestId("settings-shortcut-current")).toHaveTextContent("Ctrl+Shift+K");

  await fireEvent.keyDown(window, { key: "Escape" });
  expect(screen.queryByTestId("settings-shortcut-recording")).not.toBeInTheDocument();
  expect(invoke).not.toHaveBeenCalledWith("set_global_shortcut", expect.anything());
  expect(screen.getByTestId("settings-shortcut-current")).toHaveTextContent("Ctrl+Shift+K");
});

test("normalizes Ctrl+Q and rejects only the physical macOS Command+Q quit chord", async () => {
  const originalPlatform = Object.getOwnPropertyDescriptor(navigator, "platform");
  try {
    Object.defineProperty(navigator, "platform", { configurable: true, value: "MacIntel" });
    await openShortcutSection();

    await fireEvent.click(screen.getByTestId("settings-record-shortcut"));
    await fireEvent.keyDown(window, { key: "q", metaKey: true });
    expect(await screen.findByTestId("settings-shortcut-error")).toHaveTextContent("reserved for Quit");
    expect(invoke).not.toHaveBeenCalledWith("set_global_shortcut", expect.anything());

    await fireEvent.click(screen.getByTestId("settings-record-shortcut"));
    await fireEvent.keyDown(window, { key: "q", ctrlKey: true });
    await waitFor(() => expect(invoke).toHaveBeenCalledWith("set_global_shortcut", { shortcut: "CmdOrCtrl+Q" }));
    expect(await screen.findByTestId("settings-shortcut-current")).toHaveTextContent("CmdOrCtrl+Q");
  } finally {
    if (originalPlatform) Object.defineProperty(navigator, "platform", originalPlatform);
  }
});

test("a conflict retains active state and the explicit retry can recover", async () => {
  setImplementation = vi.fn()
    .mockRejectedValueOnce(new Error("Global registration conflict"))
    .mockResolvedValueOnce("CmdOrCtrl+R");
  await openShortcutSection();

  await fireEvent.click(screen.getByTestId("settings-record-shortcut"));
  await fireEvent.keyDown(window, { key: "r", ctrlKey: true });
  const error = await screen.findByTestId("settings-shortcut-error");
  expect(error).toHaveTextContent("previous active binding was preserved");
  expect(screen.getByTestId("settings-shortcut-current")).toHaveTextContent("Ctrl+Shift+K");
  expect(screen.queryByTestId("settings-shortcut-status")).not.toBeInTheDocument();

  await fireEvent.click(screen.getByTestId("settings-retry-shortcut"));
  await screen.findByTestId("settings-shortcut-status");
  expect(setImplementation).toHaveBeenCalledTimes(2);
  expect(screen.getByTestId("settings-shortcut-current")).toHaveTextContent("CmdOrCtrl+R");
});

test("shortcut registration is single-flight and exposes pending state", async () => {
  let finish!: (value: string) => void;
  setImplementation = vi.fn(() => new Promise<string>((resolve) => { finish = resolve; }));
  await openShortcutSection();

  await fireEvent.click(screen.getByTestId("settings-record-shortcut"));
  void fireEvent.keyDown(window, { key: "q", ctrlKey: true });
  expect(await screen.findByText("Activating shortcut…")).toBeDisabled();
  void fireEvent.keyDown(window, { key: "a", ctrlKey: true });
  expect(setImplementation).toHaveBeenCalledTimes(1);

  finish("CmdOrCtrl+Q");
  expect(await screen.findByTestId("settings-shortcut-status")).toHaveTextContent("Shortcut set to CmdOrCtrl+Q");
});

test("failed live-status loading offers a useful retry", async () => {
  statusImplementation = vi.fn()
    .mockRejectedValueOnce(new Error("status unavailable"))
    .mockResolvedValueOnce({ preferred: "Ctrl+Alt+K", active: "Ctrl+Alt+K", registrationError: null });
  await openShortcutSection();
  expect(screen.getByTestId("settings-shortcut-load-error")).toHaveTextContent("status unavailable");
  expect(screen.getByTestId("settings-shortcut-current")).toHaveTextContent("Unavailable");

  await fireEvent.click(screen.getByTestId("settings-retry-shortcut-status"));
  await waitFor(() => expect(screen.getByTestId("settings-shortcut-current")).toHaveTextContent("Ctrl+Alt+K"));
  expect(screen.queryByTestId("settings-shortcut-load-error")).not.toBeInTheDocument();
});
