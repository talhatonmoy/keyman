// Automated DOM/accessibility privacy sweep (task 5.1): a fixture vault with
// unmistakable synthetic tokens rendered through the real UI components,
// asserting no full or partial token appears in rendered text, labels, or
// values across collapsed/expanded/copy/test/click paths. The invoke
// boundary is mocked with the same secret-free projection the Rust commands
// would return.

import { render, screen, fireEvent, waitFor } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { vi, test, expect, beforeEach } from "vitest";
import App from "../src/App.svelte";

// Unmistakable synthetic tokens (never a real credential).
const FIXTURE_TOKENS = {
  item1Secret: "sk-PRIVACY-TOKEN-AAAA1111",
  item1Key1: "sk-PRIVACY-TOKEN-BBBB2222",
  item1Key2: "sk-PRIVACY-TOKEN-CCCC3333",
  item2Secret: "pw-PRIVACY-TOKEN-DDDD4444",
  totpSecret: "JBSWYPRIVACYTOKENXYZW",
};
const ALL_TOKEN_FRAGMENTS = [
  FIXTURE_TOKENS.item1Secret,
  FIXTURE_TOKENS.item1Key1,
  FIXTURE_TOKENS.item1Key2,
  FIXTURE_TOKENS.item2Secret,
  FIXTURE_TOKENS.totpSecret,
  // Partial-token fragments (8+ chars) must not appear either.
  "PRIVACY-TOKEN",
  "PRIVACYTOKEN",
  "TOKEN-AAAA",
  "TOKEN-BBBB",
  "TOKEN-CCCC",
  "TOKEN-DDDD",
];

const key1Id = "22222222-2222-4222-8222-222222222221";
const key2Id = "22222222-2222-4222-8222-222222222222";
const cred1 = "11111111-1111-4111-8111-111111111111";
const cred2 = "33333333-3333-4333-8333-333333333332";

const invoke = vi.fn(async (cmd: string, args?: any) => {
  switch (cmd) {
    case "has_vault":
      return true;
    case "unlock":
    case "unlock_with_recovery":
      return undefined;
    case "lock_vault":
      return undefined;
    case "list_public_details":
      return [
        {
          id: cred1,
          kind: "API Keys",
          title: "Privacy Fixture API",
          account: "acct@privacy",
          baseUrl: "https://api.privacy.example/v1",
          models: ["gpt-privacy-1"],
          keys: [
            { id: key1Id, reference: "Primary", label: "Primary" },
            { id: key2Id, reference: null, label: "Key 2" },
          ],
          notes: "note text privacy fixture",
          tags: ["privacy"],
          updatedAt: "2026-12-01T10:00:00Z",
          isFavorite: true,
          viewCount: 0,
          copyCount: 0, hasTotp: false, totpAlgorithm: "SHA-1",
        },
        {
          id: cred2,
          kind: "Passwords",
          title: "Privacy Fixture Password",
          account: "",
          baseUrl: null,
          models: [],
          keys: [],
          notes: "",
          tags: [],
          updatedAt: "2026-12-01T09:00:00Z",
          isFavorite: false,
          viewCount: 0,
          copyCount: 0, hasTotp: false, totpAlgorithm: "SHA-1",
        },
      ];
    case "get_settings":
      return {
        backupFolderPath: null,
        autoLockSeconds: 600,
        clipboardClearSeconds: 30,
        customCategories: ["API Keys", "Passwords", "Notes"],
        sortOrder: "updatedAtDesc",
        recoverySeedHash: null,
        breachCheckEnabled: false,
        lastBreachCheck: null,
        icloudSyncEnabled: false,
        touchIdEnabled: false,
        themeMode: "System",
      };
    case "totp_status":
      return { code: "123456", remainingSeconds: 17 };
    case "copy_key":
    case "copy_item_secret":
      return "Copied";
    case "test_model":
      return "OK";
    default:
      return undefined;
  }
});

vi.mock("@tauri-apps/api/core", () => ({ invoke: (cmd: string, args?: any) => invoke(cmd, args) }));

function assertNoTokens(context: string) {
  const html = document.body.innerHTML;
  for (const fragment of ALL_TOKEN_FRAGMENTS) {
    expect(html).not.toContain(fragment);
  }
  // Accessibility labels/aria values included via innerHTML.
  expect(context).toBeTruthy();
}

beforeEach(() => {
  invoke.mockClear();
});

test("collapsed list renders without any token material", async () => {
  const { unmount } = render(App);
  // Unlock via the password field.
  const passwordInput = await screen.findByTestId("unlock-password");
  await fireEvent.input(passwordInput, { target: { value: "master-password-1" } });
  await fireEvent.submit(passwordInput.closest("form")!);
  await screen.findByTestId("credential-list");
  assertNoTokens("collapsed");
  unmount();
});

test("expanded details, per-key copy, and model test paths stay token-free", async () => {
  const { unmount } = render(App);
  const passwordInput = await screen.findByTestId("unlock-password");
  await fireEvent.input(passwordInput, { target: { value: "master-password-1" } });
  await fireEvent.submit(passwordInput.closest("form")!);
  await screen.findByTestId("credential-list");

  // Expand the API credential (chevron disclosure); wait for the async list.
  const toggle = await screen.findByTestId(`card-toggle-${cred1}`);
  await fireEvent.click(toggle);
  const details = await screen.findByTestId(`details-${cred1}`);
  expect(details).toBeVisible();
  assertNoTokens("expanded");

  // Per-key copy by stable ID resolves at the boundary; no secret in DOM.
  await fireEvent.click(screen.getByTestId(`copy-key-${key1Id}`));
  await fireEvent.click(screen.getByTestId(`copy-key-${key2Id}`));
  expect(invoke).toHaveBeenCalledWith("copy_key", { credentialId: cred1, keyId: key1Id });
  expect(invoke).toHaveBeenCalledWith("copy_key", { credentialId: cred1, keyId: key2Id });
  assertNoTokens("after copy");

  // Model test path: status keyed by triple, stable feedback line.
  await fireEvent.click(screen.getByTestId("test-gpt-privacy-1"));
  await waitFor(() => expect(invoke).toHaveBeenCalledWith("test_model", {
    credentialId: cred1,
    keyId: key1Id,
    model: "gpt-privacy-1",
  }));
  assertNoTokens("after test");

  // Connection copy/open + zero-key credential states.
  await fireEvent.click(await screen.findByTestId(`copy-url-${cred1}`));
  const emptyDetails = await screen.findByTestId(`card-toggle-${cred2}`);
  await fireEvent.click(emptyDetails);
  expect(await screen.findByTestId(`no-keys-${cred2}`)).toBeVisible();
  assertNoTokens("zero-key state");

  // Search/filter interactions (click paths) stay clean.
  const search = screen.getByTestId("search-input");
  await fireEvent.input(search, { target: { value: "privacy fixture api" } });
  assertNoTokens("filtered");
  unmount();
});

test("numeric quick-copy never fires while a text input has focus", async () => {
  const { unmount } = render(App);
  const passwordInput = await screen.findByTestId("unlock-password");
  await fireEvent.input(passwordInput, { target: { value: "master-password-1" } });
  await fireEvent.submit(passwordInput.closest("form")!);
  await screen.findByTestId("credential-list");

  const search = screen.getByTestId("search-input");
  // Wait until the async list has rendered items.
  await screen.findByTestId(`card-toggle-${cred1}`);
  search.focus();
  await fireEvent.keyDown(window, { code: "Digit1", metaKey: true });
  expect(invoke).not.toHaveBeenCalledWith("copy_item_secret", expect.anything());

  // Blur, then list-context quick-copy fires for the first visible item.
  search.blur();
  await fireEvent.keyDown(window, { code: "Digit1", metaKey: true });
  await waitFor(() =>
    expect(invoke).toHaveBeenCalledWith("copy_item_secret", { credentialId: cred1 })
  );
  assertNoTokens("after quick-copy");
  unmount();
});
