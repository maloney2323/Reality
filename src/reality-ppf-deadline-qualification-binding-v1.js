import { bindExecutiveDeadlineDecision } from './reality-ceo-deadline-decision-v1.js';
import { createDeadlineQualificationAdapter } from './reality-ppf-deadline-delivery-adapter-v1.js';

const shiftSql = {
 confirm: 'select reality_internal.confirm_ppf_business_deadline_v1($1,$2,$3,$4,$5,$6) as value',
 confirmWithCeo: 'select reality_internal.confirm_deadline_with_exact_ceo_review_v1($1,$2,$3,$4,$5,$6,$7) as value',
 read: 'select reality_internal.read_exact_ppf_business_deadline_v1($1) as value',
 pending: 'select reality_internal.read_ppf_business_deadline_publication_v1($1,$2,$3) as value',
 ack: 'select reality_internal.record_ppf_business_deadline_publication_v1($1,$2,$3,$4,$5) as value',
 observe: 'select reality_internal.observe_ppf_business_deadline_v1($1,$2) as value'
};

const savedRequestSql = {
 confirm: 'select reality_internal.confirm_ppf_saved_request_deadline_v1($1,$2,$3,$4,$5,$6) as value',
 read: 'select reality_internal.read_exact_ppf_saved_request_deadline_v1($1) as value',
 pending: 'select reality_internal.read_ppf_saved_request_deadline_publication_v1($1,$2,$3) as value',
 ack: 'select reality_internal.record_ppf_saved_request_deadline_publication_v1($1,$2,$3,$4,$5) as value',
 observe: 'select reality_internal.observe_ppf_saved_request_deadline_v1($1,$2) as value'
};

// For the isolated deployment entry points only. The caller binds the already
// authenticated owner session (not req.body), an isolated exact Ledger
// connection, and the official QueueClient. No production route is registered.
export function bindDeadlineQualification({ environment, enabled, ledger, queue, now, scope = 'shift', onExecutiveReviewEvidence = null, executiveReviewDb = null, standaloneUniverseBindings = null, standaloneUniverseReview = undefined, standaloneUniverseFresh = undefined }) {
 if (!['shift','saved-request'].includes(scope)) throw new Error('UNKNOWN_DEADLINE_SCOPE');
 const standalone = scope === 'saved-request';
 if(standaloneUniverseReview!==undefined&&(!standalone||!standaloneUniverseBindings||typeof standaloneUniverseReview!=='function'))
  throw Error('EXACT_STANDALONE_UNIVERSE_BINDINGS_REQUIRED');
 if(standaloneUniverseBindings!==null&&standaloneUniverseBindings!==true&&(!standalone||
    ['claimExact','readExact','recordExact'].some(k=>typeof standaloneUniverseBindings?.[k]!=='function')))
  throw Error('EXACT_STANDALONE_UNIVERSE_BINDINGS_REQUIRED');
 if(onExecutiveReviewEvidence!==null&&(standalone||typeof onExecutiveReviewEvidence!=='function'))
  throw new Error('CEO_REVIEW_REQUIRES_AUTHENTICATED_SHIFT_DEADLINE');
 if(executiveReviewDb!==null&&(standalone||onExecutiveReviewEvidence!==null||
     executiveReviewDb.strictSecrets!==true))
  throw new Error('CEO_REVIEW_REQUIRES_EXCLUSIVE_ISOLATED_OWNER_EVIDENCE_BINDING');
 // Only trusted preview composition can supply this binding. The model is
 // reached after the private one-use Ledger claim, never from the queue alone.
 const reviewEvidence=executiveReviewDb===null?onExecutiveReviewEvidence:bindExecutiveDeadlineDecision({
  ledger,readMission:async ownerId=>{
   const {Universe}=await import('./reality-universe-interface-v1.js');
   return Universe.readOwnerCustomerMission({ownerId,db:executiveReviewDb});
  },review:async context=>{
   const {reviewExecutiveAttention}=await import('./reality-model-gateway-v0.1.js');
   return reviewExecutiveAttention({context});
  }
 });
 const sql = standalone ? savedRequestSql : shiftSql;
 const call = async (key, args) => (await ledger.query(sql[key], args))?.rows?.[0]?.value;
 // This opt-in only selects the private binding. The Ledger, not the
 // callback configuration, checks the exact source and standing grant.
 if(standaloneUniverseBindings===true&&!standalone)
  throw Error('EXACT_STANDALONE_UNIVERSE_BINDINGS_REQUIRED');
 const standaloneLedger=async(phase,r)=>{
  // Keep the installed private signature. The record-only basis argument
  // carries the asserted predecessor separately; the Ledger checks both
  // while holding the exact source and inquiry grant.
  let recordingBasis=phase==='record'&&r.experience_basis_sha256?
   [r.basis_sha256,r.prior_advisory_receipt_sha256??'',r.experience_basis_sha256].join('|'):
   phase==='record'&&r.prior_advisory_receipt_sha256?
    r.basis_sha256+'|'+r.prior_advisory_receipt_sha256:r.basis_sha256??null;
  if(phase==='record'&&r.evidence_option_sha256){
   const parts=recordingBasis.split('|');
   recordingBasis=[parts[0],parts[1]??'',parts[2]??'',r.evidence_option_sha256].join('|');
  }
  const value=(await ledger.query(
   'select reality_internal.ppf_saved_request_universe_inquiry_v1($1,$2,$3,$4,$5,$6,$7,$8) as value',
   [phase,r.owner_id,r.event_id,r.source_ref,r.evidence_receipt_sha256,
    r.claim_id??null,recordingBasis,r.decision?JSON.stringify(r.decision):null]))?.rows?.[0]?.value;
  if(value?.status==='UNIVERSE_WAKE_LEASE_BUSY')throw Error(value.status);
  return value;
 };
 if(standaloneUniverseFresh&&(!standalone||standaloneUniverseBindings!==true||
   ['claimExact','readExact','readFreshEvidence','selectEvidence'].some(k=>typeof standaloneUniverseFresh[k]!=='function')))
  throw Error('EXACT_STANDALONE_UNIVERSE_FRESH_BINDING_REQUIRED');
 const universeBindings=standaloneUniverseBindings===true?{
  claimExact:async r=>{
   const lease=await standaloneLedger('claim',r);
   if(!standaloneUniverseFresh||lease?.status!=='UNIVERSE_EVIDENCE_WAKE_LEASED')return lease;
   const fresh=await standaloneUniverseFresh.claimExact({...r,claim_id:lease.claim_id});
   return fresh?.status==='SAVED_WORK_FRESH_INQUIRY_RESERVED'&&fresh.claim_id===lease.claim_id&&
    fresh.follow_up_model_reserved===true?{...lease,follow_up_model_reserved:true}:lease;
  },
  readExact:async r=>{
   const snapshot=await standaloneLedger('read',r);
   if(!standaloneUniverseFresh||snapshot?.status!=='UNIVERSE_EVIDENCE_WAKE_CURRENT')return snapshot;
   const fresh=await standaloneUniverseFresh.readExact(r);
   if(!fresh)return r.evidence_option_id?null:snapshot;
   if(fresh.status==='UNIVERSE_FRESH_READ_REQUIRED')return fresh;
   if(fresh.status!=='SAVED_WORK_FRESH_INQUIRY_CURRENT'||fresh.claim_id!==r.claim_id)return null;
   return {...snapshot,authorized_read_options:fresh.authorized_read_options,
    ...(r.evidence_option_id?{selected_observation:fresh.selected_observation,
     selected_option_id:fresh.selected_option_id,selected_option_sha256:fresh.selected_option_sha256}:{})};
  },
  recordExact:r=>standaloneLedger('record',r),
  ...(standaloneUniverseFresh?{readFreshEvidence:standaloneUniverseFresh.readFreshEvidence,
   selectEvidence:standaloneUniverseFresh.selectEvidence}:{})
 }:standaloneUniverseBindings;
 const read = id => call('read',[id]);
 const adapter = createDeadlineQualificationAdapter({
  environment, enabled, now, send:queue.send.bind(queue), readExactExpectation:read,
  reconsiderExactExpectation:async({expectationId,expectationReceipt,ownerId,shiftId})=>{
   const observation=await call('observe',[expectationId,expectationReceipt]);
   if(!reviewEvidence||!['OBSERVATION_RECORDED','OBSERVATION_ALREADY_RECORDED'].includes(observation?.status)||
     observation.executionAuthorized!==false||!/^sha256:[a-f0-9]{64}$/.test(observation.receipt??''))
    return observation;
   const event=(await ledger.query(
    'select reality_internal.read_exact_ceo_deadline_review_event_v1($1,$2,$3,$4) as value',
    [ownerId,shiftId,expectationId,observation.receipt]))?.rows?.[0]?.value;
   if(event==null)return observation;
   if(event.status!=='CEO_DEADLINE_REVIEW_EVIDENCE_READY'||event.owner_id!==ownerId||
     event.shift_id!==shiftId||event.expectation_id!==expectationId||event.observation_sha256!==observation.receipt||
     event.read_only!==true||event.model_inquiry_authorized!==false||event.execution_authorized!==false)
    throw new Error('EXACT_CEO_REVIEW_EVENT_UNVERIFIED');
   // The authenticated deadline transport supplies evidence only. A future
   // consumer must separately reserve review authority and deduplicate by
   // this receipt before doing model work. Callback failure retries delivery.
   await reviewEvidence(event);
   return observation;
  }
 });
 async function deliverAuthenticated(message, metadata) {
  const observation=await adapter.deliver(message,metadata);
  const evidence=observation.temporal_evidence;
  if(!universeBindings||evidence?.standing!=='DUE_OBSERVED_OUTCOME_UNKNOWN')return observation;
  const current=await read(evidence.expectation_id);
  const expectation=current?.expectation;
  if(['NOT_FOUND','SUPERSEDED'].includes(current?.status))return observation;
  if(current?.status!=='CURRENT'||expectation?.sourceId!==evidence.source_id||
     expectation?.expectationReceipt!==evidence.expectation_receipt_sha256||
     expectation?.continuityHead!==evidence.source_head_sha256)
   throw Error('UNIVERSE_WAKE_EXPECTATION_READBACK_UNCONFIRMED');
  const {stimulateStandaloneUniverse}=await import('./reality-governed-auto-trigger-v1.0.js');
  const wake=await stimulateStandaloneUniverse({now,...universeBindings,...(standaloneUniverseReview?{review:standaloneUniverseReview}:{}),delivery:{
   event_id:evidence.expectation_id,owner_id:expectation.ownerId,kind:'TEMPORAL_OBSERVATION',
   source_ref:'supabase:reality_chat_messages:'+evidence.source_id,
   evidence_receipt_sha256:evidence.observation_receipt_sha256
  }});
  return {...observation,universe_wake:wake};
 }
 async function publishSaved({ownerId,shiftId,sourceId,expectationId}) {
  const scopeId=standalone?sourceId:shiftId;
  const pending=await call('pending',[ownerId,scopeId,expectationId]);
  if (!pending || pending.execution_authorized!==false || pending.expectation_id!==expectationId)
   throw new Error('EXACT_DEADLINE_PUBLICATION_SCOPE_UNVERIFIED');
  if (pending.status==='DELIVERY_ACCEPTED_NOT_OBSERVED' || pending.status==='DEADLINE_BEYOND_DELIVERY_WINDOW')
   return pending;
  if (pending.status!=='PUBLICATION_PENDING') throw new Error('DEADLINE_PUBLICATION_STATUS_UNVERIFIED');
  const sent=await adapter.schedule(expectationId);
  if (sent.status!=='DELIVERY_ACCEPTED_NOT_OBSERVED') return sent;
  const ack=await call('ack',[ownerId,scopeId,expectationId,pending.expectation_receipt_sha256,sent.messageId]);
  if (ack?.expectation_id!==expectationId || ack.expectation_receipt_sha256!==pending.expectation_receipt_sha256 ||
      ack.execution_authorized!==false || typeof ack.message_id!=='string')
   throw new Error('DEADLINE_PUBLICATION_ACK_UNCONFIRMED');
  return {status:'DELIVERY_ACCEPTED_NOT_OBSERVED',expectation_id:expectationId,execution_authorized:false};
 }
 return {
  // The owner confirmation transaction completes before touching the queue.
  // Existing authenticated callers must supply this session from server auth.
  async confirmAndPublish({ session, packetId, sourceId, confirmationId, dueAt, expectedContinuityHead, confirmedAt = null, ceoApprovalReceipt = null }) {
   const ownerId=session?.user_id;
   if (typeof ownerId!=='string') throw new Error('DEADLINE_OWNER_SESSION_REQUIRED');
   const args=[ownerId,standalone?sourceId:packetId,confirmationId,dueAt,expectedContinuityHead,confirmedAt];
   if(ceoApprovalReceipt!==null&&(standalone||!reviewEvidence||
      !/^sha256:[a-f0-9]{64}$/.test(ceoApprovalReceipt)))throw Error('EXACT_CEO_APPROVAL_PATH_UNAVAILABLE');
   const confirmed=ceoApprovalReceipt===null?await call('confirm',args):
    await call('confirmWithCeo',[...args,ceoApprovalReceipt]);
   if(ceoApprovalReceipt!==null&&(confirmed?.ceo_review_scope!=='ONE_ADVISORY_DEADLINE_REVIEW'||
      confirmed.ceo_approval_receipt_sha256!==ceoApprovalReceipt||confirmed.model_inquiry_authorized!==false))
    throw Error('EXACT_CEO_APPROVAL_NOT_RECORDED');
   if (!confirmed || confirmed.execution_authorized!==false || confirmed.expectation_id!==confirmationId)
    throw new Error('EXACT_DEADLINE_CONFIRMATION_UNVERIFIED');
   const fresh=await read(confirmationId);
   if (fresh?.status!=='CURRENT' || fresh.expectation.ownerId!==ownerId ||
       (standalone && fresh.expectation.sourceId!==sourceId) ||
       fresh.expectation.expectationReceipt!==confirmed.expectation_receipt_sha256)
    throw new Error('EXACT_DEADLINE_CONFIRMATION_READBACK_UNVERIFIED');
   return publishSaved({ownerId,shiftId:fresh.expectation.shiftId,sourceId:fresh.expectation.sourceId,expectationId:confirmationId});
  },
  // For a trusted existing, exact-record recovery event (no scan or new poller).
  publishSaved,
  // Never call deliver directly on an HTTP body; the SDK authenticates delivery.
  deliverAuthenticated,
  queueCallback: queue.handleNodeCallback(deliverAuthenticated)
 };
}

