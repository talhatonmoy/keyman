// Typed invoke wrappers for the Tauri command boundary (task 3.1).
// All IPC payloads are the secret-free projection types; secrets resolve
// only inside commands (e.g. copy_item_secret feeds the clipboard).

import { invoke } from "@tauri-apps/api/core";
import { open as dialogOpen, save as dialogSave } from "@tauri-apps/plugin-dialog";

export interface PublicApiKeyEntry {
  id: string;
  reference: string | null;
  label: string;
}

export interface CredentialPublicDetails {
  id: string;
  kind: string;
  title: string;
  account: string;
  baseUrl: string | null;
  models: string[];
  keys: PublicApiKeyEntry[];
  notes: string;
  tags: string[];
  updatedAt: string;
  isFavorite: boolean;
  viewCount: number;
  copyCount: number;
  hasTotp: boolean;
  totpAlgorithm: string;
}

export interface VaultSettings {
  backupFolderPath: string | null;
  autoLockSeconds: number;
  clipboardClearSeconds: number;
  customCategories: string[];
  sortOrder: string;
  recoverySeedHash: number[] | null;
  breachCheckEnabled: boolean;
  lastBreachCheck: string | null;
  icloudSyncEnabled: boolean;
  touchIdEnabled: boolean;
  themeMode: "System" | "Light" | "Dark" | string;
}

export interface ApiKeyEntry {
  id: string;
  reference: string | null;
  secret: string;
}

export interface CredentialItem {
  id: string;
  kind: string;
  title: string;
  account: string;
  notes: string;
  tags: string[];
  baseURL?: string | null;
  model?: string | null;
  models: string[];
  apiKeys?: ApiKeyEntry[] | null;
  secret?: string | null;
  secretID: string;
  createdAt: string;
  updatedAt: string;
  totpSecret?: string | null;
  totpAlgorithm?: "SHA-1" | "SHA-256" | "SHA-512";
  isFavorite?: boolean;
  lastViewedAt?: string | null;
  lastCopiedAt?: string | null;
  viewCount?: number;
  copyCount?: number;
  secretHistory?: { secret: string; changedAt: string }[];
}

export const hasVault = () => invoke<boolean>("has_vault");
export const createVault = (masterPassword: string) =>
  invoke<void>("create_vault", { masterPassword });
export const unlock = (masterPassword: string) =>
  invoke<void>("unlock", { masterPassword });
export const lockVault = () => invoke<void>("lock_vault");
export const listPublicDetails = () =>
  invoke<CredentialPublicDetails[]>("list_public_details");
// Secrets are resolved and copied only by the native clipboard command.
// No secret-bearing resolve command is exposed to the frontend.
export const copyItemSecret = (credentialId: string) =>
  invoke<string>("copy_item_secret", { credentialId });
export const upsertCredential = (item: CredentialItem, secret: string) =>
  invoke<void>("upsert_credential", { item, secret });
export const upsertApiKeys = (itemId: string, keys: ApiKeyEntry[]) =>
  invoke<void>("upsert_api_keys", { itemId, keys });
export const deleteCredential = (itemId: string) =>
  invoke<void>("delete_credential", { itemId });
export const toggleFavorite = (itemId: string) =>
  invoke<void>("toggle_favorite", { itemId });
export const getSettings = () => invoke<VaultSettings>("get_settings");
export const updateSettings = (settings: VaultSettings) =>
  invoke<void>("update_settings", { settings });
export const changeMasterPassword = (newPassword: string) =>
  invoke<void>("change_master_password", { newPassword });
export const setupRecoveryPhrase = () =>
  invoke<string[]>("setup_recovery_phrase");
export const unlockWithRecovery = (words: string[]) =>
  invoke<void>("unlock_with_recovery", { words });
export const buildIdentifier = () => invoke<string>("build_identifier");

export function secondarySummary(d: CredentialPublicDetails): string {
  if (d.kind === "API Keys") {
    const keyLabel = d.keys.length === 1 ? "key" : "keys";
    const modelLabel = d.models.length === 1 ? "model" : "models";
    return `${d.keys.length} ${keyLabel} · ${d.models.length} ${modelLabel}`;
  }
  if (d.account) return d.account;
  if (d.kind === "Notes" && d.notes) return d.notes;
  return "";
}

// --- Clipboard / model test / TOTP / backup / OS integration wrappers ---

export const copyKey = (credentialId: string, keyId: string) =>
  invoke<string>("copy_key", { credentialId, keyId });
export const testModel = (credentialId: string, keyId: string, model: string) =>
  invoke<string>("test_model", { credentialId, keyId, model });
export const totpStatus = (credentialId: string) =>
  invoke<{ code: string; remainingSeconds: number } | null>("totp_status", { credentialId });
export const openBaseUrl = (url: string) => invoke<void>("open_base_url", { url });
export const exportBackup = (path: string) => invoke<void>("export_backup", { path });
export const importBackup = (path: string, masterPassword: string) =>
  invoke<void>("import_backup", { path, masterPassword });
export const clipboardAvailableCmd = () => invoke<boolean>("clipboard_available");
export const rememberMasterPassword = (masterPassword: string) =>
  invoke<boolean>("remember_master_password", { masterPassword });
export const forgetMasterPassword = () => invoke<boolean>("forget_master_password");
export const unlockRemembered = () => invoke<boolean>("unlock_remembered");
export const autostartEnable = () => invoke<boolean>("autostart_enable");
export const autostartDisable = () => invoke<boolean>("autostart_disable");
export const autostartIsEnabled = () => invoke<boolean>("autostart_is_enabled");
export interface GlobalShortcutStatus {
  preferred: string;
  active: string | null;
  registrationError: string | null;
}

export const setGlobalShortcut = (shortcut: string) =>
  invoke<string>("set_global_shortcut", { shortcut });
export const getDefaultShortcut = () => invoke<string>("get_default_shortcut");
export const getGlobalShortcutStatus = () =>
  invoke<GlobalShortcutStatus>("get_global_shortcut_status");
export const restoreDefaultGlobalShortcut = () =>
  invoke<GlobalShortcutStatus>("restore_default_global_shortcut");
export const quitApp = () => invoke<void>("quit_app");

// --- List ordering (task 4.1): mirrors Swift's sort orders with
// favorites-first ordering ---

export type SortOrder =
  | "updatedAtDesc"
  | "nameAsc"
  | "nameDesc"
  | "createdAtDesc"
  | "mostUsed";

export function sortDetails(
  details: CredentialPublicDetails[],
  order: SortOrder,
  counts?: Map<string, { view: number; copy: number }>
): CredentialPublicDetails[] {
  const sorted = [...details].sort((a, b) => {
    const nameCmp = a.title.localeCompare(b.title);
    switch (order) {
      case "nameAsc":
        return nameCmp;
      case "nameDesc":
        return -nameCmp;
      case "createdAtDesc":
        return b.updatedAt.localeCompare(a.updatedAt);
      case "mostUsed": {
        const ua = counts?.get(a.id);
        const ub = counts?.get(b.id);
        const useA = (ua?.view ?? 0) + (ua?.copy ?? 0);
        const useB = (ub?.view ?? 0) + (ub?.copy ?? 0);
        return useB - useA || nameCmp;
      }
      case "updatedAtDesc":
      default:
        return b.updatedAt.localeCompare(a.updatedAt);
    }
  });
  // Favorites always float to the top within the chosen order.
  return sorted.sort((a, b) => (a.isFavorite === b.isFavorite ? 0 : a.isFavorite ? -1 : 1));
}

export function filterDetails(
  details: CredentialPublicDetails[],
  opts: { search?: string; category?: string | null; tag?: string | null }
): CredentialPublicDetails[] {
  let out = details;
  if (opts.category) {
    out = out.filter((d) => d.kind === opts.category);
  }
  if (opts.tag) {
    out = out.filter((d) => d.tags.includes(opts.tag!));
  }
  const q = opts.search?.trim().toLowerCase();
  if (q) {
    out = out.filter(
      (d) =>
        d.title.toLowerCase().includes(q) ||
        d.account.toLowerCase().includes(q) ||
        d.notes.toLowerCase().includes(q) ||
        d.tags.some((t) => t.toLowerCase().includes(q)) ||
        d.models.some((m) => m.toLowerCase().includes(q)) ||
        d.keys.some((k) => k.label.toLowerCase().includes(q))
    );
  }
  return out;
}

// --- Credential editor (task 4.6) ---

export interface EditorApiKeyRow {
  existingId?: string | null;
  reference?: string | null;
  replacementSecret?: string | null;
}

export interface EditorDraft {
  editingItemId?: string | null;
  kind: string;
  title: string;
  account: string;
  notes: string;
  /** Absent = keep stored tags (the editor has no tags UI). */
  tags?: string[];
  baseUrl?: string | null;
  models: string[];
  apiKeyRows: EditorApiKeyRow[];
  primarySecret?: string | null;
  totpSecret?: string | null;
  totpAlgorithm?: "SHA-1" | "SHA-256" | "SHA-512" | null;
  isFavorite: boolean;
}

export type DuplicateResolution = "ask" | "addAnyway" | "merge";

export const saveCredentialEditor = (
  draft: EditorDraft,
  resolution: DuplicateResolution = "ask"
) =>
  invoke<
    { saved: true } | { duplicate: { existingId: string; existingTitle: string; existingAccount: string } }
  >("save_credential_editor", { draft, resolution });

export const copyPlainText = (text: string) => invoke<void>("copy_plain_text", { text });

// Native pickers for the Backups section (settings-visual-rhythm). Each
// resolves to the picked path or `null` on cancel/failure, so callers can
// leave the typed fields untouched in that case.

const BACKUP_FILE_FILTERS = [{ name: "KeyMan Backup", extensions: ["keymanbackup"] }];

/** Directory picker for the backup-folder setting. */
export async function pickBackupFolder(): Promise<string | null> {
  try {
    const picked = await dialogOpen({ directory: true, multiple: false });
    return typeof picked === "string" ? picked : null;
  } catch {
    return null; // Picker unavailable in this environment; typed entry remains.
  }
}

/** Save dialog for the export destination (.keymanbackup). */
export async function pickExportDestination(): Promise<string | null> {
  try {
    const picked = await dialogSave({
      defaultPath: "backup.keymanbackup",
      filters: BACKUP_FILE_FILTERS,
    });
    return typeof picked === "string" ? picked : null;
  } catch {
    return null;
  }
}

/** Open dialog for the backup file to import. */
export async function pickImportFile(): Promise<string | null> {
  try {
    const picked = await dialogOpen({ multiple: false, filters: BACKUP_FILE_FILTERS });
    return typeof picked === "string" ? picked : null;
  } catch {
    return null;
  }
}
