import {createHmac,createHash,timingSafeEqual} from 'node:crypto';
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const dep=/^dpl_[a-zA-Z0-9]{8,96}$/;
const fields=['owner_id','target_observation_id','target_receipt_sha256'];
const domain='reality-exact-work-verifier-wake-v1';
const digest=v=>'sha256:'+createHash('sha256').update(v).digest('hex');
const scope=(n)=>n&&Object.keys(n).length===3&&uuid.test(n.owner_id)&&uuid.test(n.target_observation_id)&&sha.test(n.target_receipt_sha256);
const canon=(n)=>Object.fromEntries(fields.map(k=>[k,n[k]]));
const eq=(a,b)=>fields.every(k=>a?.[k]===b?.[k]);
const keyShape=k=>typeof k==='string'&&/^[a-f0-9]{64}$/.test(k);
const tag=(key,value)=>createHmac('sha256',Buffer.from(key,'hex')).update(value).digest('hex');
function validTag(key,value,supplied){
 if(!keyShape(supplied))return false;
 return timingSafeEqual(Buffer.from(tag(key,value),'hex'),Buffer.from(supplied,'hex'));
}
const token=(p,k)=>typeof p?.[k]==='string'&&dep.test(p[k]);
function profile(p){return p&&token(p,'sender')&&token(p,'recipient')&&p.sender!==p.recipient&&uuid.test(p.owner)&&sha.test(p.policy)&&keyShape(p.noticeKey);}
const bind=(p,n,i)=>JSON.stringify([domain,p.sender,p.recipient,p.policy,...fields.map(k=>n[k]),i]);
const ack=(p,fp,msg)=>JSON.stringify([domain,'ACK',p.sender,p.recipient,fp,msg]);
const allowed=(a,n,p)=>a?.status==='EXACT_WORK_VERIFIER_SCOPE_RECORDED'&&eq(a,n)&&a.readiness_sha256===p.policy&&
 a.execution_authorized===false&&a.verification_received!==true;
export function bindVerifierWakeSender({routing,readIssuer,sendSigned,now=Date.now}={}){
 if(!profile(routing)||typeof readIssuer!=='function'||typeof sendSigned!=='function')return null;
 return async input=>{
  if(!scope(input)||input.owner_id!==routing.owner)return null;
  const n=canon(input);
  if(!allowed(await readIssuer(n),n,routing))return null;
  const issued=now(),body={notice:n,issued,mac:tag(routing.noticeKey,bind(routing,n,issued))};
  const fp=digest(bind(routing,n,0)); // retry identity independent of wall time
  const r=await sendSigned(body);
  if(r?.status!=='VERIFIER_WAKE_ENQUEUED'||r?.wake_fingerprint!==fp||
  typeof r.message_id!=='string'||r.message_id.length>150||!validTag(routing.noticeKey,ack(routing,fp,r.message_id),r.ack_mac))return null;
  return {status:r.status,wake_fingerprint:fp,verification_received:false,execution_authorized:false};
 };
}
export function bindVerifierWakeReceiver({routing,readScopedAllowance,enqueueLocal,now=Date.now}={}){
 if(!profile(routing)||typeof readScopedAllowance!=='function'||typeof enqueueLocal!=='function')return null;
 return async body=>{
  const n=body?.notice,t=body?.issued,s=now();
  if(!body||Object.keys(body).length!==3||!scope(n)||n.owner_id!==routing.owner||
    !Number.isSafeInteger(t)||t>s+1000||s-t>20000||!validTag(routing.noticeKey,bind(routing,n,t),body.mac))return null;
  const a=await readScopedAllowance(n);
  if(!a||!eq(a,n)||a.source_system!=='reality-independent-work-review'||a.verification_authorized!==true)return null;
  const fp=digest(bind(routing,n,0));
  const queued=await enqueueLocal(canon(n),{idempotencyKey:fp});
  const mid=queued?.messageId;
  if(typeof mid!=='string'||!mid||mid.length>150)return null;
  return {status:'VERIFIER_WAKE_ENQUEUED',wake_fingerprint:fp,message_id:mid,ack_mac:tag(routing.noticeKey,ack(routing,fp,mid)),
   verification_received:false,execution_authorized:false};
 };
}

// The existing Continuity/Auto Trigger store owns retry; an ambiguous HTTP
// reply never completes the pending intent or authorizes another model call.
export function bindRecoverableVerifierWake({stageIntent,recordWakeAck,sendWake}={}){
 if([stageIntent,recordWakeAck,sendWake].some(fn=>typeof fn!=='function'))return null;
 return async notice=>{
  if(!scope(notice))return null;
  const pending=await stageIntent(canon(notice));
  if(!eq(pending,notice)||typeof pending.intent_id!=='string'||!pending.intent_id||
   !['VERIFIER_WAKE_PENDING','VERIFIER_WAKE_ACKNOWLEDGED'].includes(pending.status))return null;
  if(pending.status==='VERIFIER_WAKE_ACKNOWLEDGED')return {status:pending.status,intent_id:pending.intent_id,verification_received:false};
  let ack;
  try{ack=await sendWake(canon(notice));}catch{return {status:pending.status,intent_id:pending.intent_id,verification_received:false};}
  if(ack?.status!=='VERIFIER_WAKE_ENQUEUED'||ack.verification_received!==false||
   ack.execution_authorized!==false||!sha.test(ack.wake_fingerprint??'')){
   return {status:pending.status,intent_id:pending.intent_id,verification_received:false};
  }
  let result;
  try{result=await recordWakeAck({intent_id:pending.intent_id,notice:canon(notice),wake_fingerprint:ack.wake_fingerprint});}
  catch{return {status:pending.status,intent_id:pending.intent_id,verification_received:false};}
  if(result?.status!=='VERIFIER_WAKE_ACKNOWLEDGED'||result?.intent_id!==pending.intent_id||
    result.wake_fingerprint!==ack.wake_fingerprint)return {status:pending.status,intent_id:pending.intent_id,verification_received:false};
  return {status:result.status,intent_id:result.intent_id,verification_received:false};
 };
}
