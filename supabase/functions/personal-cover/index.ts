import {createClient} from 'npm:@supabase/supabase-js@2.112.2';
import jpeg from 'npm:jpeg-js@0.4.4';

const bucket = 'personal-covers';
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const presets = new Set(['strength','bodyweight','outdoor','conditioning','mobility',
  'routine-mobility','routine-core','routine-physio','routine-conditioning']);
const cors = {'access-control-allow-origin':'*',
  'access-control-allow-headers':'authorization, apikey, content-type, x-client-info, x-cover-cleanup',
  'access-control-allow-methods':'POST, OPTIONS', 'cache-control':'no-store'};
const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
  auth:{persistSession:false,autoRefreshToken:false},
});
const response = (status: number, body: unknown) => Response.json(body,{status,headers:cors});
const message = (status: number, code: string) => response(status,{code});

async function requestJson(req: Request) {
  const max = 670000;
  if (Number(req.headers.get('content-length')) > max || !req.body) throw new Error('size');
  const reader = req.body.getReader();
  const decoder = new TextDecoder();
  let length = 0, body = '';
  for (;;) {
    const {value,done} = await reader.read();
    if (done) break;
    length += value.byteLength;
    if (length > max) {await reader.cancel(); throw new Error('size');}
    body += decoder.decode(value,{stream:true});
  }
  return JSON.parse(body + decoder.decode());
}

function reencodePhoto(value: unknown) {
  if (typeof value !== 'string' || value.length > 600000 || !/^\/9j\/[A-Za-z0-9+/]+={0,2}$/.test(value)) {
    throw new Error('invalid image');
  }
  const bytes = Uint8Array.from(atob(value), char => char.charCodeAt(0));
  const decoded = jpeg.decode(bytes,{useTArray:true,maxResolutionInMP:1,maxMemoryUsageInMB:24,tolerantDecoding:false});
  if (decoded.width < 1 || decoded.height < 1 || decoded.width > 960 || decoded.height > 540
    || Math.abs(decoded.width*9-decoded.height*16)>8) throw new Error('invalid dimensions');
  // Encode pixels anew. The encoder has no access to the original EXIF, XMP or comments.
  const clean = jpeg.encode({data:decoded.data,width:decoded.width,height:decoded.height},82);
  if (clean.data.length > 450000) throw new Error('image too large');
  return new Uint8Array(clean.data);
}

function programSnapshot(value: unknown, key: string) {
  if (!value || typeof value !== 'object') throw new Error('invalid draft');
  const draft = value as Record<string,unknown>;
  function str(input: unknown, max: number) {
    if (typeof input !== 'string' || input.length>max) throw new Error('invalid draft field');
    return input;
  }
  if (draft.id!==key || draft.version!=='PERSONAL_PROGRAM_DRAFT_V1' || draft.access!=='PRIVATE'
    || draft.author_type!=='USER' || draft.status!=='DRAFT' || !Array.isArray(draft.phases) || draft.phases.length>104) {
    throw new Error('invalid draft');
  }
  const title = str(draft.title,500);
  if (!title.trim()) throw new Error('draft title required');
  const phases = draft.phases.map(phase => {
    if (!phase || !Array.isArray(phase.sessions) || phase.sessions.length>104) throw new Error('invalid phase');
    return {id:str(phase.id,100),title:str(phase.title,500),weeks:str(phase.weeks,12),
      sessions:phase.sessions.map((session: {modelId:unknown,frequency:unknown})=>{
        const modelId = str(session?.modelId,36);
        if (!uuid.test(modelId)) throw new Error('invalid model');
        return {modelId, frequency:str(session.frequency,12)};
      })};
  });
  const result = {id:key,version:'PERSONAL_PROGRAM_DRAFT_V1',title,objective:str(draft.objective,4000),
    author_type:'USER',access:'PRIVATE',status:'DRAFT',phases};
  if (new TextEncoder().encode(JSON.stringify(result)).length>59000) throw new Error('draft too large');
  return result;
}

async function verifiedTarget(userId: string, kind: string, key: string) {
  if (kind==='program_draft') return /^[a-z0-9-]{1,100}$/.test(key);
  if (kind==='program_group') {
    if (key!=='calisthenie' && key!=='street') return false;
    const {data,error} = await admin.from('personal_workout_models').select('source_key')
      .eq('user_id',userId).eq('origin','PROGRAM').like('source_key',key+'-%');
    if (error) throw error;
    return data.some(row=>new RegExp('^'+key+'-[0-9]+-[0-9]+$').test(row.source_key));
  }
  if ((kind!=='model' && kind!=='routine') || !uuid.test(key)) return false;
  let query = admin.from(kind==='model'?'personal_workout_models':'user_routines').select('id').eq('id',key).eq('user_id',userId);
  if (kind==='routine') query = query.is('archived_at',null);
  const {data,error} = await query.maybeSingle();
  if (error) throw error;
  return Boolean(data);
}

async function cleanup(req: Request, secret: string) {
  let input;
  try {input = await requestJson(req);} catch {return message(400,'COVER_CLEANUP_INPUT');}
  const mode = input?.mode ?? 'simulate';
  const scope = input?.paths ?? null;
  if ((mode!=='simulate' && mode!=='execute') || (scope!==null && (!Array.isArray(scope)
    || !scope.length || scope.length>100 || !scope.every(path=>typeof path==='string')))) {
    return message(400,'COVER_CLEANUP_INPUT');
  }
  const simulate = mode==='simulate';
  const run = simulate ? null : crypto.randomUUID();
  const {data,error} = await admin.rpc('personal_cover_prepare_cleanup_v2',{
    p_secret:secret,p_simulate:simulate,p_paths:scope,p_run:run,
  });
  if (error) return message(error.code==='42501'?403:error.code==='22023'?400:503,'COVER_CLEANUP');
  const paths = data.map((row: {object_path:string})=>row.object_path);
  if (simulate) return response(200,{mode,candidates:paths});
  if (!paths.length) return response(200,{mode,run,deleted:0,already_missing:0,retry:0});
  let storageOk = false;
  try {storageOk = !(await admin.storage.from(bucket).remove(paths)).error;} catch {/* Kept for retry. */}
  const finished = await admin.rpc('personal_cover_finish_cleanup_v2',{p_run:run,p_storage_ok:storageOk});
  if (finished.error) return response(503,{code:'COVER_CLEANUP',run});
  const totals = {deleted:0,already_missing:0,retry:0,...Object.fromEntries(
    finished.data.map((row: {result:string,total:number})=>[row.result,Number(row.total)])
  )};
  return response(totals.retry?503:200,{mode,run,...totals});
}

Deno.serve(async req => {
  if (req.method==='OPTIONS') return new Response(null,{status:204,headers:cors});
  if (req.method!=='POST') return message(405,'METHOD');
  const cleanupKey = req.headers.get('x-cover-cleanup');
  if (cleanupKey) return cleanup(req,cleanupKey);
  const token = req.headers.get('authorization')?.match(/^Bearer (\S+)$/i)?.[1];
  if (!token) return message(401,'AUTH');
  const {data:auth, error:authError} = await admin.auth.getUser(token);
  if (authError || !auth.user) return message(401,'AUTH');
  const ownerId = auth.user.id;
  let input;
  try {input = await requestJson(req);} catch {return message(400,'COVER_REQUEST');}
  if (!input || input.ownerId!==ownerId || typeof input.key!=='string' || input.key.length>100
    || typeof input.kind!=='string' || (input.expected!==null && !uuid.test(input.expected ?? ''))) {
    return message(400,'COVER_REQUEST');
  }
  try {
    if (!await verifiedTarget(ownerId,input.kind,input.key)) return message(404,'COVER_TARGET');
    const {data:current,error:readError} = await admin.from('personal_cover_records')
      .select('revision,mode,preset,object_path').eq('user_id',ownerId).eq('content_kind',input.kind).eq('content_key',input.key).maybeSingle();
    if (readError) throw readError;
    if ((current?.revision??null)!==input.expected) return message(409,'COVER_CONFLICT');

    const choice = input.choice;
    let draft = null;
    if (input.kind==='program_draft' && (!current || choice?.type==='preserve')) {
      try {draft=programSnapshot(input.draft,input.key);} catch {return message(400,'COVER_DRAFT');}
    }
    const preserve = choice?.type==='preserve' && input.kind==='program_draft' && current && draft;
    if (!preserve && !['default','preset','photo'].includes(choice?.type)) return message(400,'COVER_REQUEST');
    const mode = preserve ? current.mode : choice.type;
    const preset = preserve ? current.preset : mode==='preset' ? choice.id : null;
    if (mode==='preset' && !presets.has(preset)) return message(400,'COVER_PRESET');
    let path = preserve ? current.object_path : null;
    if (mode==='photo' && !preserve) {
      let bytes;
      try {bytes=reencodePhoto(choice.base64);} catch {return message(422,'COVER_IMAGE');}
      path=ownerId+'/'+crypto.randomUUID()+'.jpg';
      const reserved=await admin.from('personal_cover_assets').insert({object_path:path,user_id:ownerId});
      if (reserved.error) throw reserved.error;
      const uploaded=await admin.storage.from(bucket).upload(path,bytes,{
        contentType:'image/jpeg',cacheControl:'60',upsert:false,
      });
      if (uploaded.error) throw uploaded.error;
    }
    const {data:cover,error:saveError}=await admin.rpc('personal_cover_commit_v1',{
      p_owner:ownerId,p_kind:input.kind,p_key:input.key,p_expected:input.expected,
      p_mode:mode,p_preset:preset,p_path:path,p_draft:draft,
    });
    if (saveError?.code==='40001') return message(409,'COVER_CONFLICT');
    if (saveError?.code==='42501') return message(404,'COVER_TARGET');
    if (saveError?.code==='22023') return message(400,'COVER_REQUEST');
    if (saveError) throw saveError;
    return response(200,{cover});
  } catch(error) {
    console.error('Personal cover operation failed', (error as {code?:string})?.code ?? 'storage/network');
    return message(503,'COVER_RETRY');
  }
});
