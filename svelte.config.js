import { vitePreprocess } from "@sveltejs/vite-plugin-svelte";

// Svelte compiler configuration. Required by `svelte-check` so the checker
// can resolve the same preprocessors the Vite dev/build pipeline uses.
export default {
  preprocess: vitePreprocess(),
};
