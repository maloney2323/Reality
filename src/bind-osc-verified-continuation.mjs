// Glue for the existing Independent Verifier, Learning Chain, and Governed
// Auto Trigger. This never mints receipts, authorizes reasoning, or invents a
// next investigation. Mount only in the separately authenticated verifier host.
import {projectExternalOutcomeExperience} from './reality-learning-chain-v0.1.js';
const h=/^sha256:[a-f0-9]{64}$/;
const u=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const dep=/^dpl_[a-zA-Z0-9]{8,96}$/;
const safe=status=>Object.freeze({status,execution_authorized:false,installation_authorized:false,model_spend_authorized:false});
const equals=(a,b,keys)=>keys.every(k=>a?.[k]===b?.[k]);
const put=Object.hasOwn;
export function bindOscVerifiedContinuation({readCurrentAdvisory,readIndependentPair,readLearningReturn,
 readGovernedSuccessor,publishSignedWake,now=Date.now}={}){
 if(![readCurrentAdvisory,readIndependentPair,readLearningReturn,readGovernedSuccessor,publishSignedWake,now]
    .every(f=>typeof f==='function'))throw Error('OSC_SEPARATE_EXISTING_CONTINUATION_PORTS_REQUIRED');
 return async locator=>{
  const fields=['owner','parentWake','advisoryReceipt','verificationReceipt','deployment'];
  if(!locator||Object.keys(locator).length!==fields.length||!fields.every(k=>put(locator,k))||
     ![locator.owner,locator.parentWake].every(x=>u.test(x??''))||
     ![locator.advisoryReceipt,locator.verificationReceipt].every(x=>h.test(x??''))||!dep.test(locator.deployment??''))
   return safe('OSC_EXACT_VERIFIER_LOCATOR_REQUIRED');
  const id=Object.freeze({...locator});
  const parent=await readCurrentAdvisory(id);
  const {first,final}=parent??{};
  if(!equals(parent,id,['owner','parentWake','advisoryReceipt','deployment'])||parent.current!==true||
     parent.durable!==true||parent.execution_authorized!==false||
     !u.test(parent.worldline??'')||!u.test(parent.observationId??'')||
     first?.schema!=='reality-signal-integrity-receipt-v1'||final?.schema!==first.schema||
     first.source!=='OPERATIONAL_CONTINUITY_READBACK'||final.source!=='MODEL_INVESTIGATION'||
     first.parent_packet_id!==null||final.parent_packet_id!==first.packet_id||
     first.raw_content_digest!==parent.input||final.raw_content_digest!==parent.output||
     first.semantic_accuracy_verified!==false||final.semantic_accuracy_verified!==false||
     first.execution_authorized!==false||final.execution_authorized!==false||
     !h.test(parent.input??'')||!h.test(parent.output??''))
   return safe('OSC_DURABLE_SIGNAL_LINEAGE_UNCONFIRMED');
  const pair=await readIndependentPair(id);
  const exp=pair?.qualification==='AUTHORIZED_INDEPENDENT_FINDING_READBACK'&&pair.current===true&&
     u.test(pair.verifierIdentity??'')&&u.test(parent.workerIdentity??'')&&pair.verifierIdentity!==parent.workerIdentity?
     projectExternalOutcomeExperience({...pair,ownerId:id.owner,asOf:now()}):null;
  if(!exp||!exp.verification_known_at||exp.observation_id!==parent.observationId||
    exp.observation_receipt_sha256!==id.advisoryReceipt||exp.verification_receipt_sha256!==id.verificationReceipt)
   return safe('OSC_INDEPENDENT_FINDING_EVIDENCE_UNCONFIRMED');

  const scope=Object.freeze({...id,worldline:parent.worldline,verificationId:exp.verification_id});
  const experience=await readLearningReturn(scope);
  if(experience?.status!=='CURRENT_VERIFIED_EXPERIENCE_RETURN'||
     !equals(experience,scope,[...fields,'worldline','verificationId'])||
     !h.test(experience.learningReceipt??'')||experience.disposition!==exp.disposition||
     experience.durable!==true||experience.execution_authorized!==false)
   return safe('OSC_DURABLE_VERIFIED_LEARNING_RETURN_UNCONFIRMED');
  const next=await readGovernedSuccessor(Object.freeze({...scope,learningReceipt:experience.learningReceipt}));
  if(next==null)return safe('OSC_NO_GOVERNED_SUCCESSOR');
  if(next.status!=='OSC_GOVERNED_SUCCESSOR_READY'||!equals(next,scope,[...fields,'worldline','verificationId'])||
     next.learningReceipt!==experience.learningReceipt||next.execution_authorized!==false||
     next.installation_authorized!==false||next.reasoning_authorized!==false||
     !h.test(next.triggerReceipt??'')||!u.test(next.notice?.eventId??'')||
     !u.test(next.notice?.deliveryNonce??'')||next.notice.eventId===id.parentWake||
     next.notice.kind!=='REALITY_OSC_OBSERVATION_V1'||!next.notice.signedEnvelope||typeof next.notice.signedEnvelope!=='object'||
     Object.keys(next.notice).length!==4)
   return safe('OSC_GOVERNED_SUCCESSOR_SCOPE_UNCONFIRMED');
  // Native durable admission and the existing queue's idempotency key are
  // required; a queue receipt is not proof the next investigation ran.
  const p=await readCurrentAdvisory(id),v=await readIndependentPair(id),l=await readLearningReturn(scope);
  const checked=v?.current===true&&v.verifierIdentity===pair.verifierIdentity&&v.qualification===pair.qualification?
    projectExternalOutcomeExperience({...v,ownerId:id.owner,asOf:now()}):null;
  if(!equals(p,parent,['owner','parentWake','advisoryReceipt','worldline','deployment','input','output','current'])||
     !equals(checked,exp,['observation_id','observation_receipt_sha256','verification_id','verification_receipt_sha256','disposition','verification_known_at'])||
     !equals(l,experience,[...fields,'status','durable','learningReceipt','execution_authorized','worldline','verificationId']))
    return safe('OSC_CONTINUATION_REVOKED_OR_CHANGED');
  const sent=await publishSignedWake(Object.freeze({...next.notice}),{
   idempotencyKey:'osc-verified-successor:'+next.notice.eventId+':'+experience.learningReceipt.slice(7)});
  return safe(typeof sent?.messageId==='string'&&sent.messageId?
   'OSC_GOVERNED_SUCCESSOR_ENQUEUED_NOT_EXECUTED':'OSC_SUCCESSOR_DELIVERY_UNCONFIRMED');
 };
}
