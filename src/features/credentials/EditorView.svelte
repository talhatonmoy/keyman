<script lang="ts">
  // Credential editor (task 4.6): type, name, account, base URL, multi-model
  // rows, per-key rows (reference + new/replace with leave-empty-to-keep),
  // notes, favorite — web-native text editing in every field. Name is the
  // only required field; TOTP and tags are not editable here and stored
  // values survive saves (simplify-editor-optional-fields).
  // ui-ux-quality: focus trap, Escape with unsaved-change guard, in-app
  // duplicate-resolution dialog, inline validation, password show/hide.
  import { saveCredentialEditor, type EditorApiKeyRow } from "../../lib/api";
  import type { CredentialPublicDetails } from "../../lib/api";
  import { confirmDialog } from "../../lib/ui/confirm";
  import { focusTrap } from "../../lib/ui/focusTrap";
  import { pushEscapeHandler } from "../../lib/ui/escapeStack";
  import Icon from "../../lib/ui/Icon.svelte";
  import Button from "../../lib/ui/Button.svelte";

  let {
    editing,
    categories = [],
    onsaved,
    onclose,
  }: {
    editing: CredentialPublicDetails | null;
    categories?: string[];
    onsaved: () => void | Promise<void>;
    onclose: () => void;
  } = $props();

  // Row ids for Svelte keying.
  let rowSeq = 0;
  const newRowId = () => `r${++rowSeq}`;

  // The editor is keyed by parent open/close cycles. Capture its draft once;
  // subsequent selection changes always create a fresh editor.
  // svelte-ignore state_referenced_locally
  let kind = $state(editing?.kind ?? categories[0] ?? "API Keys");
  // svelte-ignore state_referenced_locally
  let title = $state(editing?.title ?? "");
  // svelte-ignore state_referenced_locally
  let account = $state(editing?.account ?? "");
  // svelte-ignore state_referenced_locally
  let baseUrl = $state(editing?.baseUrl ?? "");
  // svelte-ignore state_referenced_locally
  let models = $state<string[]>(editing?.models.length ? [...editing.models] : [""]);
  // svelte-ignore state_referenced_locally
  let keyRows = $state<(EditorApiKeyRow & { rowId: string })[]>(
  // svelte-ignore state_referenced_locally
    editing?.keys.length
      ? editing.keys.map((k) => ({
          rowId: newRowId(),
          existingId: k.id,
          reference: k.reference ?? "",
          replacementSecret: "",
        }))
      : [{ rowId: newRowId(), existingId: null, reference: "", replacementSecret: "" }]
  );
  let primarySecret = $state("");
  // svelte-ignore state_referenced_locally
  let notes = $state(editing?.notes ?? "");
  // TOTP and tags are not editable in the editor (simplify-editor-optional-fields);
  // their draft fields are simply absent, so the backend keeps stored values.
  // svelte-ignore state_referenced_locally
  let isFavorite = $state(editing?.isFavorite ?? false);
  let error = $state<string | null>(null);
  let busy = $state(false);
  // ui-ux-quality state
  let showSecret = $state(false);
  let titleTouched = $state(false);
  let baseUrlTouched = $state(false);
  let dirty = $state(false);

  const isApiKey = $derived(kind === "API Keys");

  const titleError = $derived(
    titleTouched && title.trim() === "" ? "A name is required." : null
  );
  const baseUrlError = $derived(
    baseUrlTouched &&
    baseUrl.trim() !== "" &&
    !/^https?:\/\/\S+$/i.test(baseUrl.trim())
      ? "Enter a full URL starting with http:// or https://"
      : null
  );
  const baseUrlInsecure = $derived.by(() => {
    const trimmed = baseUrl.trim();
    if (!/^http:\/\//i.test(trimmed)) return false;
    try {
      const host = new URL(trimmed).hostname.toLowerCase();
      return !(host === "localhost" || host === "127.0.0.1" || host === "::1" || host === "[::1]");
    } catch {
      return false;
    }
  });

  // Dirty tracking: any field change relative to the loaded values.
  function snapshot() {
    return JSON.stringify({
      kind,
      title,
      account,
      baseUrl,
      models,
      keyRows: keyRows.map((r) => ({ reference: r.reference, existingId: r.existingId })),
      primarySecret,
      notes,
      isFavorite,
    });
  }
  const initialSnapshot = snapshot();

  $effect(() => {
    // Track the fields we care about; recompute on every change.
    void kind;
    void title;
    void account;
    void baseUrl;
    void models;
    void keyRows;
    void primarySecret;
    void notes;
    void isFavorite;
    dirty = snapshot() !== initialSnapshot;
  });

  function addModel() {
    models.push("");
    models = models;
  }
  function addKeyRow() {
    keyRows.push({
      rowId: newRowId(),
      existingId: null,
      reference: "",
      replacementSecret: "",
    });
    keyRows = keyRows;
  }

  async function requestClose() {
    if (busy) return;
    if (dirty) {
      const choice = await confirmDialog({
        title: "Discard unsaved changes?",
        message:
          "Your edits to this credential have not been saved. Discard them and close the editor?",
        confirmLabel: "Discard changes",
        cancelLabel: "Keep editing",
        danger: true,
      });
      if (choice !== "confirm") return;
    }
    onclose();
  }

  // Escape handling is stack-aware so a duplicate-resolution dialog opened
  // from inside this sheet wins over the sheet's own close request.
  $effect(() => pushEscapeHandler(() => void requestClose()));

  async function save(resolution: "ask" | "addAnyway" | "merge") {
    if (busy && resolution === "ask") return;
    error = null;
    titleTouched = true;
    if (title.trim() === "") {
      document.querySelector<HTMLElement>('[data-testid="editor-title"]')?.focus();
      return;
    }
    busy = true;
    try {
      const draft = {
        editingItemId: editing?.id ?? null,
        kind,
        title,
        account,
        notes,
        // No tags field: absent means "keep stored tags" (backend contract,
        // simplify-editor-optional-fields).
        baseUrl: baseUrl.trim() === "" ? null : baseUrl.trim(),
        models: models.map((m) => m.trim()).filter(Boolean),
        apiKeyRows: isApiKey
          ? keyRows
              // Blank NEW rows are leftover form affordances, not data
              // (fix-editor-empty-key-row): submitting them would only trip
              // the backend's "A new key row needs a value." check. Existing
              // rows always submit — blank means "leave empty to keep".
              .filter((r) => r.existingId !== null || (r.replacementSecret ?? "").trim() !== "")
              .map((r) => ({
                existingId: r.existingId ?? null,
                reference: r.reference?.trim() ? r.reference.trim() : null,
                replacementSecret:
                  r.replacementSecret && r.replacementSecret.trim() !== "" ? r.replacementSecret : null,
              }))
          : [],
        primarySecret: isApiKey ? null : primarySecret === "" ? null : primarySecret,
        // No TOTP fields: absent totpSecret keeps the stored secret, absent
        // totpAlgorithm keeps the stored algorithm (backend contract).
        isFavorite,
      };
      const outcome = await saveCredentialEditor(draft, resolution);
      if (
        outcome &&
        typeof outcome === "object" &&
        "duplicate" in outcome &&
        outcome.duplicate
      ) {
        // Swift parity: Merge / Add as new / Cancel — one themed dialog.
        const choice = await confirmDialog({
          title: "Duplicate credential",
          message: `An item named “${outcome.duplicate.existingTitle}” for account “${outcome.duplicate.existingAccount}” already exists. Merge your changes into it, or add a separate item?`,
          confirmLabel: "Add as new item",
          cancelLabel: "Cancel",
          extraActions: [{ label: "Merge", value: "merge" }],
        });
        if (choice === "merge") {
          await save("merge");
        } else if (choice === "confirm") {
          await save("addAnyway");
        }
        // Cancel aborts the save entirely.
        return;
      }
      dirty = false;
      await onsaved();
    } catch (e) {
      // State the problem without claiming field highlights nothing set
      // (fix-editor-empty-key-row): paths that highlight fields append the
      // suffix themselves; this generic path does not.
      error = String(e);
    } finally {
      busy = false;
    }
  }
</script>

<svelte:window onkeydown={() => {}} />

<div class="sheet-backdrop" role="presentation">
  <div
    class="sheet"
    role="dialog"
    aria-modal="true"
    aria-label={editing ? "Edit credential" : "New credential"}
    use:focusTrap={{ initialFocus: '[data-testid="editor-title"]' }}
    data-testid="editor-sheet"
  >
    <form
      class="sheet-form"
      onsubmit={(e) => { e.preventDefault(); save("ask"); }}
    >
    <header class="sheet-header">
      <h2>{editing ? "Edit credential" : "New credential"}</h2>
      <button type="button" class="sheet-close" onclick={requestClose} aria-label="Close editor" data-testid="editor-close"><Icon name="close" size={18} /></button>
    </header>
    <div class="sheet-body">

    <div class="form-section">
      <div class="form-grid">
        <label>
        Name
          <input
            bind:value={title}
            onblur={() => (titleTouched = true)}
            aria-invalid={titleError ? "true" : undefined}
            aria-describedby={titleError ? "editor-title-error" : undefined}
            data-testid="editor-title"
          />
        </label>
        <label>
        Type
          <select bind:value={kind} data-testid="editor-kind">
            {#each categories as c}
              <option value={c}>{c}</option>
            {/each}
          </select>
        </label>
      </div>
      {#if titleError}
        <p class="field-error" id="editor-title-error" role="alert" data-testid="editor-title-error">
          <Icon name="alert" size={14} />
          {titleError}
        </p>
      {/if}
      <div class="form-grid">
        <label>
          Account
          <input bind:value={account} data-testid="editor-account" />
        </label>
        <label>
          Base URL
          <input
            bind:value={baseUrl}
            onblur={() => (baseUrlTouched = true)}
            placeholder="https://api.example.com/v1"
            aria-invalid={baseUrlError ? "true" : undefined}
            aria-describedby={baseUrlError ? "editor-baseurl-error" : undefined}
            data-testid="editor-baseurl"
          />
        </label>
      </div>
      {#if baseUrlError}
        <p class="field-error" id="editor-baseurl-error" role="alert" data-testid="editor-baseurl-error">
          <Icon name="alert" size={14} />
          {baseUrlError}
        </p>
      {/if}
      {#if baseUrlInsecure}
        <p class="hint" role="status" data-testid="editor-insecure-url">
          This base URL uses plaintext HTTP. Remote API keys can be intercepted; use HTTPS or a
          local address (localhost / 127.0.0.1).
        </p>
      {/if}
      {#if !isApiKey}
        <label class="editor-secret-label">
          Secret {editing ? "(leave empty to keep)" : ""}
          <div class="secret-field">
            <input
              type={showSecret ? "text" : "password"}
              bind:value={primarySecret}
              autocomplete="off"
              data-testid="editor-secret"
            />
            <button
              type="button"
              class="secret-toggle"
              onclick={() => (showSecret = !showSecret)}
              aria-label={showSecret ? "Hide secret" : "Show secret"}
              aria-pressed={showSecret}
              data-testid="editor-toggle-secret"
            >
              <Icon name={showSecret ? "eye-off" : "eye"} size={16} />
            </button>
          </div>
        </label>
      {/if}
    </div>

    <div class="form-section">
      <h3>Models</h3>
      <!-- compact rows at 32px -->
      {#each models as m, i}
        <div class="row-line">
          <input
            placeholder="Model name"
            bind:value={models[i]}
            aria-label={`Model ${i + 1}`}
            data-testid={`editor-model-${i}`}
          />
          <button
            type="button"
            class="ghost icon-button"
            onclick={() => (models = models.filter((_, j) => j !== i))}
            aria-label="Remove model"
            data-testid={`editor-remove-model-${i}`}
          >
            <Icon name="close" size={14} />
          </button>
        </div>
      {/each}
      <button type="button" class="ghost" onclick={addModel} data-testid="editor-add-model">
        <Icon name="plus" size={14} />
        Add model
      </button>
    </div>

    {#if isApiKey}
      <div class="form-section">
        <h3>API Keys</h3>
        {#each keyRows as row, i}
          <div class="key-row">
            <input
              placeholder="Reference (optional)"
              bind:value={keyRows[i].reference}
              aria-label={`Key ${i + 1} reference`}
              data-testid={`editor-key-ref-${i}`}
            />
            <input
              type={showSecret ? "text" : "password"}
              placeholder={row.existingId ? "New value (leave empty to keep)" : "Value"}
              bind:value={keyRows[i].replacementSecret}
              aria-label={`Key ${i + 1} value`}
              data-testid={`editor-key-secret-${i}`}
            />
            <button
              type="button"
              class="ghost icon-button"
              onclick={() => (keyRows = keyRows.filter((r) => r.rowId !== row.rowId))}
              aria-label="Remove key"
              data-testid={`editor-remove-key-${i}`}
            >
              <Icon name="close" size={14} />
            </button>
          </div>
        {/each}
        <button type="button" class="ghost" onclick={addKeyRow} data-testid="editor-add-key">
          <Icon name="plus" size={14} />
          Add key
        </button>
      </div>
    {/if}

    <div class="form-section">
      <h3>Notes</h3>
      <label>
        Notes
        <textarea bind:value={notes} rows="2" data-testid="editor-notes"></textarea>
      </label>
      <label class="inline">
        <input type="checkbox" bind:checked={isFavorite} data-testid="editor-favorite" />
        Favorite
      </label>
    </div>

    {#if error}<p class="field-error" role="alert" data-testid="editor-error"><Icon name="alert" size={14} /> {error}</p>{/if}
    </div>
    <footer class="sheet-footer">
      <Button type="submit" variant="primary" {busy} data-testid="editor-save">
        {busy ? "Saving…" : "Save credential"}
      </Button>
      <button type="button" class="ghost" onclick={requestClose} data-testid="editor-cancel">
        Cancel
      </button>
    </footer>
    </form>
  </div>
</div>
