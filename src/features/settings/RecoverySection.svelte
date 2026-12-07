<script lang="ts">
  import Button from "../../lib/ui/Button.svelte";
  import SectionShell from "./SectionShell.svelte";
  import OperationFeedback from "./OperationFeedback.svelte";
  import type { OperationFeedback as Feedback } from "./types";

  let {
    words,
    generatePending,
    copyPending,
    generateFeedback,
    copyFeedback,
    ongenerate,
    oncopy,
    ondone,
    onback,
  }: {
    words: string[];
    generatePending: boolean;
    copyPending: boolean;
    generateFeedback: Feedback;
    copyFeedback: Feedback;
    ongenerate: () => void;
    oncopy: () => void;
    ondone: () => void;
    onback: () => void;
  } = $props();
</script>

<SectionShell
  title="Recovery"
  description="Recovery phrase access."
  {onback}
>
  {#if words.length > 0}
    <div class="panel-nested settings-recovery-phrase">
      <p class="hint">Write these 12 words down in order. They are shown this one time only.</p>
      <ol class="word-list" data-testid="settings-recovery-words">
        {#each words as word}<li>{word}</li>{/each}
      </ol>
      <div class="settings-action-row">
        <Button variant="secondary" busy={copyPending} onclick={oncopy} data-testid="settings-copy-phrase">
          {copyPending ? "Copying…" : "Copy phrase"}
        </Button>
        <Button variant="primary" onclick={ondone} data-testid="settings-phrase-done">
          I wrote it down
        </Button>
      </div>
      <OperationFeedback operation="generate-phrase" feedback={generateFeedback} />
      <OperationFeedback operation="copy-phrase" feedback={copyFeedback} />
    </div>
  {:else}
    <div class="settings-control-group settings-sensitive-control">
      <h4>Replace any existing recovery phrase</h4>
      <p class="hint">Generating a phrase replaces the previous recovery method. Store the new phrase offline.</p>
      <div class="settings-action-row">
        <Button variant="danger" busy={generatePending} onclick={ongenerate} data-testid="settings-generate-phrase">
          {generatePending ? "Generating…" : "Generate recovery phrase"}
        </Button>
      </div>
      <OperationFeedback operation="generate-phrase" feedback={generateFeedback} />
    </div>
  {/if}
</SectionShell>
