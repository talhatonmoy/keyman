export type SettingsSection =
  | "appearance"
  | "shortcut"
  | "security"
  | "categories"
  | "backups"
  | "recovery";

export interface OperationFeedback {
  success: string | null;
  error: string | null;
}

export const emptyFeedback = (): OperationFeedback => ({ success: null, error: null });
