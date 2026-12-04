import {Ionicons} from '@expo/vector-icons';
import {Pressable,StyleSheet,Text,View} from 'react-native';
import ExerciseArtwork from '../exercises/ExerciseArtwork';
import ExerciseName from '../exercises/ExerciseName';
import {fontFamilies} from '../../constants/typography';
import {PERSONAL_EXERCISE_SIDES,PERSONAL_EXERCISE_TRACKING,ROUTINE_CATEGORIES} from '../../services/routineContract';
import {exerciseRegionLabel} from '../../utils/exerciseCatalogue';

const origins = {explicit:'Dans ta description',suggested:'Proposé',context:'Contexte de ta routine',manual:'Renseigné par toi'};

export default function PersonalRoutineExerciseResult({colors:c,s,analysis,form,source,equipmentName,suggestion,onDetail,onEdit,busy}) {
  const tiles=[
    ['categories','Catégories','grid-outline',form.categories.map(key=>ROUTINE_CATEGORIES[key]).join(' · ')],
    ['body_region','Zone de travail','body-outline',exerciseRegionLabel(form.body_region)],
    ['equipment_id','Matériel','barbell-outline',form.equipment_id==='E00'?'Poids du corps':equipmentName],
    ['movement_side','Latéralité','swap-horizontal-outline',PERSONAL_EXERCISE_SIDES[form.movement_side]],
    ['tracking_mode','Type d’effort','timer-outline',PERSONAL_EXERCISE_TRACKING[form.tracking_mode]],
  ];
  const valueStyle={fontFamily:fontFamilies.bold,fontSize:15,lineHeight:20,color:c.text};
  return <>
    <View style={[s.panel,{backgroundColor:c.accent,borderColor:c.accent,gap:9}]}>
      <Text accessibilityRole="header" style={[s.onAccent,{fontSize:16}]}>Voici ce que nous avons compris</Text>
      <Text style={{fontFamily:fontFamilies.regular,fontSize:14,lineHeight:20,color:c.textOnAccent}}>{analysis.original}</Text>
    </View>
    <View style={{gap:5,paddingHorizontal:2,paddingVertical:3}}>
      <Text style={s.muted}>Nom du mouvement</Text>
      <Text accessibilityRole="header" style={[valueStyle,{fontSize:24,lineHeight:29}]}>{form.name||'À renseigner'}</Text>
    </View>
    <View style={styles.grid}>
      {tiles.map(([key,label,icon,value])=><View key={key} style={[s.panel,styles.tile]}>
        <View style={styles.iconLabel}>
          <Ionicons name={icon} size={19} color={c.accent} accessible={false}/>
          <Text style={[s.muted,{flex:1}]}>{label}</Text>
        </View>
        <Text style={value?valueStyle:s.muted}>{value||'Non renseigné'}</Text>
        {value&&origins[source(key)]?<Text style={s.muted}>{origins[source(key)]}</Text>:null}
      </View>)}
    </View>
    {analysis.catalogueUnavailable?<Text style={s.muted}>Catalogue indisponible. Tu peux compléter et créer ton exercice.</Text>:null}
    {suggestion?<View style={[s.panel,{gap:8}]}>
      <Text accessibilityRole="header" style={s.section}>Cet exercice pourrait te convenir</Text>
      <Pressable accessibilityRole="button" accessibilityLabel={'Voir la fiche de '+suggestion.name} onPress={onDetail}
        disabled={busy} style={styles.suggestion}>
        <ExerciseArtwork size={48} colors={c} imagePath={suggestion.imagePath}/>
        <View style={{flex:1,minWidth:0,gap:3}}>
          <ExerciseName exercise={suggestion} bilingualPrimary="fr" style={s.label}/>
          <Text style={s.muted}>Voir la fiche</Text>
        </View>
        <Ionicons name="chevron-forward" size={18} color={c.textSecondary} accessible={false}/>
      </Pressable>
    </View>:null}
    <Pressable accessibilityRole="button" accessibilityLabel="Ajouter ou modifier des informations" onPress={onEdit} disabled={busy}
      style={[s.choice,{alignItems:'center',flexDirection:'row',gap:7,paddingVertical:8}]}>
      <Ionicons name="create-outline" size={17} color={c.accent} accessible={false}/>
      <Text style={s.label}>Ajouter ou modifier des informations</Text>
    </Pressable>
  </>;
}

const styles=StyleSheet.create({
  grid:{flexDirection:'row',flexWrap:'wrap',gap:8},
  tile:{width:'48%',flexGrow:1,minWidth:0,gap:5,padding:10},
  iconLabel:{flexDirection:'row',alignItems:'center',gap:6},
  suggestion:{flexDirection:'row',alignItems:'center',gap:10,minHeight:48},
});
