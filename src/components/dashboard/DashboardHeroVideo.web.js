import { useEffect, useRef, useState } from 'react';

// A single background lives behind the entire carousel, never inside a panel.
const BASE=(process.env.EXPO_PUBLIC_WEB_BASE_URL||'').replace(/\/$/,'');
const SOURCES={light:BASE+'/media/dashboard-white-v4.mp4',dark:BASE+'/media/dashboard-dark-v4.mp4'};

// Separate video-only scrim: full width, with a solid fade into the page at the bottom.
export function videoBackgroundGradient(isDark){
 const rgb=isDark?'10,14,12':'244,242,237';
 return 'linear-gradient(to bottom, rgba('+rgb+',0) 48%, rgba('+rgb+',0.72) 82%, rgb('+rgb+') 100%), linear-gradient(to right, rgba('+rgb+',0.97) 0%, rgba('+rgb+',0.88) 22%, rgba('+rgb+',0.68) 52%, rgba('+rgb+',0.12) 100%)';
}
export default function DashboardHeroVideo(props){
 const theme=props.isDark?'dark':'light';
 // Reset playback/error state on theme change; never show the other theme's last frame.
 return <ThemeHeroVideo key={theme} {...props} source={SOURCES[theme]}/>;
}
function ThemeHeroVideo({active,paused,isDark,onAvailable,onPlayingChange,source}){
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
 const showVideo=shouldPlay&&playing;
 useEffect(()=>{onPlayingChange(showVideo);},[showVideo,onPlayingChange]);
 useEffect(()=>()=>onPlayingChange(false),[onPlayingChange]);
 useEffect(()=>{onAvailable(false);return ()=>onAvailable(false);},[onAvailable]);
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
   {shouldPlay?<video ref={video} src={source} muted playsInline loop preload="none" tabIndex={-1}
      disablePictureInPicture disableRemotePlayback
      onPlaying={()=>{setPlaying(true);onAvailable(true);}}
      onPause={()=>setPlaying(false)}
      onError={()=>{setPlaying(false);setFailed(true);}}
      style={{position:'absolute',inset:0,width:'100%',height:'100%',objectFit:'cover',objectPosition:'center',display:'block',opacity:showVideo?1:0}}/>:null}
   {showVideo?<div style={{position:'absolute',inset:0,pointerEvents:'none',background:videoBackgroundGradient(isDark)}}/>:null}
 </div>;
}
