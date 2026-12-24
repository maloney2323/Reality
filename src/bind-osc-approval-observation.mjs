// Reuse the existing Governed Auto Trigger delivery. This notice asks the
// receiver to observe a durable owner decision; it is not approval or a grant.
import {oscDigest} from './bind-osc-signed-worker.mjs';
export const OSC_APPROVAL_OBSERVATION_KIND='REALITY_OSC_APPROVAL_OBSERVATION_V1';
const topic='reality-universe-external-evidence-v1';
const effect='READ_ONLY_OPERATIONAL_ADVISORY';
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const exact=['owner','channelId','requestId','fingerprint','requestDigest','capCents'];
const keys=['kind','deployment','observeUntil',...exact];
const hold=status=>({status,execution_authorized:false,installation_authorized:false,new_source_access_authorized:false});
const observationWindow=120_000;
const match=(a,b)=>exact.every(k=>Object.hasOwn(a,k)&&a[k]===b[k]);
const nonExecuting=r=>r?.execution_authorized===false&&r.installation_authorized===false&&r.new_source_access_authorized===false;
export function bindOscApprovalObservation({queue,owner,deployment,readExactOutcome,runWorker,now=Date.now}={}){
 if(!uuid.test(owner??'')||!/^dpl_[a-zA-Z0-9]{8,96}$/.test(deployment??'')||
    typeof queue?.send!=='function'||typeof readExactOutcome!=='function'||typeof runWorker!=='function')return null;
 const valid=packet=>packet&&Object.keys(packet).length===keys.length&&keys.every(k=>Object.hasOwn(packet,k))&&
  packet.kind===OSC_APPROVAL_OBSERVATION_KIND&&packet.deployment===deployment&&packet.owner===owner&&
  ['channelId','requestId'].every(k=>uuid.test(packet[k]??''))&&['fingerprint','requestDigest'].every(k=>sha.test(packet[k]??''))&&
  Number.isSafeInteger(packet.capCents)&&packet.capCents>=1&&Number.isSafeInteger(packet.observeUntil);
 const arm=async (basis,expiresAt)=>{
  const expiry=Date.parse(expiresAt??'');
  if(!Number.isFinite(expiry)||expiry<=now())return null;
  const packet={kind:OSC_APPROVAL_OBSERVATION_KIND,deployment,observeUntil:Math.min(expiry,now()+observationWindow),
   ...Object.fromEntries(exact.map(k=>[k,basis?.[k]]))};
  if(!valid(packet))return null;
  const sent=await queue.send(topic,packet,{idempotencyKey:'osc-approval:'+oscDigest([deployment,...exact.map(k=>packet[k])]).slice(7),
   retentionSeconds:300});
  if(typeof sent?.messageId!=='string'||!sent.messageId)return null;
  return hold('OSC_APPROVAL_OBSERVATION_ARMED');
 };
 // Must be mounted behind the existing authenticated queue callback. Only the
 // private readback can resolve the original event/nonce and committed quote.
 const deliverAuthenticated=async(packet,metadata)=>{
  if(metadata?.topicName!==topic||!valid(packet)||packet.observeUntil<=now()||
     packet.observeUntil>now()+observationWindow)return hold('OSC_APPROVAL_OBSERVATION_NOT_ADMITTED');
  const r=await readExactOutcome(Object.freeze({...packet}));
  if(r?.status==='OSC_APPROVAL_OR_QUOTE_PENDING')throw Error('OSC_APPROVAL_OR_QUOTE_NOT_COMMITTED');
  if(!['OSC_EXACT_APPROVAL_AND_QUOTE_CURRENT','OSC_EXACT_APPROVAL_AWAITING_QUOTE'].includes(r?.status)||!match(r,packet)||
     r.deployment!==deployment||r.effect!==effect||r.approvalSurface!=='REALITY_CHAT'||!nonExecuting(r)||
     !uuid.test(r.eventId??'')||!uuid.test(r.deliveryNonce??'')||
     !sha.test(r.permitReceipt??'')||(r.status==='OSC_EXACT_APPROVAL_AND_QUOTE_CURRENT'&&!sha.test(r.quoteReceipt??''))||
     !Number.isFinite(Date.parse(r.expiresAt??''))||Date.parse(r.expiresAt)<=now())
    return hold('OSC_APPROVAL_OBSERVATION_NOT_ADMITTED');
  // The worker rereads the current grant, state, permit and quote before
  // reserving. Duplicate deliveries recover the response/advisory in Ledger.
  return runWorker({eventId:r.eventId,deliveryNonce:r.deliveryNonce});
 };
 return Object.freeze({arm,deliverAuthenticated});
}
