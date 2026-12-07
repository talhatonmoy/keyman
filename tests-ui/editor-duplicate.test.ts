// Duplicate resolution in the credential editor (ui-ux-quality): the
// editor uses the shared in-app dialog with Merge / Add-as-new / Cancel
// instead of nested native `confirm()` prompts.

import { render, screen, fireEvent, waitFor } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { vi, test, expect } from "vitest";
import App from "../src/App.svelte";

const invoke = vi.fn(async (cmd: string, args?: any) => {
  switch (cmd) {
    case "has_vault":
      return true;
    case "unlock":
      return undefined;
    case "list_public_details":
      return [];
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
      if (args?.resolution === "ask") {
        return {
          duplicate: {
            existingId: "existing-id",
            existingTitle: "Existing Item",
            existingAccount: "acct@example.com",
          },
        };
      }
      return { saved: true };
    default:
      return undefined;
  }
});
vi.mock("@tauri-apps/api/core", () => ({ invoke: (cmd: string, args?: any) => invoke(cmd, args) }));

async function openEditor() {
  render(App);
  const passwordInput = await screen.findByTestId("unlock-password");
  await fireEvent.input(passwordInput, { target: { value: "pw" } });
  await fireEvent.submit(passwordInput.closest("form")!);
  await screen.findByTestId("credential-list");
  await fireEvent.click(screen.getByTestId("add-button"));
  await screen.findByTestId("editor-sheet");
  await fireEvent.input(screen.getByTestId("editor-title"), { target: { value: "Existing Item" } });
  // A new API Key item needs at least one key value (credential-editor: input validation).
  await fireEvent.input(screen.getByTestId("editor-key-secret-0"), { target: { value: "sk-dup-test" } });
}

test("a duplicate prompts one themed dialog offering Merge and Add as new", async () => {
  const nativeConfirm = vi.spyOn(window, "confirm");
  await openEditor();
  await fireEvent.click(screen.getByTestId("editor-save"));

  const dialog = await screen.findByTestId("confirm-dialog");
  expect(dialog.textContent).toContain("Duplicate credential");
  expect(dialog.textContent).toContain("Existing Item");
  expect(nativeConfirm).not.toHaveBeenCalled();

  // The three ways out are all present.
  expect(screen.getByTestId("confirm-option-merge")).toBeInTheDocument();
  expect(screen.getByTestId("confirm-accept")).toHaveTextContent("Add as new item");
  expect(screen.getByTestId("confirm-cancel")).toBeInTheDocument();
  nativeConfirm.mockRestore();
});

test("choosing Merge re-saves with the merge resolution", async () => {
  await openEditor();
  await fireEvent.click(screen.getByTestId("editor-save"));
  await screen.findByTestId("confirm-dialog");

  await fireEvent.click(screen.getByTestId("confirm-option-merge"));
  await waitFor(() =>
    expect(invoke).toHaveBeenCalledWith(
      "save_credential_editor",
      expect.objectContaining({ resolution: "merge" })
    )
  );
});

test("choosing Add as new re-saves with the addAnyway resolution", async () => {
  await openEditor();
  await fireEvent.click(screen.getByTestId("editor-save"));
  await screen.findByTestId("confirm-dialog");

  await fireEvent.click(screen.getByTestId("confirm-accept"));
  await waitFor(() =>
    expect(invoke).toHaveBeenCalledWith(
      "save_credential_editor",
      expect.objectContaining({ resolution: "addAnyway" })
    )
  );
});

test("cancelling the duplicate dialog aborts the save", async () => {
  await openEditor();
  await fireEvent.click(screen.getByTestId("editor-save"));
  await screen.findByTestId("confirm-dialog");

  await fireEvent.click(screen.getByTestId("confirm-cancel"));
  await waitFor(() => expect(screen.queryByTestId("confirm-dialog")).not.toBeInTheDocument());
  // Only the initial "ask" attempt happened — no merge, no add-anyway.
  const calls = invoke.mock.calls.filter(([cmd]) => cmd === "save_credential_editor");
  expect(calls).toHaveLength(1);
  expect(calls[0][1].resolution).toBe("ask");
  // The editor stays open so the user can adjust the name.
  expect(screen.getByTestId("editor-sheet")).toBeInTheDocument();
});
