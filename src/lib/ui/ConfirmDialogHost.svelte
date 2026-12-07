<script lang="ts">
  // Host for the shared confirmation dialog: renders the pending request and
  // resolves the promise held by `confirmDialog()`.
  import { confirmRequest, resolveConfirm } from "./confirm";
  import ConfirmDialog from "./ConfirmDialog.svelte";
</script>

{#if $confirmRequest}
  <ConfirmDialog
    title={$confirmRequest.title}
    message={$confirmRequest.message}
    confirmLabel={$confirmRequest.confirmLabel}
    cancelLabel={$confirmRequest.cancelLabel}
    danger={$confirmRequest.danger}
    extraActions={$confirmRequest.extraActions}
    onconfirm={(value) => resolveConfirm(value)}
    oncancel={() => resolveConfirm(null)}
  />
{/if}
