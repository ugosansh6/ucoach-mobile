import AsyncStorage from '@react-native-async-storage/async-storage';
import { dailyEquipmentMemoryKey } from '../utils/dailyEquipmentCheckin';

// Serialize reads behind any outstanding write for this account/environment.
const pending=new Map();
export async function readRememberedDailyEquipment(userId,environment){
  const key=dailyEquipmentMemoryKey(userId,environment);
  if(!key)return [];
  try{
    await pending.get(key);
    const raw=await AsyncStorage.getItem(key);
    const names=raw?JSON.parse(raw):[];
    return Array.isArray(names)?names.filter(name=>typeof name==='string'&&name):[];
  }catch(error){
    console.warn('[Preparation] Equipment preference unavailable',error?.message);
    return [];
  }
}
export function rememberDailyEquipment(userId,environment,names){
  const key=dailyEquipmentMemoryKey(userId,environment);
  if(!key||!Array.isArray(names)||!names.length)return Promise.resolve(false);
  const previous=pending.get(key)||Promise.resolve();
  const task=previous.catch(()=>{}).then(async()=>{
    try{
      await AsyncStorage.setItem(key,JSON.stringify(names));
      return true;
    }catch(error){
      console.warn('[Preparation] Equipment preference not saved',error?.message);
      return false;
    }
  });
  pending.set(key,task);
  task.finally(()=>{if(pending.get(key)===task)pending.delete(key);});
  return task;
}
