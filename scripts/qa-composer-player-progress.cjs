const assert = require('node:assert/strict');
const fs = require('node:fs');
const load = (path, names) => new Function(fs.readFileSync(path,'utf8').replaceAll('export const ','const ').replaceAll('export function ','function ') + `\nreturn {${names}};`)();
const api = load('src/utils/composerSkillExecution.js','skillExecutionUnits,skillElapsed,skillExecutionUpdates,confirmedSeriesLoad,usesSequentialStrengthExecution,preparationExecutionForBlock');
const ex = {sessionExerciseId:'instance-a',exerciseId:'EX1',name:'Hold',prescriptionJson:{sets:2,execution_target_duration_seconds:35,rest_between_sets_seconds:60,duration_semantics:'per_side'}};
const units=api.skillExecutionUnits([ex]);
assert.equal(units.length,4);assert.deepEqual(units.map(u=>u.side),['left','right','left','right']);
assert.deepEqual(units.map(u=>u.restSeconds),[0,60,0,60]);
assert.throws(()=>api.skillExecutionUnits([{...ex,prescriptionJson:{}}]),/Séries manquantes/);
assert.equal(api.skillElapsed({elapsedSeconds:10,runningSince:1000},6000),15);
assert.equal(api.skillElapsed({elapsedSeconds:10,runningSince:null},6000),10);
const results={[units[0].key]:{duration_seconds:35,load_kg:null}};
let out=api.skillExecutionUpdates([ex],units,results,false)['instance-a'];
assert.equal(out.status,'adapted');assert.equal(out.durationSeconds,35);assert.equal(out.performanceActualJson.skill_sets.length,1);
assert.equal(api.skillExecutionUpdates([ex],units,{},false)['instance-a'].status,'not_completed');
for(const u of units) results[u.key]={duration_seconds:35,load_kg:null};
out=api.skillExecutionUpdates([ex],units,results,true)['instance-a'];assert.equal(out.status,'completed');assert.equal(out.durationSeconds,140);
const p=load('src/utils/composerPlayerProgress.js','composerPlayerSnapshot,hydrateComposerPlayerProgress,composerProgressFingerprint,restoreRunningClock,composerRecordedInstanceIds,supportsPlayerCheckpoint,wodOccurrenceConfirmation,composerCanSwapFutureWodStation');
const workout={sessionId:'session',meta:{source:'w11_composer'},exercises:[ex],skillRuntime:{index:1,results}};
const snapshot=p.composerPlayerSnapshot(workout,1000);snapshot.exercises[0].status='adapted';
const restored=p.hydrateComposerPlayerProgress(workout,{revision:2,contract_key:'contract',progress:snapshot},6000);
assert.equal(restored.exercises[0].prescriptionJson,ex.prescriptionJson);assert.equal(restored.skillRuntime.index,1);
assert.equal(restored.composerPlayerProgress.loaded,true);assert.equal(restored.exercises[0].status,'adapted');
assert.equal(p.hydrateComposerPlayerProgress(workout,{closed:true,progress:snapshot}).exercises[0].status,undefined,'Closed history must not be overwritten by execution cache');
console.log('PASS Skill units, explicit sides, rests, holds, partial/full, exact identity, protected prescriptions/history');

const unlock = { ...ex, blockKey: 'unlock', prescriptionJson: { sets: 1, duration_seconds_min: 30,
  duration_semantics: 'per_side', preparation_execution_version: 'preparation-execution-v1' } };
const historic = { sessionId: 'historic', exercises: [unlock], validatedBlocks: [],
  unlockRuntime: { sessionId: 'historic', index: 1, results: { 'instance-a:1:left': { duration_seconds: 30 } }, runningSince: 2000 } };
assert.equal(p.supportsPlayerCheckpoint(historic), true);
assert.equal(api.preparationExecutionForBlock('unlock', historic.exercises), 'unlock');
assert.equal(p.supportsPlayerCheckpoint({ exercises: [ex] }), false);
assert.equal(api.preparationExecutionForBlock('unlock', [ex]), null);
assert.equal(api.preparationExecutionForBlock('unlock', [unlock, ex]), null);
const restoredUnlock = p.hydrateComposerPlayerProgress(historic, {
  revision: 1, progress: p.composerPlayerSnapshot(historic, 3000),
}, 4500);
assert.deepEqual(restoredUnlock.unlockRuntime, historic.unlockRuntime);
assert.deepEqual(restoredUnlock.validatedBlocks, []);
assert.deepEqual(p.composerRecordedInstanceIds(restoredUnlock), ['instance-a']);
const unlockUnits = api.skillExecutionUnits([unlock]);
assert.deepEqual(unlockUnits.map(u => [u.side, u.seconds]), [['left', 30], ['right', 30]]);
const unlockResult = api.skillExecutionUpdates([unlock], unlockUnits, historic.unlockRuntime.results, false, 'unlock')['instance-a'];
assert.equal(unlockResult.durationSeconds, 30);
assert.equal(unlockResult.status, 'adapted');
assert.equal(unlockResult.performanceActualJson.warmup_sets.length, 1);
for (const route of ['environment-session-core', 'session-focused-core']) {
  const source = fs.readFileSync(`app/workout/${route}.js`, 'utf8');
  assert.match(source, /preparationExecutionForBlock\(/);
  assert.match(source, /<PreparationBlockPlayer /);
  require('@babel/parser').parse(source, { sourceType: 'module', plugins: ['jsx'] });
}
console.log('PASS historical Unlock checkpoint, paired hold, partial actual and shared Player entry points');

const contextSource = fs.readFileSync('src/contexts/WorkoutContext.js', 'utf8');
const reduceWodRuntime = new Function('recordSessionExecutionEventQuietly',
  contextSource.slice(contextSource.indexOf('function numeric('), contextSource.indexOf('function appendSkillCompletionEvents('))
    + '\nreturn enrichControlledWodRuntime;'
)(() => {});
const playerStart = { event_type:'WOD_STARTED', idempotency_key:'play013:WOD_STARTED:0:0', payload:{elapsed_seconds:0} };
const playerPast = { event_type:'ITEM_COMPLETED', idempotency_key:'play013:ITEM_COMPLETED:1:15', payload:{item_index:0} };
const runtimeInput = { version:'play-013-wod-player-v3', occurrenceVersion:'wod-occurrences-v1', mechanic:'CHIPPER',
  started:true, paused:false, elapsedSeconds:15, currentItemIndex:1, executionEvents:[playerStart, playerPast] };
const runningRuntime = reduceWodRuntime(null, runtimeInput, 'fixture');
const pausedRuntime = reduceWodRuntime(runningRuntime, { ...runtimeInput, paused:true }, 'fixture');
assert.deepEqual(pausedRuntime.executionEvents.filter(event => event.idempotency_key.startsWith('play013:')), [playerStart, playerPast]);
assert.equal(pausedRuntime.occurrenceVersion, runtimeInput.occurrenceVersion);
const savedRuntime = p.composerPlayerSnapshot({ sessionId:'fixture', wodRuntime:pausedRuntime }).wodRuntime;
assert.equal(savedRuntime.executionEvents.at(1).payload.item_index, 0);
console.log('PASS V3 station events and occurrence version reach the persisted checkpoint once');

const playerSource = fs.readFileSync('src/components/workout/WodProtocolPlayerV3.js', 'utf8');
const appendWodEvent = new Function('numberOr',
  playerSource.slice(playerSource.indexOf('function appendRuntimeEvent('), playerSource.indexOf('function useSecondClock(')) +
  '\nreturn appendRuntimeEvent;'
)(Number);
const manualStations = ['a', 'b', 'c', 'd'].map((id, i) => ({
  sessionExerciseId: id, exerciseId: 'EX' + i, blockKey: 'wod',
}));
const proof = p.wodOccurrenceConfirmation(0, [manualStations[0]]);
assert.deepEqual(proof, { version: 'wod-occurrences-v1', ordinal: 0, stations: [{ session_exercise_id: 'a', exercise_id: 'EX0' }] });
assert.equal(p.wodOccurrenceConfirmation(1, [manualStations[0], manualStations[0]]), null);
assert.equal(p.wodOccurrenceConfirmation(1, [{ id: 'EX0' }]), null);
for (const [mechanic, event, parameters, cursor] of [
  ['SETS_REPS', 'SET_COMPLETED', { sets: 3 }, { manualStep: 2, currentItemIndex: 0 }],
  ['DECK', 'CARD_COMPLETED', { deck_order: [1, 2, 3, 2, 4].map(suit_index => ({ suit_index })) }, { manualStep: 1, currentItemIndex: 1 }],
]) {
  const events = appendWodEvent([playerStart], event, 15, {}, proof);
  assert.equal(appendWodEvent(events, event, 16, {}, proof), events);
  const rt = { ...runtimeInput, mechanic, parameters, ...cursor, paused: true, finished: false, executionEvents: events };
  const base = { ...workout, exercises: manualStations, wodRuntime: reduceWodRuntime(null, rt, 'fixture') };
  assert.equal(p.composerCanSwapFutureWodStation(base, 'c'), true);
  assert.equal(p.composerCanSwapFutureWodStation(base, 'a'), mechanic === 'SETS_REPS');
  assert.equal(p.composerCanSwapFutureWodStation(base, 'b'), false);
  const replacement = { ...manualStations[2], exerciseId: 'EX5' };
  const progress = p.composerPlayerSnapshot(base, 3000);
  const resumed = p.hydrateComposerPlayerProgress({ ...base, exercises: [manualStations[0], manualStations[1], replacement, manualStations[3]] },
    { revision: 2, progress }, 4500);
  assert.equal(resumed.wodRuntime.executionEvents.find(x => x.event_type === event).payload.occurrence.stations[0].exercise_id, 'EX0');
  assert.equal(resumed.exercises[2].exerciseId, 'EX5');
  assert.equal(resumed.wodRuntime.elapsedSeconds, base.wodRuntime.elapsedSeconds);
  const missing = { ...base, wodRuntime: { ...rt, executionEvents: [playerStart] } };
  assert.equal(p.composerCanSwapFutureWodStation(missing, 'c'), false);
  const mismatched = { ...base, exercises: [{ ...manualStations[0], exerciseId: 'EX9' }, ...manualStations.slice(1)] };
  assert.equal(p.composerCanSwapFutureWodStation(mismatched, 'c'), false);
}
const groupProof = p.wodOccurrenceConfirmation(2, manualStations);
const groupEvents = ['ROUND_COMPLETED', 'STEP_COMPLETED'].map(event => appendWodEvent([], event, 27, {}, groupProof)[0]);
const groupRuntime = reduceWodRuntime(null, { ...runtimeInput, executionEvents: groupEvents }, 'fixture');
const groupResumed = reduceWodRuntime(groupRuntime, { ...runtimeInput, executionEvents: groupEvents }, 'fixture');
assert.deepEqual(groupResumed.executionEvents.filter(event => event.payload?.occurrence), groupEvents);
const lifecycleNoise = Array.from({ length: 215 }, (_, i) => ({
  event_type: 'WOD_PLAYER_PAUSE', idempotency_key: 'pause:' + i, payload: {},
}));
const longTrace = reduceWodRuntime({ ...runtimeInput, executionEvents: [playerStart, ...groupEvents, ...lifecycleNoise] },
  runtimeInput, 'fixture');
assert.ok(longTrace.executionEvents.includes(playerStart));
assert.deepEqual(longTrace.executionEvents.filter(event => event.payload?.occurrence), groupEvents);
assert.equal(longTrace.executionEvents.filter(event => event.event_type === 'WOD_PLAYER_PAUSE').length, 200);
const round = appendWodEvent([playerStart], 'ROUND_COMPLETED', 25, {},
  p.wodOccurrenceConfirmation(0, manualStations));
const circuit = { ...workout, exercises: manualStations, wodRuntime: { ...runtimeInput,
  mechanic: 'CIRCUIT', paused: true, finished: false, completedRounds: 1, restRemaining: 10, currentItemIndex: 0,
  parameters: { rounds: 3, rest_between_rounds_seconds: 15 }, executionEvents: round,
} };
assert.equal(p.composerCanSwapFutureWodStation(circuit, 'a'), true);
assert.equal(p.composerCanSwapFutureWodStation({
  ...circuit, wodRuntime: { ...circuit.wodRuntime, restRemaining: 0 },
}, 'a'), true);
assert.equal(p.composerCanSwapFutureWodStation({
  ...circuit, wodRuntime: { ...circuit.wodRuntime, restRemaining: 0, parameters: { rounds: 2 } },
}, 'a'), false);
assert.equal(p.composerCanSwapFutureWodStation({
  ...circuit, wodRuntime: { ...circuit.wodRuntime, executionEvents: round.slice(0, 1) },
}, 'a'), false);
for (const [mechanic,parameters] of [
  ['EVERY_X_MINUTES',{ interval_seconds:60,cycles:2 }],
  ['PROGRESSIVE_INTERVAL',{ interval_seconds:60,time_limit_seconds:120 }],
]) {
  const timed = { ...workout,exercises:manualStations,wodRuntime:{...runtimeInput,mechanic,parameters,
    currentItemIndex:0,elapsedSeconds:20,paused:true,finished:false,executionEvents:[playerStart]} };
  assert.equal(p.composerCanSwapFutureWodStation(timed,'a'),true);
  assert.equal(p.composerCanSwapFutureWodStation({...timed,wodRuntime:{...timed.wodRuntime,elapsedSeconds:60}},'a'),false);
}
console.log('PASS manual occurrence identity, checkpoint and resumed station protections');

 
// #48: the same paused WOD must qualify regardless of producer when the
// automatic session has a real shared checkpoint contract. No legacy bypass.
{
  const preparation={sessionExerciseId:'warm',exerciseId:'EX429',blockKey:'warmup',
    prescriptionJson:{preparation_execution_version:'preparation-execution-v1'}};
  const stations=manualStations;
  const event=(event_type,ordinal,ex,payload={})=>({event_type,payload:{...payload,
    occurrence:p.wodOccurrenceConfirmation(ordinal,ex)}});
  const baseRuntime={...runtimeInput,paused:true,finished:false,elapsedSeconds:15,
    currentItemIndex:0,executionEvents:[playerStart]};
  const cases=[
    ['CHIPPER',{currentItemIndex:1,executionEvents:[playerStart,event('ITEM_COMPLETED',0,[stations[0]],{item_index:0})]},'c'],
    ['REP_TARGET',{currentItemIndex:1,executionEvents:[playerStart,event('ITEM_COMPLETED',0,[stations[0]],{item_index:0})]},'c'],
    ['EMOM',{parameters:{station_seconds:60,cycles:3}},'c'],
    ['HIIT',{parameters:{work_seconds:40,rest_seconds:20,exercise_count:4,rounds:3}},'c'],
    ['ODD_EVEN',{parameters:{station_seconds:60,cycles:3,odd_position:1,even_position:2}},'b',stations.slice(0,2)],
    ['DECK',{currentItemIndex:1,parameters:{deck_order:[1,2,3,1,4].map(suit_index=>({suit_index}))},executionEvents:[playerStart,event('CARD_COMPLETED',0,[stations[0]])]},'a'],
    ['SETS_REPS',{manualStep:2,parameters:{sets:3},executionEvents:[playerStart,event('SET_COMPLETED',0,[stations[0]])]},'a'],
    ['CIRCUIT',{completedRounds:1,restRemaining:0,parameters:{rounds:3,rest_between_rounds_seconds:15},executionEvents:[playerStart,event('ROUND_COMPLETED',0,stations)]},'a'],
    ['AMRAP',{completedRounds:1,parameters:{duration_minutes:15},executionEvents:[playerStart,event('ROUND_COMPLETED',0,stations)]},'a'],
    ['FOR_TIME',{completedRounds:1,parameters:{rounds:3,cap_seconds:180},executionEvents:[playerStart,event('ROUND_COMPLETED',0,stations)]},'a'],
    ['LADDER',{manualStep:2,parameters:{rungs:4},executionEvents:[playerStart,event('STEP_COMPLETED',0,stations)]},'a'],
    ['COUPLET',{manualStep:2,parameters:{rungs:4},executionEvents:[playerStart,event('STEP_COMPLETED',0,stations)]},'a'],
    ['PYRAMID',{manualStep:2,parameters:{multipliers:[1,2,1],cycles:2},executionEvents:[playerStart,event('STEP_COMPLETED',0,stations)]},'a'],
    ['EVERY_X_MINUTES',{parameters:{interval_seconds:60,cycles:3}},'a'],
    ['PROGRESSIVE_INTERVAL',{parameters:{interval_seconds:60,time_limit_seconds:180}},'a'],
  ];
  for (const [mechanic,patch,id,custom] of cases) {
    const planned={sessionId:'fixture',sessionStarted:true,meta:{source:'w11_composer'},
      exercises:[preparation,...(custom??stations)],composerPlayerProgress:{loaded:true,contractKey:'fixture-contract',revision:2},
      wodRuntime:{...baseRuntime,...patch,mechanic}};
    const today={...planned,meta:{source:'automatic'}};
    assert.equal(p.composerCanSwapFutureWodStation(planned,id),true,mechanic+' Composer');
    assert.equal(p.composerCanSwapFutureWodStation(today,id),true,mechanic+' Today');
    for (const refused of [
      {...today,composerPlayerProgress:{loaded:false,contractKey:'fixture-contract'}},
      {...today,composerPlayerProgress:{loaded:true}},
      {...today,composerPlayerProgress:undefined},
      {...today,exercises:today.exercises.filter(x=>x.blockKey==='wod')},
      {...today,wodRuntime:{...today.wodRuntime,paused:false}},
      {...today,sessionClosed:true},
      {...today,sessionStarted:false},
      {...today,exercises:today.exercises.map(x=>x.sessionExerciseId===id?{...x,repsCompleted:2}:x)},
    ]) assert.equal(p.composerCanSwapFutureWodStation(refused,id),false,mechanic+' protected');
  }
  console.log('PASS #48 15 WOD mechanics: shared Today/Composer checkpoint eligibility and preserved refusals');
}


const running=p.restoreRunningClock({started:true,paused:false,elapsedSeconds:10,totalSeconds:240,completedRounds:2,restRemaining:30},1000,61000);
assert.equal(running.elapsedSeconds,70);assert.equal(running.completedRounds,2);assert.equal(running.restRemaining,0);
assert.equal(p.restoreRunningClock({started:true,paused:true,elapsedSeconds:10},1000,61000).elapsedSeconds,10);
assert.deepEqual(p.composerRecordedInstanceIds({strengthDrafts:{one:{sets:[{done:true}]}},skillRuntime:{results:{'two:1:left':{reps:4}}}}),['one','two']);
for (const state of [{elapsedSeconds:12,runningSince:null},{load:0},{measuredDistance:'25'},{restUntil:100}]) {
  const prescriptionJson={composer_series_version:'COMPOSER_FREE_SERIES_V1'};
  assert.deepEqual(p.composerRecordedInstanceIds({
    playerCursor:{sessionExerciseId:'current'},
    skillRuntime:state,
    exercises:[
      {sessionExerciseId:'current',blockKey:'skill',prescriptionJson},
      {sessionExerciseId:'next',blockKey:'skill',prescriptionJson},
    ],
  }),['current']);
}

const prep = api.skillExecutionUnits([
 {sessionExerciseId:'a',name:'A',prescriptionJson:{execution_target_reps:8}},
 {sessionExerciseId:'b',name:'B',prescriptionJson:{duration_seconds:20}},
], {sets:3,rounds:true});
assert.deepEqual(prep.map(u=>u.sessionExerciseId+u.setIndex),['a1','b1','a2','b2','a3','b3']);


async function verifySeriesConfirmation(){
 const source=require('node:fs').readFileSync('src/components/workout/ComposerSkillPlayer.js','utf8');
 const handlers=source.slice(source.indexOf('  function confirm()'),source.indexOf('  const box ='));
 const make=new Function('unit','state','plan','confirmedSeriesLoad','optionalDistance',`
 const executionEnabled=true,confirmation={current:null},completion={current:false},exercises=[],blockType='strength';
 const skillElapsed=()=>43;
 let writes=[],alerts=0,finishes=0,release;
 const Alert={alert:()=>alerts++},onRuntimeChange=v=>writes.push(v),skillExecutionUpdates=(e,u,r)=>r;
 const onComplete=()=>{finishes++;return new Promise(resolve=>release=resolve);};
 `+handlers+`
 return {confirm,finish,state:()=>({writes,alerts,finishes}),release:()=>release?.()};
 `);
 const makeWithLoad=(unit,state,plan)=>make(unit,state,plan,api.confirmedSeriesLoad,
   Boolean(unit.seconds && unit.exercise?.trackingModes?.includes('distance')));
 const timed={key:'hold:1:left',seconds:20,setIndex:1,restSeconds:0};
 const x=makeWithLoad(timed,{index:0,results:{}},{units:[timed]});
 x.confirm();x.confirm();await x.finish({},true);
 assert.equal(x.state().writes.length,1);
 assert.equal(x.state().writes[0].results[timed.key].duration_seconds,20);
 assert.equal(x.state().finishes,1);x.release();
 const explicit=makeWithLoad(timed,{index:0,results:{},actual:'12'},{units:[timed,{}]});explicit.confirm();
 assert.equal(explicit.state().writes[0].results[timed.key].duration_seconds,12);
 for(const unit of [{key:'reps',reps:8},{key:'count',count:6,countUnit:'barreaux'}]){
  const y=makeWithLoad(unit,{index:0,results:{},actual:'2.5'},{units:[unit]});y.confirm();
  assert.equal(y.state().alerts,1);assert.equal(y.state().writes.length,0);
 }
 const rest=makeWithLoad(timed,{index:0,results:{},restUntil:Date.now()+10000},{units:[timed]});rest.confirm();assert.equal(rest.state().writes.length,0);
 const first={key:'a:1:both',sessionExerciseId:'a',reps:6,setIndex:1,restSeconds:30,exercise:{prescriptionJson:{}}};
 const second={key:'b:1:both',sessionExerciseId:'b',reps:6,setIndex:1};
 const transition=makeWithLoad(first,{index:0,results:{}},{units:[first,second]});transition.confirm();assert.equal(transition.state().writes[0].restUntil,null);
 const authored={...first,exercise:{prescriptionJson:{rest_between_exercises_seconds:10}}};
 const explicitTransition=makeWithLoad(authored,{index:0,results:{}},{units:[authored,second]});explicitTransition.confirm();assert.ok(explicitTransition.state().writes[0].restUntil>Date.now());
 const same=makeWithLoad(first,{index:0,results:{}},{units:[first,{...second,sessionExerciseId:'a'}]});same.confirm();assert.ok(same.state().writes[0].restUntil>Date.now());
 const loaded={...first,exercise:{prescriptionJson:{load_scope:'per_implement'}}};
 const loadedConfirmation=makeWithLoad(loaded,{index:0,results:{},load:'8,5'},{units:[loaded,second]});
 loadedConfirmation.confirm();assert.equal(loadedConfirmation.state().writes[0].results[loaded.key].load_kg,8.5);
 assert.equal(loadedConfirmation.state().writes[0].results[loaded.key].load_scope,'per_implement');
 const noLoad=makeWithLoad(loaded,{index:0,results:{}},{units:[loaded,second]});noLoad.confirm();
 assert.equal(noLoad.state().writes[0].results[loaded.key].load_kg,null);
 assert.equal(noLoad.state().writes[0].results[loaded.key].load_scope,undefined);
 const assisted={...first,exercise:{trackingModes:['reps','assistance']}};
 const machine=makeWithLoad(assisted,{index:0,results:{},load:'0'},{units:[assisted,second]});
 machine.confirm();
 assert.equal(machine.state().writes[0].results[assisted.key].assistance_kg,0);
 assert.equal(machine.state().writes[0].results[assisted.key].load_kg,undefined);
 const cardio={...timed,exercise:{trackingModes:['time','distance']}};
 for (const [value,expected] of [['',null],['21,5',21.5]]) {
   const run=makeWithLoad(cardio,{index:0,results:{},measuredDistance:value},{units:[cardio,second]});
   run.confirm();
   assert.equal(run.state().writes[0].results[cardio.key].duration_seconds,20);
   assert.equal(run.state().writes[0].results[cardio.key].distance_meters,expected);
 }
 console.log('PASS duplicate set confirmation, bounded automatic hold, explicit partial result, integer reps/count and recovery lock');
}
verifySeriesConfirmation().catch(e=>{console.error(e);process.exitCode=1;});

for (const [metric,target,sum] of [['duration_seconds',30,180],['reps',6,36]]) {
 const scope=metric==='reps'?'reps_semantics':'duration_semantics';
 const e={sessionExerciseId:'catalogue-side',name:'Côtés de recette',
   prescriptionJson:{sets:3,[metric]:target,[scope]:'per_side',execution_side_mode:'successive'}};
 const units=api.skillExecutionUnits([e]);
 assert.deepEqual(units.map(unit=>unit.side),['left','right','left','right','left','right']);
 const results=Object.fromEntries(units.map(unit=>[unit.key,{[metric]:target}]));
 const actual=api.skillExecutionUpdates([e],units,results,true,'strength')['catalogue-side'];
 assert.equal(actual[metric==='reps'?'repsCompleted':'durationSeconds'],sum);
 assert.equal(actual.performanceActualJson.gym_sets.length,6);
 const legacy=api.skillExecutionUnits([{...e,prescriptionJson:{sets:3,[metric]:target}}]);
 assert.equal(legacy.length,3);
}

const distanceExercise={sessionExerciseId:'distance-instance',name:'Distance',prescriptionJson:{sets:3,execution_target_distance_meters:20,distance_semantics:'per_side',rest_between_sides_seconds:5,rest_between_sets_seconds:30}};
const distanceUnits=api.skillExecutionUnits([distanceExercise]);
assert.equal(distanceUnits.length,6);assert.deepEqual(distanceUnits.map(u=>u.side),['left','right','left','right','left','right']);
assert.deepEqual(distanceUnits.map(u=>u.distance),[20,20,20,20,20,20]);
assert.deepEqual(distanceUnits.map(u=>u.restSeconds),[5,30,5,30,5,30]);
const distancePartial={[distanceUnits[0].key]:{distance_meters:18}};
const partialDistance=api.skillExecutionUpdates([distanceExercise],distanceUnits,distancePartial,false)['distance-instance'];
assert.equal(partialDistance.status,'adapted');assert.equal(partialDistance.distanceMeters,18);
assert.equal(partialDistance.performanceActualJson.skill_sets[0].side,'left');
const distanceWorkout={sessionId:'distance-session',meta:{source:'w11_composer'},exercises:[distanceExercise],skillRuntime:{index:1,results:distancePartial,restUntil:4000}};
const distanceSnapshot=JSON.parse(JSON.stringify(p.composerPlayerSnapshot(distanceWorkout,1000)));
const distanceRestored=p.hydrateComposerPlayerProgress(distanceWorkout,{revision:1,progress:distanceSnapshot},2000);
assert.deepEqual(distanceRestored.skillRuntime,distanceWorkout.skillRuntime);
assert.equal(distanceUnits[distanceRestored.skillRuntime.index].side,'right');
const actualDistances=Object.fromEntries(distanceUnits.map((u,i)=>[u.key,{distance_meters:20+i}]));
const completeDistance=api.skillExecutionUpdates([distanceExercise],distanceUnits,actualDistances,true)['distance-instance'];
assert.equal(completeDistance.distanceMeters,135);assert.equal(completeDistance.status,'completed');
assert.equal(completeDistance.performanceActualJson.skill_sets.length,6);
for(const scope of ['total',undefined]){
 const legacyDistance={...distanceExercise,prescriptionJson:{...distanceExercise.prescriptionJson,distance_semantics:scope}};
 const legacyUnits=api.skillExecutionUnits([legacyDistance]);
 assert.equal(legacyUnits.length,3);assert.deepEqual(legacyUnits.map(u=>u.key),['distance-instance:1:both','distance-instance:2:both','distance-instance:3:both']);
 assert.ok(legacyUnits.every(u=>u.side===null));
}
for(const sets of [1,2,3,4]){
 const alternate={sessionExerciseId:'lsit',name:'L-Sit',prescriptionJson:{sets,execution_target_duration_seconds:20,duration_semantics:'total',execution_side_mode:'alternate_sets',rest_seconds:30}};
 const plan=api.skillExecutionUnits([alternate]);
 assert.equal(plan.length,sets);assert.deepEqual(plan.map(u=>u.side),Array.from({length:sets},(_,i)=>i%2?'right':'left'));
 assert.deepEqual(plan.map(u=>u.key),Array.from({length:sets},(_,i)=>'lsit:'+(i+1)+':both'));
 const result=api.skillExecutionUpdates([alternate],plan,Object.fromEntries(plan.map(u=>[u.key,{duration_seconds:20}])),true)['lsit'];
 assert.equal(result.durationSeconds,sets*20);assert.equal(result.performanceActualJson.skill_sets.length,sets);
}
console.log('PASS #48 P3 distance per side, partial/resume, total/legacy, odd/even alternate sets, physical actual totals');


// #48: real overview route flushes progress before mutation, and the sequential
// strength Player cannot switch to the ordinary draft Player after a swap.
const overviewSwapSource=fs.readFileSync('src/components/workout/SessionOverviewSheet.js','utf8');
const overviewSwap=overviewSwapSource.slice(overviewSwapSource.indexOf('async function applySwap(choice)'),overviewSwapSource.indexOf('const selectedAvailability'));
assert.ok(overviewSwap.includes('recordedInstances.has(swapExercise.sessionExerciseId)'));
assert.ok(overviewSwap.indexOf('await checkpointComposerPlayerProgress(workout)')>=0 && overviewSwap.indexOf('await checkpointComposerPlayerProgress(workout)')<overviewSwap.indexOf('await swapWorkoutExercise('));
assert.ok(overviewSwap.includes('confirmComposerProgressRebase: true'));
const envStrengthSource=fs.readFileSync('app/workout/environment-session-core.js','utf8');
assert.match(envStrengthSource, /structuredStrength && supportsPlayerCheckpoint\(workout\) && usesSequentialStrengthExecution\(currentExercises, workout.strengthRuntime, setDrafts, workout.setRestRuntime\)/);
const ordinary={prescriptionJson:{sets:2,reps_min:5,reps_semantics:'total'}};
const alternating={sessionExerciseId:'alternating',prescriptionJson:{sets:2,reps_min:8,reps_semantics:'per_side',execution_side_mode:'alternating'}};
const choose=(w)=>api.usesSequentialStrengthExecution(w.exercises,w.strengthRuntime,w.strengthDrafts,w.setRestRuntime);
const comparable = (source) => ({sessionId:'fixture',meta:{source},exercises:[alternating]});
const generated=comparable('automatic');
const planned=comparable('w11_composer');
assert.equal(choose(generated),true);
assert.equal(choose(planned),true);
const outcome = (w) => {
 const units=api.skillExecutionUnits(w.exercises);
 const results={[units[0].key]:{reps:units[0].reps}};
 return {units,actual:api.skillExecutionUpdates(w.exercises,units,results,false,'strength')};
};
assert.deepEqual(outcome(generated),outcome(planned));
assert.equal(choose({...generated,exercises:[ordinary]}),false);
assert.equal(choose({...planned,exercises:[ordinary],strengthRuntime:{index:1}}),true);
assert.equal(choose({...generated,strengthDrafts:{a:{sets:[{done:true}]}}}),false);
assert.equal(choose({...planned,setRestRuntime:{until:1200}}),false);
const focusedRoute = fs.readFileSync('app/workout/session-focused-core.js', 'utf8');
const swapOverlay = fs.readFileSync('src/components/workout/EnvironmentSwapOverlay.js', 'utf8');
assert.match(focusedRoute, /<EnvironmentSwapOverlay variant="inline" targetExercise=\{activeExercise\} allowSkipBlock=\{false\}/);
assert.doesNotMatch(focusedRoute, /function (applySwap|openSwap)|await (adaptSessionExercise|swapWorkoutExercise|reloadWorkoutSession)/);
assert.match(swapOverlay, /useEffect\(\(\) => \{\s*refreshAvailability\(\)/);
const sharedMutation = swapOverlay.slice(swapOverlay.indexOf('async function applySwap'), swapOverlay.indexOf('async function skipCurrentBlock'));
const sharedCheckpoint = sharedMutation.indexOf('await checkpointComposerPlayerProgress(workout)');
assert.ok(sharedCheckpoint >= 0);
assert.ok(sharedCheckpoint < sharedMutation.indexOf('await swapWorkoutExercise'));
assert.match(sharedMutation, /expectedExerciseId: choice.exerciseId/);
assert.match(sharedMutation, /await reloadWorkoutSession\(\{\s*confirmComposerProgressRebase: true/);
assert.match(envStrengthSource, /savedActiveExerciseId=\{workout.playerCursor\?\.blockId === currentKey/);
for (const source of [focusedRoute, swapOverlay]) require('@babel/parser').parse(source,{sourceType:'module',plugins:['jsx']});
for(const source of [overviewSwapSource,envStrengthSource]) require('@babel/parser').parse(source,{sourceType:'module',plugins:['jsx']});
console.log('PASS #48 stable sequential strength route and overview swap checkpoint/reload integration');

 
// #48: the actual overview handler must expose the same safe Undo as the
// inline/floating Player. Exercise mutations are mocked, not the handler.
async function verifyOverviewSwapUndo(overviewSource) {
  assert.match(overviewSource, /<WorkoutSwapSheet[\s\S]*onSelect=\{applySwap\}/);
  const handler=overviewSource.slice(overviewSource.indexOf('async function applySwap(choice)'),overviewSource.indexOf('  const selectedAvailability'));
  const invoke=async ({undo=true,protectedTarget=false,busy=false,failCheckpoint=false,failMutation=false,manual=false,concurrent=false,excludedExerciseIds}={})=>{
    const calls=[],workout={sessionId:'s',preparationSnapshot:{x:1}},swapExercise={sessionExerciseId:'a',exerciseId:'EX1'};
    const choice={undo,direction:undo?'equivalent':'easier',exerciseId:undo?'EX0':'EX2',...(excludedExerciseIds?{excludedExerciseIds}:{})};
    const run=new Function('workout','swapExercise','swapBusy','mutation','recordedInstances','blocks','code','setSwapError','setSwapBusy','checkpointComposerPlayerProgress','swapWorkoutExercise','syncEnvironmentBuilderSwapRuntime','reloadWorkoutSession','hydrateEnvironmentSessionExerciseIds','setGeneratedWorkoutPreservingProgress','setSwapExercise','refreshAvailability',handler+'\nreturn applySwap;')(
      workout,swapExercise,busy,{current:false},new Set(protectedTarget?['a']:[]),
      [{exercises:[swapExercise],source:manual?{manual_selection:true}:{}}],manual?'GYM':'HOME',
      x=>calls.push(['error',x]),x=>calls.push(['busy',x]),
      async w=>{calls.push(['checkpoint',w.sessionId]);if(failCheckpoint)throw Error('checkpoint conflict');},
      async x=>{
        calls.push(['mutation',x]);
        if(failMutation)throw Object.assign(Error('no longer available'),{code:'SWAP_CANDIDATE_CHANGED'});
        return {substitute:{id:choice.exerciseId}};
      },
      async x=>calls.push(['builder',x]),
      async x=>{calls.push(['reload',x]);return {sessionId:'s'};},
      async x=>{calls.push(['hydrate',x]);return x;},
      x=>calls.push(['preserve',x]),x=>calls.push(['close',x]),async x=>calls.push(['refresh',x]));
    await (concurrent ? Promise.all([run(choice),run(choice)]) : run(choice));
    return {calls,choice};
  };
  const successful=['checkpoint','mutation','reload','preserve','close'];
  const cases=[
    ['undo',{},successful],
    ['swap',{undo:false},successful],
    ['swap with exclusions',{undo:false,excludedExerciseIds:['EX3','EX4']},successful],
    ['double tap',{undo:false,concurrent:true},successful],
    ['protected',{protectedTarget:true},[]],
    ['busy',{busy:true},[]],
    ['checkpoint conflict',{failCheckpoint:true},['checkpoint']],
    ['candidate changed',{failMutation:true},['checkpoint','mutation','refresh']],
    ['gym undo',{manual:true},['checkpoint','mutation','builder','reload','hydrate','preserve','close']],
  ];
  for (const [label,args,expected] of cases) {
    const {calls,choice}=await invoke(args);
    assert.deepEqual(calls.filter(x=>!['error','busy'].includes(x[0])).map(x=>x[0]),expected,label);
    const reload=calls.find(x=>x[0]==='reload');
    if(reload)assert.equal(reload[1].confirmComposerProgressRebase,true,label);
    const picked=calls.find(x=>x[0]==='mutation')?.[1];
    if(picked)assert.deepEqual(picked,{
      sessionId:'s',sessionExerciseId:'a',currentExerciseId:'EX1',expectedExerciseId:choice.exerciseId,
      direction:choice.direction,undo:choice.undo,excludedExerciseIds:choice.excludedExerciseIds,
    });
    if(args.failCheckpoint||args.failMutation||args.protectedTarget)
      assert.ok(calls.some(x=>x[0]==='error'&&x[1]),label+' must explain refusal');
  }
  console.log('PASS #48 overview selected Swap and Undo: exact identity, double tap, refresh, rebase and protection');
}
verifyOverviewSwapUndo(overviewSwapSource).catch(e=>{console.error(e);process.exitCode=1;});

 
// #48: an explicit full unit replaces its transient side/hold controls.
// Preserve unconfirmed controls, the confirmed occurrence and exact totals.
{
  const {buildWodProtocolCompletion}=load('src/services/wodProtocolOutcome.js','buildWodProtocolCompletion');
  const numberOr=(value,fallback=0)=>Number.isFinite(Number(value))?Number(value):fallback;
  const handlers=playerSource.slice(playerSource.indexOf('  function recordConfirmedUnit('),
    playerSource.indexOf('  if (!mechanic) {',playerSource.indexOf('  function completeSet()')));
  const stations=['a','b','c'].map((id,i)=>({sessionExerciseId:id,id:'EX'+i,exerciseId:'EX'+i,blockKey:'wod',
    prescriptionJson:{execution_target_reps:8,reps_semantics:'total'}}));
  const preparation={sessionExerciseId:'warm',id:'EX429',blockKey:'warmup',
    prescriptionJson:{preparation_execution_version:'preparation-execution-v1'}};
  const cases=[
    ['SETS_REPS','completeSet',{sets:3},'a'],
    ['CIRCUIT','completeRound',{rounds:3,rest_between_rounds_seconds:15},'a'],
    ['AMRAP','completeRound',{duration_minutes:15},'a'],
    ['FOR_TIME','completeRound',{rounds:3,cap_seconds:180},'a'],
    ['LADDER','completeStep',{rungs:4},'a'],
    ['COUPLET','completeStep',{rungs:4},'a'],
    ['PYRAMID','completeStep',{multipliers:[1,2,1],cycles:2},'a'],
    ['CHIPPER','completeItem',{},'c'],
    ['REP_TARGET','completeItem',{total_rep_target:24},'c'],
  ];
  for (const [mechanic,handler,params,target] of cases) {
    const original={version:'play-013-wod-player-v3',occurrenceVersion:'wod-occurrences-v1',
      mechanic,started:true,paused:true,finished:false,elapsedSeconds:30,currentItemIndex:0,
      manualStep:1,completedRounds:0,parameters:params,restRemaining:0,roundSplits:[],
      executionEvents:[{event_type:'WOD_STARTED',idempotency_key:'start',payload:{}}],
      holdTimers:{context:'old',entries:{'a:both':{seconds:8,offset:8,startAt:null,completedAt:8}}},
      sideConfirmations:{context:'old',entries:{a:{left:true}}}};
    const next=JSON.parse(JSON.stringify(original));
    const set=k=>v=>{next[k]=typeof v==='function'?v(next[k]):v;};
    const funcs=new Function('appendRuntimeEvent','wodOccurrenceConfirmation','setEvents','setHoldTimers',
      'setSideConfirmations','elapsed','restRemaining','finished','completedRounds','setCompletedRounds',
      'setRoundSplits','activeExercises','params','mechanic','numberOr','finish','setRestRemaining',
      'manualStep','setManualStep','currentItemIndex','setCurrentItemIndex','exercises',
      handlers+'\nreturn {completeRound,completeStep,completeItem,completeSet,recordConfirmedUnit};')(
      appendWodEvent,p.wodOccurrenceConfirmation,set('executionEvents'),set('holdTimers'),set('sideConfirmations'),
      30,0,false,0,set('completedRounds'),set('roundSplits'),stations,params,mechanic,numberOr,
      ()=>{throw Error('unexpected final unit');},set('restRemaining'),1,set('manualStep'),0,set('currentItemIndex'),stations);
    funcs[handler](4);
    funcs[handler](4);
    assert.equal(next.holdTimers,null,mechanic);
    assert.equal(next.sideConfirmations,null,mechanic);
    assert.equal(next.executionEvents.filter(x=>x.payload?.occurrence).length,1,mechanic);
    const workout={sessionId:'fixture',sessionStarted:true,meta:{source:'automatic'},exercises:[preparation,...stations],
      composerPlayerProgress:{loaded:true,contractKey:'fixture'},wodRuntime:next};
    const resumed=p.hydrateComposerPlayerProgress(workout,{revision:1,contract_key:'fixture',
      progress:p.composerPlayerSnapshot(workout,1)},2);
    assert.equal(resumed.wodRuntime.holdTimers,null,mechanic);
    assert.equal(resumed.wodRuntime.sideConfirmations,null,mechanic);
    assert.equal(p.composerCanSwapFutureWodStation(resumed,target),true,mechanic);
    if(['SETS_REPS','CIRCUIT'].includes(mechanic)) {
      const stale={...resumed,wodRuntime:{...resumed.wodRuntime,holdTimers:original.holdTimers,sideConfirmations:original.sideConfirmations}};
      assert.equal(p.composerCanSwapFutureWodStation(stale,target),false,mechanic+' stale guard');
    }
    const result=buildWodProtocolCompletion({workout:{wodRuntime:{...next,finished:true,finishReason:'manual_stop'}},exercises:stations});
    assert.ok(result.outcome.exercise_actuals?.some(x=>x.exercise_id==='EX0'&&x.session_total_reps===8),mechanic);
    assert.ok(!result.outcome.exercise_actuals.some(x=>x.wod_partial_sides),mechanic);
    next.holdTimers=original.holdTimers;
    next.sideConfirmations=original.sideConfirmations;
    funcs.recordConfirmedUnit('ROUND_COMPLETED',{},null);
    assert.deepEqual(next.holdTimers,original.holdTimers,mechanic+' no identity proof');
    assert.deepEqual(next.sideConfirmations,original.sideConfirmations,mechanic+' no identity proof');
  }
  console.log('PASS #48 transient WOD controls retire only after explicit unit confirmation (9 mechanics)');
}
