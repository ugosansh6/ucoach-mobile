import {Ionicons} from '@expo/vector-icons';
import {useRef,useState} from 'react';
import {ActivityIndicator,Pressable,Text,TextInput,View} from 'react-native';
import ExerciseArtwork from '../exercises/ExerciseArtwork';
import {ROUTINE_CATEGORIES} from '../../services/routineContract';
import {exerciseRegionLabel} from '../../utils/exerciseCatalogue';
import {exerciseSearchMatches,normalizeExerciseSearch} from '../../utils/exerciseNames';

function matches(row,search){
  const metadata=[row.equipment?.name,exerciseRegionLabel(row.body_region),...row.categories.map(key=>ROUTINE_CATEGORIES[key])];
  return exerciseSearchMatches(row,search)||metadata.some(label=>normalizeExerciseSearch(label).includes(normalizeExerciseSearch(search)));
}

export default function PersonalRoutineExerciseLibrary({colors:c,s,library,search,onSearch,selected,onToggle,toggleIssue,onEdit,onArchive,onRetry}){
  const [armed,setArmed]=useState(null);
  const [archiving,setArchiving]=useState(false);
  const [error,setError]=useState(false);
  const lock=useRef(false);
  const rows=library.loading?[]:(library.rows??[]).filter(row=>matches(row,search));

  async function archive(row){
    if(lock.current)return;
    lock.current=true;
    setArchiving(true);
    setError(false);
    try{await onArchive(row);setArmed(null);}
    catch{setError(true);}
    finally{lock.current=false;setArchiving(false);}
  }

  return <>
    <View style={s.search}>
      <Ionicons name="search-outline" size={20} color={c.textSecondary} accessible={false}/>
      <TextInput value={search} onChangeText={onSearch} placeholder="Rechercher dans Mes exercices" placeholderTextColor={c.textSecondary}
        accessibilityLabel="Rechercher dans Mes exercices" style={s.input}/>
    </View>
    {library.loading?<ActivityIndicator accessibilityLabel="Chargement de Mes exercices" color={c.accent}/>:null}
    {library.error?<Pressable accessibilityRole="button" onPress={onRetry} style={s.panel}><Text style={s.label}>Mes exercices indisponibles · Réessayer</Text></Pressable>:null}
    {!library.loading&&!library.error&&!rows.length?<Text style={s.muted}>{search.trim()?'Aucun exercice ne correspond à la recherche.':'Tu n’as pas encore créé d’exercice personnel.'}</Text>:null}
    {rows.map(row=>{
      const checked=selected.has(row.id);
      const issue=toggleIssue(row);
      return <View key={row.id} style={[s.panel,checked&&s.selected]}>
        <View style={s.horizontal}>
          <ExerciseArtwork size={44} colors={c}/>
          <View style={{flex:1,minWidth:0,gap:3}}>
            <Text style={s.label}>{row.name}</Text>
            <Text style={s.muted}>{['Personnel',row.equipment?.name,exerciseRegionLabel(row.body_region)].filter(Boolean).join(' · ')}</Text>
          </View>
          <Pressable accessibilityRole="checkbox" accessibilityLabel={row.name+(checked?' · Retirer de la sélection':' · Sélectionner')}
            accessibilityState={{checked,disabled:Boolean(issue)}} disabled={Boolean(issue)} onPress={()=>onToggle(row)} style={s.selectTouch}>
            <View style={[s.select,checked&&s.active,issue&&{opacity:.45}]}>
              <Ionicons name={checked?'checkmark':'add'} size={22} color={checked?c.textOnAccent:c.text}/>
            </View>
          </Pressable>
        </View>
        {issue?<Text style={s.muted}>{issue}</Text>:null}
        {armed===row.id?<View style={{gap:5}}>
          <Text style={s.label}>Archiver cet exercice ?</Text>
          <Text style={s.muted}>Il restera dans les routines déjà enregistrées.</Text>
          {error?<Text accessibilityRole="alert" style={s.muted}>Archivage impossible. Réessaie ou recharge tes exercices.</Text>:null}
          <View style={s.chips}>
            <Pressable accessibilityRole="button" onPress={()=>archive(row)} disabled={archiving} style={s.chip}>
              <Text style={[s.label,{color:c.error}]}>{archiving?'Archivage…':'Confirmer l’archivage'}</Text>
            </Pressable>
            <Pressable accessibilityRole="button" onPress={()=>setArmed(null)} disabled={archiving} style={s.chip}><Text style={s.label}>Annuler</Text></Pressable>
            {error?<Pressable accessibilityRole="button" onPress={()=>{setArmed(null);onRetry();}} style={s.chip}><Text style={s.label}>Recharger</Text></Pressable>:null}
          </View>
        </View>:<View style={s.chips}>
          <Pressable accessibilityRole="button" accessibilityLabel={'Modifier '+row.name} onPress={()=>onEdit(row)} style={s.chip}>
            <Ionicons name="create-outline" size={17} color={c.text} accessible={false}/><Text style={s.label}>Modifier</Text>
          </Pressable>
          <Pressable accessibilityRole="button" accessibilityLabel={'Archiver '+row.name} onPress={()=>{setError(false);setArmed(row.id);}} style={s.chip}>
            <Ionicons name="archive-outline" size={17} color={c.text} accessible={false}/><Text style={s.label}>Archiver</Text>
          </Pressable>
        </View>}
      </View>;
    })}
  </>;
}
