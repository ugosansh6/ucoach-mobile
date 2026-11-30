-- The session instance is stable across swaps. Check the exercise identity too.
DO $guard$
DECLARE d text; a text;
BEGIN
 d:=pg_get_functiondef('ugerod_private.apply_timed_wod_assignments_v1(uuid,jsonb,jsonb)'::regprocedure);
 IF md5(d)<>'f7ba7d072f5c60c831bc51a8bbcc752e' THEN RAISE EXCEPTION 'Unexpected occurrence completion'; END IF;
 d:=replace(d,'metadata jsonb; metrics text[]','metadata jsonb; current_exercise_id text; metrics text[]');
 a:=$p$     SELECT ord::int-1 INTO STRICT phase
     FROM jsonb_array_elements_text(grid->'order') WITH ORDINALITY g(value,ord)$p$;
 IF strpos(d,a)=0 THEN RAISE EXCEPTION 'Occurrence result identity anchor'; END IF;
 d:=replace(d,a,$p$     SELECT ord::int-1,w.exercise_id INTO STRICT phase,current_exercise_id
     FROM jsonb_array_elements_text(grid->'order') WITH ORDINALITY g(value,ord)$p$);
 a:=$p$     first_visit:=latest_start+mod(phase-mod(latest_start,n)+n,n);$p$;
 d:=replace(d,a,$p$     IF v->>'exercise_id' IS DISTINCT FROM current_exercise_id THEN
       RAISE EXCEPTION 'WOD_OCCURRENCE_EXERCISE_CHANGED';
     END IF;
$p$||a);
 EXECUTE d;
END $guard$;
