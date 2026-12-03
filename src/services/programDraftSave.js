import {getCoverProgramDraft} from './personalCoverService';
import {saveLocalProgramDraft} from './localProgramDraftService';

function draftValues(draft){
 return JSON.stringify([draft.id,draft.version,draft.title,draft.objective,draft.author_type,draft.access,draft.status,
  draft.phases.map(phase=>[phase.id,phase.title,phase.weeks,phase.sessions.map(session=>[session.modelId,session.frequency])])]);
}

export function sameProgramDraft(a,b){
 return Boolean(a&&b&&draftValues(a)===draftValues(b));
}

function draftConflict(){
 return new Error('Ce brouillon a changé sur un autre appareil. Tes modifications restent dans l’éditeur.');
}

export async function saveProgramDraft(ownerId,draft,base,saveCover){
 // Only an authoritative absence permits a local write.
 const remote=await getCoverProgramDraft(ownerId,draft.id).catch(()=>{
  throw new Error('Impossible de vérifier le brouillon sur ton compte. Réessaie quand la connexion revient.');
 });
 if(!remote){
  if(base)throw draftConflict();
  await saveLocalProgramDraft(ownerId,draft);
  return {draft,remote:null};
 }
 if(!base)throw draftConflict();
 if(sameProgramDraft(remote.program_draft,draft))return {draft:remote.program_draft,remote};
 if(remote.revision!==base.revision&&!sameProgramDraft(remote.program_draft,base.program_draft))throw draftConflict();

 try{
  const saved=await saveCover('program_draft',draft.id,{type:'preserve'},remote,draft);
  return {draft:saved.program_draft,remote:saved};
 }catch(error){
  // A response can be lost after the server commits. Check the content, never overwrite a newer revision.
  const confirmed=await getCoverProgramDraft(ownerId,draft.id).catch(()=>null);
  if(sameProgramDraft(confirmed?.program_draft,draft))return {draft:confirmed.program_draft,remote:confirmed};
  if(confirmed&&confirmed.revision!==remote.revision)throw draftConflict();
  throw error;
 }
}
