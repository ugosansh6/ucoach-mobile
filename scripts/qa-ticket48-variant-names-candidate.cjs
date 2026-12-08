// #48 published variant nomenclature: explicit names/aliases, parent names unchanged.
const assert=require('node:assert/strict'),fs=require('node:fs');
const catalogue=require('../src/constants/exerciseNamesV6.json');
const candidates={
  "EX586": {
    "fr": "Curl biceps alterné",
    "en": "Alternating Dumbbell Biceps Curl",
    "priority": "fr",
    "aliases": [
      "Curl biceps alterné haltères",
      "Curl haltères alterné",
      "Alternating DB Biceps Curl"
    ]
  },
  "EX587": {
    "fr": "Curl marteau alterné",
    "en": "Alternating Dumbbell Hammer Curl",
    "priority": "fr",
    "aliases": [
      "Curl marteau alterné haltères",
      "Alternating Hammer Curl"
    ]
  },
  "EX588": {
    "fr": "Relevés de jambes en position assise alternés",
    "en": "Alternating Seated Compression Lift",
    "priority": "fr",
    "aliases": [
      "Compression assise alternée",
      "Relevé de jambe assis alterné"
    ]
  },
  "EX589": {
    "fr": "Relevés de jambes en position assise simultanés",
    "en": "Bilateral Seated Compression Lift",
    "priority": "fr",
    "aliases": [
      "Compression assise deux jambes",
      "Compression assise bilatérale",
      "Relevé des deux jambes assis"
    ]
  }
};
const source=fs.readFileSync('src/utils/exerciseNames.js','utf8').replace(/^import .*$/gm,'').replace(/export /g,'');
const build=c=>new Function('catalogue','qualification',source+';return {resolveExerciseNames,matchingExerciseNameIds};')(c,{});
const legacy=Object.fromEntries(Object.entries(catalogue).filter(([id])=>!candidates[id]));
const old=build(legacy),next=build(catalogue);
let checks=0;
for(const [id,e] of Object.entries(candidates)){
 assert.deepEqual(catalogue[id],e);
 for(const q of [e.fr,e.en,...e.aliases]){
  assert.ok(next.matchingExerciseNameIds(q).includes(id),q);
  checks++;
 }
 for(const mode of ['fr','en','bilingual']){
  assert.equal(next.resolveExerciseNames(id,mode).primary,e[mode==='en'?'en':'fr']);
  checks++;
 }
}
for(const id of Object.keys(legacy))for(const mode of ['fr','en','bilingual'])assert.deepEqual(old.resolveExerciseNames(id,mode),next.resolveExerciseNames(id,mode));
console.log('PASS published variant names and aliases: '+checks+' checks, '+Object.keys(legacy).length*3+' historical labels unchanged');
