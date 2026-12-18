import { fireEvent, render, screen } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { expect, test, vi } from "vitest";
import App from "../src/App.svelte";

let unlockCalls = 0;
const settings = {
  backupFolderPath: null,
  autoLockSeconds: 600,
  clipboardClearSeconds: 30,
  customCategories: ["API Keys"],
  sortOrder: "updatedAtDesc",
  recoverySeedHash: null,
  breachCheckEnabled: false,
  lastBreachCheck: null,
  icloudSyncEnabled: false,
  touchIdEnabled: false,
  themeMode: "System",
};
const invoke = vi.fn(async (cmd: string) => {
  switch (cmd) {
    case "has_vault":
      return true;
    case "unlock_remembered":
      throw new Error("No remembered master password.");
    case "unlock":
      unlockCalls += 1;
      if (unlockCalls === 1) {
        throw new Error("A stale lock file was found. The previous instance may have crashed.");
      }
      return undefined;
    case "break_stale_lock":
      return undefined;
    case "list_public_details":
      return [];
    case "get_settings":
      return settings;
    default:
      return undefined;
  }
});
vi.mock("@tauri-apps/api/core", () => ({
  invoke: (cmd: string, args?: unknown) => invoke(cmd, args),
}));

test("a stale lock prompts for confirmation, breaks, and retries unlock", async () => {
  unlockCalls = 0;
  invoke.mockClear();
  render(App);
  const password = await screen.findByTestId("unlock-password");
  await fireEvent.input(password, { target: { value: "master-password-1" } });
  await fireEvent.submit(password.closest("form")!);

  const dialog = await screen.findByTestId("confirm-dialog");
  expect(dialog.textContent).toContain("Break stale lock");
  await fireEvent.click(screen.getByTestId("confirm-accept"));

  expect(await screen.findByTestId("credential-list")).toBeInTheDocument();
  expect(invoke.mock.calls.some(([cmd]) => cmd === "break_stale_lock")).toBe(true);
  expect(unlockCalls).toBe(2);
});
