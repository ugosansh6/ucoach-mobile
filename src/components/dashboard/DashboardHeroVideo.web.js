import { useEffect, useRef, useState } from 'react';

// Only the current, visible panel is allowed to request or play media.
const BASE=(process.env.EXPO_PUBLIC_WEB_BASE_URL||'').replace(/\/$/,'');
const SOURCE=BASE+'/media/dashboard-coach-v1.mp4';

export default function DashboardHeroVideo({active,paused,onAvailable}){
 const host=useRef(null),video=useRef(null);
 const [eligible,setEligible]=useState(false);
 const [visible,setVisible]=useState(false);
 const [playing,setPlaying]=useState(false);
 const [failed,setFailed]=useState(false);

 useEffect(()=>{
   if(typeof window==='undefined'||typeof document==='undefined'||!window.IntersectionObserver||!window.matchMedia)return;
   const media=window.matchMedia('(prefers-reduced-motion: reduce)');
   const connection=window.navigator.connection;
   const update=()=>setEligible(!media.matches&&!connection?.saveData&&!document.hidden);
   update();
   media.addEventListener?.('change',update);
   connection?.addEventListener?.('change',update);
   document.addEventListener('visibilitychange',update);
   const observer=new window.IntersectionObserver(([entry])=>setVisible(Boolean(entry?.isIntersecting&&entry.intersectionRatio>=0.2)),{threshold:[0,0.2]});
   if(host.current)observer.observe(host.current);
   return ()=>{observer.disconnect();media.removeEventListener?.('change',update);connection?.removeEventListener?.('change',update);document.removeEventListener('visibilitychange',update);};
 },[]);
 const shouldPlay=active&&eligible&&visible&&!paused&&!failed;
 useEffect(()=>{
   if(!eligible||failed)onAvailable(false);
   else if(paused)onAvailable(true);
 },[eligible,failed,paused,onAvailable]);
 useEffect(()=>{
   setPlaying(false);
   if(!shouldPlay)return;
   const node=video.current;
   if(!node)return;
   let current=true;
   node.muted=true;
   const started=node.play();
   started?.catch(error=>{if(current&&error?.name!=='AbortError')setFailed(true);});
   return ()=>{current=false;node.pause();};
 },[shouldPlay]);
 return <div ref={host} aria-hidden="true" style={{position:'absolute',inset:0,pointerEvents:'none',overflow:'hidden'}}>
   {shouldPlay?<video ref={video} src={SOURCE} muted playsInline loop preload="none" tabIndex={-1}
      disablePictureInPicture disableRemotePlayback
      onPlaying={()=>{setPlaying(true);onAvailable(true);}}
      onError={()=>{setPlaying(false);setFailed(true);}}
      style={{width:'100%',height:'100%',objectFit:'cover',objectPosition:'center',display:'block',opacity:playing?1:0}}/>:null}
 </div>;
}
