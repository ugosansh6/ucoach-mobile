// Presentation only: doses and duration checks remain owned by the backend.
export function composerDurationSummary(assessment, budgetMinutes) {
  if (assessment?.time?.prescribed_seconds == null) return null;
  const seconds = Number(assessment?.time?.prescribed_seconds);
  if (!Number.isFinite(seconds) || seconds < 0) return null;
  const estimate = Math.round(seconds / 60);
  const status = assessment.status === 'READY' ? 'Durée compatible.'
    : seconds < Number(budgetMinutes) * 60 ? 'Le bloc ne remplit pas le temps prévu.'
      : 'Le bloc dépasse le temps prévu.';
  return `${budgetMinutes} min prévues · environ ${estimate} min estimées, récupérations et installation comprises. ${status}`;
}

// Match the explicit load semantics already used by the workout service.
export function prescriptionLoadUnit(scope) {
  if (scope === 'per_implement') return 'kg / haltère';
  if (scope === 'total_external') return 'kg au total';
  return 'kg';
}

export function formatComposerDose(dose, blockType, block = null, { compactCard = false } = {}) {
  if (!dose) return '';
  if (blockType === 'CARDIO') return dose.text ?? dose.prescription_json?.text ?? 'Protocole cardio';
  if (blockType === 'TABATA') return dose.intervals_per_exercise
    ? `${dose.intervals_per_exercise} passages · 20 s effort / 10 s repos`
    : '20 s effort / 10 s repos';
  const parts = [];
  const p = dose.prescription_json ?? {};
  const mode=p.execution_side_mode??dose.execution_side_mode;
  const side=p.execution_side??dose.execution_side;
  const modeLabel=mode==='alternate_sets'?'alterner le côté à chaque série'
    :mode==='alternating'?(blockType==='WOD'?'alterner les côtés':'alterner les côtés pendant la série')
    :mode==='single_side'&&['left','right'].includes(side)?(side==='left'?'côté gauche uniquement':'côté droit uniquement')
    :mode==='successive'?'un côté puis l’autre':null;
  const directionLabel=(p.direction_semantics??dose.direction_semantics)==='total'?(p.direction_instruction??dose.direction_instruction):null;
  let work = '';
  if (blockType === 'WOD' && block?.parameters) {
    const protocolDose = composerProgressionDose(dose, block);
    if (protocolDose) return modeLabel ? protocolDose+' · '+modeLabel : protocolDose;
    if (block.mechanic === 'HIIT' && Number(block.parameters.work_seconds) > 0) {
      return `${block.parameters.work_seconds} s effort${modeLabel ? ' · ' + modeLabel : ''}`;
    }
  }
  const count=p.execution_target_count??dose.execution_target_count;
  const countUnit=p.count_unit??dose.count_unit;
  const countScope=p.count_semantics??dose.count_semantics;
  if(count!=null&&countUnit)work=`${count} ${countUnit}${countScope==='per_side'?' / côté':countScope==='total'?' au total':''}`;
  else if (dose.reps != null && Number.isFinite(Number(dose.reps))) {
    work = `${dose.reps} reps${(p.reps_semantics ?? dose.reps_semantics) === 'per_side' ? ' / côté' : directionLabel ? ' au total' : ''}`;
  } else if (dose.duration_seconds != null) work = `${dose.duration_seconds} s${(p.duration_semantics ?? dose.duration_semantics)==='per_side'?' / côté':''}`;
  else if (dose.distance_meters != null) work = `${dose.distance_meters} m${(p.distance_semantics ?? dose.distance_semantics)==='per_side'?' / côté':''}`;
  const sets = dose.sets ?? (block?.mechanic === 'SETS_REPS' ? block.parameters?.sets : null);
  if (work) parts.push(sets ? `${sets}${compactCard ? ` série${Number(sets) === 1 ? '' : 's'}` : ''} × ${work}` : work);
  if(work&&modeLabel)parts.push(modeLabel);
  if(work&&directionLabel)parts.push(directionLabel);
  const movementLabel=p.movement_instruction??dose.movement_instruction;
  if(work&&movementLabel)parts.push(movementLabel);
  const assistance = p.assistance_kg ?? dose.assistance_kg;
  if (typeof assistance === 'number' && Number.isFinite(assistance) && assistance >= 0) {
    parts.push(assistance.toLocaleString('fr-FR') + ' kg d’assistance');
  } else if (!compactCard) {
    const loadScope = p.load_scope ?? dose.load_scope;
    const loadUnit = prescriptionLoadUnit(loadScope);
    if (dose.load_kg != null) parts.push(`${dose.load_kg} ${loadUnit}`);
    else if (dose.band_resistance_label) parts.push(`Élastique ${dose.band_resistance_label}`);
    else if (loadScope === 'per_implement' || loadScope === 'total_external') parts.push(`Charge à renseigner (${loadUnit})`);
  }
  if (dose.rest_seconds && ['STRENGTH', 'SKILL'].includes(blockType)) {
    parts.push(compactCard ? `repos ${dose.rest_seconds} s` : `${dose.rest_seconds} s repos`);
  }
  return parts.join(' · ') || 'Dosage à calibrer';
}

export function composerMovementAction(count, limit) {
  if (!count) return 'Choisir un mouvement';
  return count >= limit ? 'Remplacer un mouvement' : 'Ajouter ou remplacer un mouvement';
}

export function composerMechanicDescription(option) {
  if (option.available === false) {
    const reasons = (option.details ?? []).join(' ');
    if (/ATHLETE_WORKLOAD|VOLUME_EXCEEDS|TOO_MUCH/.test(reasons)) return 'Le volume de ce protocole dépasse la charge validée pour ton profil. Essaie une durée plus courte ou d’autres mouvements.';
    if (/TOO_SHORT|FAILURE_TOO_EARLY|UNDERFILLED/.test(reasons)) return 'Ce protocole se terminerait trop tôt pour le temps prévu. Ajuste la durée ou les mouvements.';
    if (/NO_COMPLETE_CYCLE|PARTIAL_CYCLE/.test(reasons)) return 'La durée ne permet pas un cycle complet avec ces mouvements.';
    return option.reason;
  }
  return {
    AMRAP: 'Répète les exercices dans l’ordre jusqu’à la fin du temps.',
    EMOM: 'À chaque minute, passe au mouvement suivant. Récupère sur le temps restant.',
    CIRCUIT: 'Enchaîne les exercices sur le nombre de tours prévu.',
    FOR_TIME: 'Termine les tours prévus avant la limite de temps.',
    HIIT: 'Alterne les périodes d’effort et de récupération.',
  }[option.key] || option.description;
}

export function composerMechanicIdentity(option) {
  return option ? `${option.key}:${option.variant_key ?? ''}` : null;
}

export function composerWodTimeSummary(block) {
  if (!block?.time) return null;
  const time = block.time;
  const semantic = time.duration_semantic;
  const planned = Number(time.budget_minutes ?? block.minutes);
  const estimate = Number(time.prescribed_seconds);
  const estimated = time.prescribed_seconds != null && Number.isFinite(estimate)
    ? ` · environ ${Math.round(estimate / 60)} min estimées` : '';
  const p = block.parameters ?? {};
  if (semantic === 'fixed_duration') {
    return `${planned} min réservées${estimated}. La durée exécutée suit les cycles complets du protocole.`;
  }
  if (semantic === 'time_cap') {
    const cap = Number(p.cap_seconds ?? p.time_limit_seconds);
    return `${planned} min réservées${Number.isFinite(cap) ? ` · limite ${cap / 60} min` : ''}${estimated}. Fin possible avant la limite.`;
  }
  return `${planned} min réservées${estimated}. La fin dépend du volume à réaliser.`;
}

export function composerWodProtocol(block) {
  if (!block) return null;
  const p = block.parameters;
  if (p) {
    const rest = p.rest_between_rounds_seconds;
    switch (block.mechanic) {
      case 'AMRAP': return `${p.duration_minutes} min · répète les mouvements dans l’ordre`;
      case 'EMOM': return `${p.cycles} cycles · ${p.station_seconds} s par mouvement`;
      case 'FOR_TIME': return `${p.rounds} tours · limite ${Number(p.cap_seconds) / 60} min`;
      case 'CIRCUIT': return `${p.rounds} tours${rest != null ? ` · ${rest} s repos entre les tours` : ''}`;
      case 'HIIT': return `${p.rounds} tours · ${p.work_seconds} s effort / ${p.rest_seconds} s repos`;
      case 'LADDER': case 'COUPLET': return `${p.rungs} étapes · ${p.sequence_direction === 'descending' || block.variant_key === 'DESCENDING_COUPLET' ? 'répétitions décroissantes' : 'répétitions croissantes'}`;
      case 'PYRAMID': return `${p.cycles} cycles · progression ${(p.multipliers ?? []).join(' → ')}`;
      case 'CHIPPER': return 'Un seul passage · termine le volume de chaque mouvement';
      case 'REP_TARGET': return `${p.total_rep_target} répétitions au total · volumes répartis par mouvement`;
      case 'EVERY_X_MINUTES': return `${p.cycles} départs · un départ toutes les ${p.interval_seconds} s`;
      case 'ODD_EVEN': return `${p.cycles} cycles · mouvements alternés toutes les ${p.station_seconds} s`;
      case 'PROGRESSIVE_INTERVAL': return `${p.interval_seconds} s par étape · arrêt à l’échec ou à la limite ${Number(p.time_limit_seconds) / 60} min`;
      case 'SETS_REPS': return `${p.sets} séries · ${p.rest_between_exercises_seconds} s repos`;
      case 'DECK': return `${p.cards} cartes · 4 mouvements associés aux couleurs des cartes`;
      default: return null;
    }
  }
  const parts = [];
  if (block.rounds != null) parts.push(`${block.rounds} ${block.mechanic === 'EMOM' || block.mechanic === 'HIIT' ? 'cycles' : 'tours'}`);
  if (block.work_seconds != null && block.rest_seconds != null) parts.push(`${block.work_seconds} s effort / ${block.rest_seconds} s repos`);
  return parts.join(' · ') || null;
}

function composerProgressionDose(dose, block) {
  const p = dose.prescription_json ?? {};
  const overlay = p.mechanic_overlay ?? {};
  const params = block.parameters;
  const suffix = p.reps_semantics === 'per_side' ? ' / côté' : '';
  if (block.mechanic === 'DECK') return 'Répétitions données par chaque carte';
  const base = Number(overlay.start_reps ?? overlay.base_reps ?? p.execution_target_reps ?? p.reps_min);
  const increment = Number(overlay.increment_reps);
  if (['LADDER', 'COUPLET', 'PROGRESSIVE_INTERVAL'].includes(block.mechanic) && Number.isFinite(base) && Number.isFinite(increment)) {
    if (block.mechanic === 'PROGRESSIVE_INTERVAL') return `${base} reps au départ · +${increment} par étape${suffix}`;
    const descending = params.sequence_direction === 'descending' || block.variant_key === 'DESCENDING_COUPLET';
    const first = descending ? Number(overlay.first_stage_reps ?? base + (params.rungs - 1) * increment) : base;
    const last = descending ? base : base + (params.rungs - 1) * increment;
    return `${first} → ${last} reps · ${descending ? '−' : '+'}${increment} par étape${suffix}`;
  }
  if (block.mechanic === 'PYRAMID' && Number.isFinite(base) && Array.isArray(params.multipliers)) {
    return `${params.multipliers.map((n) => n * base).join(' → ')} reps${suffix}`;
  }
  return null;
}

export function composerPreviewIssue(issue, environmentCode = 'BOX') {
  if (issue?.reason === 'OUTDOOR_RUNNING_NOT_ALLOWED') {
    return 'Ce lieu ne permet pas de courir. Retire les exercices de course ou modifie le contexte extérieur.';
  }
  if (issue?.block_type === 'SKILL') {
    const reasons = {
      OUTDOOR_GYM_UNAVAILABLE: 'Aucun exercice Gym extérieur compatible avec le matériel déclaré. Vérifie ton matériel ou utilise un WOD.',
      OUTDOOR_GYM_CATALOG_REQUIRED: 'Choisis un mouvement dans le catalogue Gym extérieur ou précise un apprentissage technique.',
      SKILL_MAX_THREE_EXERCISES: 'Le Skill se concentre sur trois mouvements maximum. Retire un mouvement ou répartis le travail dans un autre bloc.',
      SKILL_TARGET_UNAVAILABLE: 'Ce parcours technique n’est plus disponible. Choisis un autre mouvement cible.',
      SKILL_TARGET_NOT_FEASIBLE: 'Ce mouvement cible ne dispose pas d’étape compatible avec ton contexte actuel. Ajuste le matériel ou choisis un autre parcours.',
      SKILL_LESSON_EXCEEDS_THREE: 'Cette leçon technique demande plus de trois exercices. UGEROD conserve les étapes nécessaires : choisis un autre parcours pour cette séance.',
      SKILL_LESSON_CHANGED: 'Les exercices choisis ne correspondent plus à la leçon technique. Reviens aux mouvements pour actualiser la proposition ou retire l’objectif technique.',
      SKILL_CONTEXT_INCOMPATIBLE: 'Un exercice du Skill ne convient pas au matériel, au lieu ou à tes capacités du jour. Ajuste les mouvements ou le contexte.',
      SKILL_TIME_MISMATCH: 'Le Skill ne tient pas dans le temps réservé, récupérations comprises. Augmente sa durée ou retire un mouvement.',
      SKILL_TEST_CONFIRMATION_REQUIRED: 'Ce Skill demande un test contrôlé. Une séance de pratique ne peut pas le lancer automatiquement.',
    };
    return reasons[issue.reason] ?? 'Le Skill ne peut pas être validé. Ajuste sa durée, ses mouvements ou son objectif technique.';
  }
  if (issue?.block_type === 'CARDIO' && String(issue.reason).startsWith('OUTDOOR_')) return ({
    OUTDOOR_CONTEXT_REQUIRED: 'Précise le contexte extérieur avant de recalculer la course.',
    OUTDOOR_SURFACE_REQUIRED: 'Précise le lieu et le terrain de ta séance extérieure.',
    OUTDOOR_RUNNING_UNAVAILABLE: 'La course est désactivée : retire Cardio extérieur et conserve Gym ou WOD.',
    OUTDOOR_RUNNING_CONTEXT_INCOMPATIBLE: 'La course ne convient pas au contexte du jour. Ajuste la structure ou le contexte.',
  })[issue.reason] ?? 'Le protocole de course doit être adapté au contexte extérieur.';
  if (issue?.block_type === 'CARDIO') return issue.reason === 'CARDIO_EQUIPMENT_REQUIRED'
    ? 'Aucune machine cardio compatible. Modifie ton matériel ou retire le bloc Cardio.'
    : 'Le protocole cardio doit être actualisé. Reviens aux mouvements pour le recalculer avec ton contexte.';
  if (issue?.block_type === 'WOD') {
    if (issue.reason === 'PREMIUM_REQUIRED') return 'Cette mécanique nécessite Premium. Choisis une autre mécanique.';
    if (issue.reason === 'EXERCISE_COUNT') return 'Le nombre de mouvements ne convient pas à cette mécanique. Ajuste les mouvements ou choisis une autre mécanique.';
    return 'Le WOD ne peut pas être validé avec cette durée et ces mouvements. Ajuste les mouvements, la durée ou la mécanique.';
  }
  const label = environmentCode === 'GYM' ? 'Musculation' : 'Renforcement';
  return `Le bloc ${label} ne correspond pas au temps prévu : ${Math.round(Number(issue?.time?.prescribed_seconds ?? 0) / 60)} min estimées, récupérations comprises, pour ${issue?.block_minutes} min prévues. Reviens ajuster les mouvements ou la structure.`;
}

export function currentComposerAssessment(result, resultSignature, requestSignature, loading, error) {
  return !loading && !error && resultSignature === requestSignature ? result : null;
}

// Actionable Composer diagnostics: do not claim a rejected runtime is playable.
export function composerMechanicAdjustmentReason(option) {
  if(option?.reason_code==='EXERCISE_COUNT') return 'Choisis entre '+(option.contract?.min_exercises??'?')+' et '+(option.contract?.max_exercises??'?')+' mouvements pour cette mécanique.';
  if(option?.reason_code==='EXERCISE_INCOMPATIBLE') return 'Vérifie le matériel et le lieu des mouvements sélectionnés.';
  const reasons=(Array.isArray(option?.details)?option.details:[]).join(' ');
  if(/ATHLETE_WORKLOAD|VOLUME_EXCEEDS/.test(reasons)) return 'Le dosage calculé dépasse la charge de travail validée. Ajuste les mouvements ou choisis une autre mécanique.';
  if(/PREP_ONLY|WOD_ROLE/.test(reasons)) return 'Un mouvement de préparation ne convient pas à ce WOD. Ajuste les mouvements.';
  if(/COMPLEXITY|TECHNICAL/.test(reasons)) return 'La difficulté technique du protocole nécessite une adaptation.';
  if(/DURATION|TIME_CAP|CYCLE/.test(reasons)) return 'Le protocole ne respecte pas la durée ou les cycles requis. Ajuste la durée ou les mouvements.';
  if(/PROFILE_UNRESOLVED/.test(reasons)) return 'Le suivi de ce mouvement n’est pas compatible avec cette mécanique.';
  return String(option?.reason??'Le protocole doit être adapté.').replaceAll('ce format','cette mécanique').replaceAll('un autre format','une autre mécanique');
}
export function composerWodRegionAdvisory(block){
  return (block?.time?.advisories??[]).some(code=>['EXPLICIT_TARGET_REGION_COHERENCE','EXPLICIT_TARGET_REGION_COHERENCE_60','BACK_PRIMARY_MUSCLE_REQUIRED'].includes(code))
    ? 'Les mouvements sollicitent aussi d’autres zones que celle privilégiée. Tu peux conserver cette séance.' : null;
}

export function composerWodDurationAdvisory(block) {
  if((block?.time?.advisories??[]).includes('DOSE_ADAPTED_TO_CONTEXT'))return 'UGEROD a réduit le dosage pour conserver tes mouvements et une mécanique réalisable.';
  if((block?.time?.advisories??[]).includes('DECK_TOO_SHORT_FOR_WOD_BUDGET'))return 'Paquet réduit : la mécanique reste jouable dans le temps prévu.';
  return (block?.time?.advisories??[]).some(code=>['LADDER_ATHLETE_VOLUME_TOO_SHORT_FOR_BUDGET','PROGRESSIVE_EXPECTED_FAILURE_TOO_EARLY_FOR_BUDGET'].includes(code))
    ? 'Le WOD peut se terminer avant la durée prévue. Tu peux conserver ce protocole sans augmenter le volume.' : null;
}
