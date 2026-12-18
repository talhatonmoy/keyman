<script lang="ts">
  // Password unlock + 12-word recovery entry (task 3.2), with ui-ux-quality
  // form affordances: inline field error, show/hide toggle, busy feedback.
  import BrandMark from "../../lib/ui/BrandMark.svelte";
  import Icon from "../../lib/ui/Icon.svelte";
  import Button from "../../lib/ui/Button.svelte";
  import VaultShell from "./VaultShell.svelte";

  let password = $state("");
  let recoveryMode = $state(false);
  // 12 recovery word inputs.
  let words = $state(Array.from({ length: 12 }, () => ""));
  let busy = $state(false);
  let showPassword = $state(false);
  let passwordTouched = $state(false);
  let remember = $state(false);

  let {
    onunlock,
    onrecover,
    error = null,
    onswitch = () => {},
  }: {
    onunlock: (pw: string, remember?: boolean) => void | Promise<void>;
    onrecover: (words: string[]) => void | Promise<void>;
    /** Inline error shown next to the field, with a recovery path. */
    error?: string | null;
    onswitch?: () => void;
  } = $props();

  const recoveryComplete = $derived(words.every((w) => w.trim().length > 0));

  function switchToRecovery() {
    onswitch();
    recoveryMode = true;
  }

  function switchToPassword() {
    onswitch();
    recoveryMode = false;
  }

  async function submitPassword(e: SubmitEvent) {
    e.preventDefault();
    if (!password || busy) return;
    busy = true;
    try {
      await onunlock(password, remember);
    } finally {
      busy = false;
    }
  }

  async function submitRecovery(e: SubmitEvent) {
    e.preventDefault();
    if (!recoveryComplete || busy) return;
    busy = true;
    try {
      await onrecover(words.map((w) => w.trim()));
    } finally {
      busy = false;
    }
  }
</script>

<VaultShell>
{#if !recoveryMode}
  <form class="panel auth-card" onsubmit={submitPassword}>
    <div class="auth-brand"><BrandMark size={26} /><span class="auth-brand-name">KeyMan</span></div>
    <div class="panel-heading">
      <h2>Unlock KeyMan</h2>
      <p class="hint">Your credentials are one master password away.</p>
    </div>
    <label>
      Master password
      <div class="secret-field">
        <input
          type={showPassword ? "text" : "password"}
          bind:value={password}
          onblur={() => (passwordTouched = true)}
          autocomplete="current-password"
          aria-invalid={error ? "true" : undefined}
          aria-describedby={error ? "unlock-error" : undefined}
          data-testid="unlock-password"
        />
        <button
          type="button"
          class="secret-toggle"
          onclick={() => (showPassword = !showPassword)}
          aria-label={showPassword ? "Hide password" : "Show password"}
          aria-pressed={showPassword}
          data-testid="unlock-toggle-password"
        >
          <Icon name={showPassword ? "eye-off" : "eye"} size={16} />
        </button>
      </div>
    </label>
    <label class="inline remember-password">
      <input type="checkbox" bind:checked={remember} data-testid="unlock-remember" />
      Remember master password on this device
    </label>
    {#if error}
      <p class="field-error" id="unlock-error" role="alert" data-testid="unlock-error">
        <Icon name="alert" size={14} />
        {error}
      </p>
    {/if}
    <Button type="submit" variant="primary" disabled={!password} {busy} data-testid="unlock-submit">
      {busy ? "Unlocking…" : "Unlock vault"}
    </Button>
    <button
      type="button"
      class="ghost"
      data-testid="unlock-recovery-switch"
      onclick={switchToRecovery}
    >
      Use recovery phrase
    </button>
  </form>
{:else}
  <form class="panel auth-card recovery-entry" onsubmit={submitRecovery}>
    <div class="auth-brand"><BrandMark size={26} /><span class="auth-brand-name">KeyMan</span></div>
    <div class="panel-heading">
      <h2>Restore with recovery phrase</h2>
      <p class="hint">Enter all 12 words in their original order.</p>
    </div>
    <div class="word-grid">
      {#each words as _, i}
        <label class="word-cell">
          <span class="word-index">{i + 1}</span>
          <input
            bind:value={words[i]}
            autocomplete="off"
            spellcheck="false"
            aria-label={`Recovery word ${i + 1}`}
            data-testid={`recovery-word-${i}`}
          />
        </label>
      {/each}
    </div>
    {#if error}
      <p class="field-error" role="alert" data-testid="recovery-error">
        <Icon name="alert" size={14} />
        {error}
      </p>
    {/if}
    <Button type="submit" variant="primary" disabled={!recoveryComplete} {busy} data-testid="recovery-submit">
      {busy ? "Recovering…" : "Recover vault"}
    </Button>
    <button type="button" class="ghost" onclick={switchToPassword} data-testid="recovery-back">
      Back to password
    </button>
  </form>
{/if}
</VaultShell>
