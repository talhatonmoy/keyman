<script lang="ts">
  import Button from "../../lib/ui/Button.svelte";
  import Icon from "../../lib/ui/Icon.svelte";
  import SectionShell from "./SectionShell.svelte";
  import OperationFeedback from "./OperationFeedback.svelte";
  import type { VaultSettings } from "../../lib/api";
  import type { OperationFeedback as Feedback } from "./types";

  let {
    settings,
    newPassword = $bindable(),
    clipboardAvailable = null,
    autoLockPending,
    clipboardPending,
    passwordPending,
    autoLockFeedback,
    clipboardFeedback,
    passwordFeedback,
    rememberPending,
    rememberFeedback,
    onautolock,
    onclipboard,
    onchangepassword,
    onforgetremembered,
    onback,
  }: {
    settings: VaultSettings;
    newPassword: string;
    clipboardAvailable?: boolean | null;
    autoLockPending: boolean;
    clipboardPending: boolean;
    passwordPending: boolean;
    autoLockFeedback: Feedback;
    clipboardFeedback: Feedback;
    passwordFeedback: Feedback;
    rememberPending: boolean;
    rememberFeedback: Feedback;
    onautolock: (value: number) => void;
    onclipboard: (value: number) => void;
    onchangepassword: () => void;
    onforgetremembered: () => void;
    onback: () => void;
  } = $props();

  let showPassword = $state(false);
</script>

<SectionShell
  title="Security"
  description="Auto-lock, clipboard, password."
  {onback}
>
  <div class="settings-control-group">
    <label for="settings-autolock">Auto-lock</label>
    <select
      id="settings-autolock"
      value={String(settings.autoLockSeconds)}
      disabled={autoLockPending}
      aria-busy={autoLockPending || undefined}
      onchange={(event) => onautolock(Number(event.currentTarget.value))}
      data-testid="settings-autolock"
    >
      <option value="300">After 5 minutes</option>
      <option value="600">After 10 minutes</option>
      <option value="900">After 15 minutes</option>
      <option value="1800">After 30 minutes</option>
      <option value="0">Never</option>
    </select>
    <OperationFeedback operation="autolock" feedback={autoLockFeedback} />
  </div>

  <div class="settings-control-group">
    <label for="settings-clipboard">Clear clipboard</label>
    <select
      id="settings-clipboard"
      value={String(settings.clipboardClearSeconds)}
      disabled={clipboardPending}
      aria-busy={clipboardPending || undefined}
      onchange={(event) => onclipboard(Number(event.currentTarget.value))}
      data-testid="settings-clipboard"
    >
      <option value="15">After 15 seconds</option>
      <option value="30">After 30 seconds</option>
      <option value="60">After 60 seconds</option>
      <option value="0">Never</option>
    </select>
    <OperationFeedback operation="clipboard" feedback={clipboardFeedback} />
    {#if clipboardAvailable === false}
      <p class="hint" role="status" data-testid="settings-clipboard-unavailable">
        The system clipboard is not available on this device. Copy actions will report an error.
      </p>
    {/if}
  </div>

  <div class="settings-control-group settings-sensitive-control">
    <label for="settings-new-password">New master password</label>
    <div class="secret-field">
      <input
        id="settings-new-password"
        type={showPassword ? "text" : "password"}
        bind:value={newPassword}
        disabled={passwordPending}
        placeholder="At least 8 characters"
        autocomplete="new-password"
        data-testid="settings-new-password"
      />
      <button
        type="button"
        class="secret-toggle"
        onclick={() => (showPassword = !showPassword)}
        aria-label={showPassword ? "Hide new master password" : "Show new master password"}
        aria-pressed={showPassword}
        data-testid="settings-toggle-new-password"
      >
        <Icon name={showPassword ? "eye-off" : "eye"} size={16} />
      </button>
    </div>
    <p class="hint">Use at least 8 characters. Your current password stays active if the change fails.</p>
    <Button
      variant="primary"
      busy={passwordPending}
      disabled={!newPassword}
      onclick={onchangepassword}
      data-testid="settings-change-password"
    >
      {passwordPending ? "Changing password…" : "Change master password"}
    </Button>
    <OperationFeedback operation="password" feedback={passwordFeedback} />
  </div>

  <div class="settings-control-group">
    <h4>Remembered master password</h4>
    <p class="hint">
      Select “Remember master password on this device” when unlocking to let KeyMan open the vault
      automatically using the system credential store. Remove that saved password here.
    </p>
    <div class="settings-action-row">
      <Button
        variant="ghost"
        busy={rememberPending}
        onclick={onforgetremembered}
        data-testid="settings-forget-password"
      >
        {rememberPending ? "Forgetting…" : "Forget saved master password"}
      </Button>
    </div>
    <OperationFeedback operation="remember" feedback={rememberFeedback} />
  </div>
</SectionShell>
