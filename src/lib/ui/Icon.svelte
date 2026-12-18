<script lang="ts" module>
  // Single inline-SVG icon set (ui-ux-quality): one stroke weight, one
  // geometry language, tinted with the surrounding text color via
  // `currentColor`. Replaces text/emoji glyphs (★ › ✓ ✗ •) so icons stay
  // crisp in both themes and can be sized from tokens.
  export type IconName =
    | "star"
    | "star-filled"
    | "chevron-right"
    | "copy"
    | "eye"
    | "eye-off"
    | "close"
    | "plus"
    | "trash"
    | "check"
    | "x"
    | "search"
    | "lock"
    | "settings"
    | "alert"
    | "info"
    | "inbox"
    | "panel-left"
    | "folder"
    | "edit";

  const PATHS: Record<IconName, string> = {
    star: "M12 3.5l2.6 5.3 5.9.86-4.25 4.14 1 5.86L12 16.9l-5.25 2.76 1-5.86L3.5 9.66l5.9-.86L12 3.5z",
    "star-filled": "M12 3.5l2.6 5.3 5.9.86-4.25 4.14 1 5.86L12 16.9l-5.25 2.76 1-5.86L3.5 9.66l5.9-.86L12 3.5z",
    "chevron-right": "M9 5l7 7-7 7",
    copy: "M9 9h9a1 1 0 011 1v9a1 1 0 01-1 1H9a1 1 0 01-1-1v-9a1 1 0 011-1zM5 15H4a1 1 0 01-1-1V5a1 1 0 011-1h9a1 1 0 011 1v1",
    eye: "M2 12s3.5-6.5 10-6.5S22 12 22 12s-3.5 6.5-10 6.5S2 12 2 12zm10 2.5a2.5 2.5 0 100-5 2.5 2.5 0 000 5z",
    "eye-off": "M3 3l18 18M10.6 10.6a2.5 2.5 0 003.5 3.5M9.4 5.9A9.8 9.8 0 0112 5.5c6.5 0 10 6.5 10 6.5a17.6 17.6 0 01-3.2 4M6.2 7.9A17.3 17.3 0 002 12s3.5 6.5 10 6.5c1 0 2-.15 2.9-.4",
    close: "M6 6l12 12M18 6L6 18",
    plus: "M12 5v14M5 12h14",
    trash: "M4 7h16M9 7V5a1 1 0 011-1h4a1 1 0 011 1v2M6 7l1 12a1 1 0 001 1h8a1 1 0 001-1l1-12M10 11v6M14 11v6",
    check: "M4.5 12.5l5 5 10-11",
    x: "M6 6l12 12M18 6L6 18",
    search: "M11 4a7 7 0 100 14 7 7 0 000-14zm5 12l4.5 4.5",
    lock: "M6 11h12v9H6zM8.5 11V8a3.5 3.5 0 017 0v3",
    settings: "M12 9a3 3 0 100 6 3 3 0 000-6zm8.5 3a8.5 8.5 0 01-.1 1.2l2 1.6-2 3.4-2.4-1a8.4 8.4 0 01-2.1 1.2l-.4 2.5h-4l-.4-2.5a8.4 8.4 0 01-2.1-1.2l-2.4 1-2-3.4 2-1.6a8.5 8.5 0 010-2.4l-2-1.6 2-3.4 2.4 1a8.4 8.4 0 012.1-1.2l.4-2.5h4l.4 2.5a8.4 8.4 0 012.1 1.2l2.4-1 2 3.4-2 1.6c.07.4.1.8.1 1.2z",
    alert: "M12 8v5M12 16.5v.5M10.3 4.3L2.6 17.6A1.5 1.5 0 003.9 20h16.2a1.5 1.5 0 001.3-2.4L13.7 4.3a2 2 0 00-3.4 0z",
    info: "M12 11v5M12 7.5v.5M12 3a9 9 0 100 18 9 9 0 000-18z",
    inbox: "M4 13h4l1.5 3h5L16 13h4M4 13l2.6-7.2A1 1 0 017.5 5h9a1 1 0 01.9.8L20 13v5a1 1 0 01-1 1H5a1 1 0 01-1-1v-5z",
    "panel-left": "M5 4h14a1 1 0 011 1v14a1 1 0 01-1 1H5a1 1 0 01-1-1V5a1 1 0 011-1zM9.5 5v14",
    folder: "M3 7a1 1 0 011-1h5.2l1.8 2.2H20a1 1 0 011 1V18a1 1 0 01-1 1H4a1 1 0 01-1-1V7z",
    edit: "M3 17.25V21h3.75L17.81 9.94l-3.75-3.75L3 17.25z",
  };
</script>

<script lang="ts">
  let {
    name,
    size = 16,
    label = "",
    strokeWidth,
  }: {
    name: IconName;
    size?: number;
    /** Accessible name. Empty means the icon is decorative (aria-hidden). */
    label?: string;
    strokeWidth?: number;
  } = $props();

  const filled = $derived(name === "star-filled");
  // The prop type guards compile-time callers, but a runtime lookup can still
  // receive an unknown name from plain JS or data. Fall back to a known path
  // rather than rendering `d="undefined"`.
  const path = $derived(PATHS[name] ?? PATHS.info);
</script>

<span
  class="icon"
  class:icon-sm={size <= 16}
  class:icon-md={size > 16 && size <= 20}
  class:icon-lg={size > 20}
  style={`width:${size}px;height:${size}px`}
  role={label ? "img" : undefined}
  aria-label={label || undefined}
  aria-hidden={label ? undefined : "true"}
>
  <svg
    width={size}
    height={size}
    viewBox="0 0 24 24"
    fill={filled ? "currentColor" : "none"}
    stroke={filled ? "none" : "currentColor"}
    stroke-width={strokeWidth ?? 1.75}
    stroke-linecap="round"
    stroke-linejoin="round"
  >
    <path d={path} />
  </svg>
</span>
