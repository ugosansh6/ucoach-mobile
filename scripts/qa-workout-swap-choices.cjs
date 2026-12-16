const assert = require('node:assert/strict');
const fs = require('node:fs');
const { parse } = require('@babel/parser');

const source = fs.readFileSync('src/utils/workoutSwapChoices.js', 'utf8');
const { workoutSwapChoices, workoutSwapUndo, workoutSwapTiming } = new Function(
  source.replaceAll('export function ', 'function ') + '\nreturn { workoutSwapChoices, workoutSwapUndo, workoutSwapTiming };'
)();
const option = (id, available = true) => ({ available, candidate_exercise_id: id });
const item = directions => ({ exercise_id: 'EX1', directions });
assert.deepEqual(workoutSwapChoices(item({ harder: option('EX4'), easier: option('EX3'), equivalent: option('EX2') }), 'EX1'), [
  { direction: 'equivalent', exerciseId: 'EX2', undo: false },
  { direction: 'easier', exerciseId: 'EX3', undo: false },
  { direction: 'harder', exerciseId: 'EX4', undo: false },
]);
assert.deepEqual(workoutSwapChoices(item({ harder: option('EX2'), easier: option('EX2'), equivalent: option('EX2') }), 'EX1'), [
  { direction: 'equivalent', exerciseId: 'EX2', undo: false },
]);
assert.deepEqual(workoutSwapChoices(item({ harder: option('EX2', false), easier: option(null), equivalent: option('EX1') }), 'EX1'), []);
assert.deepEqual(workoutSwapChoices(item({ equivalent: option('EX2') }), 'EX-old'), []);
assert.deepEqual(workoutSwapChoices(null, 'EX1'), []);
assert.equal(workoutSwapUndo({ ...item({}),can_undo: false, undo_exercise_id: 'EX0' }, 'EX1'), null);
assert.equal(workoutSwapUndo({ ...item({}),can_undo: true, undo_exercise_id: 'EX0' }, 'EX-old'), null);
assert.deepEqual(workoutSwapUndo({ ...item({}),can_undo: true, undo_exercise_id: 'EX0' }, 'EX1'),
  { direction: 'equivalent', exerciseId: 'EX0', undo: true });
assert.deepEqual(['CIRCUIT', 'LADDER', 'EMOM'].map(m => workoutSwapTiming(true, m)), ['round', 'step', 'visit']);
assert.equal(workoutSwapTiming(false, 'CIRCUIT'), null);

// Progressive alternatives: preserve recommended candidates, deduplicate results and keep
// the exact direction-specific exclusions even when a duplicate is hidden in the list.
const browse = new Function(source.replaceAll('export function ', 'function ') +
  '\nreturn { workoutSwapBrowseChoices, workoutSwapBrowseDirections, workoutSwapBrowsePrefix };')();
const initial = item({equivalent:option('EX2'),easier:option('EX3'),harder:option(null,false)});
const recommended=workoutSwapChoices(initial,'EX1');
const extra=[
 {direction:'equivalent',exerciseId:'EX4',undo:false,excludedExerciseIds:['EX1','EX2']},
 {direction:'easier',exerciseId:'EX4',undo:false,excludedExerciseIds:['EX1','EX3']},
 {direction:'easier',exerciseId:'EX5',undo:false,excludedExerciseIds:['EX1','EX3','EX4']},
 {direction:'equivalent',exerciseId:'EX3',undo:false,excludedExerciseIds:['EX1','EX2','EX4']},
];
assert.deepEqual(browse.workoutSwapBrowseChoices(recommended,extra).map(x=>x.exerciseId),['EX4','EX5']);
assert.deepEqual(browse.workoutSwapBrowseChoices(recommended,extra,'easier').map(x=>x.exerciseId),['EX5']);
assert.deepEqual(browse.workoutSwapBrowseDirections(initial,'EX1'),['equivalent','easier']);
assert.deepEqual(browse.workoutSwapBrowseDirections(initial,'EX1',['equivalent']),['easier']);
assert.deepEqual(browse.workoutSwapBrowseDirections(initial,'EX1',[],'harder'),[]);
assert.deepEqual(browse.workoutSwapBrowseDirections(initial,'wrong'),[]);
assert.deepEqual(browse.workoutSwapBrowsePrefix(initial,'equivalent',extra),['EX2','EX1','EX4','EX3']);
assert.deepEqual(browse.workoutSwapBrowsePrefix(initial,'easier',extra),['EX3','EX1','EX4','EX5']);
const sheet=fs.readFileSync('src/components/workout/WorkoutSwapSheet.js','utf8');
assert.match(sheet,/onPress=\{\(\) => openDetail\(choice.exerciseId, choice\)\}/);
assert.match(sheet,/onPress=\{\(\) => select\(choice\)\}/);
assert.match(sheet,/<ExerciseDetail embedded/);
assert.match(sheet,/request.current !== token \|\| !sameContext\(snapshot\)/);
assert.match(sheet,/detailRequest.current === token && sameContext\(snapshot\)/);
parse(sheet,{sourceType:'module',plugins:['jsx']});
const themeSource=fs.readFileSync('src/constants/uxTheme.js','utf8');
const themes=new Function(themeSource.replace(/export /g,'')+';return ugerodThemes;')();
const stylesFor=new Function('StyleSheet',sheet.slice(sheet.indexOf('function createStyles(colors, isDark)'))+';return createStyles;')({create:s=>s,hairlineWidth:1,absoluteFillObject:{}});
for(const [mode,theme] of Object.entries(themes)){
 const styles=stylesFor(theme.colors,mode==='dark');
 for(const key of ['current','option','sheet','filter','filterSelected']){
  assert.equal(styles[key].borderWidth,undefined);
  assert.equal(styles[key].borderRadius,undefined);
 }
 for(const key of ['current','option']){
  assert.equal(styles[key].backgroundColor,undefined);
  assert.equal(styles[key].borderBottomWidth,1);
 }
 assert.equal(styles.select.borderTopWidth,undefined);
 assert.ok(styles.select.minHeight>=44);
 assert.ok(styles.filter.minHeight>=44);
 assert.equal(styles.filterSelected.borderBottomColor,theme.colors.secondaryAccent);
 assert.equal(styles.selectText.color,mode==='dark'?theme.colors.secondaryAccent:theme.colors.text);
 assert.equal(styles.detailRow.minHeight,64);
}
assert.match(sheet,/accessibilityState=\{\{ selected: activeBrowse.filter === filter \}\}/);
assert.match(sheet,/onPress=\{loadMore\}/);
assert.match(sheet,/undo \? renderOption\(undo\) : null/);
console.log('PASS shared flat replacement styles in both themes; controls and selection retained');
const detail=fs.readFileSync('src/components/exercises/ExerciseDetail.js','utf8');
assert.match(detail,/return embedded \? \(visible \? content : null\)/);
parse(detail,{sourceType:'module',plugins:['jsx']});

for (const path of ['src/components/workout/SessionOverviewSheet.js', 'src/components/workout/EnvironmentSwapOverlay.js', 'app/workout/session-arena-core.js']) {
  const component = fs.readFileSync(path, 'utf8');
  assert.match(component, /<WorkoutSwapSheet[\s\S]*onSelect=\{applySwap\}/);
  assert.match(component, /expectedExerciseId: choice.exerciseId/);
  assert.match(component, /excludedExerciseIds: choice.excludedExerciseIds/);
  parse(component, { sourceType: 'module', plugins: ['jsx'] });
}
parse(fs.readFileSync('src/components/workout/WorkoutSwapSheet.js', 'utf8'), { sourceType: 'module', plugins: ['jsx'] });

const service = fs.readFileSync('src/services/workoutService.js', 'utf8');
const action = service.slice(service.indexOf('export async function swapWorkoutExercise('), service.indexOf('export async function getWorkoutFormatOptions('));
const loadAction = new Function('supabase', action.replace('export ', '') + '\nreturn swapWorkoutExercise;');
const selection = { sessionId: 's', sessionExerciseId: 'a', currentExerciseId: 'EX1', expectedExerciseId: 'EX2', direction: 'easier' };

async function verifyRequests() {
  const calls = [];
  const stub = result => loadAction({ functions: { invoke: async (name, args) => { calls.push({ name, ...args }); return result; } } });
  await stub({ data: { new_exercise_id: 'EX2', substitute: { id: 'EX2' } } })(selection);
  assert.equal(calls[0].name, 'generate-workout');
  assert.deepEqual(calls[0].body, {
    session_id: 's', session_exercise_id: 'a', current_exercise_id: 'EX1', expected_exercise_id: 'EX2',
    direction: 'easier', adaptation_reason: 'too_hard', undo: false, excluded_exercise_ids: [],
  });
  await assert.rejects(stub({ error: { context: { json: async () => ({ code: 'SWAP_CANDIDATE_CHANGED', error: 'Changed' }) } } })(selection),
    { code: 'SWAP_CANDIDATE_CHANGED' });
  assert.equal(calls.length, 2);
  await assert.rejects(stub({ data: { new_exercise_id: 'EX3', substitute: { id: 'EX3' } } })(selection), /ne correspond pas/);
  assert.equal(calls.length, 3);
  console.log('PASS selected Swap IDs, ordering, one/no choice, duplicates, Undo, delay, conflict, and shared UI');
}

async function verifyProgressiveRequests() {
  const start=service.indexOf('export async function getNextWorkoutSwapAlternative(');
  const end=service.indexOf('export async function swapWorkoutExercise(',start);
  const load=new Function('supabase',service.slice(start,end).replace('export async','async')+'\nreturn getNextWorkoutSwapAlternative;');
  const args={sessionExerciseId:'station',currentExerciseId:'EX1',direction:'equivalent',excludedExerciseIds:['EX2']};
  const data={status:'AVAILABLE',exercise_id:'EX1',session_exercise_id:'station',direction:'equivalent',candidate_exercise_id:'EX4',excluded_exercise_ids:['EX1','EX2']};
  const calls=[];
  const stub=value=>load({rpc:async(name,params)=>{calls.push({name,params});return {data:value};}});
  const choice=await stub(data)(args);
  assert.deepEqual(choice,{direction:'equivalent',exerciseId:'EX4',undo:false,excludedExerciseIds:['EX1','EX2']});
  assert.deepEqual(calls[0],{name:'next_workout_swap_alternative_v1',params:{p_session_exercise_id:'station',p_current_exercise_id:'EX1',p_direction:'equivalent',p_excluded_exercise_ids:['EX2']}});
  assert.equal(await stub({status:'NO_SAFE_SWAP'})(args),null);
  for(const stale of [{...data,candidate_exercise_id:'EX2'},{...data,excluded_exercise_ids:[]},{...data,exercise_id:'EX9'},{...data,direction:'harder'},{...data,session_exercise_id:'old'},{status:'SWAP_CANDIDATE_CHANGED'}]) {
    await assert.rejects(stub(stale)(args),{code:'SWAP_CANDIDATE_CHANGED'});
  }
  let sent;
  const apply=loadAction({functions:{invoke:async(name,request)=>{sent=request.body;return {data:{new_exercise_id:'EX4',substitute:{id:'EX4'}}};}}});
  await apply({...selection,expectedExerciseId:choice.exerciseId,direction:choice.direction,excludedExerciseIds:choice.excludedExerciseIds});
  assert.deepEqual(sent.excluded_exercise_ids,['EX1','EX2']);
  assert.equal(sent.expected_exercise_id,'EX4');
  console.log('PASS progressive alternatives, deduplication, directional search, stale responses, exact exclusions, and shared details');
}
Promise.all([verifyRequests(),verifyProgressiveRequests()]).catch(error => { console.error(error); process.exitCode = 1; });

// Render a real Swap sheet fixture in both themes. Fiche and choice stay distinct.
const {transformSync}=require('esbuild');
const jsx=(type,props)=>({type,props});
const catalogRows=new Map([['EX1',{id:'EX1',name:'Current'}],['EX2',{id:'EX2',name:'Candidate'}]]);
let activeTheme,dark,detailCalls=0;
const util=new Function(source.replaceAll('export function ','function ')+';return {workoutSwapChoices,workoutSwapUndo,workoutSwapBrowseChoices,workoutSwapBrowseDirections,workoutSwapBrowsePrefix};')();
const mocks={
 react:{useEffect(){},useMemo:fn=>fn(),useRef:v=>({current:v}),useState:v=>[v?.rows instanceof Map?{key:'EX1|EX2',rows:catalogRows}:v,()=>{}]},
 'react/jsx-runtime':{jsx,jsxs:jsx},'react-native':{ActivityIndicator:'ActivityIndicator',Image:'Image',Modal:'Modal',Pressable:'Pressable',SafeAreaView:'SafeAreaView',ScrollView:'ScrollView',StyleSheet:{create:s=>s,hairlineWidth:1,absoluteFillObject:{}},Text:'Text',View:'View'},
 '@expo/vector-icons':{Ionicons:'Ionicons'},
 '../../contexts/ExerciseNameContext':{useExerciseNamePreference:()=>({mode:'bilingual'})},'../../contexts/UgerodThemeContext':{useUgerodTheme:()=>({colors:activeTheme,isDark:dark})},
 '../../services/workoutService':{},'../../services/exerciseService':{getExerciseById:async()=>{detailCalls++;return null}},
 '../../utils/exerciseCatalogue':{exerciseImageUri:()=>null},'../../utils/exerciseNames':{exerciseNameEntry:()=>true},
 '../../utils/composerFreeSelection':{},'../../utils/composerPresentation':{},'../../utils/workoutSwapChoices':util,
 '../exercises/ExerciseName':'ExerciseName','../exercises/ExerciseDetail':'ExerciseDetail',
};
const mod={exports:{}};
new Function('require','module','exports',transformSync(sheet,{loader:'jsx',format:'cjs',jsx:'automatic'}).code)(name=>{assert.ok(Object.hasOwn(mocks,name),name);return mocks[name]},mod,mod.exports);
function elements(n){if(Array.isArray(n))return n.flatMap(elements);if(!n||typeof n!=='object'||!n.props)return [];return [n,...elements(n.props.children)]}
for(const mode of ['light','dark']){
 activeTheme=themes[mode].colors;dark=mode==='dark';detailCalls=0;const applied=[];
 const fixture={visible:true,exercise:{exerciseId:'EX1',sessionExerciseId:'station',prescription:'3 × 6 reps'},availability:item({harder:option('EX2')}),onSelect:x=>applied.push(x),onClose(){}};
 const all=elements(mod.exports.default(fixture));
 const choose=all.find(n=>n.type==='Pressable'&&elements(n).some(t=>t.type==='Text'&&t.props.children==='Choisir cet exercice'));
 assert.ok(choose);assert.ok(!choose.props.disabled);
 const detail=all.find(n=>n.type==='Pressable'&&n.props.accessibilityLabel==='Voir la fiche Candidate');
 assert.ok(detail);detail.props.onPress();assert.equal(detailCalls,1);assert.equal(applied.length,0);
 choose.props.onPress();assert.deepEqual(applied,[{direction:'harder',exerciseId:'EX2',undo:false}]);
 const protectedSheet=elements(mod.exports.default({...fixture,protectedTarget:true}));
 assert.ok(!protectedSheet.some(n=>n.type==='Text'&&n.props.children==='Choisir cet exercice'));
 console.log('PASS real Swap JSX: '+mode+', explicit selection, distinct detail, protected target');
}
