# Daily automatic generation — explicit multiple regions (work in progress)

User requirement: every combination of Upper / Back / Lower / Core, not a scalar Full Body alias. Full Body and automatic remain separate exclusive options. Existing Composer draft semantics and completed/in-progress sessions must remain intact.

## Implemented in the non-deployable SQL draft
- Catalogue primary-muscle membership, using the existing anatomical links, not exercise names.
- Union of region-specific, already hard-gated candidate pools with best original score retained; diversified shortlist.
- Coverage of actual working blocks using a distinct exercise assignment for each requested zone; shared exercises cannot alone satisfy two zones. Signature Tabata, unlock and warmup do not count.
- WOD complement prototype derived from the current production function, retaining mechanic compatibility, prescription, duration compiler, functional exclusions, quality gate, family repeat handling, fixed skill lesson, and preparation rebuild.
- Final plan validation primitive, with explicit NOT_READY when requested coverage cannot be obtained.
- No active migration, no frontend release switch, no production DDL or user-data writes.

Read-only coverage expression checked on production catalogue: 7 scenarios passed (upper_back_mix, upper_back_one_movement, upper_core_mix, back_core_mix, cardio_not_a_regional_substitute, duplicate_cannot_cover_two, three_regions_not_collapsed). This is not a test of the installed SQL functions or complete generation. The SQL staging connector returned PostgreSQL authentication error 28P01. The draft must not be deployed without further testing.

## Integration required before release
1. Add versioned array transport to workoutGenerationService (HOME/BOX coach-handler and GYM/OUTDOOR environment-session-handler) and generation RPCs. Validate/canonicalize on server; persist exact array in planning_context_json + generated metadata; include it in context/recalculation identity. No mapping to Full Body, no first-element fallback. Old clients and scalar calls unchanged.
2. Feed region-aware shortlist into initial WOD and strength solver, and explicit coverage into candidate ranking. Apply the WOD complement before final environment validation; run coverage check after final compilation. Adapt GYM strength compiler ranking and its recompile path to the same coverage, and OUTDOOR format compatibility. Do not mutate fixed retest/skill protocols or authored sessions. If incompatible, explain and allow a deliberate change. Keep existing dose/time/safety checks authoritative.
3. Guard against duplicate generation and started-session mutation; ensure retries, resume, replacement, swap, and safety adaptation preserve the requested array or disclose any unmet zone. Assess query performance with up to 4 candidate-pool calls. Validate the WOD prototype with staging first; it retains the existing max-three WOD slots, so four zones require coverage across work blocks or an explicit unmet-coverage result.
4. Only after backend acceptance, replace the current daily pair-only UI logic with the existing multi-region toggler; maintain the scalar path for single/auto/Full Body. Protect planned sessions and synchronize the 3D selection.
5. Rollback tests for all 11 combinations across HOME/BOX/GYM/OUTDOOR, 20/30/45/60/75/90 minutes as feasible, limited equipment, injured zones, protected sessions, zero/one selection, intentional mixed primary muscles, no duplicate exercise/family and warmup coherence. No hard 50/50 volume guarantee; prioritize actual feasible coverage and existing sporting progression.

The deployed app continues using the preceding pair-only release until this integration and validation are complete.
