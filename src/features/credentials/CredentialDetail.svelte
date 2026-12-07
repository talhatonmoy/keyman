<script lang="ts">
  import { onDestroy, onMount } from "svelte";
  import { copyItemSecret, copyKey, copyPlainText, openBaseUrl, testModel, totpStatus, type CredentialPublicDetails } from "../../lib/api";
  import Button from "../../lib/ui/Button.svelte";
  import Icon from "../../lib/ui/Icon.svelte";
  import { pushToast } from "../../lib/ui/toasts";

  let {
    item,
    selectionMissing = false,
    onback,
    onadd,
    onedit,
    ondelete,
    onfavorite,
    favoritePending = false,
    deletePending = false,
  }: {
    item: CredentialPublicDetails | null;
    selectionMissing?: boolean;
    onback: () => void;
    onadd: () => void;
    onedit: (item: CredentialPublicDetails) => void;
    ondelete: (item: CredentialPublicDetails) => Promise<void>;
    onfavorite: (item: CredentialPublicDetails) => Promise<void>;
    favoritePending?: boolean;
    deletePending?: boolean;
  } = $props();

  type TestState = { status: "testing" | "ok" | "failed" | "unavailable"; message: string };
  type Totp = { code: string; remainingSeconds: number };
  let testStates = $state(new Map<string, TestState>());
  let selectedTestKeys = $state<Record<string, string>>({});
  let totpByItem = $state<Record<string, Totp | null>>({});
  let actionError = $state<string | null>(null);
  let pending = $state(new Set<string>());
  let timer: ReturnType<typeof setInterval> | null = null;

  async function run(action: string, operation: () => Promise<void>) {
    if (pending.has(action)) return;
    pending.add(action);
    pending = new Set(pending);
    actionError = null;
    try {
      await operation();
    } catch (error) {
      actionError = `${String(error)} — try again or edit the credential.`;
      pushToast(actionError, "error");
    } finally {
      pending.delete(action);
      pending = new Set(pending);
    }
  }

  async function refreshTotp(id: string) {
    try {
      totpByItem[id] = await totpStatus(id);
    } catch {
      totpByItem[id] = null;
    }
  }

  $effect(() => {
    const id = item?.id;
    if (id) void refreshTotp(id);
  });

  onMount(() => {
    timer = setInterval(() => {
      const id = item?.id;
      if (id) void refreshTotp(id);
    }, 1000);
  });
  onDestroy(() => { if (timer) clearInterval(timer); });

  function testDisabled(credential: CredentialPublicDetails, model: string) {
    if (!model.trim()) return "Set a model first";
    if (!credential.baseUrl) return "Set a base URL first";
    if (!credential.keys.length) return "Add an API key first";
    return null;
  }

  async function handleTest(credential: CredentialPublicDetails, model: string) {
    const keyId = selectedTestKeys[credential.id] ?? credential.keys[0]?.id;
    const triple = `${credential.id}|${keyId}|${model}`;
    if (!keyId || !credential.baseUrl || testStates.get(triple)?.status === "testing") return;
    testStates.set(triple, { status: "testing", message: "Testing…" });
    testStates = new Map(testStates);
    try {
      await testModel(credential.id, keyId, model);
      testStates.set(triple, { status: "ok", message: "Works" });
    } catch (error) {
      testStates.set(triple, { status: "failed", message: String(error) });
    }
    testStates = new Map(testStates);
  }
</script>

<section class="credential-detail" aria-label="Credential details">
{#if item}
  <header class="detail-header">
    <div class="detail-head">
      <button class="detail-back icon-button ghost" aria-label="Back to credentials" data-testid="detail-back" onclick={onback}>
        <Icon name="chevron-right" size={18} />
      </button>
      <div class="detail-identity">
        <p class="eyebrow">{item.kind}</p>
        <h2 class="detail-title" title={item.title}>{item.title}</h2>
        {#if item.account}<p class="detail-account" title={item.account}>{item.account}</p>{/if}
      </div>
    </div>
    <div class="detail-actions">
      <button
        class="icon-button ghost favorite-action"
        aria-label={item.isFavorite ? "Remove from favorites" : "Add to favorites"}
        aria-pressed={item.isFavorite}
        disabled={favoritePending}
        onclick={() => onfavorite(item)}
        data-testid={`favorite-${item.id}`}
        title={item.isFavorite ? "Remove from favorites" : "Add to favorites"}
      ><Icon name={item.isFavorite ? "star-filled" : "star"} size={20} /></button>
      <Button variant="primary" aria-label="Edit credential" data-testid={`edit-${item.id}`} title="Edit credential" onclick={() => onedit(item)}>
        <Icon name="edit" size={17} />
        <span class="detail-action-label">Edit credential</span>
      </Button>
      <Button variant="danger" busy={deletePending} aria-label="Delete credential" data-testid={`delete-${item.id}`} title="Delete credential" onclick={() => ondelete(item)}>
        <Icon name="trash" size={15} />
        <span class="detail-action-label">Delete</span>
      </Button>
    </div>
  </header>

  <div class="detail-scroll" id={`details-${item.id}`} data-testid={`details-${item.id}`}>
    {#if actionError}<p class="detail-action-error field-error" role="alert">{actionError}</p>{/if}
    <section class="detail-group">
      <div class="detail-section-heading"><h3>Connection</h3></div>
      {#if item.baseUrl}
        <div class="detail-field">
          <span class="detail-label">Base URL</span>
          <code class="url">{item.baseUrl}</code>
          <div class="detail-field-actions">
            <Button variant="ghost" busy={pending.has(`url-${item.id}`)} onclick={() => run(`url-${item.id}`, async () => { await copyPlainText(item!.baseUrl!); pushToast("Copied base URL"); })} data-testid={`copy-url-${item.id}`}><Icon name="copy" size={14} /> Copy</Button>
            <Button variant="ghost" onclick={() => run(`open-${item.id}`, () => openBaseUrl(item!.baseUrl!))} data-testid={`open-url-${item.id}`}>Open</Button>
          </div>
        </div>
      {:else}<p class="muted">No base URL configured.</p>{/if}
      {#if item.account}<div class="detail-field"><span class="detail-label">Account</span><span>{item.account}</span></div>{/if}
    </section>

    <section class="detail-group">
      <div class="detail-section-heading"><h3>API Keys</h3><span>{item.keys.length} stored</span></div>
      {#if item.keys.length === 0}
        <div class="detail-inline-empty"><p data-testid={`no-keys-${item.id}`}>No key is stored for this credential.</p><Button variant="secondary" onclick={() => onedit(item)}>Add a key</Button></div>
      {:else}
        {#each item.keys as key}
          <div class="detail-field key-field">
            <div aria-label={`${key.label}, concealed`} data-testid={`key-${key.id}`}><span class="detail-label">{key.label}</span><span class="concealed" aria-hidden="true">••••••••••••</span></div>
            <Button variant="ghost" busy={pending.has(`key-${key.id}`)} onclick={() => run(`key-${key.id}`, async () => { await copyKey(item!.id, key.id); pushToast(`Copied ${key.label}`); })} data-testid={`copy-key-${key.id}`}><Icon name="copy" size={14} /> Copy</Button>
          </div>
        {/each}
        <label class="testkey-label">Test key
          <select bind:value={selectedTestKeys[item.id]} data-testid={`testkey-${item.id}`} aria-label="Key used for model tests">
            {#each item.keys as key}<option value={key.id}>{key.label}</option>{/each}
          </select>
        </label>
      {/if}
    </section>

    <section class="detail-group">
      <div class="detail-section-heading"><h3>Models</h3></div>
      {#if item.models.length === 0}<p class="muted">No models configured.</p>{:else}
        {#each item.models as model}
          {@const keyId = selectedTestKeys[item.id] ?? item.keys[0]?.id}
          {@const triple = `${item.id}|${keyId}|${model}`}
          {@const disabledReason = testDisabled(item, model)}
          {@const state = testStates.get(triple)}
          <div class="model-field">
            <div><span class="detail-label">{model}</span>{#if state?.message}<p class:model-error={state.status === "failed"} class="model-message">{state.message}</p>{/if}</div>
            {#if disabledReason}<span class="unavailable-note" data-testid={`test-disabled-${model}`}>{disabledReason}</span>{:else}
              <Button variant="ghost" busy={state?.status === "testing"} onclick={() => handleTest(item, model)} data-testid={`test-${model}`}>
                {#if state?.status === "ok"}<span class="status-mark status-ok"><Icon name="check" size={14} /> Works</span>
                {:else if state?.status === "failed"}<span class="status-mark status-fail"><Icon name="x" size={14} /> Retry</span>
                {:else}Test{/if}
              </Button>
            {/if}
          </div>
        {/each}
      {/if}
    </section>

    {#if totpByItem[item.id]}
      <section class="detail-group"><div class="detail-section-heading"><h3>One-time password</h3><span>Refreshes automatically</span></div><div class="totp-row"><code class="totp" data-testid="totp-code">{totpByItem[item.id]!.code}</code><span class="totp-countdown">{totpByItem[item.id]!.remainingSeconds}s</span></div></section>
    {/if}

    <section class="detail-group">
      <div class="detail-section-heading"><h3>Notes &amp; Tags</h3></div>
      {#if item.notes}<p class="notes" data-testid={`notes-${item.id}`}>{item.notes}</p>{:else}<p class="muted">No notes.</p>{/if}
      {#if item.tags.length}<div class="row">{#each item.tags as tag}<span class="chip tag" data-testid={`chip-${tag}`}>#{tag}</span>{/each}</div>{/if}
    </section>

    <div class="detail-footer-actions">
      <Button variant="secondary" busy={pending.has(`item-${item.id}`)} onclick={() => run(`item-${item.id}`, async () => { await copyItemSecret(item!.id); pushToast(`Copied “${item!.title}”`); })} data-testid={`copy-item-${item.id}`}><Icon name="copy" size={14} /> Copy primary secret</Button>
    </div>
  </div>
{:else}
  <div class="detail-empty">
    <span class="detail-empty-icon"><Icon name={selectionMissing ? "search" : "inbox"} size={28} /></span>
    <h2>{selectionMissing ? "This credential is filtered out" : "Select a credential"}</h2>
    <p>{selectionMissing ? "Clear filters or choose another visible item to see its details." : "Choose an item from the list to see its connection, keys, and actions."}</p>
    <Button variant="primary" onclick={onadd} data-testid="detail-add-button">Add credential</Button>
  </div>
{/if}
</section>
