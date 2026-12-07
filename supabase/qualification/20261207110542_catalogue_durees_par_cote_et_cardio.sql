-- Qualification only. Patch the active solver contracts before the catalogue can use them.
do $catalogue_dose$
declare
  def text;
  original text;
  anchor constant text := $anchor$  return r;
end;
$function$$anchor$;
begin
  def := pg_get_functiondef('public.capability_family_from_tracking(text[],text)'::regprocedure);
  if strpos(def, 'An explicit timed prescription stays timed') = 0 then
    if md5(def) <> '17c4865d29efa3d56ab7709845d02b4e' then
      raise exception 'Unexpected capability family definition';
    end if;
    original := $line$  if coalesce(p_tracking_modes,'{}'::text[]) @> array['distance','time','load']::text[] then$line$;
    def := replace(def, original, $patch$  -- An explicit timed prescription stays timed when distance is optional.
  if p_prescription_type in ('time','time_hold','isometric')
     and 'time'=any(coalesce(p_tracking_modes,'{}'::text[]))
     and not ('load'=any(coalesce(p_tracking_modes,'{}'::text[]))) then
    return 'time';
  end if;

$patch$ || original);
    execute def;
  end if;

  def := pg_get_functiondef('public.c2_solver_prescription_pre_band_resistance_v1(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
  if strpos(def, 'Optional distance does not prescribe a distance target') = 0 then
    if md5(def) <> 'd5cfe85ca6a12f5e19fe173e92874ff7' then
      raise exception 'Unexpected base solver definition';
    end if;
    execute replace(def,
      $line$    and not ('distance'=any(e.tracking_modes))$line$,
      $patch$    -- Optional distance does not prescribe a distance target.
    and (not ('distance'=any(e.tracking_modes)) or v_family='time')$patch$);
  end if;

  def := pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
  if strpos(def, 'Scope newly solved unilateral timed holds') = 0 then
    if md5(def) <> '9bd4cea3bba88ec9f0d649d555dce9eb' then
      raise exception 'Unexpected active solver definition';
    end if;
    execute replace(def, anchor, $patch$  -- Scope newly solved unilateral timed holds, leaving authored scopes intact.
  if r->>'prescription_type' in ('time','time_hold','isometric')
    and r ?& array['duration_seconds_min','duration_seconds_max']
    and not (r ?| array['reps_min','distance_meters_min','duration_semantics','execution_side_mode','execution_side'])
    and exists (select 1 from public.exercises where id=p_exercise_id and movement_side='Unilateral') then
    r := r || '{"duration_semantics":"per_side","execution_side_mode":"successive"}'::jsonb;
  end if;
$patch$ || anchor);
  end if;
end $catalogue_dose$;
