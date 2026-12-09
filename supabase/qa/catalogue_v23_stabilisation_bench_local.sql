-- Same cases, profiles and seeds for e3a9689 and the stabilized candidate.
insert into pg_temp.bench_cases
select n,label,env,'intermediate',focus,region,minutes,readiness,intent,'{}'::text[],inventory,format,surface,
       ('00000000-0000-0000-0000-0000002200'||lpad(n::text,2,'0'))::uuid
from (values
  (21,'salle-jambes','GYM','Strength','Lower',45,'normal','MAINTAIN',
   '[{"equipment_id":"E54","quantity":1},{"equipment_id":"E66","quantity":1},{"equipment_id":"E03","quantity":2},{"equipment_id":"E32","quantity":1},{"equipment_id":"E11","quantity":1}]'::jsonb,'GYM_STRENGTH',null),
  (22,'salle-poulie','GYM','Strength','Upper',45,'normal','MAINTAIN',
   '[{"equipment_id":"E28","quantity":1},{"equipment_id":"E81","quantity":1},{"equipment_id":"E84","quantity":1},{"equipment_id":"E86","quantity":1},{"equipment_id":"E03","quantity":2},{"equipment_id":"E79","quantity":1}]'::jsonb,'GYM_STRENGTH',null),
  (23,'salle-complet-spécialisé','GYM','Strength','Full Body',50,'normal','MAINTAIN',
   '[{"equipment_id":"E54","quantity":1},{"equipment_id":"E66","quantity":1},{"equipment_id":"E69","quantity":1},{"equipment_id":"E03","quantity":2},{"equipment_id":"E78","quantity":1},{"equipment_id":"E11","quantity":1}]'::jsonb,'GYM_STRENGTH',null),
  (24,'salle-cardio-elliptique','GYM','Conditioning','Full Body',45,'high','MAINTAIN',
   '[{"equipment_id":"E63","quantity":1},{"equipment_id":"E32","quantity":1},{"equipment_id":"E03","quantity":2},{"equipment_id":"E78","quantity":1}]'::jsonb,'GYM_BALANCED',null),
  (25,'maison-ancrage-élastique','HOME','Strength','Upper',40,'normal','PROGRESS',
   '[{"equipment_id":"E05","quantity":1},{"equipment_id":"E75","quantity":1},{"equipment_id":"E52","quantity":1},{"equipment_id":"E07","quantity":1},{"equipment_id":"E70","quantity":1}]'::jsonb,null,null),
  (26,'box-traction-neutre','BOX','Strength','Upper',40,'normal','PROGRESS',
   '[{"equipment_id":"E07","quantity":1},{"equipment_id":"E70","quantity":1},{"equipment_id":"E69","quantity":1},{"equipment_id":"E10","quantity":1}]'::jsonb,null,null),
  (27,'extérieur-agrès','OUTDOOR','Conditioning','Full Body',25,'normal','MAINTAIN',
   '[{"equipment_id":"E07","quantity":1},{"equipment_id":"E70","quantity":1},{"equipment_id":"E69","quantity":1},{"equipment_id":"E11","quantity":1}]'::jsonb,'OUTDOOR_CONDITIONING','ROAD')
) c(n,label,env,focus,region,minutes,readiness,intent,inventory,format,surface);
