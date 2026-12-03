const assert=require('node:assert/strict');const fs=require('node:fs');
const source=fs.readFileSync('src/utils/composerSkillExecution.js','utf8')+'\n'+fs.readFileSync('src/services/routineContract.js','utf8').replace(/^import[^\n]*\n/m,'');
const c=new Function(source.replace(/export /g,'')+';return {normalizeRoutineDraft,buildRoutineDayRows,advanceRoutineSet,initialRoutineStep,advanceRoutinePhase,consumeRoutineSeconds,validRoutineCheckpoint,routineKnownSeconds,availableTabataBlocks,isBlockTabata,tabataCycleExerciseIndices,tabataIndexForCycle,routineTimeLimit};')();
const draft={name:'Kiné',category:'PHYSIO',planned_minutes:'30',recurrence_days:[1,1,3],exercises:[{name:'Libre',exercise_id:null,sets:'3',reps:'15'},{name:'Catalogue',exercise_id:'EX087',sets:'2',reps:'8'}]};
const r=c.normalizeRoutineDraft(draft);assert.deepEqual(r.recurrence_days,[1,3]);assert.equal(r.exercises[0].exercise_id,null);assert.equal(r.exercises[0].reps,15);assert.throws(()=>c.normalizeRoutineDraft({...draft,planned_minutes:31}));assert.throws(()=>c.normalizeRoutineDraft({...draft,exercises:[{name:'test',sets:0,reps:2}]}));assert.throws(()=>c.normalizeRoutineDraft({...draft,exercises:[]}));assert.throws(()=>c.normalizeRoutineDraft({...draft,planned_minutes:'1e1'}));
const date=new Date(2026,10,26,12);const rows=c.buildRoutineDayRows([{id:'planned',name:'A',recurrence_days:[4]},{id:'free',name:'B',recurrence_days:[]},{id:'archived',archived_at:'x',recurrence_days:[4]},{id:'off',recurrence_days:[2]}],[{routine_id:'free',local_date:'2026-11-26'},{routine_id:'archived',local_date:'2026-11-26'}],date);
assert.deepEqual(rows.map(x=>[x.id,x.completed]),[['planned',false],['free',true],['archived',true]]);
let s={index:0,setNumber:1,finished:false};for(let i=0;i<5;i++)s=c.advanceRoutineSet(r.exercises,s.index,s.setNumber);assert.equal(s.finished,true);assert.equal(s.index,1);
const base={name:'HIIT',category:'CONDITIONING',planned_minutes:4,recurrence_days:[],exercises:[{name:'A',exercise_id:null},{name:'B',exercise_id:'EX087'}],mechanic:'TABATA',parameters:{rounds:4}};
const tab=c.normalizeRoutineDraft(base);assert.equal(c.routineKnownSeconds(tab),240);assert.equal(c.initialRoutineStep(tab).remaining,20);let t=c.consumeRoutineSeconds(tab,c.initialRoutineStep(tab),20);assert.equal(t.phase,'rest');assert.equal(t.remaining,10);t=c.consumeRoutineSeconds(tab,t,10);assert.equal(t.index,1);assert.equal(t.phase,'work');assert.equal(c.consumeRoutineSeconds(tab,t,210).phase,'done');
assert.throws(()=>c.normalizeRoutineDraft({...base,planned_minutes:3}));assert.throws(()=>c.normalizeRoutineDraft({...base,mechanic:'HIIT',parameters:{rounds:31,work_seconds:40,rest_seconds:20},planned_minutes:30}));
for(let m=1;m<=30;m++)assert.deepEqual(c.availableTabataBlocks(m),m<4?[]:m<10?[1]:m<14?[1,2]:[1,2,3]);
const fixedDraft={...base,planned_minutes:12,parameters:{blocks:2},exercises:[{name:'A',tabata_block:1},{name:'B',tabata_block:1},{name:'C',tabata_block:2}]};
const fixed=c.normalizeRoutineDraft(fixedDraft);assert.equal(c.routineKnownSeconds(fixed),480);assert.deepEqual(c.tabataCycleExerciseIndices(fixed,1),[0,1,0,1,0,1,0,1]);assert.deepEqual(c.tabataCycleExerciseIndices(fixed,2),Array(8).fill(2));
let ft=c.initialRoutineStep(fixed);for(let i=1;i<=16;i++){assert.equal(ft.round,i);assert.equal(ft.index,c.tabataIndexForCycle(fixed,i));assert.equal(ft.remaining,20);ft=c.advanceRoutinePhase(fixed,ft);assert.equal(ft.phase,'rest');assert.equal(ft.remaining,10);ft=c.advanceRoutinePhase(fixed,ft);}assert.equal(ft.phase,'done');
assert.equal(c.consumeRoutineSeconds(fixed,c.initialRoutineStep(fixed),480).phase,'done');
assert.equal(c.validRoutineCheckpoint({version:2,local_date:'2026-11-26',routine:{...fixed,id:'fixed'},step:ft},date).step.phase,'done');
assert.throws(()=>c.normalizeRoutineDraft({...fixedDraft,parameters:{blocks:3}}));assert.throws(()=>c.normalizeRoutineDraft({...fixedDraft,exercises:fixedDraft.exercises.slice(0,2)}));assert.throws(()=>c.normalizeRoutineDraft({...fixedDraft,exercises:Array.from({length:9},(_,i)=>({name:'A'+i,tabata_block:1})).concat({name:'B',tabata_block:2})}));
assert.equal(c.routineKnownSeconds(c.normalizeRoutineDraft({...base,mechanic:'HIIT',planned_minutes:3,parameters:{rounds:2,work_seconds:40,rest_seconds:20}})),240);
const circuit=c.normalizeRoutineDraft({...base,mechanic:'CIRCUIT',parameters:{rounds:2,rest_seconds:15},planned_minutes:3,exercises:[{name:'A',sets:99,reps:5},{name:'B',sets:99,duration_seconds:30}]});assert.equal(circuit.exercises[0].sets,1);assert.equal(c.routineKnownSeconds(circuit),75);let k=c.advanceRoutinePhase(circuit,c.initialRoutineStep(circuit));assert.equal(k.remaining,30);k=c.consumeRoutineSeconds(circuit,k,30);assert.equal(k.phase,'rest');k=c.consumeRoutineSeconds(circuit,k,15);assert.equal(k.round,2);assert.equal(k.remaining,null);k=c.advanceRoutinePhase(circuit,k);k=c.consumeRoutineSeconds(circuit,k,30);assert.equal(k.phase,'done');
const hold=c.normalizeRoutineDraft({...draft,exercises:[{name:'Hold',sets:2,duration_seconds:15}]});let h=c.consumeRoutineSeconds(hold,c.initialRoutineStep(hold),15);assert.equal(h.setNumber,2);assert.equal(h.remaining,15);assert.equal(c.consumeRoutineSeconds(hold,h,15).phase,'done');assert.equal(c.consumeRoutineSeconds(hold,c.initialRoutineStep(hold),60).setNumber,2);assert.equal(c.consumeRoutineSeconds(hold,c.initialRoutineStep(hold),60).remaining,15);
const cp={version:2,local_date:'2026-11-26',routine:{...hold,id:'test'},step:h};assert.equal(c.validRoutineCheckpoint(cp,date).step.setNumber,2);assert.equal(c.validRoutineCheckpoint(cp,new Date(2026,10,27,12)),null);assert.equal(c.validRoutineCheckpoint({...cp,step:{...h,remaining:999}},date),null);
const activeRows=c.buildRoutineDayRows([{id:'test',recurrence_days:[]}],[],date,cp);assert.equal(activeRows[0].active,true);
const regularitySource=fs.readFileSync('src/services/routineRegularity.js','utf8').replace(/^import .*$/m,'').replace(/export /g,'');
const {routinePracticeWeek,summarizeRoutinePractice}=new Function(source.replace(/export /g,'')+'\n'+regularitySource
  +';return {routinePracticeWeek,summarizeRoutinePractice};')();
const sundayNight=new Date(2026,11,6,23,59);
const week=routinePracticeWeek(sundayNight);
assert.deepEqual(week.days.map(day=>day.key),['2026-11-30','2026-12-01','2026-12-02','2026-12-03','2026-12-04','2026-12-05','2026-12-06']);
assert.equal(routinePracticeWeek(new Date(2026,11,7,0,1)).start,'2026-12-07');
assert.equal(routinePracticeWeek(sundayNight,-1).end,'2026-11-29');
assert.equal(routinePracticeWeek(new Date(2027,0,1,7)).start,'2026-12-28');
assert.equal(routinePracticeWeek(new Date(2026,2,29,1)).end,'2026-03-29');
const coreRealization={routine_id:'core',local_date:week.start,routine:{category:'CORE'}};
const older={routine_id:'core',local_date:'2026-11-29',routine:{category:'CORE'}};
const archivedRealization={routine_id:'archived',local_date:week.start,routine:{category:'PHYSIO',archived_at:'2026-12-07'}};
const realizations=[coreRealization,coreRealization,archivedRealization,{...coreRealization,local_date:week.end},older,{...older,local_date:'2026-12-07'}];
const practice=summarizeRoutinePractice(week,realizations);
assert.equal(practice.total,3);
assert.equal(practice.practiceDays,2);
assert.deepEqual(practice.days.map(day=>day.count),[2,0,0,0,0,0,1]);
assert.deepEqual(practice.categories.map(({key,count})=>[key,count]),[['MOBILITY',0],['CORE',2],['PHYSIO',1],['CONDITIONING',0]]);
assert.equal(summarizeRoutinePractice(routinePracticeWeek(sundayNight,-1),realizations).total,1);
assert.equal(summarizeRoutinePractice(week,[]).practiceDays,0);
const unknown=summarizeRoutinePractice(week,[{...coreRealization,routine:null}]);
assert.equal(unknown.total,1);
assert.equal(unknown.categories.at(-1).count,1);
const habitSource=fs.readFileSync('src/services/routineHabitHistory.js','utf8').replace(/^import .*$/mg,'').replace(/export /g,'');
const habits=new Function(source.replace(/export /g,'')+'\n'+regularitySource+'\n'+habitSource
  +';return {routineHabitPeriod,routineHabitDays,routinePracticeById,routineHabitView,routineCommitments};')();
const pastWeek=routinePracticeWeek(sundayNight,-1);
const month=habits.routineHabitPeriod(week,'2026-12-02',1);
assert.deepEqual(month,{start:'2026-11-03',end:'2026-12-02'});
assert.equal(habits.routineHabitDays(month).flat().length % 7,0);
assert.equal(habits.routineHabitPeriod(week,'2026-12-02',3).start,'2026-09-03');
const habitRoutines=[{id:'core',category:'CORE',recurrence_days:[1,3]},
 {id:'archived',category:'PHYSIO',recurrence_days:[],archived_at:'2026-12-01T10:00:00Z'}];
const byRoutine=habits.routinePracticeById(realizations);
const coreHabits=habits.routineHabitView(habitRoutines,byRoutine,{start:week.start,end:week.end},'CORE');
assert.equal(coreHabits.counts.get(week.start),1);
assert.equal(habits.routineHabitView(habitRoutines,byRoutine,{start:week.start,end:week.end},'PHYSIO').rows.length,1);
assert.equal(habits.routineHabitView([{id:'empty',category:'CORE',created_at:'2026-11-30T12:00:00Z'}],new Map(),{start:week.start,end:week.end},'CORE',true).rows.length,1);
assert.equal(habits.routineHabitView([{id:'future',category:'CORE',created_at:'2027-01-01T12:00:00Z'}],new Map(),{start:week.start,end:week.end},'CORE',true).rows.length,0);
const goalHistory={core:[{starts:pastWeek.start,target:1},{starts:week.start,target:3}],archived:[{starts:pastWeek.start,target:1}]};
const currentCommitments=habits.routineCommitments(habitRoutines,goalHistory,byRoutine,week,week);
assert.deepEqual(currentCommitments.map(({target,count,streak,record,reached})=>[target,count,streak,record,reached]),[[3,2,1,1,false]]);
assert.equal(habits.routineCommitments(habitRoutines,goalHistory,byRoutine,pastWeek,week)[0].target,1);
assert.equal(habits.routineCommitments(habitRoutines,goalHistory,byRoutine,week,routinePracticeWeek(sundayNight,1))[0].streak,0);
const archivedCommitments=[{...habitRoutines[0],archived_at:new Date(2026,10,29,12).toISOString()}];
assert.equal(habits.routineCommitments(archivedCommitments,goalHistory,byRoutine,pastWeek,week).length,1);
assert.equal(habits.routineCommitments(archivedCommitments,goalHistory,byRoutine,week,week).length,0);
assert.equal(habits.routineCommitments(habitRoutines,goalHistory,byRoutine,routinePracticeWeek(sundayNight,-2),week).length,0);
for(const path of ['app/routines.js','src/components/routines/RoutinePresentation.js','src/components/routines/RoutineRegularity.js','src/components/routines/RoutineGoalEditor.js','src/components/navigation/CategoryNavigation.js','src/components/creation/MechanicCarousel.js','src/components/creation/CreationFrameControls.js','src/components/routines/routineEditorNavigation.js','src/components/dashboard/DashboardCoachV6Screen.js','src/services/routineService.js','src/services/routineContract.js'])require('@babel/parser').parse(fs.readFileSync(path,'utf8'),{sourceType:'module',plugins:['jsx']});
const navSource=fs.readFileSync('src/components/routines/routineEditorNavigation.js','utf8');
const nav=new Function(source.replace(/export /g,'')+'\n'+navSource.replace(/^import .*;$/m,'').replace(/export /g,'')+';return {initialRoutineEditorState,openRoutineEditorSection,advanceRoutineEditor,routineEditorIssue,ROUTINE_EDITOR_SECTIONS};')();
let navigation=nav.initialRoutineEditorState();assert.deepEqual(navigation,{active:0,revealed:0});assert.deepEqual(nav.openRoutineEditorSection(navigation,3),navigation);
const empty={name:'',category:'',mechanic:'',planned_minutes:'',parameters:{},recurrence_days:[],exercises:[]};
assert.match(nav.routineEditorIssue(empty,0),/catégorie/);const cat={...empty,category:'PHYSIO'};assert.equal(nav.routineEditorIssue(cat,0),'');navigation=nav.advanceRoutineEditor(navigation);assert.deepEqual(navigation,{active:1,revealed:1});assert.match(nav.routineEditorIssue(cat,1),/durée/);
const frame={...cat,planned_minutes:'15'};assert.equal(nav.routineEditorIssue(frame,1),'');assert.match(nav.routineEditorIssue(frame,2),/format/);
const format={...frame,mechanic:'HIIT',parameters:{rounds:'3',work_seconds:'40',rest_seconds:'0'}};assert.equal(nav.routineEditorIssue(format,2),'');assert.match(nav.routineEditorIssue({...format,parameters:{...format.parameters,rest_seconds:''}},2),/récupération/);assert.match(nav.routineEditorIssue(format,3),/exercice/);
const composed={...format,exercises:[{name:'Libre',exercise_id:null}]};assert.equal(nav.routineEditorIssue(composed,3),'');assert.match(nav.routineEditorIssue(composed,4),/nom/);assert.equal(nav.routineEditorIssue({...composed,name:'Ma routine'},4),'');assert.equal(nav.routineEditorIssue({...composed,planned_minutes:'1'},3),'');assert.match(nav.routineEditorIssue({...composed,planned_minutes:'1',parameters:{...composed.parameters,work_seconds:'90'}},3),/durée/);
const manual={...frame,mechanic:'SETS_REPS',exercises:[{name:'Kiné',sets:'3',reps:'15'}]};assert.equal(nav.routineEditorIssue(manual,3),'');assert.match(nav.routineEditorIssue({...manual,exercises:[{name:'Kiné',sets:'',reps:'15'}]},3),/Séries/);
navigation=nav.advanceRoutineEditor(nav.advanceRoutineEditor(nav.advanceRoutineEditor(navigation)));assert.deepEqual(navigation,{active:4,revealed:4});navigation=nav.openRoutineEditorSection(navigation,1);assert.deepEqual(navigation,{active:1,revealed:4});assert.deepEqual(nav.advanceRoutineEditor(navigation),{active:2,revealed:4});assert.deepEqual(nav.initialRoutineEditorState(true),{active:4,revealed:4});
const dash=fs.readFileSync('src/components/dashboard/DashboardCoachV6Screen.js','utf8');assert.ok(dash.indexOf('MON PROGRAMME DU JOUR')<dash.indexOf('<DashboardHistoryCalendarCoach'));assert.ok(dash.indexOf('Mes routines</Text>')>dash.indexOf('<DashboardHistoryCalendarCoach'));assert.match(dash,/section:'models'/);assert.match(dash,/\(tabs\)\/programmes/);const presentation=fs.readFileSync('src/components/routines/RoutinePresentation.js','utf8');const route=fs.readFileSync('app/routines.js','utf8');assert.match(presentation,/export function RoutineEditor/);assert.match(presentation,/ROUTINE_EDITOR_SECTIONS\.slice\(0,nav\.revealed\+1\)/);assert.match(presentation,/routineEditorIssue\(candidate,nav\.active\)/);assert.match(route,/scrollRef\.current\?\.scrollTo/);assert.match(presentation,/PhotoChoiceGrid items=\{routineCategories\}/);assert.match(presentation,/MechanicCarousel value=\{shownMechanic\}/);assert.match(presentation,/allowedTabatas.map/);assert.match(presentation,/tabataCycleExerciseIndices\(draft,block\)/);assert.match(presentation,/DurationControl value=\{Number\(draft\.planned_minutes\)\|\|15\}/);assert.match(presentation,/Retour au format/);assert.match(route,/editorBackRef\.current\?\.\(\)/);assert.match(route,/ComposerExercisePickerPage colors=\{colors\}/);assert.match(route,/unrestricted equipmentIds/);
// Routine category is an independent scope, before all shared picker filters.
const pickerSource=fs.readFileSync('src/utils/composerPickerPresentation.js','utf8');
const {filterPickerRows}=new Function(pickerSource.replace(/export /g,'')+';return {filterPickerRows};')();
const profiles=require('../src/services/routinePrescriptionProfiles.json');
const catalogueSource=fs.readFileSync('src/services/routineCatalogue.js','utf8').replace(/^import .*$/m,'');
const catalogueApi='{ROUTINE_CATALOGUE_IDS,selectRoutineCatalogue,routineCatalogueDoseMode,routineCatalogueDoseModes,routineCatalogueSideChoices,routineCatalogueFilters,routinePrescriptionFor}';
const {ROUTINE_CATALOGUE_IDS,selectRoutineCatalogue,routineCatalogueDoseMode,routineCatalogueDoseModes,routineCatalogueSideChoices,routineCatalogueFilters,routinePrescriptionFor}
  =new Function('profiles',catalogueSource.replace(/export /g,'')+';return '+catalogueApi)(profiles);
assert.match(route,/selectRoutineCatalogue\(catalogue,draft\?\.category,draft\?\.mechanic\)/);
const counts={MOBILITY:52,CORE:56,PHYSIO:87,CONDITIONING:58};
const fixture=[...new Set(Object.values(ROUTINE_CATALOGUE_IDS).flat()),'OUTSIDE'].map(id=>({id,name:id,exerciseType:'strength',movementPattern:'Squat',equipmentIds:[]}));
for(const [category,count] of Object.entries(counts)){
 const scoped=selectRoutineCatalogue(fixture,category);
 assert.equal(scoped.length,count);
 assert.equal(new Set(ROUTINE_CATALOGUE_IDS[category]).size,count);
 assert.deepEqual(filterPickerRows(scoped,{}),scoped);
 assert.deepEqual(filterPickerRows(scoped,{search:'OUTSIDE'},[]),[]);
 assert.deepEqual(filterPickerRows(scoped,{favoritesOnly:true},['OUTSIDE']),[]);
}
assert.deepEqual(selectRoutineCatalogue(fixture,'UNKNOWN'),[]);
assert.ok(selectRoutineCatalogue(fixture,'MOBILITY').some(row=>row.id==='EXW013'));
assert.ok(selectRoutineCatalogue(fixture,'CONDITIONING').some(row=>row.id==='EX110'));
for(const [id,trackingModes,mechanic,expected] of [["EX087",["time"],"SETS_REPS","TIME"],["EX095",["time"],"CIRCUIT","TIME"],["EX161",["reps"],"SETS_REPS","TIME"],["EX163",["reps"],"SETS_REPS","TIME"],["EX033",["reps"],"SETS_REPS","REPS"],["EX501",["time","distance","calories"],"SETS_REPS","TIME"],["sample",["distance"],"CIRCUIT","DISTANCE"],["EX033",["reps"],"TABATA","TIME"],["EX033",["reps"],"HIIT","TIME"],["sample",[],"SETS_REPS","REPS"]])assert.equal(routineCatalogueDoseMode({id,trackingModes},mechanic),expected);
const dedicated={id:'RTN_QA_ONLY',name:'Mobilisation test',routineOnly:true,routineCategories:['PHYSIO'],
  area:'Genou',trackingModes:['time','reps'],movementSide:'unilateral',equipmentIds:['E01'],equipmentOptional:true};
const both=[...fixture,dedicated];
assert.deepEqual(selectRoutineCatalogue(both,'PHYSIO').slice(-1),[dedicated]);
assert.ok(!selectRoutineCatalogue(both,'CORE').includes(dedicated));
assert.deepEqual(filterPickerRows(selectRoutineCatalogue(both,'PHYSIO'),{search:'genou',equipment:'E01',favoritesOnly:true},[dedicated.id]),[dedicated]);
assert.deepEqual(filterPickerRows([dedicated],{equipment:'E00'}),[dedicated]);
assert.equal(routineCatalogueDoseMode(dedicated,'SETS_REPS'),'TIME');
assert.equal(routineCatalogueDoseMode(dedicated,'HIIT'),'TIME');
assert.deepEqual(routineCatalogueDoseModes(dedicated),['TIME','REPS']);
assert.deepEqual(routineCatalogueSideChoices(dedicated,'TIME',false),['total','successive','left','right','alternate_sets']);
assert.deepEqual(routineCatalogueSideChoices(dedicated,'TIME',true),['total','left','right','alternate_sets']);
assert.deepEqual(routineCatalogueSideChoices({...dedicated,movementSide:'bilateral'},'TIME',false),['total']);
assert.deepEqual(routineCatalogueSideChoices({...dedicated,movementSide:'alternating'},'REPS',false),['total','alternating','alternating_per_side']);
assert.deepEqual(routineCatalogueSideChoices({id:'EX098'},'TIME',false),['total','successive','left','right','alternate_sets']);
const explicit={...dedicated,id:'RTN_QA_SIDE',routineCategories:['CORE'],variantOf:'EX098'};
const core=selectRoutineCatalogue([...both,explicit],'CORE');
assert.equal(core[0],explicit);
assert.ok(core.some(row=>row.id==='EX098'));
assert.match(presentation,/routineCatalogueSideChoices\(movement,doseMode,interval\)/);
assert.match(presentation,/displayedExercise\(current,catalogue\)/);
const prescribed={name:'Mobilisation test',exercise_id:dedicated.id,doseMode:'TIME',duration_seconds:6,sets:1,
  execution_side_mode:'single_side',execution_side:'left',duration_semantics:'total'};
const authored=c.normalizeRoutineDraft({...draft,mechanic:'SETS_REPS',exercises:[prescribed]});
assert.equal(authored.exercises[0].exercise_id,dedicated.id);
assert.deepEqual(c.initialRoutineStep(authored),{index:0,round:1,setNumber:1,phase:'work',remaining:6,side:'left'});
assert.equal(c.consumeRoutineSeconds(authored,c.initialRoutineStep(authored),6).phase,'done');
const fixedDedicated=c.normalizeRoutineDraft({...draft,planned_minutes:4,mechanic:'TABATA',parameters:{blocks:1},exercises:[prescribed]});
assert.equal(c.initialRoutineStep(fixedDedicated).remaining,20);
assert.equal(c.initialRoutineStep(fixedDedicated).side,'left');
assert.equal(c.routineKnownSeconds(fixedDedicated),240);
const currentIds=new Set([...Object.values(ROUTINE_CATALOGUE_IDS).flat(),...Object.keys(profiles).filter(id=>id.startsWith('RTN_'))]);
assert.equal(currentIds.size,223);
assert.deepEqual([...currentIds].sort(),Object.keys(profiles).sort());
for(const [id,profile] of Object.entries(profiles)){
 assert.ok(profile.units.length && profile.units.every(mode=>['TIME','REPS','DISTANCE','COUNT'].includes(mode)),id);
 assert.ok(['none','one','alternate','mixed'].includes(profile.side),id);
 assert.ok(!profile.review||!profile.interval,id);
}
assert.deepEqual(routineCatalogueDoseModes({id:'EX001'}),['REPS']);
assert.deepEqual(routineCatalogueSideChoices({id:'EX001'},'REPS',false),['total']);
assert.deepEqual(routineCatalogueDoseModes({id:'EX588'}),['REPS']);
assert.deepEqual(routineCatalogueSideChoices({id:'EX588'},'REPS',false),['total','alternating','alternating_per_side']);
assert.deepEqual(routineCatalogueDoseModes({id:'RTN_SHADOW_BOXING'}),['TIME']);
assert.deepEqual(routineCatalogueSideChoices({id:'RTN_SHADOW_BOXING'},'TIME',true),['total']);
assert.deepEqual(routineCatalogueDoseModes({id:'RTN_BRISK_WALKING'}),['TIME','DISTANCE']);
assert.deepEqual(routineCatalogueDoseModes({id:'EXW011'}),['COUNT']);
assert.equal(routineCatalogueFilters('PHYSIO',fixture).length,0);
assert.ok(routineCatalogueFilters('MOBILITY',fixture).find(f=>f.key==='MOBILITY:static').exerciseIds.has('EX161'));
assert.ok(!selectRoutineCatalogue(fixture,'MOBILITY','TABATA').some(e=>e.id==='EX161'));
assert.throws(()=>c.normalizeRoutineDraft({...fixedDraft,exercises:[
 {name:'Interdite',tabata_block:1,new_catalogue_pick:true,interval_allowed:false},
 {name:'A',tabata_block:2}
]}),/adapté aux intervalles/);
assert.throws(()=>c.normalizeRoutineDraft({...draft,exercises:[{...prescribed,requires_side:true,execution_side_mode:undefined}]}),/côté/);
assert.equal(nav.routineEditorIssue({...base,original_mechanic:'TABATA'},2),'');
const recovery=c.normalizeRoutineDraft({...draft,category:'CORE',exercises:[
  {name:'Côtés successifs',exercise_id:'EX098',sets:3,doseMode:'TIME',duration_seconds:30,
   execution_side_mode:'successive',duration_semantics:'per_side',rest_between_sides_seconds:0,set_recovery_seconds:'17'},
  {name:'Alternance',exercise_id:'EX588',sets:2,reps:12,
   execution_side_mode:'alternating',reps_semantics:'per_side',set_recovery_seconds:20}
]});
assert.deepEqual(recovery.set_recovery,{exercises:recovery.exercises,seconds:[17,20]});
assert.equal(c.routineKnownSeconds(recovery),234);
const right=c.consumeRoutineSeconds(recovery,c.initialRoutineStep(recovery),30);
assert.equal(right.side,'right');
const resting=c.consumeRoutineSeconds(recovery,right,30);
assert.deepEqual(resting,{index:0,setNumber:1,round:1,side:'right',phase:'rest',restKind:'set',remaining:17});
const resumed=c.validRoutineCheckpoint({version:2,local_date:'2026-11-26',routine:{...recovery,id:'set-rest'},step:{...resting,remaining:11}},date);
assert.equal(resumed.step.remaining,11);
const again=c.consumeRoutineSeconds(resumed.routine,resumed.step,11);
assert.equal(again.side,'left');
assert.equal(again.setNumber,2);
assert.equal(again.remaining,30);
assert.equal(c.validRoutineCheckpoint({...resumed,step:{...resumed.step,remaining:18}},date),null);
let phases=c.initialRoutineStep(recovery);
const timeline=[];
while(phases.phase!=='done'){
 timeline.push([phases.index,phases.setNumber,phases.side,phases.restKind]);
 phases=c.advanceRoutinePhase(recovery,phases);
}
assert.equal(timeline.filter(event=>event[3]==='set').length,3);
assert.equal(timeline.filter(event=>event[2]==='left'&&!event[3]).length,3);
assert.equal(timeline.filter(event=>event[2]==='right'&&!event[3]).length,3);
assert.throws(()=>c.normalizeRoutineDraft({...draft,planned_minutes:1,exercises:[{name:'Repos trop long',sets:3,reps:1,set_recovery_seconds:100}]}),/durée/);
assert.ok(!c.normalizeRoutineDraft({...draft,exercises:[{name:'Pas de repos',sets:3,reps:1,set_recovery_seconds:0}]}).set_recovery);
const {pickerZoneMatches}=new Function(pickerSource.replace(/export /g,'')+';return {pickerZoneMatches};')();
const suggestionSource=fs.readFileSync('src/services/routineSuggestions.js','utf8').replace(/^import .*$/mg,'');
const {selectRoutineSuggestions}=new Function('pickerZoneMatches','routinePrescriptionFor','selectRoutineCatalogue',
 suggestionSource.replace(/export /g,'')+';return {selectRoutineSuggestions};')(pickerZoneMatches,routinePrescriptionFor,selectRoutineCatalogue);
const reviewed=(id,category,extra={})=>({id,routineOnly:true,routineCategories:[category],equipmentIds:[],difficulty:'beginner',...extra});
const context={equipmentIds:[],compatibility:{}};
const select=(options)=>selectRoutineSuggestions({mechanic:'SETS_REPS',exercises:[],context,...options}).map(item=>item.row.id);
const mobility=[
 reviewed('RTN_ANKLE_CARS','MOBILITY',{bodyRegion:'Lower'}),
 reviewed('RTN_ACTIVE_STRAIGHT_LEG_RAISE','MOBILITY',{bodyRegion:'Lower'}),
 reviewed('RTN_CROSS_BODY_SHOULDER_STRETCH','MOBILITY',{bodyRegion:'Upper'}),
 reviewed('RTN_SUPINE_HAMSTRING_STRETCH','MOBILITY',{bodyRegion:'Lower'}),
];
assert.deepEqual(select({rows:mobility,category:'MOBILITY',zone:'Lower',context:{...context,goal:'Strength'}}),
 ['RTN_ACTIVE_STRAIGHT_LEG_RAISE','RTN_ANKLE_CARS','RTN_SUPINE_HAMSTRING_STRETCH']);
assert.deepEqual(select({rows:mobility,category:'MOBILITY',zone:'Upper'}),['RTN_CROSS_BODY_SHOULDER_STRETCH']);
assert.deepEqual(select({rows:mobility,category:'MOBILITY',context:null}),[]);
assert.deepEqual(select({rows:mobility,category:'MOBILITY',context:{restricted:true}}),[]);
assert.deepEqual(select({rows:mobility,category:'PHYSIO'}),[]);
const coreOptions=[
 {id:'EX081',difficulty:'Débutant'},{id:'EX101',difficulty:'Débutant'},
 reviewed('RTN_BENT_KNEE_SIDE_PLANK','CORE'),reviewed('RTN_BEAR_PLANK_HOLD','CORE'),
 reviewed('RTN_LONG_LEVER_PLANK','CORE',{difficulty:'advanced'}),reviewed('RTN_QUAD_SET','PHYSIO'),
];
const clear={equipment_ok:true,environment_ok:true,equipment_groups:[]};
assert.deepEqual(select({rows:coreOptions,category:'CORE',exercises:[{exercise_id:'EX081'}],
 context:{...context,compatibility:{EX081:clear,EX101:clear}}}),['EX101','RTN_BENT_KNEE_SIDE_PLANK']);
const conditioning=[
 {id:'EX156'},reviewed('RTN_SHADOW_BOXING','CONDITIONING'),
 reviewed('RTN_BOX_STEP_OVER','CONDITIONING',{equipmentIds:['E10']}),
 reviewed('RTN_INCLINE_MOUNTAIN_CLIMBER','CONDITIONING',{equipmentIds:['E20']}),
];
const rope={equipment_ok:true,environment_ok:true,equipment_groups:[['E02']]};
assert.deepEqual(select({rows:conditioning,category:'CONDITIONING',mechanic:'TABATA',
 context:{equipmentIds:['E02','E10'],compatibility:{EX156:rope}}}),['EX156','RTN_SHADOW_BOXING']);
assert.deepEqual(select({rows:conditioning,category:'CONDITIONING',mechanic:'CIRCUIT',
 context:{equipmentIds:['E02'],compatibility:{EX156:{...rope,equipment_ok:false}}}}),['RTN_SHADOW_BOXING']);
assert.deepEqual(select({rows:conditioning,category:'CONDITIONING',mechanic:'HIIT',
 context:{equipmentIds:[],compatibility:{EX156:rope}}}),['RTN_SHADOW_BOXING']);
assert.match(route,/onAddSuggestion={addCatalogueExercise}/);
assert.ok(presentation.includes('hasRoutineSuggestions(draft.category)?<RoutineSuggestions'));
assert.ok(presentation.includes('onPress={()=>onAdd(row)}'));
const nameSource=fs.readFileSync('src/utils/exerciseNames.js','utf8');
const {exerciseSearchMatches,resolveExerciseNames}=new Function('catalogue',nameSource.replace(/^import .*$/m,'').replace(/export /g,'')+';return {exerciseSearchMatches,resolveExerciseNames};')({});
const bilingual={...dedicated,nameEntry:{fr:'Exercice de genou',en:'Knee movement',priority:'fr',aliases:['Flexion de test']}};
assert.deepEqual(resolveExerciseNames(bilingual,'en',{detail:true}),{primary:'Knee movement',secondary:'Exercice de genou'});
assert.ok(exerciseSearchMatches(bilingual,'flexion de test'));
assert.equal(c.normalizeRoutineDraft({...draft,mechanic:'SETS_REPS',exercises:[{name:dedicated.name,exercise_id:dedicated.id,sets:2,reps:5}]}).exercises[0].exercise_id,dedicated.id);
assert.match(route,/doseMode=routineCatalogueDoseMode\(e,draft.mechanic\)/);
assert.match(route,/rows=\{pickerRows\} unrestricted equipmentIds/);
const routinePickerUI=fs.readFileSync('src/workout/ComposerExercisePickerPage.js','utf8');
require('@babel/parser').parse(routinePickerUI,{sourceType:'module',plugins:['jsx']});
assert.match(route,/inlineFilters routineFilters=\{movementFilters\}/);
assert.match(routinePickerUI,/inlineFilters=false,fixedType=''/);
assert.match(routinePickerUI,/const listVisible=inlineFilters\|\|/);
assert.match(routinePickerUI,/type:fixedType\|\|type/);
assert.match(routinePickerUI,/onPress=\{\(\)=>\{setZone\(item.key\);setLimit\(40\);\}\}/);
assert.match(routinePickerUI,/photoCardActive:\{borderColor:c.secondaryAccent\}/);
assert.match(routinePickerUI,/!fixedType&&types.length>0\?<Pressable/);
assert.match(routinePickerUI,/onPress=\{\(\)=>setDetailId\(row.id\)\}/);
assert.match(routinePickerUI,/onSelect=\{selectFromDetail\}/);
for(const match of routinePickerUI.matchAll(/require\('\.\.\/\.\.\/(assets\/[^']+)'\)/g))assert.ok(fs.existsSync(match[1]),match[1]);
assert.match(presentation,/ExerciseDetail key=\{detail.id\}/);assert.match(presentation,/export function RoutinePlayer/);assert.match(presentation,/strokeDashoffset/);assert.match(presentation,/onStart\(row\)/);
const routineList=presentation.slice(presentation.indexOf('export function RoutineList('),presentation.indexOf('export function RoutineDetail('));
assert.ok(!/TES HABITUDES|UN PEU, SOUVENT|À TA DISPOSITION/.test(routineList));
assert.match(routineList,/ellipsis-vertical/);assert.match(routineList,/fn:onEdit/);assert.match(routineList,/fn:onCopy/);assert.match(routineList,/fn:onArchive/);assert.match(routineList,/Reprendre/);assert.match(route,/onArchive=\{row=>\{archive\(row\)/);
assert.match(routineList,/defaultPhoto=\{ROUTINE_PHOTOS\[row.category\]/);
assert.match(routineList,/LinearGradient/);assert.match(routineList,/minHeight:172/);assert.match(routineList,/\{row.name\}/);
assert.ok(!routineList.includes('onCreate'));
const formatPreviewSource=fs.readFileSync('src/components/routines/routineFormatPreview.js','utf8');
const formatPreview=new Function(formatPreviewSource.replace(/export /g,'')+';return {intervalFormatPreview,changeFormatCounter};')();
assert.deepEqual(formatPreview.intervalFormatPreview({rounds:'3',work_seconds:'40',rest_seconds:'20'}),{rounds:3,configured:true,work:40,rest:20,visibleCycles:3,secondsPerExercise:180});
assert.equal(formatPreview.intervalFormatPreview({rounds:12,work_seconds:17,rest_seconds:0}).secondsPerExercise,204);
assert.equal(formatPreview.intervalFormatPreview({rounds:12,work_seconds:17,rest_seconds:0}).visibleCycles,8);
assert.equal(formatPreview.intervalFormatPreview({rounds:'',work_seconds:40,rest_seconds:20}).secondsPerExercise,null);
assert.equal(formatPreview.intervalFormatPreview({rounds:3,work_seconds:40,rest_seconds:''}).configured,false);
assert.equal(formatPreview.changeFormatCounter('',1,1,5),'5');assert.equal(formatPreview.changeFormatCounter('3',-1,1,5),'1');
assert.equal(formatPreview.changeFormatCounter('3',-1,0,5),'0');assert.equal(formatPreview.changeFormatCounter('9998',1,0,5),'9999');
const mechanicCarousel=fs.readFileSync('src/components/creation/MechanicCarousel.js','utf8');
assert.match(mechanicCarousel,/<MechanicSignature mechanic=\{item.key\}/);
assert.match(mechanicCarousel,/fontFamily:fontFamilies.medium,fontSize:19,lineHeight:25,letterSpacing:0.3/);
assert.match(mechanicCarousel,/Array.from\(\{length:8\}/);
assert.match(mechanicCarousel,/compact=false/);
assert.match(mechanicCarousel,/const effort=c.secondaryAccent,rest=c.accent/);
assert.match(mechanicCarousel,/x=\{7\+i\*44\} effort=\{effort\} rest=\{rest\}/);
assert.match(mechanicCarousel,/x=\{7\+i\*16\} effort=\{effort\} rest=\{rest\}/);
assert.match(mechanicCarousel,/compactDescriptions\[item.key\]/);
assert.match(mechanicCarousel,/height:7,gap:3/);
const editorPresentation=presentation.slice(presentation.indexOf('export function RoutineEditor('),presentation.indexOf('export function RoutinePlayer('));
assert.match(editorPresentation,/shortTitle=\{shortTitles\[i\]\}/);assert.match(editorPresentation,/selectionStyle="routine"/);assert.match(editorPresentation,/<MechanicCarousel[^\n]+ compact\/>/);assert.match(editorPresentation,/parameters=\{p\} compact/);assert.match(editorPresentation,/<FormatCounter label="Tours"/);assert.match(editorPresentation,/selectedTabata\*4/);assert.match(editorPresentation,/Array.from\(\{length:blocks\}/);assert.match(editorPresentation,/Information sur le temps restant/);assert.match(editorPresentation,/Information sur la durée totale/);assert.ok(!editorPresentation.includes('CRÉATION LIBRE'));
const routineDetail=presentation.slice(presentation.indexOf('export function RoutineDetail('),presentation.indexOf('function ProgressiveSection('));
assert.match(routineDetail,/ROUTINE_PHOTOS\[routine.category\]/);assert.match(routineDetail,/ExerciseArtwork imagePath/);assert.match(routineDetail,/getRoutineExerciseById\(e.exercise_id\)/);assert.match(routineDetail,/<ExerciseDetail key=/);assert.match(routineDetail,/<RoutineGoalEditor/);assert.match(routineDetail,/setRoutineGoal\(ownerId,routine.id/);assert.match(route,/Lancer la routine',\(\)=>start\(selected\)/);
assert.match(routineList,/\.\.\.s\.eyebrow,color:c\.secondaryAccent/);assert.match(routineList,/name="time-outline" size=\{15\} color=\{c\.secondaryAccent\}/);assert.match(routineList,/name="calendar-outline" size=\{14\} color=\{c\.secondaryAccent\}/);assert.match(route,/primary\?colors\.textOnAccent:colors\.text/);
assert.match(route,/library\?<Image source=\{isDark\?darkBrandIcon:lightBrandIcon\}/);
assert.match(route,/<\/ScrollView>\{library\?<View[^\n]+btn\('Créer une routine',createFromLibrary/);
const listFilter=new Function('rows','category',routineList.match(/const visible=rows.filter[^;]+;/)[0]+'return visible;');
const samples=[{id:'m',category:'MOBILITY'},{id:'c',category:'CORE'},{id:'k',category:'PHYSIO'}];assert.deepEqual(listFilter(samples,''),samples);assert.deepEqual(listFilter(samples,'CORE'),[samples[1]]);assert.deepEqual(listFilter(samples,'CONDITIONING'),[]);
assert.match(route,/onFinish=\{finish\}/);assert.match(route,/addPersonal=\{\(\)=>add\(personal\(\)\)\}/);assert.match(dash,/MON ESPACE D’ENTRAÎNEMENT/);assert.match(dash,/trainingGrid/);console.log('PASS routine contract, day rows, mechanics, timer transitions, resume, routes and JSX');
