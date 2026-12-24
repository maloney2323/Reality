import {bindVerifierWakeReceiver} from './reality-exact-work-verifier-wake-v1.mjs';

const topic='reality-universe-independent-outcome-v1';
const rpc='reality_exact_work_verifier_wake_delivery_v1';
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const dep=/^dpl_[A-Za-z0-9]{8,96}$/;
const keys=['owner_id','target_observation_id','target_receipt_sha256'];
const same=(a,n)=>keys.every(k=>a?.[k]===n?.[k]);
const noticeShape=n=>n&&Object.keys(n).length===keys.length&&
 uuid.test(n.owner_id??'')&&uuid.test(n.target_observation_id??'')&&sha.test(n.target_receipt_sha256??'');
const routeShape=r=>uuid.test(r?.owner??'')&&dep.test(r?.sender??'')&&dep.test(r?.recipient??'')&&
 r.sender!==r.recipient&&sha.test(r.policy??'');

// Sender-side, exact deployment transport receipt. This uses the existing
// private RPC client, not any URLs, policy or identity read from a notice.
export function bindExactWorkVerifierNativeWakePorts({routing,invokeNative,env=process.env}={}){
 if(!routeShape(routing)||typeof invokeNative!=='function'||
  env.VERCEL_ENV!=='preview'||env.VERCEL_DEPLOYMENT_ID!==routing.sender||
  env.VERCEL_TARGET_ENV==='reality-verifier')return null;
 const {owner,sender,recipient,policy}=routing;
 const step=async(phase,notice,intent_id=null,fingerprint=null)=>{
  if(!noticeShape(notice)||notice.owner_id!==owner)return null;
  const r=await invokeNative(rpc,{p_phase:phase,p_owner:owner,p_target:notice.target_observation_id,
   p_receipt:notice.target_receipt_sha256,p_sender:sender,p_recipient:recipient,p_policy:policy,
   p_intent:intent_id,p_fingerprint:fingerprint});
  if(!same(r,notice)||!uuid.test(r?.intent_id??'')||!sha.test(r?.wake_fingerprint??'')||
   r.execution_authorized!==false||r.verification_received!==false||
   !['VERIFIER_WAKE_PENDING','VERIFIER_WAKE_ACKNOWLEDGED'].includes(r.status)||
   (phase==='ack'&&(r.status!=='VERIFIER_WAKE_ACKNOWLEDGED'||r.intent_id!==intent_id||r.wake_fingerprint!==fingerprint)))return null;
  return r;
 };
 return {
  stageIntent:notice=>step('stage',notice),
  // Internal caller invokes this only after signed recipient ACK validated.
  recordWakeAck:({intent_id,notice,wake_fingerprint}={})=>uuid.test(intent_id??'')&&sha.test(wake_fingerprint??'')?
   step('ack',notice,intent_id,wake_fingerprint):null
 };
}

// Receiver-side, deliberately reuses the separately authenticated scope
// resolver from the exact verifier host. Nothing from the resolver except
// validation of exact identity is forwarded to the local queue.
export function bindExactWorkVerifierLocalWake({
 routing,verifierProfile,resolveExactVerifierScope,queue,env=process.env,now=Date.now
}={}){
 if(!routeShape(routing)||typeof resolveExactVerifierScope!=='function'||typeof queue?.send!=='function'||
  env.VERCEL_ENV!=='preview'||env.VERCEL_TARGET_ENV!=='reality-verifier'||
  env.VERCEL_DEPLOYMENT_ID!==routing.recipient||
  verifierProfile?.verifier_deployment_id!==routing.recipient||verifierProfile?.owner!==routing.owner||
  verifierProfile?.readiness_sha256!==routing.policy||
  !/^provider:reality-independent-work-review:[a-f0-9]{64}$/.test(verifierProfile?.source_ref??''))return null;
 return bindVerifierWakeReceiver({routing,now,
  readScopedAllowance:async notice=>{
   const scope=await resolveExactVerifierScope(notice);
   if(scope?.owner!==notice.owner_id||scope.target!==notice.target_observation_id||
    scope.receipt!==notice.target_receipt_sha256||scope.source_system!=='reality-independent-work-review'||
    scope.source_ref!==verifierProfile.source_ref||!uuid.test(scope.allowance??'')||!(Date.parse(scope.expires_at)>now()))return null;
   return {...notice,source_system:scope.source_system,verification_authorized:true};
  },
  enqueueLocal:(notice,options)=>queue.send(topic,notice,options)
 });
}
