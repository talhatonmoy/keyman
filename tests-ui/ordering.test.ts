// List ordering parity (task 4.1): filter/sort behaviors on a shared
// fixture set, favorites-first in every order — mirroring the Swift app.

import { vi, test, expect } from "vitest";
import { sortDetails, filterDetails, type CredentialPublicDetails } from "../src/lib/api";

const fixture: CredentialPublicDetails[] = [
  { id: "a", kind: "API Keys", title: "Zebra", account: "", baseUrl: null, models: [], keys: [], notes: "", tags: ["beta", "alpha"], createdAt: "2025-01-01T10:00:00Z", updatedAt: "2026-12-01T10:00:00Z", isFavorite: false, viewCount: 0, copyCount: 0, hasTotp: false, totpAlgorithm: "SHA-1" },
  { id: "b", kind: "Passwords", title: "Alpha", account: "", baseUrl: null, models: [], keys: [], notes: "", tags: ["alpha"], createdAt: "2024-01-01T10:00:00Z", updatedAt: "2026-12-02T10:00:00Z", isFavorite: true, viewCount: 0, copyCount: 0, hasTotp: false, totpAlgorithm: "SHA-1" },
  { id: "c", kind: "API Keys", title: "Middle", account: "", baseUrl: null, models: [], keys: [], notes: "", tags: [], createdAt: "2023-01-01T10:00:00Z", updatedAt: "2026-11-30T10:00:00Z", isFavorite: false, viewCount: 9, copyCount: 1, hasTotp: false, totpAlgorithm: "SHA-1" },
  { id: "d", kind: "Notes", title: "Note One", account: "", baseUrl: null, models: [], keys: [], notes: "note text", tags: [], createdAt: "2022-01-01T10:00:00Z", updatedAt: "2026-12-03T10:00:00Z", isFavorite: false, viewCount: 0, copyCount: 0, hasTotp: false, totpAlgorithm: "SHA-1" },
];

test("favorites float to the top within every sort order", () => {
  for (const order of ["updatedAtDesc", "nameAsc", "nameDesc", "createdAtDesc", "mostUsed"] as const) {
    const sorted = sortDetails(fixture, order);
    expect(sorted[0].id).toBe("b", `favorites first in ${order}`);
    expect(sorted.map((d) => d.id).slice(1)).not.toContain(undefined);
  }
});

test("sort orders match the Swift orderings", () => {
  expect(sortDetails(fixture, "updatedAtDesc").map((d) => d.title)).toEqual(["Alpha", "Note One", "Zebra", "Middle"]);
  expect(sortDetails(fixture, "nameAsc").map((d) => d.title)).toEqual(["Alpha", "Middle", "Note One", "Zebra"]);
  expect(sortDetails(fixture, "nameDesc").map((d) => d.title)).toEqual(["Alpha", "Zebra", "Note One", "Middle"]);
  // createdAtDesc must sort by creation time, not update time, and keeps
  // favorites first.
  expect(sortDetails(fixture, "createdAtDesc").map((d) => d.title)).toEqual(["Alpha", "Zebra", "Middle", "Note One"]);
  // mostUsed orders by view+copy counts.
  expect(sortDetails(fixture, "mostUsed").map((d) => d.title)).toEqual(["Alpha", "Middle", "Note One", "Zebra"]);
});

test("mostUsed ranks by use counts rather than alphabetically", () => {
  const items: CredentialPublicDetails[] = [
    { ...fixture[0], id: "x", title: "Zulu", createdAt: "2025-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", viewCount: 100, copyCount: 5 },
    { ...fixture[0], id: "y", title: "Alpha", createdAt: "2024-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", viewCount: 0, copyCount: 0 },
  ];
  expect(sortDetails(items, "mostUsed").map((d) => d.title)).toEqual(["Zulu", "Alpha"]);
});

test("category, tag, and search filters operate on the public projection", () => {
  expect(filterDetails(fixture, { category: "API Keys" }).map((d) => d.id)).toEqual(["a", "c"]);
  expect(filterDetails(fixture, { tag: "beta" }).map((d) => d.id)).toEqual(["a"]);
  expect(filterDetails(fixture, { search: "note text" }).map((d) => d.id)).toEqual(["d"]);
  expect(filterDetails(fixture, { search: "ZEBRA" }).map((d) => d.id)).toEqual(["a"]);
  expect(filterDetails(fixture, { search: "alpha", category: "Passwords" }).map((d) => d.id)).toEqual(["b"]);
  expect(filterDetails(fixture, {}).length).toBe(4);
});
