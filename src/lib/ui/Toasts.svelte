<script lang="ts">
  // Live region for transient feedback (ui-ux-quality). The region itself is
  // polite so screen readers announce new toasts without interrupting the
  // user; individual error toasts carry `role="alert"` for immediacy.
  import { toasts, dismissToast } from "./toasts";
  import Icon from "./Icon.svelte";
</script>

<div class="toast-region" aria-live="polite" aria-atomic="false" data-testid="toast-region">
  {#each $toasts as toast (toast.id)}
    <div
      class="toast toast-{toast.kind}"
      class:toast-error={toast.kind === "error"}
      class:toast-success={toast.kind === "success"}
      role={toast.kind === "error" ? "alert" : "status"}
      data-testid={`toast-${toast.id}`}
    >
      <span class="toast-icon">
        <Icon name={toast.kind === "error" ? "alert" : toast.kind === "success" ? "check" : "info"} size={16} />
      </span>
      <span class="toast-text">{toast.message}</span>
      <button
        type="button"
        class="toast-dismiss"
        onclick={() => dismissToast(toast.id)}
        aria-label="Dismiss notification"
        data-testid={`toast-dismiss-${toast.id}`}
      >
        <Icon name="close" size={14} />
      </button>
    </div>
  {/each}
</div>
