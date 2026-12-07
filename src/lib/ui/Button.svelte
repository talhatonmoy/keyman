<script lang="ts">
  import type { HTMLButtonAttributes } from "svelte/elements";
  import type { Snippet } from "svelte";

  let {
    children,
    variant = "secondary",
    busy = false,
    disabled = false,
    type = "button",
    class: className = "",
    ...rest
  }: HTMLButtonAttributes & {
    children?: Snippet;
    variant?: "primary" | "secondary" | "ghost" | "danger";
    busy?: boolean;
  } = $props();
</script>

<button
  {...rest}
  {type}
  class="km-button {className}"
  data-variant={variant}
  disabled={disabled || busy}
  aria-busy={busy || undefined}
>
  {#if busy}<span class="km-spinner" aria-hidden="true"></span>{/if}
  {@render children?.()}
</button>
