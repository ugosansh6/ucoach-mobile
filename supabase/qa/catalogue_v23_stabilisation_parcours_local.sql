-- Included in the socket-only V2.3 runner. Only synthetic session and preset rows.
do $assistance$
declare
  exercise text; counterweight integer; session_id uuid; station_id uuid; log_id bigint;
  completed jsonb; dose jsonb; payload jsonb; result jsonb; reference jsonb; checkpoint jsonb; snapshot jsonb;
  row_data jsonb; exercise_name text; repetitions int; pass_no int; inventory jsonb;
begin
  perform set_config('ugerod.session_environment','GYM',true);
  foreach exercise in array array['EX624','EX625'] loop
    pass_no:=0;
    select name into exercise_name from public.exercises where id=exercise;
    inventory:=jsonb_build_array(jsonb_build_object('equipment_id','E53','quantity',1),
      jsonb_build_object('equipment_id',case exercise when 'EX624' then 'E94' else 'E96' end,'quantity',1));
    if not public.exercise_equipment_compatible(exercise,inventory)
      or public.exercise_equipment_compatible(exercise,'[]') then raise exception 'Autorité matériel assistance %',exercise; end if;
    dose:=public.c2_solver_prescription(auth.uid(),exercise,'{}','SETS_REPS','MAINTAIN',inventory);
    repetitions:=public.jsonb_num(dose,'reps_min')::integer;
    if repetitions is null or dose?'load_kg' then raise exception 'Prescription initiale invalide: %',dose; end if;
    dose:=dose||jsonb_build_object('sets',3,'execution_target_reps',repetitions,'mechanic','SETS_REPS');
    foreach counterweight in array array[60,50,0] loop
      pass_no:=pass_no+1;
      session_id:=gen_random_uuid(); station_id:=gen_random_uuid();
      insert into public.workout_sessions(id,user_id,status,duration_minutes,focus,planned_environment_code,
        started_at,started_local_date,generation_local_date,mechanic_json,planning_context_json,generated_workout)
      values(session_id,auth.uid(),'in_progress',30,'Strength','GYM',now(),
        current_setting('ugerod.session_anchor_date')::date,current_setting('ugerod.session_anchor_date')::date,
        '{"mechanic_key":"SETS_REPS"}', '{"session_source":"W11_COMPOSER_DAY_J"}',
        jsonb_build_object('blocks',jsonb_build_array(jsonb_build_object('block_key','strength','mechanic','SETS_REPS',
          'exercises',jsonb_build_array(jsonb_build_object('id',exercise,'sessionExerciseId',station_id,'prescription',dose))))));
      insert into public.workout_session_exercises(id,session_id,exercise_id,block_key,exercise_name,position,prescription_json,status)
      values(station_id,session_id,exercise,'strength',exercise_name,1,dose,'pending');
      select jsonb_agg(jsonb_build_object('set_index',n,'reps',repetitions,'assistance_kg',counterweight,'status','completed') order by n)
        into row_data from generate_series(1,3) n;
      payload:=jsonb_build_object('gym_sets',row_data,'protocol_completed',true,'source','composer_skill_player_v1',
        'assistance_kg',counterweight);
      checkpoint:=jsonb_build_object('version','composer-player-progress-v1','sessionId',session_id,'clientUpdatedAt',1000,
        'exercises',jsonb_build_array(jsonb_build_object('sessionExerciseId',station_id,'status','completed',
          'userExecutionStatus','completed','repsCompleted',3*repetitions,'performanceActualJson',payload)));
      result:=public.composer_player_progress_save_v1(session_id,
        public.composer_player_contract_key_v1((select generated_workout from public.workout_sessions where id=session_id),
          '{"mechanic_key":"SETS_REPS"}'),0,checkpoint);
      if result->>'status' is distinct from 'SAVED' then raise exception 'Checkpoint assistance: %', result; end if;
      if public.composer_player_progress_read_v1(session_id)#>'{progress,exercises,0,performanceActualJson,gym_sets}' is distinct from row_data then
        raise exception 'Le checkpoint a modifié le contrepoids'; end if;

      completed:=public.complete_workout_session_v2(session_id,6,7,null,jsonb_build_array(jsonb_build_object(
        'session_exercise_id',station_id,'exercise_id',exercise,'status','completed','user_execution_status','completed',
        'reps_completed',3*repetitions,'performance_actual_json',payload)),null);
      select el.id into strict log_id from public.exercise_logs el where el.session_exercise_id=station_id
        and el.weight_kg is null and el.actual_json->'assistance_kg'=to_jsonb(counterweight)
        and el.actual_json#>'{gym_sets,0,assistance_kg}'=to_jsonb(counterweight);
      snapshot:=public.progression_session_learning_snapshot_v1(session_id);
      if snapshot#>>'{observations,0,proof_class}' is distinct from 'MEASURABLE_REFERENCE'
        or snapshot#>'{observations,0,actual,assistance_kg}' is distinct from to_jsonb(counterweight)
      then raise exception 'Apprentissage W1 incomplet: %',snapshot; end if;
      reference:=public.w4_capability_comparison_reference_v1(auth.uid(),exercise,current_setting('ugerod.session_anchor_date')::date,20);
      result:=public.c2_solver_prescription(auth.uid(),exercise,'{}','SETS_REPS','MAINTAIN',inventory);
      if pass_no>1 and (reference#>>'{machine_assistance,trend}' is distinct from 'LESS_ASSISTANCE'
        or result->'assistance_kg' is distinct from to_jsonb(counterweight) or result?'load_kg') then
        raise exception 'L’évolution du contrepoids n’a pas atteint C2: % / %',reference,result; end if;
      insert into pg_temp.v23_final_evidence values ('assistance',jsonb_build_object('exercise',exercise,'completed_kg',counterweight,
        'sets',3,'reps_per_set',repetitions,'inventory',inventory,'persistence',completed->>'version','history',catalogue_v23.assistance_observation(log_id),
        'w1',snapshot#>'{observations,0,proof_class}','w4',reference->'machine_assistance','next_assistance_kg',result->'assistance_kg'));
    end loop;
  end loop;
end $assistance$;

do $visibility$
declare movement constant text:='EX647'; draft uuid:=gen_random_uuid(); manual_rows jsonb;
  preset jsonb; single_ok boolean; pair_ok boolean; old_links bigint; stage jsonb;
begin
  update pg_temp.v23_items set library_open=true,manual_open=false,coach_open=false where id=movement;
  perform pg_temp.v23_project_release();
  if not exists(select 1 from public.exercise_library_v23 where id=movement)
     or exists(select 1 from public.exercise_manual_v23 where id=movement)
     or exists(select 1 from public.exercise_coach_v23 where id=movement) then raise exception 'Bibliothèque seule'; end if;

  update pg_temp.v23_items set library_open=false,manual_open=true,coach_open=false where id=movement;
  perform pg_temp.v23_project_release();
  if exists(select 1 from public.exercise_library_v23 where id=movement)
     or not exists(select 1 from public.exercise_manual_v23 where id=movement)
     or exists(select 1 from public.exercise_coach_v23 where id=movement) then raise exception 'Sélection manuelle seule'; end if;

  insert into public.user_session_drafts(id,user_id,status,environment_code,duration_minutes,readiness,focus,
    progression_intent,format_code,available_equipment,injured_zones,validation_json,created_at,updated_at,edit_version)
  values (draft,auth.uid(),'draft','GYM',45,'normal','Strength','MAINTAIN','GYM_STRENGTH',array['E03','E78'],
    '{}','{}',now(),now(),0);
  preset:=public.replace_user_environment_equipment_preset_v23('GYM','[{"equipment_id":"E03","quantity":1},{"equipment_id":"E78","quantity":1}]');
  single_ok:=(public.week_composer_exercise_compatibility_v1(array[movement],array['E03','E78'],'GYM')#>>array[movement,'equipment_ok'])::boolean;
  preset:=public.replace_user_environment_equipment_preset_v23('GYM','[{"equipment_id":"E03","quantity":2},{"equipment_id":"E78","quantity":1}]');
  pair_ok:=(public.week_composer_exercise_compatibility_v1(array[movement],array['E03','E78'],'GYM')#>>array[movement,'equipment_ok'])::boolean;
  if single_ok is distinct from false or pair_ok is distinct from true then raise exception 'Le sélecteur ignore la quantité: % / %',single_ok,pair_ok; end if;
  if public.resolve_user_equipment_inventory(auth.uid(),array['E03','E78'],'c4-final-default','BOX')#>>'{0,quantity}' is distinct from '1' then
    raise exception 'La quantité Salle a contaminé le préréglage Box'; end if;
  manual_rows:=public.get_user_session_builder_exercises_v3(draft,'STRENGTH','',150,5,'Avancé',null,null,false,array[movement]);
  if not (manual_rows->'results' @> jsonb_build_array(jsonb_build_object('exercise_id',movement,'selectable',true))) then
    raise exception 'Le sélecteur serveur ignore le candidat manuel: %',manual_rows; end if;
  stage:=public.set_user_exercise_preference_v1(auth.uid(),movement,'FAVORI','GLOBAL','{"source":"EXERCISE_LIBRARY"}');
  if stage->>'status' is distinct from 'SAVED' then raise exception 'Favori impossible: %',stage; end if;
  select count(*) into old_links from public.exercise_logs where user_id=auth.uid();

  update pg_temp.v23_items set library_open=false,manual_open=false,coach_open=true where id=movement;
  perform pg_temp.v23_project_release();
  if not exists(select 1 from public.exercise_coach_v23 where id=movement)
    or exists(select 1 from public.exercise_library_v23 where id=movement)
    or exists(select 1 from public.exercise_manual_v23 where id=movement) then raise exception 'Coach seul'; end if;

  update pg_temp.v23_items set library_open=false,manual_open=false,coach_open=false;
  perform pg_temp.v23_project_release();
  manual_rows:=public.get_user_session_builder_exercises_v3(draft,'STRENGTH','',150,5,'Avancé',null,null,true,array[movement]);
  if manual_rows->'results' @> jsonb_build_array(jsonb_build_object('exercise_id',movement))
     or not exists(select 1 from public.exercises where id=movement)
     or not exists(select 1 from public.user_exercise_preferences where user_id=auth.uid() and exercise_id=movement and preference_state='FAVORI')
     or old_links<>(select count(*) from public.exercise_logs where user_id=auth.uid())
     or (select count(*) from public.exercise_library_v23)<>360
     or (select count(*) from public.routine_library_v23)<>42 then raise exception 'Retour arrière incorrect'; end if;

  insert into pg_temp.v23_final_evidence values ('visibility',jsonb_build_object('stages',array['library_only','manual_only','coach_only','closed'],
    'favorite_retained',true,'detail_retained',true,'history_retained',true,'one_dumbbell_compatible',single_ok,'pair_compatible',pair_ok,
    'preset',preset,'legacy_sports',360,'legacy_routines',42));
end $visibility$;
