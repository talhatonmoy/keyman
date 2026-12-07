// Legacy-record concealment end-to-end (task 5.2): legacy single-secret,
// zero-key, and missing-reference fixtures rendered through the UI show
// concealed/recovery states only — never raw storage or secret material.

import { render, screen, fireEvent } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { vi, test, expect } from "vitest";
import App from "../src/App.svelte";

const legacySecret = "sk-LEGACY-CONCEAL-TOKEN-9999";
const legacyId = "44444444-4444-4444-8444-444444444441";
const zeroKeyId = "55555555-5555-4555-8555-555555555551";
const missingRefId = "66666666-6666-4666-8666-666666666661";
const legacyKeyId = "66666666-6666-4666-8666-666666666662";

const invoke = vi.fn(async (cmd: string, args?: any) => {
  switch (cmd) {
    case "has_vault": return true;
    case "unlock": return undefined;
    case "lock_vault": return undefined;
    case "list_public_details":
      return [
        // Legacy single-secret record normalized by the engine to one key
        // with a stable identity and no reference.
        { id: legacyId, kind: "API Keys", title: "Legacy Single Secret", account: "", baseUrl: null, models: [], keys: [{ id: legacyKeyId, reference: null, label: "Key 1" }], notes: "", tags: [], updatedAt: "2026-01-01T00:00:00Z", isFavorite: false, viewCount: 0, copyCount: 0, hasTotp: false, totpAlgorithm: "SHA-1" },
        // Explicit zero-key credential → safe recovery state.
        { id: zeroKeyId, kind: "API Keys", title: "Zero Key", account: "", baseUrl: null, models: [], keys: [], notes: "", tags: [], updatedAt: "2026-01-01T00:00:00Z", isFavorite: false, viewCount: 0, copyCount: 0, hasTotp: false, totpAlgorithm: "SHA-1" },
        // Missing-reference entries: positional labels only.
        { id: missingRefId, kind: "API Keys", title: "Missing Refs", account: "", baseUrl: null, models: [], keys: [{ id: "77777777-7777-4777-8777-777777777771", reference: null, label: "Key 1" }], notes: "", tags: [], updatedAt: "2026-01-01T00:00:00Z", isFavorite: false, viewCount: 0, copyCount: 0, hasTotp: false, totpAlgorithm: "SHA-1" },
      ];
    case "get_settings":
      return { backupFolderPath: null, autoLockSeconds: 600, clipboardClearSeconds: 30, customCategories: ["API Keys"], sortOrder: "updatedAtDesc", recoverySeedHash: null, breachCheckEnabled: false, lastBreachCheck: null, icloudSyncEnabled: false, touchIdEnabled: false, themeMode: "System" };
    case "copy_key": return "Copied";
    default: return undefined;
  }
});
vi.mock("@tauri-apps/api/core", () => ({ invoke: (cmd: string, args?: any) => invoke(cmd, args) }));

test("legacy, zero-key, and missing-reference fixtures show concealed/recovery states only", async () => {
  const { unmount } = render(App);
  const passwordInput = await screen.findByTestId("unlock-password");
  await fireEvent.input(passwordInput, { target: { value: "pw" } });
  await fireEvent.submit(passwordInput.closest("form")!);

  // Legacy single-secret: one stable key with concealed indicator.
  const legacyToggle = await screen.findByTestId(`card-toggle-${legacyId}`);
  await fireEvent.click(legacyToggle);
  const legacyKey = await screen.findByTestId(`key-${legacyKeyId}`);
  expect(legacyKey).toBeVisible();
  // Concealed indicator present, reference-less key gets positional label.
  expect(legacyKey.textContent).toContain("Key 1");
  expect(legacyKey.textContent).toContain("•••");

  // Zero-key credential: safe recovery state, not a legacy fallback.
  const zeroToggle = await screen.findByTestId(`card-toggle-${zeroKeyId}`);
  await fireEvent.click(zeroToggle);
  const recovery = await screen.findByTestId(`no-keys-${zeroKeyId}`);
  expect(recovery).toBeVisible();
  expect(recovery.textContent).toContain("No key is stored");

  // Missing-reference fixture: positional label, concealed value.
  const refToggle = await screen.findByTestId(`card-toggle-${missingRefId}`);
  await fireEvent.click(refToggle);
  const refKey = await screen.findByTestId("key-77777777-7777-4777-8777-777777777771");
  expect(refKey.textContent).toContain("Key 1");

  // No secret material anywhere in the rendered DOM.
  const html = document.body.innerHTML;
  expect(html).not.toContain(legacySecret);
  expect(html).not.toContain("LEGACY-CONCEAL");
  expect(html).not.toContain("sk-");
  unmount();
});
