// simplify-editor-optional-fields: the Name is the only required field —
// an API Keys item saves with zero keys; blank NEW key rows are dropped as
// leftover form affordances; TOTP/tags are not editable here and stored
// values survive saves (no TOTP/tags UI renders at all).

import { render, screen, fireEvent, waitFor } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { vi, test, expect } from "vitest";
import App from "../src/App.svelte";

let savedDraft: any;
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
      savedDraft = args;
      return { saved: true };
    default:
      return undefined;
  }
});
vi.mock("@tauri-apps/api/core", () => ({ invoke: (cmd: string, args?: any) => invoke(cmd, args) }));

async function openEditor(title: string) {
  savedDraft = undefined;
  render(App);
  const passwordInput = await screen.findByTestId("unlock-password");
  await fireEvent.input(passwordInput, { target: { value: "pw" } });
  await fireEvent.submit(passwordInput.closest("form")!);
  await screen.findByTestId("credential-list");
  await fireEvent.click(screen.getByTestId("add-button"));
  await screen.findByTestId("editor-sheet");
  await fireEvent.input(screen.getByTestId("editor-title"), { target: { value: title } });
}

test("a name-only API Keys item saves with zero keys", async () => {
  await openEditor("Name only fixture");
  await fireEvent.click(screen.getByTestId("editor-save"));

  await waitFor(() => expect(savedDraft).not.toBeNull());
  expect(savedDraft.draft.apiKeyRows).toHaveLength(0);
  expect(savedDraft.draft.tags).toBeUndefined();
  expect(savedDraft.draft.totpSecret).toBeUndefined();
  await waitFor(() => expect(screen.queryByTestId("editor-sheet")).not.toBeInTheDocument());
});

test("a blank extra new key row is dropped and the save succeeds", async () => {
  await openEditor("Blank row fixture");
  await fireEvent.input(screen.getByTestId("editor-key-secret-0"), { target: { value: "sk-real" } });
  await fireEvent.click(screen.getByTestId("editor-add-key"));
  // Second row left completely blank — leftover affordance, not data.
  await fireEvent.click(screen.getByTestId("editor-save"));

  await waitFor(() => expect(savedDraft).not.toBeNull());
  expect(savedDraft.draft.apiKeyRows).toHaveLength(1);
  expect(savedDraft.draft.apiKeyRows[0].replacementSecret).toBe("sk-real");
  expect(screen.queryByTestId("editor-error")).not.toBeInTheDocument();
  await waitFor(() => expect(screen.queryByTestId("editor-sheet")).not.toBeInTheDocument());
});

test("a reference-only new key row is dropped too", async () => {
  await openEditor("Ref-only fixture");
  await fireEvent.input(screen.getByTestId("editor-key-secret-0"), { target: { value: "sk-real" } });
  await fireEvent.click(screen.getByTestId("editor-add-key"));
  await fireEvent.input(screen.getByTestId("editor-key-ref-1"), { target: { value: "prod" } });
  await fireEvent.click(screen.getByTestId("editor-save"));

  await waitFor(() => expect(savedDraft).not.toBeNull());
  expect(savedDraft.draft.apiKeyRows).toHaveLength(1);
  await waitFor(() => expect(screen.queryByTestId("editor-sheet")).not.toBeInTheDocument());
});

test("the editor renders no TOTP or tags UI", async () => {
  await openEditor("No totp tags fixture");
  expect(screen.queryByTestId("editor-totp-secret")).not.toBeInTheDocument();
  expect(screen.queryByTestId("editor-totp-algorithm")).not.toBeInTheDocument();
  expect(screen.queryByTestId("editor-totp-keep")).not.toBeInTheDocument();
  expect(screen.queryByTestId("editor-tags")).not.toBeInTheDocument();
  // And an empty name still blocks with inline focus + error.
  const title = screen.getByTestId("editor-title");
  await fireEvent.input(title, { target: { value: "" } });
  await fireEvent.click(screen.getByTestId("editor-save"));
  expect(title).toHaveFocus();
  await waitFor(() =>
    expect(screen.getByTestId("editor-title-error")).toHaveTextContent("A name is required.")
  );
  expect(title).toHaveAttribute("aria-invalid", "true");
  expect(savedDraft).toBeUndefined();
});
