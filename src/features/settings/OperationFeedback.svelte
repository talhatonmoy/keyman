<script lang="ts">
  import Icon from "../../lib/ui/Icon.svelte";
  import type { OperationFeedback } from "./types";

  let {
    operation,
    feedback,
  }: {
    operation: string;
    feedback: OperationFeedback;
  } = $props();
</script>

<div class="settings-operation-feedback" aria-live="polite">
  {#if feedback.success}
    <p class="ok-status" role="status" data-testid={`settings-${operation}-status`}>
      <Icon name="check" size={14} />
      <span>{feedback.success}</span>
    </p>
  {/if}
  {#if feedback.error}
    <p class="field-error" role="alert" data-testid={`settings-${operation}-error`}>
      <Icon name="alert" size={14} />
      <span>{feedback.error}</span>
    </p>
  {/if}
</div>
