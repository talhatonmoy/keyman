<script lang="ts">
  import { secondarySummary, type CredentialPublicDetails } from "../../lib/api";
  import Button from "../../lib/ui/Button.svelte";
  import Icon from "../../lib/ui/Icon.svelte";

  let {
    items,
    selectedId,
    loading = false,
    emptyVault = false,
    onselect,
    onadd,
    onclearfilters,
  }: {
    items: CredentialPublicDetails[];
    selectedId: string | null;
    loading?: boolean;
    emptyVault?: boolean;
    onselect: (item: CredentialPublicDetails) => void;
    onadd: () => void;
    onclearfilters: () => void;
  } = $props();
</script>

<main class="list credential-list" id="credential-list" data-testid="credential-list" aria-label="Saved credentials">
  <div class="list-heading"><h2>All credentials</h2><span>{items.length}</span></div>
  {#if loading}
    <div class="list-loading" data-testid="list-loading" role="status"><span class="km-spinner"></span><p>Loading your vault…</p></div>
  {:else if items.length === 0}
    {#if emptyVault}
      <div class="empty-state" data-testid="empty-vault"><span class="empty-icon"><Icon name="lock" size={32} /></span><h2>Your vault is empty</h2><p>Add a credential and it will appear here.</p><Button variant="primary" onclick={onadd} data-testid="empty-add-button"><Icon name="plus" size={16} /> Add your first credential</Button></div>
    {:else}
      <div class="empty-state" data-testid="empty-filtered"><span class="empty-icon"><Icon name="search" size={32} /></span><h2>No credentials match</h2><p>Try another search or clear the filters to see your full vault.</p><Button variant="secondary" onclick={onclearfilters} data-testid="empty-clear-filters"><Icon name="close" size={16} /> Clear filters</Button></div>
    {/if}
  {:else}
    <div class="credential-rows">
    {#each items as item, index (item.id)}
      {@const selected = selectedId === item.id}
      <article class="credential-row" class:selected data-testid={`card-${item.id}`}>
        <button
          class="card-summary"
          aria-expanded={selected ? "true" : "false"}
          aria-controls={selected ? `details-${item.id}` : undefined}
          aria-label={`${selected ? "Hide" : "Show"} details: ${item.title}, ${secondarySummary(item)}`}
          data-testid={`card-toggle-${item.id}`}
          onclick={() => onselect(item)}
        >
          <span class="credential-type-mark" aria-hidden="true">{item.kind === "API Keys" ? "AK" : item.kind === "Passwords" ? "PW" : "NT"}</span>
          <span class="credential-summary-copy">
            <span class="credential-title-line"><strong class="card-title">{item.title}</strong>{#if item.isFavorite}<span class="fav"><Icon name="star-filled" size={14} label="Favorite" /></span>{/if}</span>
            <span class="credential-subtitle">{item.account || secondarySummary(item) || item.kind}</span>
            <span class="credential-meta"><span>{item.kind}</span>{#if item.keys.length}<span>{item.keys.length} {item.keys.length === 1 ? "key" : "keys"}</span>{/if}</span>
          </span>
          <span class="row-end">{#if index < 9}<kbd class="quickcopy-hint" aria-label={`Quick copy shortcut ${index + 1}`}>⌘{index + 1}</kbd>{/if}<span class="chevron" class:open={selected} aria-hidden="true"><Icon name="chevron-right" size={16} /></span></span>
        </button>
      </article>
    {/each}
    </div>
  {/if}
</main>
