import { fireEvent, render, screen } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { beforeEach, expect, test, vi } from "vitest";
import App from "../src/App.svelte";
import SettingsView from "../src/features/settings/SettingsView.svelte";

let remembered = false;
const invoke = vi.fn(async (command: string, args?: any) => {
  switch (command) {
    case "has_vault":
      return true;
    case "unlock_remembered":
      if (!remembered) throw new Error("No remembered master password. Unlock with your master password instead.");
      return true;
    case "unlock":
      return undefined;
    case "remember_master_password":
      remembered = true;
      return true;
    case "forget_master_password":
      remembered = false;
      return true;
    case "list_public_details":
      return [];
    case "get_settings":
      return { customCategories: [], themeMode: "Dark" };
    case "autostart_is_enabled":
      return false;
    case "get_global_shortcut_status":
      return { preferred: "Ctrl+Shift+K", active: "Ctrl+Shift+K", registrationError: null };
    default:
      return undefined;
  }
});
vi.mock("@tauri-apps/api/core", () => ({
  invoke: (command: string, args?: unknown) => invoke(command, args),
}));

beforeEach(() => {
  remembered = false;
  invoke.mockClear();
});

test("the unlock checkbox stores the master password in the OS keyring", async () => {
  const { unmount } = render(App);
  const password = await screen.findByTestId("unlock-password");
  await fireEvent.input(password, { target: { value: "master-password-1" } });
  await fireEvent.click(screen.getByTestId("unlock-remember"));
  await fireEvent.submit(password.closest("form")!);
  await screen.findByTestId("credential-list");
  expect(invoke).toHaveBeenCalledWith("remember_master_password", {
    masterPassword: "master-password-1",
  });
  unmount();
});

test("a remembered master password auto-unlocks the vault on startup", async () => {
  remembered = true;
  const { unmount } = render(App);
  expect(await screen.findByTestId("credential-list")).toBeInTheDocument();
  expect(invoke.mock.calls.some(([command]) => command === "unlock_remembered")).toBe(true);
  unmount();
});

test("Settings Security can forget the saved master password", async () => {
  remembered = true;
  const { unmount } = render(SettingsView, { onclose: vi.fn() });
  await fireEvent.click(await screen.findByTestId("settings-section-security"));
  await fireEvent.click(screen.getByTestId("settings-forget-password"));
  expect(await screen.findByTestId("settings-remember-status")).toHaveTextContent(
    "Saved master password forgotten"
  );
  expect(invoke).toHaveBeenCalledWith("forget_master_password", undefined);
  expect(remembered).toBe(false);
  unmount();
});
