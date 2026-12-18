import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { expect, test, vi } from "vitest";
import * as api from "../src/lib/api";

const invoke = vi.fn(async () => "Copied");
vi.mock("@tauri-apps/api/core", () => ({
  invoke: (command: string, args?: unknown) => invoke(command, args),
}));

const registeredCommandNames = [
  "has_vault",
  "create_vault",
  "unlock",
  "unlock_with_recovery",
  "lock_vault",
  "break_stale_lock",
  "list_public_details",
  "delete_credential",
  "get_settings",
  "update_settings",
  "change_master_password",
  "setup_recovery_phrase",
  "save_credential_editor",
  "build_identifier",
  "copy_item_secret",
  "copy_key",
  "test_model",
  "copy_plain_text",
  "clipboard_available",
  "remember_master_password",
  "forget_master_password",
  "unlock_remembered",
  "autostart_enable",
  "autostart_disable",
  "autostart_is_enabled",
  "set_global_shortcut",
  "get_default_shortcut",
  "get_global_shortcut_status",
  "restore_default_global_shortcut",
  "quit_app",
  "totp_status",
  "open_base_url",
  "export_backup",
  "import_backup",
];

test("primary copy uses the native clipboard-safe command", async () => {
  await expect(api.copyItemSecret("credential-1")).resolves.toBe("Copied");
  expect(invoke).toHaveBeenCalledWith("copy_item_secret", { credentialId: "credential-1" });
  expect("resolveItemSecret" in api).toBe(false);
  expect(api.copyItemSecret.toString()).not.toContain("resolve_item_secret");
});

test("secret-bearing raw upsert commands stay removed from the IPC surface", () => {
  expect("upsertCredential" in api).toBe(false);
  expect("upsertApiKeys" in api).toBe(false);
  const native = readFileSync(resolve(process.cwd(), "src-tauri/src/main.rs"), "utf8");
  expect(native).not.toContain("fn upsert_credential");
  expect(native).not.toContain("fn upsert_api_keys");
  for (const command of ["upsert_credential", "upsert_api_keys"]) {
    expect(native).not.toContain(command);
  }
});

test("frontend command inventory remains registered by the Tauri handler", () => {
  const native = readFileSync(resolve(process.cwd(), "src-tauri/src/main.rs"), "utf8");
  const handlerList = native.slice(native.indexOf("tauri::generate_handler!"));
  for (const command of registeredCommandNames) {
    expect(handlerList, `missing native command: ${command}`).toContain(command);
  }
});
