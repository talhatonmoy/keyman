<script lang="ts">
  import type { Snippet } from "svelte";
  import Button from "../../lib/ui/Button.svelte";

  let {
    title,
    description,
    onback,
    children,
  }: {
    title: string;
    description: string;
    onback: () => void;
    children: Snippet;
  } = $props();
</script>

<section class="settings-detail" aria-labelledby="settings-section-title">
  <Button variant="ghost" class="settings-back" onclick={onback} data-testid="settings-back">
    Back to Settings
  </Button>
  <header class="settings-section-heading">
    <h3 id="settings-section-title">{title}</h3>
    <p>{description}</p>
  </header>
  <div class="settings-section-content">
    {@render children()}
  </div>
</section>
