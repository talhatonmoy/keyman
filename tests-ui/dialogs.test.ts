// Shared dialog + toast primitives (ui-ux-quality): the in-app confirmation
// dialog replaces native `confirm()` for destructive actions, and transient
// feedback is announced through a live region without stealing focus.

import { render, screen, fireEvent, waitFor } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { vi, test, expect, beforeEach } from "vitest";
import App from "../src/App.svelte";

const cred1 = "11111111-1111-4111-8111-111111111111";

const invoke = vi.fn(async (cmd: string, args?: any) => {
  switch (cmd) {
    case "has_vault":
      return true;
    case "unlock":
      return undefined;
    case "lock_vault":
      return undefined;
    case "list_public_details":
      return [
        {
          id: cred1,
          kind: "API Keys",
          title: "Deletable Fixture",
          account: "acct@example.com",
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
    case "delete_credential":
      return undefined;
    default:
      return undefined;
  }
});
vi.mock("@tauri-apps/api/core", () => ({ invoke: (cmd: string, args?: any) => invoke(cmd, args) }));

async function unlockAndOpenList() {
  render(App);
  const passwordInput = await screen.findByTestId("unlock-password");
  await fireEvent.input(passwordInput, { target: { value: "master-password-1" } });
  await fireEvent.submit(passwordInput.closest("form")!);
  await screen.findByTestId("credential-list");
  // The item's actions live in the expanded detail region.
  await fireEvent.click(await screen.findByTestId(`card-toggle-${cred1}`));
  await screen.findByTestId(`details-${cred1}`);
}

beforeEach(() => {
  invoke.mockClear();
});

test("delete asks for confirmation in an accessible dialog, and cancel keeps the item", async () => {
  await unlockAndOpenList();

  // No native confirm() may be used.
  const nativeConfirm = vi.spyOn(window, "confirm");
  await fireEvent.click(await screen.findByTestId(`delete-${cred1}`));

  const dialog = await screen.findByTestId("confirm-dialog");
  expect(dialog).toHaveAttribute("role", "alertdialog");
  expect(dialog).toHaveAttribute("aria-modal", "true");
  // The dialog states the consequence.
  expect(dialog.textContent).toContain("Deletable Fixture");
  expect(dialog.textContent).toContain("cannot be undone");
  expect(nativeConfirm).not.toHaveBeenCalled();

  // Cancel leaves the credential in place.
  await fireEvent.click(screen.getByTestId("confirm-cancel"));
  await waitFor(() => expect(screen.queryByTestId("confirm-dialog")).not.toBeInTheDocument());
  expect(invoke).not.toHaveBeenCalledWith("delete_credential", expect.anything());
  expect(await screen.findByTestId(`card-${cred1}`)).toBeInTheDocument();
  nativeConfirm.mockRestore();
});

test("delete confirmation is danger-styled and deletes on confirm", async () => {
  await unlockAndOpenList();
  await fireEvent.click(await screen.findByTestId(`delete-${cred1}`));

  const accept = await screen.findByTestId("confirm-accept");
  expect(accept).toHaveClass("confirm-danger");
  expect(accept.textContent).toContain("Delete");

  await fireEvent.click(accept);
  await waitFor(() =>
    expect(invoke).toHaveBeenCalledWith("delete_credential", { itemId: cred1 })
  );
});

test("Escape cancels the confirmation dialog without deleting", async () => {
  await unlockAndOpenList();
  await fireEvent.click(await screen.findByTestId(`delete-${cred1}`));
  await screen.findByTestId("confirm-dialog");

  await fireEvent.keyDown(window, { key: "Escape", code: "Escape" });
  await waitFor(() => expect(screen.queryByTestId("confirm-dialog")).not.toBeInTheDocument());
  expect(invoke).not.toHaveBeenCalledWith("delete_credential", expect.anything());
});

test("toasts announce transient feedback without stealing focus", async () => {
  await unlockAndOpenList();

  // The live region exists and is polite.
  const region = await screen.findByTestId("toast-region");
  expect(region).toHaveAttribute("aria-live", "polite");

  // Focus a control and copy a secret: the toast appears, focus is unchanged.
  const search = screen.getByTestId("search-input");
  search.focus();
  await fireEvent.click(await screen.findByTestId(`copy-item-${cred1}`));

  const toast = await screen.findByText(/Copied/);
  expect(toast).toBeInTheDocument();
  expect(document.activeElement).toBe(search);
  // The toast region is a status region for success messages.
  expect(screen.getByTestId("toast-region").textContent).toContain("Copied");
});
