import {useMemo,useRef} from 'react';
import {View,Text,Pressable,PanResponder} from 'react-native';
import {Ionicons} from '@expo/vector-icons';
import {fontFamilies} from '../../constants/typography';
import Svg,{Circle,Rect,Path,Text as SvgText} from 'react-native-svg';
import {intervalFormatPreview} from '../routines/routineFormatPreview';

export const routineMechanicCards=[
 {key:'SETS_REPS',title:'SÉRIES & MAINTIEN',icon:'layers-outline',description:'Réalise chaque exercice série après série, en répétitions ou en maintien chronométré.'},
 {key:'CIRCUIT',title:'CIRCUIT',icon:'repeat-outline',description:'Enchaîne plusieurs exercices, puis répète l’ensemble sur plusieurs tours.'},
 {key:'HIIT',title:'INTERVALLES',icon:'timer-outline',description:'Alterne des temps d’effort et de récupération que tu définis.'},
 {key:'TABATA',title:'TABATA',icon:'flash-outline',description:'8 cycles de 20 secondes d’effort et 10 secondes de récupération. Un bloc dure 4 minutes.'},
];
const compactDescriptions={SETS_REPS:'Travaille chaque exercice série après série.',CIRCUIT:'Enchaîne les exercices sur plusieurs tours.',HIIT:'Alterne effort et récupération à ton rythme.',TABATA:'8 cycles · 4 min par bloc.'};
// Decorative signatures: the detailed teaching diagram below remains authoritative.
export function MechanicSignature({mechanic,colors:c,compact=false}){
 const effort=c.secondaryAccent,rest=c.accent;
 if(!['SETS_REPS','STRENGTH','CIRCUIT','HIIT','TABATA','AMRAP'].includes(mechanic))return null;
 return <View accessible={false} importantForAccessibility="no-hide-descendants" aria-hidden={true} style={{alignSelf:'center',height:compact?45:58,width:compact?78:140}}>
  <Svg viewBox="0 0 140 76" width="100%" height="100%">
   {mechanic==='AMRAP'?<AmrapSignature effort={effort} foreground={c.text}/>:
    mechanic==='SETS_REPS'||mechanic==='STRENGTH'?[0,1].flatMap(row=>[0,1,2].map(col=><Rect key={row+'-'+col} x={14+col*39} y={13+row*28} width={33} height={20} rx={5} fill={row===0&&col===0?effort:rest} opacity={row===0?1:0.45}/>)):
    mechanic==='CIRCUIT'?<>
     <Path d="M56 13 H95 Q113 13 113 31 V45 M100 58 H45 Q27 58 27 40 V29" fill="none" stroke={rest} strokeWidth={2.5} strokeLinecap="round"/>
     <Path d="M106 39 L113 46 L120 39 M20 36 L27 29 L34 36" fill="none" stroke={rest} strokeWidth={2.5} strokeLinecap="round" strokeLinejoin="round"/>
     <Rect x={20} y={5} width={30} height={20} rx={5} fill={effort}/>
     <Rect x={98} y={49} width={30} height={20} rx={5} fill={rest}/>
     <Rect x={56} y={49} width={30} height={20} rx={5} fill={rest} opacity={0.6}/>
    </>:mechanic==='HIIT'?[0,1,2].map(i=><IntervalSignatureCycle key={i} x={7+i*44} effort={effort} rest={rest}/>):
    mechanic==='TABATA'?Array.from({length:8},(_,i)=><TabataSignatureCycle key={i} x={7+i*16} effort={effort} rest={rest}/>):null}
  </Svg>
 </View>;
}
function AmrapSignature({effort,foreground}){
 return <>
  <Circle cx={62} cy={38} r={15} stroke={foreground} strokeWidth={3} fill="none"/>
  <Path d="M62 28 V38 L68 42" fill="none" stroke={foreground} strokeWidth={3} strokeLinecap="round" strokeLinejoin="round"/>
  <Path d="M85 21 A29 29 0 1 0 86 53 M76 21 H85 V12" fill="none" stroke={effort} strokeWidth={4} strokeLinecap="round" strokeLinejoin="round"/>
  <SvgText x={125} y={68} textAnchor="end" fontSize={15} fontWeight="700" fill={foreground}>MAX</SvgText>
 </>;
}
function IntervalSignatureCycle({x,effort,rest}){
 return <><Rect x={x} y={14} width={25} height={48} rx={4} fill={effort}/><Rect x={x+28} y={42} width={13} height={20} rx={3} fill={rest}/></>;
}
function TabataSignatureCycle({x,effort,rest}){
 return <><Rect x={x} y={10} width={10} height={33} rx={2} fill={effort}/><Rect x={x} y={46} width={10} height={16} rx={2} fill={rest}/></>;
}
export default function MechanicCarousel({items=routineMechanicCards,value,onChange,colors:c,disabled=false,compact=false,parameters}){
 const index=Math.max(0,items.findIndex(i=>i.key===value)),item=items[index];
 const current=useRef(index),change=useRef(onChange),blocked=useRef(disabled),list=useRef(items);
 current.current=index;change.current=onChange;blocked.current=disabled;list.current=items;
 function move(delta){if(!blocked.current){const n=list.current.length;change.current(list.current[(current.current+delta+n)%n].key);}}
 const pan=useMemo(()=>PanResponder.create({onMoveShouldSetPanResponder:(_,g)=>Math.abs(g.dx)>12&&Math.abs(g.dx)>Math.abs(g.dy),onPanResponderRelease:(_,g)=>{if(Math.abs(g.dx)>=40)move(g.dx<0?1:-1);},onPanResponderTerminationRequest:()=>true}),[]);
 const muted={fontFamily:fontFamilies.medium,fontSize:12,lineHeight:17,color:c.textSecondary};
 const title={fontFamily:fontFamilies.display,fontSize:31,lineHeight:35,color:c.text,textAlign:'center'};
 const arrow={width:44,height:44,borderRadius:22,borderWidth:1,borderColor:c.border,alignItems:'center',justifyContent:'center'};
 const row={flexDirection:'row',alignItems:'center',gap:5};
 const preview=intervalFormatPreview(parameters);
 return <View style={{gap:compact?8:12}}>
  <View {...pan.panHandlers} style={{padding:compact?12:16,gap:compact?12:16,borderRadius:18,backgroundColor:c.surface,borderWidth:1,borderColor:c.border}}>
   <View style={{...row,justifyContent:compact?'flex-end':'space-between'}}>{!compact?<Text style={muted}>MÉCANIQUE</Text>:null}<Text style={muted}>{index+1} / {items.length}</Text></View>
   {compact?<View style={{gap:7}}>
    <MechanicSignature mechanic={item.key} colors={c}/>
    <View style={{...row,gap:2}}>
     <Pressable accessibilityRole="button" accessibilityLabel="Format précédent" disabled={disabled} onPress={()=>move(-1)} style={({pressed})=>({...arrow,borderWidth:0,opacity:disabled?0.4:pressed?0.65:1})}><Ionicons name="chevron-back" size={23} color={c.text}/></Pressable>
     <Text accessibilityRole="header" style={{flex:1,minWidth:0,fontFamily:fontFamilies.medium,fontSize:19,lineHeight:25,letterSpacing:0.3,color:c.text,textAlign:'center'}}>{item.title}</Text>
     <Pressable accessibilityRole="button" accessibilityLabel="Format suivant" disabled={disabled} onPress={()=>move(1)} style={({pressed})=>({...arrow,borderWidth:0,opacity:disabled?0.4:pressed?0.65:1})}><Ionicons name="chevron-forward" size={23} color={c.text}/></Pressable>
    </View>
    <View style={{alignSelf:'center',width:30,height:3,borderRadius:2,backgroundColor:c.secondaryAccent}}/>
   </View>:<View style={row}><Pressable accessibilityRole="button" accessibilityLabel="Format précédent" disabled={disabled} onPress={()=>move(-1)} style={arrow}><Ionicons name="chevron-back" size={23} color={c.text}/></Pressable><View style={{flex:1,minWidth:0,alignItems:'center',gap:12}}><View style={{width:66,height:66,borderRadius:18,backgroundColor:c.accentSoft,alignItems:'center',justifyContent:'center'}}><Ionicons name={item.icon} size={36} color={c.text}/></View><Text style={title}>{item.title}</Text></View><Pressable accessibilityRole="button" accessibilityLabel="Format suivant" disabled={disabled} onPress={()=>move(1)} style={arrow}><Ionicons name="chevron-forward" size={23} color={c.text}/></Pressable></View>}
   <Text style={{...muted,fontSize:14,lineHeight:21,textAlign:'center'}}>{compact?(compactDescriptions[item.key]??item.description):item.description}</Text>
   {compact?<View style={{gap:6,paddingTop:2}}>
    {item.key==='SETS_REPS'||item.key==='CIRCUIT'?[0,1].map(i=><View key={i} style={row}>
     <Text style={{...muted,width:46,fontSize:11}}>{item.key==='CIRCUIT'?'Tour '+(i+1):'Exo '+(i+1)}</Text>
     {[1,2,3].map(n=><View key={n} style={{flex:1,minHeight:22,borderRadius:4,backgroundColor:c.surfacePressed,alignItems:'center',justifyContent:'center'}}>
      <Text style={{...muted,fontSize:10}}>{item.key==='CIRCUIT'?'Exo '+n:'Série '+n}</Text>
     </View>)}
    </View>):<><View style={{...row,height:7,gap:3}}>
     {Array.from({length:item.key==='TABATA'?8:preview.visibleCycles},(_,i)=><View key={i} style={{flex:1,flexDirection:'row',gap:item.key==='TABATA'||preview.rest>0?1:0,height:'100%'}}>
      <View style={{flex:item.key==='TABATA'?20:preview.work,backgroundColor:c.accent,borderRadius:2}}/>
      {item.key==='TABATA'||preview.rest>0?<View style={{flex:item.key==='TABATA'?10:preview.rest,backgroundColor:c.borderStrong,borderRadius:2}}/>:null}
     </View>)}
    </View><View style={{...row,justifyContent:'center',flexWrap:'wrap',gap:9}}>
     <View style={{...row,gap:4}}><View style={{width:7,height:7,borderRadius:2,backgroundColor:c.accent}}/><Text style={{...muted,fontSize:11}}>{item.key==='TABATA'?'20 s effort':preview.configured?preview.work+' s effort':'Effort'}</Text></View>
     <View style={{...row,gap:4}}><View style={{width:7,height:7,borderRadius:2,backgroundColor:c.borderStrong}}/><Text style={{...muted,fontSize:11}}>{item.key==='TABATA'?'10 s repos':preview.configured?preview.rest+' s repos':'Repos'}</Text></View>
     {item.key!=='TABATA'?<Text style={{...muted,fontSize:11}}>{!preview.configured?'Exemple':preview.rounds===null?'Illustration':preview.rounds>8?'8 premiers tours':'× '+preview.rounds}</Text>:null}
    </View></>}
   </View>:<View style={{backgroundColor:c.background,borderRadius:12,padding:12,gap:9}}>
    {item.key==='SETS_REPS'||item.key==='CIRCUIT'?[0,1].map(i=><View key={i} style={row}><Text style={{...muted,width:56}}>{item.key==='CIRCUIT'?'Tour '+(i+1):'Exo '+(i+1)}</Text>{[1,2,3].map(n=><View key={n} style={{flex:1,minHeight:33,borderRadius:6,backgroundColor:c.accentSoft,alignItems:'center',justifyContent:'center'}}><Text style={{...muted,color:c.text,fontSize:10}}>{item.key==='CIRCUIT'?'Exo '+n:'Série '+n}</Text></View>)}</View>):<><View style={{...row,height:45,gap:3}}>{Array.from({length:item.key==='TABATA'?8:4},(_,i)=><View key={i} style={{flex:3,flexDirection:'row',gap:1,height:'100%'}}><View style={{flex:2,backgroundColor:c.secondaryAccent,borderRadius:3}}/><View style={{flex:1,backgroundColor:c.accent,borderRadius:3}}/></View>)}</View><Text style={{...muted,textAlign:'center'}}>{item.key==='TABATA'?'20 s effort · 10 s repos · 8 cycles':'Effort / récupération personnalisables'}</Text></>}
   </View>}
  </View>
  <View style={{...row,justifyContent:'center'}}>{items.map((x,i)=><Pressable key={x.key} accessibilityRole="button" accessibilityLabel={x.title} accessibilityState={{selected:i===index}} disabled={disabled} onPress={()=>onChange(x.key)} style={{width:34,height:30,alignItems:'center',justifyContent:'center'}}><View style={{width:i===index?24:8,height:8,borderRadius:4,backgroundColor:i===index?c.secondaryAccent:c.borderStrong}}/></Pressable>)}</View>
 </View>;
}
