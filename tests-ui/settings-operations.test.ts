import { render, screen, fireEvent, waitFor, cleanup } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { afterEach, beforeEach, expect, test, vi } from "vitest";
import { get } from "svelte/store";
import SettingsView from "../src/features/settings/SettingsView.svelte";
import { confirmRequest, resolveConfirm } from "../src/lib/ui/confirm";
import { baseVaultSettings } from "./settings-fixtures";

let behaviors: Record<string, (args?: any) => unknown> = {};
const invoke = vi.fn(async (cmd: string, args?: any) => {
  if (behaviors[cmd]) return behaviors[cmd](args);
  switch (cmd) {
    case "get_settings": return structuredClone(baseVaultSettings);
    case "update_settings": return undefined;
    case "autostart_is_enabled": return false;
    case "autostart_enable":
    case "autostart_disable": return true;
    case "get_global_shortcut_status":
      return { preferred: "Ctrl+Shift+K", active: "Ctrl+Shift+K", registrationError: null };
    case "get_default_shortcut": return "CmdOrCtrl+Shift+K";
    case "clipboard_available": return true;
    case "setup_recovery_phrase": return ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"];
    default: return undefined;
  }
});
vi.mock("@tauri-apps/api/core", () => ({ invoke: (cmd: string, args?: any) => invoke(cmd, args) }));

async function openSettings() {
  const onclose = vi.fn();
  render(SettingsView, { onclose });
  await screen.findByTestId("settings-section-appearance");
  return onclose;
}

beforeEach(() => {
  behaviors = {};
  invoke.mockClear();
  resolveConfirm(null);
});
afterEach(() => {
  resolveConfirm(null);
  cleanup();
});

test("all six described sections have explicit Back and restore row focus", async () => {
  await openSettings();
  const sections = [
    ["appearance", "Appearance"],
    ["shortcut", "Shortcut & Behavior"],
    ["security", "Security"],
    ["categories", "Categories"],
    ["backups", "Backups"],
    ["recovery", "Recovery"],
  ] as const;

  for (const [id, title] of sections) {
    const row = screen.getByTestId(`settings-section-${id}`);
    expect(row).toHaveTextContent(/.+/);
    await fireEvent.click(row);
    expect(screen.getByRole("heading", { name: title, level: 3 })).toBeInTheDocument();
    const back = screen.getByTestId("settings-back");
    expect(back).toHaveFocus();
    await fireEvent.click(back);
    expect(screen.getByTestId("settings-sheet")).toBeInTheDocument();
    expect(screen.getByTestId(`settings-section-${id}`)).toHaveFocus();
  }
});

test("failed initial loading has an actionable retry and recovers", async () => {
  behaviors.get_settings = vi.fn()
    .mockRejectedValueOnce(new Error("vault settings locked"))
    .mockImplementationOnce(() => structuredClone(baseVaultSettings));
  render(SettingsView, { onclose: vi.fn() });
  expect(await screen.findByTestId("settings-error")).toHaveTextContent("vault settings locked");
  await fireEvent.click(screen.getByTestId("settings-retry-load"));
  expect(await screen.findByTestId("settings-section-appearance")).toBeInTheDocument();
  expect(screen.queryByTestId("settings-error")).not.toBeInTheDocument();
});

test("failed theme and autostart mutations show errors without stale success", async () => {
  behaviors.update_settings = () => { throw new Error("read-only settings"); };
  behaviors.autostart_enable = () => { throw new Error("login items unavailable"); };
  await openSettings();
  await fireEvent.click(screen.getByTestId("settings-section-appearance"));

  await fireEvent.change(screen.getByTestId("settings-theme"), { target: { value: "Dark" } });
  expect(await screen.findByTestId("settings-theme-error")).toHaveTextContent("saved value was restored");
  expect(screen.getByTestId("settings-theme")).toHaveValue("System");
  expect(document.documentElement.classList.contains("dark")).toBe(false);
  expect(screen.queryByTestId("settings-theme-status")).not.toBeInTheDocument();

  await fireEvent.click(screen.getByTestId("settings-autostart"));
  expect(await screen.findByTestId("settings-autostart-error")).toHaveTextContent("login items unavailable");
  expect(screen.getByTestId("settings-autostart")).not.toBeChecked();
  expect(screen.queryByTestId("settings-autostart-status")).not.toBeInTheDocument();
});

test("clipboard unavailable warning and the platform default shortcut are surfaced", async () => {
  behaviors.clipboard_available = () => false;
  await openSettings();
  await fireEvent.click(screen.getByTestId("settings-section-security"));
  expect(await screen.findByTestId("settings-clipboard-unavailable")).toHaveTextContent(
    "system clipboard is not available"
  );
  await fireEvent.click(screen.getByTestId("settings-back"));
  await fireEvent.click(screen.getByTestId("settings-section-shortcut"));
  expect(await screen.findByTestId("settings-shortcut-recovery-hint")).toHaveTextContent(
    "CmdOrCtrl+Shift+K"
  );
});

test("auto-lock and clipboard settings persist independently", async () => {
  await openSettings();
  await fireEvent.click(screen.getByTestId("settings-section-security"));
  await fireEvent.change(screen.getByTestId("settings-autolock"), { target: { value: "900" } });
  await screen.findByTestId("settings-autolock-status");
  expect(invoke).toHaveBeenLastCalledWith("update_settings", {
    settings: expect.objectContaining({ autoLockSeconds: 900, clipboardClearSeconds: 30 }),
  });

  await fireEvent.change(screen.getByTestId("settings-clipboard"), { target: { value: "60" } });
  await screen.findByTestId("settings-clipboard-status");
  expect(invoke).toHaveBeenLastCalledWith("update_settings", {
    settings: expect.objectContaining({ autoLockSeconds: 900, clipboardClearSeconds: 60 }),
  });
});

test("password failure preserves the draft and success clears it", async () => {
  behaviors.change_master_password = vi.fn()
    .mockRejectedValueOnce(new Error("password policy failed"))
    .mockResolvedValueOnce(undefined);
  await openSettings();
  await fireEvent.click(screen.getByTestId("settings-section-security"));
  const input = screen.getByTestId("settings-new-password");
  await fireEvent.input(input, { target: { value: "brand-new-password" } });
  await fireEvent.click(screen.getByTestId("settings-change-password"));

  expect(await screen.findByTestId("settings-password-error")).toHaveTextContent("password policy failed");
  expect(input).toHaveValue("brand-new-password");
  expect(screen.queryByTestId("settings-password-status")).not.toBeInTheDocument();

  await fireEvent.click(screen.getByTestId("settings-change-password"));
  expect(await screen.findByTestId("settings-password-status")).toHaveTextContent("Master password changed");
  expect(input).toHaveValue("");
});

test("category edits save normalized values and survive section navigation", async () => {
  await openSettings();
  await fireEvent.click(screen.getByTestId("settings-section-categories"));
  await fireEvent.input(screen.getByTestId("settings-categories"), {
    target: { value: " Infrastructure, Personal, ,Clients " },
  });
  await fireEvent.click(screen.getByTestId("settings-save-categories"));
  expect(await screen.findByTestId("settings-categories-status")).toHaveTextContent("Categories saved");
  expect(invoke).toHaveBeenCalledWith("update_settings", {
    settings: expect.objectContaining({ customCategories: ["Infrastructure", "Personal", "Clients"] }),
  });

  await fireEvent.click(screen.getByTestId("settings-back"));
  await fireEvent.click(screen.getByTestId("settings-section-categories"));
  expect(screen.getByTestId("settings-categories")).toHaveValue("Infrastructure, Personal, Clients");
});

test("backup folder save and export have per-operation pending and success", async () => {
  let finishExport!: () => void;
  behaviors.export_backup = vi.fn(() => new Promise<void>((resolve) => { finishExport = resolve; }));
  await openSettings();
  await fireEvent.click(screen.getByTestId("settings-section-backups"));

  await fireEvent.input(screen.getByTestId("settings-backup-folder"), { target: { value: "/new/backups" } });
  await fireEvent.click(screen.getByTestId("settings-save-backup-folder"));
  await screen.findByTestId("settings-backup-folder-status");
  expect(invoke).toHaveBeenCalledWith("update_settings", {
    settings: expect.objectContaining({ backupFolderPath: "/new/backups" }),
  });

  await fireEvent.input(screen.getByTestId("settings-export-path"), { target: { value: "/exports/vault.keymanbackup" } });
  const exportButton = screen.getByTestId("settings-export");
  void fireEvent.click(exportButton);
  void fireEvent.click(exportButton);
  expect(await screen.findByText("Exporting…")).toBeDisabled();
  expect(behaviors.export_backup).toHaveBeenCalledTimes(1);
  finishExport();
  expect(await screen.findByTestId("settings-export-status")).toHaveTextContent("Backup exported");
  expect(screen.queryByTestId("settings-export-error")).not.toBeInTheDocument();
});

test("failed export and import never claim success; successful import clears its password", async () => {
  behaviors.export_backup = () => { throw new Error("disk full"); };
  behaviors.import_backup = vi.fn()
    .mockRejectedValueOnce(new Error("wrong backup password"))
    .mockResolvedValueOnce(undefined);
  await openSettings();
  await fireEvent.click(screen.getByTestId("settings-section-backups"));
  await fireEvent.input(screen.getByTestId("settings-export-path"), { target: { value: "/export" } });
  await fireEvent.click(screen.getByTestId("settings-export"));
  expect(await screen.findByTestId("settings-export-error")).toHaveTextContent("disk full");
  expect(screen.queryByTestId("settings-export-status")).not.toBeInTheDocument();

  await fireEvent.input(screen.getByTestId("settings-import-path"), { target: { value: "/import" } });
  const password = screen.getByTestId("settings-import-password");
  await fireEvent.input(password, { target: { value: "backup-secret" } });
  await fireEvent.click(screen.getByTestId("settings-import"));
  expect(await screen.findByTestId("settings-import-error")).toHaveTextContent("current vault was not replaced");
  expect(password).toHaveValue("backup-secret");

  await fireEvent.click(screen.getByTestId("settings-import"));
  expect(await screen.findByTestId("settings-import-status")).toHaveTextContent("vault replaced");
  expect(password).toHaveValue("");
});

test("recovery generation/copy failures are actionable and Done hides the phrase", async () => {
  behaviors.setup_recovery_phrase = vi.fn()
    .mockRejectedValueOnce(new Error("recovery setup failed"))
    .mockResolvedValueOnce(["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"]);
  behaviors.copy_plain_text = () => { throw new Error("clipboard unavailable"); };
  await openSettings();
  await fireEvent.click(screen.getByTestId("settings-section-recovery"));
  await fireEvent.click(screen.getByTestId("settings-generate-phrase"));
  expect(await screen.findByTestId("settings-generate-phrase-error")).toHaveTextContent("recovery setup failed");
  await fireEvent.click(screen.getByTestId("settings-generate-phrase"));
  expect((await screen.findByTestId("settings-recovery-words")).querySelectorAll("li")).toHaveLength(12);
  await fireEvent.click(screen.getByTestId("settings-copy-phrase"));
  expect(await screen.findByTestId("settings-copy-phrase-error")).toHaveTextContent("clipboard unavailable");
  expect(screen.queryByTestId("settings-copy-phrase-status")).not.toBeInTheDocument();

  behaviors.copy_plain_text = () => undefined;
  await fireEvent.click(screen.getByTestId("settings-copy-phrase"));
  await screen.findByTestId("settings-copy-phrase-status");
  expect(invoke).toHaveBeenLastCalledWith("copy_plain_text", { text: "one two three four five six seven eight nine ten eleven twelve" });
  await fireEvent.click(screen.getByTestId("settings-phrase-done"));
  expect(screen.queryByTestId("settings-recovery-words")).not.toBeInTheDocument();
  expect(screen.getByTestId("settings-generate-phrase-status")).toHaveTextContent("Keep your offline copy safe");
});

test("dirty password close is guarded and clean Escape closes without quitting", async () => {
  const onclose = await openSettings();
  await fireEvent.click(screen.getByTestId("settings-section-security"));
  await fireEvent.input(screen.getByTestId("settings-new-password"), { target: { value: "unsaved-password" } });
  await fireEvent.click(screen.getByTestId("settings-close"));
  await waitFor(() => expect(get(confirmRequest)).not.toBeNull());
  resolveConfirm(null);
  await waitFor(() => expect(get(confirmRequest)).toBeNull());
  expect(onclose).not.toHaveBeenCalled();

  await fireEvent.click(screen.getByTestId("settings-close"));
  await waitFor(() => expect(get(confirmRequest)).not.toBeNull());
  resolveConfirm("confirm");
  await waitFor(() => expect(onclose).toHaveBeenCalledTimes(1));
  expect(invoke).not.toHaveBeenCalledWith("quit_app", undefined);

  cleanup();
  const secondClose = await openSettings();
  await fireEvent.keyDown(window, { key: "Escape" });
  await waitFor(() => expect(secondClose).toHaveBeenCalledTimes(1));
});

test("unsaved import/backup fields also guard Escape", async () => {
  const onclose = await openSettings();
  await fireEvent.click(screen.getByTestId("settings-section-backups"));
  await fireEvent.input(screen.getByTestId("settings-import-path"), { target: { value: "/unsaved-import" } });
  await fireEvent.keyDown(window, { key: "Escape" });
  await waitFor(() => expect(get(confirmRequest)).not.toBeNull());
  expect(onclose).not.toHaveBeenCalled();
  resolveConfirm(null);
});

test("Quit uses only quit_app, reports failure, and Done remains non-terminating", async () => {
  behaviors.quit_app = vi.fn()
    .mockRejectedValueOnce(new Error("termination denied"))
    .mockResolvedValueOnce(undefined);
  const onclose = await openSettings();

  await fireEvent.click(screen.getByTestId("settings-close"));
  await waitFor(() => expect(onclose).toHaveBeenCalledTimes(1));
  expect(invoke).not.toHaveBeenCalledWith("quit_app", undefined);

  cleanup();
  await openSettings();
  await fireEvent.click(screen.getByTestId("settings-quit"));
  expect(await screen.findByTestId("settings-quit-error")).toHaveTextContent("termination denied");
  expect(screen.queryByTestId("settings-quit-status")).not.toBeInTheDocument();
  await fireEvent.click(screen.getByTestId("settings-quit"));
  expect(await screen.findByTestId("settings-quit-status")).toHaveTextContent("Quit requested");
  expect(behaviors.quit_app).toHaveBeenCalledTimes(2);
});
