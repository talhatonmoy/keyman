/** Selection stores identity only; visible data is always the read model. */
export function selectedCredentialId(
  visibleIds: readonly string[],
  selectedId: string | null,
): string | null {
  return selectedId && visibleIds.includes(selectedId) ? selectedId : null;
}
