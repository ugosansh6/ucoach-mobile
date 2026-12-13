const fs=require('node:fs'),assert=require('node:assert/strict'),parser=require('@babel/parser');
const read=p=>fs.readFileSync(p,'utf8');
const paths=['src/components/dashboard/DashboardCoachV6Screen.js','app/(tabs)/_layout.js','app/(tabs)/planning.js','app/(tabs)/programmes.js','app/programs.js','app/routines.js','src/components/navigation/TrainingNavigation.js'];
for(const p of paths)parser.parse(read(p),{sourceType:'module',plugins:['jsx']});
const d=read(paths[0]),tabs=read(paths[1]),planning=read(paths[2]),nav=read(paths[6]);
assert.match(d,/coachQuote/);assert.match(d,/quotation/);assert.doesNotMatch(d,/ContextualSlot|LE MOT DU COACH/);
assert.match(d,/<ScrollView horizontal showsHorizontalScrollIndicator=\{false\} contentContainerStyle=\{styles.todayCarousel\}/);
assert.match(d,/todayRows.map\(item=><TodayCard/);assert.match(d,/routineRows.map\(item=><TodayCard/);
assert.match(d,/activeSessionId!==item.sessionId/);assert.match(d,/pathname:'\/routines',params:\{routineId:item.id\}/);
assert.match(d,/trainingSection:'routines'/);assert.match(d,/trainingSection:'programmes'/);assert.match(d,/section:'models'/);
const cardGradient=new Function(d.slice(d.indexOf('function trainingCardGradient('),d.indexOf('function TrainingCardGradient('))+';return trainingCardGradient;')();
assert.deepEqual(cardGradient(true,true),{colors:['rgba(8,13,10,0.12)','rgba(8,13,10,0.62)','rgba(8,13,10,0.95)']});
assert.deepEqual(cardGradient(true,false),{colors:['rgba(8,13,10,0.16)','rgba(8,13,10,0.80)','rgba(8,13,10,0.98)']});
for(const wide of [true,false]){
 const light=cardGradient(false,wide);
 assert.deepEqual(light.locations,wide?[0,0.36,0.65,1]:[0,0.46,0.74,1]);
 assert.equal(light.colors.length,light.locations.length);
 assert.equal(light.colors[0],'rgba(244,242,237,0)');
 assert.equal(light.colors[1],'rgba(244,242,237,0)');
 assert.equal(light.colors[2],'rgba(244,242,237,0.86)');
}
assert.equal((d.match(/<TrainingCardGradient isDark=\{isDark\}(?: wide)?\/>/g)||[]).length,3);
assert.match(tabs,/name="planning"[\s\S]*?title: 'Entraînement'/);assert.match(tabs,/name="programmes" options=\{\{ href: null \}\}/);
assert.match(planning,/<ProgramsScreen trainingHeader=\{header\}/);assert.match(planning,/<RoutinesScreen trainingHeader=\{header\}/);assert.match(planning,/<WeekPlanningScreen trainingHeader=\{header\}/);
assert.match(planning,/const data=await getDashboardSnapshot\(\)/);assert.match(planning,/reloadWorkoutSession\(\{sessionId\}\)/);
assert.match(nav,/tabBarStyle:\{display:'none'\}/);assert.match(nav,/tabBarStyle:rootTabBarStyle\(isDark\)/);
assert.match(d,/heroShell: \{[\s\S]*?minHeight: 448/);assert.match(d,/<DashboardHistoryCalendarCoach/);
console.log('PASS Dashboard V4: existing Today authority, shared navigation, four root tabs, real destinations and both themes (static)');
