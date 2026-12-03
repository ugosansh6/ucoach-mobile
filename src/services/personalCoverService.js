import {supabase} from '../lib/supabase';
import {getAuthenticatedUserWithRetry,runSupabaseRequestWithAuthRetry} from '../lib/supabaseAuthRetry';

const table='personal_cover_records';
const fields='content_kind,content_key,revision,mode,preset,object_path';
const bucket='personal-covers';
const expiry=180;
export const coverKey=(kind,key)=>kind+':'+key;

async function verifyOwner(ownerId){
 const user=await getAuthenticatedUserWithRetry();
 if(user.id!==ownerId)throw new Error('Ton compte a changé. Recharge tes contenus.');
}

async function signCovers(rows){
 const paths=rows.filter(row=>row.object_path).map(row=>row.object_path);
 if(!paths.length)return rows;
 const links=await runSupabaseRequestWithAuthRetry(()=>supabase.storage.from(bucket).createSignedUrls(paths,expiry));
 const signed=new Map((links??[]).map(item=>[item.path,item.signedUrl]));
 return rows.map(row=>({...row,uri:signed.get(row.object_path)}));
}

export async function listPersonalCovers(ownerId,kinds){
 await verifyOwner(ownerId);
 const covers={};
 for(let index=0;;index+=200){
  const rows=await runSupabaseRequestWithAuthRetry(()=>supabase.from(table).select(fields).eq('user_id',ownerId)
   .in('content_kind',kinds).order('content_kind').order('content_key').range(index,index+199));
  for(const entry of await signCovers(rows??[]))covers[coverKey(entry.content_kind,entry.content_key)]=entry;
  if(!rows||rows.length<200)return covers;
 }
}

export async function listCoverProgramDrafts(ownerId){
 await verifyOwner(ownerId);
 const drafts=[];
 for(let index=0;;index+=200){
  const rows=await runSupabaseRequestWithAuthRetry(()=>supabase.from(table).select('revision,program_draft')
   .eq('user_id',ownerId).eq('content_kind','program_draft').order('content_key').range(index,index+199));
  drafts.push(...(rows??[]));
  if(!rows||rows.length<200)return drafts;
 }
}

export async function getCoverProgramDraft(ownerId,id){
 await verifyOwner(ownerId);
 return runSupabaseRequestWithAuthRetry(()=>supabase.from(table).select('revision,program_draft')
  .eq('user_id',ownerId).eq('content_kind','program_draft').eq('content_key',id).maybeSingle());
}

const errors={
 COVER_TARGET:'Ce contenu n’est plus disponible.',
 COVER_CONFLICT:'Cette couverture a changé. Rouvre le sélecteur pour réessayer.',
 COVER_IMAGE:'Cette photo ne peut pas être enregistrée. Essaie une autre image.',
 COVER_DRAFT:'Enregistre d’abord un brouillon valide.',
};
async function invokeCover(body){
 const {data,error}=await supabase.functions.invoke('personal-cover',{body});
 if(!error)return {data,error:null};
 let code;
 try{code=(await error.context?.json())?.code;}catch{}
 if(code==='COVER_CONFLICT'){
  const conflict=new Error(errors[code]);conflict.code=code;return {error:conflict};
 }
 if(code==='AUTH')return {error:Object.assign(new Error('Session expirée.'),{status:401})};
 return {error:new Error(errors[code]??'Impossible d’enregistrer la couverture. Vérifie la connexion et réessaie.')};
}

export async function savePersonalCover({ownerId,kind,key,current,choice,draft}){
 await verifyOwner(ownerId);
 const data=await runSupabaseRequestWithAuthRetry(()=>invokeCover({
  ownerId,kind,key,expected:current?.revision??null,choice,draft,
 }));
 const entry=data.cover;
 try{return (await signCovers([entry]))[0];}catch{return entry;}
}

export async function copyPersonalCoverPreset(ownerId,kind,newId,source){
 if(source?.mode!=='preset')return null;
 return savePersonalCover({ownerId,kind,key:newId,choice:{type:'preset',id:source.preset}});
}
