-- Ticket #71 regression (DEV only). Synthetic fixture; all writes rollback.
begin;
set local statement_timeout='55s';
do $qa$
declare u uuid:=gen_random_uuid(); r jsonb; w public.workout_sessions%rowtype;
  parent_id uuid; c jsonb; cov jsonb; n int; compatible_count int; result jsonb;
  regions text[]:=array['Upper','Lower']; equipment text[]:=array['Aucun']; inventory jsonb;
begin
 insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
 values(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-ticket71-'||u::text||'@example.invalid',now(),now());
 insert into public.profiles(id,weight,experience,athletic_starting_profile)
 values(u,80,'advanced','{"scores":{"mobility":4,"strength":4,"bodyweight":4,"explosiveness":4,"cardio_endurance":4},"source":"onboarding_self_assessment","unsure":false,"version":1,"strengths":[],"weaknesses":[]}')
 on conflict(id) do update set experience=excluded.experience,athletic_starting_profile=excluded.athletic_starting_profile;
 perform set_config('request.jwt.claim.sub',u::text,true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'role','authenticated')::text,true);
 inventory:=public.resolve_user_equipment_inventory(u,equipment,'c4-final-default','HOME');
 r:=public.d_generate_daily_multi_region_v1(u,'Strength',45,'high',regions,null,'{}',inventory,equipment,4,'Intermédiaire',8,'c4-final-default',current_date,false,'{}','HOME');
 if r->>'status'<>'generated' then raise exception 'Synthetic generation failed: %',r-'blocks'-'generated_workout'; end if;
 select * into strict w from public.workout_sessions where id=(r->>'session_id')::uuid and user_id=u;
 cov:=public.daily_multi_region_exposure_v1(w.generated_workout->'blocks',regions);
 if (cov->>'missing_count')::int<>0 or r->'blocks' is distinct from w.generated_workout->'blocks'
   or r#>'{meta,daily_multi_region_coverage}' is distinct from cov
   or (select sum((b->>'duration_minutes')::numeric) from jsonb_array_elements(w.generated_workout->'blocks') b)>45 then
   raise exception 'Coverage, response or duration mismatch: %',cov;
 end if;
 if exists(select 1 from jsonb_array_elements(w.generated_workout->'blocks') b cross join lateral jsonb_array_elements(b->'exercises') e
   where b->>'block_key' in ('skill','wod') and not exists(select 1 from public.workout_session_exercises x where x.id=(e->>'session_exercise_id')::uuid and x.session_id=w.id and x.exercise_id=coalesce(e->>'exercise_id',e->>'id') and x.prescription_json is not null))
   then raise exception 'Persisted exercise or prescription mismatch'; end if;

 -- Parent with identical WOD: compatible continuity must still be retained.
 insert into public.workout_sessions(user_id,status,duration_minutes,target_region,readiness,focus,available_equipment,injured_zones,progression_intent,generated_workout)
 values(u,'generated',45,'Upper','high','Strength',equipment,'{}','MAINTAIN','{}') returning id into parent_id;
 insert into public.workout_session_exercises(session_id,exercise_id,exercise_name,block_key,position,status,prescription_json)
 select parent_id,exercise_id,exercise_name,block_key,position,'pending',prescription_json
 from public.workout_session_exercises where session_id=w.id and block_key='wod';
 select count(*) into compatible_count from public.workout_session_exercises where session_id=parent_id;
 perform set_config('ugerod.daily_preferred_regions',regions::text,true);
 c:=public.c4_preserve_recalculation_continuity_v1(u,parent_id,w.id);
 select * into strict w from public.workout_sessions where id=w.id and user_id=u;
 if not coalesce((c->>'daily_multi_region_guard')::boolean,false)
   or (c->>'wod_preserved')::int<>compatible_count
   or (public.daily_multi_region_exposure_v1(w.generated_workout->'blocks',regions)->>'missing_count')::int<>0 then
    raise exception 'Compatible continuity regression: %',c;
 end if;
 -- Invalid physical restriction remains an atomic refusal, not a bypass.
 select count(*) into n from public.workout_sessions where user_id=u;
 r:=public.d_generate_daily_multi_region_v1(u,'Strength',45,'high',regions,null,array['qa-unknown-zone-71'],inventory,equipment,4,'Intermédiaire',8,'c4-final-default',current_date,false,'{}','HOME');
 if r->>'status'<>'NOT_READY' or r->>'reason'<>'UNKNOWN_PHYSICAL_RESTRICTION'
   or (select count(*) from public.workout_sessions where user_id=u)<>n then raise exception 'Safety rollback regression: %',r; end if;
 if public.daily_generation_regions_v1() is distinct from regions then raise exception 'Daily region setting leaked'; end if;
 result:=jsonb_build_object('status','PASS','initial_coverage',cov,'compatible_wod_retained',compatible_count,'safety_rejection_atomic',true,'scope_restored',true);
 perform set_config('ugerod.qa_ticket71',result::text,true);
end $qa$;
select current_setting('ugerod.qa_ticket71')::jsonb result;
rollback;
