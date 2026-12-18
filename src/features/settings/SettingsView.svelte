<script lang="ts">
  // Feature-local list/detail navigation. Secret-bearing drafts never leave
  // their intended controls or the typed native command boundary.
  import { onMount, tick } from "svelte";
  import {
    getSettings,
    updateSettings,
    exportBackup,
    importBackup,
    setupRecoveryPhrase,
    changeMasterPassword,
    autostartIsEnabled,
    autostartEnable,
    autostartDisable,
    forgetMasterPassword,
    clipboardAvailableCmd,
    getDefaultShortcut,
    setGlobalShortcut,
    getGlobalShortcutStatus,
    restoreDefaultGlobalShortcut,
    quitApp,
    copyPlainText,
    type GlobalShortcutStatus,
    type VaultSettings,
  } from "../../lib/api";
  import { focusTrap } from "../../lib/ui/focusTrap";
  import { pushEscapeHandler } from "../../lib/ui/escapeStack";
  import { confirmDialog } from "../../lib/ui/confirm";
  import Button from "../../lib/ui/Button.svelte";
  import Icon from "../../lib/ui/Icon.svelte";
  import SettingsSectionIndex from "./SettingsSectionIndex.svelte";
  import AppearanceSection from "./AppearanceSection.svelte";
  import SecuritySection from "./SecuritySection.svelte";
  import CategoriesSection from "./CategoriesSection.svelte";
  import BackupsSection from "./BackupsSection.svelte";
  import RecoverySection from "./RecoverySection.svelte";
  import ShortcutSection from "./ShortcutSection.svelte";
  import {
    isIgnoredShortcutKey,
    isReservedMacQuit,
    normalizeShortcutChord,
  } from "./shortcutRecorder";
  import { emptyFeedback, type OperationFeedback, type SettingsSection } from "./types";
  import { applyTheme as applySharedTheme } from "../../lib/ui/theme";

  let { onclose }: { onclose: () => void } = $props();

  let sheet = $state<HTMLElement>();
  let section = $state<SettingsSection | null>(null);
  let settings = $state<VaultSettings | null>(null);
  let loading = $state(true);
  let loadError = $state<string | null>(null);
  let autostart = $state(false);
  let autostartAvailable = $state(true);
  let categoriesDraft = $state("");
  let backupFolderDraft = $state("");
  let exportPath = $state("");
  let importPath = $state("");
  let importPassword = $state("");
  let newPassword = $state("");
  let recoveryWords = $state<string[]>([]);

  let shortcutStatus = $state<GlobalShortcutStatus | null>(null);
  let shortcutLoadError = $state<string | null>(null);
  let platformDefaultShortcut = $state<string | null>(null);
  let clipboardAvailable = $state<boolean | null>(null);
  let recording = $state(false);
  let lastShortcutAttempt = $state<string | null>(null);

  const pendingOperations = $state<Record<string, boolean>>({});
  const operationFeedback = $state<Record<string, OperationFeedback>>({});
  let closingConfirmationPending = false;

  const pending = (operation: string) => Boolean(pendingOperations[operation]);
  const feedback = (operation: string) => operationFeedback[operation] ?? emptyFeedback();

  function clearFeedback(operation: string) {
    operationFeedback[operation] = emptyFeedback();
  }

  function operationError(operation: string, action: string, cause: unknown) {
    operationFeedback[operation] = { success: null, error: `${action}: ${String(cause)}` };
  }

  function operationSuccess(operation: string, message: string) {
    operationFeedback[operation] = { success: message, error: null };
  }

  function validShortcutStatus(value: unknown): value is GlobalShortcutStatus {
    if (!value || typeof value !== "object") return false;
    const candidate = value as Partial<GlobalShortcutStatus>;
    return (
      typeof candidate.preferred === "string" &&
      (typeof candidate.active === "string" || candidate.active === null) &&
      (typeof candidate.registrationError === "string" || candidate.registrationError === null)
    );
  }

  async function loadShortcutStatus() {
    shortcutLoadError = null;
    try {
      const result = await getGlobalShortcutStatus();
      if (!validShortcutStatus(result)) throw new Error("The system returned an invalid status.");
      shortcutStatus = result;
    } catch (cause) {
      shortcutLoadError = `Could not load the active shortcut. ${String(cause)}`;
    }
  }

  async function loadAll() {
    loading = true;
    loadError = null;
    shortcutLoadError = null;
    const [settingsResult, autostartResult, shortcutResult, defaultShortcutResult, clipboardResult] =
      await Promise.allSettled([
        getSettings(),
        autostartIsEnabled(),
        getGlobalShortcutStatus(),
        getDefaultShortcut(),
        clipboardAvailableCmd(),
      ]);

    if (settingsResult.status === "fulfilled") {
      settings = settingsResult.value;
      applySharedTheme(settingsResult.value.themeMode);
      categoriesDraft = settingsResult.value.customCategories.join(", ");
      backupFolderDraft = settingsResult.value.backupFolderPath ?? "";
    } else {
      settings = null;
      loadError = `Could not load saved settings. ${String(settingsResult.reason)}`;
    }

    autostartAvailable = autostartResult.status === "fulfilled";
    if (autostartResult.status === "fulfilled") autostart = autostartResult.value;
    else operationError("autostart", "Could not check Start at login", autostartResult.reason);

    if (shortcutResult.status === "fulfilled" && validShortcutStatus(shortcutResult.value)) {
      shortcutStatus = shortcutResult.value;
    } else {
      shortcutStatus = null;
      shortcutLoadError = `Could not load the active shortcut. ${
        shortcutResult.status === "rejected"
          ? String(shortcutResult.reason)
          : "The system returned an invalid status."
      }`;
    }
    platformDefaultShortcut =
      defaultShortcutResult.status === "fulfilled" && typeof defaultShortcutResult.value === "string"
        ? defaultShortcutResult.value
        : null;
    clipboardAvailable =
      clipboardResult.status === "fulfilled" && typeof clipboardResult.value === "boolean"
        ? clipboardResult.value
        : null;
    loading = false;
    await tick();
    if (section === null && settings) {
      sheet?.querySelector<HTMLElement>('[data-testid="settings-section-appearance"]')?.focus();
    }
  }

  onMount(() => {
    void loadAll();
  });

  // The sheet remains mounted across section navigation. A recording Escape
  // handler is stacked above this one only while the recorder is active.
  $effect(() => pushEscapeHandler(() => void requestClose()));
  $effect(() => {
    if (!recording) return;
    return pushEscapeHandler(() => cancelRecording());
  });

  function hasUnsavedChanges(): boolean {
    return Boolean(
      newPassword ||
        importPassword ||
        importPath ||
        exportPath ||
        recording ||
        recoveryWords.length ||
        (settings && categoriesDraft !== settings.customCategories.join(", ")) ||
        (settings && backupFolderDraft !== (settings.backupFolderPath ?? "")),
    );
  }

  async function requestClose() {
    if (closingConfirmationPending) return;
    if (hasUnsavedChanges()) {
      closingConfirmationPending = true;
      let choice: string | null = null;
      try {
        choice = await confirmDialog({
          title: "Discard unsaved changes?",
          message:
            "Unsaved passwords, backup fields, category edits, or shortcut input will be discarded when Settings closes.",
          confirmLabel: "Discard and close",
          cancelLabel: "Keep editing",
          danger: true,
        });
      } finally {
        closingConfirmationPending = false;
      }
      if (choice !== "confirm") return;
      newPassword = "";
      importPassword = "";
      importPath = "";
      exportPath = "";
      recording = false;
      recoveryWords = [];
    }
    onclose();
  }

  async function openSection(next: SettingsSection) {
    section = next;
    if (sheet) sheet.scrollTop = 0;
    await tick();
    sheet?.querySelector<HTMLElement>('[data-testid="settings-back"]')?.focus();
  }

  async function backToIndex() {
    const previous = section;
    recording = false;
    section = null;
    if (sheet) sheet.scrollTop = 0;
    await tick();
    if (previous) {
      sheet
        ?.querySelector<HTMLElement>(`[data-testid="settings-section-${previous}"]`)
        ?.focus();
    }
  }

  function applyThemeMode(mode: string) {
    applySharedTheme(mode);
  }

  // Settings mutations are serialized through one promise chain. Without this,
  // two different operations (e.g. autolock + clipboard) could read the same
  // `settings` snapshot, send full objects out of order, or roll back a
  // sibling operation's successful change when one of them fails.
  let settingsWriteChain: Promise<void> = Promise.resolve();

  async function persistSetting(
    operation: string,
    changes: Partial<VaultSettings>,
    successMessage: string,
  ) {
    if (!settings || pending(operation)) return;
    pendingOperations[operation] = true;
    clearFeedback(operation);
    const run = settingsWriteChain.then(async () => {
      // Re-read the latest committed state inside the queue, so a queued
      // write never sends a stale snapshot.
      if (!settings) return;
      const previous = settings;
      const next = { ...settings, ...changes };
      settings = next;
      if (changes.themeMode !== undefined) applyThemeMode(next.themeMode);
      try {
        await updateSettings(next);
        operationSuccess(operation, successMessage);
      } catch (cause) {
        settings = previous;
        if (changes.themeMode !== undefined) applyThemeMode(previous.themeMode);
        operationError(operation, "Could not save the setting; the saved value was restored", cause);
      }
    });
    // Keep the chain alive even if one link rejects.
    settingsWriteChain = run.catch(() => {});
    try {
      await run;
    } finally {
      pendingOperations[operation] = false;
    }
  }

  function applyTheme(mode: string) {
    void persistSetting("theme", { themeMode: mode }, "Theme saved");
  }

  async function toggleAutostart(checked: boolean) {
    if (pending("autostart")) return;
    pendingOperations.autostart = true;
    clearFeedback("autostart");
    try {
      if (checked) await autostartEnable();
      else await autostartDisable();
      autostart = await autostartIsEnabled();
      autostartAvailable = true;
      operationSuccess("autostart", autostart ? "Start at login enabled" : "Start at login disabled");
    } catch (cause) {
      operationError("autostart", "Could not update Start at login", cause);
    } finally {
      pendingOperations.autostart = false;
    }
  }

  async function retryAutostart() {
    if (pending("autostart")) return;
    pendingOperations.autostart = true;
    clearFeedback("autostart");
    try {
      autostart = await autostartIsEnabled();
      autostartAvailable = true;
      operationSuccess("autostart", "System login setting loaded");
    } catch (cause) {
      operationError("autostart", "Could not check Start at login", cause);
    } finally {
      pendingOperations.autostart = false;
    }
  }

  function saveCategories() {
    const customCategories = categoriesDraft
      .split(",")
      .map((category) => category.trim())
      .filter(Boolean);
    void persistSetting("categories", { customCategories }, "Categories saved").then(() => {
      if (settings && !feedback("categories").error) {
        categoriesDraft = settings.customCategories.join(", ");
      }
    });
  }

  function saveBackupFolder() {
    const backupFolderPath = backupFolderDraft.trim() || null;
    void persistSetting("backup-folder", { backupFolderPath }, "Backup folder saved").then(() => {
      if (settings && !feedback("backup-folder").error) {
        backupFolderDraft = settings.backupFolderPath ?? "";
      }
    });
  }

  async function handleChangePassword() {
    if (!newPassword || pending("password")) return;
    pendingOperations.password = true;
    clearFeedback("password");
    try {
      await changeMasterPassword(newPassword);
      newPassword = "";
      operationSuccess("password", "Master password changed");
    } catch (cause) {
      operationError("password", "Could not change the master password; the current password remains active", cause);
    } finally {
      pendingOperations.password = false;
    }
  }

  async function handleForgetRememberedPassword() {
    if (pending("remember")) return;
    pendingOperations.remember = true;
    clearFeedback("remember");
    try {
      await forgetMasterPassword();
      operationSuccess("remember", "Saved master password forgotten");
    } catch (cause) {
      operationError("remember", "Could not forget the saved master password", cause);
    } finally {
      pendingOperations.remember = false;
    }
  }

  async function handleExport() {
    if (!exportPath.trim() || pending("export")) return;
    pendingOperations.export = true;
    clearFeedback("export");
    try {
      await exportBackup(exportPath.trim());
      operationSuccess("export", "Backup exported");
    } catch (cause) {
      operationError("export", "Could not export the backup", cause);
    } finally {
      pendingOperations.export = false;
    }
  }

  async function handleImport() {
    if (!importPath.trim() || !importPassword || pending("import")) return;
    pendingOperations.import = true;
    clearFeedback("import");
    try {
      await importBackup(importPath.trim(), importPassword);
      importPassword = "";
      operationSuccess("import", "Backup imported — vault replaced");
    } catch (cause) {
      operationError("import", "Could not import the backup; the current vault was not replaced", cause);
    } finally {
      pendingOperations.import = false;
    }
  }

  async function handleGeneratePhrase() {
    if (pending("generate-phrase")) return;
    pendingOperations["generate-phrase"] = true;
    clearFeedback("generate-phrase");
    try {
      recoveryWords = await setupRecoveryPhrase();
      operationSuccess("generate-phrase", "Recovery phrase generated. Store it offline.");
    } catch (cause) {
      operationError("generate-phrase", "Could not generate a recovery phrase", cause);
    } finally {
      pendingOperations["generate-phrase"] = false;
    }
  }

  async function handleExportPhrase() {
    if (!recoveryWords.length || pending("copy-phrase")) return;
    pendingOperations["copy-phrase"] = true;
    clearFeedback("copy-phrase");
    try {
      await copyPlainText(recoveryWords.join(" "));
      operationSuccess("copy-phrase", "Recovery phrase copied. Store it somewhere safe.");
    } catch (cause) {
      operationError("copy-phrase", "Could not copy the recovery phrase", cause);
    } finally {
      pendingOperations["copy-phrase"] = false;
    }
  }

  function handlePhraseDone() {
    recoveryWords = [];
    operationSuccess("generate-phrase", "Recovery phrase hidden. Keep your offline copy safe.");
  }

  function startRecording() {
    if (pending("shortcut")) return;
    recording = true;
    lastShortcutAttempt = null;
    clearFeedback("shortcut");
  }

  function cancelRecording() {
    recording = false;
    lastShortcutAttempt = null;
    clearFeedback("shortcut");
  }

  async function commitShortcut(shortcut: string) {
    if (pending("shortcut")) return;
    recording = false;
    lastShortcutAttempt = shortcut;
    pendingOperations.shortcut = true;
    clearFeedback("shortcut");
    try {
      const normalized = await setGlobalShortcut(shortcut);
      // A successful native replacement means the returned normalized chord is
      // now active. Reloading full launch/status data remains separately available.
      shortcutStatus = { preferred: normalized, active: normalized, registrationError: null };
      lastShortcutAttempt = null;
      operationSuccess("shortcut", `Shortcut set to ${normalized}`);
    } catch (cause) {
      operationError(
        "shortcut",
        "Could not activate the new shortcut; the previous active binding was preserved",
        cause,
      );
    } finally {
      pendingOperations.shortcut = false;
    }
  }

  function handleRecorderKeydown(event: KeyboardEvent) {
    if (!recording) return;
    // Keep the explicit Cancel control keyboard-reachable while recording.
    if (event.key === "Tab") return;
    event.preventDefault();
    event.stopPropagation();
    if (event.key === "Escape") {
      cancelRecording();
      return;
    }
    if (isIgnoredShortcutKey(event)) return;
    const normalized = normalizeShortcutChord(event);
    if (!normalized) {
      recording = false;
      operationFeedback.shortcut = {
        success: null,
        error: "Use a letter or number together with Ctrl, Command, Option, or Shift.",
      };
      return;
    }
    if (isReservedMacQuit(event, normalized)) {
      recording = false;
      lastShortcutAttempt = null;
      operationFeedback.shortcut = {
        success: null,
        error: "Command+Q is reserved for Quit on macOS. The previous shortcut is unchanged.",
      };
      return;
    }
    void commitShortcut(normalized);
  }

  function retryShortcut() {
    if (lastShortcutAttempt) void commitShortcut(lastShortcutAttempt);
  }

  async function handleRestoreShortcut() {
    if (pending("restore-shortcut")) return;
    pendingOperations["restore-shortcut"] = true;
    clearFeedback("shortcut");
    try {
      shortcutStatus = await restoreDefaultGlobalShortcut();
      shortcutLoadError = null;
      operationSuccess("shortcut", "Default shortcut restored");
    } catch (cause) {
      operationError("shortcut", "Could not restore the default shortcut", cause);
    } finally {
      pendingOperations["restore-shortcut"] = false;
    }
  }

  async function handleQuit() {
    if (pending("quit")) return;
    pendingOperations.quit = true;
    clearFeedback("quit");
    try {
      await quitApp();
      operationSuccess("quit", "Quit requested");
    } catch (cause) {
      operationError("quit", "Could not quit KeyMan", cause);
    } finally {
      pendingOperations.quit = false;
    }
  }
</script>

<svelte:window onkeydown={handleRecorderKeydown} />

<div
  bind:this={sheet}
  class="settings-window"
  role="region"
  aria-label="Settings"
  use:focusTrap={{ initialFocus: '[data-testid="settings-section-appearance"]' }}
  data-testid="settings-sheet"
>
  <aside class="settings-sidebar">
    <header class="settings-sidebar-header">
      <h2>Settings</h2>
    </header>
    <nav class="settings-nav" aria-label="Settings sections">
      <SettingsSectionIndex onselect={openSection} active={section} />
    </nav>
    <footer class="settings-sidebar-footer">
      <Button variant="ghost" onclick={requestClose} data-testid="settings-close">Done</Button>
    </footer>
  </aside>

  <section class="settings-pane">
    {#if loading}
      <div class="settings-loading" role="status">
        <span class="km-spinner" aria-hidden="true"></span>
        Loading saved settings…
      </div>
    {:else if loadError}
      <div class="settings-pane-body">
        <p class="field-error" role="alert" data-testid="settings-error">
          <Icon name="alert" size={14} />
          <span>{loadError}</span>
        </p>
        <Button variant="secondary" onclick={loadAll} data-testid="settings-retry-load">Retry loading Settings</Button>
      </div>
    {:else if section === null}
      <div class="settings-pane-body settings-empty-pane">
        <h3>Choose a section</h3>
        <p>Select an area on the left to review and change your preferences.</p>
      </div>
    {:else if section === "appearance" && settings}
      <div class="settings-pane-body">
        <AppearanceSection
          {settings}
          {autostart}
          {autostartAvailable}
          themePending={pending("theme")}
          autostartPending={pending("autostart")}
          themeFeedback={feedback("theme")}
          autostartFeedback={feedback("autostart")}
          ontheme={applyTheme}
          onautostart={toggleAutostart}
          onretryautostart={retryAutostart}
          onback={backToIndex}
        />
      </div>
    {:else if section === "shortcut"}
      <div class="settings-pane-body">
        <ShortcutSection
          status={shortcutStatus}
          loadError={shortcutLoadError}
          defaultShortcut={platformDefaultShortcut}
          {recording}
          pending={pending("shortcut")}
          restorePending={pending("restore-shortcut")}
          feedback={feedback("shortcut")}
          canRetry={Boolean(lastShortcutAttempt) && Boolean(feedback("shortcut").error) && !recording}
          onrecord={startRecording}
          oncancel={cancelRecording}
          onretry={retryShortcut}
          onrestore={handleRestoreShortcut}
          onretrystatus={loadShortcutStatus}
          onback={backToIndex}
        />
      </div>
    {:else if section === "security" && settings}
      <div class="settings-pane-body">
        <SecuritySection
          {settings}
          bind:newPassword
          {clipboardAvailable}
          autoLockPending={pending("autolock")}
          clipboardPending={pending("clipboard")}
          passwordPending={pending("password")}
          autoLockFeedback={feedback("autolock")}
          clipboardFeedback={feedback("clipboard")}
          passwordFeedback={feedback("password")}
          rememberPending={pending("remember")}
          rememberFeedback={feedback("remember")}
          onautolock={(value) => void persistSetting("autolock", { autoLockSeconds: value }, "Auto-lock saved")}
          onclipboard={(value) => void persistSetting("clipboard", { clipboardClearSeconds: value }, "Clipboard clearing saved")}
          onchangepassword={handleChangePassword}
          onforgetremembered={handleForgetRememberedPassword}
          onback={backToIndex}
        />
      </div>
    {:else if section === "categories"}
      <div class="settings-pane-body">
        <CategoriesSection
          bind:categories={categoriesDraft}
          pending={pending("categories")}
          feedback={feedback("categories")}
          onsave={saveCategories}
          onback={backToIndex}
        />
      </div>
    {:else if section === "backups"}
      <div class="settings-pane-body">
        <BackupsSection
          bind:backupFolder={backupFolderDraft}
          bind:exportPath
          bind:importPath
          bind:importPassword
          folderPending={pending("backup-folder")}
          exportPending={pending("export")}
          importPending={pending("import")}
          folderFeedback={feedback("backup-folder")}
          exportFeedback={feedback("export")}
          importFeedback={feedback("import")}
          onsavefolder={saveBackupFolder}
          onexport={handleExport}
          onimport={handleImport}
          onback={backToIndex}
        />
      </div>
    {:else if section === "recovery"}
      <div class="settings-pane-body">
        <RecoverySection
          words={recoveryWords}
          generatePending={pending("generate-phrase")}
          copyPending={pending("copy-phrase")}
          generateFeedback={feedback("generate-phrase")}
          copyFeedback={feedback("copy-phrase")}
          ongenerate={handleGeneratePhrase}
          oncopy={handleExportPhrase}
          ondone={handlePhraseDone}
          onback={backToIndex}
        />
      </div>
    {/if}

    <footer class="settings-footer">
      <section class="settings-quit" aria-labelledby="settings-quit-title">
        <div>
          <h3 id="settings-quit-title">Quit KeyMan</h3>
          <p>Terminate the app and remove its tray icon. Done only closes Settings.</p>
        </div>
        <Button variant="danger" busy={pending("quit")} onclick={handleQuit} data-testid="settings-quit">
          {pending("quit") ? "Quitting…" : "Quit KeyMan"}
        </Button>
        {#if feedback("quit").success}
          <p class="ok-status" role="status" data-testid="settings-quit-status">{feedback("quit").success}</p>
        {/if}
        {#if feedback("quit").error}
          <p class="field-error" role="alert" data-testid="settings-quit-error">{feedback("quit").error}</p>
        {/if}
      </section>
    </footer>
  </section>
</div>
