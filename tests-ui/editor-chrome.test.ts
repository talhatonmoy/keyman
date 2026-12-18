// Editor sheet chrome (credential-editor): the header (title + ✕ close) and
// footer (Save/Cancel) sit outside the scrollable form body, the close
// button guards unsaved changes, and Save still submits from the footer.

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
      return { saved: true, _args: args };
    default:
      return undefined;
  }
});
vi.mock("@tauri-apps/api/core", () => ({ invoke: (cmd: string, args?: any) => invoke(cmd, args) }));

async function openEditor() {
  render(App);
  const passwordInput = await screen.findByTestId("unlock-password");
  await fireEvent.input(passwordInput, { target: { value: "master-password-1" } });
  await fireEvent.submit(passwordInput.closest("form")!);
  await screen.findByTestId("credential-list");
  await fireEvent.click(screen.getByTestId("add-button"));
  await screen.findByTestId("editor-sheet");
}

test("editor header and footer sit outside the scrollable form body", async () => {
  await openEditor();

  const sheet = screen.getByTestId("editor-sheet");
  const body = sheet.querySelector<HTMLElement>(".sheet-body");
  expect(body).toBeTruthy();
  // Form fields scroll inside the body.
  expect(body!.contains(screen.getByTestId("editor-title"))).toBe(true);
  expect(body!.contains(screen.getByTestId("editor-notes"))).toBe(true);
  // Close button lives in the sticky header; Save/Cancel in the sticky footer.
  expect(body!.contains(screen.getByTestId("editor-close"))).toBe(false);
  expect(body!.contains(screen.getByTestId("editor-save"))).toBe(false);
  expect(body!.contains(screen.getByTestId("editor-cancel"))).toBe(false);
  expect(sheet.querySelector(".sheet-header")).toContainElement(screen.getByTestId("editor-close"));
  expect(sheet.querySelector(".sheet-footer")).toContainElement(screen.getByTestId("editor-save"));
  expect(sheet.querySelector(".sheet-footer")).toContainElement(screen.getByTestId("editor-cancel"));
});

test("the header close button guards unsaved changes before dismissing", async () => {
  await openEditor();

  await fireEvent.input(screen.getByTestId("editor-title"), { target: { value: "Half typed" } });
  await fireEvent.click(screen.getByTestId("editor-close"));

  const dialog = await screen.findByTestId("confirm-dialog");
  expect(dialog.textContent).toContain("Discard unsaved changes");

  // Keep editing: the sheet stays open.
  await fireEvent.click(screen.getByTestId("confirm-cancel"));
  await waitFor(() => expect(screen.queryByTestId("confirm-dialog")).not.toBeInTheDocument());
  expect(screen.getByTestId("editor-sheet")).toBeInTheDocument();
});

test("the header close button dismisses a clean editor without saving", async () => {
  await openEditor();

  await fireEvent.click(screen.getByTestId("editor-close"));
  await waitFor(() => expect(screen.queryByTestId("editor-sheet")).not.toBeInTheDocument());
  expect(invoke).not.toHaveBeenCalledWith("save_credential_editor", expect.anything());
});

test("saving from the footer submits the draft and closes the editor", async () => {
  await openEditor();

  await fireEvent.input(screen.getByTestId("editor-title"), { target: { value: "Footer save" } });
  await fireEvent.input(screen.getByTestId("editor-key-secret-0"), { target: { value: "sk-footer-test" } });
  await fireEvent.click(screen.getByTestId("editor-save"));

  await waitFor(() => expect(screen.queryByTestId("editor-sheet")).not.toBeInTheDocument());
  expect(invoke).toHaveBeenCalledWith(
    "save_credential_editor",
    expect.objectContaining({ draft: expect.objectContaining({ title: "Footer save" }) })
  );
});

test("a remote plaintext http base URL warns while loopback does not", async () => {
  await openEditor();
  const base = screen.getByTestId("editor-baseurl");

  await fireEvent.input(base, { target: { value: "http://api.example.com/v1" } });
  expect(await screen.findByTestId("editor-insecure-url")).toBeInTheDocument();

  await fireEvent.input(base, { target: { value: "http://127.0.0.1:11434/v1" } });
  await waitFor(() => expect(screen.queryByTestId("editor-insecure-url")).not.toBeInTheDocument());
});
