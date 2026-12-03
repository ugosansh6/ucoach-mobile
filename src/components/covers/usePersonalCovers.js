import {useFocusEffect} from 'expo-router';
import {useCallback,useEffect,useRef,useState} from 'react';
import {AppState} from 'react-native';
import {supabase} from '../../lib/supabase';
import {coverKey,listPersonalCovers,savePersonalCover} from '../../services/personalCoverService';

export default function usePersonalCovers(ownerId,scope){
 const [snapshot,setSnapshot]=useState(null);
 const sequence=useRef(0);
 const owner=useRef(ownerId);
 owner.current=ownerId;
 useEffect(()=>{
  const {data:{subscription}}=supabase.auth.onAuthStateChange((_event,session)=>{
   if(!session||session.user?.id!==owner.current){
    sequence.current+=1;
    setSnapshot(null);
   }
  });
  return ()=>subscription.unsubscribe();
 },[]);
 const refresh=useCallback(async()=>{
  if(!ownerId)return;
  const request=++sequence.current;
  try{
   const records=await listPersonalCovers(ownerId,scope.split(','));
   if(request===sequence.current&&owner.current===ownerId)setSnapshot({ownerId,records,ready:true});
   return records;
  }catch(error){
   if(request===sequence.current&&owner.current===ownerId)setSnapshot(current=>({
    ownerId,records:current?.ownerId===ownerId?current.records:{},ready:false,error,
   }));
   return null;
  }
 },[ownerId,scope]);
 useFocusEffect(useCallback(()=>{
  if(!ownerId)return;
  void refresh();
  const interval=setInterval(()=>{if(AppState.currentState==='active')void refresh();},120000);
  const listener=AppState.addEventListener('change',state=>{if(state==='active')void refresh();});
  return ()=>{sequence.current+=1;clearInterval(interval);listener.remove();};
 },[ownerId,refresh]));
 const current=snapshot?.ownerId===ownerId?snapshot:null;
 return {
  ready:current?.ready??false,error:current?.error,refresh,
  get:(kind,key)=>current?.records[coverKey(kind,key)],
  async save(kind,key,choice,expected,draft){
   if(!ownerId)throw new Error('Reconnecte-toi pour modifier la couverture.');
   try{
    const entry=await savePersonalCover({ownerId,kind,key,current:expected,choice,draft});
    if(owner.current===ownerId){
     sequence.current+=1;
     setSnapshot(previous=>({ownerId,ready:true,records:{
      ...(previous?.ownerId===ownerId?previous.records:{}),[coverKey(kind,key)]:entry,
     }}));
     if(entry.mode==='photo'&&!entry.uri)void refresh();
    }
    return entry;
   }catch(error){
    if(error.code==='COVER_CONFLICT')void refresh();
    throw error;
   }
  },
 };
}
