import type { VaultSettings } from "../src/lib/api";

export const baseVaultSettings: VaultSettings = {
  backupFolderPath: "/saved/backups",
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
