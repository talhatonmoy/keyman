<script lang="ts">
  import Button from "../../lib/ui/Button.svelte";
  import SectionShell from "./SectionShell.svelte";
  import OperationFeedback from "./OperationFeedback.svelte";
  import type { VaultSettings } from "../../lib/api";
  import type { OperationFeedback as Feedback } from "./types";

  let {
    settings,
    autostart,
    autostartAvailable,
    themePending,
    autostartPending,
    themeFeedback,
    autostartFeedback,
    ontheme,
    onautostart,
    onretryautostart,
    onback,
  }: {
    settings: VaultSettings;
    autostart: boolean;
    autostartAvailable: boolean;
    themePending: boolean;
    autostartPending: boolean;
    themeFeedback: Feedback;
    autostartFeedback: Feedback;
    ontheme: (value: string) => void;
    onautostart: (value: boolean) => void | Promise<void>;
    onretryautostart: () => void;
    onback: () => void;
  } = $props();
</script>

<SectionShell
  title="Appearance"
  description="Theme and start-at-login."
  {onback}
>
  <div class="settings-control-group">
    <label for="settings-theme">Theme</label>
    <select
      id="settings-theme"
      value={settings.themeMode}
      disabled={themePending}
      aria-busy={themePending || undefined}
      onchange={(event) => ontheme(event.currentTarget.value)}
      data-testid="settings-theme"
    >
      <option value="System">System</option>
      <option value="Light">Light</option>
      <option value="Dark">Dark</option>
    </select>
    <p class="hint">Theme changes apply immediately and are saved for your next session.</p>
    <OperationFeedback operation="theme" feedback={themeFeedback} />
  </div>

  <div class="settings-control-group">
    <label class="inline" for="settings-autostart">
      <input
        id="settings-autostart"
        type="checkbox"
        checked={autostart}
        disabled={autostartPending || !autostartAvailable}
        onchange={(event) => {
          const input = event.currentTarget;
          onautostart(input.checked);
          // The native result, not the DOM toggle, is the source of truth.
          input.checked = autostart;
        }}
        data-testid="settings-autostart"
      />
      Start at login
    </label>
    <p class="hint">KeyMan remains available from the tray after its window is closed.</p>
    {#if !autostartAvailable && !autostartPending}
      <Button variant="ghost" onclick={onretryautostart}>Retry system check</Button>
    {/if}
    <OperationFeedback operation="autostart" feedback={autostartFeedback} />
  </div>
</SectionShell>
