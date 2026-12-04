import {Ionicons} from '@expo/vector-icons';
import {StatusBar} from 'expo-status-bar';
import {uuid} from 'expo-modules-core';
import {useEffect,useRef,useState} from 'react';
import {ActivityIndicator,Keyboard,KeyboardAvoidingView,Modal,Platform,Pressable,ScrollView,StyleSheet,Text,TextInput,View} from 'react-native';
import {SafeAreaView} from 'react-native-safe-area-context';
import {fontFamilies} from '../../constants/typography';
import ExerciseDetail from '../exercises/ExerciseDetail';
import PersonalRoutineExerciseResult from './PersonalRoutineExerciseResult';
import {getRoutineCatalogue} from '../../services/routineCatalogueService';
import {analyzePersonalRoutineExercise} from '../../services/personalRoutineExerciseAnalysis';
import {getPersonalRoutineEquipmentCatalog} from '../../services/equipmentService';
import {savePersonalRoutineExercise} from '../../services/personalRoutineExerciseService';
import {PERSONAL_EXERCISE_SIDES,PERSONAL_EXERCISE_TEXT_LIMIT,PERSONAL_EXERCISE_TRACKING,ROUTINE_CATEGORIES,personalRoutineExerciseIssue} from '../../services/routineContract';
import {pickerZones} from '../../utils/composerPickerPresentation';
import {normalizeExerciseSearch} from '../../utils/exerciseNames';

function ExerciseChoices({label,options,selected,multiple=false,onChange,s,disabled}) {
  return <View style={s.group}>
    <Text style={s.label}>{label}</Text>
    <View style={s.choices}>
      {options.map(([value,text])=>{
        const checked=selected.includes(value);
        return <Pressable key={value??'unset'} accessibilityRole={multiple?'checkbox':'radio'} accessibilityState={{checked,disabled}} disabled={disabled}
          onPress={()=>onChange(value,checked)} style={[s.choice,checked&&s.active]}>
          <Text style={checked?s.onAccent:s.label}>{text}</Text>
        </Pressable>;
      })}
    </View>
  </View>;
}

const emptyForm = {name:'',categories:[],tracking_mode:null,movement_side:null,body_region:null,equipment_id:null,instructions:'',original_description:''};
const ANALYSIS_REQUEST_TIMEOUT_MS=5000;

function withinAnalysisTime(request) {
  let timeout;
  const deadline=new Promise((_,reject)=>{
    timeout=setTimeout(()=>reject(new Error('Catalogue indisponible.')),ANALYSIS_REQUEST_TIMEOUT_MS);
  });
  return Promise.race([request,deadline]).finally(()=>clearTimeout(timeout));
}

export default function PersonalRoutineExerciseScreen({colors:c,isDark,ownerId,category,mechanic,initial,capacityIssue,onSaved,onClose,embedded=false,externalLock,officialCatalogue,onSelectOfficial,officialIssue}) {
  const [form,setForm]=useState(()=>({...emptyForm,...initial}));
  const [error,setError]=useState('');
  const [activity,setActivity]=useState(null);
  const busy=activity!==null;
  const [page,setPage]=useState('form');
  const [analysis,setAnalysis]=useState(null);
  const [returnToResult,setReturnToResult]=useState(false);
  const [knownCatalogue,setKnownCatalogue]=useState(null);
  const authored=useRef(new Set());
  const [equipment,setEquipment]=useState(null);
  const [equipmentError,setEquipmentError]=useState(false);
  const [equipmentOpen,showEquipment]=useState(false);
  const [equipmentSearch,setEquipmentSearch]=useState('');
  const [equipmentRetry,retryEquipment]=useState(0);
  const pendingId=useRef(initial?.id);
  const localLock=useRef(false);
  const lock=externalLock??localLock;
  const s=styles(c);
  const editing=Boolean(initial?.id);
  const resultPage=page==='result'&&analysis!==null;
  const editingResult=returnToResult&&analysis!==null;
  const changedEvidence=analysis&&['categories','body_region','equipment_id','movement_side','tracking_mode'].some(key=>
    authored.current.has(key)&&JSON.stringify(form[key])!==JSON.stringify(analysis.fields[key].value));
  const suggestion=analysis&&!changedEvidence?analysis.suggestion:null;
  const compatibility=editing?'':personalRoutineExerciseIssue(form,category,mechanic)||capacityIssue;
  const equipmentName=form.equipment_id==='E00'?'Poids du corps':
    equipment?.find(item=>item.id===form.equipment_id)?.name
    ?? (initial?.equipment_id===form.equipment_id?initial?.equipment?.name:null)
    ?? (knownCatalogue??officialCatalogue)?.flatMap(row=>row.equipmentOptions??[]).find(item=>item.id===form.equipment_id)?.name;
  const filteredEquipment=(equipment??[]).filter(item=>normalizeExerciseSearch(item.name).includes(normalizeExerciseSearch(equipmentSearch)));

  useEffect(()=>{
    if(!equipmentOpen||equipment)return;
    let active=true;
    setEquipmentError(false);
    getPersonalRoutineEquipmentCatalog().then(rows=>{if(active)setEquipment(rows);})
      .catch(()=>{if(active)setEquipmentError(true);});
    return ()=>{active=false;};
  },[equipment,equipmentOpen,equipmentRetry]);

  function change(key,value) {
    setError('');
    if(key==='original_description')setAnalysis(null);
    else authored.current.add(key);
    setForm(previous=>({...previous,[key]:value}));
  }

  async function analyze() {
    if(lock.current||!form.original_description.trim())return;
    Keyboard.dismiss();
    lock.current=true;
    setActivity('analysis');
    setError('');
    try {
      const [catalogue,supply]=await Promise.allSettled([
        withinAnalysisTime(officialCatalogue??knownCatalogue??getRoutineCatalogue()),
        withinAnalysisTime(equipment??getPersonalRoutineEquipmentCatalog()),
      ]);
      if(catalogue.status==='fulfilled')setKnownCatalogue(catalogue.value);
      if(supply.status==='fulfilled')setEquipment(supply.value);
      const result=analyzePersonalRoutineExercise(form.original_description,{
        catalogue:catalogue.status==='fulfilled'?catalogue.value:[],
        equipment:supply.status==='fulfilled'?supply.value:
          catalogue.status==='fulfilled'?[...new Map(catalogue.value.flatMap(row=>row.equipmentOptions??[]).map(item=>[item.id,item])).values()]:[],
        category,mechanic,
      });
      setForm(previous=>({
        ...previous,...Object.fromEntries(Object.entries(result.fields)
          .filter(([key])=>!authored.current.has(key)).map(([key,{value}])=>[key,key==='name'?(value??''):value])),
        ...(result.preserveInstructions&&!previous.instructions&&!authored.current.has('instructions')?
          {instructions:result.original}:{}),
      }));
      setAnalysis({...result,catalogueUnavailable:catalogue.status==='rejected'});
      setReturnToResult(false);
      setPage('result');
    } catch {
      setError('Analyse indisponible. Tu peux renseigner le formulaire.');
    } finally {
      lock.current=false;
      setActivity(null);
    }
  }

  function showResult() {
    Keyboard.dismiss();
    setError('');
    setPage('result');
  }

  function changeCategory(value,checked) {
    const categories=checked?form.categories.filter(item=>item!==value)
      :value==='PHYSIO'?[value]:[...form.categories.filter(item=>item!=='PHYSIO'),value];
    change('categories',categories);
  }

  async function save() {
    if(lock.current)return;
    if(!form.name?.trim()){setError('Renseigne le nom du mouvement.');return;}
    lock.current=true;
    setActivity('save');
    Keyboard.dismiss();
    setError('');
    try {
      pendingId.current??=uuid.v4();
      const saved=await savePersonalRoutineExercise(form,{id:pendingId.current,expectedOwner:ownerId,expectedVersion:initial?.updated_at});
      onSaved(saved);
    } catch (problem) {
      setError(problem instanceof Error?problem.message:'Impossible d’enregistrer l’exercice. Réessaie.');
    } finally {
      lock.current=false;
      setActivity(null);
    }
  }

  const field=(key,label,placeholder,{multiline=false,maxLength=200}={})=><View style={s.group}>
    <Text style={s.label}>{label}</Text>
    <TextInput value={form[key]??''} accessibilityLabel={label} onChangeText={value=>change(key,value)}
      editable={!busy} placeholder={placeholder} placeholderTextColor={c.textSecondary}
      maxLength={maxLength} multiline={multiline} style={[s.input,multiline&&s.multiline]}/>
  </View>;

  const close=()=>{
    if(lock.current)return;
    if(page==='official'||page==='form'&&editingResult){showResult();return;}
    if(resultPage){setPage('form');setReturnToResult(false);setError('');return;}
    onClose();
  };
  function chooseOfficial() {
    if(!suggestion)return;
    try{onSelectOfficial(suggestion);}
    catch(problem){setPage('result');setError(problem.message);}
  }
  const suggestionIssue=suggestion?officialIssue?.(suggestion):null;
  const source=key=>authored.current.has(key)?'manual':analysis?.fields[key]?.source;
  const screen=page==='official'&&suggestion?
    <ExerciseDetail key={suggestion.id} embedded exercise={suggestion} colors={c} isDark={isDark} onClose={close}
      closeLabel="Retour à ton exercice" onSelect={chooseOfficial} selectLabel="Ajouter l’exercice officiel"
      selectDisabled={Boolean(suggestionIssue)} selectHint={suggestionIssue}/>:
  <SafeAreaView style={s.screen}>
    <StatusBar style={isDark?'light':'dark'}/>
    <View style={s.header}>
      <Pressable accessibilityRole="button" accessibilityLabel="Retour" onPress={close} disabled={busy} style={s.icon}>
        <Ionicons name="arrow-back" size={23} color={c.text}/>
      </Pressable>
      <View style={{flex:1,minWidth:0}}>
        <Text style={s.kicker}>MES ROUTINES</Text>
        <Text accessibilityRole="header" style={s.heading}>{resultPage?'TON EXERCICE':editing?'MODIFIER L’EXERCICE':'EXERCICE PERSONNEL'}</Text>
      </View>
    </View>
    <KeyboardAvoidingView style={{flex:1}} behavior={Platform.OS==='ios'?'padding':undefined}>
      <ScrollView key={resultPage?'result':'form'} contentContainerStyle={s.content} keyboardShouldPersistTaps="handled">
        {resultPage?<PersonalRoutineExerciseResult colors={c} s={s} analysis={analysis} form={form} equipmentName={equipmentName}
          source={source} suggestion={suggestion} onDetail={()=>setPage('official')}
          onEdit={()=>{setError('');setReturnToResult(true);setPage('form');}} busy={busy}/>:<>
        {!editing&&!editingResult?<><View style={s.panel}>
          {field('original_description','Décris ton exercice','Ex. Abduction de hanche debout avec élastique',{multiline:true,maxLength:PERSONAL_EXERCISE_TEXT_LIMIT})}
          <Pressable accessibilityRole="button" accessibilityState={{disabled:busy||!form.original_description.trim()}}
            onPress={analyze} disabled={busy||!form.original_description.trim()}
            style={[s.choice,{alignItems:'center',flexDirection:'row',gap:7,opacity:busy||!form.original_description.trim()?0.6:1}]}>
            {activity==='analysis'?<ActivityIndicator color={c.accent}/>:<Ionicons name="search-outline" size={17} color={c.accent} accessible={false}/>}
            <Text style={s.label}>Analyser mon exercice</Text>
          </Pressable>
        </View><View style={s.separator}><View style={s.rule}/><Text style={s.muted}>Ou crée-le manuellement</Text><View style={s.rule}/></View></>:null}
        <View style={s.panel}>
          {field('name','Nom du mouvement','Nom de ton exercice')}
          <ExerciseChoices label="Catégories" options={Object.entries(ROUTINE_CATEGORIES)} selected={form.categories} onChange={changeCategory} multiple s={s} disabled={busy}/>
          <ExerciseChoices label="Type d’effort" options={Object.entries(PERSONAL_EXERCISE_TRACKING)} selected={[form.tracking_mode]}
            onChange={(value,checked)=>change('tracking_mode',checked?null:value)} s={s} disabled={busy}/>
          <ExerciseChoices label="Latéralité" options={Object.entries(PERSONAL_EXERCISE_SIDES)} selected={[form.movement_side]}
            onChange={(value,checked)=>change('movement_side',checked?null:value)} s={s} disabled={busy}/>
        </View>
        <View style={s.panel}>
          <Text accessibilityRole="header" style={s.section}>Informations complémentaires</Text>
          <ExerciseChoices label="Zone de travail" options={pickerZones.map(({key,label})=>[key,label])} selected={[form.body_region]}
            onChange={(value,checked)=>change('body_region',checked?null:value)} s={s} disabled={busy}/>
          <Pressable accessibilityRole="button" accessibilityState={{expanded:equipmentOpen}} accessibilityLabel="Matériel"
            onPress={()=>showEquipment(value=>!value)} disabled={busy} style={s.equipment}>
            <View style={{flex:1,gap:3}}>
              <Text style={s.label}>Matériel</Text>
              <Text style={s.muted}>{equipmentName??'Choisir le matériel'}</Text>
            </View>
            <Ionicons name={equipmentOpen?'chevron-up':'chevron-down'} size={18} color={c.textSecondary}/>
          </Pressable>
          {equipmentOpen?<View style={s.group}>
            {equipmentError?<Pressable accessibilityRole="button" onPress={()=>retryEquipment(tryNumber=>tryNumber+1)} style={s.equipment}>
              <Text style={s.label}>Matériel indisponible · Réessayer</Text>
            </Pressable>:!equipment?<ActivityIndicator accessibilityLabel="Chargement du matériel" color={c.accent}/>:<>
              <TextInput value={equipmentSearch} onChangeText={setEquipmentSearch} editable={!busy} placeholder="Rechercher un matériel"
                placeholderTextColor={c.textSecondary} accessibilityLabel="Rechercher un matériel" style={s.input}/>
              <ExerciseChoices label="Matériel disponible" options={[[null,'Non renseigné'],...filteredEquipment.map(item=>[item.id,item.name])]}
                selected={[form.equipment_id]} onChange={value=>{change('equipment_id',value);showEquipment(false);}} s={s} disabled={busy}/>
            </>}
          </View>:null}
          {field('instructions','Consignes personnelles','Tes repères pour exécuter le mouvement',{multiline:true,maxLength:PERSONAL_EXERCISE_TEXT_LIMIT})}
          {(editing||editingResult)&&form.original_description?<View style={s.group}><Text style={s.label}>Description originale</Text><Text style={s.muted}>{form.original_description}</Text></View>:null}
        </View>
        </>}
      </ScrollView>
      <View style={s.footer}>
        {compatibility?<Text style={s.muted}>{compatibility}</Text>:null}
        {error?<Text accessibilityRole="alert" style={s.error}>{error}</Text>:null}
        {resultPage?<Text style={s.muted}>Cet exercice est privé.</Text>:null}
        <Pressable accessibilityRole="button" accessibilityState={{disabled:busy}} onPress={editingResult&&!resultPage?showResult:save} disabled={busy}
          style={[s.primary,activity==='analysis'&&{opacity:.55}]}>
          {activity==='save'?<ActivityIndicator accessibilityLabel="Enregistrement" color={c.textOnAccent}/>:<Text style={s.onAccent}>
            {editing?'Enregistrer':resultPage?(compatibility?'Confirmer et enregistrer':'Confirmer et ajouter'):
              editingResult?'Revenir au résultat':compatibility?'Créer dans Mes exercices':'Créer et ajouter'}
          </Text>}
        </Pressable>
      </View>
    </KeyboardAvoidingView>
  </SafeAreaView>;
  return embedded?screen:<Modal visible animationType="slide" presentationStyle="fullScreen" onRequestClose={close}>{screen}</Modal>;
}

function styles(c) {
  const label={fontFamily:fontFamilies.semiBold,fontSize:13,color:c.text};
  return StyleSheet.create({
    screen:{flex:1,backgroundColor:c.background},
    header:{width:'100%',maxWidth:820,alignSelf:'center',flexDirection:'row',alignItems:'center',gap:9,paddingHorizontal:14,paddingVertical:9},
    heading:{fontFamily:fontFamilies.display,fontSize:30,lineHeight:34,color:c.text},
    kicker:{fontFamily:fontFamilies.bold,fontSize:10,letterSpacing:0.6,color:c.textSecondary},
    icon:{width:44,minHeight:44,borderWidth:1,borderColor:c.border,borderRadius:10,backgroundColor:c.surface,alignItems:'center',justifyContent:'center'},
    content:{width:'100%',maxWidth:820,alignSelf:'center',paddingHorizontal:14,paddingBottom:16,gap:12},
    panel:{gap:14,borderWidth:1,borderColor:c.border,borderRadius:12,padding:12,backgroundColor:c.surface},
    group:{gap:7},
    separator:{flexDirection:'row',alignItems:'center',gap:9},
    rule:{flex:1,height:StyleSheet.hairlineWidth,backgroundColor:c.borderStrong},
    label,
    section:{...label,fontSize:16},
    muted:{fontFamily:fontFamilies.regular,fontSize:12,lineHeight:17,color:c.textSecondary},
    error:{fontFamily:fontFamilies.semiBold,fontSize:13,color:c.error},
    input:{minHeight:46,borderWidth:1,borderColor:c.borderStrong,borderRadius:9,paddingHorizontal:10,paddingVertical:9,backgroundColor:c.background,fontFamily:fontFamilies.regular,fontSize:15,color:c.text},
    multiline:{minHeight:86,textAlignVertical:'top'},
    choices:{flexDirection:'row',flexWrap:'wrap',gap:6},
    choice:{minHeight:44,justifyContent:'center',paddingHorizontal:10,borderRadius:8,borderWidth:1,borderColor:c.border,backgroundColor:c.surfacePressed},
    equipment:{minHeight:44,flexDirection:'row',alignItems:'center',gap:8},
    active:{backgroundColor:c.accent,borderColor:c.accent},
    onAccent:{...label,color:c.textOnAccent},
    footer:{width:'100%',maxWidth:820,alignSelf:'center',paddingHorizontal:14,paddingVertical:9,gap:7,borderTopWidth:1,borderTopColor:c.border,backgroundColor:c.background},
    primary:{minHeight:46,backgroundColor:c.accent,borderRadius:10,alignItems:'center',justifyContent:'center',paddingHorizontal:8},
  });
}
