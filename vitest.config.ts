import { defineConfig } from "vitest/config";
import { svelte } from "@sveltejs/vite-plugin-svelte";

export default defineConfig({
  // Browser condition so Svelte resolves the client (mount-capable) build
  // under jsdom instead of the server build.
  resolve: process.env.VITEST ? { conditions: ["browser"] } : {},
  plugins: [svelte({ hot: false })],
  test: {
    environment: "jsdom",
    globals: true,
  },
});
