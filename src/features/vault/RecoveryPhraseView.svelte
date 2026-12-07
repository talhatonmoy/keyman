<script lang="ts">
  // One-time recovery phrase display (task 3.2): shown exactly once at
  // first-run setup; the app never displays it again.
  // ui-ux-quality: numbered words, a copy affordance with masked feedback,
  // and an explicit acknowledgement gate before continuing.
  import { copyPlainText } from "../../lib/api";
  import { pushToast } from "../../lib/ui/toasts";
  import BrandMark from "../../lib/ui/BrandMark.svelte";
  import Icon from "../../lib/ui/Icon.svelte";
  import Button from "../../lib/ui/Button.svelte";
  import VaultShell from "./VaultShell.svelte";

  let acknowledged = $state(false);
  let copied = $state(false);
  let copying = $state(false);
  let { words, ondone }: { words: string[]; ondone: () => void } = $props();

  async function copyPhrase() {
    if (copying) return;
    copying = true;
    try {
      await copyPlainText(words.join(" "));
      copied = true;
      // The clipboard now holds the phrase — say so without echoing it.
      pushToast("Recovery phrase copied to the clipboard. Store it somewhere safe.");
    } catch (e) {
      pushToast(`${String(e)} — store the phrase manually instead.`, "error");
    } finally {
      copying = false;
    }
  }
</script>

<VaultShell>
<div class="panel auth-card">
  <div class="auth-brand"><BrandMark size={26} /><span class="auth-brand-name">KeyMan</span></div>
  <div class="panel-heading">
    <h2>Keep your recovery phrase safe</h2>
    <p class="hint">This is your independent way back into the vault.</p>
  </div>
  <p class="form-note">
    Write these 12 words down and keep them offline. They are shown
    <strong>this one time only</strong> and can recover your vault if you forget your password.
  </p>
  <ol class="word-list" data-testid="recovery-phrase">
    {#each words as word, i}
      <li><span class="word-index">{i + 1}</span> {word}</li>
    {/each}
  </ol>
  <div class="row">
    <Button variant="secondary" busy={copying} onclick={copyPhrase} data-testid="recovery-copy">
      <Icon name="copy" size={14} />
      {copying ? "Copying…" : copied ? "Copied" : "Copy phrase"}
    </Button>
  </div>
  <label class="ack">
    <input type="checkbox" bind:checked={acknowledged} data-testid="recovery-ack" />
    I have written the phrase down somewhere safe
  </label>
  <Button variant="primary" disabled={!acknowledged} onclick={ondone} data-testid="recovery-continue">
    Continue to my vault
  </Button>
</div>
</VaultShell>
