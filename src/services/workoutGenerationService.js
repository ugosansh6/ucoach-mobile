import { composerOutdoorContext, composerUsesOutdoorEngine } from '../utils/composerOutdoor';
import { supabase } from '../lib/supabase';
import {
  getAuthenticatedUserWithRetry,
  runSupabaseRequestWithAuthRetry,
} from '../lib/supabaseAuthRetry';
import {
  generateWorkoutSession as generateLegacyWorkoutSession,
  reloadWorkoutSession,
} from './workoutService';
import { getCurrentPrimaryGoal } from './goalsService';
import { getComposerForLocalDate } from './composerService';
import { composerPreviewIssue } from '../utils/composerPresentation';
import { COMPOSER_REGION_LABELS, dailyRegionPatch, readDailyRegions } from '../utils/composerPreferences';

function assertDailyRegionCoverage(result) {
  if (result?.reason === 'EXISTING_AUTHORED_SESSION' || result?.status === 'EXISTING_AUTHORED_SESSION') {
    throw new Error('Une séance de Ma semaine est déjà prête pour aujourd’hui. Retrouve-la dans Ma semaine.');
  }
  if (result?.code !== 'DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE') return;
  if (['DAILY_MULTI_REGION_SAFETY_CONFLICT', 'UNKNOWN_PHYSICAL_RESTRICTION'].includes(result.reason)) {
    throw new Error('UGEROD ne peut pas couvrir ces zones en respectant les gênes déclarées.');
  }
  const missing = (result?.missing_regions ?? [])
    .map((region) => COMPOSER_REGION_LABELS[region]).filter(Boolean);
  throw new Error(missing.length
    ? 'Impossible de couvrir ces zones avec cette préparation. Zones à couvrir · ' + missing.join(', ') + '.'
    : 'Impossible de couvrir les zones choisies avec cette préparation.');
}

function localDateKey(date = new Date()) {
  const year = date.getFullYear();
  const month = String(date.getMonth() + 1).padStart(2, '0');
  const day = String(date.getDate()).padStart(2, '0');
  return `${year}-${month}-${day}`;
}

function normalizeEnvironment(value) {
  return String(value ?? '').trim().toUpperCase();
}

function selectedEquipmentNames(preparation) {
  return (Array.isArray(preparation?.equipment) ? preparation.equipment : [])
    .filter(Boolean)
    .filter((name) => name !== 'Poids du corps' && name !== 'Aucun');
}

function injuredZoneNames(preparation) {
  return (Array.isArray(preparation?.painZones) ? preparation.painZones : [])
    .filter(Boolean)
    .filter((zone) => zone !== 'Aucune');
}

async function resolveFocus() {
  try {
    const goal = await getCurrentPrimaryGoal();
    return goal?.name ?? 'General Fitness';
  } catch {
    return 'General Fitness';
  }
}

async function buildSelectedInventory(preparation) {
  const names = selectedEquipmentNames(preparation);
  if (names.length === 0) {
    return {
      inventory: [],
      availableEquipment: [],
    };
  }

  const user = await getAuthenticatedUserWithRetry();

  const inventory = await runSupabaseRequestWithAuthRetry(() => supabase.rpc('resolve_user_equipment_inventory', {
    p_user_id: user.id,
    p_selected_names: names,
    p_policy_key: 'c4-final-default',
    p_environment_code: normalizeEnvironment(preparation?.environmentCode),
  }));

  return {
    inventory: Array.isArray(inventory) ? inventory : [],
    availableEquipment: names,
  };
}

function normalizeEnvironmentControl(data) {
  const status = String(data?.status ?? '').toUpperCase();

  if (['ACTIVE_SESSION_CONFIRM_REQUIRED', 'STARTED_SESSION_PROTECTED'].includes(status)) {
    return {
      controlStatus: 'STARTED_SESSION_CONFIRM_REQUIRED',
      sessionId: data?.session_id ?? null,
      environmentControlStatus: status,
      existingSessionStarted: true,
    };
  }

  if (status === 'EXISTING_GENERATED_SESSION_CONFLICT') {
    return {
      controlStatus: 'ENVIRONMENT_CHANGE_CONFIRM_REQUIRED',
      sessionId: data?.session_id ?? null,
      environmentControlStatus: status,
      existingEnvironmentCode: data?.existing_environment_code ?? null,
      requestedEnvironmentCode: data?.requested_environment_code ?? null,
      existingSessionStarted: false,
    };
  }

  return null;
}

function normalizeCoachControl(data) {
  const status = String(data?.status ?? '').toUpperCase();

  if (!['STARTED_SESSION_CONFIRM_REQUIRED', 'RECALC_LIMIT_REACHED'].includes(status)) {
    return null;
  }

  return {
    controlStatus: status,
    sessionId: data?.session_id ?? null,
    changedFields: Array.isArray(data?.changed_fields) ? data.changed_fields : [],
    warningCode: data?.warning_code ?? null,
    contextRecalculationCount: Number(data?.context_recalculation_count ?? 0),
    contextRecalculationLimit: Number(data?.context_recalculation_limit ?? 3),
    startedAt: data?.started_at ?? null,
    startedLocalDate: data?.started_local_date ?? null,
  };
}

function environmentGenerationError(data, environmentCode) {
  const status = String(data?.status ?? '').toUpperCase();
  const reason = String(
    data?.reason_code ??
      data?.policy?.reason_code ??
      data?.policy?.compiler_status ??
      ''
  ).toUpperCase();

  const messages = {
    SURFACE_REQUIRED_OUTDOOR: 'Choisis le sol avant de valider ta séance extérieure.',
    DURATION_TOO_SHORT_FOR_CONDITIONING_PLUS_HOME_BOX_WOD:
      'La durée choisie est trop courte pour combiner Conditioning et WOD en gardant les deux blocs cohérents.',
    HOME_BOX_WOD_NOT_COMPILABLE_OUTDOOR:
      'UGEROD ne trouve pas de WOD compatible avec ton contexte extérieur actuel.',
    HOME_BOX_WOD_BLOCK_MISSING:
      'UGEROD ne peut pas construire le WOD demandé avec ce contexte.',
    OUTDOOR_CONDITIONING_NOT_COMPILABLE:
      'UGEROD ne trouve pas de bloc Conditioning compatible avec ton contexte actuel.',
    OUTDOOR_SAFETY_OR_FEASIBILITY_CONFLICT:
      'Le contexte extérieur choisi ne permet pas de construire cette séance en respectant les garde-fous.',
  };

  if (messages[reason]) return messages[reason];

  if (status === 'BLOCKED') {
    return `UGEROD ne peut pas construire cette séance ${environmentCode === 'OUTDOOR' ? 'extérieure' : 'en salle'} avec le contexte actuel.`;
  }

  return null;
}

async function generateHomeBoxWorkoutSession(preparation, options = {}) {
  const environmentCode = normalizeEnvironment(preparation?.environmentCode) || 'HOME';
  const focus = await resolveFocus();
  const availableEquipment = selectedEquipmentNames(preparation);
  const regions = readDailyRegions(preparation);

  const data = await runSupabaseRequestWithAuthRetry(() =>
    supabase.functions.invoke('coach-handler', {
      body: {
        duration_minutes: preparation?.duration ?? 45,
        readiness: preparation?.readiness ?? 6,
        available_equipment:
          availableEquipment.length > 0 ? availableEquipment : ['Aucun'],
        injured_zones: injuredZoneNames(preparation),
        target_region: preparation?.region ?? null,
        preferred_regions: regions,
        ...(options?.replaceSessionId ? {
          replace_session_id: options.replaceSessionId,
          replace_started: Boolean(options.replaceStarted),
        } : {}),
        format_preference: null,
        focus_override: focus,
        progression_intent: preparation?.progressionIntent ?? null,
        local_date: localDateKey(),
        force_recalculate_started: Boolean(options?.forceRecalculateStarted),
        protected_session_exercise_ids: Array.isArray(options?.protectedSessionExerciseIds)
          ? options.protectedSessionExerciseIds.filter(Boolean)
          : [],
        environment_code: environmentCode,
        surface_code: preparation?.surfaceCode ?? null,
        environment_format_code: null,
        gym_execution_style: null,
      },
    })
  );

  assertDailyRegionCoverage(data);
  if (data?.error) {
    throw new Error(data.error);
  }

  const control = normalizeCoachControl(data);
  if (control) return control;

  if (!data?.session_id) {
    throw new Error("La génération n'a pas retourné de session_id.");
  }

  const reloaded = await reloadWorkoutSession({
    sessionId: data.session_id,
    preparationSnapshot: preparation,
  });

  return {
    ...reloaded,
    backendVersion: data?.version ?? reloaded?.backendVersion ?? null,
    coachNote: data?.meta?.coach_note ?? reloaded?.coachNote ?? null,
    generationControlStatus:
      data?.generation_control_status ??
      data?.meta?.generation_control_status ??
      reloaded?.generationControlStatus ??
      null,
    safetyAdaptation:
      data?.safety_adaptation ??
      data?.meta?.safety_adaptation ??
      reloaded?.safetyAdaptation ??
      null,
    meta: {
      ...(reloaded?.meta ?? {}),
      ...(data?.meta ?? {}),
      environment_code: environmentCode,
    },
  };
}

async function generateEnvironmentWorkoutSession(preparation, options) {
  const environmentCode = normalizeEnvironment(preparation?.environmentCode);
  const regions = readDailyRegions(preparation);
  const [focus,{inventory,availableEquipment}]=await Promise.all([
    resolveFocus(),
    buildSelectedInventory(preparation),
  ]);

  const params = {
    p_environment_code: environmentCode,
    p_surface_code: preparation?.surfaceCode ?? null,
    p_requested_format_code: preparation?.formatCode ?? null,
    p_execution_style: preparation?.executionStyle ?? null,
    p_user_focus: focus,
    p_duration_minutes: preparation?.duration ?? 45,
    p_readiness: String(preparation?.readiness ?? 6),
    p_target_region: preparation?.region ?? null,
    p_preferred_regions: regions,
    ...(options?.replaceSessionId ? { p_replace_session_id: options.replaceSessionId } : {}),
    p_progression_intent: preparation?.progressionIntent ?? 'MAINTAIN',
    p_zone_terms: injuredZoneNames(preparation),
    p_inventory: inventory,
    p_available_equipment: availableEquipment,
    p_outdoor_place_code: preparation?.outdoorPlaceCode ?? null,
    p_reliable_distance: Boolean(preparation?.reliableDistance),
    p_running_allowed: preparation?.runningAllowed !== false,
    p_calibration_opportunity: Boolean(preparation?.calibrationOpportunity),
    p_max_complexity: 3,
    p_max_difficulty: 'Intermédiaire',
    p_candidate_count: environmentCode === 'OUTDOOR' ? 8 : 20,
    p_policy_key: 'c4-final-default',
    p_start_now: false,
    p_anchor_date: localDateKey(),
  };

  const response = await runSupabaseRequestWithAuthRetry(() =>
    supabase.functions.invoke(
      'environment-session-handler',
      {
        body: { params },
      }
    )
  );

  if (!response?.ok) {
    throw new Error(
      response?.error ?? 'Impossible de générer la séance pour cet environnement.'
    );
  }

  const data = response?.result ?? null;
  assertDailyRegionCoverage(data);

  if (data?.status === 'ENVIRONMENT_GENERATION_NOT_READY') {
    const reason =
      data?.policy?.reason_code ??
      data?.policy?.compiler_status ??
      'ENVIRONMENT_GENERATION_NOT_READY';
    throw new Error(`Génération ${environmentCode} indisponible : ${reason}.`);
  }

  const control = normalizeEnvironmentControl(data);
  if (control) return control;

  const friendlyError = environmentGenerationError(data, environmentCode);
  if (friendlyError) {
    throw new Error(friendlyError);
  }

  if (!data?.session_id) {
    throw new Error("La génération environnement n'a pas retourné de session_id.");
  }

  const reloaded = await reloadWorkoutSession({
    sessionId: data.session_id,
    preparationSnapshot: preparation,
  });

  return {
    ...reloaded,
    generationControlStatus:
      String(data?.status ?? '').toLowerCase() === 'resume_existing'
        ? 'resume_existing'
        : reloaded?.generationControlStatus ?? null,
  };
}

export async function replaceWorkoutSessionByUser(sessionId, { allowStarted = false } = {}) {
  if (!sessionId) {
    throw new Error('Aucune séance à remplacer.');
  }

  const data = await runSupabaseRequestWithAuthRetry(() =>
    supabase.rpc('replace_workout_session_by_user_v1', {
      p_session_id: sessionId,
      p_allow_started: Boolean(allowStarted),
    })
  );

  if (data?.status === 'STARTED_SESSION_CONFIRM_REQUIRED') {
    const error = new Error('Cette séance a réellement commencé. Confirme la création d’une nouvelle séance.');
    error.code = 'STARTED_SESSION_CONFIRM_REQUIRED';
    throw error;
  }

  if (!data?.replaced) {
    throw new Error('La séance actuelle ne peut pas être remplacée.');
  }

  return data;
}

export async function discardUnstartedWorkoutSession(sessionId) {
  if (!sessionId) {
    throw new Error('Aucune séance à remplacer.');
  }

  const data = await runSupabaseRequestWithAuthRetry(() =>
    supabase.rpc(
      'discard_unstarted_workout_session_v1',
      { p_session_id: sessionId }
    )
  );

  if (data?.status === 'STARTED_SESSION_PROTECTED') {
    throw new Error(
      'Cette séance a déjà démarré : elle doit être reprise et ne peut plus être remplacée.'
    );
  }

  if (!data?.discarded) {
    throw new Error('La séance précédente ne peut pas être remplacée.');
  }

  return data;
}

export async function generateWorkoutSession(preparation, options = {}) {
  const environmentCode = normalizeEnvironment(preparation?.environmentCode) || 'HOME';
  const regions = readDailyRegions(preparation);
  const dailyPreparation = { ...preparation, ...dailyRegionPatch(regions) };

  if (['HOME', 'BOX'].includes(environmentCode)) {
    return generateHomeBoxWorkoutSession(
      {
        ...dailyPreparation,
        environmentCode,
      },
      options
    );
  }

  if (['GYM', 'OUTDOOR'].includes(environmentCode)) {
    return generateEnvironmentWorkoutSession(dailyPreparation, options);
  }

  if (regions.length > 1) throw new Error('Choisis un environnement pour générer cette séance multizone.');
  return generateLegacyWorkoutSession(preparation, options);
}

/**
 * MSW-015 / MSW-045: finalize the selected Composer structure on day J.
 * Unlike a free workout generation this RPC never selects replacement
 * exercises or substitutes another mechanic. Every error is explicit.
 */
export async function finalizeComposerWorkoutSession({
  planItemId, localDate, preparation,
} = {}) {
  if (!planItemId || !/^\d{4}-\d{2}-\d{2}$/.test(String(localDate ?? ''))) {
    throw new Error('Le créneau Composer ou sa date est manquant.');
  }
  if (localDate !== localDateKey()) {
    throw new Error('La séance composée ne peut être finalisée que le jour prévu.');
  }
  const planned = await getComposerForLocalDate(localDate, planItemId);
  if (!planned || planned.planItemId !== planItemId) {
    throw new Error('La composition du jour est introuvable : reviens dans Ma semaine.');
  }
  const plannedDuration = Number(planned.draft?.duration_minutes ?? 0);
  if (plannedDuration !== Number(preparation?.duration)) {
    throw new Error(`Cette séance a été composée pour ${plannedDuration} min. Le nouveau créneau demande une adaptation de la structure avant de la lancer.`);
  }
  if (String(planned.draft?.environment_code ?? '').toUpperCase() !== normalizeEnvironment(preparation?.environmentCode)) {
    throw new Error('Le lieu a changé : certains mouvements doivent être revalidés avant de lancer.');
  }
  const user = await getAuthenticatedUserWithRetry();
  const painZones = Array.isArray(preparation?.painZones)
    ? preparation.painZones.filter(Boolean) : [];
  if (!painZones.length) throw new Error('Confirme les gênes du jour avant de lancer ta séance.');
  const equipped = selectedEquipmentNames(preparation);
  const outdoorContext = normalizeEnvironment(preparation?.environmentCode) === 'OUTDOOR'
    ? composerOutdoorContext(preparation, planned.draft.outdoor_context)
    : null;
  const useOutdoorCompiler = outdoorContext !== null &&
    (composerUsesOutdoorEngine(planned.draft) || outdoorContext.running_allowed === false);
  let result;
  try {
    result = await runSupabaseRequestWithAuthRetry(() =>
      supabase.rpc(useOutdoorCompiler ? 'week_compile_composer_outdoor_day_j_v1' : 'week_compile_composer_day_j_v1', {
        ...(useOutdoorCompiler ? { p_outdoor_context: outdoorContext } : {}),
        p_user_id: user.id,
        p_plan_item_id: planItemId,
        p_local_date: localDate,
        p_readiness: Math.round(Number(preparation?.readiness ?? 6)),
        p_pain_zones: painZones,
        p_available_equipment: equipped,
        p_environment_code: normalizeEnvironment(preparation?.environmentCode),
      })
    );
  } catch (cause) {
    // A personal program carries authored doses not supported by the ordinary
    // Composer editor. Do not route its compatibility errors to that editor.
    const message = String(cause?.message ?? cause);
    if (message.includes('OUTDOOR_RUNNING_NOT_ALLOWED')) {
      result = { status: 'RECOMPOSITION_REQUIRED', reason: 'OUTDOOR_RUNNING_NOT_ALLOWED' };
    } else {
      if (planned.draft?.personal_program_version === 'PERSONAL_PROGRAM_V1' &&
          /COMPOSER_EXERCISE_INCOMPATIBLE_/.test(message)) {
        const error = new Error('Le matériel ou le lieu du jour ne permet pas de réaliser ce programme. Reviens au check-in pour vérifier tes choix. La séance planifiée est conservée.');
        error.code = 'PERSONAL_PROGRAM_CONTEXT_INCOMPATIBLE';
        throw error;
      }
      if (/COMPOSER_MANUAL_/.test(message)) {
        const error = new Error('Les paramètres personnalisés doivent être ajustés au contexte du jour. Reviens à Ma semaine pour modifier le dosage ou la mécanique.');
        error.code = 'COMPOSER_NEEDS_RECOMPOSITION'; error.field = 'exercises'; throw error;
      }
      const skillIssue = message.match(/COMPOSER_(SKILL|CARDIO|WOD)_RECOMPOSITION_REQUIRED_([A-Z0-9_]+)/);
      if (skillIssue) {
        const error = new Error(composerPreviewIssue({ block_type: skillIssue[1], reason: skillIssue[2] }));
        error.code = 'COMPOSER_NEEDS_RECOMPOSITION';
        error.blockType = skillIssue[1]; error.reason = skillIssue[2];
        throw error;
      }
      if (message.includes('COMPOSER_STRENGTH_RECOMPOSITION_REQUIRED')) {
        const error = new Error('La forme du jour ou le matériel modifie le dosage : la séance personnalisée doit être ajustée dans Ma semaine avant de commencer.');
        error.code = 'COMPOSER_NEEDS_RECOMPOSITION';
        error.blockType = 'STRENGTH'; error.reason = 'STRENGTH_TIME_MISMATCH';
        throw error;
      }
      if (/COMPOSER_(EXERCISE_INCOMPATIBLE|UNKNOWN_EXERCISE|MECHANIC_NOT_EXECUTABLE|DENSITY_EXCEEDS_BUDGET)/.test(message)) {
        const error = new Error('Cette composition ne correspond plus au contexte du jour. Reviens à Ma semaine pour ajuster les mouvements, le matériel ou le format, puis confirme à nouveau.');
        error.code = 'COMPOSER_NEEDS_RECOMPOSITION'; error.field = 'exercises'; throw error;
      }
      throw cause;
    }
  }
  if (result?.reason === 'OUTDOOR_RUNNING_NOT_ALLOWED') {
    const error = new Error(composerPreviewIssue(result));
    error.code = 'COMPOSER_NEEDS_RECOMPOSITION';
    error.field = 'exercises';
    throw error;
  }
  if (result?.status === 'OTHER_SESSION_ACTIVE') {
    return {
      controlStatus: 'COMPOSER_OTHER_SESSION_ACTIVE',
      sessionId: result.session_id,
    };
  }
  if (!['READY', 'ALREADY_READY'].includes(result?.status) || !result?.session_id) {
    throw new Error('La composition ne peut pas être finalisée pour le moment.');
  }
  const loaded = await reloadWorkoutSession({
    sessionId: result.session_id,
    preparationSnapshot: preparation,
  });
  return {
    ...loaded,
    meta: { ...(loaded.meta ?? {}), source: 'w11_composer',
      environment_code: normalizeEnvironment(preparation?.environmentCode) },
    generationControlStatus: result.status === 'ALREADY_READY' ? 'resume_existing' : 'composer_day_j_finalized',
  };
}
