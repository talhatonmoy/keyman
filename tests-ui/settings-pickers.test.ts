// Native backup pickers (settings-visual-rhythm): picked paths populate the
// existing typed fields, cancel/failure leaves fields untouched, and the
// typed-path handlers stay authoritative.

import { render, screen, fireEvent, cleanup, waitFor } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { afterEach, beforeEach, expect, test, vi } from "vitest";
import SettingsView from "../src/features/settings/SettingsView.svelte";
import { baseVaultSettings } from "./settings-fixtures";

const pick = vi.hoisted(() => ({
  results: {} as Record<string, string | null | Error>,
  reset: () => {
    pick.results = {
      folder: "/chosen/backups",
      export: "/chosen/out.keymanbackup",
      import: "/chosen/in.keymanbackup",
    };
  },
}));

const invoke = vi.fn(async (cmd: string, args?: any) => {
  switch (cmd) {
    case "get_settings":
      return structuredClone(baseVaultSettings);
    case "update_settings":
      return undefined;
    case "autostart_is_enabled":
      return false;
    case "get_global_shortcut_status":
      return { preferred: "Ctrl+Shift+K", active: "Ctrl+Shift+K", registrationError: null };
    default:
      return undefined;
  }
});
vi.mock("@tauri-apps/api/core", () => ({ invoke: (cmd: string, args?: any) => invoke(cmd, args) }));
vi.mock("@tauri-apps/plugin-dialog", () => ({
  open: async (opts?: { directory?: boolean }) => {
    const value = pick.results[opts?.directory ? "folder" : "import"];
    if (value instanceof Error) throw value;
    return value;
  },
  save: async () => {
    const value = pick.results.export;
    if (value instanceof Error) throw value;
    return value;
  },
}));

async function openBackups() {
  render(SettingsView, { onclose: vi.fn() });
  await screen.findByTestId("settings-section-appearance");
  await fireEvent.click(screen.getByTestId("settings-section-backups"));
  await screen.findByRole("heading", { name: "Backups", level: 3 });
}

beforeEach(() => {
  pick.reset();
  invoke.mockClear();
});
afterEach(() => {
  cleanup();
});

test("picking a folder populates the backup-folder field", async () => {
  await openBackups();
  const field = screen.getByTestId("settings-backup-folder");
  expect(field).toHaveValue(baseVaultSettings.backupFolderPath ?? "");

  await fireEvent.click(screen.getByTestId("settings-browse-folder"));
  await waitFor(() => expect(field).toHaveValue("/chosen/backups"));
});

test("picking an export destination populates the export field", async () => {
  await openBackups();
  await fireEvent.click(screen.getByTestId("settings-browse-export"));
  await waitFor(() =>
    expect(screen.getByTestId("settings-export-path")).toHaveValue("/chosen/out.keymanbackup")
  );
});

test("picking a file populates the import field", async () => {
  await openBackups();
  await fireEvent.click(screen.getByTestId("settings-browse-import"));
  await waitFor(() =>
    expect(screen.getByTestId("settings-import-path")).toHaveValue("/chosen/in.keymanbackup")
  );
});

test("cancelling a picker leaves the field untouched", async () => {
  pick.results.folder = null;
  await openBackups();

  const field = screen.getByTestId("settings-backup-folder");
  await fireEvent.input(field, { target: { value: "/typed/keeps" } });
  await fireEvent.click(screen.getByTestId("settings-browse-folder"));

  expect(field).toHaveValue("/typed/keeps");
});

test("a picker failure does not clobber field content", async () => {
  pick.results.export = new Error("dialog unavailable");
  await openBackups();

  const field = screen.getByTestId("settings-export-path");
  await fireEvent.input(field, { target: { value: "/typed/export" } });
  await fireEvent.click(screen.getByTestId("settings-browse-export"));

  expect(field).toHaveValue("/typed/export");
});

test("typed paths remain authoritative for the existing handlers", async () => {
  await openBackups();

  const field = screen.getByTestId("settings-backup-folder");
  await fireEvent.input(field, { target: { value: "/typed/saved" } });
  await fireEvent.click(screen.getByTestId("settings-save-backup-folder"));

  expect(invoke).toHaveBeenCalledWith(
    "update_settings",
    expect.objectContaining({ settings: expect.objectContaining({ backupFolderPath: "/typed/saved" }) })
  );
});
