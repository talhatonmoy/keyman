// List ordering parity (task 4.1): filter/sort behaviors on a shared
// fixture set, favorites-first in every order — mirroring the Swift app.

import { vi, test, expect } from "vitest";
import { sortDetails, filterDetails, type CredentialPublicDetails } from "../src/lib/api";

const fixture: CredentialPublicDetails[] = [
  { id: "a", kind: "API Keys", title: "Zebra", account: "", baseUrl: null, models: [], keys: [], notes: "", tags: ["beta", "alpha"], updatedAt: "2026-12-01T10:00:00Z", isFavorite: false, viewCount: 0, copyCount: 0, hasTotp: false, totpAlgorithm: "SHA-1" },
  { id: "b", kind: "Passwords", title: "Alpha", account: "", baseUrl: null, models: [], keys: [], notes: "", tags: ["alpha"], updatedAt: "2026-12-02T10:00:00Z", isFavorite: true, viewCount: 0, copyCount: 0, hasTotp: false, totpAlgorithm: "SHA-1" },
  { id: "c", kind: "API Keys", title: "Middle", account: "", baseUrl: null, models: [], keys: [], notes: "", tags: [], updatedAt: "2026-11-30T10:00:00Z", isFavorite: false, viewCount: 9, copyCount: 1, hasTotp: false, totpAlgorithm: "SHA-1" },
  { id: "d", kind: "Notes", title: "Note One", account: "", baseUrl: null, models: [], keys: [], notes: "note text", tags: [], updatedAt: "2026-12-03T10:00:00Z", isFavorite: false, viewCount: 0, copyCount: 0, hasTotp: false, totpAlgorithm: "SHA-1" },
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
  // mostUsed orders by view+copy counts.
  expect(sortDetails(fixture, "mostUsed").map((d) => d.title)).toEqual(["Alpha", "Middle", "Note One", "Zebra"]);
});

test("category, tag, and search filters operate on the public projection", () => {
  expect(filterDetails(fixture, { category: "API Keys" }).map((d) => d.id)).toEqual(["a", "c"]);
  expect(filterDetails(fixture, { tag: "beta" }).map((d) => d.id)).toEqual(["a"]);
  expect(filterDetails(fixture, { search: "note text" }).map((d) => d.id)).toEqual(["d"]);
  expect(filterDetails(fixture, { search: "ZEBRA" }).map((d) => d.id)).toEqual(["a"]);
  expect(filterDetails(fixture, { search: "alpha", category: "Passwords" }).map((d) => d.id)).toEqual(["b"]);
  expect(filterDetails(fixture, {}).length).toBe(4);
});
