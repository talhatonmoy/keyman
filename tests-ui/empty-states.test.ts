// Actionable empty states (ui-ux-quality): an empty vault offers the
// primary add action; a filter that matches nothing offers a way back.

import { render, screen, fireEvent } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { vi, test, expect, beforeEach } from "vitest";
import App from "../src/App.svelte";

const cred1 = "11111111-1111-4111-8111-111111111111";

const items = [
  {
    id: cred1,
    kind: "API Keys",
    title: "Only Fixture",
    account: "",
    baseUrl: null,
    models: [],
    keys: [],
    notes: "",
    tags: ["alpha"],
    updatedAt: "2026-12-01T10:00:00Z",
    isFavorite: false,
    viewCount: 0,
    copyCount: 0, hasTotp: false, totpAlgorithm: "SHA-1",
  },
];

let listResult: any[] = items;

const invoke = vi.fn(async (cmd: string) => {
  switch (cmd) {
    case "has_vault":
      return true;
    case "unlock":
      return undefined;
    case "list_public_details":
      return listResult;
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
  listResult = items;
});

test("an empty vault explains itself and offers the add action", async () => {
  listResult = [];
  await unlock();

  const empty = await screen.findByTestId("empty-vault");
  expect(empty).toBeVisible();
  expect(empty.textContent).toContain("Your vault is empty");
  expect(empty.textContent).toContain("Add your first credential");

  // The action opens the editor.
  await fireEvent.click(screen.getByTestId("empty-add-button"));
  expect(await screen.findByTestId("editor-sheet")).toBeInTheDocument();
});

test("a filter that matches nothing offers a clear-filters action", async () => {
  await unlock();
  await screen.findByTestId(`card-toggle-${cred1}`);

  const search = screen.getByTestId("search-input");
  await fireEvent.input(search, { target: { value: "zzz-no-such-credential" } });

  const empty = await screen.findByTestId("empty-filtered");
  expect(empty).toBeVisible();
  expect(empty.textContent).toContain("No credentials match");

  // Clearing the filters restores the list.
  await fireEvent.click(screen.getByTestId("empty-clear-filters"));
  expect(await screen.findByTestId(`card-toggle-${cred1}`)).toBeInTheDocument();
  expect(screen.queryByTestId("empty-filtered")).not.toBeInTheDocument();
});
