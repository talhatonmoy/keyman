<script lang="ts">
  import { onMount, tick } from "svelte";
  import { listen, type UnlistenFn } from "@tauri-apps/api/event";
  import {
    hasVault,
    createVault,
    unlock,
    unlockWithRecovery,
    setupRecoveryPhrase,
    lockVault,
    listPublicDetails,
    type CredentialPublicDetails,
  } from "./lib/api";
  import CreateVaultView from "./features/vault/CreateVaultView.svelte";
  import UnlockView from "./features/vault/UnlockView.svelte";
  import RecoveryPhraseView from "./features/vault/RecoveryPhraseView.svelte";
  import MainView from "./features/credentials/MainView.svelte";
  import SettingsView from "./features/settings/SettingsView.svelte";
  import Toasts from "./lib/ui/Toasts.svelte";
  import ConfirmDialogHost from "./lib/ui/ConfirmDialogHost.svelte";
  import { pushToast, clearToasts } from "./lib/ui/toasts";

  type Screen = "loading" | "create" | "unlock" | "recovery-phrase" | "main" | "settings";

  let screen: Screen = $state("loading");
  let recoveryWords: string[] = $state([]);
  let details: CredentialPublicDetails[] = $state([]);
  let error: string | null = $state(null);
  // Inline, field-level error for the unlock form (recovery path included).
  let unlockError: string | null = $state(null);

  async function refreshDetails() {
    try {
      details = await listPublicDetails();
    } catch (e) {
      error = String(e);
    }
  }

  onMount(() => {
    let unlisten: UnlistenFn | undefined;
    void listen("vault-locked", showUnlockScreen)
      .then((cleanup) => { unlisten = cleanup; })
      // The frontend test/browser runtime has no native event bridge.
      .catch(() => {});
    void (async () => {
      try {
        screen = (await hasVault()) ? "unlock" : "create";
      } catch (e) {
        error = String(e);
        screen = "unlock";
      }
    })();
    return () => unlisten?.();
  });

  async function handleCreate(password: string) {
    try {
      await createVault(password);
      recoveryWords = await setupRecoveryPhrase();
      screen = "recovery-phrase";
      await refreshDetails();
    } catch (e) {
      error = String(e);
      pushToast(String(e), "error");
    }
  }

  async function handleUnlock(password: string) {
    unlockError = null;
    try {
      await unlock(password);
      await refreshDetails();
      screen = "main";
    } catch {
      // Inline, next to the field, with a recovery path.
      unlockError =
        "That master password did not open the vault. Try again, or use your recovery phrase.";
    }
  }

  async function handleRecovery(words: string[]) {
    unlockError = null;
    try {
      await unlockWithRecovery(words);
      await refreshDetails();
      screen = "main";
    } catch {
      unlockError =
        "That recovery phrase does not match this vault. Check the 12 words and try again.";
    }
  }

  async function handlePhraseDone() {
    recoveryWords = [];
    screen = "main";
    pushToast("Recovery phrase saved. Keep it offline.");
  }

  function showUnlockScreen() {
    details = [];
    error = null;
    unlockError = null;
    clearToasts();
    screen = "unlock";
  }

  function openSettings() {
    if (screen === "main") screen = "settings";
  }

  async function closeSettings() {
    if (screen !== "settings") return;
    screen = "main";
    // The workspace remounts, so the pre-settings button node is stale;
    // move focus to the fresh workspace's settings control.
    await tick();
    document.querySelector<HTMLElement>('[data-testid="settings-button"]')?.focus();
  }

  async function handleLock() {
    try {
      await lockVault();
      showUnlockScreen();
    } catch (e) {
      pushToast(`${String(e)} — the vault could not be locked. Try again.`, "error");
    }
  }
</script>

{#if screen === "loading"}
  <main class="content loading-state" aria-label="Opening KeyMan"><div class="brand-lockup"><span class="brand-symbol"><span class="km-spinner"></span></span><span class="brand-name">KeyMan</span></div><p class="placeholder" role="status">Opening your private vault…</p></main>
{:else if screen === "create"}
  <CreateVaultView oncreate={handleCreate} />
{:else if screen === "recovery-phrase"}
  <RecoveryPhraseView words={recoveryWords} ondone={handlePhraseDone} />
{:else if screen === "unlock"}
  <UnlockView
    onunlock={handleUnlock}
    onrecover={handleRecovery}
    error={unlockError}
    onswitch={() => (unlockError = null)}
  />
{:else if screen === "main"}
  <MainView
    details={details}
    onlock={handleLock}
    onsettings={openSettings}
  />
{:else if screen === "settings"}
  <SettingsView onclose={closeSettings} />
{/if}

<Toasts />
<ConfirmDialogHost />
