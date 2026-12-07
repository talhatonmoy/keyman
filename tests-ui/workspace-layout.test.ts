// Workspace shell layout (workspace-layout): the sidebar renders collapsed
// by default, the user's toggle choice persists across launches, collapsed
// items keep accessible names, and the header consolidates search/sort/
// filters into one compact region above the list.

import { render, screen, fireEvent, waitFor, cleanup } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { vi, test, expect, beforeEach } from "vitest";
import App from "../src/App.svelte";

const cred1 = "22222222-2222-4222-8222-222222222222";

const invoke = vi.fn(async (cmd: string) => {
  switch (cmd) {
    case "has_vault":
      return true;
    case "unlock":
      return undefined;
    case "list_public_details":
      return [
        {
          id: cred1,
          kind: "API Keys",
          title: "Layout Fixture",
          account: "",
          baseUrl: null,
          models: [],
          keys: [],
          notes: "",
          tags: [],
          updatedAt: "2026-12-01T10:00:00Z",
          isFavorite: false,
          viewCount: 0,
          copyCount: 0,
          hasTotp: false,
          totpAlgorithm: "SHA-1",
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

function shell() {
  return document.querySelector<HTMLElement>(".workspace-shell");
}

beforeEach(() => {
  invoke.mockClear();
  localStorage.clear();
});

test("the sidebar starts collapsed by default", async () => {
  await unlock();

  expect(shell()!.classList.contains("sidebar-collapsed")).toBe(true);
  expect(screen.getByTestId("sidebar-toggle")).toHaveAttribute("aria-expanded", "false");
});

test("toggle expands the sidebar and the choice survives relaunch", async () => {
  await unlock();

  const toggle = screen.getByTestId("sidebar-toggle");
  await fireEvent.click(toggle);
  expect(shell()!.classList.contains("sidebar-collapsed")).toBe(false);
  expect(toggle).toHaveAttribute("aria-expanded", "true");
  expect(localStorage.getItem("keyman.sidebarCollapsed")).toBe("0");

  // Simulate a relaunch with the persisted choice.
  await cleanup();
  await unlock();

  expect(shell()!.classList.contains("sidebar-collapsed")).toBe(false);
  expect(screen.getByTestId("sidebar-toggle")).toHaveAttribute("aria-expanded", "true");

  // Collapse again: the stored preference flips back.
  await fireEvent.click(screen.getByTestId("sidebar-toggle"));
  await waitFor(() =>
    expect(localStorage.getItem("keyman.sidebarCollapsed")).toBe("1")
  );
});

test("collapsed icon-only items expose accessible names", async () => {
  await unlock(); // renders collapsed by default

  const credentials = screen.getByRole("button", { name: "Credentials" });
  expect(credentials).toHaveAttribute("aria-label", "Credentials");
  expect(screen.getByRole("button", { name: "Settings" })).toHaveAttribute("aria-label", "Settings");
  expect(screen.getByRole("button", { name: "Lock vault" })).toHaveAttribute("aria-label", "Lock vault");
  expect(screen.getByRole("button", { name: "Expand sidebar" })).toHaveAttribute("aria-controls", "workspace-sidebar");
});

test("the header keeps search, sort, and filters in one compact region", async () => {
  await unlock();

  const header = document.querySelector<HTMLElement>(".workspace-header");
  expect(header).toBeTruthy();
  // Title row with the primary action.
  expect(header!.querySelector("h1")?.textContent).toBe("Credentials");
  expect(header!.querySelector(".header-title-row")).toContainElement(screen.getByTestId("add-button"));
  // Search, sort, and filters share the header (no separate stacked bars).
  expect(header!.contains(screen.getByTestId("search-input"))).toBe(true);
  expect(header!.contains(screen.getByTestId("sort-select"))).toBe(true);
  expect(header!.contains(screen.getByTestId("filter-all"))).toBe(true);
});
