import { fireEvent, render, screen, waitFor } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { expect, test, vi } from "vitest";
import App from "../src/App.svelte";
import CreateVaultView from "../src/features/vault/CreateVaultView.svelte";

test("create awaits the command and prevents duplicate submissions", async () => {
  let finish: (() => void) | undefined;
  const oncreate = vi.fn(() => new Promise<void>((resolve) => { finish = resolve; }));
  render(CreateVaultView, { oncreate });
  await fireEvent.input(screen.getByTestId("create-password"), { target: { value: "master-password-1" } });
  await fireEvent.input(screen.getByTestId("create-confirm"), { target: { value: "master-password-1" } });
  const submit = screen.getByTestId("create-submit");
  await fireEvent.click(submit);
  expect(submit).toBeDisabled();
  expect(submit).toHaveAttribute("aria-busy", "true");
  await fireEvent.click(submit);
  expect(oncreate).toHaveBeenCalledTimes(1);
  finish?.();
  await waitFor(() => expect(submit).not.toBeDisabled());
});

const invoke = vi.fn(async (command: string) => {
  if (command === "has_vault") return true;
  if (command === "list_public_details") return [];
  if (command === "get_settings") return { customCategories: [], themeMode: "Dark" };
  if (command === "unlock" || command === "unlock_with_recovery") return undefined;
  return undefined;
});
vi.mock("@tauri-apps/api/core", () => ({ invoke: (command: string, args?: unknown) => invoke(command, args) }));

test("unlock and recovery both reach the main workspace and reset their forms after lock", async () => {
  const { unmount } = render(App);
  const password = await screen.findByTestId("unlock-password");
  await fireEvent.input(password, { target: { value: "master-password-1" } });
  await fireEvent.submit(password.closest("form")!);
  expect(await screen.findByTestId("credential-list")).toBeInTheDocument();
  await fireEvent.click(screen.getByTestId("lock-button"));
  await screen.findByTestId("unlock-password");
  expect(screen.queryByRole("alert")).not.toBeInTheDocument();
  await fireEvent.click(screen.getByTestId("unlock-recovery-switch"));
  for (let index = 0; index < 12; index += 1) {
    await fireEvent.input(screen.getByTestId(`recovery-word-${index}`), { target: { value: `word${index + 1}` } });
  }
  await fireEvent.submit(screen.getByTestId("recovery-submit").closest("form")!);
  await waitFor(() => expect(invoke).toHaveBeenCalledWith("unlock_with_recovery", expect.anything()));
  expect(await screen.findByTestId("credential-list")).toBeInTheDocument();
  unmount();
});
