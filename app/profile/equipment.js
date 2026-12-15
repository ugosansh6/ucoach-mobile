import {useEffect,useMemo,useRef,useState} from 'react';
import {router,useLocalSearchParams} from 'expo-router';
import {StatusBar} from 'expo-status-bar';
import {supabase} from '../../src/lib/supabase';
import {getAuthenticatedUserWithRetry} from '../../src/lib/supabaseAuthRetry';
import {useUgerodTheme} from '../../src/contexts/UgerodThemeContext';
import {getEquipmentCatalog,getUserEnvironmentEquipmentPreset,replaceUserEnvironmentEquipmentPreset,replaceUserEquipmentInventory} from '../../src/services/equipmentService';
import ProfileEquipmentCatalogV2 from '../../src/components/equipment/ProfileEquipmentCatalogV2';
import LegacyEquipmentEditor from '../../src/components/equipment/LegacyEquipmentEditor';
import {PROFILE_EQUIPMENT_ENVIRONMENTS} from '../../src/utils/profileEquipmentCatalogueV2';
import {normalizeLoadedRow,sanitizeInventory,legacyEquipmentConfigurable,legacyEquipmentSummary,equipmentDraftKey,replaceEquipmentGroup,newLegacyEquipmentRow,legacyRowsValid} from '../../src/utils/profileEquipmentLegacyDraft';

// Presentation adapter for the existing deployed persistence contracts.
// Inventory V2 writes, new load conventions and catalogue gates remain inactive.
export default function ProfileEquipmentScreen(){
 const params=useLocalSearchParams();
 const raw=Array.isArray(params.environment)?params.environment[0]:params.environment;
 const code=String(raw??'HOME').trim().toUpperCase();
 const initial=PROFILE_EQUIPMENT_ENVIRONMENTS.some(e=>e.key===code)?code:'HOME';
 return <ProfileEquipmentContent key={initial} initialEnvironment={initial} returnTo={params.returnTo}/>;
}
function ProfileEquipmentContent({initialEnvironment,returnTo}){
 const {isDark}=useUgerodTheme();
 const [environment,setEnvironment]=useState(initialEnvironment);
 const [catalog,setCatalog]=useState([]),[rows,setRows]=useState([]),[baseline,setBaseline]=useState('');
 const [loaded,setLoaded]=useState(null),[loading,setLoading]=useState(true),[saving,setSaving]=useState(false),[saved,setSaved]=useState(false);
 const [error,setError]=useState(''),[refresh,setRefresh]=useState(0),[pending,setPending]=useState(null),[editor,setEditor]=useState(null);
 const saveLock=useRef(false),account=useRef(null),mounted=useRef(true);
 useEffect(()=>{mounted.current=true;return()=>{mounted.current=false}},[]);
 useEffect(()=>{
  let live=true;
  setLoading(true);setLoaded(null);setRows([]);setBaseline('');setError('');setSaved(false);setEditor(null);
  account.current=null;
  (async()=>{
   try{
    const before=await getAuthenticatedUserWithRetry();
    const [items,inventory]=await Promise.all([getEquipmentCatalog(),getUserEnvironmentEquipmentPreset(environment)]);
    const after=await getAuthenticatedUserWithRetry();
    if(before.id!==after.id)throw Error('Le compte a changé. Recharge ton matériel.');
    if(!live)return;
    const draft=(inventory??[]).map(normalizeLoadedRow);
    account.current=before.id;setCatalog(items??[]);setRows(draft);setBaseline(equipmentDraftKey(draft));setLoaded(environment);
   }catch(e){if(live)setError(e?.message??'Impossible de charger ton matériel.');}
   finally{if(live)setLoading(false);}
  })();
  return()=>{live=false};
 },[environment,refresh]);
 useEffect(()=>{
  const {data}=supabase.auth.onAuthStateChange((event,session)=>{
   if(account.current&&(event==='SIGNED_OUT'||(session?.user?.id&&session.user.id!==account.current))){
    account.current=null;setLoaded(null);setRows([]);setBaseline('');setEditor(null);setPending(null);setRefresh(x=>x+1);
   }
  });
  return()=>data?.subscription?.unsubscribe();
 },[]);
 const ready=loaded===environment&&!loading;
 const dirty=ready&&equipmentDraftKey(rows)!==baseline;
 const valid=legacyRowsValid(rows,environment);
 const canSave=ready&&valid&&!saving&&!saved&&!editor&&!pending;
 const selectedIds=useMemo(()=>[...new Set(rows.map(r=>r.equipment_id).filter(Boolean))],[rows]);
 const summaryById=useMemo(()=>Object.fromEntries(selectedIds.map(id=>[id,legacyEquipmentSummary(rows.filter(r=>r.equipment_id===id),environment)])),[rows,selectedIds,environment]);
 const configurableIds=useMemo(()=>selectedIds.filter(id=>legacyEquipmentConfigurable(id,environment,rows.filter(r=>r.equipment_id===id))),[rows,selectedIds,environment]);
 function leave(){
  if(typeof returnTo==='string'&&returnTo.length>0)router.replace(returnTo);
  else router.replace('/profile');
 }
 function navigate(target){
  if(saveLock.current)return;
  if(dirty){setPending(target);return;}
  if(target==='BACK')leave();
  else {setLoaded(null);setLoading(true);setEnvironment(target);}
 }
 function confirmNavigation(){
  const target=pending;setPending(null);
  if(target==='BACK')leave();
  else if(target){setLoaded(null);setLoading(true);setEnvironment(target);}
 }
 function toggle(id){
  if(!ready||saveLock.current||editor||!id||id==='E00')return;
  setSaved(false);setError('');
  setRows(current=>current.some(row=>row.equipment_id===id)
    ?current.filter(row=>row.equipment_id!==id)
    :[...current,newLegacyEquipmentRow(id,environment)]);
 }
 function beginConfiguration(item,location){
  if(!ready||saveLock.current||location!==environment||!configurableIds.includes(item.id))return false;
  const group=rows.filter(row=>row.equipment_id===item.id);
  if(!group.length)return false;
  setEditor({id:item.id,environment,rows:group.map(row=>({...row}))});
  return true;
 }
 function updateEditor(next){
  setEditor(current=>current&&current.environment===environment?{...current,rows:next}:current);
 }
 function validateEditor(onValidated){
  if(!ready||!editor||editor.environment!==environment||!editor.rows.length||!legacyRowsValid(editor.rows,environment))return;
  setRows(current=>replaceEquipmentGroup(current,editor.id,editor.rows));
  setEditor(null);setSaved(false);setError('');onValidated();
 }
 async function save(){
  if(!canSave||saveLock.current)return;
  saveLock.current=true;setSaving(true);setError('');
  const expectedAccount=account.current;
  try{
   const user=await getAuthenticatedUserWithRetry();
   if(!expectedAccount||user.id!==expectedAccount||account.current!==expectedAccount)throw Error('Le compte a changé. Recharge ton matériel.');
   // Existing atomic save operations; no write to the unreleased V2 inventory.
   const result=environment==='HOME'
    ?await replaceUserEquipmentInventory(sanitizeInventory(rows))
    :await replaceUserEnvironmentEquipmentPreset(environment,rows);
   if(!mounted.current||account.current!==expectedAccount)return;
   const next=(result??[]).map(normalizeLoadedRow);
   setRows(next);setBaseline(equipmentDraftKey(next));setSaved(true);
   leave();
  }catch(e){if(mounted.current)setError(e?.message??'Impossible d’enregistrer ton matériel.');}
  finally{saveLock.current=false;if(mounted.current)setSaving(false);}
 }
 return <>
  <StatusBar style={isDark?'light':'dark'}/>
  <ProfileEquipmentCatalogV2 catalog={ready?catalog:[]} environment={environment} selectedIds={ready?selectedIds:[]}
   summaryById={summaryById} configurableIds={configurableIds} isDark={isDark}
   isLoading={loading} isSaving={saving} canSave={canSave} saved={saved} errorMessage={error}
   loadFailed={!loading&&!ready} onRetry={()=>setRefresh(x=>x+1)} validationMessage={ready&&!valid?'Vérifie les quantités et les charges renseignées.':''}
   onBack={()=>navigate('BACK')} onEnvironmentChange={navigate} onToggle={toggle} onSave={save}
   pendingNavigation={pending} onConfirmNavigation={confirmNavigation} onCancelNavigation={()=>setPending(null)}
   onBeginConfiguration={beginConfiguration} onCancelConfiguration={()=>setEditor(null)}
   renderConfiguration={({equipment,onCancel,onValidated})=>editor?.id===equipment.id&&editor.environment===environment?
     <LegacyEquipmentEditor equipment={equipment} environment={environment} rows={editor.rows} onChange={updateEditor}
       onCancel={onCancel} onValidate={()=>validateEditor(onValidated)}/>:null}/>
 </>;
}
