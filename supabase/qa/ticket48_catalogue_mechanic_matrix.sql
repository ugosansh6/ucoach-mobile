-- #48: read-only catalogue x active composition contracts. Not a claim of full producer eligibility.
BEGIN READ ONLY;
WITH matrix AS MATERIALIZED (
 SELECT e.id,e.name,e.movement_side,e.prescription_type,e.tracking_modes,e.usable_for,e.wod_role,e.tabata_eligible,e.warmup_eligible,
 c.mechanic_key,c.variant_key,public.c4_exercise_mechanic_profile(NULL,e.id,c.mechanic_key,c.variant_key,'normal','MAINTAIN') profile
 FROM public.exercises e CROSS JOIN public.workout_mechanic_composition_contracts c WHERE c.active
)
SELECT mechanic_key,variant_key,count(*) n,
 count(*) FILTER(WHERE profile->>'compatible'='true') compatible,
 count(*) FILTER(WHERE profile->>'classification'='ADAPTABLE') adaptable,
 count(*) FILTER(WHERE profile->>'compatible'='false') incompatible,
 array_agg(DISTINCT profile->'reason_codes') reasons
FROM matrix GROUP BY 1,2 ORDER BY 1,2;
ROLLBACK;
