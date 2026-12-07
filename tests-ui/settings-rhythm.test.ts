// Settings visual rhythm (settings-visual-rhythm): the helper-text floor is
// 12px, control groups render as cards on the shared scale, and each section
// emphasizes exactly one action per operation type.

import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { render, screen, fireEvent, cleanup } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { afterEach, expect, test, vi } from "vitest";
import SettingsView from "../src/features/settings/SettingsView.svelte";
import { baseVaultSettings } from "./settings-fixtures";

const css = readFileSync(resolve(process.cwd(), "src/app.css"), "utf8");

function cssRule(exactSelector: string): string {
  const match = css.match(new RegExp(`^${exactSelector}\\s*\\{[^}]*\\}`, "m"));
  if (!match) throw new Error(`CSS rule not found: ${exactSelector}`);
  return match[0];
}

const invoke = vi.fn(async (cmd: string, args?: any) => {
  switch (cmd) {
    case "get_settings":
      return structuredClone(baseVaultSettings);
    case "update_settings":
      return undefined;
    case "autostart_is_enabled":
      return false;
    case "get_global_shortcut_status":
      return { preferred: "Ctrl+Shift+K", active: "Ctrl+Shift+K", registrationError: null };
    default:
      return undefined;
  }
});
vi.mock("@tauri-apps/api/core", () => ({ invoke: (cmd: string, args?: any) => invoke(cmd, args) }));

const SECTION_TITLES: Record<string, string> = {
  shortcut: "Shortcut & Behavior",
  security: "Security",
  categories: "Categories",
  backups: "Backups",
  recovery: "Recovery",
};

async function openSection(id: string) {
  if (!screen.queryByTestId("settings-sheet")) {
    render(SettingsView, { onclose: vi.fn() });
    await screen.findByTestId("settings-section-appearance");
  }
  await fireEvent.click(screen.getByTestId(`settings-section-${id}`));
  await screen.findByRole("heading", { name: SECTION_TITLES[id], level: 3 });
}

afterEach(() => cleanup());

test("helper text renders at the 12px readability floor", () => {
  const hint = cssRule("\\.hint");
  expect(hint).toContain("font-size: 12px");
  expect(hint).toContain("line-height: 1.5");
});

test("control groups render as cards on the shared spacing scale", () => {
  const group = cssRule("\\.settings-control-group");
  expect(group).toContain("background: var(--km-surface-raised)");
  expect(group).toContain("border: 1px solid var(--km-border-subtle)");
  expect(group).toContain("border-radius: var(--km-radius-md)");
  expect(group).toContain("padding: var(--km-space-3)");
  expect(group).toContain("gap: var(--km-space-2)");
  // Sensitive groups share the card geometry with a danger tint.
  const sensitive = cssRule("\\.settings-sensitive-control");
  expect(sensitive).toContain("color-mix(in srgb, var(--km-danger)");
});

test("each section emphasizes one action per operation type", async () => {
  const variant = (testId: string) =>
    screen.getByTestId(testId).getAttribute("data-variant");

  await openSection("shortcut");
  expect(variant("settings-record-shortcut")).toBe("primary");
  expect(variant("settings-restore-shortcut")).toBe("ghost");

  await openSection("security");
  expect(variant("settings-change-password")).toBe("primary");

  await openSection("categories");
  expect(variant("settings-save-categories")).toBe("primary");

  await openSection("backups");
  expect(variant("settings-save-backup-folder")).toBe("primary");
  expect(variant("settings-export")).toBe("primary");
  expect(variant("settings-import")).toBe("danger");

  await openSection("recovery");
  expect(variant("settings-generate-phrase")).toBe("danger");

  // Quit stays the only footer danger, visually separated from section actions.
  expect(variant("settings-quit")).toBe("danger");
});
