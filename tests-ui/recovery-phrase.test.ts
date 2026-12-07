// Recovery phrase display (ui-ux-quality): the words are numbered, the
// acknowledgement gate still applies, and a copy affordance offers the
// phrase without echoing it back into the DOM.

import { render, screen, fireEvent, waitFor } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { vi, test, expect } from "vitest";
import App from "../src/App.svelte";

const WORDS = [
  "alpha", "bravo", "charlie", "delta", "echo", "foxtrot",
  "golf", "hotel", "india", "juliet", "kilo", "lima",
];

const invoke = vi.fn(async (cmd: string, args?: any) => {
  switch (cmd) {
    case "has_vault":
      return false;
    case "create_vault":
      return undefined;
    case "setup_recovery_phrase":
      return WORDS;
    case "list_public_details":
      return [];
    case "copy_plain_text":
      return undefined;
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
vi.mock("@tauri-apps/api/core", () => ({ invoke: (cmd: string, args?: any) => invoke(cmd, args) }));

test("the phrase is numbered, gated behind acknowledgement, and copyable", async () => {
  render(App);

  // Create the vault to reach the one-time phrase display.
  const password = await screen.findByTestId("create-password");
  await fireEvent.input(password, { target: { value: "master-password-1" } });
  await fireEvent.input(screen.getByTestId("create-confirm"), {
    target: { value: "master-password-1" },
  });
  await fireEvent.click(screen.getByTestId("create-submit"));

  const phrase = await screen.findByTestId("recovery-phrase");
  const items = phrase.querySelectorAll("li");
  expect(items).toHaveLength(12);
  // Words are numbered for accurate transcription.
  expect(items[0].textContent).toContain("1");
  expect(items[0].textContent).toContain("alpha");
  expect(items[11].textContent).toContain("12");
  expect(items[11].textContent).toContain("lima");

  // The continue button is gated behind the acknowledgement checkbox.
  const continueButton = screen.getByTestId("recovery-continue");
  expect(continueButton).toBeDisabled();
  await fireEvent.click(screen.getByTestId("recovery-ack"));
  expect(continueButton).not.toBeDisabled();

  // The copy affordance sends the phrase to the clipboard and confirms
  // without echoing it back into the UI.
  await fireEvent.click(screen.getByTestId("recovery-copy"));
  await waitFor(() =>
    expect(invoke).toHaveBeenCalledWith("copy_plain_text", { text: WORDS.join(" ") })
  );
  const region = screen.getByTestId("toast-region");
  expect(region.textContent).toContain("copied to the clipboard");
  // The confirmation never repeats the phrase itself.
  expect(region.textContent).not.toContain("alpha");
});
