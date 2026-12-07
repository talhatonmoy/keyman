<script lang="ts">
  // First-run setup: master password + confirmation. Mirrors the Swift
  // CreateVaultView (password confirmation, ≥8 chars). ui-ux-quality: inline
  // blur validation, show/hide toggles, first-invalid-field focus.
  import BrandMark from "../../lib/ui/BrandMark.svelte";
  import Icon from "../../lib/ui/Icon.svelte";
  import Button from "../../lib/ui/Button.svelte";
  import VaultShell from "./VaultShell.svelte";

  let password = $state("");
  let confirmPassword = $state("");
  let showPassword = $state(false);
  let showConfirm = $state(false);
  let passwordTouched = $state(false);
  let confirmTouched = $state(false);
  let submitted = $state(false);
  let busy = $state(false);

  const tooShort = $derived(password.length > 0 && password.length < 8);
  const canCreate = $derived(
    password.length >= 8 && password === confirmPassword
  );

  // Errors are only surfaced once a field has been blurred (or submit was
  // attempted) so the form never nags while the user is still typing.
  const passwordError = $derived(
    passwordTouched && password.length > 0 && password.length < 8
      ? "Use at least 8 characters."
      : null
  );
  const confirmError = $derived(
    (confirmTouched || submitted) && password !== confirmPassword
      ? "Passwords do not match."
      : null
  );

  async function submit(e: SubmitEvent) {
    e.preventDefault();
    if (busy) return;
    submitted = true;
    passwordTouched = true;
    confirmTouched = true;
    if (password.length < 8) {
      document.querySelector<HTMLElement>('[data-testid="create-password"]')?.focus();
      return;
    }
    if (password !== confirmPassword) {
      document.querySelector<HTMLElement>('[data-testid="create-confirm"]')?.focus();
      return;
    }
    if (canCreate) {
      busy = true;
      try {
        await oncreate(password);
      } finally {
        busy = false;
      }
    }
  }

  let { oncreate }: { oncreate: (pw: string) => void | Promise<void> } = $props();
</script>

<VaultShell>
<form class="panel auth-card" onsubmit={submit}>
  <div class="auth-brand"><BrandMark size={26} /><span class="auth-brand-name">KeyMan</span></div>
  <div class="panel-heading">
    <h2>Create your vault</h2>
    <p class="hint">One master password protects everything you store here.</p>
  </div>
  <p class="form-note">
    Use at least 8 characters. KeyMan cannot recover this password for you, so keep your recovery phrase safe.
  </p>
  <label>
    Master password
    <div class="secret-field">
      <input
        type={showPassword ? "text" : "password"}
        bind:value={password}
        onblur={() => (passwordTouched = true)}
        autocomplete="new-password"
        aria-invalid={passwordError ? "true" : undefined}
        aria-describedby={passwordError ? "create-password-error" : undefined}
        data-testid="create-password"
      />
      <button
        type="button"
        class="secret-toggle"
        onclick={() => (showPassword = !showPassword)}
        aria-label={showPassword ? "Hide master password" : "Show master password"}
        aria-pressed={showPassword}
        data-testid="create-toggle-password"
      >
        <Icon name={showPassword ? "eye-off" : "eye"} size={16} />
      </button>
    </div>
  </label>
  {#if passwordError}
    <p class="field-error" id="create-password-error" role="alert" data-testid="create-too-short">
      <Icon name="alert" size={14} />
      {passwordError}
    </p>
  {/if}
  <label>
    Confirm password
    <div class="secret-field">
      <input
        type={showConfirm ? "text" : "password"}
        bind:value={confirmPassword}
        onblur={() => (confirmTouched = true)}
        autocomplete="new-password"
        aria-invalid={confirmError ? "true" : undefined}
        aria-describedby={confirmError ? "create-confirm-error" : undefined}
        data-testid="create-confirm"
      />
      <button
        type="button"
        class="secret-toggle"
        onclick={() => (showConfirm = !showConfirm)}
        aria-label={showConfirm ? "Hide confirmation" : "Show confirmation"}
        aria-pressed={showConfirm}
        data-testid="create-toggle-confirm"
      >
        <Icon name={showConfirm ? "eye-off" : "eye"} size={16} />
      </button>
    </div>
  </label>
  {#if confirmError}
    <p
      class="field-error"
      id="create-confirm-error"
      role="alert"
      data-testid="create-mismatch"
    >
      <Icon name="alert" size={14} />
      {confirmError}
    </p>
  {/if}
  <!-- The button stays enabled so submitting reveals *why* the form is
       invalid (with focus moved to the first invalid field) instead of a
       dead control. -->
  <Button type="submit" variant="primary" {busy} data-testid="create-submit">
    {busy ? "Creating vault…" : "Create vault"}
  </Button>
</form>
</VaultShell>
