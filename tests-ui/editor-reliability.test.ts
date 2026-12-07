import { fireEvent, render, screen, waitFor } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { expect, test, vi } from "vitest";
import App from "../src/App.svelte";

let finishSave: ((outcome: { saved: true }) => void) | undefined;
let rejectRefresh = false;
const invoke = vi.fn(async (command: string) => {
  if (command === "has_vault") return true;
  if (command === "list_public_details") {
    if (rejectRefresh) throw new Error("Refresh unavailable");
    return [];
  }
  if (command === "get_settings") return { customCategories: ["API Keys"], themeMode: "Dark" };
  if (command === "save_credential_editor") return new Promise<{ saved: true }>((resolve) => { finishSave = resolve; });
  return undefined;
});
vi.mock("@tauri-apps/api/core", () => ({ invoke: (command: string, args?: unknown) => invoke(command, args) }));

test("editor prevents duplicate submissions and reports save/refresh results separately", async () => {
  render(App);
  const password = await screen.findByTestId("unlock-password");
  await fireEvent.input(password, { target: { value: "master-password-1" } });
  await fireEvent.submit(password.closest("form")!);
  await fireEvent.click(await screen.findByTestId("add-button"));
  await fireEvent.input(await screen.findByTestId("editor-title"), { target: { value: "Reliability fixture" } });
  // New API Key items need at least one key value (credential-editor: input validation).
  await fireEvent.input(screen.getByTestId("editor-key-secret-0"), { target: { value: "sk-reliability" } });
  const save = screen.getByTestId("editor-save");
  await fireEvent.click(save);
  expect(save).toBeDisabled();
  expect(save).toHaveAttribute("aria-busy", "true");
  await fireEvent.click(save);
  expect(invoke.mock.calls.filter(([command]) => command === "save_credential_editor")).toHaveLength(1);
  finishSave?.({ saved: true });
  await waitFor(() => expect(screen.queryByTestId("editor-sheet")).not.toBeInTheDocument());
  expect(await screen.findByText("Saved")).toBeInTheDocument();
});

test("a persisted save with a failed refresh says what actually happened", async () => {
  render(App);
  const password = await screen.findByTestId("unlock-password");
  await fireEvent.input(password, { target: { value: "master-password-1" } });
  await fireEvent.submit(password.closest("form")!);
  await screen.findByTestId("credential-list");
  rejectRefresh = true;
  await fireEvent.click(screen.getByTestId("add-button"));
  await fireEvent.input(await screen.findByTestId("editor-title"), { target: { value: "Persisted fixture" } });
  // New API Key items need at least one key value (credential-editor: input validation).
  await fireEvent.input(screen.getByTestId("editor-key-secret-0"), { target: { value: "sk-persisted" } });
  await fireEvent.click(screen.getByTestId("editor-save"));
  finishSave?.({ saved: true });
  expect(await screen.findByText(/Saved, but the list could not refresh/)).toBeInTheDocument();
  expect(screen.queryByTestId("editor-error")).not.toBeInTheDocument();
  rejectRefresh = false;
});
