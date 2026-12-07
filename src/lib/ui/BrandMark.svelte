<script lang="ts">
  // The real brand mark (platform-appearance-fidelity): the shipped
  // application icon, used directly from src-tauri/icons (single source of
  // truth). Decorative — adjacent visible text supplies the name.
  import appIcon from "../../../src-tauri/icons/icon.png";

  let { size = 36 }: { size?: number } = $props();
</script>

<img
  src={appIcon}
  width={size}
  height={size}
  alt=""
  aria-hidden="true"
  draggable="false"
  style={`width: ${size}px; height: ${size}px`}
/>
