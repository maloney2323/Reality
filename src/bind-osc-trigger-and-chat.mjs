import {oscDigest,oscIdentity} from './bind-osc-signed-worker.mjs';
const hash=/^sha256:[a-f0-9]{64}$/;
const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const falseAuthority={execution_authorized:false,installation_authorized:false,new_source_access_authorized:false};
const kind='REALITY_OSC_OBSERVATION_V1';
const effect='READ_ONLY_OPERATIONAL_ADVISORY';
const equal=(a,b)=>oscDigest(a)===oscDigest(b);
const safe=status=>Object.freeze({status,...falseAuthority,original_job_completed:false});
const same=(a,b,keys)=>keys.every(k=>Object.hasOwn(a,k)&&Object.hasOwn(b,k)&&a[k]===b[k]);
const scopeKeys=['owner','root','worldline','obligation','head','revision','authorityDoc','ledgerScope','wake','observedAt'];
// Register as a narrow handler of the existing Trigger, not a timer, queue or
// HTTP endpoint. The existing verifier performs cryptographic validation; the
// verifier's immutable binding must be distinguished from the untrusted notice.
export function bindOscTriggerIngress({verifyTriggerDelivery,readScopedProjection,writeVerifiedWake,runWorker,deployment,now=Date.now}={}){
 if(!/^dpl_[A-Za-z0-9]{8,96}$/.test(deployment??'')||
 ![verifyTriggerDelivery,readScopedProjection,writeVerifiedWake,runWorker].every(f=>typeof f==='function'))
   throw Error('OSC_EXISTING_TRIGGER_AND_LEDGER_REQUIRED');
 return async notice=>{
  if(notice?.kind!==kind||!uuid.test(notice.eventId??'')||!uuid.test(notice.deliveryNonce??'')||
     Object.keys(notice).some(k=>!['kind','eventId','deliveryNonce','signedEnvelope'].includes(k)))
    return safe('OSC_EXACT_SIGNED_NOTICE_REQUIRED');
  const q=await verifyTriggerDelivery(notice.signedEnvelope);
  if(q?.status!=='VERIFIED_EXACT_TRIGGER_DELIVERY'||q.kind!==kind||q.eventId!==notice.eventId||
     q.deliveryNonce!==notice.deliveryNonce||q.deployment!==deployment||q.effect!==effect||
     q.execution_authorized!==false||q.installation_authorized!==false||
     !uuid.test(q.grantId??'')||!uuid.test(q.channelId??'')||!hash.test(q.deliveryReceipt??'')||
     !hash.test(q.projectionDigest??'')||!Number.isFinite(Date.parse(q.expiresAt??''))||Date.parse(q.expiresAt)<=now()||
     ![q.owner,q.root,q.worldline].every(x=>uuid.test(x??''))||q.wake!==q.eventId||
     !Number.isFinite(Date.parse(q.observedAt??''))||Date.parse(q.observedAt)>now()||
     !['OPEN_OBLIGATION','SYSTEM_SCOPE'].includes(q.subjectKind)||
     (q.subjectKind==='SYSTEM_SCOPE'&&(q.obligation!=='system:'+q.root||q.obligationOpen!==false))||
     (q.subjectKind==='OPEN_OBLIGATION'&&q.obligationOpen!==true))
   return safe('OSC_SIGNED_OBSERVATION_SCOPE_REJECTED');
  const p=await readScopedProjection({signedScope:Object.freeze({...q})});
  if(!p||p.canonical!==true||!same(p,q,scopeKeys.filter(x=>!['wake','authorityDoc','observedAt'].includes(x)))||
     oscDigest(p)!==q.projectionDigest)
   return safe('OSC_AUTHORIZED_PROJECTION_NOT_CURRENT');
  const s={...oscIdentity(q),eventId:q.eventId,deliveryNonce:q.deliveryNonce,deployment:q.deployment,
   projectionDigest:q.projectionDigest,deliveryReceipt:q.deliveryReceipt,channelId:q.channelId,expiresAt:q.expiresAt,
   subjectKind:q.subjectKind,obligationOpen:q.obligationOpen,effect,current:true,scope_verified:true,
   status:'CURRENT_SIGNED_OPERATIONAL_ADVISORY_SCOPE',verified_signed_delivery:true,read_only:true,...falseAuthority};
  if(await writeVerifiedWake({grantId:q.grantId,signedScope:s,projection:p})!==true)return safe('OSC_WAKE_NOT_ADMITTED');
  return runWorker({eventId:q.eventId,deliveryNonce:q.deliveryNonce});
 };
}

export function bindOscChatIssuerPorts({callChatIssuer,readConfirmedOwnerDecision}={}){
 if(typeof callChatIssuer!=='function'||typeof readConfirmedOwnerDecision!=='function')
  throw Error('OSC_AUTHENTICATED_EXISTING_CHAT_ISSUER_REQUIRED');
 return Object.freeze({
  readExactPending:({owner,channelId,requestId})=>callChatIssuer('reality_osc_chat_exact_card_v1',
   {owner_id:owner,channel_id:channelId,request_id:requestId}),
  approveWithExistingIssuer:async x=>{
   const d=await readConfirmedOwnerDecision(Object.freeze({...x}));
   if(d?.status!=='AUTHENTICATED_OWNER_APPROVAL_RECORDED'||d.approvalSurface!=='REALITY_CHAT'||
      d.explicitOwnerAction!==true||!same(d,x,['owner','channelId','requestId','fingerprint','capCents','requestDigest'])||
      !hash.test(d.issuerDecisionReceipt??'')||d.effect!==effect) return null;
   return callChatIssuer('reality_osc_chat_confirm_exact_cap_v1',{p:{...x,
    approvalSurface:'REALITY_CHAT',explicitOwnerAction:true,issuerDecisionReceipt:d.issuerDecisionReceipt}});
  }
 });
}
