import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { Image, Pressable, ScrollView, StyleSheet, Text, View, useWindowDimensions } from 'react-native';
import { Image as AnimatedImage } from 'expo-image';
import { Ionicons } from '@expo/vector-icons';
import { fontFamilies } from '../../constants/typography';

// A paged gallery: approved motion demos followed by the static positions.
// The same component is used in the exercise card and its enlarged viewer.
export default function ExerciseArtworkGallery({frames, name, colors, expanded=false, initialIndex=0, onOpen, onVisibleFrameChange, maxHeight=340, paused=false, reducedMotion=false, hideUnavailable=false}) {
  const windowSize=useWindowDimensions();
  const fallbackWidth=Math.max(1,expanded?windowSize.width:Math.min(788,windowSize.width-32));
  const [size,setSize]=useState(null);
  const width=size?.width||fallbackWidth;
  const height=expanded?(size?.height||Math.max(1,windowSize.height-150)):Math.min(maxHeight,width*9/16);
  const first=Math.max(0,Math.min(frames.length-1,initialIndex));
  const [index,setIndex]=useState(first);
  const active=useRef(first), scroll=useRef(null), alignedWidth=useRef(0);
  const [availability,setAvailability]=useState({});
  const {uri:visibleUri,character:visibleCharacter}=frames[index]??{};
  const visibleAvailability=visibleUri?(availability[visibleUri]??'pending'):'unavailable';
  useLayoutEffect(()=>{
    onVisibleFrameChange?.({uri:visibleUri,character:visibleCharacter,availability:visibleAvailability});
  },[visibleUri,visibleCharacter,visibleAvailability,onVisibleFrameChange]);
  const safeIndex=i=>Math.max(0,Math.min(frames.length-1,i));
  function updateIndex(i){const next=safeIndex(i);active.current=next;setIndex(next);}
  function align(){
    if(!scroll.current||alignedWidth.current===width)return;
    scroll.current.scrollTo({x:active.current*width,y:0,animated:false});
    alignedWidth.current=width;
  }
  useEffect(()=>{align();},[width]);
  function onLayout(event){
    const {width:w,height:h}=event.nativeEvent.layout;
    if(w>0&&(!expanded||h>0))setSize(prev=>prev?.width===w&&prev?.height===h?prev:{width:w,height:h});
  }
  function onScroll(event){
    const e=event.nativeEvent;
    const measured=e.layoutMeasurement?.width||width;
    if(measured>0&&Number.isFinite(e.contentOffset?.x))updateIndex(Math.round(e.contentOffset.x/measured));
  }
  function goTo(i){
    const next=safeIndex(i);
    // Let onScroll report the visible page as the animation moves between frames.
    if(scroll.current)scroll.current.scrollTo({x:next*width,y:0,animated:!reducedMotion});
    if(!scroll.current||reducedMotion)updateIndex(next);
  }
  if(hideUnavailable&&frames.every(frame=>availability[frame.uri]==='unavailable'))return null;
  const muted=expanded?'#d4d7da':colors.textSecondary;
  const foreground=expanded?'#fff':colors.text;
  const placeholder=<View style={styles.placeholder}><Ionicons name="image-outline" size={34} color={colors.textMuted}/><Text style={{color:muted,fontFamily:fontFamilies.medium,fontSize:12}}>Visuel non disponible</Text></View>;
  return <View style={[styles.root,expanded&&styles.expandedRoot]}>
    <View onLayout={onLayout} style={[styles.viewport,expanded?styles.expandedViewport:{height,backgroundColor:colors.surfaceElevated??colors.surface}]}>
      {frames.length===0?placeholder:<ScrollView ref={scroll} horizontal pagingEnabled nestedScrollEnabled directionalLockEnabled
        showsHorizontalScrollIndicator={false} scrollEnabled={frames.length>1}
        contentOffset={{x:first*width,y:0}} onContentSizeChange={align}
        onScroll={onScroll} onMomentumScrollEnd={onScroll} scrollEventThrottle={16}
        style={{flex:1}} accessibilityLabel="Galerie des illustrations">
        {frames.map((frame,i)=><View key={frame.key} style={{width,height,overflow:'hidden'}}>
          {availability[frame.uri]==='unavailable'?<View style={styles.placeholder}><Ionicons name="image-outline" size={34} color={muted}/><Text style={{color:muted,fontSize:12}}>Visuel non disponible</Text><Pressable accessibilityRole="button" onPress={()=>setAvailability(v=>({...v,[frame.uri]:'pending'}))} style={styles.retry}><Text style={{color:foreground,fontSize:13}}>Réessayer</Text></Pressable></View>
          :<Pressable disabled={expanded} accessibilityRole={expanded?undefined:'button'} accessibilityLabel={expanded?undefined:'Agrandir : '+name+' · '+frame.label} onPress={()=>onOpen?.(i)} style={styles.slide}>
            {frame.key==='animation' ? (
              i===index&&!paused&&!reducedMotion ? <AnimatedImage source={{uri:frame.uri}} contentFit="contain" autoplay style={styles.image}
                onLoad={()=>setAvailability(v=>({...v,[frame.uri]:'ready'}))}
                onError={()=>setAvailability(v=>({...v,[frame.uri]:'unavailable'}))}
                accessibilityLabel={'Animation de '+name}/> :
                <Image source={{uri:frame.posterUri}} resizeMode="contain" style={styles.image} accessible={false}
                  onError={reducedMotion?()=>setAvailability(v=>({...v,[frame.uri]:'unavailable'})):undefined}/>
            ) : <Image source={{uri:frame.uri}} resizeMode="contain" style={styles.image}
              onLoad={()=>setAvailability(v=>({...v,[frame.uri]:'ready'}))}
              onError={()=>setAvailability(v=>({...v,[frame.uri]:'unavailable'}))}
              accessibilityLabel={'Démonstration de '+name+(frames.length>1?' · '+frame.label:'')}/>} 
            {!expanded?<View pointerEvents="none" style={styles.enlarge}><Ionicons name="expand-outline" size={18} color="#fff"/></View>:null}
          </Pressable>}
        </View>)}
      </ScrollView>}
    </View>
    {frames.length>1?<View style={styles.indicators}>
      <Text style={{color:muted,fontSize:12,fontFamily:fontFamilies.medium}}>{frames[index]?.label} · {index+1}/{frames.length}</Text>
      <View style={styles.dots}>{frames.map((frame,i)=><Pressable key={frame.key} accessibilityRole="button" accessibilityLabel={frame.key==='animation'?'Afficher l’animation':'Afficher la position : '+frame.label} accessibilityState={{selected:i===index}} onPress={()=>goTo(i)} style={styles.dotTouch}><View style={[styles.dot,{backgroundColor:i===index?(expanded?'#fff':colors.accent):(expanded?'#63666a':colors.border),width:i===index?16:6}]}/></Pressable>)}</View>
    </View>:null}
  </View>;
}
const styles=StyleSheet.create({
 root:{gap:3},expandedRoot:{flex:1,paddingBottom:8},
 viewport:{width:'100%',borderRadius:12,overflow:'hidden'},
 expandedViewport:{flex:1,borderRadius:0,backgroundColor:'#101114'},
 slide:{flex:1,justifyContent:'center',alignItems:'center'},
 image:{width:'100%',height:'100%'},
 placeholder:{flex:1,alignItems:'center',justifyContent:'center',gap:9},
 retry:{minHeight:44,justifyContent:'center'},
 enlarge:{position:'absolute',right:9,top:9,width:32,height:32,borderRadius:16,backgroundColor:'rgba(0,0,0,.62)',alignItems:'center',justifyContent:'center'},
 indicators:{alignItems:'center',gap:0,paddingTop:4},
 dots:{flexDirection:'row',justifyContent:'center'},
 dotTouch:{width:32,height:32,alignItems:'center',justifyContent:'center'},
 dot:{height:6,borderRadius:4},
});
