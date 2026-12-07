<script lang="ts">
  import Button from "../../lib/ui/Button.svelte";
  import SectionShell from "./SectionShell.svelte";
  import OperationFeedback from "./OperationFeedback.svelte";
  import type { OperationFeedback as Feedback } from "./types";

  let {
    categories = $bindable(),
    pending,
    feedback,
    onsave,
    onback,
  }: {
    categories: string;
    pending: boolean;
    feedback: Feedback;
    onsave: () => void;
    onback: () => void;
  } = $props();
</script>

<SectionShell
  title="Categories"
  description="Your own category labels."
  {onback}
>
  <div class="settings-control-group">
    <label for="settings-categories">Custom categories</label>
    <input
      id="settings-categories"
      bind:value={categories}
      disabled={pending}
      placeholder="Infrastructure, Personal, Clients"
      aria-describedby="settings-categories-help"
      data-testid="settings-categories"
    />
    <p id="settings-categories-help" class="hint">Separate category names with commas. Built-in categories remain available.</p>
    <div class="settings-action-row">
      <Button variant="primary" busy={pending} onclick={onsave} data-testid="settings-save-categories">
        {pending ? "Saving categories…" : "Save categories"}
      </Button>
    </div>
    <OperationFeedback operation="categories" {feedback} />
  </div>
</SectionShell>
