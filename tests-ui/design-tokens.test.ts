import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { render, screen } from "@testing-library/svelte";
import "@testing-library/jest-dom/vitest";
import { expect, test } from "vitest";
import Button from "../src/lib/ui/Button.svelte";

const css = readFileSync(resolve(process.cwd(), "src/app.css"), "utf8");

test("shared button exposes disabled pending semantics", async () => {
  render(Button, { busy: true, "data-testid": "shared-action", children: undefined });
  const button = screen.getByTestId("shared-action");
  expect(button).toBeDisabled();
  expect(button).toHaveAttribute("aria-busy", "true");
});

test("semantic tokens, contrast pairs, focus, and reduced motion have explicit coverage", () => {
  for (const token of [
    "--km-surface-app",
    "--km-surface-sidebar",
    "--km-surface-raised",
    "--km-surface-inset",
    "--km-text-primary",
    "--km-text-secondary",
    "--km-action-primary",
    "--km-control-h: 32px",
    "--km-row-h: 28px",
    "--km-target-min: 32px",
    "--km-motion-fast: 150ms",
    "--km-motion-slow: 280ms",
  ]) expect(css).toContain(token);
  expect(css).toContain(":root.light");
  expect(css).toContain("color-scheme: dark");
  expect(css).toContain("color-scheme: light");
  expect(css).toContain(":focus-visible");
  expect(css).toContain("0 0 0 2px var(--km-bg), 0 0 0 4px var(--km-accent)");
  expect(css).toContain("@media (prefers-reduced-motion: reduce)");
  expect(css).not.toMatch(/@import\s+url|fonts\.googleapis|fonts\.gstatic/);
});

test("documented foreground/background pairs meet WCAG AA", () => {
  const luminance = (rgb: number[]) => {
    const channels = rgb.map((value) => {
      const channel = value / 255;
      return channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4;
    });
    return channels[0] * 0.2126 + channels[1] * 0.7152 + channels[2] * 0.0722;
  };
  const ratio = (a: number[], b: number[]) => {
    const [light, dark] = [luminance(a), luminance(b)].sort((x, y) => y - x);
    return (light + 0.05) / (dark + 0.05);
  };
  // Light-native anchor: --km-fg / --km-fg-muted on --km-bg (245 246 248).
  expect(ratio([20, 26, 38], [245, 246, 248])).toBeGreaterThanOrEqual(4.5);
  expect(ratio([84, 94, 116], [245, 246, 248])).toBeGreaterThanOrEqual(4.5);
  // Desaturated charcoal dark theme: --km-fg / --km-fg-muted on --km-bg (19 20 22).
  expect(ratio([238, 239, 241], [19, 20, 22])).toBeGreaterThanOrEqual(4.5);
  expect(ratio([158, 161, 167], [19, 20, 22])).toBeGreaterThanOrEqual(4.5);
  // Text-safe muted-teal accent in both themes (selection/focus/primary/nav).
  expect(ratio([9, 110, 95], [245, 246, 248])).toBeGreaterThanOrEqual(4.5);
  expect(ratio([9, 110, 95], [255, 255, 255])).toBeGreaterThanOrEqual(4.5);
  expect(ratio([81, 189, 167], [19, 20, 22])).toBeGreaterThanOrEqual(4.5);
  // Text on the accent fill.
  expect(ratio([255, 255, 255], [9, 110, 95])).toBeGreaterThanOrEqual(4.5);
  expect(ratio([4, 18, 13], [81, 189, 167])).toBeGreaterThanOrEqual(4.5);
});
