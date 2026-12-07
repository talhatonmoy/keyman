import { fireEvent, render, screen } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { expect, test, vi } from "vitest";
import App from "../src/App.svelte";

let notifyLock: (() => void) | undefined;
const unlisten = vi.fn();
vi.mock("@tauri-apps/api/event", () => ({
  listen: vi.fn(async (_event: string, callback: () => void) => {
    notifyLock = callback;
    return unlisten;
  }),
}));

const invoke = vi.fn(async (command: string) => {
  if (command === "has_vault" || command === "unlock") return true;
  if (command === "list_public_details") return [{
    id: "one", kind: "API Keys", title: "Public API", account: "", baseUrl: null,
    models: [], keys: [], notes: "", tags: [], updatedAt: "", isFavorite: false,
    viewCount: 0, copyCount: 0, hasTotp: false, totpAlgorithm: "SHA-1",
  }];
  if (command === "get_settings") return { customCategories: ["API Keys"], themeMode: "Dark" };
  return undefined;
});
vi.mock("@tauri-apps/api/core", () => ({ invoke: (command: string, args?: unknown) => invoke(command, args) }));

test("a native tray lock clears the unlocked projection and restores unlock", async () => {
  const { unmount } = render(App);
  const password = await screen.findByTestId("unlock-password");
  await fireEvent.input(password, { target: { value: "master-password-1" } });
  await fireEvent.submit(password.closest("form")!);
  expect(await screen.findByTestId("credential-list")).toBeInTheDocument();
  notifyLock?.();
  expect(await screen.findByTestId("unlock-password")).toBeInTheDocument();
  expect(screen.queryByText("Public API")).not.toBeInTheDocument();
  expect(screen.queryByTestId("credential-list")).not.toBeInTheDocument();
  unmount();
  expect(unlisten).toHaveBeenCalled();
});
