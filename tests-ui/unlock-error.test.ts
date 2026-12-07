// Unlock failure UX (ui-ux-quality): the error appears next to the field
// with a recovery path, instead of a detached banner.

import { render, screen, fireEvent } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { vi, test, expect } from "vitest";
import App from "../src/App.svelte";

const invoke = vi.fn(async (cmd: string) => {
  if (cmd === "has_vault") return true;
  if (cmd === "unlock") throw new Error("bad password");
  return undefined;
});
vi.mock("@tauri-apps/api/core", () => ({ invoke: (cmd: string) => invoke(cmd) }));

test("a wrong master password shows an inline error with a recovery path", async () => {
  const { unmount } = render(App);
  const passwordInput = await screen.findByTestId("unlock-password");
  await fireEvent.input(passwordInput, { target: { value: "wrong" } });
  await fireEvent.submit(passwordInput.closest("form")!);

  const error = await screen.findByTestId("unlock-error");
  expect(error).toHaveAttribute("role", "alert");
  expect(error.textContent).toContain("did not open the vault");
  // Recovery path is offered.
  expect(error.textContent).toContain("recovery phrase");
  // The field is marked invalid and points at the error.
  expect(screen.getByTestId("unlock-password")).toHaveAttribute("aria-invalid", "true");
  unmount();
});
