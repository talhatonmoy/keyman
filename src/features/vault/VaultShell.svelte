<script lang="ts">
  // Vault lifecycle stage (light-native-revamp): a single centered task
  // column — no brand panel, hero copy, or assurance art. Each lifecycle
  // view supplies its own plain task heading, form, and actions.
  import type { Snippet } from "svelte";
  let { children }: { children: Snippet } = $props();
</script>

<main class="auth-stage">{@render children()}</main>
