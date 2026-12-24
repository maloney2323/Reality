import {bindRecoverableVerifierWake,bindVerifierWakeSender} from './reality-exact-work-verifier-wake-v1.mjs';

const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const source=/^provider:reality-independent-work-review:[a-f0-9]{64}$/;
const held=()=>({status:'WAITING_FOR_SEPARATE_SOURCE',execution_authorized:false,independently_verified:false});

// All four ports are private and separately governed. Do not use the
// originating worker's local queue as a stand-in for the independent host.
export function bindExactIndependentWorkReview({
 invokeIssuer,routing,sourceRef,stageIntent,recordWakeAck,sendSigned,now=Date.now
}={}){
 if(!source.test(sourceRef??'')||![invokeIssuer,stageIntent,recordWakeAck,sendSigned,now].every(f=>typeof f==='function')||
  !bindVerifierWakeSender({routing,readIssuer:()=>null,sendSigned,now}))return null;
 return async request=>{
  const {owner_id,original_event_id,target_observation_id,target_receipt_sha256}=request??{};
  if(Object.keys(request??{}).length!==4||![owner_id,original_event_id,target_observation_id].every(x=>uuid.test(x??''))||
   owner_id!==routing.owner||original_event_id===target_observation_id||!sha.test(target_receipt_sha256??''))return held();
  const notice={owner_id,target_observation_id,target_receipt_sha256};
  try{
   const ready=await invokeIssuer({p_owner:owner_id,p_original:original_event_id,p_target:target_observation_id,p_target_receipt:target_receipt_sha256});
   const current=()=>ready?.status==='EXACT_WORK_VERIFIER_SCOPE_RECORDED'&&
    Object.entries(notice).every(([k,v])=>ready[k]===v)&&ready.source_ref===sourceRef&&
    ready.readiness_sha256===routing.policy&&uuid.test(ready.source_grant_id??'')&&ready.read_only===true&&
    ready.execution_authorized===false&&ready.independently_qualified===false&&Date.parse(ready.expires_at)>now();
   if(!current())return held();
   const sendWake=bindVerifierWakeSender({routing,readIssuer:()=>current()?ready:null,sendSigned,now});
   const continuation=bindRecoverableVerifierWake({stageIntent,recordWakeAck,sendWake});
   const outcome=await continuation(notice);
   // A signed ack is delivery evidence only. Never advertise a verdict.
   if(outcome?.status==='VERIFIER_WAKE_ACKNOWLEDGED'&&outcome.verification_received===false&&current())
    return {...notice,status:'EXACT_INDEPENDENT_WORK_REVIEW_DELIVERY_CONFIRMED',
     execution_authorized:false,independently_verified:false};
   // Request existing queue redelivery only for an exact durable intent. A
   // missing grant or a closed scope must never trigger a new investigation.
   if(outcome?.status==='VERIFIER_WAKE_PENDING'&&outcome.verification_received===false&&current())
    return {...notice,status:'EXACT_INDEPENDENT_WORK_REVIEW_TRANSPORT_RETRY_REQUIRED',
     execution_authorized:false,independently_verified:false};
  }catch{
   // The saved discovery is still valid. Failure to stage or deliver is not
   // independent evidence and does not invalidate or replay the reasoning.
  }
  return held();
 };
}
