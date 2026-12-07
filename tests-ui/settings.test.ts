// Settings opens through the existing App boundary; detail controls keep their
// original test IDs and still apply/persist without restart.

import { render, screen, fireEvent, waitFor } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { vi, test, expect } from "vitest";
import App from "../src/App.svelte";
import { baseVaultSettings } from "./settings-fixtures";

const invoke = vi.fn(async (cmd: string, args?: any) => {
  switch (cmd) {
    case "has_vault": return true;
    case "unlock": return undefined;
    case "lock_vault": return undefined;
    case "list_public_details": return [];
    case "get_settings": return structuredClone(baseVaultSettings);
    case "update_settings": return undefined;
    case "autostart_is_enabled": return invoke.mock.calls.filter(([name]) => name === "autostart_enable").length > 0;
    case "autostart_enable": return true;
    case "autostart_disable": return true;
    case "get_global_shortcut_status":
      return { preferred: "Ctrl+Shift+K", active: "Ctrl+Shift+K", registrationError: null };
    default: return undefined;
  }
});
vi.mock("@tauri-apps/api/core", () => ({ invoke: (cmd: string, args?: any) => invoke(cmd, args) }));

test("theme and autostart remain functional through the Appearance section", async () => {
  const { unmount } = render(App);
  const passwordInput = await screen.findByTestId("unlock-password");
  await fireEvent.input(passwordInput, { target: { value: "pw" } });
  await fireEvent.submit(passwordInput.closest("form")!);
  await screen.findByTestId("credential-list");

  await fireEvent.click(screen.getByTestId("settings-button"));
  await fireEvent.click(await screen.findByTestId("settings-section-appearance"));
  const themeSelect = await screen.findByTestId("settings-theme");
  await fireEvent.change(themeSelect, { target: { value: "Light" } });

  expect(document.documentElement.classList.contains("light")).toBe(true);
  await waitFor(() => expect(invoke).toHaveBeenCalledWith("update_settings", expect.anything()));
  await screen.findByTestId("settings-theme-status");

  const autostartBox = screen.getByTestId("settings-autostart");
  await fireEvent.click(autostartBox);
  await waitFor(() => expect(invoke).toHaveBeenCalledWith("autostart_enable", undefined));
  await screen.findByTestId("settings-autostart-status");

  await fireEvent.change(themeSelect, { target: { value: "Dark" } });
  expect(document.documentElement.classList.contains("dark")).toBe(true);

  // Back retains the sheet and the persisted theme instead of dismissing it.
  await fireEvent.click(screen.getByTestId("settings-back"));
  expect(screen.getByTestId("settings-section-appearance")).toBeInTheDocument();
  await fireEvent.click(screen.getByTestId("settings-section-appearance"));
  expect(await screen.findByTestId("settings-theme")).toHaveValue("Dark");
  unmount();
});
