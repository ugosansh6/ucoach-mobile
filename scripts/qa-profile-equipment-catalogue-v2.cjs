#!/usr/bin/env node
// Dependency-free contract tests against actual legacy category functions.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const root = path.join(__dirname, '..');
const read = file => fs.readFileSync(path.join(root, file), 'utf8');
const legacy = new Function(read('src/constants/equipmentUxCategories.js').replace(/export function /g, 'function ') + '\nreturn {getEquipmentUxSections,getEquipmentUxMeta,getEquipmentUxDisplayName};')();
const source = read('src/utils/profileEquipmentCatalogueV2.js').replace(/^import[^\n]*\n/m, '').replace(/export (const|function) /g, '$1 ');
const api = new Function('getEquipmentUxSections','getEquipmentUxMeta','getEquipmentUxDisplayName', source + '\nreturn {buildProfileEquipmentView,PROFILE_EQUIPMENT_ENVIRONMENTS,groupProfileEquipmentItems};')(legacy.getEquipmentUxSections, legacy.getEquipmentUxMeta, legacy.getEquipmentUxDisplayName);
const catalog = [
  {id:'E00',name:'Poids du corps'}, {id:'E03',name:'Haltères',locations:['HOME','GYM_BOX']},
  {id:'E04',name:'Kettlebell',locations:['HOME','GYM_BOX']}, {id:'E28',name:'Poulie',locations:['GYM_BOX']},
  {id:'E06',name:'Barre de traction',locations:['OUTDOOR']}, {id:'E02',name:'Corde à sauter',locations:['HOME','GYM_BOX','OUTDOOR']},
  {id:'E09',name:'Medball',locations:['HOME','GYM_BOX']}, {id:'E01',name:'Tapis de sol',locations:['HOME']},
  {id:'E70',name:'Non utilisé',exercise_count:0,locations:['HOME']}, {id:'E03',name:'Doublon'}
];
const ids = v => v.sections.flatMap(s=>s.items.map(i=>i.id));
// Today's grid receives only the equipment already allowed by the check-in.
const dailyItems = [
  {id:'E09',name:'Medball',detail:'2×6 kg'},
  {id:'E28',name:'Poulie',detail:'Séance personnelle'},
  {id:'E03',name:'Haltères',detail:'2×10 kg'},
  {id:'E06',name:'Barre de traction'},
  {id:'E02',name:'Corde à sauter'},
  {id:'E01',name:'Tapis de sol'},
  {id:'E90',name:'Équipement historique',category:'Poids libre'},
];
const dailySections=api.groupProfileEquipmentItems(dailyItems);
assert.deepEqual(dailySections.map(s=>s.key),['weights','structures','machines','cardio','functional','mobility']);
assert.deepEqual(dailySections.flatMap(s=>s.items.map(i=>i.id)).sort(),dailyItems.map(i=>i.id).sort());
assert.equal(dailySections[2].items[0].name,'Poulie');
assert.equal(dailySections[2].items[0].displayName,'Poulie / câbles');
assert.equal(dailySections[2].items[0].detail,'Séance personnelle');
assert.equal(dailySections[0].items.find(i=>i.id==='E03').detail,'2×10 kg');
assert.deepEqual(api.groupProfileEquipmentItems([]),[]);
assert.deepEqual(api.groupProfileEquipmentItems([{id:'E06',name:'Barre de traction'}]).map(s=>s.key),['structures']);
let v = api.buildProfileEquipmentView({catalog,environment:'BOX',selectedIds:['E03','E03','E28','E99','E00']});
assert.equal(v.selectedCount,3);
assert.ok(ids(v).includes('E28') && ids(v).includes('E99'));
assert.ok(!ids(v).includes('E00') && !ids(v).includes('E70'));
assert.equal(ids(v).filter(x=>x==='E03').length,1);
v = api.buildProfileEquipmentView({catalog,environment:'BOX'});
assert.ok(!ids(v).includes('E28') && v.hasOther);
v = api.buildProfileEquipmentView({catalog,environment:'BOX',showOther:true});
assert.ok(ids(v).includes('E28'));
assert.deepEqual(ids(api.buildProfileEquipmentView({catalog,environment:'HOME',search:'halteres'})),['E03']);
assert.equal(api.buildProfileEquipmentView({catalog,environment:'OUTDOOR',search:'aucun résultat'}).sections.length,0);
const react = { createElement:(type,props,...children)=>({type,props:props||{},children:children.flat(Infinity)}), useMemo:f=>f(), useEffect:()=>{} };
let hooks=[],idx=0;
react.useState = f=>{const i=idx++;if(!(i in hooks))hooks[i]=typeof f==='function'?f():f;return [hooks[i],v=>hooks[i]=typeof v==='function'?v(hooks[i]):v]};
const rn=Object.fromEntries(['ActivityIndicator','Image','KeyboardAvoidingView','Modal','Pressable','SafeAreaView','ScrollView','Text','TextInput','View'].map(k=>[k,k]));
rn.Keyboard={dismiss(){}};rn.Platform={OS:'ios'};rn.StyleSheet={create:x=>x,hairlineWidth:1,absoluteFillObject:{position:'absolute',top:0,bottom:0,right:0,left:0}};
const factory=new Function('React','useEffect','useMemo','useState',...Object.keys(rn),'Ionicons','buildProfileEquipmentView','PROFILE_EQUIPMENT_ENVIRONMENTS','useUgerodTheme','require',read('src/components/equipment/ProfileEquipmentCatalogV2.js').replace(/^import[^\n]*\n/gm,'').replace('export default function','function')+'\nreturn ProfileEquipmentCatalogV2;');
const themes=new Function(read('src/constants/uxTheme.js').replace(/export (const|function) /g,'$1 ')+'\nreturn ugerodThemes;')();
const Comp=factory(react,react.useEffect,react.useMemo,react.useState,...Object.values(rn),'Ionicons',api.buildProfileEquipmentView,api.PROFILE_EQUIPMENT_ENVIRONMENTS,()=>({colors:themes[props.isDark?'dark':'light'].colors}),p=>p);
const calls=[];
const props={catalog,isDark:true,environment:'HOME',selectedIds:['E03','E04'],configurableIds:['E03','E04'],summaryById:{E03:'2 × 10 kg'},canSave:true,onToggle:id=>calls.push(['toggle',id]),onSave:()=>calls.push(['save']),onEnvironmentChange:e=>calls.push(['env',e]),onBeginConfiguration:i=>calls.push(['begin',i.id]),onCancelConfiguration:i=>calls.push(['cancel',i.id]),renderConfiguration:({onValidated,onCancel})=>({type:'Editor',props:{onValidated,onCancel},children:[]})};
function render(){idx=0;return Comp(props)}
function find(root,pred){if(!root||typeof root!=='object')return undefined;if(pred(root))return root;for(const child of root.children||[]){const result=find(child,pred);if(result)return result}}
const byTest=(root,id)=>find(root,x=>x.props?.testID===id);
let tree=render();
const tab=byTest(tree,'profile-equipment-floating-tab');
assert.equal(tab.props.style[0].position,'absolute');assert.equal(tab.props.style[0].right,0);
const selectedTile=byTest(tree,'profile-equipment-tile-E03');
assert.equal(selectedTile.props.style[1].backgroundColor,'#303B2C');
assert.ok(!('borderWidth' in selectedTile.props.style[0])&&!('borderWidth' in selectedTile.props.style[1]));
assert.ok(find(selectedTile,x=>x.type==='Ionicons'&&x.props.name==='checkmark'&&x.props.color==='#FF6B19'));
assert.equal(selectedTile.props.style[0].minHeight,50);
const titleText=find(selectedTile,x=>x.type==='Text'&&x.children.includes('Haltères'));
assert.equal(titleText.props.style[2].fontSize,15);
assert.equal(titleText.props.style[2].fontFamily,'Manrope_600SemiBold');
assert.ok(byTest(tree,'profile-equipment-configure-E03').props.style.minHeight>=44);
const region=find(tree,x=>x.children?.some(c=>c?.props?.testID==='profile-equipment-floating-tab'));
assert.ok(region.children.some(c=>c?.props?.testID==='profile-equipment-catalogue-scroll'));
byTest(tree,'profile-equipment-select-E03').props.onPress();assert.equal(calls.at(-1)[0],'toggle');
byTest(tree,'profile-equipment-save').props.onPress();assert.equal(calls.at(-1)[0],'save');
byTest(tree,'profile-equipment-location-BOX').props.onPress();assert.equal(calls.at(-1)[1],'BOX');
byTest(tree,'profile-equipment-category-cardio').props.onPress();tree=render();assert.ok(byTest(tree,'profile-equipment-select-E02'));
const neutralTile=byTest(tree,'profile-equipment-tile-E02');
assert.equal(neutralTile.props.style[1].backgroundColor,'#171C22');
assert.ok(!find(neutralTile,x=>x.type==='Ionicons'&&x.props.name==='checkmark'));
byTest(tree,'profile-equipment-search').props.onChangeText('halteres');tree=render();assert.ok(byTest(tree,'profile-equipment-select-E03')&&!byTest(tree,'profile-equipment-select-E04'));
byTest(tree,'profile-equipment-floating-tab').props.onPress();tree=render();assert.ok(byTest(tree,'profile-equipment-drawer')&&byTest(tree,'profile-equipment-select-E03'));assert.equal(byTest(tree,'profile-equipment-search').props.value,'halteres');
const drawer=byTest(tree,'profile-equipment-drawer');
assert.equal(drawer.props.style[1].backgroundColor,'#07090C');
const drawerRow=byTest(tree,'profile-equipment-drawer-row-E03');
assert.ok(!('backgroundColor' in drawerRow.props.style[1]));
assert.ok(!('borderWidth' in drawerRow.props.style[0]));
assert.equal(drawerRow.props.style[1].borderBottomWidth,1);
find(drawerRow,x=>x.props?.accessibilityLabel==='Configurer Haltères').props.onPress();tree=render();assert.ok(byTest(tree,'profile-equipment-editor'));
find(tree,x=>x.type==='Editor').props.onValidated();tree=render();assert.ok(byTest(tree,'profile-equipment-drawer'));
find(byTest(tree,'profile-equipment-drawer-row-E03'),x=>x.props?.accessibilityLabel==='Retirer Haltères').props.onPress();assert.deepEqual(calls.at(-1),['toggle','E03']);
find(tree,x=>x.props?.accessibilityLabel==='Fermer mon inventaire').props.onPress();tree=render();assert.ok(!byTest(tree,'profile-equipment-drawer'));
byTest(tree,'profile-equipment-configure-E03').props.onPress();tree=render();assert.ok(byTest(tree,'profile-equipment-editor'));assert.equal(calls.at(-1)[0],'begin');
find(tree,x=>x.props?.accessibilityLabel==='Annuler la configuration').props.onPress();tree=render();assert.ok(!byTest(tree,'profile-equipment-editor'));assert.equal(calls.at(-1)[0],'cancel');
byTest(tree,'profile-equipment-configure-E03').props.onPress();tree=render();find(tree,x=>x.type==='Editor').props.onValidated();tree=render();assert.ok(!byTest(tree,'profile-equipment-editor'));assert.equal(calls.at(-1)[0],'begin');
props.isDark=false;tree=render();assert.equal(tree.props.style[1].backgroundColor,'#FFFFFF');
byTest(tree,'profile-equipment-search').props.onChangeText('');tree=render();
assert.equal(byTest(tree,'profile-equipment-tile-E02').props.style[1].backgroundColor,'#F1F1F1');
assert.equal(byTest(tree,'profile-equipment-tile-E03').props.style[1].backgroundColor,'#E5EDDE');
assert.equal(themes.light.colors.equipmentSelected,'#E5EDDE');
assert.equal(themes.light.colors.equipmentNeutral,'#F1F1F1');
byTest(tree,'profile-equipment-floating-tab').props.onPress();tree=render();assert.equal(byTest(tree,'profile-equipment-drawer').props.style[1].backgroundColor,'#FFFFFF');
find(tree,x=>x.props?.accessibilityLabel==='Fermer mon inventaire').props.onPress();tree=render();
props.isLoading=true;tree=render();assert.ok(byTest(tree,'profile-equipment-save').props.disabled);
console.log('PASS profile equipment V2: category model and mocked render/interaction contracts. Native visual and integration QA still required.');

const legacyDraft=new Function(read('src/utils/profileEquipmentLegacyDraft.js').replace(/export (const|function) /g,'$1 ')+'\nreturn {createInventoryRow,normalizeLoadedRow,sanitizeInventory,legacyEquipmentSummary,legacyEquipmentConfigurable,equipmentDraftKey,replaceEquipmentGroup,newLegacyEquipmentRow,legacyRowsValid};')();
const row=legacyDraft.normalizeLoadedRow({equipment_id:'E03',inventory_mode:'fixed_load',quantity:2,load_kg:10});
const original=[row,legacyDraft.newLegacyEquipmentRow('E06','HOME')];
const edit=[{...row,quantity:3}];
assert.equal(original[0].quantity,2);
assert.equal(legacyDraft.legacyEquipmentSummary([row],'HOME'),'2 × 10 kg');
assert.equal(legacyDraft.legacyEquipmentSummary(edit,'HOME'),'3 × 10 kg');
assert.equal(legacyDraft.sanitizeInventory(edit)[0].load_kg,10);
assert.equal(legacyDraft.sanitizeInventory(edit)[0].quantity,3);
assert.equal(legacyDraft.legacyRowsValid([{...row,load_kg:''}],'HOME'),false);
assert.equal(legacyDraft.legacyRowsValid([{...row,quantity:1.5}],'HOME'),false);
assert.equal(legacyDraft.legacyRowsValid([{...row,quantity:0}],'BOX'),false);
assert.equal(legacyDraft.newLegacyEquipmentRow('E14','HOME').inventory_mode,'load_unknown');
assert.equal(legacyDraft.newLegacyEquipmentRow('E14','BOX').inventory_mode,'non_load');
assert.equal(legacyDraft.legacyEquipmentConfigurable('E28','GYM',[]),false);
assert.equal(legacyDraft.legacyEquipmentConfigurable('E03','HOME',[row]),true);
assert.equal(legacyDraft.replaceEquipmentGroup(original,'E03',edit).find(r=>r.equipment_id==='E03').quantity,3);
assert.equal(original[0].quantity,2);
assert.ok(legacyDraft.equipmentDraftKey(original)!==legacyDraft.equipmentDraftKey(legacyDraft.replaceEquipmentGroup(original,'E03',edit)));
props.isLoading=false;props.loadFailed=true;tree=render();
assert.ok(byTest(tree,'profile-equipment-save').props.disabled);
assert.ok(find(tree,x=>x.props?.accessibilityLabel==='Retour'));
props.loadFailed=false;props.pendingNavigation='BOX';tree=render();
assert.ok(find(tree,x=>x.type==='Modal').props.visible);
props.pendingNavigation=null;
const route=read('app/profile/equipment.js');
assert.ok(route.includes("loaded===environment&&!loading"));
assert.ok(route.includes('ready&&valid&&!saving&&!saved&&!editor&&!pending'));
assert.ok(route.includes('if(dirty){setPending(target);return;}'));
assert.ok(route.includes('rows:group.map(row=>({...row}))'));
assert.ok(route.includes('onCancelConfiguration={()=>setEditor(null)}'));
assert.ok(route.includes('replaceUserEquipmentInventory(sanitizeInventory(rows))'));
assert.ok(route.includes('replaceUserEnvironmentEquipmentPreset(environment,rows)'));
assert.ok(route.includes('user.id!==expectedAccount'));
assert.ok(!/inventory_v2|replace_user_environment_inventory_v2/.test(route));
for(const file of ['app/profile/equipment.js','src/components/equipment/LegacyEquipmentEditor.js','src/components/equipment/ProfileEquipmentCatalogV2.js','src/utils/profileEquipmentLegacyDraft.js','src/utils/profileEquipmentCatalogueV2.js']) require('@babel/parser').parse(read(file),{sourceType:'module',plugins:['jsx']});
console.log('PASS profile equipment legacy integration, draft isolation, safe save guards, failed-load handling');
