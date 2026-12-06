-- Execute the whole file in one DEV connection with psql and ON_ERROR_STOP.
-- The candidate identities and inherited analogue scores below are synthetic test data.
begin;
set local lock_timeout = '4s';
set local statement_timeout = '35s';

\ir catalogue_extension_20261206_fixture.sql

-- Candidate 12 stays outside automatic selection while dorsiflexion is qualified.
insert into public.exercises (
  id,name,display_name,description,exercise_type,movement_pattern,body_region,usable_for,wod_role,
  movement_side,prescription_type,tracking_modes
) values (
  'EXQ120612','Wall Tibialis Raise','Tibialis Raise au mur','Dorsiflexion active de cheville contre un mur.',
  'strength','Ankle Dorsiflexion','Lower',array[]::text[],'prep_only','Bilateral','reps_standard',array['reps']
);
insert into public.exercise_muscles (exercise_id,muscle_id,priority) values ('EXQ120612','M19','primary');

set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000120601';

do $qa$
declare
  u uuid := auth.uid();
  beginner uuid := '00000000-0000-0000-0000-000000120602';
  ids text[] := array['EXQ120603','EXQ120605','EXQ120621','EXQ1206101'];
  gear text[] := array['E08','E10','E65','E05','E52','E03'];
  bands jsonb := '[{"equipment_id":"E05","resistance_label":"Légère"},{"equipment_id":"E05","resistance_label":"Moyenne"},{"equipment_id":"E05","resistance_label":"Forte"}]';
  dumbbells jsonb := '[{"equipment_id":"E10","quantity":1},{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":8}]';
  mismatched jsonb := '[{"equipment_id":"E10","quantity":1},{"equipment_id":"E03","quantity":1,"inventory_mode":"fixed_load","load_kg":8},{"equipment_id":"E03","quantity":1,"inventory_mode":"fixed_load","load_kg":10}]';
  dose jsonb;
  compatible jsonb;
  env text;
  draft jsonb;
  preview jsonb;
  compiled jsonb;
  resumed jsonb;
  checkpoint jsonb;
  completed jsonb;
  results jsonb;
  item uuid;
  session uuid;
begin
  if (select count(*) from public.muscles where id in ('M17','M18','M19') and local_fatigue_eligible) <> 3
    or (select count(*) from public.equipment where id between 'E53' and 'E66') <> 14 then
    raise exception 'Référentiels incomplets ou non idempotents';
  end if;
  if (select count(*) from public.exercise_muscles where exercise_id in ('EX584','EX585') and muscle_id='M17' and priority='primary') <> 2
    or not exists (select 1 from public.exercise_muscles where exercise_id='GYM025' and muscle_id='M18' and priority='primary')
    or exists (select 1 from public.exercise_muscles where exercise_id='GYM025' and muscle_id='M06' and priority='primary')
    or not exists (select 1 from public.exercise_muscles where exercise_id='EXQ120612' and muscle_id='M19' and priority='primary') then
    raise exception 'Associations anatomiques inattendues';
  end if;

  if not public.exercise_equipment_compatible(ids[1],'[{"equipment_id":"E08","quantity":1}]')
    or not public.exercise_equipment_compatible(ids[1],'[{"equipment_id":"E10","quantity":1}]')
    or public.exercise_equipment_compatible(ids[1],'[]')
    or public.exercise_equipment_compatible(ids[2],'[{"equipment_id":"E49","quantity":1}]')
    or not public.exercise_equipment_compatible(ids[2],'[{"equipment_id":"E65","quantity":1}]')
    or public.exercise_equipment_compatible(ids[3],'[{"equipment_id":"E05","quantity":1}]')
    or not public.exercise_equipment_compatible(ids[3],'[{"equipment_id":"E05","quantity":1},{"equipment_id":"E52","quantity":1}]')
    or public.exercise_equipment_compatible(ids[4],mismatched)
    or not public.exercise_equipment_compatible(ids[4],dumbbells) then
    raise exception 'Contrat matériel du pilote';
  end if;

  foreach env in array array['HOME','BOX','GYM','OUTDOOR'] loop
    compatible := public.week_composer_exercise_compatibility_v1(ids,array[]::text[],env);
    if (select count(*) from jsonb_each(compatible)) <> 4
      or exists (select 1 from jsonb_each(compatible) x where x.value->>'equipment_ok' is distinct from 'false') then
      raise exception 'Disponibilité sans matériel dans %',env;
    end if;
  end loop;

  dose := public.c2_solver_prescription(u,ids[1],'{"density":{"score":50}}','STRENGTH','MAINTAIN','[]');
  if (dose->>'reps_min',dose->>'reps_max',dose->>'reps_semantics') is distinct from ('5','8','total') then
    raise exception 'Dose automatique des pompes %',dose;
  end if;
  dose := public.c2_solver_prescription(beginner,ids[2],'{"density":{"score":50}}','STRENGTH','MAINTAIN','[]');
  if (dose->>'duration_seconds_min',dose->>'duration_seconds_max') is distinct from ('30','40') or dose->>'reps_min' is not null then
    raise exception 'Maintien isométrique %',dose;
  end if;
  dose := public.c2_solver_prescription(u,ids[3],'{"readiness":{"band":"normal"}}','STRENGTH','PROGRESS',bands);
  if (dose->>'band_resistance_semantics',dose->>'band_resistance_level') is distinct from ('resistance','strong')
    or dose->>'load_kg' is not null then
    raise exception 'Résistance de la bande %',dose;
  end if;
  dose := public.c2_solver_prescription(u,ids[4],'{"density":{"score":50}}','STRENGTH','MAINTAIN',dumbbells);
  if (dose->>'reps_min',dose->>'reps_max',dose->>'reps_semantics') is distinct from ('8','12','per_side')
    or dose->>'load_kg' is not null then
    raise exception 'Step-up sans historique et dose par côté %',dose;
  end if;

  insert into public.user_equipment_inventory (user_id,equipment_id,inventory_mode,quantity,load_kg)
  values (u,'E03','fixed_load',2,8);

  draft := '{"version":"w11-composer-draft-v1","structure_stable":true,"wod_engine_version":"C4_COMPOSER_V2","duration_minutes":60,"environment_code":"HOME","target_region":"Full Body","progression_intent":"MAINTAIN","intent":{"focus":"Strength"},"equipment_ids":["E08","E10","E65","E05","E52","E03"],"architecture":{"blocks":[{"type":"STRENGTH","minutes":45,"exercises":[{"id":"EXQ120603","manual_dose":{"sets":3,"reps":6,"rest_seconds":75}},{"id":"EXQ120605","manual_dose":{"sets":2,"duration_seconds":25}},{"id":"EXQ120621","manual_dose":{"sets":3,"reps":10,"rest_seconds":45}},{"id":"EXQ1206101","manual_dose":{"sets":3,"reps":6,"rest_seconds":90}}]}]}}';
  preview := public.week_composer_prescription_preview_v1(u,draft,gear);
  if preview->>'status' is distinct from 'PREVIEW' then
    raise exception 'Aperçu du pilote %',preview->>'reason';
  end if;

  insert into public.user_training_plan_items (
    user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,
    planned_target_region,planned_progression_intent,planning_context_json
  ) values (u,0,current_date,'available',60,'Strength','Full Body','MAINTAIN','{"w11":{}}') returning id into item;
  if public.week_save_composer_revision_v1(u,item,draft,null,false)->>'status' is distinct from 'SAVED' then
    raise exception 'Sauvegarde du pilote';
  end if;
  compiled := public.week_compile_composer_day_j_v1(u,item,current_date,6,array['Aucune'],gear,'HOME');
  if compiled->>'status' is distinct from 'READY' then
    raise exception 'Compilation Jour J du pilote %',compiled->>'reason';
  end if;
  session := (compiled->>'session_id')::uuid;
  if (select count(*) from public.workout_session_exercises where session_id=session and (
        (exercise_id=ids[1] and prescription_json @> '{"sets":3,"execution_target_reps":6,"rest_seconds":75}') or
        (exercise_id=ids[2] and prescription_json @> '{"sets":2,"execution_target_duration_seconds":25}') or
        (exercise_id=ids[3] and prescription_json @> '{"sets":3,"execution_target_reps":10,"rest_seconds":45}') or
        (exercise_id=ids[4] and prescription_json @> '{"sets":3,"execution_target_reps":6,"reps_semantics":"per_side","rest_seconds":90}')
      )) <> 4 then
    raise exception 'Prescriptions compilées différentes du choix manuel';
  end if;

  resumed := public.week_compile_composer_day_j_v1(u,item,current_date,6,array['Aucune'],gear,'HOME');
  if (resumed->>'status',resumed->>'session_id') is distinct from ('ALREADY_READY',session::text) then
    raise exception 'Jour J crée une autre séance à la reprise %',resumed;
  end if;

  perform public.e_mark_session_started(session,current_date);
  resumed := public.composer_player_progress_read_v1(session);
  select jsonb_build_object('version','composer-player-progress-v1','sessionId',session,'clientUpdatedAt',1000,
    'exercises',jsonb_agg(jsonb_build_object('sessionExerciseId',id,'status','pending','userExecutionStatus','pending',
      'repsCompleted',null,'durationSeconds',null,'distanceMeters',null,'rpe',null,'performanceActualJson',null)))
  into checkpoint from public.workout_session_exercises where session_id=session;
  resumed := public.composer_player_progress_save_v1(session,resumed->>'contract_key',0,checkpoint);
  if resumed->>'status' is distinct from 'SAVED'
    or public.composer_player_progress_read_v1(session)->'progress' is distinct from checkpoint then
    raise exception 'Reprise Player sans le checkpoint original';
  end if;
  if public.composer_player_progress_save_v1(session,resumed->>'contract_key',0,checkpoint)->>'status' is distinct from 'REVISION_CONFLICT' then
    raise exception 'Révision obsolète du checkpoint non détectée';
  end if;

  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
    'session_exercise_id',id,'exercise_id',exercise_id,
    'status',case when exercise_id=ids[3] then 'skipped' else 'completed' end,
    'user_execution_status',case when exercise_id=ids[3] then 'not_completed' else 'adapted' end,
    'reps_completed',case when exercise_id=ids[1] then 6 when exercise_id=ids[4] then 12 end,
    'duration_seconds',case when exercise_id=ids[2] then 25 end,
    'weight_kg',case when exercise_id=ids[4] then 8 end,
    'performance_actual_json',case when exercise_id=ids[4] then
      '{"source":"composer_skill_player_v1","protocol_completed":false,"gym_sets":[{"set_index":1,"side":"left","reps":6,"load_kg":8,"status":"completed"},{"set_index":1,"side":"right","reps":6,"load_kg":8,"status":"completed"}]}'::jsonb
    end))) into results from public.workout_session_exercises where session_id=session;

  completed := public.complete_workout_session_v2(session,6,3,'Recette synthétique catalogue',results,null);
  if (select status from public.workout_sessions where id=session) is distinct from 'completed'
    or not exists (select 1 from public.exercise_logs where session_id=session and exercise_id=ids[2] and duration_seconds=25)
    or not exists (select 1 from public.exercise_logs where session_id=session and exercise_id=ids[4] and reps_completed=6
          and weight_kg=8 and actual_json#>'{gym_sets,0}' @> '{"side":"left","reps":6}'
          and actual_json#>'{gym_sets,1}' @> '{"side":"right","reps":6}')
    or public.composer_player_progress_read_v1(session)->>'closed' is distinct from 'true' then
    raise exception 'Résultats inattendus %',jsonb_build_object(
      'completion',completed->>'status',
      'closed',public.composer_player_progress_read_v1(session)->>'closed',
      'entrées',(select jsonb_agg(jsonb_build_object('exercise',exercise_id,'reps',reps_completed,
        'seconds',duration_seconds,'kg',weight_kg,'séries',actual_json->'gym_sets') order by exercise_id)
        from public.exercise_logs where session_id=session));
  end if;
end $qa$;

rollback;

select 'Pilote catalogue' as recette,
       (select count(*) from public.exercises) as catalogue,
       not exists (select 1 from public.exercises where id like 'EXQ1206%') as mouvements_annules,
       not exists (select 1 from public.muscles where id in ('M17','M18','M19')) as taxonomie_annulee,
       not exists (select 1 from public.equipment where id between 'E53' and 'E66') as materiel_annule,
       not exists (select 1 from public.profiles where id in ('00000000-0000-0000-0000-000000120601','00000000-0000-0000-0000-000000120602')) as profils_annules;
