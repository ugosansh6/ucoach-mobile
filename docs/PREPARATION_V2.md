# Préparation du jour V2 — 14 décembre 2026

Validated product choices: single scroll, shared duration and environment photos, one equipment photo and plain text 3-column selection grid, all unselected for a fresh automatic check-in, explicit equipment validation, energy inline, full-width interactive 3D above the zone buttons, pain confirmation last, white/black action.

Equipment confirmation is scoped to the current date and environment. Returning from profile or injuries preserves a valid check-in. Changing the environment or date starts an unconfirmed check-in and can restore the selection saved for that location. Removed inventory cannot remain confirmed. Planned session equipment is hydrated without altering the authored plan and must be reconfirmed.

The multizone candidate reconciled with `fbd286d` connects this screen to the daily generation contract in [the multizone qualification report](DAILY_MULTI_REGION_V1_WIP.md). It retains the full-width mannequin, explicit equipment selection, per-location memory and separate pain confirmation.

QA: pure selection and confirmation state checks, static screen wiring, existing Composer SSR cases plus stacked layout cases. Physical iPhone interaction and real generation remain manual acceptance tasks.

## Equipment preference refinement
The collapsed summary displays only selected equipment in the same three-column cards as the expanded grid, including inventory detail. Tapping a preview card expands the editor without accidentally deselecting it. The expanded view shows the complete grid once, without duplicate previews. Last explicitly confirmed automatic selection is stored in existing AsyncStorage, keyed by authenticated account and environment. Fresh context restores only still-available equipment; first use stays empty. Restored choices remain selected but still require daily confirmation. Deliberately emptied drafts are preserved; changing location restores that location's own saved choice. Planned sessions retain priority and do not write automatic preferences. Local storage only, no cross-device sync or Supabase schema changes.
