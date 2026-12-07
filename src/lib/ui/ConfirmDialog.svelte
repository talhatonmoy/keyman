<script lang="ts">
  // Accessible confirmation dialog (ui-ux-quality): replaces native
  // `confirm()` for destructive and ambiguous actions. Focus-trapped,
  // labelled, Escape cancels, danger styling for destructive actions.
  import Icon from "./Icon.svelte";
  import { focusTrap } from "./focusTrap";
  import { pushEscapeHandler } from "./escapeStack";

  let {
    title,
    message,
    confirmLabel = "Confirm",
    cancelLabel = "Cancel",
    danger = false,
    extraActions = [],
    onconfirm,
    oncancel,
  }: {
    title: string;
    message: string;
    confirmLabel?: string;
    cancelLabel?: string;
    danger?: boolean;
    /** Additional choices rendered before the confirm action (e.g. "Merge"). */
    extraActions?: { label: string; value: string }[];
    onconfirm: (value: string) => void;
    oncancel: () => void;
  } = $props();

  let titleId = `confirm-title-${Math.random().toString(36).slice(2, 8)}`;
  let messageId = `confirm-message-${Math.random().toString(36).slice(2, 8)}`;

  function cancel() {
    oncancel();
  }

  // Only the topmost surface handles Escape (see escapeStack).
  $effect(() => pushEscapeHandler(() => cancel()));
</script>

<svelte:window onkeydown={() => {}} />

<div class="sheet-backdrop" data-testid="confirm-backdrop">
  <div
    class="confirm-dialog"
    role="alertdialog"
    aria-modal="true"
    aria-labelledby={titleId}
    aria-describedby={messageId}
    use:focusTrap={{ initialFocus: danger ? ".confirm-danger" : ".confirm-primary" }}
    data-testid="confirm-dialog"
  >
    <h2 id={titleId}>{title}</h2>
    <p id={messageId}>{message}</p>
    <div class="confirm-actions">
      <button
        type="button"
        class="confirm-secondary"
        onclick={cancel}
        data-testid="confirm-cancel"
      >
        {cancelLabel}
      </button>
      {#each extraActions as action (action.label)}
        <button
          type="button"
          class="confirm-secondary"
          onclick={() => onconfirm(action.value)}
          data-testid={`confirm-option-${action.value}`}
        >
          {action.label}
        </button>
      {/each}
      <button
        type="button"
        class={danger ? "confirm-danger" : "confirm-primary"}
        onclick={() => onconfirm("confirm")}
        data-testid="confirm-accept"
      >
        {confirmLabel}
      </button>
    </div>
  </div>
</div>
