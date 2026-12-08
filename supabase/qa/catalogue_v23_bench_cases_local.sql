insert into pg_temp.bench_cases
select n,label,env,level,focus,region,minutes,readiness,intent,zones,inventory,format,surface,
  ('00000000-0000-0000-0000-0000002200'||lpad(n::text,2,'0'))::uuid
from (values
 (13,'maison-élastiques','HOME','intermediate','Strength','Upper',40,'normal','MAINTAIN',array[]::text[],
   '[{"equipment_id":"E05","quantity":1},{"equipment_id":"E75","quantity":1},{"equipment_id":"E52","quantity":1}]'::jsonb,null,null),
 (14,'box-traction','BOX','intermediate','Strength','Upper',40,'normal','MAINTAIN',array[]::text[],
   '[{"equipment_id":"E07","quantity":1},{"equipment_id":"E69","quantity":1},{"equipment_id":"E70","quantity":1}]'::jsonb,null,null),
 (15,'salle-haltères','GYM','advanced','Strength','Upper',45,'normal','MAINTAIN',array[]::text[],
   '[{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":8},{"equipment_id":"E79","quantity":1},{"equipment_id":"E78","quantity":1}]'::jsonb,'GYM_STRENGTH',null),
 (16,'extérieur-contrainte','OUTDOOR','beginner','Conditioning','Full Body',30,'low','DELOAD',array['épaule'],
   '[{"equipment_id":"E11","quantity":1},{"equipment_id":"E65","quantity":1}]'::jsonb,'OUTDOOR_CONDITIONING','ROAD')
) x(n,label,env,level,focus,region,minutes,readiness,intent,zones,inventory,format,surface);
