const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const sourcePattern=/^supabase:reality_chat_messages:([a-f0-9-]{36})$/;
const allowed=['action','source_head_sha256','target_event_id','target_receipt_sha256',
 'verifier_receipt_sha256','approval_id'];
const isolate='txqgqqievsttobujcsli';
const branch='reality/isolated-openai-governance-gateway-20261108';

export function chatVerifiedExperienceAvailable(env=process.env){
 return env.VERCEL_ENV==='preview'&&env.VERCEL_GIT_COMMIT_REF===branch&&
  env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF===isolate;
}
function sourceFor({session,db,env,conversationId,requestId,source,fetchImpl}){
 if(!chatVerifiedExperienceAvailable(env)||db?.project!==isolate||
    db?.strictSecrets!==true||db.url!==session?.config?.url||
    db.url!=='https://'+isolate+'.supabase.co'||!db.secretKey||
    !uuid.test(session?.user_id??'')||!uuid.test(conversationId??'')||!uuid.test(requestId??'')||
    source?.role!=='user'||typeof fetchImpl!=='function')return null;
 const id=sourcePattern.exec(source.source_ref??'')?.[1];
 return uuid.test(id??'')?id:null;
}
async function requestLedger(db,fetchImpl,rpc,params){
 const response=await fetchImpl(db.url+'/rest/v1/rpc/'+rpc,{
  method:'POST',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(6500),
  headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,
   'content-type':'application/json',accept:'application/json'},
  body:JSON.stringify(params)
 });
 if(!response?.ok)throw Error('UNIVERSE_VERIFIED_EXPERIENCE_LEDGER_UNCONFIRMED');
 return response.json();
}
export async function readChatVerifiedExperienceChoices({
 session,db,env=process.env,conversationId,requestId,source,fetchImpl=fetch
}={}){
 const id=sourceFor({session,db,env,conversationId,requestId,source,fetchImpl});
 if(!id)return null;
 const result=await requestLedger(db,fetchImpl,'reality_read_saved_chat_verified_experience_choices_v1',
  {p_owner:session.user_id,p_conversation:conversationId,p_request:requestId,p_source:id});
 if(result?.status!=='EXACT_CHAT_VERIFIED_EXPERIENCE_CHOICES'||result.owner_id!==session.user_id||
    result.chat_source_id!==id||!sha.test(result.source_head_sha256??'')||
    result.execution_authorized!==false||result.provider_read_authorized!==false||
    !Array.isArray(result.choices)||result.choices.length>5)return null;
 const choices=[];
 for(const c of result.choices){
  if(!uuid.test(c?.target_event_id??'')||!sha.test(c?.target_receipt_sha256??'')||
     !sha.test(c?.verifier_receipt_sha256??'')||!['CONFIRMED','DISPROVEN'].includes(c?.disposition)||
     typeof c.source_system!=='string'||!/^[-a-z0-9]{2,64}$/.test(c.source_system)||
     typeof c.observation_preview!=='string'||Array.from(c.observation_preview).length>160||
     !Number.isFinite(Date.parse(c.recorded_at))||!(c.approval_id===null||uuid.test(c.approval_id??'')))return null;
  choices.push({target_event_id:c.target_event_id,target_receipt_sha256:c.target_receipt_sha256,
   verifier_receipt_sha256:c.verifier_receipt_sha256,source_system:c.source_system,
   observation_preview:c.observation_preview,disposition:c.disposition,recorded_at:c.recorded_at,approval_id:c.approval_id});
 }
 return {status:result.status,source_head_sha256:result.source_head_sha256,choices,
  execution_authorized:false,provider_read_authorized:false};
}

// Only the authenticated Reality Chat branch calls this writer. The existing
// Ledger must independently recheck the exact saved turn and verifier proof.
export async function setChatVerifiedExperienceScope({
 session,db,env=process.env,body,conversationId,requestId,source,fetchImpl=fetch
}={}){
 const sourceId=sourceFor({session,db,env,conversationId,requestId,source,fetchImpl});
 if(!sourceId||!body||Object.keys(body).length!==allowed.length||!allowed.every(key=>Object.hasOwn(body,key))||
    !['approve','revoke'].includes(body.action)||!uuid.test(body.target_event_id??'')||
    !uuid.test(body.approval_id??'')||!sha.test(body.source_head_sha256??'')||
    !sha.test(body.target_receipt_sha256??'')||!sha.test(body.verifier_receipt_sha256??''))return null;
 const {action,source_head_sha256:head,target_event_id:target,target_receipt_sha256:receipt,
  verifier_receipt_sha256:verifier,approval_id:approval}=body;
 const result=await requestLedger(db,fetchImpl,'reality_set_saved_chat_verified_experience_scope_v1',{
  p_owner:session.user_id,p_conversation:conversationId,p_request:requestId,p_source:sourceId,
  p_head:head,p_target:target,p_target_receipt:receipt,p_verifier_receipt:verifier,
  p_approval:approval,p_action:action
 });
 const status=action==='approve'?'EXACT_CHAT_VERIFIED_EXPERIENCE_APPROVED':'EXACT_CHAT_VERIFIED_EXPERIENCE_REVOKED';
 if(result?.status!==status||result.owner_id!==session.user_id||result.chat_source_id!==sourceId||
    result.chat_source_head!==head||result.target_event_id!==target||result.target_receipt_sha256!==receipt||
    result.approval_id!==approval||result.provider_read_authorized!==false||result.execution_authorized!==false||
    result.installation_authorized!==false||result.production_changed!==false)return null;
 return {status,approval_id:approval,target_event_id:target,provider_read_authorized:false,
  execution_authorized:false,installation_authorized:false,production_changed:false};
}
