<script lang="ts">
  import Button from "../../lib/ui/Button.svelte";
  import Icon from "../../lib/ui/Icon.svelte";
  import SectionShell from "./SectionShell.svelte";
  import OperationFeedback from "./OperationFeedback.svelte";
  import type { OperationFeedback as Feedback } from "./types";
  import { pickBackupFolder, pickExportDestination, pickImportFile } from "../../lib/api";

  let {
    backupFolder = $bindable(),
    exportPath = $bindable(),
    importPath = $bindable(),
    importPassword = $bindable(),
    folderPending,
    exportPending,
    importPending,
    folderFeedback,
    exportFeedback,
    importFeedback,
    onsavefolder,
    onexport,
    onimport,
    onback,
  }: {
    backupFolder: string;
    exportPath: string;
    importPath: string;
    importPassword: string;
    folderPending: boolean;
    exportPending: boolean;
    importPending: boolean;
    folderFeedback: Feedback;
    exportFeedback: Feedback;
    importFeedback: Feedback;
    onsavefolder: () => void;
    onexport: () => void;
    onimport: () => void;
    onback: () => void;
  } = $props();

  let showImportPassword = $state(false);

  // Picked paths populate the typed fields; cancel/failure (null) leaves the
  // field untouched so manual entry stays the fallback.
  async function browseFolder() {
    const picked = await pickBackupFolder();
    if (picked) backupFolder = picked;
  }
  async function browseExport() {
    const picked = await pickExportDestination();
    if (picked) exportPath = picked;
  }
  async function browseImport() {
    const picked = await pickImportFile();
    if (picked) importPath = picked;
  }
</script>

<SectionShell
  title="Backups"
  description="Folder, export, and import."
  {onback}
>
  <div class="settings-control-group">
    <label for="settings-backup-folder">Backup folder path</label>
    <div class="path-field">
      <input
        id="settings-backup-folder"
        bind:value={backupFolder}
        disabled={folderPending}
        placeholder="/Users/you/Backups"
        data-testid="settings-backup-folder"
      />
      <button type="button" class="ghost icon-button" title="Choose folder" aria-label="Choose backup folder" onclick={() => void browseFolder()} data-testid="settings-browse-folder"><Icon name="folder" size={16} /></button>
    </div>
    <div class="settings-action-row">
      <Button variant="primary" busy={folderPending} onclick={onsavefolder} data-testid="settings-save-backup-folder">
        {folderPending ? "Saving folder…" : "Save backup folder"}
      </Button>
    </div>
    <OperationFeedback operation="backup-folder" feedback={folderFeedback} />
  </div>

  <div class="settings-control-group">
    <label for="settings-export-path">Export to file</label>
    <div class="path-field">
      <input
        id="settings-export-path"
        bind:value={exportPath}
        disabled={exportPending}
        placeholder="/Users/you/backup.keymanbackup"
        data-testid="settings-export-path"
      />
      <button type="button" class="ghost icon-button" title="Choose export destination" aria-label="Choose export destination" onclick={() => void browseExport()} data-testid="settings-browse-export"><Icon name="folder" size={16} /></button>
    </div>
    <div class="settings-action-row">
      <Button variant="primary" busy={exportPending} disabled={!exportPath.trim()} onclick={onexport} data-testid="settings-export">
        {exportPending ? "Exporting…" : "Export now"}
      </Button>
    </div>
    <OperationFeedback operation="export" feedback={exportFeedback} />
  </div>

  <div class="settings-control-group settings-sensitive-control">
    <h4>Import and replace the current vault</h4>
    <p class="hint">This replaces current vault contents only after the backup password is verified.</p>
    <label for="settings-import-path">Backup file to import</label>
    <div class="path-field">
      <input
        id="settings-import-path"
        bind:value={importPath}
        disabled={importPending}
        placeholder="/Users/you/backup.keymanbackup"
        data-testid="settings-import-path"
      />
      <button type="button" class="ghost icon-button" title="Choose backup file" aria-label="Choose backup file to import" onclick={() => void browseImport()} data-testid="settings-browse-import"><Icon name="folder" size={16} /></button>
    </div>
    <label for="settings-import-password">Backup master password</label>
    <div class="secret-field">
      <input
        id="settings-import-password"
        type={showImportPassword ? "text" : "password"}
        bind:value={importPassword}
        disabled={importPending}
        autocomplete="off"
        data-testid="settings-import-password"
      />
      <button
        type="button"
        class="secret-toggle"
        onclick={() => (showImportPassword = !showImportPassword)}
        aria-label={showImportPassword ? "Hide backup password" : "Show backup password"}
        aria-pressed={showImportPassword}
        data-testid="settings-toggle-import-password"
      >
        <Icon name={showImportPassword ? "eye-off" : "eye"} size={16} />
      </button>
    </div>
    <div class="settings-action-row">
      <Button
        variant="danger"
        busy={importPending}
        disabled={!importPath.trim() || !importPassword}
        onclick={onimport}
        data-testid="settings-import"
      >
        {importPending ? "Importing…" : "Import and replace vault"}
      </Button>
    </div>
    <OperationFeedback operation="import" feedback={importFeedback} />
  </div>
</SectionShell>
