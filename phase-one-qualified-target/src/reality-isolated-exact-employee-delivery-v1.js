import {createHash,timingSafeEqual} from 'node:crypto';
import {bindIsolatedExactOperationLedger} from './reality-isolated-exact-operation-ledger-v1.js';

const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const sha=/^sha256:[0-9a-f]{64}$/;
const source=/^provider:reality-employee-work:[0-9a-f]{64}$/;
export const EMPLOYEE_PUBLICATION_KIND='GOVERNED_EMPLOYEE_EVIDENCE_PUBLICATION';
const topic='reality-universe-external-evidence-v1';
const phases=new Set(['claim','read','record']);

// The existing exact broker remains the authority. Deriving the delivery
// token only permits a lookup: it cannot create a matching admitted row.
export function bindIsolatedExactEmployeeDelivery({config,auth,db,fetchImpl,queue,now=Date.now}={}){
 const {owner,scope_revision,delivery_seed,expires_at}=config??{};
 const until=Date.parse(expires_at);
 if(!uuid.test(owner??'')||!sha.test(scope_revision??'')||!(/^[0-9a-f]{64}$/).test(delivery_seed??'')||
    !Number.isFinite(until)||until<=now()||db?.strictSecrets!==true||
    db.project!=='txqgqqievsttobujcsli'||db.url!==auth?.url||
    auth?.url!=='https://'+db.project+'.supabase.co'||!db.secretKey||typeof fetchImpl!=='function')return null;
 const derive=event=>createHash('sha256').update('reality-employee-work:'+delivery_seed+':'+event).digest('hex');
 const invokeSave=async(phase,notice,ingressCapability)=>{
  if(until<=now()||!['prepare','ready','commit'].includes(phase)||
   notice?.owner_id!==owner||!source.test(notice?.source_ref??'')||!uuid.test(notice?.intent_id??''))
   return null;
  const attestation=createHash('sha256').update('reality-employee-save:'+delivery_seed+':'+notice.intent_id).digest('hex');
  if(phase==='prepare'&&(typeof ingressCapability!=='string'||!(/^[a-f0-9]{64}$/).test(ingressCapability)||
    !timingSafeEqual(Buffer.from(ingressCapability,'hex'),Buffer.from(attestation,'hex'))))return null;
  const r=await fetchImpl(auth.url+'/rest/v1/rpc/reality_isolated_employee_save_continuation_v1',{
   method:'POST',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(6500),
   headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
   body:JSON.stringify({p_capability:attestation,p_scope_revision:scope_revision,p_phase:phase,p_payload:notice})
  });
  if(!r?.ok)throw Error('EXACT_EMPLOYEE_SAVE_LEDGER_UNAVAILABLE');
  return r.json();
 };
 const invokeEmployee=(phase,payload)=>{
  if(until<=now()||(!phases.has(phase)&&!['publish','ack'].includes(phase))||payload?.owner_id!==owner||
    !source.test(payload?.source_ref??'')||!sha.test(payload?.evidence_receipt_sha256??''))return null;
  const event=payload.kind==='VERIFIED_VERDICT_CORRECTION'?payload.affected_event_id:payload.event_id;
  if(!uuid.test(event??''))return null;
  const attestation=derive(event);
  if(phase==='publish'||phase==='ack'){
   if(payload.kind!=='EXTERNAL_BUSINESS_OBSERVATION'||Object.keys(payload).length!==5)return null;
   return (async()=>{
    const r=await fetchImpl(auth.url+'/rest/v1/rpc/reality_isolated_exact_employee_publication_v1',{
     method:'POST',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(6500),
     headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
     body:JSON.stringify({p_capability:attestation,p_scope_revision:scope_revision,p_phase:phase,p_payload:payload})
    });
    if(!r?.ok)throw Error('EXACT_EMPLOYEE_PUBLICATION_LEDGER_UNAVAILABLE');
    return r.json();
   })();
  }
  const invoke=bindIsolatedExactOperationLedger({config:{
   owner,event,source_system:'reality-employee-work',source_ref:payload.source_ref,
   receipt:payload.evidence_receipt_sha256,scope_revision,attestation,expires_at
  },auth,db,fetchImpl,now});
  return invoke?.(phase,payload)??null;
 };
 const same=(value,notice)=>value?.execution_authorized===false&&value.delivery&&
  Object.keys(value.delivery).length===5&&Object.keys(notice).every(k=>value.delivery[k]===notice[k]);
 const publish=typeof queue?.send!=='function'?null:async(notice)=>{
  const pending=await invokeEmployee('publish',notice);
  if(!same(pending,notice))return null;
  if(pending.status==='EXACT_EMPLOYEE_EVENT_PUBLISHED')return pending;
  if(pending.status!=='EXACT_EMPLOYEE_EVENT_PENDING')return null;
  const sent=await queue.send(topic,pending.delivery,{
   idempotencyKey:'external-universe-evidence:'+notice.event_id,retentionSeconds:86400
  });
  if(typeof sent?.messageId!=='string'||!sent.messageId)throw Error('EXACT_EMPLOYEE_PUBLICATION_UNCONFIRMED');
  const ack=await invokeEmployee('ack',notice);
  if(!same(ack,notice)||ack.status!=='EXACT_EMPLOYEE_EVENT_PUBLISHED')
   throw Error('EXACT_EMPLOYEE_PUBLICATION_ACK_UNCONFIRMED');
  return ack;
 };
 const enqueue=typeof queue?.send!=='function'?null:async(notice,cap)=>{
  if(notice?.kind!=='EXTERNAL_BUSINESS_OBSERVATION'||!uuid.test(notice.event_id??'')||
   typeof cap!=='string'||!/^[a-f0-9]{64}$/.test(cap)||!timingSafeEqual(Buffer.from(cap,'hex'),Buffer.from(derive(notice.event_id),'hex')))
   return null;
  for(let attempt=0;attempt<2;attempt++){
   const pending=await invokeEmployee('publish',notice);
   if(!same(pending,notice))return null;
   if(pending.status==='EXACT_EMPLOYEE_EVENT_PUBLISHED')
    return {status:'EMPLOYEE_EVIDENCE_PARENT_ACCEPTED',execution_authorized:false};
   if(pending.status!=='EXACT_EMPLOYEE_EVENT_PENDING')return null;
   try{
    const sent=await queue.send(topic,{...pending.delivery,kind:EMPLOYEE_PUBLICATION_KIND},{
     idempotencyKey:'employee-evidence-publication:'+notice.event_id,retentionSeconds:86400
    });
    if(typeof sent?.messageId!=='string'||!sent.messageId)throw Error('EXACT_EMPLOYEE_PARENT_UNCONFIRMED');
    return {status:'EMPLOYEE_EVIDENCE_PARENT_ACCEPTED',execution_authorized:false};
   }catch(error){
    if(attempt===1)throw error;
    // An unconfirmed send can have been accepted. Retry only the same key
    // and recheck current exact authority before the one bounded attempt.
   }
  }
  return null;
 };
 // Called only by the existing queue after the native cleaned advisory is
 // recorded or recovered. The native stage resolves the proposal and exact
 // authority itself; the wake supplies neither a plan nor a verifier result.
 const stagePreShiftTarget=async notice=>{
  if(until<=now()||notice?.owner_id!==owner||!uuid.test(notice?.event_id??'')||
   Object.keys(notice).length!==2)return null;
  const response=await fetchImpl(auth.url+'/rest/v1/rpc/reality_stage_isolate_pre_shift_verifier_target_v1',{
   method:'POST',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(6500),
   headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
   body:JSON.stringify({p_owner:owner,p_event:notice.event_id})
  });
  if(!response?.ok)throw Error('EXACT_PRE_SHIFT_TARGET_LEDGER_UNAVAILABLE');
  const receipt=await response.json();
  if(receipt===null)return null;
  if(receipt?.status!=='EXACT_PRE_SHIFT_VERIFIER_TARGET_STAGED'||receipt.event_id!==notice.event_id||
    !uuid.test(receipt.target_event_id??'')||receipt.target_event_id===notice.event_id||
    !sha.test(receipt.target_evidence_receipt_sha256??'')||!sha.test(receipt.basis_sha256??'')||
    receipt.verification_pending!==true||receipt.independently_qualified!==false||
    receipt.new_source_access_authorized!==false||receipt.execution_authorized!==false||receipt.installation_authorized!==false)
   throw Error('EXACT_PRE_SHIFT_TARGET_RECEIPT_UNCONFIRMED');
  return receipt;
 };
 return Object.assign((phase,payload)=>phases.has(phase)?invokeEmployee(phase,payload):null,{publish,enqueue,invokeSave,stagePreShiftTarget});
}
