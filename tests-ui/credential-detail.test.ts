import { fireEvent, render, screen, waitFor } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { beforeEach, expect, test, vi } from "vitest";
import App from "../src/App.svelte";

const first = {
  id: "credential-one", kind: "API Keys", title: "Production API", account: "ops@example.com",
  baseUrl: "https://example.com/v1", models: ["model-one"], keys: [{ id: "key-one", reference: "Primary", label: "Key 1" }],
  notes: "Operational notes", tags: ["production"], updatedAt: "2026-12-01T00:00:00Z",
  isFavorite: false, viewCount: 0, copyCount: 0, hasTotp: false, totpAlgorithm: "SHA-1",
};
const second = {
  id: "credential-two", kind: "Passwords", title: "Personal Login", account: "me@example.com",
  baseUrl: null, models: [], keys: [], notes: "", tags: [], updatedAt: "2026-12-02T00:00:00Z",
  isFavorite: false, viewCount: 0, copyCount: 0, hasTotp: false, totpAlgorithm: "SHA-1",
};
let items = [first, second];
let resolveModel: (() => void) | undefined;
const invoke = vi.fn(async (command: string) => {
  if (command === "has_vault") return true;
  if (command === "list_public_details") return items;
  if (command === "get_settings") return { customCategories: ["API Keys", "Passwords"], themeMode: "Dark" };
  if (command === "delete_credential") { items = items.slice(1); return undefined; }
  if (command === "save_credential_editor") return { saved: true };
  if (command === "test_model") return new Promise<void>((resolve) => { resolveModel = resolve; });
  return undefined;
});
vi.mock("@tauri-apps/api/core", () => ({ invoke: (command: string, args?: unknown) => invoke(command, args) }));

async function openVault() {
  const { unmount } = render(App);
  const password = await screen.findByTestId("unlock-password");
  await fireEvent.input(password, { target: { value: "master-password-1" } });
  await fireEvent.submit(password.closest("form")!);
  await screen.findByTestId(`card-toggle-${first.id}`);
  return unmount;
}

beforeEach(() => {
  items = [first, second];
  invoke.mockClear();
  resolveModel = undefined;
  window.innerWidth = 1100;
});

test("wide selection, filtered selection recovery, and favorite updates share one identity", async () => {
  const unmount = await openVault();
  await fireEvent.click(screen.getByTestId(`card-toggle-${first.id}`));
  expect(await screen.findByRole("heading", { name: "Production API" })).toBeInTheDocument();
  await fireEvent.click(screen.getByTestId(`favorite-${first.id}`));
  // Favorite toggles route through the dedicated command (no editor round-trip).
  await waitFor(() => expect(invoke).toHaveBeenCalledWith("toggle_favorite", expect.objectContaining({
    itemId: first.id,
  })));
  await fireEvent.input(screen.getByTestId("search-input"), { target: { value: "Personal" } });
  expect(await screen.findByText("This credential is filtered out")).toBeInTheDocument();
  expect(screen.queryByTestId(`details-${first.id}`)).not.toBeInTheDocument();
  unmount();
});

test("narrow detail Back restores focus to the selected summary", async () => {
  window.innerWidth = 700;
  const unmount = await openVault();
  await fireEvent.click(screen.getByTestId(`card-toggle-${first.id}`));
  const back = await screen.findByTestId("detail-back");
  expect(back).toHaveFocus();
  expect(document.querySelector(".credential-master-detail")).toHaveClass("detail-open", "narrow");
  await fireEvent.click(back);
  expect(screen.getByTestId(`card-toggle-${first.id}`)).toHaveFocus();
  expect(document.querySelector(".credential-master-detail")).not.toHaveClass("detail-open");
  unmount();
});

test("deleting the selected item clears detail state once", async () => {
  const unmount = await openVault();
  await fireEvent.click(screen.getByTestId(`card-toggle-${first.id}`));
  await fireEvent.click(await screen.findByTestId(`delete-${first.id}`));
  await fireEvent.click(await screen.findByTestId("confirm-accept"));
  await waitFor(() => expect(invoke).toHaveBeenCalledWith("delete_credential", { itemId: first.id }));
  await screen.findByText("Select a credential");
  expect(screen.queryByTestId(`details-${first.id}`)).not.toBeInTheDocument();
  expect(invoke.mock.calls.filter(([command]) => command === "delete_credential")).toHaveLength(1);
  unmount();
});

test("late model results never overwrite the newly selected credential", async () => {
  const unmount = await openVault();
  await fireEvent.click(screen.getByTestId(`card-toggle-${first.id}`));
  await fireEvent.click(await screen.findByTestId("test-model-one"));
  await fireEvent.click(screen.getByTestId(`card-toggle-${second.id}`));
  expect(await screen.findByRole("heading", { name: "Personal Login" })).toBeInTheDocument();
  expect(screen.queryByText("Works")).not.toBeInTheDocument();
  resolveModel?.();
  await fireEvent.click(screen.getByTestId(`card-toggle-${first.id}`));
  expect((await screen.findAllByText("Works")).length).toBeGreaterThan(0);
  expect(screen.getByRole("heading", { name: "Production API" })).toBeInTheDocument();
  unmount();
});
