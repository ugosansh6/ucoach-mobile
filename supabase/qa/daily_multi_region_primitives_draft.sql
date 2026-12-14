-- Requires the draft primitives in an isolated staging transaction. No session writes.
do $qa$
declare x jsonb;
begin
  x:=public.daily_multi_region_exposure_v1('[{"block_key":"wod","duration_minutes":12,"exercises":[{"exercise_id":"EX009"},{"exercise_id":"EX321"}]},{"block_key":"tabata","duration_minutes":4,"exercises":[{"exercise_id":"EX087"}]}]'::jsonb,array['Upper','Back']::text[]);
  if (x->>'missing_count')::int<>0 then raise exception 'upper_back_mix: %',x;end if;
  x:=public.daily_multi_region_exposure_v1('[{"block_key":"wod","duration_minutes":12,"exercises":[{"exercise_id":"EX321"}]},{"block_key":"tabata","duration_minutes":4,"exercises":[{"exercise_id":"EX087"}]}]'::jsonb,array['Upper','Back']::text[]);
  if (x->>'missing_count')::int<>1 then raise exception 'upper_back_one_movement: %',x;end if;
  x:=public.daily_multi_region_exposure_v1('[{"block_key":"wod","duration_minutes":12,"exercises":[{"exercise_id":"EX009"},{"exercise_id":"EX081"}]},{"block_key":"tabata","duration_minutes":4,"exercises":[{"exercise_id":"EX087"}]}]'::jsonb,array['Upper','Core']::text[]);
  if (x->>'missing_count')::int<>0 then raise exception 'upper_core_mix: %',x;end if;
  x:=public.daily_multi_region_exposure_v1('[{"block_key":"wod","duration_minutes":12,"exercises":[{"exercise_id":"EX321"},{"exercise_id":"EX081"}]},{"block_key":"tabata","duration_minutes":4,"exercises":[{"exercise_id":"EX087"}]}]'::jsonb,array['Back','Core']::text[]);
  if (x->>'missing_count')::int<>0 then raise exception 'back_core_mix: %',x;end if;
  x:=public.daily_multi_region_exposure_v1('[{"block_key":"wod","duration_minutes":12,"exercises":[{"exercise_id":"EX146"}]},{"block_key":"tabata","duration_minutes":4,"exercises":[{"exercise_id":"EX087"}]}]'::jsonb,array['Upper','Back']::text[]);
  if (x->>'missing_count')::int<>2 then raise exception 'cardio_not_a_regional_substitute: %',x;end if;
  x:=public.daily_multi_region_exposure_v1('[{"block_key":"wod","duration_minutes":12,"exercises":[{"exercise_id":"EX009"},{"exercise_id":"EX009"}]},{"block_key":"tabata","duration_minutes":4,"exercises":[{"exercise_id":"EX087"}]}]'::jsonb,array['Upper','Back']::text[]);
  if (x->>'missing_count')::int<>1 then raise exception 'duplicate_cannot_cover_two: %',x;end if;
  x:=public.daily_multi_region_exposure_v1('[{"block_key":"wod","duration_minutes":12,"exercises":[{"exercise_id":"EX009"},{"exercise_id":"EX321"},{"exercise_id":"EX081"}]},{"block_key":"tabata","duration_minutes":4,"exercises":[{"exercise_id":"EX087"}]}]'::jsonb,array['Upper','Back','Core']::text[]);
  if (x->>'missing_count')::int<>0 then raise exception 'three_regions_not_collapsed: %',x;end if;
  if public.daily_multi_region_normalize_v1(array['Back','Upper','Upper'])<>array['Upper','Back'] then raise exception 'normalization';end if;
  begin
    perform public.daily_multi_region_normalize_v1(array['Full Body','Back']);
    raise exception 'expected invalid selection';
  exception when invalid_parameter_value then null;end;
  raise notice 'daily multi-region primitive coverage assertions passed';
end $qa$;
