// Modal focus management and form validation UX (ui-ux-quality): sheets
// trap focus and restore it on close, Escape closes a clean sheet, and
// forms validate inline with a recovery path.

import { render, screen, fireEvent, waitFor } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { vi, test, expect, beforeEach } from "vitest";
import App from "../src/App.svelte";

const cred1 = "11111111-1111-4111-8111-111111111111";

const invoke = vi.fn(async (cmd: string) => {
  switch (cmd) {
    case "has_vault":
      return true;
    case "unlock":
      return undefined;
    case "list_public_details":
      return [
        {
          id: cred1,
          kind: "API Keys",
          title: "Focus Fixture",
          account: "",
          baseUrl: null,
          models: [],
          keys: [],
          notes: "",
          tags: [],
          updatedAt: "2026-12-01T10:00:00Z",
          isFavorite: false,
          viewCount: 0,
          copyCount: 0, hasTotp: false, totpAlgorithm: "SHA-1",
        },
      ];
    case "get_settings":
      return {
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
    case "save_credential_editor":
      return { saved: true };
    default:
      return undefined;
  }
});
vi.mock("@tauri-apps/api/core", () => ({ invoke: (cmd: string) => invoke(cmd) }));

async function unlock() {
  render(App);
  const passwordInput = await screen.findByTestId("unlock-password");
  await fireEvent.input(passwordInput, { target: { value: "master-password-1" } });
  await fireEvent.submit(passwordInput.closest("form")!);
  await screen.findByTestId("credential-list");
}

beforeEach(() => {
  invoke.mockClear();
});

test("settings opens as a full-window view, traps focus, and restores it on close", async () => {
  await unlock();

  const settingsButton = screen.getByTestId("settings-button");
  settingsButton.focus();
  await fireEvent.click(settingsButton);

  const sheet = await screen.findByTestId("settings-sheet");
  // Full-window preferences region, not a modal dialog.
  expect(sheet).toHaveAttribute("role", "region");
  expect(sheet).toHaveAttribute("aria-label", "Settings");
  // Focus moved into the settings view.
  await waitFor(() => expect(sheet.contains(document.activeElement)).toBe(true));

  // Escape closes it.
  await fireEvent.keyDown(window, { key: "Escape", code: "Escape" });
  await waitFor(() => expect(screen.queryByTestId("settings-sheet")).not.toBeInTheDocument());
  // The workspace remounts as a full-window view replacement; focus lands
  // on a meaningful control (the workspace's new settings button).
  await waitFor(() => {
    const restored = screen.getByTestId("settings-button");
    expect(document.activeElement).toBe(restored);
  });
});

test("the editor sheet focuses its first field and Escape closes a clean sheet", async () => {
  await unlock();
  await fireEvent.click(screen.getByTestId("add-button"));

  const sheet = await screen.findByTestId("editor-sheet");
  await waitFor(() => expect(document.activeElement).toBe(screen.getByTestId("editor-title")));

  await fireEvent.keyDown(window, { key: "Escape", code: "Escape" });
  await waitFor(() => expect(screen.queryByTestId("editor-sheet")).not.toBeInTheDocument());
});

test("Escape with unsaved changes asks before discarding", async () => {
  await unlock();
  await fireEvent.click(screen.getByTestId("add-button"));
  await screen.findByTestId("editor-sheet");

  // Make an edit so the sheet becomes dirty.
  await fireEvent.input(screen.getByTestId("editor-title"), { target: { value: "Half typed" } });

  await fireEvent.keyDown(window, { key: "Escape", code: "Escape" });
  const dialog = await screen.findByTestId("confirm-dialog");
  expect(dialog.textContent).toContain("Discard unsaved changes");

  // Keep editing: the sheet stays open.
  await fireEvent.click(screen.getByTestId("confirm-cancel"));
  await waitFor(() => expect(screen.queryByTestId("confirm-dialog")).not.toBeInTheDocument());
  expect(screen.getByTestId("editor-sheet")).toBeInTheDocument();
});

test("the editor requires a name and focuses the invalid field", async () => {
  await unlock();
  await fireEvent.click(screen.getByTestId("add-button"));
  const sheet = await screen.findByTestId("editor-sheet");

  await fireEvent.click(screen.getByTestId("editor-save"));

  const error = await screen.findByTestId("editor-title-error");
  expect(error).toBeVisible();
  expect(error.textContent).toContain("A name is required");
  await waitFor(() => expect(document.activeElement).toBe(screen.getByTestId("editor-title")));
  expect(sheet).toBeInTheDocument();
});

test("password fields expose a show/hide toggle", async () => {
  // Render the unlock screen without unlocking so the field stays mounted.
  render(App);
  const passwordInput = await screen.findByTestId("unlock-password");
  expect(passwordInput).toHaveAttribute("type", "password");

  const toggle = screen.getByTestId("unlock-toggle-password");
  expect(toggle).toHaveAttribute("aria-label", "Show password");
  await fireEvent.click(toggle);
  expect(screen.getByTestId("unlock-password")).toHaveAttribute("type", "text");
  expect(screen.getByTestId("unlock-toggle-password")).toHaveAttribute(
    "aria-label",
    "Hide password"
  );
});
