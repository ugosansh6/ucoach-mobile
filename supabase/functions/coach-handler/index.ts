// @ts-ignore -- Deno/Supabase Edge Runtime
import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
// @ts-ignore -- Deno/Supabase Edge Runtime
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { dailyPreferredRegions } from "../_shared/dailyPreferredRegions.ts";

declare const Deno: { env: { get(name: string): string | undefined } };

const VERSION = "coach-handler-v20-environment-coaching-decisions";
const qualificationTiming = Deno.env.get("UGEROD_QUALIFICATION_TIMING") === "local";
const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

type Payload = {
  duration_minutes?: number;
  readiness?: number | string;
  available_equipment?: string[];
  injured_zones?: string[];
  target_region?: "Full Body" | "Lower" | "Upper" | "Core" | "Back" | null;
  preferred_regions?: unknown;
  format_preference?: string | null;
  format_variant?: string | null;
  format_overlays?: unknown[];
  focus_override?: string | null;
  progression_intent?: string | null;
  local_date?: string | null;
  force_recalculate_started?: boolean;
  protected_session_exercise_ids?: string[];
  replace_session_id?: string | null;
  replace_started?: boolean;
  environment_code?: string | null;
  surface_code?: string | null;
  environment_format_code?: string | null;
  gym_execution_style?: string | null;
};

serve(async (req: Request) => {
  const timings = qualificationTiming ? new Map<string, number>() : null;
  const started = timings ? performance.now() : 0;
  const json = (body: unknown, status = 200) => {
    const response = jsonResponse(body, status);
    if (timings) {
      timings.set("edge", performance.now() - started);
      response.headers.set("Server-Timing", [...timings].map(([key, ms]) => `${key};dur=${ms.toFixed(2)}`).join(", "));
      response.headers.set("Access-Control-Expose-Headers", "Server-Timing");
    }
    return response;
  };
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  try {
    const auth = req.headers.get("Authorization");
    const url = Deno.env.get("SUPABASE_URL");
    const anon = Deno.env.get("SUPABASE_ANON_KEY");
    if (!auth) return json({ error: "Missing Authorization header" }, 401);
    if (!url || !anon) throw new Error("Missing Supabase environment variables.");

    const supabase = createClient(url, anon, { global: {
      headers: { Authorization: auth },
      ...(timings ? { fetch: qualificationFetch(timings) } : {}),
    } });
    const { data: authData, error: authError } = await supabase.auth.getUser();
    if (authError || !authData.user) return json({ error: "Unauthorized" }, 401);

    const userId = authData.user.id;
    const body = (await req.json()) as Payload;
    const duration = clampInt(Number(body.duration_minutes ?? 45), 20, 90);
    const readinessScore = normalizeReadiness(body.readiness);
    const readiness = readinessBand(readinessScore);
    const focusOverride = normalizeFocus(body.focus_override);
    const equipment = unique(body.available_equipment?.length ? body.available_equipment : ["Aucun"]);
    const injuredZones = unique(body.injured_zones ?? []);
    const localDate = normalizeLocalDate(body.local_date);
    const protectedSessionExerciseIds = unique(body.protected_session_exercise_ids ?? []);
    const environmentCode = normalizeEnvironment(body.environment_code);
    let regions: string[] | null;
    try {
      regions = dailyPreferredRegions(body.preferred_regions);
      if (regions && (!["HOME", "BOX"].includes(environmentCode)
        || (body.target_region != null && (regions.length !== 1 || regions[0] !== body.target_region)))) {
        throw new Error("INVALID_DAILY_REGIONS");
      }
    } catch {
      return json({ error: "Sélection multizone invalide.", code: "INVALID_DAILY_REGIONS" }, 400);
    }

    const { data: profile, error: profileError } = await supabase
      .from("profiles").select("experience").eq("id", userId).maybeSingle();
    if (profileError) throw new Error(profileError.message);
    const experience = normalizeExperience(profile?.experience);
    const maxComplexity = getMaxComplexity(experience, readinessScore);

    const inventoryArgs = { p_user_id: userId, p_selected_names: equipment, p_policy_key: "c4-final-default" };
    let inventoryResult = await supabase.rpc("resolve_user_equipment_inventory", {
      ...inventoryArgs, p_environment_code: environmentCode,
    });
    if ((environmentCode === "HOME" || environmentCode === "UNKNOWN") &&
      ["PGRST202", "42883"].includes(inventoryResult.error?.code ?? "")) {
      inventoryResult = await supabase.rpc("resolve_user_equipment_inventory", inventoryArgs);
    }
    const { data: inventory, error: inventoryError } = inventoryResult;
    if (inventoryError) throw new Error(inventoryError.message);

    if (environmentCode === "GYM" || environmentCode === "OUTDOOR") {
      const requestedProgressionIntent = normalizeIntent(body.progression_intent);
      let resolvedFocus = focusOverride;
      let resolvedTargetRegion = body.target_region ?? null;
      let resolvedProgressionIntent = requestedProgressionIntent;
      let resolvedSessionContext: any = null;
      let contextSource = "PROGRAM_COACH_WEEKLY_CONTEXT";

      // Preserve the existing-session lifecycle. If a current-day generated or
      // in-progress session exists, do not let the weekly resolver abandon it
      // before the environment gateway has a chance to RESUME or raise its
      // explicit conflict.
      let existingOpenSession: any = null;
      if (localDate) {
        const { data: openSessions, error: openSessionError } = await supabase
          .from("workout_sessions")
          .select("id,status,focus,target_region,progression_intent,planned_environment_code,generation_local_date,started_local_date")
          .eq("user_id", userId)
          .in("status", ["generated", "in_progress"])
          .or(`started_local_date.eq.${localDate},generation_local_date.eq.${localDate}`)
          .order("updated_at", { ascending: false })
          .limit(1);
        if (openSessionError) throw new Error(openSessionError.message);
        existingOpenSession = Array.isArray(openSessions) ? openSessions[0] ?? null : null;
      }

      if (existingOpenSession) {
        resolvedFocus = focusOverride ?? normalizeFocus(existingOpenSession.focus) ?? "General Fitness";
        resolvedTargetRegion = body.target_region ?? existingOpenSession.target_region ?? null;
        resolvedProgressionIntent =
          requestedProgressionIntent ?? normalizeIntent(existingOpenSession.progression_intent);
        resolvedSessionContext = {
          status: "EXISTING_SESSION_CONTEXT_PRESERVED",
          session_id: existingOpenSession.id,
          environment_code: existingOpenSession.planned_environment_code ?? null,
          focus: resolvedFocus,
          target_region: resolvedTargetRegion,
          progression_intent: resolvedProgressionIntent,
        };
        contextSource = "EXISTING_SESSION_CONTEXT";
      } else {
        const { data: sessionContext, error: sessionContextError } = await supabase.rpc(
          "d_resolve_session_context_v6",
          {
            p_user_id: userId,
            p_anchor_date: localDate,
            p_duration_minutes: duration,
            p_readiness: readiness,
            p_focus_override: focusOverride,
            p_target_region_override: body.target_region ?? null,
            p_progression_intent_override: requestedProgressionIntent,
            p_available_equipment: equipment,
            p_zone_terms: injuredZones,
            p_force_recalculate_started: false,
          },
        );
        if (sessionContextError) throw new Error(sessionContextError.message);

        const contextStatus = String(sessionContext?.status ?? "");
        if (!["READY", "RESUME_EXISTING"].includes(contextStatus)) {
          return json(
            {
              error: "UGEROD n’a pas pu résoudre le contexte de programmation de cette séance.",
              code: contextStatus || "SESSION_CONTEXT_NOT_READY",
              session_context: sessionContext ?? null,
              version: VERSION,
            },
            409,
          );
        }

        resolvedSessionContext = sessionContext ?? null;
        resolvedFocus = focusOverride ?? normalizeFocus(sessionContext?.focus) ?? "General Fitness";
        resolvedTargetRegion = body.target_region ?? sessionContext?.target_region ?? null;
        resolvedProgressionIntent =
          requestedProgressionIntent ?? normalizeIntent(sessionContext?.progression_intent);
      }

      const environmentFormatCode =
        environmentCode === "GYM" &&
        !body.environment_format_code &&
        resolvedFocus === "Strength"
          ? "GYM_STRENGTH"
          : body.environment_format_code ?? null;

      const { data: environmentGenerated, error: environmentError } = await supabase.rpc(
        "generate_environment_session_v4",
        {
          p_user_id: userId,
          p_environment_code: environmentCode,
          p_surface_code: body.surface_code ?? null,
          p_requested_format_code: environmentFormatCode,
          p_execution_style: body.gym_execution_style ?? null,
          p_user_focus: resolvedFocus ?? "General Fitness",
          p_duration_minutes: duration,
          p_readiness: readiness,
          p_target_region: resolvedTargetRegion,
          p_progression_intent: resolvedProgressionIntent,
          p_zone_terms: injuredZones,
          p_inventory: inventory ?? [],
          p_available_equipment: equipment,
          p_max_complexity: maxComplexity,
          p_max_difficulty: experience,
          p_candidate_count: 20,
          p_policy_key: "c4-final-default",
          p_start_now: false,
          p_anchor_date: localDate,
        },
      );
      if (environmentError) throw new Error(environmentError.message);

      const effectiveResolvedTargetRegion =
        environmentCode === "GYM"
          ? environmentGenerated?.resolved_target_region ?? resolvedTargetRegion ?? null
          : resolvedTargetRegion ?? null;

      const environmentStatus = String(environmentGenerated?.status ?? "");

      if (environmentStatus === "ENVIRONMENT_GENERATION_NOT_READY") {
        return json(
          {
            error: "Ce mode d’entraînement n’est pas encore activé pour la génération automatique.",
            code: "ENVIRONMENT_GENERATION_NOT_READY",
            environment_code: environmentCode,
            environment_policy: environmentGenerated?.policy ?? null,
            version: VERSION,
          },
          409,
        );
      }

      if (environmentStatus === "ACTIVE_SESSION_CONFIRM_REQUIRED") {
        return json(
          {
            ...environmentGenerated,
            code: "ACTIVE_SESSION_CONFIRM_REQUIRED",
            error: "Une séance est déjà en cours. Reprends-la avant de créer une nouvelle séance.",
            version: VERSION,
          },
          409,
        );
      }

      if (environmentStatus === "EXISTING_GENERATED_SESSION_CONFLICT") {
        return json(
          {
            ...environmentGenerated,
            code: "EXISTING_GENERATED_SESSION_CONFLICT",
            error: "Une séance non commencée existe déjà pour aujourd’hui avec un autre contexte.",
            version: VERSION,
          },
          409,
        );
      }

      if (!["GENERATED", "STARTED", "RESUME_EXISTING"].includes(environmentStatus)) {
        return json(
          {
            error: "UGEROD n’a pas pu construire une séance suffisamment cohérente avec ce contexte.",
            code: "NO_SAFE_COHERENT_SESSION",
            generation_status: environmentStatus || "UNKNOWN",
            environment_code: environmentCode,
            version: VERSION,
          },
          422,
        );
      }

      const workout = environmentGenerated?.generated_workout ?? {};
      const sessionId = environmentGenerated?.session_id ?? null;
      const coachNote = sessionId ? await getSessionCoachNote(supabase, sessionId) : null;
      const resumedExisting = environmentStatus === "RESUME_EXISTING";

      return json({
        session_id: sessionId,
        status: "generated",
        version: VERSION,
        ...(workout ?? {}),
        generation_control_status: resumedExisting ? "resume_existing" : null,
        context_recalculation_count: 0,
        context_recalculation_limit: 0,
        meta: {
          ...(workout?.meta ?? {}),
          backend_authority: "environment_session_generator_v4",
          legacy_scaffold_authority: false,
          environment_code: environmentCode,
          environment_format_code: environmentGenerated?.format_code ?? environmentFormatCode ?? null,
          gym_execution_style: body.gym_execution_style ?? workout?.meta?.execution_style?.style_code ?? null,
          resolved_focus: resolvedFocus ?? null,
          resolved_target_region: effectiveResolvedTargetRegion,
          resolved_progression_intent: resolvedProgressionIntent ?? null,
          session_context_source: contextSource,
          session_context: resolvedSessionContext,
          gym_target_region_resolution:
            environmentCode === "GYM"
              ? environmentGenerated?.gym_target_region_resolution ?? null
              : null,
          resumed_existing_session: resumedExisting,
          generation_control_status: resumedExisting ? "resume_existing" : null,
          coach_note: coachNote,
          format_preference_result: null,
        },
      });
    }

    const useEnvironmentV3 = environmentCode === "HOME" || environmentCode === "BOX";
    const adaptiveRpc = regions ? "d_generate_daily_multi_region_v1"
      : useEnvironmentV3 ? "d_generate_adaptive_session_v3" : "d_generate_adaptive_session_v2";
    const adaptiveArgs: Record<string, unknown> = {
      p_user_id: userId,
      p_focus_override: focusOverride,
      p_duration_minutes: duration,
      p_readiness: readiness,
      p_target_region_override: body.target_region ?? null,
      p_progression_intent_override: normalizeIntent(body.progression_intent),
      p_zone_terms: injuredZones,
      p_inventory: inventory ?? [],
      p_available_equipment: equipment,
      p_max_complexity: maxComplexity,
      p_max_difficulty: experience,
      // HOME/BOX share the same staged search budget: 8 candidates first,
      // then the SQL engine may widen to 12 only when the first pass cannot
      // produce a READY plan. This keeps generation latency homogeneous.
      p_candidate_count: ["HOME", "BOX"].includes(environmentCode) ? 8 : 12,
      p_policy_key: "c4-final-default",
      p_anchor_date: localDate,
      p_force_recalculate_started: Boolean(body.force_recalculate_started),
      p_protected_session_exercise_ids: protectedSessionExerciseIds,
    };
    if (useEnvironmentV3) {
      adaptiveArgs.p_environment_code = environmentCode;
      adaptiveArgs.p_surface_code = body.surface_code ?? null;
      adaptiveArgs.p_environment_source = "USER_PREPARATION";
    }
    if (regions) {
      delete adaptiveArgs.p_target_region_override;
      adaptiveArgs.p_preferred_regions = regions;
      if (regions.length > 1 && body.replace_session_id) {
        adaptiveArgs.p_replace_session_id = body.replace_session_id;
        adaptiveArgs.p_replace_started = body.replace_started === true;
      }
    }

    const { data: generated, error: generateError } = await supabase.rpc(adaptiveRpc, adaptiveArgs);
    if (generateError) throw new Error(generateError.message);
    if (generated?.code === "DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE") {
      return json({ ...generated, version: VERSION });
    }

    if (["STARTED_SESSION_CONFIRM_REQUIRED", "RECALC_LIMIT_REACHED"].includes(generated?.status)) {
      return json({ ...(generated ?? {}), version: VERSION });
    }

    if (
      ["resume_existing", "safety_adapted_existing", "safety_adapt_partial_recalc_required"].includes(generated?.status)
      && generated?.session_id
    ) {
      const workout = generated.generated_workout ?? {};
      const coachNote = await getSessionCoachNote(supabase, generated.session_id);
      const safetyAdaptation = generated.safety_adaptation ?? null;
      return json({
        session_id: generated.session_id,
        status: "generated",
        version: VERSION,
        ...(workout ?? {}),
        generation_control_status: generated.status,
        context_recalculation_count: generated.context_recalculation_count ?? 0,
        context_recalculation_limit: generated.context_recalculation_limit ?? 3,
        safety_adaptation: safetyAdaptation,
        meta: {
          ...(workout?.meta ?? {}),
          backend_authority: useEnvironmentV3 ? "d_generate_adaptive_session_v3" : "d1_weekly_loop_plus_c4_full_session",
          legacy_scaffold_authority: false,
          environment_code: useEnvironmentV3 ? environmentCode : null,
          weekly_loop: generated.weekly_loop ?? null,
          resumed_existing_session: generated.status === "resume_existing",
          safety_adapted_existing: generated.status === "safety_adapted_existing",
          safety_adaptation: safetyAdaptation,
          generation_control_status: generated.status,
          context_recalculation_count: generated.context_recalculation_count ?? 0,
          context_recalculation_limit: generated.context_recalculation_limit ?? 3,
          coach_note: coachNote,
          format_preference_result: null,
        },
      });
    }

    if (!generated || generated.status !== "generated" || !generated.session_id) {
      const rejectionStatus = String(generated?.status ?? "UNKNOWN");
      const rejectionReason = generated?.reason ?? generated?.code ?? generated?.error ?? generated?.message ?? null;
      console.error(
        `${VERSION}: generation rejected`,
        JSON.stringify({
          status: rejectionStatus,
          reason: rejectionReason,
          duration_minutes: duration,
          readiness,
          target_region: body.target_region ?? null,
          equipment_count: equipment.length,
          injured_zone_count: injuredZones.length,
          environment_code: environmentCode,
        }),
      );
      return json(
        {
          error: "UGEROD n’a pas pu construire une séance suffisamment cohérente avec ce contexte. Réessaie ou ajuste un paramètre.",
          code: "NO_SAFE_COHERENT_SESSION",
          generation_status: rejectionStatus,
        },
        422,
      );
    }

    let formatResult: any = null;
    const preferred = normalizeMechanic(body.format_preference);
    if (preferred) {
      const { data, error } = await supabase.rpc("c4_recompile_session_format", {
        p_user_id: userId,
        p_session_id: generated.session_id,
        p_new_mechanic: preferred,
        p_variant_key: body.format_variant ?? null,
        p_overlays: Array.isArray(body.format_overlays) ? body.format_overlays : [],
      });
      if (error) throw new Error(error.message);
      formatResult = data;
    }

    const { data: stored, error: storedError } = await supabase
      .from("workout_sessions")
      .select("generated_workout, planning_context_json, progression_intent, focus, target_region, context_recalculation_count, context_recalculation_root_session_id, context_recalculation_parent_session_id, planned_environment_code")
      .eq("id", generated.session_id)
      .eq("user_id", userId)
      .single();
    if (storedError) throw new Error(storedError.message);

    const workout = stored.generated_workout ?? generated;
    const weeklyLoop = generated.weekly_loop ?? stored.planning_context_json?.weekly_loop ?? null;
    const coachNote = await getSessionCoachNote(supabase, generated.session_id);

    return json({
      session_id: generated.session_id,
      status: "generated",
      version: VERSION,
      ...(workout ?? {}),
      context_recalculation_count: stored.context_recalculation_count ?? generated.context_recalculation_count ?? 0,
      context_recalculation_limit: generated.context_recalculation_limit ?? 3,
      recalculation_continuity: generated.recalculation_continuity ?? stored.planning_context_json?.recalculation_continuity ?? null,
      meta: {
        ...(workout?.meta ?? generated.meta ?? {}),
        backend_authority: useEnvironmentV3 ? "d_generate_adaptive_session_v3" : "d1_weekly_loop_plus_c4_full_session",
        legacy_scaffold_authority: false,
        environment_code: stored.planned_environment_code ?? (useEnvironmentV3 ? environmentCode : null),
        weekly_loop: weeklyLoop,
        weekly_loop_version: "d1-weekly-loop-v1",
        progression_intent: stored.progression_intent ?? weeklyLoop?.progression_intent ?? null,
        focus: stored.focus ?? weeklyLoop?.focus ?? null,
        target_region: stored.target_region ?? weeklyLoop?.target_region ?? null,
        context_recalculation_count: stored.context_recalculation_count ?? 0,
        context_recalculation_limit: generated.context_recalculation_limit ?? 3,
        context_recalculation_root_session_id: stored.context_recalculation_root_session_id ?? null,
        context_recalculation_parent_session_id: stored.context_recalculation_parent_session_id ?? null,
        recalculation_continuity: generated.recalculation_continuity ?? stored.planning_context_json?.recalculation_continuity ?? null,
        coach_note: coachNote,
        format_preference_result: formatResult,
      },
    });
  } catch (error) {
    const message = error instanceof Error ? error.message : "Unknown coach error";
    console.error(VERSION, message);
    if (/statement timeout|canceling statement due to statement timeout/i.test(message)) {
      return json(
        {
          error: "UGEROD a mis plus de temps que prévu à construire ta séance. Réessaie.",
          code: "GENERATION_TIMEOUT",
        },
        503,
      );
    }
    return json({ error: message }, 400);
  }
});

async function getSessionCoachNote(supabase: any, sessionId: string) {
  const { data, error } = await supabase.rpc("e_session_coach_note", { p_session_id: sessionId });
  if (error) {
    console.error(`${VERSION}: coach note non-blocking`, error.message);
    return null;
  }
  return data ?? null;
}

function normalizeIntent(value: string | null | undefined) {
  const v = String(value ?? "").trim().toUpperCase();
  return ["MAINTAIN", "PROGRESS", "CONSOLIDATE", "DELOAD", "RECALIBRATE", "EXPLORE"].includes(v) ? v : null;
}
function normalizeFocus(value: string | null | undefined) {
  const v = String(value ?? "").trim();
  return ["General Fitness", "Fat Loss", "Muscle Gain", "Strength", "Conditioning"].includes(v) ? v : null;
}
function normalizeLocalDate(value: string | null | undefined) {
  const v = String(value ?? "").trim();
  return /^\d{4}-\d{2}-\d{2}$/.test(v) ? v : null;
}
function normalizeEnvironment(value: string | null | undefined) {
  const v = String(value ?? "").trim().toUpperCase();
  if (["HOME", "HOUSE", "MAISON"].includes(v)) return "HOME";
  if (["BOX", "CROSSFIT", "CROSSFIT_BOX"].includes(v)) return "BOX";
  if (["GYM", "GYM_BOX", "SALLE", "SALLE_DE_SPORT"].includes(v)) return "GYM";
  if (["OUTDOOR", "EXTERIEUR", "EXTÉRIEUR"].includes(v)) return "OUTDOOR";
  return "UNKNOWN";
}
function normalizeMechanic(value: string | null | undefined) {
  const raw = String(value ?? "").trim();
  if (!raw || ["auto", "automatic", "automatique"].includes(raw.toLowerCase())) return null;
  const n = raw.toUpperCase().replace(/[\s\/-]+/g, "_");
  const aliases: Record<string, string> = {
    FORTIME: "FOR_TIME", FOR_TIME: "FOR_TIME", MUSCULATION: "STRENGTH",
    EVERY_X_MIN: "EVERY_X_MINUTES", EVERY_X_MINUTES: "EVERY_X_MINUTES",
    ODD_EVEN: "ODD_EVEN", REP_TARGET: "REP_TARGET", PROGRESSIVE: "PROGRESSIVE_INTERVAL",
    DEATH_BY: "PROGRESSIVE_INTERVAL", DEATH_BY_COUPLET: "PROGRESSIVE_INTERVAL",
  };
  return aliases[n] ?? n;
}
function normalizeExperience(value: unknown) {
  const n = normalize(String(value ?? ""));
  if (n.includes("begin") || n.includes("debut")) return "Débutant";
  if (n.includes("advance") || n.includes("avance")) return "Avancé";
  return "Intermédiaire";
}
function normalizeReadiness(value: number | string | undefined) {
  if (typeof value === "number" && Number.isFinite(value)) return clampInt(Math.round(value), 1, 10);
  const n = normalize(String(value ?? "normal"));
  if (["faible", "low"].includes(n)) return 3;
  if (["olympique", "high"].includes(n)) return 9;
  const parsed = Number(n);
  return Number.isFinite(parsed) ? clampInt(parsed, 1, 10) : 6;
}
function readinessBand(score: number) { if (score <= 4) return "low"; if (score >= 8) return "high"; return "normal"; }
function getMaxComplexity(experience: string, readinessScore: number) {
  let base = experience === "Débutant" ? 3 : experience === "Avancé" ? 5 : 4;
  if (readinessScore <= 4) base -= 1;
  return clampInt(base, 1, 5);
}
function normalize(value: string) { return String(value ?? "").trim().toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, ""); }
function unique(values: any[]) { return Array.from(new Set(values.map((v) => String(v).trim()).filter(Boolean))); }
function clampInt(value: number, min: number, max: number) { return Math.min(max, Math.max(min, Math.round(value))); }
function jsonResponse(body: unknown, status: number) { return new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } }); }

function qualificationFetch(timings: Map<string, number>): typeof fetch {
  return async (input, init) => {
    const url = input instanceof Request ? input.url : String(input);
    if (!/\/rpc\/d_generate_(?:adaptive_session_v[23]|daily_multi_region_v1)(?:\?|$)/.test(url)) return fetch(input, init);
    const started = performance.now();
    const response = await fetch(input, init);
    timings.set("generation_rpc", performance.now() - started);
    const duration = /(?:^|,)\s*transaction;\s*dur=([0-9.]+)(?:[,;\s]|$)/.exec(response.headers.get("Server-Timing") ?? "");
    if (duration && Number.isFinite(Number(duration[1]))) timings.set("postgres_transaction", Number(duration[1]));
    return response;
  };
}
