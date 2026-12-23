const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const topic='reality-universe-independent-outcome-v1';
const hold=()=>({status:'WAITING_FOR_SEPARATE_SOURCE',execution_authorized:false,independently_verified:false});

// Uses the existing private source issuer and existing verifier queue. The
// host opts in only with a real independent provider profile configured.
export function bindExactIndependentWorkReview({invokeIssuer,queue,sourceRef,now=Date.now}={}){
 if(typeof invokeIssuer!=='function'||typeof queue?.send!=='function'||
  !/^provider:reality-independent-work-review:[a-f0-9]{64}$/.test(sourceRef??''))return null;
 return async request=>{
  const {owner_id,original_event_id,target_observation_id,target_receipt_sha256}=request??{};
  if(Object.keys(request??{}).length!==4||![owner_id,original_event_id,target_observation_id].every(x=>uuid.test(x??''))||
   original_event_id===target_observation_id||!sha.test(target_receipt_sha256??''))return hold();
  const exact={owner_id,target_observation_id,target_receipt_sha256};
  const ready=await invokeIssuer({p_owner:owner_id,p_original:original_event_id,p_target:target_observation_id,p_target_receipt:target_receipt_sha256});
  if(ready?.status!=='EXACT_WORK_VERIFIER_SCOPE_RECORDED'||!Object.entries(exact).every(([k,v])=>ready[k]===v)||
   ready.source_ref!==sourceRef||!uuid.test(ready.source_grant_id??'')||
   ready.read_only!==true||ready.execution_authorized!==false||ready.independently_qualified!==false||
   !(Date.parse(ready.expires_at)>now()))return hold();
  const sent=await queue.send(topic,exact,{idempotencyKey:'work-independent-review:'+target_observation_id+':'+target_receipt_sha256});
  if(typeof sent?.messageId!=='string'||!sent.messageId)throw Error('EXACT_WORK_VERIFIER_DELIVERY_UNCONFIRMED');
  return {status:'EXACT_INDEPENDENT_WORK_REVIEW_DELIVERY_CONFIRMED',...exact,execution_authorized:false,independently_verified:false};
 };
}
