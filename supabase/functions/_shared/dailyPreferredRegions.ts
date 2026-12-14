const regions = ["Upper", "Back", "Lower", "Core", "Full Body"];

// Absence keeps older clients on their existing contract. An explicit array
// must be valid in its own right so it cannot silently become an automatic run.
export function dailyPreferredRegions(value: unknown): string[] | null {
  if (value === undefined) return null;
  if (!Array.isArray(value) || value.some((region) => !regions.includes(region))) {
    throw new Error("INVALID_DAILY_REGIONS");
  }
  const selected = regions.filter((region) => value.includes(region));
  if (selected.includes("Full Body") && selected.length > 1) throw new Error("INVALID_DAILY_REGIONS");
  return selected;
}
