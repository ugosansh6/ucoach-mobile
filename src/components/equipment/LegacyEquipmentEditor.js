import {Keyboard,Pressable,StyleSheet,Text,TextInput,View} from 'react-native';
import {Ionicons} from '@expo/vector-icons';
import {useUgerodTheme} from '../../contexts/UgerodThemeContext';
import {fontFamilies as fonts} from '../../constants/typography';
import {FIXED_LOAD_CAPABLE_IDS,ADJUSTABLE_LOAD_CAPABLE_IDS,QUANTITY_RELEVANT_IDS,RESISTANCE_EQUIPMENT_ID,BARBELL_EQUIPMENT_ID,RESISTANCE_OPTIONS,createInventoryRow,legacyRowsValid} from '../../utils/profileEquipmentLegacyDraft';

export default function LegacyEquipmentEditor({equipment,environment,rows,onChange,onCancel,onValidate}){
 const {colors:c}=useUgerodTheme();
 const id=equipment.id,first=rows[0],home=environment==='HOME';
 const bar=home&&id===BARBELL_EQUIPMENT_ID;
 const load=home&&FIXED_LOAD_CAPABLE_IDS.has(id);
 const resistance=home&&id===RESISTANCE_EQUIPMENT_ID;
 const qty=QUANTITY_RELEVANT_IDS.has(id)||rows.some(row=>Number(row.quantity)>1);
 const mode=first?.inventory_mode;
 const mixed=rows.some(row=>row.inventory_mode!==mode);
 const valid=rows.length>0&&legacyRowsValid(rows,environment);
 const patch=(key,values)=>onChange(rows.map(row=>row._localKey===key?{...row,...values}:row));
 const selectMode=next=>{
  if(!mixed&&next===mode)return;
  onChange([{...createInventoryRow(id,next),quantity:first?.quantity??1,notes:first?.notes??null}]);
 };
 const toggleResistance=value=>{
  const remaining=rows.filter(row=>row.resistance_label===value);
  if(remaining.length){
   const next=rows.filter(row=>row.resistance_label!==value);
   onChange(next.length?next:[{...createInventoryRow(id),notes:first?.notes??null}]);
  }else onChange([...rows.filter(row=>row.resistance_label),{...createInventoryRow(id),resistance_label:value,notes:first?.notes??null}]);
 };
 const label=(value)=> <Text style={[s.label,{color:c.textSecondary}]}>{value}</Text>;
 const tip=(value)=> <Text style={[s.tip,{color:c.textSecondary}]}>{value}</Text>;
 const chip=(title,selected,press,key=title)=> <Pressable key={key} accessibilityRole="button" accessibilityState={{selected}} onPress={press}
  style={[s.chip,{borderColor:selected?c.accent:c.border,backgroundColor:selected?c.accentSoft:c.surface}]}>
  <Text style={[s.copy,{color:c.text}]}>{title}</Text>{selected?<Ionicons name="checkmark" size={16} color={c.accent}/>:null}</Pressable>;
 const quantity=row=><View style={s.field}>{label('Quantité')}
  <View style={[s.counter,{borderColor:c.border}]}>
   <Pressable accessibilityRole="button" accessibilityLabel="Réduire la quantité" disabled={Number(row.quantity)<=1} onPress={()=>patch(row._localKey,{quantity:Math.max(1,Number(row.quantity)-1)})} style={s.counterButton}><Ionicons name="remove" color={c.text} size={20}/></Pressable>
   <Text style={[s.value,{color:c.text}]}>{row.quantity}</Text>
   <Pressable accessibilityRole="button" accessibilityLabel="Augmenter la quantité" onPress={()=>patch(row._localKey,{quantity:Math.max(1,Number(row.quantity)||1)+1})} style={s.counterButton}><Ionicons name="add" color={c.text} size={20}/></Pressable>
  </View></View>;
 const field=(row,name,title)=><View style={s.field}>{label(title)}<TextInput accessibilityLabel={title} value={String(row[name]??'')} onChangeText={value=>patch(row._localKey,{[name]:value})} keyboardType="decimal-pad" placeholder="—" placeholderTextColor={c.textMuted} style={[s.input,{color:c.text,borderColor:c.border,backgroundColor:c.surface}]}/></View>;
 if(!first)return null;
 return <View style={s.root}>
  {load?<><View style={s.chips}>{chip('Non renseignées',!mixed&&mode==='load_unknown',()=>selectMode('load_unknown'))}
   {!bar?chip('Charges fixes',!mixed&&mode==='fixed_load',()=>selectMode('fixed_load')):null}
   {ADJUSTABLE_LOAD_CAPABLE_IDS.has(id)?chip(bar?'Plage de charge':'Réglables',!mixed&&mode==='adjustable_load',()=>selectMode('adjustable_load')):null}</View>
   {mixed?tip('Plusieurs modes sont déjà enregistrés. Ils restent conservés tant que tu ne choisis pas un nouveau mode.'):null}
   {!mixed&&mode==='load_unknown'?<>{qty?quantity(first):null}{tip('Tu peux compléter ces charges plus tard.')}</>:null}
   {!mixed&&mode==='fixed_load'?<>
     {rows.map((row,index)=><View key={row._localKey} style={[s.group,{borderColor:c.border}]}>
       <View style={s.row}>{label('Charge '+(index+1))}{rows.length>1?<Pressable accessibilityRole="button" accessibilityLabel={'Retirer charge '+(index+1)} onPress={()=>onChange(rows.filter(x=>x._localKey!==row._localKey))} style={s.counterButton}><Ionicons name="trash-outline" color={c.secondaryAccent} size={19}/></Pressable>:null}</View>
       <View style={s.rowFields}>{quantity(row)}{field(row,'load_kg','Kg / unité')}</View>
     </View>)}
     {chip('Ajouter une charge',false,()=>onChange([...rows,createInventoryRow(id,'fixed_load')]))}
   </>:null}
   {!mixed&&mode==='adjustable_load'?<>
    {bar?tip('Format historique : poids total barre comprise et palier total. Le stock détaillé de disques sera disponible avec l’inventaire V2.'):null}
    {qty?quantity(first):null}
    <View style={s.rowFields}>{field(first,'min_load_kg',bar?'Min total (kg)':'Min (kg)')}{field(first,'max_load_kg',bar?'Max total (kg)':'Max (kg)')}{field(first,'increment_kg','Palier (kg)')}</View>
   </>:null}
  </>:resistance?<>{tip('Sélectionne les résistances connues. Aucune conversion en kilogrammes.')}
    <View style={s.chips}>{RESISTANCE_OPTIONS.map(o=>chip(o.value,rows.some(row=>row.resistance_label===o.value),()=>toggleResistance(o.value),o.value))}</View>
    {chip('Non renseignées',!rows.some(row=>row.resistance_label),()=>onChange([{...createInventoryRow(id),notes:first?.notes??null}]))}
  </>:qty?quantity(first):tip('Ce matériel est disponible dans ton inventaire.')}
  {!valid?tip('Complète les valeurs ou choisis les charges non renseignées.'):null}
  <Pressable accessibilityRole="button" disabled={!valid} onPress={()=>{Keyboard.dismiss();onValidate()}} style={[s.action,{backgroundColor:c.accent,opacity:valid?1:.45}]}><Text style={[s.actionText,{color:c.textOnAccent}]}>Valider les caractéristiques</Text></Pressable>
  <Pressable accessibilityRole="button" onPress={onCancel} style={[s.action,{borderWidth:1,borderColor:c.border}]}><Text style={[s.actionText,{color:c.text}]}>Annuler</Text></Pressable>
 </View>;
}
const s=StyleSheet.create({
 root:{gap:14,paddingBottom:16},copy:{fontFamily:fonts.medium,fontSize:13,lineHeight:19},label:{fontFamily:fonts.semiBold,fontSize:12,lineHeight:17},tip:{fontFamily:fonts.regular,fontSize:13,lineHeight:19},
 chips:{flexDirection:'row',flexWrap:'wrap',gap:7},chip:{minHeight:44,borderWidth:1,borderRadius:10,paddingHorizontal:10,paddingVertical:9,flexDirection:'row',alignItems:'center',gap:6},
 field:{flex:1,minWidth:0,gap:5},input:{minHeight:46,borderWidth:1,borderRadius:9,paddingHorizontal:8,fontFamily:fonts.medium,fontSize:15},
 row:{flexDirection:'row',alignItems:'center',justifyContent:'space-between'},rowFields:{flexDirection:'row',gap:8,alignItems:'flex-start'},
 group:{borderWidth:1,borderRadius:12,padding:10,gap:8},
 counter:{minHeight:46,borderWidth:1,borderRadius:9,flexDirection:'row',alignItems:'center',justifyContent:'space-between'},
 counterButton:{minWidth:36,minHeight:44,alignItems:'center',justifyContent:'center'},value:{fontFamily:fonts.bold,fontSize:14},
 action:{minHeight:52,borderRadius:12,alignItems:'center',justifyContent:'center',paddingHorizontal:10},actionText:{fontFamily:fonts.bold,fontSize:14},
});
