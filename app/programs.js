import {useCallback,useEffect,useRef,useState} from 'react';
import {router,useFocusEffect,useLocalSearchParams} from 'expo-router';
import {ActivityIndicator,Pressable,SafeAreaView,ScrollView,Text,View} from 'react-native';
import {Ionicons} from '@expo/vector-icons';
import {useUgerodTheme} from '../src/contexts/UgerodThemeContext';
import {fontFamilies} from '../src/constants/typography';
import {supabase} from '../src/lib/supabase';
import {listPersonalWorkoutModels} from '../src/services/personalWorkoutModelService';
import ProgramCover from '../src/components/programs/ProgramCover';
import CoverChangeButton from '../src/components/covers/CoverChangeButton';
import usePersonalCovers from '../src/components/covers/usePersonalCovers';
import {listCoverProgramDrafts} from '../src/services/personalCoverService';
import {listLocalProgramDrafts,listLocalProgramGroupCovers} from '../src/services/localProgramDraftService';
import {sameProgramDraft,saveProgramDraft} from '../src/services/programDraftSave';
import {groupPersonalModels} from '../src/utils/personalWorkoutModels';
import {newProgramDraft,programDraftWeeks} from '../src/utils/personalProgramDrafts';
import PersonalProgramDraftEditor,{localDraftId} from '../src/workout/PersonalProgramDraftEditor';
import { useTrainingSubflow } from '../src/components/navigation/TrainingNavigation';

const PROGRAMS = [
  {
    id: 'first-pullup',
    category: 'SKILL',
    title: 'PREMIÈRE TRACTION',
    description: 'Construis la force et la technique nécessaires pour décrocher ta première traction stricte.',
    weeks: '6 SEMAINES',
    frequency: '3× / SEM.',
    level: 'DÉBUTANT',
    equipment: 'BARRE DE TRACTION',
    icon: 'body-outline',
    accent: 'blue',
    recommended: true,
    locked: true,
  },
  {
    id: 'kettlebell-foundations',
    category: 'FORCE',
    title: 'KETTLEBELL FOUNDATIONS',
    description: 'Maîtrise les mouvements essentiels et construis une base solide de force fonctionnelle.',
    weeks: '6 SEMAINES',
    frequency: '3× / SEM.',
    level: 'INTERMÉDIAIRE',
    equipment: 'KETTLEBELL',
    icon: 'barbell-outline',
    accent: 'red',
    recommended: true,
    locked: true,
  },
  {
    id: 'handstand',
    category: 'SKILL',
    title: 'HANDSTAND',
    description: 'Développe contrôle, gainage et confiance pour progresser vers un équilibre solide.',
    weeks: '8 SEMAINES',
    frequency: '3× / SEM.',
    level: 'INTERMÉDIAIRE',
    equipment: 'POIDS DU CORPS',
    icon: 'accessibility-outline',
    accent: 'blue',
    recommended: false,
    locked: true,
  },
  {
    id: 'engine-builder',
    category: 'CONDITIONING',
    title: 'ENGINE BUILDER',
    description: 'Améliore ta capacité à tenir l’effort et à mieux gérer les séances longues et intenses.',
    weeks: '6 SEMAINES',
    frequency: '3× / SEM.',
    level: 'TOUS NIVEAUX',
    equipment: 'MULTI-MATÉRIEL',
    icon: 'pulse-outline',
    accent: 'red',
    recommended: false,
    locked: true,
  },
  {
    id: 'shoulder-mobility',
    category: 'MOBILITÉ',
    title: 'ÉPAULES MOBILES',
    description: 'Travaille mobilité, contrôle et stabilité pour bouger plus librement au-dessus de la tête.',
    weeks: '4 SEMAINES',
    frequency: '4× / SEM.',
    level: 'TOUS NIVEAUX',
    equipment: 'ÉLASTIQUE',
    icon: 'fitness-outline',
    accent: 'blue',
    recommended: false,
    locked: true,
  },
];

// Historical Bootcamp cards are previews, not published paid/free products.
export default function ProgramsScreen({trainingHeader=null}={}){
 const {colors:c}=useUgerodTheme();
 const params=useLocalSearchParams();
 const requestedSection=Array.isArray(params.section)?params.section[0]:params.section;
 const requestedCreate=Array.isArray(params.create)?params.create[0]:params.create;
 const [section,setSection]=useState(requestedSection==='discover'?'discover':'mine');
 const [models,setModels]=useState([]),[drafts,setDrafts]=useState([]),[ownerId,setOwnerId]=useState(null),[draft,setDraft]=useState(null);
 const [loading,setLoading]=useState(true),[busy,setBusy]=useState(false),[error,setError]=useState(''),[retry,setRetry]=useState(0),[category,setCategory]=useState('Tous');
 useTrainingSubflow(Boolean(trainingHeader&&draft));
 const [groupCovers,setGroupCovers]=useState({});
 const [remoteDrafts,setRemoteDrafts]=useState(()=>new Map());
 const coverLibrary=usePersonalCovers(ownerId,'program_group,program_draft');
 const operation=useRef(false),ownerRef=useRef(null),editingBase=useRef(null);
 const clearLists=useCallback(()=>{
  setDrafts([]);setModels([]);setGroupCovers({});setRemoteDrafts(new Map());
 },[]);
 useEffect(()=>{
  const {data:{subscription}}=supabase.auth.onAuthStateChange((_event,session)=>{
   if(!ownerRef.current||ownerRef.current===session?.user?.id)return;
   ownerRef.current=null;editingBase.current=null;
   setOwnerId(null);setDraft(null);clearLists();setRetry(value=>value+1);
  });
  return ()=>subscription.unsubscribe();
 },[clearLists]);
 useFocusEffect(useCallback(()=>{let active=true,ownerVerified=false;setLoading(true);setError('');
  async function load(){
   const local=await listLocalProgramDrafts();
   if(!active)return;
   ownerVerified=true;
   if(ownerRef.current!==local.ownerId){
    setDraft(null);clearLists();editingBase.current=null;
   }
   ownerRef.current=local.ownerId;setOwnerId(local.ownerId);
   const [items,remote,groupData]=await Promise.all([
    listPersonalWorkoutModels(),listCoverProgramDrafts(local.ownerId),listLocalProgramGroupCovers().catch(()=>null),
   ]);
   if(!active||ownerRef.current!==local.ownerId)return;
   if(groupData&&local.ownerId!==groupData.ownerId)throw new Error('Compte changé');
   setModels(items);
   const byId=new Map(remote.map(row=>[row.program_draft.id,row]));
   setRemoteDrafts(byId);
   setDrafts([...remote.map(row=>row.program_draft),...local.drafts.filter(item=>!byId.has(item.id))]);
   setGroupCovers(groupData?.covers??{});
  }
  load().catch(()=>{if(active){
   if(!ownerVerified){setOwnerId(null);clearLists();}
   setError('Impossible de charger tes programmes. Réessaie quand la connexion revient.');
  }}).finally(()=>{if(active)setLoading(false)});
  return ()=>{active=false};
 },[clearLists,retry]));
 useEffect(()=>{if(requestedSection==='mine'||requestedSection==='discover')setSection(requestedSection)},[requestedSection]);
 useEffect(()=>{if(requestedCreate==='1'&&!loading&&ownerId){setSection('mine');if(!draft){editingBase.current=null;setDraft(newProgramDraft(localDraftId()));}router.setParams({create:'0',section:'mine'});}},[requestedCreate,loading,ownerId,draft]);
 const txt={fontFamily:fontFamilies.regular,fontSize:14,color:c.text},bold={...txt,fontFamily:fontFamilies.semiBold},muted={...txt,fontSize:12,color:c.textSecondary};
 const {groups}=groupPersonalModels(models);
 function openDraft(row){editingBase.current=remoteDrafts.get(row.id)??null;setDraft(row);}
 const start=()=>{if(!loading&&ownerId&&!operation.current)openDraft(newProgramDraft(localDraftId()));};
 function registerRemote(entry){
  const saved=entry.program_draft;
  if(!saved)return;
  setRemoteDrafts(previous=>new Map(previous).set(saved.id,entry));
  setDrafts(previous=>previous.map(item=>item.id===saved.id?saved:item));
 }
 function coverSaved(entry){
  const original=editingBase.current?.program_draft??drafts.find(item=>item.id===draft?.id);
  if(sameProgramDraft(original,entry.program_draft))editingBase.current=entry;
  registerRemote(entry);
 }
 async function save(){
  if(!ownerId||!draft?.title.trim()||operation.current)return;
  operation.current=true;setBusy(true);setError('');
  try{
   const saved=await saveProgramDraft(ownerId,draft,editingBase.current,coverLibrary.save);
   if(ownerRef.current!==ownerId)return;
   if(saved.remote)registerRemote(saved.remote);
   setDrafts(previous=>[saved.draft,...previous.filter(item=>item.id!==draft.id)]);
   setDraft(null);
  }catch(e){if(ownerRef.current===ownerId)setError(e.message??'Impossible d’enregistrer le brouillon.');}
  finally{operation.current=false;setBusy(false);}
 }
 function switchSection(key){if(operation.current)return;setSection(key);router.setParams({section:key,create:'0'});}
 return <SafeAreaView style={{flex:1,backgroundColor:c.background}}><ScrollView keyboardShouldPersistTaps="handled" contentContainerStyle={{paddingHorizontal:18,paddingTop:14,paddingBottom:40,gap:16}}>
 {error?<View accessibilityRole="alert" style={{padding:12,backgroundColor:c.errorSoft,borderRadius:10,gap:8}}><Text style={txt}>{error}</Text><Pressable onPress={()=>setRetry(x=>x+1)}><Text style={bold}>Réessayer</Text></Pressable></View>:null}
 {draft&&!loading&&ownerId?<PersonalProgramDraftEditor key={draft.id} draft={draft} savedDraft={drafts.find(item=>item.id===draft.id)}
  coverLibrary={coverLibrary} synced={remoteDrafts.has(draft.id)} onCoverSaved={coverSaved} onChange={setDraft} onSave={save} onBack={()=>{if(!operation.current)setDraft(null)}} models={models} colors={c} busy={busy}/>:<>
 {trainingHeader??<View style={{flexDirection:'row',alignItems:'center',justifyContent:'space-between'}}><Text style={{fontFamily:fontFamilies.display,fontSize:32,color:c.text}}>PROGRAMMES.</Text><Pressable accessibilityLabel="Mon profil" onPress={()=>router.push('/profile')}><Ionicons name="person-circle-outline" size={30} color={c.text}/></Pressable></View>}
 <View style={{flexDirection:'row',borderBottomWidth:1,borderBottomColor:c.border}}>{[['mine','Mes programmes'],['discover','Découvrir']].map(([key,label])=><Pressable accessibilityRole="tab" accessibilityState={{selected:section===key}} key={key} onPress={()=>switchSection(key)} style={{flex:1,minHeight:44,justifyContent:'center',borderBottomWidth:section===key?3:0,borderBottomColor:c.accent}}><Text style={{...bold,textAlign:'center',color:section===key?c.text:c.textSecondary}}>{label}</Text></Pressable>)}</View>
 {section==='mine'?<>
 <Pressable accessibilityRole="button" disabled={loading||!ownerId} onPress={start} style={{minHeight:64,backgroundColor:c.accent,borderRadius:15,flexDirection:'row',alignItems:'center',padding:15,gap:12,opacity:loading||!ownerId?0.5:1}}><Ionicons name="add-circle-outline" size={28} color={c.textOnAccent}/><View style={{flex:1,gap:3}}><Text style={{...bold,color:c.textOnAccent,fontSize:16}}>Créer un programme</Text><Text style={{...muted,color:c.textOnAccent}}>Tes phases, tes séances, ta progression.</Text></View><Ionicons name="arrow-forward" size={20} color={c.textOnAccent}/></Pressable>
 {loading?<ActivityIndicator color={c.accent}/>:<>
 {drafts.length?<Text style={bold}>Mes brouillons</Text>:null}
 {drafts.map(d=><Pressable key={d.id} accessibilityRole="button" onPress={()=>openDraft(d)} style={{flexDirection:'row',alignItems:'center',gap:12,minHeight:72,borderBottomWidth:1,borderBottomColor:c.border,paddingVertical:8}}><ProgramCover entry={coverLibrary.get("program_draft",d.id)} cover={d.cover} width={108} height={66} radius={9}/><View style={{flex:1,gap:4}}><Text style={bold}>{d.title}</Text><Text style={muted}>{programDraftWeeks(d)} sem. · {d.phases.length} phases · {remoteDrafts.has(d.id)?'Brouillon privé':'Brouillon local'}</Text></View><Ionicons name="chevron-forward" size={18} color={c.textSecondary}/></Pressable>)}
 {groups.length?<Text style={bold}>Mes parcours existants</Text>:null}
 {groups.map(g=><View key={g.id} style={{backgroundColor:c.surfacePressed,borderRadius:14,padding:12,gap:8,position:'relative'}}>
 <Pressable accessibilityRole="button" onPress={()=>router.push({pathname:'/(tabs)/library',params:{section:'models',group:g.id}})} style={{flexDirection:'row',gap:12,alignItems:'center'}}><ProgramCover entry={coverLibrary.get("program_group",g.id)} cover={groupCovers[g.id]} fallback={g.id==='street'?'outdoor':'bodyweight'} width={108} height={70} radius={9}/><View style={{flex:1,gap:4}}><Text style={{...bold,fontSize:16}}>{g.title}</Text><Text style={muted}>{g.subtitle} · {g.models.length} modèles</Text></View><Ionicons name="arrow-forward" size={19} color={c.accent}/></Pressable>
 <CoverChangeButton library={coverLibrary} kind="program_group" contentId={g.id} legacy={groupCovers[g.id]}
  fallback={g.id==='street'?'outdoor':'bodyweight'} label={'Changer la photo de '+g.title}
  style={{position:'absolute',left:74,top:14}}/>
 </View>)}
 {!drafts.length&&!groups.length?<Text style={muted}>Construis ton premier programme à partir de tes modèles de séances.</Text>:null}
 <Text style={muted}>Les brouillons restent privés. Une couverture enregistrée permet de retrouver son brouillon sur un autre appareil.</Text>
 </>}
 </>:<>
 <View style={{gap:5}}><Text style={{fontFamily:fontFamilies.display,fontSize:26,color:c.text}}>BOOTCAMPS & COACHS.</Text><Text style={muted}>À terme, retrouve des programmes conçus par UGEROD et des coachs, accessibles à tous ou réservés aux abonnés Premium.</Text></View>
 <View style={{flexDirection:'row',flexWrap:'wrap',gap:7}}>{['Tous','SKILL','FORCE','CONDITIONING','MOBILITÉ'].map(key=><Pressable key={key} accessibilityRole="button" accessibilityState={{selected:category===key}} onPress={()=>setCategory(key)} style={{paddingHorizontal:12,minHeight:34,borderRadius:18,justifyContent:'center',backgroundColor:category===key?c.accent:c.surfacePressed}}><Text style={{...muted,color:category===key?c.textOnAccent:c.text}}>{({SKILL:'Technique',FORCE:'Force',CONDITIONING:'Conditionnement','MOBILITÉ':'Mobilité'})[key]??key}</Text></Pressable>)}</View>
 {PROGRAMS.filter(p=>category==='Tous'||p.category===category).map(p=><View key={p.id} style={{padding:15,backgroundColor:c.surface,borderRadius:15,gap:10,borderWidth:1,borderColor:c.border}}><View style={{flexDirection:'row',alignItems:'center',gap:12}}><View style={{width:58,height:58,borderRadius:12,alignItems:'center',justifyContent:'center',backgroundColor:c.accentSoft}}><Ionicons name={p.icon} size={32} color={c.accent}/></View><View style={{flex:1,gap:3}}><Text style={{...bold,fontSize:15}}>{p.title}</Text><Text style={muted}>UGEROD · À venir</Text></View></View><Text style={txt}>{p.description}</Text><Text style={muted}>{p.weeks.toLowerCase()} · {p.frequency.toLowerCase()} · {p.level.toLowerCase()}</Text><Text style={{...muted,color:c.textSecondary}}>Non disponible actuellement</Text></View>)}
 </>}
 </>}
 </ScrollView></SafeAreaView>;
}
