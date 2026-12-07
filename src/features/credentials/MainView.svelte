<script lang="ts">
  import { onMount, tick } from "svelte";
  import { copyItemSecret, deleteCredential, filterDetails, getSettings, listPublicDetails, saveCredentialEditor, sortDetails, toggleFavorite, type CredentialPublicDetails, type SortOrder } from "../../lib/api";
  import BrandMark from "../../lib/ui/BrandMark.svelte";
  import Button from "../../lib/ui/Button.svelte";
  import { confirmDialog } from "../../lib/ui/confirm";
  import Icon from "../../lib/ui/Icon.svelte";
  import { loadSidebarCollapsed, saveSidebarCollapsed } from "../../lib/ui/sidebar";
  import { pushToast } from "../../lib/ui/toasts";
  import { applyTheme } from "../../lib/ui/theme";
  import CredentialDetail from "./CredentialDetail.svelte";
  import CredentialList from "./CredentialList.svelte";
  import EditorView from "./EditorView.svelte";
  import { selectedCredentialId } from "./selection";

  let {
    details = $bindable([]),
    onlock,
    onsettings,
  }: {
    details?: CredentialPublicDetails[];
    onlock: () => void;
    onsettings: () => void;
  } = $props();

  let searchText = $state("");
  let category: string | null = $state(null);
  let tagFilter: string | null = $state(null);
  let sortOrder: SortOrder = $state("updatedAtDesc");
  let selectedId = $state<string | null>(null);
  let detailOpen = $state(false);
  let viewportWidth = $state(1024);
  let editorOpen = $state(false);
  let editing: CredentialPublicDetails | null = $state(null);
  let settings: Awaited<ReturnType<typeof getSettings>> | null = $state(null);
  let loading = $state(true);
  let loadError = $state<string | null>(null);
  let deleting = $state(new Set<string>());
  let favoriting = $state(new Set<string>());
  // workspace-layout: the sidebar starts collapsed (icon rail) and the user's
  // choice is persisted across launches.
  let sidebarCollapsed = $state(loadSidebarCollapsed());

  $effect(() => { saveSidebarCollapsed(sidebarCollapsed); });

  function toggleSidebar() {
    sidebarCollapsed = !sidebarCollapsed;
    // Keep focus on the toggle after activation so keyboard users don't
    // lose their place when the rail reflows.
    document.querySelector<HTMLElement>('[data-testid="sidebar-toggle"]')?.focus();
  }

  const narrow = $derived(viewportWidth < 880);
  const categories = $derived.by(() => {
    const counts = new Map<string, number>();
    for (const item of details) counts.set(item.kind, (counts.get(item.kind) ?? 0) + 1);
    return [...counts.entries()];
  });
  const tags = $derived([...new Set(details.flatMap((item) => item.tags))].sort());
  const visible = $derived(sortDetails(filterDetails(details, { search: searchText, category, tag: tagFilter }), sortOrder));
  const selectedItem = $derived.by(() => {
    const id = selectedCredentialId(visible.map((item) => item.id), selectedId);
    return visible.find((item) => item.id === id) ?? null;
  });
  const hasFilters = $derived(searchText.trim() !== "" || category !== null || tagFilter !== null);

  async function reload() {
    loadError = null;
    try {
      const [nextDetails, nextSettings] = await Promise.all([listPublicDetails(), getSettings()]);
      details = nextDetails;
      settings = nextSettings;
      applyTheme(nextSettings.themeMode);
    } catch (error) {
      loadError = `${String(error)} — unlock again or retry loading your vault.`;
      throw error;
    } finally {
      loading = false;
    }
  }

  onMount(() => { void reload().catch((error) => pushToast(loadError ?? String(error), "error")); });

  async function select(item: CredentialPublicDetails) {
    if (selectedId === item.id && detailOpen && !narrow) {
      selectedId = null;
      detailOpen = false;
      return;
    }
    selectedId = item.id;
    detailOpen = true;
    if (narrow) {
      await tick();
      document.querySelector<HTMLElement>('[data-testid="detail-back"]')?.focus();
    }
  }

  async function backToList() {
    detailOpen = false;
    await tick();
    if (selectedId) document.querySelector<HTMLElement>(`[data-testid="card-toggle-${selectedId}"]`)?.focus();
  }

  function openEditor(item: CredentialPublicDetails | null) {
    editing = item;
    editorOpen = true;
  }

  function clearFilters() {
    searchText = "";
    category = null;
    tagFilter = null;
  }

  function feedback(error: unknown) {
    pushToast(`${String(error)} — try again.`, "error");
  }

  async function handleDelete(item: CredentialPublicDetails) {
    if (deleting.has(item.id)) return;
    const choice = await confirmDialog({ title: "Delete credential?", message: `“${item.title}” will be permanently removed from your vault. This cannot be undone.`, confirmLabel: "Delete", cancelLabel: "Cancel", danger: true });
    if (choice !== "confirm") return;
    deleting.add(item.id);
    deleting = new Set(deleting);
    try {
      await deleteCredential(item.id);
      if (selectedId === item.id) { selectedId = null; detailOpen = false; }
      await reload();
      pushToast("Deleted");
    } catch (error) {
      feedback(error);
    } finally {
      deleting.delete(item.id);
      deleting = new Set(deleting);
    }
  }

  async function handleFavorite(item: CredentialPublicDetails) {
    if (favoriting.has(item.id)) return;
    favoriting.add(item.id);
    favoriting = new Set(favoriting);
    try {
      await toggleFavorite(item.id);
      await reload();
      pushToast(item.isFavorite ? "Removed from favorites" : "Added to favorites");
    } catch (error) {
      feedback(error);
    } finally {
      favoriting.delete(item.id);
      favoriting = new Set(favoriting);
    }
  }

  async function handleEditorSaved() {
    editorOpen = false;
    editing = null;
    try {
      await reload();
      pushToast("Saved");
    } catch {
      pushToast("Saved, but the list could not refresh. Reopen the vault to see the latest data.", "error");
    }
  }

  function handleKeydown(event: KeyboardEvent) {
    if (editorOpen) return;
    const active = document.activeElement as HTMLElement | null;
    if (active && (["INPUT", "TEXTAREA", "SELECT"].includes(active.tagName) || active.isContentEditable)) return;
    if (!(event.metaKey || event.ctrlKey) || !/^Digit[1-9]$/.test(event.code)) return;
    const item = visible[Number(event.code.slice(5)) - 1];
    if (!item) return;
    event.preventDefault();
    void copyItemSecret(item.id).then(() => pushToast(`Copied “${item.title}”`)).catch(feedback);
  }
</script>

<svelte:window bind:innerWidth={viewportWidth} onkeydown={handleKeydown} />

<div class="shell workspace-shell" class:sidebar-collapsed={sidebarCollapsed}>
  <aside class="workspace-sidebar" class:collapsed={sidebarCollapsed} id="workspace-sidebar" aria-label="Main navigation">
    <div class="sidebar-top">
      <div class="brand-lockup" title="KeyMan"><span class="brand-symbol"><BrandMark size={30} /></span><span class="brand-name">KeyMan</span></div>
      <button
        type="button"
        class="sidebar-toggle"
        onclick={toggleSidebar}
        aria-expanded={!sidebarCollapsed}
        aria-controls="workspace-sidebar"
        aria-label={sidebarCollapsed ? "Expand sidebar" : "Collapse sidebar"}
        title={sidebarCollapsed ? "Expand sidebar" : "Collapse sidebar"}
        data-testid="sidebar-toggle"
      ><Icon name="panel-left" size={18} /></button>
    </div>
    <nav class="workspace-nav" aria-label="Vault">
      <span class="workspace-nav-label">Workspace</span>
      <button class="workspace-nav-item active" aria-current="page" title={sidebarCollapsed ? "Credentials" : undefined} aria-label={sidebarCollapsed ? "Credentials" : undefined}><Icon name="inbox" size={18} /><span class="nav-item-label">Credentials</span><span class="nav-count">{details.length}</span></button>
      <button class="workspace-nav-item" onclick={onsettings} data-testid="settings-button" title={sidebarCollapsed ? "Settings" : undefined} aria-label={sidebarCollapsed ? "Settings" : undefined}><Icon name="settings" size={18} /><span class="nav-item-label">Settings</span></button>
    </nav>
    <div class="sidebar-bottom"><div class="vault-status" title={sidebarCollapsed ? "Vault unlocked" : undefined}><span class="vault-status-dot" aria-hidden="true"></span><div><strong>Vault unlocked</strong><span>Local &amp; encrypted</span></div></div><Button variant="ghost" onclick={onlock} data-testid="lock-button" aria-label="Lock vault"><Icon name="lock" size={16} /><span class="nav-item-label">Lock vault</span></Button></div>
  </aside>

  <section class="workspace-main">
    <header class="workspace-header"><div class="header-title-row"><div class="header-title-copy"><h1>Credentials</h1><p class="header-sub">{details.length} {details.length === 1 ? "item" : "items"}</p></div><Button variant="primary" onclick={() => openEditor(null)} data-testid="add-button"><Icon name="plus" size={17} /> Add credential</Button></div>
      <div class="workspace-controls">
        <div class="search-field"><Icon name="search" size={18} /><label class="visually-hidden" for="km-search">Search credentials</label><input id="km-search" class="search" aria-label="Search credentials" placeholder="Search by name, account, model, tag…" bind:value={searchText} data-testid="search-input" />{#if searchText}<button class="search-clear" aria-label="Clear search" onclick={() => (searchText = "")}><Icon name="close" size={14} /></button>{/if}</div>
        <label class="sort-control"><span class="visually-hidden">Sort credentials</span><select bind:value={sortOrder} data-testid="sort-select" aria-label="Sort order"><option value="updatedAtDesc">Recently updated</option><option value="nameAsc">Name A–Z</option><option value="nameDesc">Name Z–A</option><option value="createdAtDesc">Recently created</option><option value="mostUsed">Most used</option></select></label>
        <div class="filterbar" aria-label="Credential filters"><button class:active={category === null} aria-pressed={category === null} onclick={() => (category = null)} data-testid="filter-all">All <span>{details.length}</span></button>{#each categories as [name, count]}<button class:active={category === name} aria-pressed={category === name} onclick={() => (category = category === name ? null : name)} data-testid={`filter-${name}`}>{name} <span>{count}</span></button>{/each}{#if tags.length}<span class="filter-divider"></span><div class="tagbar" aria-label="Tags">{#each tags as tag}<button class="chip" class:active={tagFilter === tag} aria-pressed={tagFilter === tag} onclick={() => (tagFilter = tagFilter === tag ? null : tag)} data-testid={`tag-${tag}`}>#{tag}</button>{/each}</div>{/if}</div>
      </div>
    </header>
    {#if loadError}<div class="workspace-error" role="alert"><span>{loadError}</span><Button variant="secondary" onclick={() => reload().catch(feedback)}>Retry</Button></div>{/if}

    <div class="credential-master-detail" class:narrow class:detail-open={detailOpen}>
      <section class="credential-list-pane" aria-label="Credential list">
        <CredentialList items={visible} selectedId={selectedItem?.id ?? null} loading={loading && !loadError} emptyVault={details.length === 0 && !hasFilters} onselect={select} onadd={() => openEditor(null)} onclearfilters={clearFilters} />
      </section>
      <CredentialDetail item={selectedItem} selectionMissing={selectedId !== null && selectedItem === null} onback={backToList} onadd={() => openEditor(null)} onedit={openEditor} ondelete={handleDelete} onfavorite={handleFavorite} favoritePending={selectedItem ? favoriting.has(selectedItem.id) : false} deletePending={selectedItem ? deleting.has(selectedItem.id) : false} />
    </div>
  </section>
</div>

{#if editorOpen}<EditorView editing={editing} categories={settings?.customCategories ?? []} onsaved={handleEditorSaved} onclose={() => { editorOpen = false; editing = null; }} />{/if}
