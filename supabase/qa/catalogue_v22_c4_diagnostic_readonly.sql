-- Read-only diagnostic. The all-primary alternative is a hypothesis, not a production rule.
WITH items(scenario,pos,id,new_p) AS (VALUES ('chaine_posterieure',1,'EX531','M06 M08'),
('chaine_posterieure',2,'EX488','M07 M08'),
('chaine_posterieure',3,'EX517','M06 M08'),
('cardio_cyclique',1,'EX148','M16'),
('cardio_cyclique',2,'EX149','M16'),
('cardio_cyclique',3,'EX150','M16'),
('haut_du_corps_varie',1,'EX071','M02'),
('haut_du_corps_varie',2,'GYM001','M01'),
('haut_du_corps_varie',3,'EX301','M13 M17'),
('poussees_verticales',1,'EX121','M03 M06'),
('poussees_verticales',2,'EX130','M03 M06 M08'),
('poussees_verticales',3,'EX491','M03 M06'),
('mix_mobilite',1,'EX519','M09'),
('mix_mobilite',2,'EX323','M09'),
('mix_mobilite',3,'EXW031','M18')),
cfg AS (
 SELECT coalesce((config#>>'{local_fatigue_complement,primary_muscle_repeat_trigger}')::int,3) trigger_count,
 coalesce((config#>>'{local_fatigue_complement,max_primary_muscle_share}')::numeric,0.60) max_share,
 coalesce((config#>>'{local_fatigue_complement,max_consecutive_same_primary}')::int,2) max_consecutive
 FROM public.session_engine_policy WHERE policy_key='c4-final-default'
), input AS (
 SELECT scenario,count(*) n,jsonb_agg(jsonb_build_object('exercise_id',id) ORDER BY pos) exercises FROM items GROUP BY scenario
), proposed AS (
 SELECT scenario,pos,split_part(new_p,' ',1) muscle,'first_id_v22' variant FROM items
 UNION ALL
 SELECT scenario,pos,muscle,'all_local_primary_v22' FROM items CROSS JOIN LATERAL unnest(string_to_array(new_p,' ')) muscle
 WHERE muscle NOT IN ('M15','M16','') AND scenario<>'mix_mobilite'
), muscle_counts AS (
 SELECT scenario,variant,muscle,count(*) cnt FROM proposed WHERE muscle<>'' GROUP BY 1,2,3
), run_groups AS (
 SELECT scenario,variant,muscle,pos-row_number() over(partition by scenario,variant,muscle order by pos) grp FROM proposed WHERE muscle<>''
), runs AS (SELECT scenario,variant,max(n) max_run FROM (SELECT scenario,variant,muscle,grp,count(*) n FROM run_groups GROUP BY 1,2,3,4) s GROUP BY 1,2),
modes AS (SELECT scenario,variant FROM input CROSS JOIN (VALUES ('first_id_v22'),('all_local_primary_v22')) v(variant)),
hypotheses AS (
 SELECT m.scenario,m.variant,coalesce(max(mc.cnt),0) dominant_count,coalesce(max(r.max_run),0) max_run,
 coalesce(jsonb_object_agg(mc.muscle,mc.cnt) FILTER (WHERE mc.muscle IS NOT NULL),'{}'::jsonb) exposures
 FROM modes m LEFT JOIN muscle_counts mc USING(scenario,variant) LEFT JOIN runs r USING(scenario,variant) GROUP BY 1,2
)
SELECT i.scenario,public.c4_wod_primary_muscle_concentration_v1(i.exercises) current_c4,
 jsonb_object_agg(h.variant,jsonb_build_object('dominant_count',h.dominant_count,'exposures',h.exposures,'max_consecutive',h.max_run,
 'hypothetical_status',CASE WHEN i.n>=3 AND ((h.dominant_count>=cfg.trigger_count AND h.dominant_count::numeric/i.n>=cfg.max_share) OR h.max_run>cfg.max_consecutive) THEN 'SOFT_OVERCONCENTRATION' ELSE 'WITHIN_BUDGET' END)) alternatives
 FROM input i JOIN hypotheses h USING(scenario) CROSS JOIN cfg GROUP BY i.scenario,i.exercises;
