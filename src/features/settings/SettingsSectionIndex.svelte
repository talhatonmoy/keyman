<script lang="ts">
  import Icon from "../../lib/ui/Icon.svelte";
  import type { SettingsSection } from "./types";

  let {
    onselect,
    active = null,
  }: {
    onselect: (section: SettingsSection) => void;
    active?: SettingsSection | null;
  } = $props();

  const sections: {
    id: SettingsSection;
    title: string;
    description: string;
    icon?: "settings" | "lock" | "inbox" | "copy" | "info";
  }[] = [
    {
      id: "appearance",
      title: "Appearance",
      description: "Theme and start-at-login.",
      icon: "settings",
    },
    {
      id: "shortcut",
      title: "Shortcut & Behavior",
      description: "Global show/hide shortcut.",
      icon: "settings",
    },
    {
      id: "security",
      title: "Security",
      description: "Auto-lock, clipboard, password.",
      icon: "lock",
    },
    {
      id: "categories",
      title: "Categories",
      description: "Your own category labels.",
      icon: "inbox",
    },
    {
      id: "backups",
      title: "Backups",
      description: "Folder, export, and import.",
      icon: "copy",
    },
    {
      id: "recovery",
      title: "Recovery",
      description: "Recovery phrase access.",
      icon: "info",
    },
  ];
</script>

<nav class="settings-index" aria-label="Settings sections">
  {#each sections as section (section.id)}
    <button
      type="button"
      class="settings-section-row"
      class:active={active === section.id}
      aria-current={active === section.id ? "true" : undefined}
      onclick={() => onselect(section.id)}
      data-testid={`settings-section-${section.id}`}
    >
      <span class="settings-section-icon">
        <Icon name={section.icon ?? "settings"} size={16} />
      </span>
      <span class="settings-section-copy">
        <strong>{section.title}</strong>
        <span>{section.description}</span>
      </span>
    </button>
  {/each}
</nav>
