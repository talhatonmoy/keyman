// First-run setup validation UX (ui-ux-quality): the create-vault form
// validates on blur, shows errors below the field, exposes password
// show/hide toggles, and focuses the first invalid field on submit.

import { render, screen, fireEvent } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { vi, test, expect } from "vitest";
import App from "../src/App.svelte";

const invoke = vi.fn(async (cmd: string) => {
  if (cmd === "has_vault") return false;
  return undefined;
});
vi.mock("@tauri-apps/api/core", () => ({ invoke: (cmd: string) => invoke(cmd) }));

test("a short password shows an inline error after blur", async () => {
  render(App);
  const password = await screen.findByTestId("create-password");

  await fireEvent.input(password, { target: { value: "short" } });
  // No error while the user is still typing.
  expect(screen.queryByTestId("create-too-short")).not.toBeInTheDocument();

  await fireEvent.blur(password);
  const error = await screen.findByTestId("create-too-short");
  expect(error).toHaveAttribute("role", "alert");
  expect(error.textContent).toContain("at least 8 characters");
  expect(password).toHaveAttribute("aria-invalid", "true");
});

test("mismatched confirmation shows an inline error", async () => {
  render(App);
  const password = await screen.findByTestId("create-password");
  const confirm = screen.getByTestId("create-confirm");

  await fireEvent.input(password, { target: { value: "master-password-1" } });
  await fireEvent.input(confirm, { target: { value: "master-password-2" } });
  await fireEvent.blur(confirm);

  const error = await screen.findByTestId("create-mismatch");
  expect(error.textContent).toContain("Passwords do not match");
  expect(confirm).toHaveAttribute("aria-invalid", "true");
});

test("submitting an invalid form focuses the first invalid field", async () => {
  render(App);
  const password = await screen.findByTestId("create-password");
  const confirm = screen.getByTestId("create-confirm");

  await fireEvent.input(password, { target: { value: "master-password-1" } });
  await fireEvent.input(confirm, { target: { value: "different" } });
  await fireEvent.click(screen.getByTestId("create-submit"));

  // The confirm field is the first invalid one.
  expect(document.activeElement).toBe(confirm);
  expect(screen.getByTestId("create-mismatch")).toBeInTheDocument();
});

test("password fields expose show/hide toggles", async () => {
  render(App);
  const password = await screen.findByTestId("create-password");
  expect(password).toHaveAttribute("type", "password");

  const toggle = screen.getByTestId("create-toggle-password");
  expect(toggle).toHaveAttribute("aria-label", "Show master password");
  await fireEvent.click(toggle);
  expect(screen.getByTestId("create-password")).toHaveAttribute("type", "text");
});
