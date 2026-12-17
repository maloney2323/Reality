import { createHash, createHmac, timingSafeEqual } from 'node:crypto';
import { DEADLINE_TOPIC } from './reality-ppf-deadline-delivery-adapter-v1.js';
import { bindDeadlineQualification } from './reality-ppf-deadline-qualification-binding-v1.js';

export const DEADLINE_CONFIRMATION_TOPIC='reality-ppf-deadline-confirmation-qualification-v1';
const SCHEMA='reality-ppf-owner-deadline-intent-v1';
const CEO_SCHEMA='reality-owner-deadline-one-ceo-review-intent-v1';
const TTL=86_400;
const UUID=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const SHA=/^sha256:[0-9a-f]{64}$/;
const MAC=/^[0-9a-f]{64}$/;
const iso=value=>typeof value==='string' && Number.isFinite(Date.parse(value)) &&
 new Date(value).toISOString()===value;

// This is the entry point for an isolate's authenticated owner route and
// QueueClient callback, not a public route. Durable ingress is accepted BEFORE
// a Ledger confirmation is attempted, so a terminated publisher can be retried
// by the same delivery. It does not depend on any different event or a scan.
export function bindRecoverableDeadlineIngress({
 environment, enabled, deploymentId, attestationKey, ledger, queue, now=Date.now, scope='shift', onExecutiveReviewEvidence=null, executiveReviewDb=null, standaloneUniverseBindings=null, standaloneUniverseReview=undefined, standaloneUniverseFresh=undefined
}) {
 if(environment!=='preview'||enabled!==true||typeof deploymentId!=='string'||
    !/^[a-zA-Z0-9_-]{8,128}$/.test(deploymentId)||!Buffer.isBuffer(attestationKey)||attestationKey.length<32)
  throw new Error('ISOLATED_DEADLINE_INGRESS_NOT_CONFIGURED');
 const standalone=scope==='saved-request';
 const schema=standalone?'reality-ppf-saved-request-deadline-intent-v1':SCHEMA;
 const bound=bindDeadlineQualification({environment,enabled,ledger,queue,now,scope,onExecutiveReviewEvidence,executiveReviewDb,standaloneUniverseBindings,standaloneUniverseReview,standaloneUniverseFresh});
 const ceoAvailable=!standalone&&(onExecutiveReviewEvidence!==null||executiveReviewDb!==null);
 const signedParts=intent=>[intent.schema,deploymentId,intent.ownerId,intent.packetId,intent.confirmationId,
  intent.dueAt,intent.expectedContinuityHead,intent.confirmedAt];
 const mac=intent=>createHmac('sha256',attestationKey).update(JSON.stringify(signedParts(intent))).digest('hex');
 const validIntent=intent=>intent && (intent.schema===schema||ceoAvailable&&intent.schema===CEO_SCHEMA) && intent.deploymentId===deploymentId &&
  typeof intent.ownerId==='string'&&UUID.test(intent.ownerId)&&
  typeof intent.packetId==='string'&&UUID.test(intent.packetId)&&
  typeof intent.confirmationId==='string'&&UUID.test(intent.confirmationId)&&
  typeof intent.expectedContinuityHead==='string'&&SHA.test(intent.expectedContinuityHead)&&
  iso(intent.dueAt)&&iso(intent.confirmedAt)&&Date.parse(intent.dueAt)>Date.parse(intent.confirmedAt);

 async function enqueue({session,packetId,sourceId,confirmationId,dueAt,expectedContinuityHead},intentSchema){
  if(standalone && packetId!==undefined || !standalone && sourceId!==undefined)
   throw new Error('EXACT_DEADLINE_SCOPE_REQUIRED');
  const intent={schema:intentSchema,deploymentId,ownerId:session?.user_id,packetId:standalone?sourceId:packetId,confirmationId,
   dueAt,expectedContinuityHead,confirmedAt:new Date(now()).toISOString()};
  if(!validIntent(intent)) throw new Error('EXACT_OWNER_DEADLINE_REQUIRED');
  const token={...intent,mac:mac(intent)};
  const key=createHmac('sha256',attestationKey).update(JSON.stringify([
   intentSchema,deploymentId,intent.ownerId,intent.packetId,confirmationId
  ])).digest('hex');
  const accepted=await queue.send(DEADLINE_CONFIRMATION_TOPIC,token,{retentionSeconds:TTL,idempotencyKey:key});
  if(typeof accepted?.messageId!=='string'||!accepted.messageId) throw new Error('DEADLINE_INGRESS_ACCEPTANCE_UNCONFIRMED');
  return {status:'DEADLINE_CONFIRMATION_QUEUED_NOT_YET_RECORDED',messageId:accepted.messageId,execution_authorized:false};
 }
 return {
  // Both functions must be called with the verified same-origin owner session
  // from the trusted route. Ordinary deadline confirmation cannot opt in.
  acceptOwnerConfirmation:input=>enqueue(input,schema),
  async acceptOwnerConfirmationWithCeoReview(input){
   if(!ceoAvailable||input?.confirmedCeoReview!=='ONE_ADVISORY_DEADLINE_REVIEW')
    throw Error('EXPLICIT_OWNER_CEO_REVIEW_CONFIRMATION_REQUIRED');
   return enqueue(input,CEO_SCHEMA);
  },
  // The SDK validates the provider callback before invoking this handler.
  // Reject unrelated/malformed deliveries; throw for recoverable failures so
  // the provider can redeliver this SAME confirmation until it is acknowledged.
  queueCallback:queue.handleNodeCallback(async (payload,metadata)=>{
   if(metadata?.topicName===DEADLINE_TOPIC) return bound.deliverAuthenticated(payload,metadata);
   if(metadata?.topicName!==DEADLINE_CONFIRMATION_TOPIC||Object.keys(payload??{}).length!==9||
      !validIntent(payload)||typeof payload.mac!=='string'||!MAC.test(payload.mac)||
      !timingSafeEqual(Buffer.from(payload.mac,'hex'),Buffer.from(mac(payload),'hex')))
    return {status:'DEADLINE_INGRESS_REJECTED'};
   const elapsed=now()-Date.parse(payload.confirmedAt);
   if(!Number.isFinite(elapsed)||elapsed<0) throw new Error('DEADLINE_INGRESS_CLOCK_UNVERIFIED');
   // Delivery outside the acceptance window must not create an observation.
   if(elapsed>TTL*1000) return {status:'DEADLINE_INGRESS_EXPIRED'};
   return bound.confirmAndPublish({
    session:{user_id:payload.ownerId},...(standalone?{sourceId:payload.packetId}:{packetId:payload.packetId}),
    confirmationId:payload.confirmationId,dueAt:payload.dueAt,
    expectedContinuityHead:payload.expectedContinuityHead,confirmedAt:payload.confirmedAt,
    ...(payload.schema===CEO_SCHEMA?{ceoApprovalReceipt:'sha256:'+createHash('sha256')
     .update(JSON.stringify([...signedParts(payload),payload.mac])).digest('hex')}: {})
   });
  })
 };
}
