-- Run via qa-catalogue-v23.py. The runner verifies the socket and rolls back.
set local statement_timeout='240s';
select set_config('ugerod.session_anchor_date',:'anchor_date',true) as anchor \gset
select set_config('ugerod.session_environment','GYM',true) as env \gset
select set_config('ugerod.catalogue_trace','on',true) as trace \gset

create temp table v23_final_evidence (section text,value jsonb) on commit drop;
insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
values ('00000000-0000-0000-0000-000000230031','00000000-0000-0000-0000-000000000000',
 'authenticated','authenticated','catalogue-v23-final@example.invalid',now(),now());
insert into public.profiles(id,weight,subscription_tier,experience)
values ('00000000-0000-0000-0000-000000230031',75,'PREMIUM','intermediate');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000230031',true) as actor \gset

-- All durations and readiness levels use the actual planner and machine models.
do $cardio$
declare machine record; minutes integer; readiness text; block jsonb; dose jsonb; intent text;
begin
  for machine in select * from (values
    ('EX644','[{"equipment_id":"E27","quantity":1},{"equipment_id":"E87","quantity":1}]'::jsonb),
    ('EX645','[{"equipment_id":"E62","quantity":1}]'::jsonb),
    ('EX646','[{"equipment_id":"E63","quantity":1}]'::jsonb)
  ) inputs(id,inventory) loop
    foreach minutes in array array[5,10,15] loop
      foreach readiness in array array['low','normal','high'] loop
        intent:=case readiness when 'low' then 'DELOAD' when 'normal' then 'MAINTAIN' else 'PROGRESS' end;
        block:=public.gym_build_cardio_block_v2(auth.uid(),45,minutes,readiness,intent,'{}',machine.inventory,4,'Intermédiaire','Full Body');
        dose:=block#>'{exercises,0,prescription}';
        if block->>'mechanic' is distinct from 'CARDIO_CONTINUOUS'
          or block#>>'{exercises,0,exercise_id}' is distinct from machine.id
          or jsonb_array_length(block->'exercises')<>1
          or public.jsonb_num(dose,'execution_target_duration_seconds') is distinct from (minutes*60)::numeric
          or public.jsonb_num(dose,'duration_seconds_min') is distinct from (minutes*60)::numeric
          or dose?'distance_meters_min' or dose?'load_kg' then
          raise exception 'Cardio V2.3 incorrect: % / % / % / %',machine.id,minutes,readiness,block;
        end if;
        insert into pg_temp.v23_final_evidence values ('cardio',jsonb_build_object('id',machine.id,
          'minutes',minutes,'readiness',readiness,'intent',intent,'mechanic',block->>'mechanic','dose',dose));
      end loop;
    end loop;
  end loop;
  if public.gym_build_cardio_block_v2(auth.uid(),45,10,'normal','MAINTAIN','{}','[]',4,'Intermédiaire','Full Body') is not null then
    raise exception 'Appareil cardio proposé sans matériel';
  end if;
  if exists(select 1 from public.exercise_coach_v23 where continuous_cardio and 'WOD'=any(usable_for)) then
    raise exception 'Un nouvel appareil cardio est devenu éligible WOD';
  end if;
end $cardio$;

-- Four environments with an explicit inventory and the applicable work roles.
-- Report every sports proposal, including rows blocked before scoring.
create temp table v23_selection_env(code text,roles text[],inventory jsonb) on commit drop;
insert into pg_temp.v23_selection_env values
 ('HOME',array['WOD','Skill','Warm-up'],'[{"equipment_id":"E05","quantity":1},{"equipment_id":"E07","quantity":1},{"equipment_id":"E70","quantity":1},{"equipment_id":"E75","quantity":1}]'),
 ('BOX',array['WOD','Skill','Warm-up'],'[{"equipment_id":"E07","quantity":1},{"equipment_id":"E69","quantity":1},{"equipment_id":"E70","quantity":1},{"equipment_id":"E10","quantity":1},{"equipment_id":"E05","quantity":1}]'),
 ('GYM',array['STRENGTH','CARDIO','Warm-up'],'[{"equipment_id":"E28","quantity":1},{"equipment_id":"E81","quantity":1},{"equipment_id":"E84","quantity":1},{"equipment_id":"E11","quantity":1},{"equipment_id":"E03","quantity":2},{"equipment_id":"E63","quantity":1},{"equipment_id":"E79","quantity":1}]'),
 ('OUTDOOR',array['WOD','Skill','Warm-up'],'[{"equipment_id":"E07","quantity":1},{"equipment_id":"E69","quantity":1},{"equipment_id":"E70","quantity":1},{"equipment_id":"E11","quantity":1}]');

do $selection$
declare suite record; role text; ranking jsonb; compiled jsonb; allowed jsonb; plan jsonb; final jsonb;
begin
  for suite in select * from pg_temp.v23_selection_env order by code loop
    perform set_config('ugerod.session_environment',suite.code,true);
    foreach role in array suite.roles loop
      select coalesce(jsonb_object_agg(exercise_id,jsonb_build_object('rank',position,'score',candidate_score)),'{}') into ranking
      from (select c.*,row_number() over (order by candidate_score desc,exercise_id) position
        from public.c2_candidate_pool(auth.uid(),'Strength',45,'normal','Full Body','MAINTAIN','{}',suite.inventory,role,4,'Intermédiaire',500) c) candidates;
      select coalesce(jsonb_agg(g.exercise_id),'[]') into allowed from public.session_hard_gate_candidates_for_exercises(
        '{}',suite.inventory,role,4,'Intermédiaire',array(select id from pg_temp.v23_items where item->>'kind'='sport')) g;
      insert into pg_temp.v23_final_evidence
      select 'selection',jsonb_build_object('environment',suite.code,'role',role,'exercise_id',e.id,
        'level',case when not e.coach_selectable then 'AUTHORITY_CLOSED'
          when not catalogue_v23.declared_environment(e.id,true,suite.code) then 'ENVIRONMENT'
          when not (role=any(e.usable_for)) then 'ROLE'
          when not public.exercise_equipment_compatible(e.id,suite.inventory) then 'EQUIPMENT'
          when not (allowed ? e.id) then 'HARD_GATE'
          when not (ranking ? e.id) then 'ELIGIBLE_NOT_RANKED'
          else 'RANKED' end,
        'ranking',ranking->e.id)
      from public.exercises e where e.catalogue_v23_managed;
    end loop;
    if suite.code='GYM' then
      compiled:=public.gym_compile_strength_candidate_v1(auth.uid(),'Strength',45,35,'normal','Upper','MAINTAIN','{}',
        suite.inventory,4,'Intermédiaire',6,'CLASSIC_SETS','c4-final-default');
      if compiled->>'status' is distinct from 'READY' or compiled->>'training_pool_role' is distinct from 'STRENGTH'
        or not exists(select 1 from jsonb_array_elements(compiled#>'{candidate,exercises}') x where x->>'exercise_id'='EX630') then
        raise exception 'Retour du problème de sélection ou de réparation Salle: %',compiled;
      end if;
      plan:=public.gym_plan_session_v2(auth.uid(),'Strength',45,'normal','Upper','MAINTAIN','{}',suite.inventory,
        'GYM_STRENGTH','CLASSIC_SETS',4,'Intermédiaire',6,'c4-final-default');
    elsif suite.code='OUTDOOR' then
      plan:=public.outdoor_plan_session_v4(auth.uid(),45,'normal','Conditioning','Full Body','MAINTAIN','{}',
        suite.inventory,null,'ROAD','OUTDOOR_CONDITIONING',false,true,false,4,'Intermédiaire',6);
    else
      plan:=public.c4_plan_full_session_v2(auth.uid(),'Strength',45,'normal','Full Body','MAINTAIN','{}',
        suite.inventory,4,'Intermédiaire',6,'c4-final-default');
    end if;
    select coalesce(jsonb_agg(jsonb_build_object('block',b->>'block_key','exercise',e.id,'new',e.catalogue_v23_managed,
      'family',e.exercise_family,'pattern',e.movement_pattern)),'[]') into final
    from jsonb_array_elements(plan->'blocks') b cross join lateral jsonb_array_elements(b->'exercises') x
    join public.exercises e on e.id=x->>'exercise_id';
    if plan->>'status' is distinct from 'READY' then raise exception 'Plan % indisponible: %',suite.code,plan; end if;
    if exists(select 1 from jsonb_array_elements(final) x join public.exercises e on e.id=x->>'exercise'
      where e.catalogue_v23_managed and (not public.exercise_equipment_compatible(e.id,suite.inventory)
        or not catalogue_v23.declared_environment(e.id,true,suite.code)
        or (x->>'block'='wod' and not ('WOD'=any(e.usable_for))))) then
      raise exception 'Une variante hors contexte a franchi le contrôle final en %',suite.code;
    end if;
    insert into pg_temp.v23_final_evidence values ('plans',jsonb_build_object('environment',suite.code,
      'status',plan->>'status','exercises',final,'strength_trace',case when suite.code='GYM' then compiled->'trace' end,
      'full_body_balance',plan#>'{architecture,full_body_balance}'));
  end loop;
end $selection$;

-- The neutral-grip pull-up has an approved Skill role. Separate its actual
-- difficulty ceiling from the additional dedicated Outdoor street catalogue.
do $advanced_skill$
declare suite record; advanced_rank bigint; street jsonb; plan jsonb;
begin
  for suite in select * from pg_temp.v23_selection_env where code<>'GYM' loop
    perform set_config('ugerod.session_environment',suite.code,true);
    select position into advanced_rank from (
      select c.exercise_id,row_number() over(order by c.candidate_score desc,c.exercise_id) position
      from public.c2_candidate_pool(auth.uid(),'Strength',40,'high','Upper','PROGRESS','{}',suite.inventory,
        'Skill',5,'Avancé',500) c
    ) ranked where exercise_id='EX604';
    if not exists(select 1 from public.session_hard_gate_candidates_for_exercises('{}',suite.inventory,
      'Skill',5,'Avancé',array['EX604'])) then raise exception 'La variante neutre reste bloquée pour le niveau Avancé en %',suite.code; end if;
    if suite.code='OUTDOOR' then
      street:=public.outdoor_street_candidates_v1(auth.uid(),'{}',suite.inventory,5,'Avancé',30);
      plan:=public.outdoor_plan_session_v4(auth.uid(),45,'high','Conditioning','Upper','MAINTAIN','{}',
        suite.inventory,'STREET_WORKOUT','ROAD','OUTDOOR_CONDITIONING_GYM',false,true,false,5,'Avancé',6);
    end if;
    insert into pg_temp.v23_final_evidence values ('advanced_skill',jsonb_strip_nulls(jsonb_build_object(
      'environment',suite.code,'exercise_id','EX604','eligible',true,'rank',advanced_rank,
      'street_candidates',street->'items','street_plan_status',plan->>'status','street_final_exercises',(
        select jsonb_agg(x->'exercise_id' order by x->>'exercise_id') from jsonb_array_elements(plan->'blocks') b
        cross join lateral jsonb_array_elements(b->'exercises') x where b->>'block_key'='street_gym'
      ))));
  end loop;
end $advanced_skill$;

do $slider_variant$
declare athlete constant uuid:='00000000-0000-0000-0000-000000230033'; scenario record; plan jsonb; selected jsonb;
begin
  insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
  values(athlete,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','slider@example.invalid',now(),now());
  insert into public.profiles(id,weight,subscription_tier,experience) values(athlete,75,'PREMIUM','intermediate');
  perform set_config('request.jwt.claim.sub',athlete::text,true);
  perform set_config('ugerod.session_environment','GYM',true);
  for scenario in select * from (values
    (true,'[{"equipment_id":"E73","quantity":1},{"equipment_id":"E74","quantity":1},{"equipment_id":"E11","quantity":1}]'::jsonb),
    (false,'[{"equipment_id":"E73","quantity":1},{"equipment_id":"E11","quantity":1}]'::jsonb)
  ) fixture(sliding_surface,inventory) loop
    plan:=public.gym_plan_session_v2(auth.uid(),'Strength',40,'normal','Lower','MAINTAIN','{}',scenario.inventory,
      'GYM_STRENGTH','CLASSIC_SETS',4,'Intermédiaire',6,'c4-final-default');
    select jsonb_agg(x->'exercise_id') into selected
    from jsonb_array_elements(plan->'blocks') b cross join lateral jsonb_array_elements(b->'exercises') x
    where b->>'block_key'='strength';
    if plan->>'status' is distinct from 'READY' or (selected?'EX608') is distinct from scenario.sliding_surface then
      raise exception 'Le Leg Curl glissé ne respecte pas le matériel déclaré: % / %',scenario.sliding_surface,selected;
    end if;
    insert into pg_temp.v23_final_evidence values ('slider',jsonb_build_object('sliding_surface',scenario.sliding_surface,
      'status',plan->>'status','selected',selected));
  end loop;
  perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000230031',true);
end $slider_variant$;

\ir catalogue_v23_stabilisation_parcours_local.sql

select jsonb_build_object('checks',(select jsonb_object_agg(section,items) from (
  select section,jsonb_agg(value order by value::text) items from pg_temp.v23_final_evidence group by section
) entries));
