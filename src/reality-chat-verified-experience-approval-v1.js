const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const sourcePattern=/^supabase:reality_chat_messages:([a-f0-9-]{36})$/;
const allowed=['action','source_head_sha256','target_event_id','target_receipt_sha256',
 'verifier_receipt_sha256','approval_id'];
const isolate='txqgqqievsttobujcsli';
const branch='reality/isolated-openai-governance-gateway-20261108';

// Only the authenticated Reality Chat branch calls this writer. The existing
// Ledger must independently recheck the exact saved turn and verifier proof.
export async function setChatVerifiedExperienceScope({
 session,db,env=process.env,body,conversationId,requestId,source,fetchImpl=fetch
}={}){
 if(env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!==branch||
    env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==isolate||db?.project!==isolate||
    db?.strictSecrets!==true||db.url!==session?.config?.url||
    db.url!=='https://'+isolate+'.supabase.co'||!db.secretKey||
    !uuid.test(session?.user_id??'')||!uuid.test(conversationId??'')||!uuid.test(requestId??'')||
    source?.role!=='user'||typeof fetchImpl!=='function'||
    !body||Object.keys(body).length!==allowed.length||!allowed.every(key=>Object.hasOwn(body,key))||
    !['approve','revoke'].includes(body.action)||!uuid.test(body.target_event_id??'')||
    !uuid.test(body.approval_id??'')||!sha.test(body.source_head_sha256??'')||
    !sha.test(body.target_receipt_sha256??'')||!sha.test(body.verifier_receipt_sha256??''))return null;
 const sourceId=sourcePattern.exec(source.source_ref??'')?.[1];
 if(!uuid.test(sourceId??''))return null;
 const {action,source_head_sha256:head,target_event_id:target,target_receipt_sha256:receipt,
  verifier_receipt_sha256:verifier,approval_id:approval}=body;
 const response=await fetchImpl(db.url+'/rest/v1/rpc/reality_set_saved_chat_verified_experience_scope_v1',{
  method:'POST',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(6500),
  headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,
   'content-type':'application/json',accept:'application/json'},
  body:JSON.stringify({p_owner:session.user_id,p_conversation:conversationId,p_request:requestId,p_source:sourceId,
   p_head:head,p_target:target,p_target_receipt:receipt,p_verifier_receipt:verifier,
   p_approval:approval,p_action:action})
 });
 if(!response?.ok)throw Error('UNIVERSE_VERIFIED_EXPERIENCE_LINK_WRITE_UNCONFIRMED');
 const result=await response.json();
 const status=action==='approve'?'EXACT_CHAT_VERIFIED_EXPERIENCE_APPROVED':'EXACT_CHAT_VERIFIED_EXPERIENCE_REVOKED';
 if(result?.status!==status||result.owner_id!==session.user_id||result.chat_source_id!==sourceId||
    result.chat_source_head!==head||result.target_event_id!==target||result.target_receipt_sha256!==receipt||
    result.approval_id!==approval||result.provider_read_authorized!==false||result.execution_authorized!==false||
    result.installation_authorized!==false||result.production_changed!==false)return null;
 return {status,approval_id:approval,target_event_id:target,provider_read_authorized:false,
  execution_authorized:false,installation_authorized:false,production_changed:false};
}
