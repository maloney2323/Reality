// Isolated thin-worker candidate: receive one canonical signed event, invoke
// its existing governed adapter, and return evidence. No broad shift fallback.
// Universe, the qualifier, and independent verifiers own decisions and proof.
import crypto from 'node:crypto';
import {shiftDatabase, shiftRpc, isShiftDatabaseTransportUnreachable} from '../../src/reality-governed-shift-boundary-v1.js';
import {advanceQualifiedLargeParentAdmission} from '../../src/reality-final-loop-pr-source-handoff-v1.js';
import {Universe} from '../../src/reality-universe-interface-v1.js';
// The same named contracts now enter through Universe, without changing the
// signed execution or independent settlement implementation.
const {boundedRegisteredCapabilityCheckpoint, selectClaimedEvidenceCapability, selectEngineeringDispatchScope}=Universe;
import {advanceCanonicalFinalLoopChildReview} from '../../src/reality-final-loop-child-review-worker-v1.js';
import {connectExistingIsolatedChildTransport}
 from '../../src/reality-final-loop-child-transport-v1.js';
import {advanceOneFinalLoopParentIntegration,verifyCanonicalParentEvent}
 from '../../src/reality-final-loop-parent-integration-worker-v1.js';
import {advanceOneFinalLoopParentDelivery}
 from '../../src/reality-final-loop-parent-delivery-worker-v1.js';
import {assertRealityUnifiedShiftGraph}
 from '../../src/reality-shift-unified-execution-controller-v1.js';
import {inspectFinalLoopOnExistingSignedWorker} from '../../src/reality-final-loop-signed-worker-bridge-v1.js';
import {isDurablyCompletedShiftWorkerPulse,mayAcknowledgeCompletedShiftWake}
 from '../../src/reality-shift-worker-durable-completion-v1.js';
import {investigateOneSignedShiftContinuityIncident,classifySignedContinuityClaimTransportError,triggerExactSignedBuilderFailureRecovery}
 from '../../src/reality-shift-continuity-auto-investigation-v1.js';
import {attestSignedWorkerLoadedCapabilities}
 from '../../src/reality-signed-worker-capability-delivery-v1.js';
import {inspectFinalLoopSignedWorkerOperatingLane}
 from '../../src/reality-signed-worker-operating-lane-v1.js';
import {routeVerifiedFinalLoopResumeTrigger, routeQualifiedSourceAdmissionTrigger, finalLoopEventTriggerEnabled, parseFinalLoopGovernedWake, verifyFinalLoopGovernedWakeScope, verifyCanonicalGovernedWakeDelivery} from '../../src/reality-governed-auto-trigger-v1.0.js';
import {generateOneSignedMaintenanceFrozenTestDraft} from '../../src/reality-signed-maintenance-repair-model-candidate-v1.js';
export const maxDuration=60;
function validSecret(req,env){
 const secret=String(env.REALITY_EMPLOYEE_SHIFT_WORKER_TOKEN||'');
 const auth=String(req.headers?.authorization||'');
 if(!/^[a-f0-9]{64}$/.test(secret)||!auth.startsWith('Bearer '))return false;
 const token=auth.slice(7);
 return /^[a-f0-9]{64}$/.test(token)&&
  crypto.timingSafeEqual(Buffer.from(secret),Buffer.from(token));
}
export default async function handler(req,res){
 res.setHeader('Cache-Control','private, no-store');
 if(req.method!=='POST')
  return res.status(405).setHeader('Allow','POST').json({
   ok:false,error:'SHIFT_WORKER_POST_ONLY'});
 if(process.env.VERCEL_ENV!=='preview'||!validSecret(req,process.env))
  return res.status(403).json({ok:false,error:'SHIFT_WORKER_AUTHORIZATION_REQUIRED',
   installation_authorized:false,production_changed:false});
 if(Object.keys(req.query||{}).length||
  (req.body&&(Object.getPrototypeOf(req.body)!==Object.prototype||
    Array.isArray(req.body)||Object.keys(req.body).length>0)))
  return res.status(400).json({ok:false,error:'SHIFT_WORKER_INPUT_FORBIDDEN'});
 let activePulseDb=null,activePulseShiftId=null;
 let governedWakeClaimId=null;
 let actualWorkerRunId=null;
 let durableWorkerCompletion=null;
 let canonicalReviewCheckpoint=null;
 let workerCompletionAttestedBeforeResponse=false;
 let wakeLeaseReleasedBeforeResponse=false;
 let workerStage='SHIFT_DB_BOUNDARY';
 let shiftDbTransportUnreachable=false;
 let reviewClaimFailure=null;
 // One signed closeout contract. Keep each lane's ordering and error code.
 const attestCompletion=async db=>{
  const receipt=await shiftRpc(db,'reality_record_signed_worker_actual_run_v1',{
   p_run_id:actualWorkerRunId,p_status:'COMPLETED',p_stage:workerStage});
  return workerCompletionAttestedBeforeResponse=receipt?.status==='SIGNED_WORKER_RUN_COMPLETED'&&
   receipt.run_id===actualWorkerRunId&&receipt.original_job_completed===false&&
   receipt.installation_authorized===false&&receipt.production_changed===false;
 };
 const releaseCompletedWake=async db=>{
  const receipt=await shiftRpc(db,'reality_release_governed_shift_worker_run_v1',{p_claim_id:governedWakeClaimId});
  return wakeLeaseReleasedBeforeResponse=receipt?.status==='WAKE_RELEASED'&&
   receipt.original_job_completed===false&&receipt.installation_authorized===false;
 };
 try{
  const canonicalEventRuntime=process.env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='CANONICAL_BENCHMARK_PREVIEW';
  if(!canonicalEventRuntime||process.env.REALITY_CANONICAL_EVENT_ONLY_WORKER_ENABLED!=='true'||
     process.env.REALITY_FINAL_LOOP_PREVIEW_SOURCE_PLAN_WAKE_ONLY==='true')
   return res.status(409).json({status:'CANONICAL_SIGNED_EVENT_WORKER_REQUIRED',worker_started:false,work_completed:false,installation_authorized:false,production_changed:false});
  const governedWakeScope=parseFinalLoopGovernedWake(req.headers);
  if(!governedWakeScope)
   return res.status(202).json({status:'UNGOVERNED_PERIODIC_WAKE_IGNORED',worker_started:false,work_completed:false,installation_authorized:false,production_changed:false});
  const db=shiftDatabase(process.env);
  activePulseDb=db;
  if(governedWakeScope&&canonicalEventRuntime&&!verifyCanonicalGovernedWakeDelivery(governedWakeScope,process.env))
   throw Error('CANONICAL_GOVERNED_WAKE_DELIVERY_SCOPE_REJECTED');
  if(governedWakeScope&&(!finalLoopEventTriggerEnabled(db,process.env)||
    !verifyFinalLoopGovernedWakeScope(governedWakeScope,await shiftRpc(db,
     'reality_read_current_shift_execution_graph_v1',{}))))
   throw Error('GOVERNED_AUTO_TRIGGER_WAKE_SCOPE_REJECTED');
  // A standing shift or discovery grant is not a new execution event.
  // Durable, service-role-only singleton claim prevents concurrent full
  // workers even when a legacy cron wake arrives during active execution.
  // Fail closed if the claim cannot be independently read back.
  workerStage='SHIFT_WORKER_DURABLE_SINGLEFLIGHT';
  const proposedWakeClaimId=crypto.randomUUID();
  // The database can briefly queue PostgREST requests while healthy
  // client SQL still works. Allow one bounded 18s claim attempt, but never
  // retry the write: a timed-out first call might have committed its lease.
  // A missing claim receipt still fails closed; no shift or work is started.
  const governedWakeGate=await shiftRpc(
   db,'reality_claim_governed_shift_worker_run_v1',
   {p_claim_id:proposedWakeClaimId},
   {timeoutMs:18000}
  );
  if(governedWakeGate?.status==='WAKE_COALESCED_ACTIVE_OR_COOLDOWN' &&
     governedWakeGate.original_job_completed===false &&
     governedWakeGate.installation_authorized===false)
   return res.status(202).json({
    status:'WAKE_COALESCED_ACTIVE_OR_COOLDOWN',
    worker_started:false,work_completed:false,
    installation_authorized:false,production_changed:false
   });
  if(governedWakeGate?.status!=='WAKE_CLAIMED' ||
     governedWakeGate.claim_id!==proposedWakeClaimId ||
     governedWakeGate.original_job_completed!==false ||
     governedWakeGate.installation_authorized!==false)
   throw Error('GOVERNED_SHIFT_WORKER_LEASE_READBACK_UNVERIFIED');
  governedWakeClaimId=proposedWakeClaimId;
  // Cron SQL success is only queued HTTP; this durable receipt proves the
  // authenticated server worker actually entered its lifecycle.
  actualWorkerRunId=crypto.randomUUID();
  const realRun=await shiftRpc(db,'reality_record_signed_worker_actual_run_v1',{
   p_run_id:actualWorkerRunId,
   p_status:'STARTED',p_stage:'SHIFT_DB_BOUNDARY'
  });
  if(realRun?.status!=='SIGNED_WORKER_RUN_STARTED'||
     realRun.run_id!==actualWorkerRunId||
     realRun.actual_worker_process_seen!==true||
     realRun.original_job_completed!==false||
     realRun.repair_executed!==false||
     realRun.installation_authorized!==false||
     realRun.production_changed!==false)
    throw Error('SIGNED_WORKER_REAL_PROCESS_START_NOT_DURABLE');
  let claimedEvidenceCapability=null;
  let claimedEvidenceReceipt=null;
  let claimedParentStage=null;
  let canonicalWakeClaim=null;
  let claimedSourceAdmission=null;
  if(governedWakeScope&&canonicalEventRuntime){
   const receipt=await shiftRpc(db,'reality_claim_canonical_governed_wake_v1',{
    p_owner_id:governedWakeScope.owner_id,p_shift_id:governedWakeScope.shift_id,p_plan_fingerprint:governedWakeScope.plan_fingerprint,
    p_event_id:governedWakeScope.event_id,p_nonce:governedWakeScope.nonce,p_kind:governedWakeScope.kind==='RESUME'?'RESUME_WITH_LEDGER_RETURN':governedWakeScope.kind,p_release_sha:governedWakeScope.release_sha,
    p_worker_run_id:actualWorkerRunId,p_lease_id:governedWakeClaimId});
   canonicalWakeClaim=receipt;
   if(governedWakeScope.kind==='SOURCE_ADMISSION'){
    if(receipt?.status!=='EXACT_SOURCE_ADMISSION_EVENT_CLAIMED'||receipt.event_id!==governedWakeScope.event_id||
     receipt.worker_run_id!==actualWorkerRunId||receipt.release_sha!==governedWakeScope.release_sha||
     receipt.execution_authorized!==false)throw Error('EXACT_SOURCE_ADMISSION_EVENT_CLAIM_UNVERIFIED');
    claimedSourceAdmission=receipt;
   }else{
   claimedEvidenceCapability=selectClaimedEvidenceCapability({
    receipt,delivery:governedWakeScope,workerRunId:actualWorkerRunId
   });
   if(claimedEvidenceCapability)claimedEvidenceReceipt=receipt;
   if(receipt.parent_continuation_stage!=null){
    if(claimedEvidenceCapability||!['INTEGRATE_PREPARE','PUBLISH','VERIFY','RETURN'].includes(receipt.parent_continuation_stage))
     throw Error('FINAL_LOOP_PARENT_EVENT_STAGE_INVALID');
    claimedParentStage=receipt.parent_continuation_stage;
   }
   }
  }
  // The ACTUAL server wake is durably timestamped, separate from the
  // signed-in owner authorization and from any original-job claim.
  // No HTTP user-supplied owner or shift ID is ever accepted.
  workerStage='SHIFT_WAKE_RECEIPT';
  const wakeReceipt=await shiftRpc(db,
   'reality_record_current_shift_worker_pulse_v1',
   {p_status:'WAKE_RECEIVED',p_safe_result:null});
  if(!['SHIFT_WORKER_PULSE_DURABLY_RECORDED',
    'NO_CURRENT_AUTHORIZED_SHIFT_FOR_WORKER_PULSE'].includes(wakeReceipt?.status)||
     wakeReceipt.installation_authorized!==false)
   throw Error('WORKER_WAKE_DATABASE_READBACK_UNVERIFIED');
  if(governedWakeScope&&(wakeReceipt.status!=='SHIFT_WORKER_PULSE_DURABLY_RECORDED'||
    wakeReceipt.shift_id!==governedWakeScope.shift_id||
    !verifyFinalLoopGovernedWakeScope(governedWakeScope,await shiftRpc(db,
     'reality_read_current_shift_execution_graph_v1',{}))))
   throw Error('GOVERNED_AUTO_TRIGGER_WAKE_SCOPE_CHANGED');
  if(wakeReceipt.status==='SHIFT_WORKER_PULSE_DURABLY_RECORDED')
   activePulseShiftId=wakeReceipt.shift_id;
  // One evidence-selected capability, one shared trusted lifecycle. The
  // signed claim determines which adapter runs; ordinary worker effects are
  // never entered for an evidence-only event.
  if(claimedEvidenceCapability){
   const mode=claimedEvidenceCapability;
   const diagnosticMode=mode.key==='REQUALIFY_EXISTING_CONTINUITY_SOURCE';
   const maintenanceDiagnosticReview=mode.key==='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'&&
    claimedEvidenceReceipt?.maintenance_diagnostic_review===true;
   const diagnosticTestPreparation=mode.key==='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC';
   const builderFailureTriage=mode.key==='TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY';
   const maintenanceEvidenceMode=diagnosticMode||maintenanceDiagnosticReview||diagnosticTestPreparation||builderFailureTriage||mode.key==='VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW';
   const releaseCapability=maintenanceEvidenceMode?'REQUALIFY_EXISTING_CONTINUITY_SOURCE':'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM';
   workerStage=mode.releaseStage;
   if(!canonicalEventRuntime||governedWakeScope?.kind!==(maintenanceEvidenceMode?'DIAGNOSTIC':'RESUME')||
      wakeReceipt.status!=='SHIFT_WORKER_PULSE_DURABLY_RECORDED'||
      process.env.REALITY_SIGNED_WORKER_RELEASE_ATTESTATION_ENABLED!=='true'||
      process.env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!==releaseCapability||
      process.env.REALITY_FINAL_LOOP_CHILD_EXECUTION_ENABLED==='true'||
      process.env.REALITY_FINAL_LOOP_PARENT_DELIVERY_ENABLED==='true')
    throw Error(mode.fenceError);
   let signedEvidenceWitness=null;
   const evidenceHandlers=new Map([
    ['VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW',async()=>{
     workerStage='EXACT_SIGNED_CURRENT_SOURCE_VERIFICATION';
     const verified=await Universe.completeClaimedHistoricalReviewCurrentSource({
      db,claim:claimedEvidenceReceipt,delivery:governedWakeScope,release:signedEvidenceWitness,
      workerRunId:actualWorkerRunId,workerLeaseId:governedWakeClaimId});
     return {safeResult:verified.status,body:{status:verified.status,current_source_receipt:verified}};
    }],
    ['TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY',async()=>{
     const d=claimedEvidenceReceipt.builder_failure_triage_scope;
     workerStage='EXACT_SAVED_BUILDER_SOURCE_TRIAGE';
     if(typeof db.url!=='string'||!db.url.startsWith('https://')||
        typeof db.secretKey!=='string'||db.secretKey.length<24)throw Error('SOURCE_TRIAGE_BROKER_CONFIG_UNVERIFIED');
     const read=await fetch(db.url+'/functions/v1/reality-signed-maintenance-repair-source-broker-v1',{
      method:'POST',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(27000),
      headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
      body:JSON.stringify({mode:'saved_builder_source_triage',event_id:d.event_id,
       worker_run_id:actualWorkerRunId,failure_receipt_sha256:d.failure_receipt_sha256})
     });
     const proof=read.ok?await read.json().catch(()=>null):null;
     if(proof?.status!=='SIGNED_BUILDER_SOURCE_TRIAGE_RECEIPT_RECORDED'||proof.event_id!==d.event_id||
        proof.worker_run_id!==actualWorkerRunId||proof.shift_id!==wakeReceipt.shift_id||proof.maintenance_id!==d.maintenance_id||
        proof.failure_receipt_sha256!==d.failure_receipt_sha256||proof.pinned_release_sha!==d.failed_worker_release_sha||
        !/^sha256:[a-f0-9]{64}$/.test(proof.receipt_sha256||'')||proof.source_read_only!==true||
        ['reentry_authorized','execution_authorized','replay_authorized','installation_authorized',
         'original_job_completed','production_changed'].some(k=>proof[k]!==false))
      throw Error('SIGNED_BUILDER_SOURCE_TRIAGE_RECEIPT_UNVERIFIED_NO_REPLAY');
     return {safeResult:proof.status,body:{status:proof.status,source_triage_receipt_sha256:proof.receipt_sha256,
      failure_receipt_sha256:d.failure_receipt_sha256,reentry_authorized:false}};
    }],
    ['QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC',async()=>{
     workerStage='EXACT_DIAGNOSTIC_FROZEN_TEST_PREPARATION';
     const draft=await generateOneSignedMaintenanceFrozenTestDraft({
      db,env:process.env,shiftId:wakeReceipt.shift_id,workerRunId:actualWorkerRunId,fetchImpl:fetch,
      expectedDiagnosticScope:claimedEvidenceReceipt.diagnostic_test_scope});
     const verified=draft?.status==='SIGNED_FROZEN_TEST_BUILD_RESULT_RECORDED'&&
      draft.maintenance_id===claimedEvidenceReceipt.diagnostic_test_scope.maintenance_id&&
      /^sha256:[a-f0-9]{64}$/.test(draft.receipt_sha256||'')&&
      ['DRAFT','INSUFFICIENT_EVIDENCE','PROVIDER_UNVERIFIED'].includes(draft.draft_state)&&
      draft.independent_ci_verified===false&&draft.installation_authorized===false&&
      draft.original_job_completed===false&&draft.production_changed===false;
     let builderRecovery=null;
     if(verified&&['PROVIDER_UNVERIFIED','INSUFFICIENT_EVIDENCE'].includes(draft.draft_state)){
      builderRecovery=await triggerExactSignedBuilderFailureRecovery({
       db,env:process.env,shiftId:wakeReceipt.shift_id,workerRunId:actualWorkerRunId,fetchImpl:fetch,
       maintenanceId:draft.maintenance_id,failureReceiptSha256:draft.receipt_sha256
      }).catch(()=>({status:'EXACT_BUILDER_FAILURE_TRIAGE_UNVERIFIED_NO_REPLAY',
       execution_authorized:false,installation_authorized:false,original_job_completed:false,production_changed:false}));
     }
     const status=verified?'DIAGNOSTIC_TEST_PREPARATION_RECORDED_ORIGINAL_OPEN':'DIAGNOSTIC_TEST_PREPARATION_UNVERIFIED';
     return {safeResult:status,body:{status,diagnostic_test_preparation_only:true,draft,
      ...(builderRecovery?{builder_recovery:builderRecovery}:{})}};
    }],
    ['REQUALIFY_EXISTING_CONTINUITY_SOURCE',async()=>{
     workerStage='EXACT_QUALIFIER_DIAGNOSTIC_INVESTIGATION';
     const investigation=await investigateOneSignedShiftContinuityIncident({
      db,env:process.env,shiftId:wakeReceipt.shift_id,workerRunId:actualWorkerRunId,
      diagnosticEvent:claimedEvidenceReceipt,fetchImpl:fetch});
     let observation={status:'DIAGNOSTIC_INVESTIGATION_OUTCOME_UNVERIFIED',execution_authorized:false};
     if(investigation?.status==='SHIFT_CONTINUITY_INVESTIGATION_RECORDED'&&
      investigation.incident_id===claimedEvidenceReceipt.diagnostic_incident_id){
      observation=await shiftRpc(db,'reality_observe_qualifier_architecture_diagnostic_v1',{
       p_shift_id:wakeReceipt.shift_id,p_event_id:governedWakeScope.event_id,p_worker_run_id:actualWorkerRunId,
       p_incident_id:investigation.incident_id,p_receipt_sha256:investigation.investigation_receipt_sha256});
     }
     const verified=observation?.status==='DIAGNOSTIC_INVESTIGATION_RECEIPT_READ_BACK_ORIGINAL_OPEN'&&
      observation.event_id===governedWakeScope.event_id&&observation.worker_run_id===actualWorkerRunId&&
      observation.incident_id===investigation.incident_id&&
      observation.investigation_receipt_sha256===investigation.investigation_receipt_sha256&&
      observation.independent_root_cause_verified===false&&observation.independent_review_required===true&&
      observation.execution_authorized===false&&observation.installation_authorized===false&&
      observation.replay_authorized===false&&observation.original_job_completed===false&&observation.production_changed===false;
     const status=verified?'DIAGNOSTIC_INVESTIGATION_RECORDED_INDEPENDENT_REVIEW_REQUIRED':'DIAGNOSTIC_INVESTIGATION_OUTCOME_UNVERIFIED';
     return {safeResult:status,body:{status,diagnostic_only:true,investigation,observation}};
    }],
    ['RETURN_VERIFIED_INVOCATION_OBSERVATIONS_NO_REPLAY',async()=>{
     workerStage='LEDGER_RETURN_EXACT_CONTEXT';
     const scope=claimedEvidenceReceipt;
     const guard=await shiftRpc(db,'reality_read_final_loop_shared_continuity_guard_v1',{p_shift_id:wakeReceipt.shift_id});
     const matches=guard?.obligations?.filter(x=>x.original_work_id===scope.original_work_id&&x.source_ref===scope.source_ref);
     const observation=matches?.[0]?.execution_spine_readback;
     if(scope.ledger_return_only!==true||guard?.status!=='FINAL_LOOP_SHARED_CONTINUITY_CHECKED'||
      guard.owner_id!==governedWakeScope.owner_id||guard.shift_id!==wakeReceipt.shift_id||
      guard.continuity_head_sha256!==scope.continuity_head_sha256||guard.revision!==scope.continuity_revision||
      guard.execution_authorized!==false||matches?.length!==1||
      matches[0].continuity_identity_verified!==true||matches[0].qualifier_digest_verified!==true||
      matches[0].source_proof_verified!==true||matches[0].independent_original_outcome_verified!==false||
      observation?.status!=='SIGNED_INVOCATION_OBSERVATIONS_READY_FOR_CANONICAL_RETURN'||
      observation.observation_sha256!==scope.observation_sha256||
      observation.provider_outcome_verified!==false||observation.replay_authorized!==false)
      throw Error('LEDGER_RETURN_CURRENT_EVIDENCE_UNVERIFIED');
     workerStage='LEDGER_RETURN_CANONICAL_WRITE';
     const written=await shiftRpc(db,'reality_return_final_loop_invocation_observations_v1',{
      p_shift_id:wakeReceipt.shift_id,p_original_work_id:scope.original_work_id,p_worker_run_id:actualWorkerRunId,
      p_expected_head_sha256:scope.continuity_head_sha256,p_expected_revision:scope.continuity_revision});
     if(written?.status!=='FINAL_LOOP_SPINE_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'||
      written.canonical_return_committed!==true||written.revision!==scope.continuity_revision+1||
      written.observation_sha256!==scope.observation_sha256||written.execution_authorized!==false||
      written.replay_authorized!==false||written.original_job_completed!==false)
      return {safeResult:'LEDGER_RETURN_UNVERIFIED_NO_REPLAY',body:{status:'LEDGER_RETURN_UNVERIFIED_NO_REPLAY',ledger_return_only:true}};
     const after=await shiftRpc(db,'reality_read_final_loop_shared_continuity_guard_v1',{p_shift_id:wakeReceipt.shift_id});
     const returned=after?.obligations?.filter(x=>x.original_work_id===scope.original_work_id&&x.source_ref===scope.source_ref);
     const readback=returned?.[0]?.execution_spine_readback;
     const verified=after?.status==='FINAL_LOOP_SHARED_CONTINUITY_CHECKED'&&after.owner_id===guard.owner_id&&
      after.shift_id===guard.shift_id&&after.continuity_root_id===guard.continuity_root_id&&
      after.continuity_head_sha256===written.continuity_head_sha256&&after.revision===written.revision&&
      after.execution_authorized===false&&returned?.length===1&&
      readback?.status==='SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'&&
      readback.canonical_return_committed===true&&readback.canonical_return_event_id===written.event_id&&
      readback.canonical_return_head_sha256===written.continuity_head_sha256&&readback.observation_sha256===written.observation_sha256;
     const status=verified?'LEDGER_RETURN_INDEPENDENTLY_OBSERVED_ORIGINAL_OPEN':'LEDGER_RETURN_UNVERIFIED_NO_REPLAY';
     return {safeResult:status,body:{status,ledger_return_only:true,continuity_return:written}};
    }],
    ['READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY',async()=>{
     workerStage='TERMINAL_TECHNICAL_CONTINUITY_RETURN';
     return Universe.returnClaimedTerminalTechnicalEvidence({db,delivery:governedWakeScope,
      claim:claimedEvidenceReceipt,wake:wakeReceipt,workerRunId:actualWorkerRunId});
    }],
    ['INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',async()=>{
     workerStage='EXACT_INDEPENDENT_INVESTIGATION_REVIEW';
     const review=await Universe.runClaimedContinuityIndependentReview({
      db,env:process.env,shiftId:wakeReceipt.shift_id,workerRunId:actualWorkerRunId,
      reviewEventId:governedWakeScope.event_id,fetchImpl:fetch});
     if(review?.status==='SIGNED_INDEPENDENT_REVIEW_CLAIM_UNVERIFIED_NO_REPLAY'&&
      review.review_event_id===governedWakeScope.event_id&&review.review_worker_run_id===actualWorkerRunId&&
      ['REVIEW_RPC_TRANSPORT_NOT_CONNECTED','SIGNED_REVIEW_DATABASE_RPC_UNAVAILABLE'].includes(review.failure_code)){
      reviewClaimFailure=review;
      throw Error('SIGNED_INDEPENDENT_REVIEW_CLAIM_UNVERIFIED_NO_REPLAY');
     }
     if(claimedEvidenceReceipt?.pinned_builder_review_only===true)
      return {safeResult:review?.status,body:{status:review?.status,independent_review_only:true,independent_review:review}};
     const verified=['SOURCE_MATCHED_NEEDS_FROZEN_TEST','SOURCE_CHANGED_NEEDS_FROZEN_TEST'].includes(review?.status)&&
      review.review_event_id===governedWakeScope.event_id&&review.independent_source_reobservation_completed===true&&
      review.independent_repair_test_completed===false&&review.previous_attempt_budget_preserved===true&&
      review.new_attempt_authorized===false&&review.replay_authorized===false&&review.execution_authorized===false&&
      review.original_job_completed===false&&review.installation_authorized===false&&review.production_changed===false;
     const providerArchived=review?.status==='SIGNED_PROVIDER_EVIDENCE_ARCHIVED_NOT_QUALIFIED'&&
      review.review_event_id===governedWakeScope.event_id&&review.historical_provider_signatures_verified===true&&
      review.provider_outcome_verified===false&&review.execution_authorized===false&&
      review.replay_authorized===false&&review.new_attempt_authorized===false&&
      review.original_job_completed===false&&review.production_changed===false;
     const next=review?.provider_decision?.final_loop_transition;
     const providerRoute=providerArchived&&next?.owner_id===governedWakeScope.owner_id&&
      next.shift_id===wakeReceipt.shift_id&&next.review_event_id===governedWakeScope.event_id&&
      next.original_work_id===review.original_work_id&&next.execution_authorized===false&&
      next.replay_authorized===false&&next.new_attempt_authorized===false&&
      next.original_job_completed===false&&next.verified_learning_eligible===false&&
      ['PROVIDER_COMMITTED_SETTLEMENT_QUALIFICATION_REQUIRED','PROVIDER_FENCED_SUCCESSOR_QUALIFICATION_REQUIRED'].includes(next.status);
     const settlement=providerRoute&&review.provider_settlement?.status==='PROVIDER_ORIGINAL_SETTLEMENT_COMMITTED_AWAITING_INDEPENDENT_READBACK'&&
      review.provider_settlement.original_job_completed===false&&review.provider_settlement.execution_authorized===false;
     const status=settlement?review.provider_settlement.status:providerRoute?next.status:
      providerArchived?'SIGNED_PROVIDER_REVIEW_EVIDENCE_ARCHIVED_ORIGINAL_OPEN':
      verified?'INDEPENDENT_INVESTIGATION_REVIEW_RECORDED_ORIGINAL_OPEN':'INDEPENDENT_INVESTIGATION_REVIEW_UNVERIFIED';
     return {safeResult:status,body:{status,independent_review_only:true,independent_review:review,
      ...(providerRoute?{final_loop_next_qualification:next}:{} )}};
    }],
    ['INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY',async()=>{
     workerStage='EXACT_VERIFIED_SUSPENSION_INVESTIGATION';
     const investigation=await investigateOneSignedShiftContinuityIncident({
      db,env:process.env,shiftId:wakeReceipt.shift_id,workerRunId:actualWorkerRunId,
      ...(claimedEvidenceReceipt?.reserved_provider_investigation===true?
       {reservedProviderEventId:governedWakeScope.event_id}:{suspensionEventId:governedWakeScope.event_id}),
      fetchImpl:fetch});
     let observation={status:'SUSPENSION_INVESTIGATION_OUTCOME_UNVERIFIED',execution_authorized:false};
     if(investigation?.status==='SHIFT_CONTINUITY_INVESTIGATION_RECORDED'){
      observation=await shiftRpc(db,'reality_observe_final_loop_suspension_investigation_v1',{
       p_shift_id:wakeReceipt.shift_id,p_event_id:governedWakeScope.event_id,
       p_worker_run_id:actualWorkerRunId,p_incident_id:investigation.incident_id,
       p_receipt_sha256:investigation.investigation_receipt_sha256});
     }
     const verified=observation?.status==='SUSPENSION_INVESTIGATION_RECEIPT_INDEPENDENTLY_READ_BACK'&&
      observation.event_id===governedWakeScope.event_id&&observation.worker_run_id===actualWorkerRunId&&
      observation.incident_id===investigation.incident_id&&
      observation.investigation_receipt_sha256===investigation.investigation_receipt_sha256&&
      observation.previous_attempt_budget_preserved===true&&observation.replay_authorized===false&&
      observation.new_attempt_authorized===false&&observation.execution_authorized===false&&
      observation.original_job_completed===false&&observation.installation_authorized===false&&observation.production_changed===false;
     return {safeResult:verified?'SUSPENSION_INVESTIGATION_RECEIPT_INDEPENDENTLY_READ_BACK':'SUSPENSION_INVESTIGATION_OUTCOME_UNVERIFIED',
      body:{status:verified?'VERIFIED_SUSPENSION_INVESTIGATION_RECORDED_ORIGINAL_OPEN':'SUSPENSION_INVESTIGATION_OUTCOME_UNVERIFIED',
       investigation_only:true,investigation,observation}};
    }]
   ]);
   const handler=evidenceHandlers.get(mode.key);
   if(!handler)throw Error('GOVERNED_EVIDENCE_CAPABILITY_NOT_REGISTERED');
   const witness=await shiftRpc(db,'reality_record_signed_worker_release_wake_v1',{
    p_worker_run_id:actualWorkerRunId,p_owner_id:governedWakeScope.owner_id,
    p_shift_id:wakeReceipt.shift_id,p_release_sha:governedWakeScope.release_sha,
    p_release_ref:process.env.VERCEL_GIT_COMMIT_REF,
    p_registered_capabilities:[...new Set([releaseCapability,mode.key])],
    p_wake_claim_id:governedWakeClaimId,p_capability_key:releaseCapability});
   if(witness?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||
      witness.worker_run_id!==actualWorkerRunId||witness.shift_id!==wakeReceipt.shift_id||
      witness.release_sha!==governedWakeScope.release_sha||witness.original_job_completed!==false||
      witness.production_changed!==false)throw Error(mode.witnessError);
   signedEvidenceWitness=witness;
   const outcome=await handler();
   // A diagnostic without durable readback is not a successful capability return.
   // Preserve the existing failure attestation and lease-release pathway.
   if(diagnosticMode&&outcome.safeResult!=='DIAGNOSTIC_INVESTIGATION_RECORDED_INDEPENDENT_REVIEW_REQUIRED')
    throw Error('DIAGNOSTIC_INVESTIGATION_OUTCOME_UNVERIFIED');
   if(maintenanceDiagnosticReview&&claimedEvidenceReceipt?.pinned_builder_review_only!==true&&
      outcome.safeResult!=='INDEPENDENT_INVESTIGATION_REVIEW_RECORDED_ORIGINAL_OPEN')
    throw Error('DIAGNOSTIC_INDEPENDENT_REVIEW_OUTCOME_UNVERIFIED');
   if(diagnosticTestPreparation&&outcome.safeResult!=='DIAGNOSTIC_TEST_PREPARATION_RECORDED_ORIGINAL_OPEN')
    throw Error('DIAGNOSTIC_TEST_PREPARATION_OUTCOME_UNVERIFIED');
   // An expected evidence receipt is part of the capability's completion
   // contract, even when the handler returned normally. Missing/ambiguous
   // receipts must enter the existing failure and reconciliation pathway,
   // never a completed wake that masks an unfinished evidence obligation.
   if(!Universe.hasVerifiedEvidenceCapabilityOutcome(mode.key,outcome.safeResult,{
    claimedReceipt:claimedEvidenceReceipt,review:outcome.body?.independent_review,sourceReceipt:outcome.body?.current_source_receipt}))
    throw Error(mode.errorPrefix+'_EXPECTED_OUTCOME_UNVERIFIED_NO_REPLAY');
   const pulse=await shiftRpc(db,'reality_record_employee_shift_worker_pulse_v1',{
    p_shift_id:wakeReceipt.shift_id,p_status:'WAKE_COMPLETED',p_safe_result:outcome.safeResult});
   if(!isDurablyCompletedShiftWorkerPulse(pulse,wakeReceipt.shift_id))
    throw Error(mode.errorPrefix+'_COMPLETION_PULSE_UNVERIFIED');
   durableWorkerCompletion=pulse;
   workerStage=mode.publicationStage;
   if(!await attestCompletion(db))throw Error(mode.attestationError);
   if(!await releaseCompletedWake(db))throw Error(mode.errorPrefix+'_LEASE_RELEASE_UNVERIFIED');
   // The existing receipt closeout can now consider the same connector
   // settlement AFTER the independent review worker has a durable terminal
   // acknowledgement. No extra wake, global shift selection or replay.
   let exactShiftClose=null;
   if(process.env.REALITY_FINAL_LOOP_PROVIDER_SETTLEMENT_ENABLED==='true'&&
     outcome.safeResult==='PROVIDER_ORIGINAL_SETTLEMENT_COMMITTED_AWAITING_INDEPENDENT_READBACK'){
    exactShiftClose=await shiftRpc(db,'reality_close_employee_completion_shift_v1',{
     p_owner_id:governedWakeScope.owner_id,p_shift_id:wakeReceipt.shift_id,p_worker_run_id:actualWorkerRunId
    }).then(c=>{
     if(c?.shift_id!==wakeReceipt.shift_id||
      !['COMPLETION_WAITING_FOR_SOURCE_VALIDATION','COMPLETION_WAITING_FOR_FINAL_JOB_RECEIPTS','EMPLOYEE_SHIFT_EVIDENCE_REPORT'].includes(c.status)||
      (c.status==='EMPLOYEE_SHIFT_EVIDENCE_REPORT'&&(c.completion_bound!==true||
       c.original_jobs_independently_settled_in_this_shift!==c.authorized_source_job_count||
       c.authorized_source_job_count<1||c.production_changed!==false||c.fully_unattended_shift_verified!==false)))
      return {status:'EXACT_SHIFT_CLOSEOUT_READBACK_UNVERIFIED'};
     return c;
    }).catch(()=>({status:'EXACT_SHIFT_CLOSEOUT_READBACK_UNAVAILABLE'}));
   }
   return res.status(200).json({...outcome.body,signed_worker_release_wake:witness,
    ...(exactShiftClose?{completion_bound_work:exactShiftClose}:{}),
    original_job_completed:false,execution_authorized:false,installation_authorized:false,
    replay_authorized:false,production_changed:false,new_shift_started:false});
  }
  // The qualifier and verifier own this proof. The worker only checks the
  // current fence before invoking the exact signed capability.
  workerStage='SHARED_CONTINUITY_VERIFIER_PREEXECUTION_FENCE';
  const strictContinuityCycle=
   process.env.REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED==='true';
  // The effect-capable Final Loop lane must never run with its shared
  // Continuity/verifier fence disabled. Read-only staging remains separate.
  const finalLoopEffectsRequested=process.env.VERCEL_ENV==='preview'&&
   process.env.REALITY_FINAL_LOOP_ENGINE_SHADOW_ENABLED==='true'&&
   (process.env.REALITY_FINAL_LOOP_CHILD_EXECUTION_ENABLED==='true'||
    process.env.REALITY_FINAL_LOOP_PARENT_DELIVERY_ENABLED==='true');
  if(finalLoopEffectsRequested&&!strictContinuityCycle)
   throw Error('FINAL_LOOP_EFFECTS_REQUIRE_SHARED_CONTINUITY_FENCE');
  let finalLoopContinuityIngress={
   status:'SHARED_CONTINUITY_PREEXECUTION_FENCE_NOT_ENABLED',
   read_only:true,execution_authorized:false,
   original_job_completed:false
  };
  if(strictContinuityCycle&&
     wakeReceipt.status==='SHIFT_WORKER_PULSE_DURABLY_RECORDED'){
   const ingressGraph=assertRealityUnifiedShiftGraph(
    await shiftRpc(db,'reality_read_current_shift_execution_graph_v1',{}),{
     expectedShiftId:wakeReceipt.shift_id
    });
   finalLoopContinuityIngress=await inspectFinalLoopOnExistingSignedWorker({
    db,wake:wakeReceipt,graph:ingressGraph,env:process.env,fetchImpl:fetch
   });
   if(finalLoopContinuityIngress.status!==
       'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING'||
      finalLoopContinuityIngress.shared_continuity_guard?.status!==
       'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
      finalLoopContinuityIngress.owner_id!==ingressGraph.owner_id||
      finalLoopContinuityIngress.shift_id!==wakeReceipt.shift_id||
      finalLoopContinuityIngress.shared_continuity_guard.shift_id!==
       wakeReceipt.shift_id||
      finalLoopContinuityIngress.shared_continuity_guard.owner_id!==
       ingressGraph.owner_id||
      finalLoopContinuityIngress.shared_continuity_guard.revision!==
       finalLoopContinuityIngress.revision||
      finalLoopContinuityIngress.shared_continuity_guard.continuity_head_sha256!==
       finalLoopContinuityIngress.continuity_head_sha256||
      finalLoopContinuityIngress.shared_continuity_guard.execution_authorized!==false||
      finalLoopContinuityIngress.shared_continuity_guard.original_job_completed!==false)
    throw Error('FINAL_LOOP_SHARED_CONTINUITY_PREEXECUTION_FENCE_REJECTED');
  }
  if(strictContinuityCycle&&
     wakeReceipt.status!=='SHIFT_WORKER_PULSE_DURABLY_RECORDED')
   throw Error('FINAL_LOOP_SHARED_CONTINUITY_NO_SIGNED_WORKER_SCOPE');

  // Re-read the current signed graph and the same canonical verifier before
  // each Final Loop executor. Earlier executor evidence may have changed the
  // Continuity head; the ingress readback is not reusable permission.
  let lastFinalLoopContinuity=finalLoopContinuityIngress;
  const requireFreshFinalLoopContinuity=async(scopedGraph=null,errorCode='FINAL_LOOP_INTERLAYER_CONTINUITY_FENCE_REJECTED')=>{
   if(!strictContinuityCycle)
    throw Error('FINAL_LOOP_EFFECTS_REQUIRE_SHARED_CONTINUITY_FENCE');
   const currentGraph=assertRealityUnifiedShiftGraph(
    scopedGraph??await shiftRpc(db,'reality_read_current_shift_execution_graph_v1',{}),{
     expectedShiftId:wakeReceipt.shift_id
    });
   const fresh=await inspectFinalLoopOnExistingSignedWorker({
    db,wake:wakeReceipt,graph:currentGraph,env:process.env,fetchImpl:fetch
   });
   const guard=fresh.shared_continuity_guard;
   const prior=lastFinalLoopContinuity.shared_continuity_guard;
   if(fresh.status!=='FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING'||
      guard?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
      fresh.owner_id!==currentGraph.owner_id||
      fresh.owner_id!==finalLoopContinuityIngress.owner_id||
      fresh.shift_id!==wakeReceipt.shift_id||
      guard.owner_id!==fresh.owner_id||guard.shift_id!==fresh.shift_id||
      guard.continuity_root_id!==prior?.continuity_root_id||
      !Number.isSafeInteger(fresh.revision)||fresh.revision<prior.revision||
      guard.revision!==fresh.revision||
      (fresh.revision===prior.revision&&guard.continuity_head_sha256!==prior.continuity_head_sha256)||
      guard.continuity_head_sha256!==fresh.continuity_head_sha256||
      guard.execution_authorized!==false||
      guard.original_job_completed!==false)
    throw Error(errorCode);
   lastFinalLoopContinuity=fresh;
   return fresh;
  };

  const deliveryCapability=process.env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY;
  const exactChatGoalLane=['VERIFY_EXACT_SIGNED_CHAT_FULL_GOAL','RECORD_EXACT_SIGNED_CHAT_GOAL_GAP','INDEPENDENTLY_REVIEW_EXACT_SIGNED_CHAT_RECOVERY_TARGET','GENERATE_EXACT_SIGNED_CHAT_RECOVERY_DRAFT','PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW','STAGE_EXACT_SIGNED_CHAT_RECOVERY_QUARANTINE'].includes(deliveryCapability);
  const originalLineageLane=deliveryCapability==='VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI';
  const repairCandidateLane=deliveryCapability==='GENERATE_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE';
  const childSourceStagingLane=deliveryCapability==='STAGE_EXACT_SIGNED_CHILD_SOURCE';
  const exactDeliveryLane=['INSTALL_EXACT_OWNER_APPROVED_ORIGINAL','VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL'].includes(deliveryCapability);
  const readSignedWorkerReleaseWitness=async(unifiedGraph,{exactLineageEvent=false,exactChatGoalEvent=false}={})=>{
  const signedWorkerReleaseOperatingLane=inspectFinalLoopSignedWorkerOperatingLane({
   env:process.env,dbProject:db.project
  });
  const registeredRecoveryActionKeys=Object.freeze([
   'REQUALIFY_EXISTING_CONTINUITY_SOURCE',
   ...(exactChatGoalLane&&exactChatGoalEvent?[deliveryCapability]:[]),
   ...(originalLineageLane&&exactLineageEvent?[deliveryCapability]:[]),
   ...(repairCandidateLane&&canonicalWakeClaim?.exact_repair_candidate_scope?[deliveryCapability]:[]),
   ...(childSourceStagingLane&&canonicalWakeClaim?.exact_child_source_staging_scope?[deliveryCapability]:[]),
   ...(exactDeliveryLane&&canonicalWakeClaim?.exact_original_delivery_scope?[deliveryCapability]:[]),
   ...(canonicalWakeClaim?.exact_recovery_scope&&process.env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='PREPARE_EXACT_SAME_ORIGINAL_RECOVERY'?['PREPARE_EXACT_SAME_ORIGINAL_RECOVERY']:[]),
   ...(canonicalEventRuntime&&process.env.REALITY_FINAL_LOOP_PARENT_ADMISSION_ENABLED==='true'&&
     process.env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL'&&
     signedWorkerReleaseOperatingLane.status==='FINAL_LOOP_WORKER_SHARED_OWNER_PACKET_PREPARATION_ONLY'?
      ['ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL']:[]),
   ...((signedWorkerReleaseOperatingLane.status===
       'FINAL_LOOP_WORKER_OWNER_PACKET_LANE_CONFIGURED_NOT_ACTIVATED'||
       signedWorkerReleaseOperatingLane.status===
       'FINAL_LOOP_WORKER_SHARED_OWNER_PACKET_PREPARATION_ONLY')?
    ['PREPARE_FINAL_LOOP_CHILD_OWNER_PACKET']:[]),
   ...(canonicalEventRuntime&&process.env.REALITY_FINAL_LOOP_REVIEW_TRANSPORT_ENABLED==='true'&&
    process.env.REALITY_FINAL_LOOP_REVIEW_TRANSPORT_ROLE==='CANONICAL'&&
    process.env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'?
    ['VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM']:[])
  ]);
  const signedWorkerCapabilityDelivery=attestSignedWorkerLoadedCapabilities({
   wake:wakeReceipt,graph:unifiedGraph,env:process.env,
   registeredActionKeys:registeredRecoveryActionKeys
  });
  // Durable evidence from the ACTUAL scheduled worker, not a deployed
  // preview's environment or a release review's self-certification.
  // Only the isolated, opt-in, service-role path may append this receipt.
  // No new job, model action, owner approval or provider write is possible.
  let signedWorkerDurableReleaseWake={
   status:'SIGNED_WORKER_RELEASE_WAKE_ATTESTATION_NOT_ENABLED',
   release_activated:false,original_job_completed:false
  };
  if(process.env.REALITY_SIGNED_WORKER_RELEASE_ATTESTATION_ENABLED==='true'){
   const canonicalReleaseWake=process.env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='CANONICAL_BENCHMARK_PREVIEW'&&
    db.project===process.env.REALITY_RELEASE_CONTROL_DB_PROJECT_REF&&
    db.project===process.env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF&&
    signedWorkerReleaseOperatingLane.status==='FINAL_LOOP_WORKER_SHARED_OWNER_PACKET_PREPARATION_ONLY'&&
    unifiedGraph.owner_id===process.env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID&&
    wakeReceipt.shift_id===process.env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID;
   if((!canonicalReleaseWake&&(process.env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_DB_ISOLATED!=='true'||
      db.project!==process.env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF))||
      signedWorkerReleaseOperatingLane.operating_lane!=='NORMAL_SIGNED_SHIFT'||
      signedWorkerCapabilityDelivery.status!==
       'SIGNED_WORKER_RELEASE_AND_REGISTERED_ACTIONS_OBSERVED'){
    signedWorkerDurableReleaseWake={
     status:'SIGNED_WORKER_RELEASE_WAKE_ISOLATION_OR_RUNTIME_UNVERIFIED',
     release_activated:false,original_job_completed:false
    };
   }else{
    try{
     const actual=await shiftRpc(db,'reality_record_signed_worker_release_wake_v1',{
      p_worker_run_id:actualWorkerRunId,
      p_owner_id:unifiedGraph.owner_id,p_shift_id:wakeReceipt.shift_id,
      p_release_sha:signedWorkerCapabilityDelivery.running_release_sha,
      p_release_ref:signedWorkerCapabilityDelivery.running_release_ref,
      p_registered_capabilities:registeredRecoveryActionKeys,
      ...(canonicalReleaseWake?{p_wake_claim_id:governedWakeClaimId,
       p_capability_key:process.env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY}:{})
     },{timeoutMs:6000});
     signedWorkerDurableReleaseWake=
      actual?.status==='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'&&
      actual.worker_run_id===actualWorkerRunId&&
      actual.shift_id===wakeReceipt.shift_id&&
      actual.release_sha===signedWorkerCapabilityDelivery.running_release_sha&&
      actual.release_ref===signedWorkerCapabilityDelivery.running_release_ref&&
      actual.original_job_completed===false&&
      actual.release_activated===false?
       actual:{
        status:'SIGNED_WORKER_RELEASE_WAKE_RECEIPT_UNVERIFIED',
        release_activated:false,original_job_completed:false
       };
    }catch{
     signedWorkerDurableReleaseWake={
      status:'SIGNED_WORKER_RELEASE_WAKE_DB_OR_TRANSPORT_UNAVAILABLE',
      release_activated:false,original_job_completed:false
     };
    }
   }
  }
   return {signedWorkerReleaseOperatingLane,registeredRecoveryActionKeys,signedWorkerCapabilityDelivery,signedWorkerDurableReleaseWake};
  };

  if(exactChatGoalLane){
   workerStage='EXACT_SIGNED_CHAT_FULL_GOAL_EVIDENCE';
   const graph=assertRealityUnifiedShiftGraph(await shiftRpc(db,'reality_read_current_shift_execution_graph_v1',{}),
    {expectedShiftId:wakeReceipt.shift_id});
   const witness=await readSignedWorkerReleaseWitness(graph,{exactChatGoalEvent:true});
   const outcome=await Universe.runClaimedSignedChatGoal({db,claim:canonicalWakeClaim,delivery:governedWakeScope,
    release:witness.signedWorkerDurableReleaseWake,runId:actualWorkerRunId,leaseId:governedWakeClaimId});
   if((outcome.durable_chat_goal_receipt_reobserved!==true&&outcome.durable_preapproval_receipt_reobserved!==true&&
     outcome.durable_quarantine_receipt_reobserved!==true)||
    outcome.wake_event_id!==governedWakeScope.event_id||
    outcome.original_job_completed!==false||outcome.installation_authorized!==false||outcome.production_changed!==false)
    throw Error('EXACT_SIGNED_CHAT_FULL_GOAL_RETURN_UNVERIFIED_NO_REPLAY');
   const pulse=await shiftRpc(db,'reality_record_employee_shift_worker_pulse_v1',{
    p_shift_id:wakeReceipt.shift_id,p_status:'WAKE_COMPLETED',p_safe_result:outcome.status});
   if(!isDurablyCompletedShiftWorkerPulse(pulse,wakeReceipt.shift_id))throw Error('EXACT_SIGNED_CHAT_GOAL_PULSE_UNVERIFIED');
   durableWorkerCompletion=pulse;
   workerStage='WORKER_RESPONSE_PUBLICATION';
   if(!await attestCompletion(db)||!await releaseCompletedWake(db))throw Error('EXACT_SIGNED_CHAT_GOAL_CLOSEOUT_UNVERIFIED');
   return res.status(200).json({...outcome,execution_authorized:false});
  }
  if(repairCandidateLane||canonicalWakeClaim?.exact_repair_candidate_scope||
     childSourceStagingLane||canonicalWakeClaim?.exact_child_source_staging_scope||
     exactDeliveryLane||canonicalWakeClaim?.exact_original_delivery_scope||
     deliveryCapability==='PREPARE_EXACT_SAME_ORIGINAL_RECOVERY'||canonicalWakeClaim?.exact_recovery_scope){
   workerStage=repairCandidateLane?'EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE':childSourceStagingLane?'EXACT_SIGNED_CHILD_SOURCE_STAGING':exactDeliveryLane?'EXACT_SIGNED_ORIGINAL_DELIVERY':'EXACT_SAME_ORIGINAL_RECOVERY';
   const continuity=await requireFreshFinalLoopContinuity();
   const graph=assertRealityUnifiedShiftGraph(await shiftRpc(db,'reality_read_current_shift_execution_graph_v1',{}),{expectedShiftId:wakeReceipt.shift_id});
   const witness=await readSignedWorkerReleaseWitness(graph);
   const exact={db,claim:canonicalWakeClaim,delivery:governedWakeScope,release:witness.signedWorkerDurableReleaseWake,
    guard:continuity.shared_continuity_guard,runId:actualWorkerRunId,leaseId:governedWakeClaimId};
   const draft=repairCandidateLane?await Universe.runClaimedMaintenanceCandidateWake(exact):
    childSourceStagingLane?await Universe.stageClaimedChildSourcePlan({...exact,graph}):exactDeliveryLane?await Universe.runClaimedOriginalDeliveryWake(exact):await Universe.runClaimedRecoveryWake(exact);
   if(repairCandidateLane?draft.status!=='EXACT_SIGNED_MAINTENANCE_CANDIDATE_RETURN_VERIFIED':
     childSourceStagingLane?draft.status!=='EXACT_SIGNED_CHILD_SOURCE_PLAN_STAGED_AND_REOBSERVED':exactDeliveryLane?!Universe.isVerifiedOriginalDeliveryWakeResult(draft):
     draft.status!=='SAME_ORIGINAL_RECOVERY_PATCH_RECORDED')throw Error('EXACT_SIGNED_WORKER_RESULT_NOT_VERIFIED');
   // Settlement is not a completed wake until the independent receipt can
   // be re-read from the current Continuity worldline. No provider replay.
   const terminalReturn=exactDeliveryLane&&draft.original_job_completed===true?
    await Universe.verifySignedOriginalWorkerContinuityReturn({...exact,result:draft}):null;
   if(exactDeliveryLane&&draft.original_job_completed===true&&!terminalReturn)
    throw Error('EXACT_SETTLEMENT_CONTINUITY_RETURN_READBACK_PENDING_NO_REPLAY');
   const pulse=await shiftRpc(db,'reality_record_employee_shift_worker_pulse_v1',{
    p_shift_id:wakeReceipt.shift_id,p_status:'WAKE_COMPLETED',p_safe_result:draft.status});
   if(!isDurablyCompletedShiftWorkerPulse(pulse,wakeReceipt.shift_id))throw Error('EXACT_RECOVERY_PULSE_UNVERIFIED');
   durableWorkerCompletion=pulse;
   workerStage='WORKER_RESPONSE_PUBLICATION';
   if(!await attestCompletion(db)||!await releaseCompletedWake(db))throw Error('EXACT_RECOVERY_CLOSEOUT_UNVERIFIED');
   return res.status(200).json(terminalReturn?{...draft,final_loop_continuity_return:terminalReturn}:draft);
  }

  // An exact evidence-only checkpoint is a separate signed wake, never a
  // fallback after an executor. The existing lease release delivers eligible
  // successor work; neither a write nor a CAS count proves a successor ran.
  if(canonicalWakeClaim?.exact_checkpoint_scope){
   workerStage='EXACT_SIGNED_CONTINUITY_CHECKPOINT';
   const inspection=await requireFreshFinalLoopContinuity();
   const graph=assertRealityUnifiedShiftGraph(await shiftRpc(db,
    'reality_read_current_shift_execution_graph_v1',{}),{expectedShiftId:wakeReceipt.shift_id});
   const witness=await readSignedWorkerReleaseWitness(graph);
   const checkpoint=await Universe.recordExactSignedFinalLoopCheckpoint({
    db,wake:wakeReceipt,claim:canonicalWakeClaim,delivery:governedWakeScope,
    release:witness.signedWorkerDurableReleaseWake,inspection,runId:actualWorkerRunId,leaseId:governedWakeClaimId});
   if(checkpoint.evidence_checkpoint_acknowledged!==true)
    throw Error(checkpoint.status||'EXACT_CHECKPOINT_UNVERIFIED_NO_REPLAY');
   const pulse=await shiftRpc(db,'reality_record_employee_shift_worker_pulse_v1',{
    p_shift_id:wakeReceipt.shift_id,p_status:'WAKE_COMPLETED',p_safe_result:checkpoint.status});
   if(!isDurablyCompletedShiftWorkerPulse(pulse,wakeReceipt.shift_id))throw Error('EXACT_CHECKPOINT_PULSE_UNVERIFIED');
   durableWorkerCompletion=pulse;
   workerStage='WORKER_RESPONSE_PUBLICATION';
   if(!await attestCompletion(db)||!await releaseCompletedWake(db))throw Error('EXACT_CHECKPOINT_CLOSEOUT_UNVERIFIED');
   return res.status(200).json({...checkpoint,universe_publication_deferred_until_next_signed_wake:true});
  }

  // Admission is its own exact source-bound event in the existing signed worker.
  // It cannot enter unrelated executors or acquire original execution authority.
  if(claimedSourceAdmission){
   workerStage='EXACT_SOURCE_ADMISSION_CAPABILITY';
   const continuity=await requireFreshFinalLoopContinuity();
   const graph=assertRealityUnifiedShiftGraph(await shiftRpc(db,'reality_read_current_shift_execution_graph_v1',{}),{expectedShiftId:wakeReceipt.shift_id});
   const staged=await shiftRpc(db,'reality_read_final_loop_pr_source_plans_v1',{p_shift_id:wakeReceipt.shift_id});
   const proposal=routeQualifiedSourceAdmissionTrigger({graph,staged,guard:continuity.shared_continuity_guard,sourceAdmissionClaim:claimedSourceAdmission});
   const witness=await readSignedWorkerReleaseWitness(graph);
   const admissionPlan=Universe.planOriginalAdmission({signedSourceAdmission:{
    trigger:proposal,delivery:governedWakeScope,wake:wakeReceipt,graph,
    release:witness.signedWorkerDurableReleaseWake,workerRunId:actualWorkerRunId,
    env:process.env,sourceAdmissionClaim:claimedSourceAdmission},
    registeredActionKeys:witness.registeredRecoveryActionKeys});
   const selected=admissionPlan.decisions[0];
   if(admissionPlan.decisions.length!==1||selected?.source_event_id!==proposal.source_plan_id||
    selected.capability_key!==proposal.required_registered_capability||
    selected.decision!=='CANDIDATE_REQUIRES_ATOMIC_ADMISSION_RECHECK')
    throw Error('SOURCE_ADMISSION_REGISTERED_RELEASE_UNVERIFIED');
   const admission=await advanceQualifiedLargeParentAdmission({db,graph,proposal,claim:claimedSourceAdmission,
    release:witness.signedWorkerDurableReleaseWake,workerRunId:actualWorkerRunId,env:process.env,fetchImpl:fetch,
    githubToken:process.env.REALITY_BUILDER_DISPATCH_GITHUB_TOKEN||process.env.GITHUB_TOKEN||null});
   // Reconcile even an ambiguous write through independent reads, never
   // by repeating the admission transaction. Then return the new identity
   // into the SAME continuous qualifier and categorizer before releasing.
   let readback=null,successor=null;
   if([true,null].includes(admission.original_admitted)){
    workerStage='SOURCE_ADMISSION_CANONICAL_RETURN';
    const after=assertRealityUnifiedShiftGraph(await shiftRpc(db,'reality_read_current_shift_execution_graph_v1',{}),{expectedShiftId:wakeReceipt.shift_id});
    const afterPlans=await shiftRpc(db,'reality_read_final_loop_pr_source_plans_v1',{p_shift_id:wakeReceipt.shift_id});
    readback=Universe.qualifyExactCurrentShiftAdmissionReturn({proposal,admission,graph:after,staged:afterPlans,claim:claimedSourceAdmission});
    if(readback.status==='SOURCE_ADMISSION_ORIGINAL_INDEPENDENTLY_REOBSERVED'){
     workerStage='SOURCE_ADMISSION_EXISTING_QUALIFIER_RETURN';
     successor=await Universe.returnAdmittedOriginalToExistingQualifier({db,workerRunId:actualWorkerRunId,readback,
      claim:claimedSourceAdmission,release:witness.signedWorkerDurableReleaseWake,operatingLane:witness.signedWorkerReleaseOperatingLane,
      registeredActionKeys:witness.registeredRecoveryActionKeys,env:process.env,
      readCurrentContinuity:requireFreshFinalLoopContinuity,
      readGraph:async()=>assertRealityUnifiedShiftGraph(await shiftRpc(db,'reality_read_current_shift_execution_graph_v1',{}),
       {expectedShiftId:wakeReceipt.shift_id})});

    }
   }
   if(readback?.status!=='SOURCE_ADMISSION_ORIGINAL_INDEPENDENTLY_REOBSERVED')
    throw Error('SOURCE_ADMISSION_EXACT_CANONICAL_READBACK_REQUIRED_NO_REPLAY');
   const pulse=await shiftRpc(db,'reality_record_employee_shift_worker_pulse_v1',{
    p_shift_id:wakeReceipt.shift_id,p_status:'WAKE_COMPLETED',p_safe_result:successor?.status??readback.status});
   if(!isDurablyCompletedShiftWorkerPulse(pulse,wakeReceipt.shift_id))throw Error('SOURCE_ADMISSION_PULSE_UNVERIFIED');
   durableWorkerCompletion=pulse;
   workerStage='WORKER_RESPONSE_PUBLICATION';
   if(!await attestCompletion(db))throw Error('SOURCE_ADMISSION_WORKER_COMPLETION_UNVERIFIED');
   if(!await releaseCompletedWake(db))throw Error('SOURCE_ADMISSION_LEASE_RELEASE_UNVERIFIED');
   return res.status(200).json({status:successor?.status??readback.status,admission,readback,successor,
    current_shift_verified_auto_admission:readback,
    execution_authorized:false,installation_authorized:false,original_job_completed:false,production_changed:false,new_shift_started:false});
  }
  // A canonical RESUME is already one exact signed event, not a general
  // maintenance shift. Route it before unrelated business/engineering work.
  // The existing proof-change router still owns the action selection.
  if(canonicalEventRuntime&&governedWakeScope?.kind==='RESUME'&&strictContinuityCycle){
   workerStage='EXACT_CLAIMED_EVENT_CAPABILITY_SELECTION';
   const ingressTrigger=routeVerifiedFinalLoopResumeTrigger({
    continuity:finalLoopContinuityIngress,shiftId:wakeReceipt.shift_id,
    claimedEventId:governedWakeScope.event_id});
   if(originalLineageLane||ingressTrigger.status==='FINAL_LOOP_GOVERNED_ORIGINAL_LINEAGE_EVIDENCE_DUE'){
    if(!originalLineageLane||claimedParentStage||ingressTrigger.status!=='FINAL_LOOP_GOVERNED_ORIGINAL_LINEAGE_EVIDENCE_DUE')
     throw Error('EXACT_ORIGINAL_LINEAGE_EVENT_UNVERIFIED');
    workerStage='EXACT_SIGNED_ORIGINAL_LINEAGE_EVIDENCE';
    const graph=assertRealityUnifiedShiftGraph(await shiftRpc(db,'reality_read_current_shift_execution_graph_v1',{}),
     {expectedShiftId:wakeReceipt.shift_id});
    const witness=await readSignedWorkerReleaseWitness(graph,{exactLineageEvent:true});
    const current=await requireFreshFinalLoopContinuity(graph);
    const direction=routeVerifiedFinalLoopResumeTrigger({continuity:current,shiftId:wakeReceipt.shift_id,
     claimedEventId:governedWakeScope.event_id});
    const evidence=await Universe.stageClaimedOriginalLineage({db,delivery:governedWakeScope,claim:canonicalWakeClaim,
     release:witness.signedWorkerDurableReleaseWake,guard:current.shared_continuity_guard,direction,
     runId:actualWorkerRunId,leaseId:governedWakeClaimId});
    if(evidence.source_reconciled!==true||evidence.original_work_id!==direction.original_work_id||
     evidence.continuity_root_id!==direction.continuity_root_id||evidence.original_job_completed!==false||
     evidence.original_claim_admitted!==false||evidence.installation_authorized!==false)
     throw Error('EXACT_ORIGINAL_LINEAGE_INDEPENDENT_READBACK_UNVERIFIED_NO_REPLAY');
    const pulse=await shiftRpc(db,'reality_record_employee_shift_worker_pulse_v1',{
     p_shift_id:wakeReceipt.shift_id,p_status:'WAKE_COMPLETED',p_safe_result:evidence.status});
    if(!isDurablyCompletedShiftWorkerPulse(pulse,wakeReceipt.shift_id))
     throw Error('EXACT_ORIGINAL_LINEAGE_PULSE_UNVERIFIED');
    durableWorkerCompletion=pulse;
    workerStage='WORKER_RESPONSE_PUBLICATION';
    if(!await attestCompletion(db)||!await releaseCompletedWake(db))throw Error('EXACT_ORIGINAL_LINEAGE_CLOSEOUT_UNVERIFIED');
    return res.status(200).json({status:evidence.status,signed_original_lineage_evidence:evidence,
     original_job_completed:false,execution_authorized:false,installation_authorized:false,production_changed:false});
   }
   if(!claimedParentStage&&ingressTrigger.status==='FINAL_LOOP_GOVERNED_TRIGGER_EXISTING_CASE_VERIFIER_READY'){
    workerStage='EXACT_SIGNED_CASE_CI_VERIFIER';
    const current=await requireFreshFinalLoopContinuity();
    const trigger=routeVerifiedFinalLoopResumeTrigger({continuity:current,shiftId:wakeReceipt.shift_id,
     claimedEventId:governedWakeScope.event_id});
    const proof=await Universe.verifyClaimedMaintenanceCaseCi({db,env:process.env,delivery:governedWakeScope,
     claim:canonicalWakeClaim,wake:wakeReceipt,workerRunId:actualWorkerRunId,trigger,fetchImpl:fetch});
    if(proof.status!=='EXACT_SIGNED_MAINTENANCE_SOURCE_CI_RED_GREEN_INDEPENDENTLY_ATTESTED')
     throw Error('EXACT_SIGNED_CASE_CI_OUTCOME_UNVERIFIED');
    const readGraph=async()=>assertRealityUnifiedShiftGraph(await shiftRpc(db,
     'reality_read_current_shift_execution_graph_v1',{}),{expectedShiftId:wakeReceipt.shift_id});
    const graph=await readGraph();
    const continuityReturn=await requireFreshFinalLoopContinuity(graph);
    const continuation=Universe.projectSignedCaseCiReturn({graph,trigger,caseCi:proof,continuityReturn});
    if(continuation.status!=='SIGNED_CASE_CI_CANONICAL_RETURN_VERIFIED')
     throw Error('EXACT_SIGNED_CASE_CI_CONTINUITY_RETURN_UNVERIFIED_NO_REPLAY');
    const [universeReturn,artifactReturn]=await Promise.all([
     Universe.readSignedPostActionUniverseFeedback({
      db,ingress:current.shared_continuity_guard,readCurrentContinuity:async()=>continuityReturn}),
     Universe.readExactVerifiedMaintenanceArtifactReturn({db,trigger,caseCi:proof,continuation})
    ]);
    const wholeCycle=await Universe.readSignedWholeCycleVerdict({db,readGraph,ingress:current,
     continuityReturn,universeFeedback:universeReturn.feedback,verifiedContinuation:continuation.continuation});
    const pulse=await shiftRpc(db,'reality_record_employee_shift_worker_pulse_v1',{
     p_shift_id:wakeReceipt.shift_id,p_status:'WAKE_COMPLETED',p_safe_result:proof.status});
    if(!isDurablyCompletedShiftWorkerPulse(pulse,wakeReceipt.shift_id))
     throw Error('EXACT_SIGNED_CASE_CI_COMPLETION_PULSE_UNVERIFIED');
    durableWorkerCompletion=pulse;
    workerStage='WORKER_RESPONSE_PUBLICATION';
    if(!await attestCompletion(db))throw Error('EXACT_SIGNED_CASE_CI_WORKER_ATTESTATION_UNVERIFIED');
    if(!await releaseCompletedWake(db))throw Error('EXACT_SIGNED_CASE_CI_LEASE_RELEASE_UNVERIFIED');
    return res.status(200).json({...proof,continuity_return:continuation,final_loop_whole_cycle_acceptance:wholeCycle,
     final_loop_governed_engineering:continuation.final_loop_governed_engineering,
     verified_maintenance_artifact_return:artifactReturn,
     final_loop_blocker_liveness:wholeCycle.blocker_liveness??null,
     final_loop_universe_feedback:universeReturn.feedback,final_loop_executive_brief:universeReturn.executive});
   }
   const ingressScope=selectEngineeringDispatchScope({
    trigger:ingressTrigger,continuity:finalLoopContinuityIngress,
    delivery:governedWakeScope,wake:wakeReceipt,canonicalEventRuntime,strictContinuityCycle});
   // Evidence-only modes already returned above. Preserve the established
   // independent CI/terminal readback routes; never fall through on an
   // unqualified canonical event.
   const otherQualifiedRoute=!claimedParentStage&&[
    'FINAL_LOOP_GOVERNED_TRIGGER_RECONCILIATION_DUE',
    'FINAL_LOOP_GOVERNED_TRIGGER_TERMINAL_EVIDENCE_REQUALIFICATION_DUE'
   ].includes(ingressTrigger.status);
   if(!otherQualifiedRoute){
    if(!claimedParentStage){
    if(ingressScope!=='EXACT_CLAIMED_REVIEW_CAPABILITY_ONLY'){
     const reason=String(ingressTrigger.reason||'NO_ROUTE');
     workerStage=/^[A-Z][A-Z0-9_]{5,70}$/.test(reason)?reason:'EXACT_CLAIMED_EVENT_CAPABILITY_UNVERIFIED';
     throw Error('EXACT_CLAIMED_EVENT_CAPABILITY_UNVERIFIED');
    }
    }
    const currentReviewContinuity=await requireFreshFinalLoopContinuity();
    const exactReviewGraph=assertRealityUnifiedShiftGraph(
     await shiftRpc(db,'reality_read_current_shift_execution_graph_v1',{}),
     {expectedShiftId:wakeReceipt.shift_id});
    const finalLoopStagedActionRoutes=claimedParentStage?null:await Universe.readExactClaimedReviewRoutes({
     db,graph:exactReviewGraph,continuity:currentReviewContinuity,delivery:governedWakeScope});
    const finalLoopCategorizedReviewTrigger=claimedParentStage?{
     status:'FINAL_LOOP_EXISTING_PARENT_CONTINUATION_SELECTED_BY_SIGNED_EVENT',
     original_job_completed:false,execution_authorized_by_trigger:false
    }:routeVerifiedFinalLoopResumeTrigger({
     continuity:currentReviewContinuity,shiftId:wakeReceipt.shift_id,
     claimedEventId:governedWakeScope.event_id,stagedActions:finalLoopStagedActionRoutes});
    const {registeredRecoveryActionKeys,signedWorkerDurableReleaseWake}=await readSignedWorkerReleaseWitness(exactReviewGraph);
    workerStage='EXACT_CLAIMED_REVIEW_CAPABILITY_DISPATCH';
    let finalLoopChildReview={status:'FINAL_LOOP_CHILD_EXECUTOR_NOT_ENABLED',original_job_completed:false,production_changed:false};
    let exactReviewInvestigation={status:'NO_DETECTED_SHIFT_CONTINUITY_INCIDENT'};
  // The existing router selects the ledger's exact capability. The registry
  // contains trusted adapters only; no model-generated handler or code is run.
  const parentContinuation=claimedParentStage?await verifyCanonicalParentEvent({
   db,env:process.env,eventId:governedWakeScope.event_id,shiftId:wakeReceipt.shift_id,
   workerRunId:actualWorkerRunId,fetchImpl:fetch}):null;
  const selectedEventCapability=Universe.qualifySignedEvent({
   trigger:finalLoopCategorizedReviewTrigger,delivery:governedWakeScope,
   wake:wakeReceipt,graph:exactReviewGraph,release:signedWorkerDurableReleaseWake,
   workerRunId:actualWorkerRunId,registeredActionKeys:registeredRecoveryActionKeys,
   env:process.env,parentContinuation,claimedParentStage,continuity:currentReviewContinuity
  });
  const registeredEventHandlers=new Map([
   ['VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM',async()=>{
    // Reuse the existing registered capability and signed event lane.
    // The database, not the model or caller, selects the exact parent stage.
    const parent=parentContinuation;
    if(claimedParentStage&&parent?.status!=='EXACT_PARENT_CONTINUATION_VERIFIED')throw Error('FINAL_LOOP_CANONICAL_PARENT_EVENT_PROOF_UNVERIFIED');
    if(parent?.status==='EXACT_PARENT_CONTINUATION_VERIFIED'){
     // Universe.qualifySignedEvent has already fenced this same immutable parent snapshot.
     const opts={db,shiftId:wakeReceipt.shift_id,workerRunId:actualWorkerRunId,
      canonicalEventId:governedWakeScope.event_id,env:process.env,fetchImpl:fetch};
     if(parent.stage==='INTEGRATE_PREPARE'){
      let integration={status:'FINAL_LOOP_EXISTING_CROSS_SCOPE_RECEIPT_REUSED'};
      if(!parent.cross_scope_verified){
       integration=await advanceOneFinalLoopParentIntegration(opts);
       if(integration.independently_verified_integration_batch!==true)return integration;
      }
      // The native preparation RPC independently recomputes every proof.
      // It creates a review packet only, never publication authority.
      const draft=await shiftRpc(db,'reality_prepare_final_loop_parent_delivery_v1',{
       p_plan_id:parent.plan_id,p_worker_run_id:actualWorkerRunId},{timeoutMs:12000});
      if(draft?.status==='FINAL_LOOP_PARENT_DELIVERY_EXACT_OWNER_PUBLICATION_REQUIRED'&&
       draft.parent_original_work_id===parent.original_work_id&&draft.owner_id===parent.owner_id&&
       draft.publication_authorized===false&&draft.original_job_completed===false)
        return {...draft,integration_status:integration.status,production_changed:false};
      return {...integration,parent_delivery_status:draft?.status||'FINAL_LOOP_PARENT_DRAFT_READBACK_UNAVAILABLE',
       original_job_completed:false,production_changed:false};
     }
     if(['PUBLISH','VERIFY'].includes(parent.stage))
      return await advanceOneFinalLoopParentDelivery(opts);
     if(parent.stage==='RETURN'){
      const result=await shiftRpc(db,'reality_reconcile_verified_parent_universe_return_v1',{
       p_shift_id:wakeReceipt.shift_id,p_worker_run_id:actualWorkerRunId},{timeoutMs:12000});
      if(result?.status!=='FINAL_LOOP_VERIFIED_PARENT_RETURN_DURABLY_RECONCILED'||
       result.original_work_id!==parent.original_work_id||result.owner_id!==parent.owner_id||
       result.shift_id!==parent.shift_id||result.source_ref!==parent.source_ref||
        result.continuity_root_id!==parent.continuity_root_id||
        result.signed_return_event_id!==governedWakeScope.event_id||result.signed_return_worker_run_id!==actualWorkerRunId||
        result.prior_continuity_head_sha256!==parent.continuity_head_sha256||
        result.prior_continuity_revision!==parent.continuity_revision||
        result.return_appended!==true||result.same_original_independently_verified!==true||
       result.new_effect_executed!==false||result.new_authority_granted!==false||result.production_changed!==false)
       throw Error('FINAL_LOOP_PARENT_CANONICAL_RETURN_UNVERIFIED');
      return {...result,original_job_completed:false,verified_parent_return:true};
     }
     throw Error('FINAL_LOOP_PARENT_UNKNOWN_STAGE');
    }
    if(claimedParentStage)throw Error('FINAL_LOOP_PARENT_EVENT_NOT_CURRENT_NO_CHILD_REPLAY');
    const transport=await connectExistingIsolatedChildTransport({db,
     handoff:finalLoopCategorizedReviewTrigger.canonical_claim_handoff,env:process.env,fetchImpl:fetch});
    return transport.ready===true?
     await advanceCanonicalFinalLoopChildReview({db,trigger:finalLoopCategorizedReviewTrigger,
      workerRunId:actualWorkerRunId,env:process.env,readCurrentContinuity:requireFreshFinalLoopContinuity,
      runIsolatedAdvisory:transport.runIsolatedAdvisory,fetchImpl:fetch}):
     {status:transport.status,original_job_completed:false,production_changed:false,
      installation_authorized:false,repair_executed:false};
   }]
  ]);
  const selectedEventHandler=registeredEventHandlers.get(selectedEventCapability);
  const supervision=selectedEventHandler&&!claimedParentStage?await Universe.readExactSignedShiftSupervision({
   db,graph:exactReviewGraph,signedScope:finalLoopCategorizedReviewTrigger.canonical_claim_handoff,
   readCurrentContinuity:requireFreshFinalLoopContinuity}):null;
  if(supervision?.direction==='DO_NOT_REEXECUTE'&&supervision.independently_verified_final_receipt_ref)
   return res.status(202).json({status:'EXACT_SIGNED_ORIGINAL_ALREADY_SETTLED_NO_REPLAY',
    exact_shift_supervision:supervision,work_completed:false,installation_authorized:false,production_changed:false});
   if(selectedEventHandler){
    // Proof can change during release and supervision reads.
    const atDispatch=await requireFreshFinalLoopContinuity();
    if(atDispatch.revision!==currentReviewContinuity.revision||
     atDispatch.continuity_head_sha256!==currentReviewContinuity.continuity_head_sha256)
     throw Error('EXACT_CLAIMED_CAPABILITY_CONTINUITY_DRIFT_NO_REPLAY');
    if(!claimedParentStage){
     // The common read-only receipt contract fits child review. Parent
     // publication/return still require their distinct native effect proofs.
     finalLoopChildReview=await Universe.executeRegisteredCapability({
      wake:wakeReceipt,graph:exactReviewGraph,action:selectedEventCapability,
      authorityBasis:'SIGNED_EXISTING_WARRANT',handler:selectedEventHandler,env:process.env});
     if(finalLoopChildReview.router_status!=='REGISTERED_CAPABILITY_HANDLER_INVOKED')
      throw Error('EXACT_CLAIMED_CAPABILITY_OUTCOME_UNVERIFIED_NO_REPLAY');
    }else try{
     finalLoopChildReview=await selectedEventHandler();
    }catch{
     finalLoopChildReview={status:'FINAL_LOOP_CANONICAL_TRANSPORT_UNVERIFIED_NO_REPLAY',
      original_job_completed:false,production_changed:false};
    }
   // Capture only the bounded outcome immediately; a later projection must
   // not erase the capability result or turn it into settlement evidence.
   canonicalReviewCheckpoint=boundedRegisteredCapabilityCheckpoint(
    selectedEventCapability,claimedParentStage?{...finalLoopChildReview,original_job_completed:false}:finalLoopChildReview);
   if(canonicalReviewCheckpoint)
    console.info('REALITY_REGISTERED_CAPABILITY_CHECKPOINT',
     JSON.stringify(canonicalReviewCheckpoint));
  }
  if(!selectedEventHandler){
   finalLoopChildReview={status:'FINAL_LOOP_CLAIMED_CAPABILITY_DISPATCH_UNVERIFIED',
    continuity_blocker_code:typeof finalLoopCategorizedReviewTrigger.reason==='string'&&
     /^[A-Z0-9_]{3,100}$/.test(finalLoopCategorizedReviewTrigger.reason)?
      finalLoopCategorizedReviewTrigger.reason:'EXACT_REGISTERED_CAPABILITY_OR_RELEASE_WITNESS_REQUIRED',
    original_job_completed:false,production_changed:false};
   canonicalReviewCheckpoint=boundedRegisteredCapabilityCheckpoint(
    'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM',finalLoopChildReview);
   throw Error('EXACT_CLAIMED_CAPABILITY_DISPATCH_UNVERIFIED');
  }
  // A verified suspension is a successful observation, not another failed
  // execution. Route its exact successor to the existing incident investigator
  // during the same signed wake, before waiting for a new proof-change event.
  const verifiedSuspensionInvestigationDue=
   finalLoopChildReview.status==='FINAL_LOOP_CANONICAL_SPINE_RETURN_INDEPENDENTLY_OBSERVED_ORIGINAL_OPEN'&&
   finalLoopChildReview.next_governed_action==='QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY'&&
   finalLoopChildReview.child_claimed===false&&finalLoopChildReview.model_invoked===false&&
   finalLoopChildReview.original_job_completed===false;
  // An already-returned observation can still lack the provider artifact.
  // Route that distinct verified state to the existing incident detector.
  const unresolvedInvocationInvestigationDue=
   finalLoopChildReview.status==='FINAL_LOOP_CANONICAL_UNRESOLVED_INVOCATION_RECOVERY_REQUIRED_NO_CLAIM'&&
   finalLoopChildReview.next_governed_action==='QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY'&&
   finalLoopChildReview.parent_original_completed===false&&
   finalLoopChildReview.external_effect_performed===false;
  // Reuse the existing investigator for unresolved provider verification.
  // The signed parent event binds the investigation lease. No replay.
  const parentProviderInvestigationDue=claimedParentStage==='VERIFY'&&
   parentContinuation?.status==='EXACT_PARENT_CONTINUATION_VERIFIED'&&
   ['FINAL_LOOP_PARENT_PROVIDER_EFFECT_UNCERTAIN_NO_REPOST',
    'FINAL_LOOP_PARENT_PROVIDER_READBACK_AMBIGUOUS_NO_REPOST'].includes(finalLoopChildReview.status)&&
   finalLoopChildReview.original_job_completed===false&&
   finalLoopChildReview.automatic_provider_replay_authorized===false;
  // Record the exact transition before worker completion.
  let finalLoopBlockerIncident={status:'NO_FINAL_LOOP_TRANSITION_BLOCKER_OBSERVED'};
  if(canonicalEventRuntime&&(verifiedSuspensionInvestigationDue||unresolvedInvocationInvestigationDue||[
   'FINAL_LOOP_CONTINUITY_RPC_NOT_REGISTERED_UNVERIFIED','FINAL_LOOP_CONTINUITY_RETURN_OUTCOME_UNVERIFIED',
   'FINAL_LOOP_CONTINUITY_RETURN_PROOF_UNVERIFIED','FINAL_LOOP_CONTINUITY_RETURN_READBACK_UNVERIFIED'
  ].includes(finalLoopChildReview.continuity_blocker_code))){
   try{
    finalLoopBlockerIncident=await shiftRpc(db,'reality_observe_signed_shift_no_progress_v1',{
     p_shift_id:wakeReceipt.shift_id,p_worker_run_id:actualWorkerRunId,
     p_safe_result:verifiedSuspensionInvestigationDue?
      'FINAL_LOOP_VERIFIED_SUSPENSION_INVESTIGATION_REQUIRED':unresolvedInvocationInvestigationDue?
      'FINAL_LOOP_UNRESOLVED_INVOCATION_INVESTIGATION_REQUIRED':finalLoopChildReview.continuity_blocker_code});
    if(verifiedSuspensionInvestigationDue&&finalLoopBlockerIncident?.status==='SIGNED_FINAL_LOOP_BLOCKER_INCIDENT_RECORDED'){
     exactReviewInvestigation=await investigateOneSignedShiftContinuityIncident({
      db,env:process.env,shiftId:wakeReceipt.shift_id,workerRunId:actualWorkerRunId,
      suspensionEventId:governedWakeScope.event_id,fetchImpl:fetch
     }).catch(error=>({status:'SHIFT_CONTINUITY_INVESTIGATION_PROOF_UNAVAILABLE',
       failure_code:classifySignedContinuityClaimTransportError(error),execution_authorized:false,
       installation_authorized:false,production_changed:false}));
    }
   }catch{
    finalLoopBlockerIncident={status:'FINAL_LOOP_BLOCKER_INCIDENT_HANDOFF_UNVERIFIED',
     original_job_completed:false,production_changed:false};
   }
  }

  if(canonicalEventRuntime&&parentProviderInvestigationDue){
   exactReviewInvestigation=await investigateOneSignedShiftContinuityIncident({
    db,env:process.env,shiftId:wakeReceipt.shift_id,workerRunId:actualWorkerRunId,
    parentProviderEventId:governedWakeScope.event_id,fetchImpl:fetch
   }).catch(error=>({status:'SHIFT_CONTINUITY_INVESTIGATION_PROOF_UNAVAILABLE',
    failure_code:classifySignedContinuityClaimTransportError(error),execution_authorized:false,
    installation_authorized:false,production_changed:false}));
  }

    // Preserve the selected capability's result, rather than letting an
    // unrelated operation overwrite the completion pulse. A fresh verifier
    // return is required; no claim of original completion is made here.
    workerStage='EXACT_CLAIMED_REVIEW_CONTINUITY_RETURN_FENCE';
    const finalLoopContinuityReturn=await requireFreshFinalLoopContinuity();
    const universeReturn=await Universe.readSignedPostActionUniverseFeedback({
     db,ingress:currentReviewContinuity.shared_continuity_guard,readCurrentContinuity:async()=>finalLoopContinuityReturn,
     checkpoint:canonicalReviewCheckpoint});
    const finalLoopWholeCycleAcceptance=await Universe.readSignedWholeCycleVerdict({
     db,readGraph:async()=>assertRealityUnifiedShiftGraph(await shiftRpc(db,'reality_read_current_shift_execution_graph_v1',{}),
      {expectedShiftId:wakeReceipt.shift_id}),ingress:currentReviewContinuity,continuityReturn:finalLoopContinuityReturn,
     universeFeedback:universeReturn.feedback,parentReturn:finalLoopChildReview.verified_parent_return===true?finalLoopChildReview:null});
    const [sourceReadiness,recoveryDisposition]=claimedParentStage?[null,null]:await Promise.all([
     Universe.readExactSignedPrSourceReadiness({graph:exactReviewGraph,trigger:finalLoopCategorizedReviewTrigger}),
     Universe.readExactReviewedRecoveryDisposition({db,delivery:governedWakeScope,graph:exactReviewGraph,
      stagedActions:finalLoopStagedActionRoutes,trigger:finalLoopCategorizedReviewTrigger,
      guard:finalLoopContinuityReturn.shared_continuity_guard,workerRunId:actualWorkerRunId,
      leaseId:governedWakeClaimId,release:signedWorkerDurableReleaseWake,childReview:finalLoopChildReview})
    ]);
    const pulse=await shiftRpc(db,'reality_record_employee_shift_worker_pulse_v1',{
     p_shift_id:wakeReceipt.shift_id,p_status:'WAKE_COMPLETED',
     p_safe_result:canonicalReviewCheckpoint?.status||'EXACT_CLAIMED_CAPABILITY_OUTCOME_UNVERIFIED'});
    if(!isDurablyCompletedShiftWorkerPulse(pulse,wakeReceipt.shift_id))
     throw Error('EXACT_CLAIMED_CAPABILITY_COMPLETION_PULSE_UNVERIFIED');
    durableWorkerCompletion=pulse;
    workerStage='WORKER_RESPONSE_PUBLICATION';
    if(!await attestCompletion(db))throw Error('EXACT_CLAIMED_CAPABILITY_ATTESTATION_UNVERIFIED');
    // A completed exact review can leave newly reconciliable observations.
    // Ask the existing inbox to qualify the changed condition once; the
    // existing lease-release trigger, not a timer or direct HTTP, delivers it.
    let ledgerReturnContinuation=null;
    if(finalLoopChildReview.status==='FINAL_LOOP_CANONICAL_SPINE_RETURN_NOT_CONFIRMED_NO_CLAIM'&&
       finalLoopChildReview.return_status==='FINAL_LOOP_SPINE_RETURN_PENDING_EVENTS_REQUIRE_CAUSAL_RECONCILIATION'&&
       signedWorkerDurableReleaseWake.status==='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'&&
       /^[a-f0-9-]{36}$/i.test(signedWorkerDurableReleaseWake.release_claim_id||'')){
     try{
      ledgerReturnContinuation=await shiftRpc(db,'reality_stage_final_loop_ledger_return_v1',{
       p_shift_id:wakeReceipt.shift_id,p_release_claim_id:signedWorkerDurableReleaseWake.release_claim_id});
     }catch{
      ledgerReturnContinuation={status:'LEDGER_RETURN_STAGING_OUTCOME_UNVERIFIED_NO_REPLAY',execution_authorized:false};
     }
    }
    if(!await releaseCompletedWake(db))throw Error('EXACT_CLAIMED_CAPABILITY_LEASE_RELEASE_UNVERIFIED');
    return res.status(200).json({
     status:canonicalReviewCheckpoint?.status||'EXACT_CLAIMED_CAPABILITY_OUTCOME_UNVERIFIED',
     registered_capability_checkpoint:canonicalReviewCheckpoint,
     signed_worker_durable_release_wake:signedWorkerDurableReleaseWake,
     final_loop_continuity_ingress:finalLoopContinuityIngress,
     final_loop_continuity_return:finalLoopContinuityReturn,final_loop_whole_cycle_acceptance:finalLoopWholeCycleAcceptance,
     final_loop_proof_carrying_recovery:finalLoopWholeCycleAcceptance.proof_carrying_recovery??null,
     final_loop_signed_proof_recovery:finalLoopWholeCycleAcceptance.signed_proof_recovery??null,
     final_loop_existing_case_ci_recovery:finalLoopWholeCycleAcceptance.existing_case_ci_recovery??null,
     final_loop_blocker_liveness:finalLoopWholeCycleAcceptance.blocker_liveness??null,
     final_loop_universe_feedback:universeReturn.feedback,final_loop_executive_brief:universeReturn.executive,
     final_loop_categorized_review_trigger:finalLoopCategorizedReviewTrigger,
     final_loop_staged_action_routes:finalLoopStagedActionRoutes,
     riley_pr_source_readiness:sourceReadiness,final_loop_recovery_continuation:recoveryDisposition,
     exact_shift_supervision:supervision,
     final_loop_child_review:finalLoopChildReview,final_loop_blocker_incident:finalLoopBlockerIncident,
     shift_continuity_investigation:exactReviewInvestigation,
     ledger_return_continuation:ledgerReturnContinuation,
     original_job_completed:false,execution_authorized:false,installation_authorized:false,
     production_changed:false,new_shift_started:false});
   }
  }

  // There is intentionally no periodic or broad-shift fallback. An exact
  // capability that still lacks a canonical adapter is unfinished work.
  // The existing failure receipt and lease cleanup retain its identity.
  workerStage='EXACT_SIGNED_CAPABILITY_ADAPTER_NOT_CONNECTED';
  throw Error('EXACT_SIGNED_CAPABILITY_ADAPTER_NOT_CONNECTED');
 }catch(error){
  // A durable worker-completed receipt cannot be overwritten merely because
  // HTTP response serialization/delivery fails afterward. Preserve the
  // independently stored checkpoint; the dispatcher can read it back.
  if(durableWorkerCompletion){
   if(!mayAcknowledgeCompletedShiftWake(durableWorkerCompletion,activePulseShiftId,
      workerCompletionAttestedBeforeResponse,wakeLeaseReleasedBeforeResponse)){
    // Keep the pulse for reconciliation; missing attestation or lease release
    // cannot become success, and must not replace durable execution evidence.
    shiftDbTransportUnreachable=isShiftDatabaseTransportUnreachable(error);
    if(res.headersSent)return;
    return res.status(503).json({status:'DURABLE_SHIFT_WAKE_CLOSEOUT_UNVERIFIED_NO_REPLAY',
     work_completed:false,original_job_completed:false,installation_authorized:false,
     production_changed:false,new_shift_started:false});
   }
   console.warn('REALITY_SHIFT_WORKER_RESPONSE_FAILED_AFTER_DURABLE_COMPLETION');
   if(res.headersSent)return;
   return res.status(200).json({
    status:'DURABLE_SHIFT_WAKE_COMPLETED_RESPONSE_FALLBACK',
    registered_capability_checkpoint:canonicalReviewCheckpoint,
    actual_worker_completion_receipt:durableWorkerCompletion,
    original_job_completed:false,installation_authorized:false,
    production_changed:false,new_shift_started:false
   });
  }
  // Persist stage only; never provider error text or credentials.
  console.warn('REALITY_SHIFT_WORKER_FAILED_STAGE',workerStage);
  // Classify transport failure without exposing RPC credentials or sending
  // another database write while the boundary is demonstrably unavailable.
  shiftDbTransportUnreachable=reviewClaimFailure?.transport_unreachable===true||isShiftDatabaseTransportUnreachable(error);
  if(shiftDbTransportUnreachable)
   console.warn('REALITY_SHIFT_WORKER_DATABASE_TRANSPORT_UNAVAILABLE');
  const safeStage=/^[A-Z][A-Z0-9_]{5,70}$/.test(workerStage)?
   workerStage:'UNCLASSIFIED_STAGE';
  // Best-effort independent failure timestamp; never claim a model/tool
  // succeeded, never take another job claim and never leak provider secrets.
  if(!shiftDbTransportUnreachable&&activePulseDb&&
     /^[a-f0-9-]{36}$/i.test(activePulseShiftId||'')){
   try{
    await shiftRpc(activePulseDb,
     'reality_record_employee_shift_worker_pulse_v1',{
      p_shift_id:activePulseShiftId,p_status:'WAKE_FAILED',
      p_safe_result:reviewClaimFailure?.failure_code??('WORKER_'+safeStage+'_UNVERIFIED')
     });
   }catch{/* Failed heartbeat is not a substitute for work evidence. */}
  }
  return res.status(503).json({
   ok:false,error:'SHIFT_WORKER_PROVIDER_OR_DATABASE_UNVERIFIED',
   ...(reviewClaimFailure?{signed_review_failure_code:reviewClaimFailure.failure_code,
    signed_review_claim_outcome:reviewClaimFailure.claim_outcome,replay_authorized:false}:{}),
   registered_capability_checkpoint:canonicalReviewCheckpoint,
   work_completed:false,installation_authorized:false,
   production_changed:false});
 }finally{
  // Only a lane with verified durable completion may attest COMPLETED.
  // HTTP 202 is not completion. If the pulse exists but attestation is
  // uncertain, leave the run for reconciliation rather than recasting it.
  if(actualWorkerRunId&&!workerCompletionAttestedBeforeResponse&&
      !durableWorkerCompletion&&activePulseDb&&!shiftDbTransportUnreachable){
   const stage=/^[A-Z][A-Z0-9_]{5,70}$/.test(workerStage)?
    workerStage:'UNCLASSIFIED_STAGE';
   try{
    await shiftRpc(activePulseDb,'reality_record_signed_worker_actual_run_v1',{
     p_run_id:actualWorkerRunId,p_status:'FAILED',p_stage:stage
    });
   }catch{
    console.warn('REALITY_SIGNED_WORKER_FINAL_ATTESTATION_UNAVAILABLE');
   }
  }
  // A failed release leaves a bounded lease, not another concurrent worker.
  // This does not settle customer work or change any authorization.
  if(governedWakeClaimId&&!wakeLeaseReleasedBeforeResponse&&
      activePulseDb&&!shiftDbTransportUnreachable){
   try{
    const released=await shiftRpc(activePulseDb,
     'reality_release_governed_shift_worker_run_v1',
     {p_claim_id:governedWakeClaimId});
    if(released?.status!=='WAKE_RELEASED')
     console.warn('REALITY_SHIFT_WORKER_WAKE_LEASE_NOT_RELEASED');
   }catch{
    console.warn('REALITY_SHIFT_WORKER_WAKE_LEASE_RELEASE_UNVERIFIED');
   }
  }
 }
}
