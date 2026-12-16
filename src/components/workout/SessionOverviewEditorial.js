import {useEffect,useRef,useState} from 'react';
import {Animated,Image,Pressable,StyleSheet,Text,View} from 'react-native';
import {Ionicons} from '@expo/vector-icons';
import {LinearGradient} from 'expo-linear-gradient';
import {supabase} from '../../lib/supabase';
import {ENVIRONMENT_PHOTOS} from '../../utils/editorialPhotos';
import {briefingText,minutes,timelineFocusStyle} from '../../utils/sessionOverviewPresentation';

// Same reveal-aware RPC as the existing why sheet. No generation dependency.
export function useOverviewBriefing({enabled,sessionId,revision}){
 const [result,setResult]=useState(null),[retry,setRetry]=useState(0);
 const key=JSON.stringify([sessionId,revision,retry]);
 useEffect(()=>{if(!enabled||!sessionId)return;let live=true;setResult(null);
 (async()=>{try{const {data,error}=await supabase.rpc('w3_session_why_v1',{p_session_id:sessionId});if(error)throw error;if(live)setResult({key,text:briefingText(data)});}catch{if(live)setResult({key,failed:true});}})();
 return ()=>{live=false};},[enabled,sessionId,key]);
 const current=enabled&&result?.key===key?result:null;
 return {text:current?.text??'',loading:!!(enabled&&sessionId&&!current),failed:!!current?.failed,retry:()=>setRetry(x=>x+1)};
}
function CoachExcerpt({note,colors}){
 const [expanded,setExpanded]=useState(false),[full,setFull]=useState(0),[short,setShort]=useState(0);
 const overflow=short>0&&full>short+1;
 const style=[s.coachText,{color:colors.text}];
 return <Pressable disabled={!overflow} accessibilityRole={overflow?'button':undefined} accessibilityState={overflow?{expanded}:undefined} accessibilityLabel={overflow?(expanded?'Réduire':'Déplier')+' le mot du coach. '+note:undefined} onPress={()=>setExpanded(v=>!v)} style={s.coachRow}>
 <Text accessible={false} style={s.quote}>“</Text>
 <View style={s.coachCopy}>
 <View pointerEvents="none" accessible={false} accessibilityElementsHidden importantForAccessibility="no-hide-descendants" style={s.measure}><Text style={style} onLayout={e=>setFull(e.nativeEvent.layout.height)}>{note}</Text></View>
 <View pointerEvents="none" accessible={false} accessibilityElementsHidden importantForAccessibility="no-hide-descendants" style={s.measure}><Text style={style} numberOfLines={2} onLayout={e=>setShort(e.nativeEvent.layout.height)}>{note}</Text></View>
 <Text style={style} numberOfLines={expanded&&overflow?undefined:2} ellipsizeMode="tail">{note}</Text>
 </View><View style={s.chevron}>{overflow?<Ionicons name={expanded?'chevron-up':'chevron-down'} size={17} color={colors.textSecondary}/>:null}</View>
 </Pressable>;
}
export function SessionOverviewHero({colors,environment,location,duration,regions,equipment,briefing,onOpenWhy}){
 const photo=ENVIRONMENT_PHOTOS[environment],bg=colors.background;
 const [equipmentExpanded,setEquipmentExpanded]=useState(false);
 const equipmentLong=Boolean(equipment&&equipment.length>65);
 return <View style={s.heroGroup}>
 <View style={[s.hero,{backgroundColor:bg}]}>
 {photo?<View pointerEvents="none" accessible={false} style={s.photoLayer}>
 <Image source={photo} resizeMode="cover" style={s.photo} accessible={false}/>
 <LinearGradient colors={[bg+'A8',bg+'CC',bg+'A8']} locations={[0,.5,1]} start={{x:0,y:.5}} end={{x:1,y:.5}} style={StyleSheet.absoluteFill}/>
 <LinearGradient colors={[bg+'44',bg+'33',bg]} locations={[0,.55,1]} style={StyleSheet.absoluteFill}/>
 </View>:null}
 <View style={s.heroCopy}>
 <View style={s.metadata}>
 {duration!=null?<Text style={[s.heroTitle,{color:colors.text}]}>{minutes(duration).toUpperCase()}</Text>:null}
 {duration!=null&&location?<View style={[s.metaDivider,{backgroundColor:colors.borderStrong??colors.border}]}/>:null}
 {location?<Text style={[s.heroTitle,{color:colors.text}]}>{location.toUpperCase()}</Text>:null}
 </View>
 {regions?<Text style={[s.regions,{color:colors.text}]}>{regions}</Text>:null}
 {equipment?<Pressable disabled={!equipmentLong} accessibilityRole={equipmentLong?'button':undefined} accessibilityState={equipmentLong?{expanded:equipmentExpanded}:undefined} accessibilityLabel={equipmentLong?(equipmentExpanded?'Réduire':'Afficher')+' le matériel disponible : '+equipment:undefined} onPress={()=>setEquipmentExpanded(v=>!v)} style={s.equipmentRow}>
 <Text style={[s.equipment,{color:colors.text}]} numberOfLines={equipmentLong&&!equipmentExpanded?1:undefined}>{equipment==='Sans matériel'?equipment:'Matériel disponible : '+equipment}</Text>
 {equipmentLong?<Ionicons name={equipmentExpanded?'chevron-up':'chevron-down'} size={15} color={colors.textSecondary}/>:null}
 </Pressable>:null}
 </View></View>
 <View style={s.briefingCopy}>
 {briefing.text?<CoachExcerpt key={briefing.text} note={briefing.text} colors={colors}/>:briefing.loading?<View style={s.coachRow}><Text style={s.quote}>“</Text><Text style={[s.coachText,s.coachCopy,{color:colors.textSecondary}]}>Le coach prépare son explication…</Text></View>:briefing.failed?<Pressable onPress={briefing.retry} accessibilityRole="button" style={s.coachRow}><Text style={s.quote}>“</Text><Text style={[s.coachText,s.coachCopy,{color:colors.textSecondary}]}>Mot du coach indisponible. Réessayer</Text></Pressable>:typeof onOpenWhy==='function'?<Pressable onPress={onOpenWhy} accessibilityRole="button"><Text style={[s.coachText,{color:colors.textSecondary}]}>Pourquoi cette séance ?</Text></Pressable>:null}
 </View></View>;
}
function TimelineSegment({segment,selectedKey,known,colors,onSelect}){
 const target=timelineFocusStyle(segment.key,selectedKey);
 const height=useRef(new Animated.Value(target.height)).current;
 const opacity=useRef(new Animated.Value(target.opacity)).current;
 useEffect(()=>{
  const transition=Animated.parallel([
   Animated.timing(height,{toValue:target.height,duration:150,useNativeDriver:false}),
   Animated.timing(opacity,{toValue:target.opacity,duration:150,useNativeDriver:false}),
  ]);
  transition.start();return ()=>transition.stop();
 },[height,opacity,target.height,target.opacity]);
 const width=known?(segment.duration==null?{width:8}:{flex:segment.duration}):{flex:1};
 return <Pressable accessibilityRole="button" accessibilityState={{selected:segment.key===selectedKey}} accessibilityLabel={segment.title+' · '+(minutes(segment.duration)??'durée non renseignée')} onPress={()=>onSelect(segment.key)} hitSlop={{top:10,bottom:10,left:0,right:0}} style={[s.segmentTouch,width]}>
  <Animated.View pointerEvents="none" style={[s.segment,{height,opacity,backgroundColor:known&&segment.duration==null?(colors.borderStrong??colors.border):segment.color}]}/>
 </Pressable>;
}
export function SessionOverviewTimeline({segments,colors,selectedKey,onSelect}){
 if(!segments.length)return null;
 const known=segments.some(b=>b.duration!=null);
 return <View style={s.timeline} accessibilityLabel="Répartition des durées des blocs">{segments.map((b,i)=><TimelineSegment key={b.key+':'+i} segment={b} known={known} colors={colors} selectedKey={selectedKey} onSelect={onSelect}/>)}</View>;
}
const s=StyleSheet.create({
 heroGroup:{gap:4},hero:{position:'relative',overflow:'hidden',borderRadius:16,minHeight:108,justifyContent:'center'},
 photoLayer:{...StyleSheet.absoluteFillObject,overflow:'hidden'},photo:{width:'100%',height:'100%'},
 heroCopy:{paddingHorizontal:14,paddingVertical:18,gap:5,alignItems:'center',justifyContent:'center'},briefingCopy:{paddingHorizontal:10,paddingTop:5},
 metadata:{flexDirection:'row',flexWrap:'wrap',alignItems:'center',justifyContent:'center',columnGap:11,rowGap:3},
 heroTitle:{fontFamily:'BebasNeue_400Regular',fontSize:29,lineHeight:34,letterSpacing:.6,flexShrink:1,textAlign:'center'},
 metaDivider:{width:1,height:23},regions:{fontFamily:'Manrope_700Bold',fontSize:14,lineHeight:20,textAlign:'center'},equipmentRow:{flexDirection:'row',justifyContent:'center',alignItems:'center',gap:4,maxWidth:'100%',paddingVertical:4},equipment:{fontFamily:'Manrope_500Medium',fontSize:12,lineHeight:17,textAlign:'center',flexShrink:1},
 coachRow:{flexDirection:'row',alignItems:'flex-start',gap:7,paddingTop:2},
 quote:{fontFamily:'Manrope_800ExtraBold',fontSize:64,lineHeight:64,color:'#FF6B19',marginTop:-9,marginBottom:-19,includeFontPadding:false},
 coachCopy:{flex:1,minWidth:0,position:'relative'},coachText:{fontFamily:'Manrope_600SemiBold',fontSize:14,lineHeight:21},
 measure:{position:'absolute',top:0,left:0,right:0,opacity:0},chevron:{width:18,alignSelf:'center',alignItems:'center'},
 timeline:{flexDirection:'row',gap:3,height:20,alignItems:'center',marginTop:11,marginBottom:13},segmentTouch:{height:20,minWidth:3,justifyContent:'center'},segment:{width:'100%',borderRadius:3}
});

