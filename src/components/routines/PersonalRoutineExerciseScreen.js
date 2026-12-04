import {Ionicons} from '@expo/vector-icons';
import {StatusBar} from 'expo-status-bar';
import {uuid} from 'expo-modules-core';
import {useEffect,useRef,useState} from 'react';
import {ActivityIndicator,KeyboardAvoidingView,Modal,Platform,Pressable,ScrollView,StyleSheet,Text,TextInput,View} from 'react-native';
import {SafeAreaView} from 'react-native-safe-area-context';
import {fontFamilies} from '../../constants/typography';
import {getEquipmentCatalog} from '../../services/equipmentService';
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

export default function PersonalRoutineExerciseScreen({colors:c,isDark,ownerId,category,mechanic,initial,capacityIssue,onSaved,onClose,embedded=false,externalLock}) {
  const [form,setForm]=useState(()=>({...emptyForm,...initial}));
  const [error,setError]=useState('');
  const [busy,setBusy]=useState(false);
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
  const compatibility=editing?'':personalRoutineExerciseIssue(form,category,mechanic)||capacityIssue;
  const equipmentName=equipment?.find(item=>item.id===form.equipment_id)?.name
    ?? (initial?.equipment_id===form.equipment_id?initial?.equipment?.name:null);
  const filteredEquipment=(equipment??[]).filter(item=>normalizeExerciseSearch(item.name).includes(normalizeExerciseSearch(equipmentSearch)));

  useEffect(()=>{
    if(!equipmentOpen||equipment)return;
    let active=true;
    setEquipmentError(false);
    getEquipmentCatalog().then(rows=>{if(active)setEquipment(rows);})
      .catch(()=>{if(active)setEquipmentError(true);});
    return ()=>{active=false;};
  },[equipment,equipmentOpen,equipmentRetry]);

  function change(key,value) {
    setError('');
    setForm(previous=>({...previous,[key]:value}));
  }

  function changeCategory(value,checked) {
    const categories=checked?form.categories.filter(item=>item!==value)
      :value==='PHYSIO'?[value]:[...form.categories.filter(item=>item!=='PHYSIO'),value];
    change('categories',categories);
  }

  async function save() {
    if(lock.current)return;
    if(!form.name.trim()){setError('Renseigne le nom du mouvement.');return;}
    lock.current=true;
    setBusy(true);
    setError('');
    try {
      pendingId.current??=uuid.v4();
      const saved=await savePersonalRoutineExercise(form,{id:pendingId.current,expectedOwner:ownerId,expectedVersion:initial?.updated_at});
      onSaved(saved);
    } catch (problem) {
      setError(problem instanceof Error?problem.message:'Impossible d’enregistrer l’exercice. Réessaie.');
    } finally {
      lock.current=false;
      setBusy(false);
    }
  }

  const field=(key,label,placeholder,{multiline=false,maxLength=200}={})=><View style={s.group}>
    <Text style={s.label}>{label}</Text>
    <TextInput value={form[key]??''} accessibilityLabel={label} onChangeText={value=>change(key,value)}
      editable={!busy} placeholder={placeholder} placeholderTextColor={c.textSecondary}
      maxLength={maxLength} multiline={multiline} style={[s.input,multiline&&s.multiline]}/>
  </View>;

  const close=()=>{if(!lock.current)onClose();};
  const screen=<SafeAreaView style={s.screen}>
    <StatusBar style={isDark?'light':'dark'}/>
    <View style={s.header}>
      <Pressable accessibilityRole="button" accessibilityLabel="Retour" onPress={close} disabled={busy} style={s.icon}>
        <Ionicons name="arrow-back" size={23} color={c.text}/>
      </Pressable>
      <View style={{flex:1,minWidth:0}}>
        <Text style={s.kicker}>MES ROUTINES</Text>
        <Text accessibilityRole="header" style={s.heading}>{editing?'MODIFIER L’EXERCICE':'EXERCICE PERSONNEL'}</Text>
      </View>
    </View>
    <KeyboardAvoidingView style={{flex:1}} behavior={Platform.OS==='ios'?'padding':undefined}>
      <ScrollView contentContainerStyle={s.content} keyboardShouldPersistTaps="handled">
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
        </View>
      </ScrollView>
      <View style={s.footer}>
        {compatibility?<Text style={s.muted}>{compatibility}</Text>:null}
        {error?<Text accessibilityRole="alert" style={s.error}>{error}</Text>:null}
        <Pressable accessibilityRole="button" accessibilityState={{disabled:busy}} onPress={save} disabled={busy} style={s.primary}>
          {busy?<ActivityIndicator accessibilityLabel="Enregistrement" color={c.textOnAccent}/>:<Text style={s.onAccent}>
            {editing?'Enregistrer':compatibility?'Créer dans Mes exercices':'Créer et ajouter'}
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
