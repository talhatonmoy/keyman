# Design

## Context

After the compact-density pass, the user still experiences the app as "a total dump of unnecessary things." Confirmed direction: **Light Native** (option B) — the app should look like an Apple app: light-first white surfaces, system font, hairline separation, quiet accent; data is the interface. Confirmed top offender: the **auth-screen marketing art** — `VaultShell.svelte` renders a two-column `auth-stage` with a brand art panel (`auth-story`: lockup, eyebrow, "Less searching. Simpler access." hero, `auth-assurance` row) plus CSS radial gradients and decorative circles, behind Create/Unlock/Recovery. Screen at a glance today:

```
+--------------------------------------------+
| [lock] KeyMan          |                    |
|                        |  Unlock KeyMan     |
| Your private           |  [password........]|
| credential space       |  hint              |
|                        |  [Unlock]          |
|  Less searching.       |                    |
|  Simpler access.       |                    |
|                        |                    |
|  Encrypted locally...  |                    |
+--------------------------------------------+
   gradient wash + ::after circles
```

Constraints: no network fonts (a design-token test asserts zero font requests and must keep passing), light+dark both supported (contrast spec in both), no new UI dependency, all six Settings sections and the full feature set remain — presentation only.

## Goals / Non-Goals

**Goals:**
- Every screen reads native macOS: light anchor, hairlines over shadows, copy that only earns its place.
- Auth screens become single-column task forms; the marketing column is deleted, not restyled.
- Teal becomes a quiet interaction accent (selection/focus/primary), not a decorative wash.
- Dark stays fully usable as an intentional alternative.

**Non-Goals:**
- No new framework, component library, icon set, or font.
- No behavior/IPC/vault changes; no feature removal.
- No packaging/release work.

## Decisions

### 1. Light is the anchor theme; dark is a tuned alternative

Retune `:root.light` as the design anchor: white/near-white surfaces (`rgb(255 255 255)` elevated, `rgb(245 246 248)` app), near-black foreground, hairline borders at ~10% black, shadows reduced to a single subtle elevation for floating surfaces only. `:root` (dark) is desaturated (less blue-saturated charcoal), same accent hue, and contrast re-verified independently. The `:root.light` block and the `prefers-color-scheme: light` duplicate block are merged into one source of truth to stop further drift.

**Alternative considered:** keep graphite/teal dark as the anchor and only add a light mode. Rejected — the user chose the Light Native direction; the current dark web-skin feel is part of the complaint.

### 2. `VaultShell` becomes a minimal task container

Replace the `auth-stage` two-column layout with a single centered column (max-width ~420px): plain task heading, form, actions. Deleted: `auth-story` panel, `auth-message` hero, `auth-assurance` row, eyebrow labels on lifecycle views, the radial gradient, `auth-story::after` decorative circles, and the oversized brand rule. Lifecycle views keep their existing field/error structure and testids (tests update copy expectations only, not selectors).

**Alternative considered:** keep the split layout and move the copy. Rejected — the user identified this exact art as the dump; no restyle of it is acceptable.

### 3. Accent discipline and effect removal

Teal appears only for: selected credential/row, focus rings, the single primary action per screen, and active nav state. Removed across `app.css`: radial/linear decorative gradients, `::after` ornament, multi-layer shadows, and eyebrow classes where they only decorate (functional section labels in Settings keep a small-caps label with no teal wash).

### 4. Copy audit rule

Every visible string must answer one of: what is this, what is wrong, what happens next. Heads that fail ("Welcome back", "Get started", "Account recovery", hero lines, reassurance rows, "KeyMan preferences") are removed or reduced to plain task headings ("Create your vault", "Unlock KeyMan", "Restore with recovery phrase", "Settings").

### 5. Typography

System stack (already `-apple-system, BlinkMacSystemFont, ...`); 13px base, 1.45 line-height, hierarchy via 580–720 weights and size steps. This supersedes the old "≥14px base" main-spec wording (handled in the delta) and confirms the compact tier.

## Risks / Trade-offs

- **Dark-mode regulars lose the signature look** → dark remains selectable and re-tuned, not deleted.
- **Removing eyebrows/hero touches many strings and tests** → task-level copy audit with `pnpm test:ui` after each screen.
- **Light-anchor contrast pitfalls (teal accent on white)** → accent stays the existing muted teal (#096E5F family, 5.8:1 on white) and contrast pairs are re-verified in the token test.

## Migration Plan

1. Token retune + theme merge (both themes, effects out).
2. `VaultShell` gut + lifecycle copy pass.
3. Screen-by-screen copy/effect pass (workspace, detail, editor, Settings).
4. Test updates, contrast verification, dev-runtime visual acceptance in both themes.
