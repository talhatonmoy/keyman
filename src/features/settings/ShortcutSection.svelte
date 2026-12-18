<script lang="ts">
  import Button from "../../lib/ui/Button.svelte";
  import Icon from "../../lib/ui/Icon.svelte";
  import SectionShell from "./SectionShell.svelte";
  import OperationFeedback from "./OperationFeedback.svelte";
  import type { GlobalShortcutStatus } from "../../lib/api";
  import type { OperationFeedback as Feedback } from "./types";

  let {
    status,
    loadError,
    defaultShortcut = null,
    recording,
    pending,
    restorePending,
    feedback,
    canRetry,
    onrecord,
    oncancel,
    onretry,
    onrestore,
    onretrystatus,
    onback,
  }: {
    status: GlobalShortcutStatus | null;
    loadError: string | null;
    defaultShortcut?: string | null;
    recording: boolean;
    pending: boolean;
    restorePending: boolean;
    feedback: Feedback;
    canRetry: boolean;
    onrecord: () => void;
    oncancel: () => void;
    onretry: () => void;
    onrestore: () => void;
    onretrystatus: () => void;
    onback: () => void;
  } = $props();
</script>

<SectionShell
  title="Shortcut & Behavior"
  description="Show or hide KeyMan from any app. Changes take effect immediately."
  {onback}
>
  <div class="settings-shortcut-status" aria-live="polite">
    <span class="settings-shortcut-label">Current shortcut</span>
    {#if status}
      <code data-testid="settings-shortcut-current">{status.active ?? status.preferred}</code>
      <span class:status-fail={!status.active} class:status-ok={Boolean(status.active)} class="status-mark">
        <Icon name={status.active ? "check" : "alert"} size={14} />
        {status.active ? "Active" : "Not active"}
      </span>
      {#if status.active && status.active !== status.preferred}
        <p class="hint">Preferred: {status.preferred}</p>
      {/if}
    {:else}
      <code data-testid="settings-shortcut-current">Unavailable</code>
    {/if}
  </div>

  {#if status?.registrationError}
    <p class="field-error" role="alert" data-testid="settings-shortcut-registration-error">
      <Icon name="alert" size={14} />
      <span>{status.registrationError}</span>
    </p>
  {/if}
  {#if loadError}
    <p class="field-error" role="alert" data-testid="settings-shortcut-load-error">
      <Icon name="alert" size={14} />
      <span>{loadError}</span>
    </p>
    <Button variant="ghost" onclick={onretrystatus} data-testid="settings-retry-shortcut-status">
      Retry shortcut status
    </Button>
  {/if}

  <div class="settings-recorder" class:recording>
    {#if recording}
      <p class="settings-recorder-prompt" role="status" data-testid="settings-shortcut-recording">
        Press a letter or number with Ctrl, Command, Option, or Shift. Pure modifier and lock keys are ignored.
      </p>
      <Button variant="ghost" onclick={oncancel} data-testid="settings-cancel-shortcut">Cancel recording</Button>
    {:else}
      <p class="hint">Escape or Cancel leaves the current shortcut unchanged. On macOS, Command+Q is reserved for Quit.</p>
      <div class="settings-action-row">
        <Button variant="primary" busy={pending} onclick={onrecord} data-testid="settings-record-shortcut">
          {pending ? "Activating shortcut…" : recording ? "Recording…" : "Record new shortcut"}
        </Button>
        {#if canRetry}
          <Button variant="ghost" busy={pending} onclick={onretry} data-testid="settings-retry-shortcut">
            Retry last shortcut
          </Button>
        {/if}
      </div>
    {/if}
  </div>
  <OperationFeedback operation="shortcut" {feedback} />

  <div class="settings-control-group settings-shortcut-recovery">
    <h4>Restore default</h4>
    <p class="hint" data-testid="settings-shortcut-recovery-hint">
      Explicitly return to the platform default
      {#if defaultShortcut}(<code>{defaultShortcut}</code>){/if}
      if your preferred shortcut cannot register.
    </p>
    <div class="settings-action-row">
      <Button variant="ghost" busy={restorePending} onclick={onrestore} data-testid="settings-restore-shortcut">
        {restorePending ? "Restoring…" : "Restore default shortcut"}
      </Button>
    </div>
  </div>
</SectionShell>
