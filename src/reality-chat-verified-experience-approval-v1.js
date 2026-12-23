import {isDiscoveryQuestionRequestId,discoveryQuestionRequestId,readExactSelectedDiscovery} from './reality-owner-external-universe-chat-v1.js';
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
const selectedFreshBindings=new WeakSet();
function sourceFor({session,db,env,conversationId,requestId,source,fetchImpl,selected=null}){
 if(!chatVerifiedExperienceAvailable(env)||db?.project!==isolate||
    db?.strictSecrets!==true||db.url!==session?.config?.url||
    db.url!=='https://'+isolate+'.supabase.co'||!db.secretKey||
    !uuid.test(session?.user_id??'')||!uuid.test(conversationId??'')||!uuid.test(requestId??'')||(isDiscoveryQuestionRequestId(requestId)&&!(selectedFreshBindings.has(selected)&&
     selected.owner===session.user_id&&selected.conversationId===conversationId&&selected.requestId===requestId))||
    source?.role!=='user'||typeof fetchImpl!=='function')return null;
 const id=sourcePattern.exec(source.source_ref??'')?.[1];
 return uuid.test(id??'')?id:null;
}
export async function bindSelectedDiscoveryFreshScope({session,db,conversationId,requestId,selection,revokeOnly=false}={}){
 if(!isDiscoveryQuestionRequestId(requestId)||!selection||
    Object.keys(selection).sort().join(',')!=='nonce,receipt_sha256'||
    discoveryQuestionRequestId({conversationId,nonce:selection.nonce,receipt:selection.receipt_sha256})!==requestId)return null;
 const read=()=>readExactSelectedDiscovery({session,db,receipt:selection.receipt_sha256});
 const advisory=revokeOnly?null:await read();
 if(!revokeOnly&&(!advisory||!/^provider:google-calendar:[a-f0-9]{64}$/.test(advisory.source_ref??'')))return null;
 const binding=Object.freeze({owner:session.user_id,conversationId,requestId,advisory,revokeOnly,
  current:async()=>!revokeOnly&&JSON.stringify(await read())===JSON.stringify(advisory)});
 selectedFreshBindings.add(binding);
 return binding;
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

// Reuse the authenticated Chat owner-action and exact saved-turn checks,
// but use a distinct action, approval, and Ledger record for fresh reads.
// Supplies exact existing records to the authenticated owner only. Never sent
// to the model or used as proof of approval.
export async function readChatFreshEvidenceChoices({
 session,db,env=process.env,conversationId,requestId,source,fetchImpl=fetch,selected=null
}={}){
 const sourceId=sourceFor({session,db,env,conversationId,requestId,source,fetchImpl,selected});
 if(!sourceId||!env.REALITY_ISOLATE_CALENDAR_EXACT_ACCESS||(selected&&!await selected.current()))return null;
 const r=await requestLedger(db,fetchImpl,'reality_read_saved_work_fresh_choices_v1',
  {p_owner:session.user_id,p_conversation:conversationId,p_request:requestId,p_source:sourceId});
 if(r?.status!=='EXACT_SAVED_WORK_FRESH_CHOICES'||r.owner_id!==session.user_id||
    r.source_id!==sourceId||!sha.test(r.source_head_sha256??'')||
    r.provider_read_authorized!==false||r.execution_authorized!==false||
    !Array.isArray(r.entries)||r.entries.length>6||!Array.isArray(r.targets)||r.targets.length>5)return null;
 const entries=[],targets=[];
 for(const row of r.entries){
  if(!uuid.test(row?.entry_id??'')||
     !['SAVED_CHAT_INQUIRY','TEMPORAL_OBSERVATION'].includes(row.entry_kind)||
     (row.entry_kind==='SAVED_CHAT_INQUIRY'?(row.entry_id!==requestId||row.due_at!==null):
      !Number.isFinite(Date.parse(row.due_at)))||
     !['AVAILABLE','CLOSED','APPROVED','REVOKED'].includes(row.state))return null;
  const attached=['APPROVED','REVOKED'].includes(row.state);
  if(attached?(!uuid.test(row.approval_id??'')||!uuid.test(row.target_event_id??'')||
     !sha.test(row.target_receipt_sha256??'')):
     (row.approval_id!==null||row.target_event_id!==null||row.target_receipt_sha256!==null))return null;
  const {entry_kind,entry_id,due_at,state,approval_id,target_event_id,target_receipt_sha256}=row;
  entries.push({entry_kind,entry_id,due_at,state,approval_id,target_event_id,target_receipt_sha256});
 }
 for(const row of r.targets){
  if(!uuid.test(row?.target_event_id??'')||!sha.test(row.target_receipt_sha256??'')||
     !Number.isFinite(Date.parse(row.observed_at))||typeof row.observation_preview!=='string'||
     Array.from(row.observation_preview).length>160)return null;
  const {target_event_id,target_receipt_sha256,observed_at,observation_preview}=row;
  targets.push({target_event_id,target_receipt_sha256,observed_at,observation_preview});
 }
 if(selected){
  const target=targets.filter(x=>x.target_receipt_sha256===selected.advisory.evidence_receipt_sha256);
  const entry=entries.filter(x=>x.entry_kind==='SAVED_CHAT_INQUIRY'&&x.entry_id===requestId);
  if(!await selected.current()||target.length!==1||entry.length!==1||
     (entry[0].target_event_id!==null&&(entry[0].target_event_id!==target[0].target_event_id||
      entry[0].target_receipt_sha256!==target[0].target_receipt_sha256)))return null;
  return {status:r.status,source_head_sha256:r.source_head_sha256,entries:entry,targets:target,
   provider_read_authorized:false,execution_authorized:false};
 }
 return {status:r.status,source_head_sha256:r.source_head_sha256,entries,targets,
  provider_read_authorized:false,execution_authorized:false};
}

export async function setChatFreshEvidenceScope({
 session,db,env=process.env,body,conversationId,requestId,source,fetchImpl=fetch,selected=null
}={}){
 const sourceId=sourceFor({session,db,env,conversationId,requestId,source,fetchImpl,selected});
 const fields=['action','entry_kind','entry_id','approval_id','source_head_sha256','target_event_id','target_receipt_sha256'];
 if(!sourceId||!body||Object.keys(body).length!==fields.length||!fields.every(k=>Object.hasOwn(body,k))||
  !['approve','revoke'].includes(body.action)||!['SAVED_CHAT_INQUIRY','TEMPORAL_OBSERVATION'].includes(body.entry_kind)||
  (body.entry_kind==='SAVED_CHAT_INQUIRY'&&body.entry_id!==requestId)||
  ![body.entry_id,body.approval_id,body.target_event_id].every(id=>uuid.test(id??''))||
  ![body.source_head_sha256,body.target_receipt_sha256].every(id=>sha.test(id??'')))return null;
 if(selected){
  if(body.entry_kind!=='SAVED_CHAT_INQUIRY'||body.entry_id!==requestId||
     (body.action==='revoke'?!selected.revokeOnly:selected.revokeOnly||!await selected.current()))return null;
  if(body.action==='approve'){
   const choices=await readChatFreshEvidenceChoices({session,db,env,conversationId,requestId,source,fetchImpl,selected});
   if(choices?.source_head_sha256!==body.source_head_sha256||
      !choices.targets.some(x=>x.target_event_id===body.target_event_id&&
       x.target_receipt_sha256===body.target_receipt_sha256))return null;
  }
 }
 const p={p_owner:session.user_id,p_conversation:conversationId,p_request:requestId,p_source:sourceId,
  p_head:body.source_head_sha256,p_target:body.target_event_id,p_target_receipt:body.target_receipt_sha256,
  p_kind:body.entry_kind,p_entry:body.entry_id,p_approval:body.approval_id,p_action:body.action};
 const result=await requestLedger(db,fetchImpl,'reality_set_saved_work_fresh_approval_v1',p);
 const status=body.action==='approve'?'EXACT_SAVED_WORK_FRESH_APPROVED':'EXACT_SAVED_WORK_FRESH_REVOKED';
 if(result?.status!==status||result.owner_id!==p.p_owner||result.source_id!==p.p_source||
    result.source_head!==p.p_head||result.entry_kind!==p.p_kind||result.entry_id!==p.p_entry||
    result.target_event_id!==p.p_target||result.target_receipt_sha256!==p.p_target_receipt||
    result.approval_id!==p.p_approval||result.execution_authorized!==false)return null;
 return {status,approval_id:p.p_approval,entry_kind:p.p_kind,entry_id:p.p_entry,
  target_event_id:p.p_target,execution_authorized:false};
}

export async function bindChatFreshEvidence({
 session,db,env=process.env,conversationId,requestId,source,apiKey,fetchImpl=fetch,now=Date.now,selected=null,approvalId=null,modelOptions=null
}={}){
 const sourceId=sourceFor({session,db,env,conversationId,requestId,source,fetchImpl,selected});
 if(!sourceId||!apiKey)return undefined;
 if(selected){
  if(!uuid.test(approvalId??'')||!await selected.current())return undefined;
  const approved=await readChatFreshEvidenceChoices({session,db,env,conversationId,requestId,source,fetchImpl,selected});
  if(!approved?.entries.some(e=>e.state==='APPROVED'&&e.approval_id===approvalId))return undefined;
 }
 let access;
 try{access=JSON.parse(env.REALITY_ISOLATE_CALENDAR_EXACT_ACCESS??'null');}
 catch{return undefined;}
 const {bindSavedWorkCalendarFreshEvidence}=await import('./reality-calendar-evidence-queue-binding-v1.js');
 const transport=bindSavedWorkCalendarFreshEvidence({access,owner:session.user_id,fetchImpl,now,
  invokeLedger:async(phase,r)=>{
   if(r.kind!=='SAVED_CHAT_INQUIRY'||r.request_id!==requestId||r.source_ref!==source.source_ref||
      (selected&&!await selected.current()))return null;
   const result=await requestLedger(db,fetchImpl,'reality_saved_chat_fresh_read_v1',{p_phase:phase,p_owner:session.user_id,p:r});
   if(selected){
    if(!await selected.current())return null;
    if(phase==='read'&&result?.authorized_read_options?.some(o=>o.source_ref!==selected.advisory.source_ref))return null;
    if(phase.startsWith('fresh_')&&result&&(result.evidence_receipt_sha256!==selected.advisory.evidence_receipt_sha256||
        result.source_ref!==selected.advisory.source_ref))return null;
   }
   return result;
  }});
 if(!transport)return undefined;
 const {selectStandaloneUniverseEvidence}=await import('./reality-model-gateway-v0.1.js');
 return {...transport,selectEvidence:context=>selectStandaloneUniverseEvidence({...context,
  ...(selected&&modelOptions?modelOptions:{apiKey,model:env.REALITY_CHAT_OPENAI_MODEL,fetchImpl})})};
}
