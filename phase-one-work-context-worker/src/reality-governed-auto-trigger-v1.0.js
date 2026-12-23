import {runLedgerIndependentVerifierRecheck} from './reality-independent-verifier-recheck-v1.js';
import {EXACT_PREPARED_CI_ADMISSION_ACTION,projectExactPreparedCaseCiAdmissionHold} from './reality-signed-maintenance-case-ci-live-verifier-v1.js';
// Durable, same-original-job governed trigger. Existing owner-confirmed work
// may initiate investigation automatically; it cannot authorize installation.
// Database RPCs independently re-read owner goal epoch and source Continuity.
import {resolveReliabilityBenchmarkDb}
 from './reality-reliability-db-boundary-v0.1.js';
import {validUuid} from './reality-private-chat-store-v0.1.js';
import {shiftRpc} from './reality-governed-shift-boundary-v1.js';
import {Universe} from './reality-universe-interface-v1.js';

export const GOVERNED_AUTO_TRIGGER_VERSION='reality-governed-auto-trigger-v1.0';
const WORK=/^work:[a-f0-9]{32}$/;
const SHA=/^[a-f0-9]{40}$/;
const fail=code=>{throw Error('GOVERNED_AUTO_TRIGGER_'+code)};
export function capabilityFromSourcePath(path){
 if(typeof path!=='string'||
    !/^src\/reality-extensions\/[a-z0-9._/-]+\.mjs$/.test(path)||
    path.includes('//')||path.split('/').includes('..'))
  fail('SOURCE_PATH_UNVERIFIED');
 const name=path.split('/').at(-1).replace(/\.mjs$/,'').replace(/[._-]+/g,'_');
 if(!/^[a-z][a-z0-9_]{2,90}$/.test(name))fail('SOURCE_CAPABILITY_ID_INVALID');
 return name;
}
function database({session,env}){
 if(env.VERCEL_ENV!=='preview'||
    env.REALITY_UNIVERSE_PERSISTENCE_ENABLED!=='true'||
    !validUuid(session?.user_id)||
    session.config?.url!=='https://'+env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF+'.supabase.co')
  fail('AUTHENTICATED_ISOLATED_PREVIEW_ONLY');
 const db=resolveReliabilityBenchmarkDb(env);
 if(!db?.strictSecrets||!db.secretKey||db.url!==session.config.url||
     db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF)
  fail('TRUSTED_DATABASE_BOUNDARY_REQUIRED');
 return db;
}
async function call(db,name,args,fetchImpl=fetch){
 const r=await fetchImpl(db.url+'/rest/v1/rpc/'+name,{
  method:'POST',redirect:'error',cache:'no-store',headers:{
   apikey:db.secretKey,authorization:'Bearer '+db.secretKey,
   'content-type':'application/json',accept:'application/json'},
  body:JSON.stringify(args),
 });
 if(!r.ok)fail('DATABASE_RPC_REJECTED_'+r.status);
 const result=await r.json().catch(()=>null);
 if(result===null||typeof result!=='object')fail('RPC_RECEIPT_REQUIRED');
 return result;
}
export async function registerOriginalJobCapabilityAutoTrigger({
 session,conversationId,originalWorkId,originalWorkEventId,
 goalTransitionEventId,evidence,
 env=process.env,invoke=call,
}={}){
 const db=database({session,env});
 if(!validUuid(conversationId)||!WORK.test(originalWorkId)||
    !validUuid(originalWorkEventId)||!validUuid(goalTransitionEventId)||
    evidence?.independently_verified!==true||
    !SHA.test(evidence.source_sha)||
    !Number.isSafeInteger(evidence.original_provider_failed_run_id)||
    evidence.original_provider_failed_run_id<1)
  fail('PINNED_INDEPENDENT_ORIGINAL_FAILURE_REQUIRED');
 const capabilityId=capabilityFromSourcePath(evidence.source_path);
 const response=await invoke(db,'reality_enqueue_governed_auto_trigger_v1',{
  p_owner_id:session.user_id,
  p_conversation_id:conversationId,
  p_original_work_id:originalWorkId,
  p_original_work_event_id:originalWorkEventId,
  p_goal_transition_event_id:goalTransitionEventId,
  p_capability_id:capabilityId,
 });
 if(!validUuid(response.trigger_id)||
    response.original_work_id!==originalWorkId||
    response.source_event_id!==originalWorkEventId||
    !['PENDING_VERIFIED_GAP_REOBSERVATION',
      'CLAIMED_FOR_INDEPENDENT_INVESTIGATION',
      'EVIDENCE_RECONCILIATION_REQUIRED'].includes(response.phase)||
    response.installation_authorized!==false||
    response.original_job_completed!==false||
    response.production_changed!==false||
    response.new_customer_job_created!==false)
  fail('DURABLE_PROVIDER_RECEIPT_MISMATCH');
 return Object.freeze({
  status:response.phase,trigger_id:response.trigger_id,
  original_work_id:originalWorkId,
  capability_id:capabilityId,
  owner_action_required:false,new_customer_job_created:false,
  installation_authorized:false,original_job_completed:false,
  production_changed:false,
 });
}
export async function claimOriginalJobCapabilityAutoTrigger({
 session,triggerId,originalWorkId,env=process.env,invoke=call,
}={}){
 const db=database({session,env});
 if(!validUuid(triggerId)||!WORK.test(originalWorkId))
  fail('CLAIM_SCOPE_INVALID');
 const result=await invoke(db,'reality_claim_governed_auto_trigger_v1',{
  p_trigger_id:triggerId,p_owner_id:session.user_id,
  p_original_work_id:originalWorkId,
 });
 if(result.trigger_id!==triggerId||!validUuid(result.claim_id)||
    result.original_work_id!==originalWorkId||
    !validUuid(result.original_work_event_id)||
    result.phase!=='CLAIMED_FOR_INDEPENDENT_INVESTIGATION'||
    result.reobserve_before_generation!==true||
    result.installation_authorized!==false||
    result.original_job_completed!==false||
    result.production_changed!==false||
    result.new_customer_job_created!==false)
  fail('CLAIMED_TRUST_BOUNDARY_INVALID');
 return Object.freeze({
  ...result,source:'SERVICE_ROLE_ATOMIC_CLAIM',
  model_generation_authorized:false,
  installation_authorized:false,original_job_completed:false,
 });
}


const signedShiftUUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const signedShiftSHA=/^sha256:[a-f0-9]{64}$/;
const signedShiftWORK=/^work:[a-f0-9]{32}$/;
const signedShiftISSUE=/^https:\/\/github\.com\/maloney2323\/Reality\/issues\/([1-9]\d*)$/;
const signedFrozenTEST=/^test\/reality-frozen-regressions\/[a-z0-9._-]+\.test\.js$/;
const signedInvestigationRECEIPT=/^supabase:weekly_employee_investigation_receipts_v1:[a-f0-9-]{36}$/;
const denyOriginalAdmit=code=>{throw Error('GOVERNED_AUTO_TRIGGER_'+code)};
// Reuse an EXISTING frozen owner shift: investigation -> independent RED ->
// service-only exact ORIGINAL. Neither the model nor this module can install.
export async function runAuthorizedShiftSourceRepairAutoTrigger({
 graph,investigation,independentFrozenFailure,admit
}={}){
 if(graph?.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||
    !signedShiftUUID.test(graph.shift_id||'')||
    !signedShiftUUID.test(graph.owner_id||'')||
    !signedShiftSHA.test(graph.plan_fingerprint||'')||
    !Array.isArray(graph.jobs)||graph.jobs.length<1||graph.jobs.length>4||
    typeof admit!=='function')
  denyOriginalAdmit('TRUSTED_OWNER_SHIFT_REQUIRED');
 const ref=investigation?.source_ref;
 const match=signedShiftISSUE.exec(ref||'');
 const exact=graph.jobs.filter(x=>x.source_ref===ref);
 if(!match||exact.length!==1||
    exact[0].original_kind!=='SOURCE_REVIEW_NOT_YET_AN_EXECUTABLE_ORIGINAL'||
    exact[0].original_work_id!==null||exact[0].phase!=='NOT_ADMITTED'||
    exact[0].independent_source_proof_verified!==true||
    !signedShiftSHA.test(exact[0].source_proof_sha256||'')||
    investigation.issue_number!==Number(match[1])||
    !['Riley','Taylor','Quinn'].includes(investigation.employee)||
    !signedInvestigationRECEIPT.test(investigation.investigation_receipt_ref||'')||
    !signedShiftSHA.test(investigation.provider_evidence_sha256||'')||
    !['CURRENT_SOURCE_INSPECTED_EXACT_TASK_REQUIRES_TEST',
      'HISTORICAL_PROVIDER_FAILURE_VERIFIED_FRESH_REPRODUCTION_REQUIRED'
     ].includes(investigation.investigation_status))
  denyOriginalAdmit('EXACT_SOURCE_AND_INVESTIGATION_REQUIRED');
 const proof=independentFrozenFailure,run=proof?.run,id=run?.id;
 if(proof?.source_verified!==true||proof.failed_test_verified!==true||
    proof.failure_signature!=='CURRENT_SHIFT_AUTO_ADMISSION_MISSING'||
    !signedFrozenTEST.test(proof.test_path||'')||
    !/^[a-f0-9]{64}$/.test(proof.test_sha256||'')||
    !Number.isSafeInteger(id)||id<1||
    run.status!=='completed'||run.conclusion!=='failure'||
    !/^[a-f0-9]{40}$/.test(run.head_sha||'')||
    run.head_repository?.full_name!=='maloney2323/Reality'||
    run.html_url!=='https://github.com/maloney2323/Reality/actions/runs/'+id||
    !['Reality current-shift original qualification acceptance',
      'Reality current shift governed auto-admission frozen contract'].includes(run.name))
  denyOriginalAdmit('CURRENT_INDEPENDENT_FROZEN_RED_REQUIRED');
 const request={
  p_owner_id:graph.owner_id,p_shift_id:graph.shift_id,
  p_plan_fingerprint:graph.plan_fingerprint,
  p_source_ref:ref,p_source_proof_sha256:exact[0].source_proof_sha256,
  p_evidence_receipt_ref:investigation.investigation_receipt_ref,
  p_provider_evidence_sha256:investigation.provider_evidence_sha256,
  p_frozen_failure_run_id:id,p_failure_source_sha:run.head_sha,
  p_frozen_test_path:proof.test_path,
  p_frozen_test_sha256:proof.test_sha256,
  p_failure_signature:proof.failure_signature
 };
 const result=await admit(Object.freeze(request));
 if(result?.status!=='EXACT_OWNER_SHIFT_REPAIR_ORIGINAL_ADMITTED'||
    result.shift_id!==graph.shift_id||result.owner_id!==graph.owner_id||
    result.source_ref!==ref||
    !signedShiftWORK.test(result.original_work_id||'')||
    result.installation_authorized!==false||
    result.production_changed!==false||
    result.original_job_completed!==false)
  denyOriginalAdmit('SERVICE_FENCED_ORIGINAL_RECEIPT_INVALID');
 return Object.freeze({...result,
  investigation_receipt_ref:investigation.investigation_receipt_ref,
  frozen_failure_run_id:id,independent_red_acceptance_verified:true,
  owner_warrant_reused:true,new_shift_created:false,
  installation_authorized:false,production_changed:false});
}

// The same existing governor also brokers independently failed original-repair
// continuations. The service-only durable claim remains the authority source;
// no model prompt or Chat answer can mint a shift, job, install or settlement.
export {continueSameOriginalRecoveryAfterVerifiedFailure}
 from './reality-same-original-recovery-attempt-v2.js';

// Existing signed maintenance Universe -> Governed Trigger policy.
// This DOES NOT create a trigger service, owner authority, or another shift.
// It consumes a *durably admitted and independently read* Spine transition.
// Only a real one-use owner receipt permits the existing installer to be
// dispatched; the installer still performs its own atomic authorization fence.
export function routeSignedMaintenanceContinuityTrigger({
 continuity,originalGate,ownerId,shiftId
}={}){
 const blocked=(reason)=>Object.freeze({
  status:'SIGNED_MAINTENANCE_TRIGGER_BLOCKED',
  reason,trigger_source:'CANONICAL_CONTINUITY_SPINE',
  owner_action_required:false,installer_dispatch_permitted:false,
  installer_reconcile_only:false,independent_postinstall_due:false,
  same_original_work_due:false,execution_authorized_by_trigger:false,
  original_job_completed:false,new_shift_started:false,
  production_changed:false
 });
 if(!signedShiftUUID.test(ownerId||'')||!signedShiftUUID.test(shiftId||'')||
  originalGate?.owner_id!==ownerId||originalGate?.shift_id!==shiftId||
  originalGate?.status!=='EXISTING_ORIGINAL_AUTHORIZED_INTERNAL_MAINTENANCE'||
  originalGate.read_only!==true||
  originalGate.warrant_mode!=='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'||
  originalGate.installation_authorized!==false||
  originalGate.original_job_completed!==false||
  originalGate.production_changed!==false)
  return blocked('ORIGINAL_SIGNED_OWNER_SHIFT_NOT_VERIFIED');
 if(continuity?.continuity_committed!==true||
  !signedShiftUUID.test(continuity.continuity_root_id||'')||
  !signedShiftUUID.test(continuity.latest_event_id||'')||
  continuity.original_job_completed!==false||
  continuity.new_shift_started!==false||continuity.production_changed!==false)
  return blocked('INDEPENDENT_UNIVERSE_CONTINUITY_RECEIPT_REQUIRED');
 const routes={
  CONTINUITY_VERIFIED_TARGET_AWAITING_OWNER_CLICK:{
   next_action:'AWAIT_EXACT_OWNER_APPROVAL',owner_action_required:true
  },
  CONTINUITY_VERIFIED_APPROVAL_RECEIPTED_INSTALL_ELIGIBLE:{
   next_action:'CONTINUE_PREVIOUSLY_APPROVED_EXACT_INSTALL',
   installer_dispatch_permitted:true
  },
  CONTINUITY_VERIFIED_APPROVAL_FENCED_OR_INSTALLED:{
   next_action:'GET_ONLY_RECONCILE_PREVIOUSLY_FENCED_INSTALL',
   installer_reconcile_only:true
  },
  CONTINUITY_INSTALLED_PENDING_INDEPENDENT_POSTINSTALL:{
   next_action:'VERIFY_INSTALLED_SOURCE_WITH_SEPARATE_PROVIDER',
   independent_postinstall_due:true
  },
  CONTINUITY_INDEPENDENT_REPAIR_VERIFIED_SAME_SHIFT_RECONCILED:{
   next_action:originalGate.next_action,same_original_work_due:true
  },
  CONTINUITY_INDEPENDENT_REPAIR_VERIFIED_NEXT_WORK_UNQUALIFIED:{
   next_action:'VERIFY_ORIGINAL_WORK_SCOPE_BEFORE_NEXT_EXECUTION'
  }
 };
 const stage=routes[continuity.status];
 if(!stage||continuity.next_authorized_action!==stage.next_action)
  return blocked('UNRECOGNIZED_OR_CONTRADICTORY_LEDGER_TRANSITION');
 if(stage.installer_dispatch_permitted&&
    continuity.install_eligible_from_continuity!==true||
   stage.installer_reconcile_only&&
    continuity.installer_reconcile_only_from_continuity!==true||
   !stage.installer_dispatch_permitted&&
    continuity.install_eligible_from_continuity===true||
   !stage.installer_reconcile_only&&
    continuity.installer_reconcile_only_from_continuity===true)
  return blocked('INSTALL_SCOPE_NOT_MATCHED_TO_DURABLE_AUTHORITY');
 if(stage.same_original_work_due&&
  (!signedShiftWORK.test(continuity.original_work_id||'')||
   continuity.original_work_id!==originalGate.original_work_id||
   !['VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI',
    'RUN_CASE_SPECIFIC_INDEPENDENT_MAINTENANCE_CI_RED',
    'REQUALIFY_CHANGED_MAINTENANCE_SOURCE_BEFORE_CI'].includes(
     originalGate.next_action)))
  return blocked('ORIGINAL_JOB_RESTART_SCOPE_NOT_VERIFIED');
 return Object.freeze({
  status:'SIGNED_MAINTENANCE_GOVERNED_TRIGGER_READY',
  trigger_source:'CANONICAL_CONTINUITY_SPINE',
  continuity_root_id:continuity.continuity_root_id,
  continuity_event_id:continuity.latest_event_id,
  shift_id:shiftId,owner_id:ownerId,
  next_action:stage.next_action,
  owner_action_required:stage.owner_action_required===true,
  installer_dispatch_permitted:stage.installer_dispatch_permitted===true,
  installer_reconcile_only:stage.installer_reconcile_only===true,
  independent_postinstall_due:stage.independent_postinstall_due===true,
  same_original_work_due:stage.same_original_work_due===true,
  original_work_id:stage.same_original_work_due?continuity.original_work_id:null,
  // Triggers may route an already authorized action, never grant authority.
  execution_authorized_by_trigger:false,
  original_job_completed:false,new_shift_started:false,
  production_changed:false
 });
}


// Existing governor: choose only an independently verified, current event.
// The service broker remains responsible for its own atomic warrant and proof.
export function routeVerifiedFinalLoopResumeTrigger({continuity:c,shiftId,claimedEventId=null,stagedActions=null}={}){
 let signalInput=null;
 const safe=(status,extra={})=>Object.freeze({status,...extra,
  ...(signalInput?{operational_trigger_signal:Universe.inspectOperationalTriggerReturn({
   input:signalInput,status,nextAction:extra.next_action})}:{}),
  execution_authorized_by_trigger:false,installation_authorized:false,
  original_job_completed:false,production_changed:false,new_shift_started:false});
 const reject=reason=>safe('FINAL_LOOP_GOVERNED_TRIGGER_BLOCKED',{
  reason,dispatch_permitted:false,resume_event:null});
 const g=c?.shared_continuity_guard,e=c?.event_resume_shadow;
 if(c?.status!=='FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING'||
    !signedShiftUUID.test(shiftId||'')||c.shift_id!==shiftId||
    !signedShiftUUID.test(c.owner_id||'')||
    c.read_only!==true||c.transition_committed!==false||
    c.executor_invoked!==false||c.owner_approval_granted!==false||
    c.installation_authorized!==false||c.production_changed!==false||
    c.original_job_completed!==false||c.execution_authorized===true||
    g?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
    g.shift_id!==shiftId||g.owner_id!==c.owner_id||g.read_only!==true||
    g.execution_authorized!==false||g.original_job_completed!==false||
    !signedShiftUUID.test(g.continuity_root_id||'')||
    !signedShiftSHA.test(g.continuity_head_sha256||'')||
    g.continuity_head_sha256!==c.continuity_head_sha256||
    !Number.isSafeInteger(g.revision)||g.revision<1||g.revision!==c.revision||
    !Array.isArray(g.handoffs)||!Array.isArray(c.governed_qualification_handoffs))
  return reject('FRESH_CANONICAL_CONTINUITY_REQUIRED');
 if(e?.status!=='FINAL_LOOP_VERIFIED_EVENT_SHADOW_CONSUMED_NO_DISPATCH'||
    e.event_dispatch_enabled!==false||e.execution_authorized!==false||
    !Array.isArray(e.ready_event_refs)||
    e.shadow_ready_event_count!==e.ready_event_refs.length)
  return reject('INDEPENDENT_EVENT_READBACK_REQUIRED');
 if(e.ready_event_refs.length===0)return reject('NO_CURRENT_VERIFIED_EVENT');
 // A canonical RESUME delivery already owns one exact event. Unrelated
 // qualified events remain queued rather than creating an ambiguous shift.
 if(claimedEventId!==null&&!signedShiftUUID.test(claimedEventId||''))
  return reject('CLAIMED_EVENT_ID_INVALID');
 const selected=claimedEventId===null?e.ready_event_refs:
  e.ready_event_refs.filter(item=>item?.event_id===claimedEventId);
 if(selected.length!==1)return reject(claimedEventId===null?'AMBIGUOUS_EVENT_SCOPE':'CLAIMED_EVENT_NOT_CURRENT_OR_AMBIGUOUS');
 const r=selected[0];
 if(!r||!signedShiftUUID.test(r.event_id||'')||
    !signedShiftWORK.test(r.original_work_id||'')||
    !/^https:\/\/github\.com\/maloney2323\/Reality\/pull\/[1-9]\d*$/.test(r.source_ref||'')||
    !signedShiftSHA.test(r.event_causality_sha256||'')||
    !signedShiftSHA.test(r.source_receipt_sha256||'')||
    r.continuity_revision!==g.revision||
    r.continuity_head_sha256!==g.continuity_head_sha256||
    r.would_resume_suspended_obligation!==true||
    r.executor_invoked!==false||r.execution_authorized!==false)
  return reject('EVENT_IDENTITY_OR_REVISION_UNVERIFIED');
 const matches=g.handoffs.filter(h=>h?.source_ref===r.source_ref&&
  h.original_work_id===r.original_work_id);
 if(matches.length!==1||matches[0].continuity_identity_verified!==true||
    matches[0].qualifier_digest_verified!==true||
    matches[0].execution_authorized!==false||
    matches[0].original_job_completed!==false)
  return reject('ORIGINAL_HANDOFF_UNVERIFIED');
 const h=matches[0],base={owner_id:c.owner_id,shift_id:shiftId,
  original_work_id:r.original_work_id,source_ref:r.source_ref,
  continuity_root_id:g.continuity_root_id,continuity_revision:g.revision,
  continuity_head_sha256:g.continuity_head_sha256,event_id:r.event_id};
 signalInput=Universe.inspectOperationalTriggerInput({scope:base,guard:g,evidenceDigest:r.source_receipt_sha256});
 // A suspension receipt is routed only through the signed claim's exact
 // investigation-only branch. Never reinterpret it as a review/CI event.
 if(r.event_kind==='VERIFIED_REVIEW_TECHNICAL_EVIDENCE')
  return reject('VERIFIED_REVIEW_REQUIRES_EXACT_TERMINAL_TECHNICAL_LANE');
 if(r.event_kind==='VERIFIED_INVESTIGATION_REVIEW')
  return reject('VERIFIED_INVESTIGATION_REQUIRES_EXACT_INDEPENDENT_REVIEW_LANE');
 if(r.event_kind==='VERIFIED_SUSPENSION_INVESTIGATION')
  return reject('VERIFIED_SUSPENSION_REQUIRES_EXACT_INVESTIGATION_LANE');
 if(r.event_kind==='INDEPENDENT_FROZEN_CI_RECEIPT'){
  if(h.independent_internal_ci_verified!==true)return reject('CI_PROOF_NOT_RECONCILED');
  return safe('FINAL_LOOP_GOVERNED_TRIGGER_RECONCILIATION_DUE',{
   ...base,dispatch_permitted:false,resume_event:null,
   next_action:'RECONCILE_SIGNED_RED_RECEIPT_WITH_DURABLE_RECOVERY_CONTRACT'});
 }
 const qualified=c.governed_qualification_handoffs.filter(q=>
  q?.source_ref===r.source_ref&&q.original_work_id===r.original_work_id);
 const lineageAction='VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI';
 const reviewAction='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM';
 const terminalAction='QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY';
 const action='VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC';
 if(r.next_qualified_action===action&&h.prepared_frozen_ci_admission!=null){
  const hold=projectExactPreparedCaseCiAdmissionHold(h.prepared_frozen_ci_admission,{
   ...base,source_proof_sha256:h.source_proof_sha256});
  if(!hold)return reject('EXACT_PREPARED_CI_ADMISSION_SCOPE_UNVERIFIED');
  if(hold.verified_assertion_return)return safe('FINAL_LOOP_GOVERNED_TRIGGER_EXACT_PRIVATE_CI_QUALIFICATION_DUE',{
   ...base,next_action:hold.verified_assertion_return.next_qualified_action,prepared_frozen_ci_admission:hold,
   evidence_readback_permitted:true,dispatch_permitted:false,resume_event:null,new_attempt_authorized:false});
  return safe('FINAL_LOOP_GOVERNED_TRIGGER_EXACT_PREPARED_CI_ADMISSION_REQUIRED',{
   ...base,next_action:EXACT_PREPARED_CI_ADMISSION_ACTION,prepared_frozen_ci_admission:hold,
   dispatch_permitted:false,resume_event:null,new_attempt_authorized:false});
 }
 // Existing installed capability types, not an execution sequence. The
 // exact current qualifier and event select the type; each adapter below
 // independently enforces its own effect/authority contract.
 const selectedCapability=Universe.resolveQualifiedCapabilityKey({event:r,handoff:h,
  qualifications:qualified,registeredActionKeys:[reviewAction,terminalAction,action,lineageAction]});
 if(r.next_qualified_action===lineageAction){
  if(claimedEventId===null||selectedCapability!==lineageAction||h.next_qualified_action!==lineageAction||
     !Array.isArray(h.unresolved_proof_gates)||!h.unresolved_proof_gates.includes('SOURCE_LINEAGE_UNVERIFIED'))
   return reject('EXACT_ORIGINAL_LINEAGE_EVENT_QUALIFICATION_REQUIRED');
  return safe('FINAL_LOOP_GOVERNED_ORIGINAL_LINEAGE_EVIDENCE_DUE',{...base,next_action:lineageAction,
   qualifier_receipt_sha256:r.source_receipt_sha256,dispatch_permitted:false,resume_event:null,
   existing_lineage_evidence_only:true,new_attempt_authorized:false});
 }
 // An exact review route is independently accepted, READ-ONLY review scope.
 // Its trigger is not the maintenance verifier and cannot renew repair budget.
 if(r.event_kind==='QUALIFIER_PROOF_CHANGED'&&r.next_qualified_action===reviewAction){
  if(claimedEventId===null||selectedCapability!==reviewAction||h.next_qualified_action!==reviewAction||
     !Array.isArray(h.unresolved_proof_gates)||
     h.unresolved_proof_gates.includes('OWNER_GOAL_ACCEPTANCE_EVENT_MISSING')||
     h.unresolved_proof_gates.includes('EXACT_ACCEPTANCE_APPROVAL_MISSING'))
   return reject('EXACT_REVIEW_EVENT_QUALIFICATION_REQUIRED');
  if(stagedActions?.status!=='FINAL_LOOP_STAGED_PLANS_VERIFIED_AND_NEXT_HANDLERS_CLASSIFIED'||
     stagedActions.read_only!==true||stagedActions.action_dispatched!==false||
     stagedActions.model_execution_authorized!==false||stagedActions.original_job_completed!==false||
     !Array.isArray(stagedActions.routes))
   return reject('CURRENT_CATEGORIZED_REVIEW_SCOPE_REQUIRED');
  const routes=stagedActions.routes.filter(x=>x?.source_ref===r.source_ref&&
   x.parent_original_work_id===r.original_work_id);
  if(routes.length!==1)return reject('EXACT_CATEGORIZED_REVIEW_ROUTE_REQUIRED');
  const route=routes[0],scope=route.canonical_execution_handoff;
  if(route.operation_category!=='EXECUTION'||route.authority_scope!=='EXACT_ACCEPTED_READ_ONLY_REVIEW'||
     route.next_governed_action!==reviewAction||route.next_registered_handler!==reviewAction||
     route.existing_owner_goal_acceptance_verified!==true||route.owner_action_required!==false||
     route.child_execution_authorized!==false||route.handler_dispatched!==false||
     route.original_job_completed!==false||route.parent_source_phase!=='BLOCKED'||
     scope?.status!=='CANONICAL_APPROVED_REVIEW_SCOPE_BOUND_CLAIM_REQUIRED'||
     scope.schema!=='reality-canonical-approved-review-scope-v1'||
     scope.owner_id!==c.owner_id||scope.shift_id!==shiftId||
     scope.parent_original_work_id!==r.original_work_id||scope.source_ref!==r.source_ref||
     !signedShiftUUID.test(scope.plan_id||'')||scope.plan_id!==route.plan_id||
     !signedShiftUUID.test(scope.packet_id||'')||
     !signedShiftSHA.test(scope.owner_approval_receipt_sha256||'')||
     !signedShiftSHA.test(scope.plan_fingerprint||'')||
     !/^[a-f0-9]{40}$/.test(scope.source_head_sha||'')||scope.source_head_sha!==route.source_head_sha||
     !signedShiftSHA.test(scope.source_manifest_sha256||'')||
     scope.source_manifest_sha256!==route.source_manifest_sha256||
     !signedShiftSHA.test(scope.acceptance_contract_sha256||'')||
     scope.acceptance_contract_sha256!==route.acceptance_contract_sha256||
     scope.continuity_root_id!==g.continuity_root_id||
     scope.continuity_head_sha256!==g.continuity_head_sha256||scope.revision!==g.revision||
     scope.effect_type!=='READ_ONLY_INTERNAL_PR_REVIEW'||scope.canonical_claim_required!==true||
     scope.next_governed_action!=='CLAIM_EXACT_CANONICAL_CHILD_REVIEW_THROUGH_EXISTING_SIGNED_WORKER'||
     scope.read_only!==true||scope.execution_authorized!==false||
     scope.original_job_completed!==false||scope.production_changed!==false)
   return reject('CATEGORIZED_REVIEW_AUTHORITY_OR_CONTINUITY_DRIFT');
  return safe('FINAL_LOOP_GOVERNED_TRIGGER_EXACT_REVIEW_CLAIM_ROUTE_READY',{
   ...base,operation_category:'EXECUTION',authority_scope:'EXACT_ACCEPTED_READ_ONLY_REVIEW',
   next_action:reviewAction,qualifier_receipt_sha256:r.source_receipt_sha256,
   // This is permission to route to the existing canonical claim boundary,
   // not a claim, live execution grant, or the maintenance CI resume event.
   dispatch_permitted:false,resume_event:null,review_claim_route_ready:true,
   canonical_claim_handoff:scope,canonical_claim_required:true,
   previous_attempt_budget_preserved:true,new_attempt_authorized:false,
   repeat_prior_ci_dispatch_permitted:false});
 }
 // The exhausted builder may qualify DISTINCT evidence, not replay CI or
 // lease another build. The existing verifier is the only permitted reader.
 if(r.event_kind==='QUALIFIER_PROOF_CHANGED'&&r.next_qualified_action===terminalAction){
  if(selectedCapability!==terminalAction||h.next_qualified_action!==terminalAction||
     !Array.isArray(h.unresolved_proof_gates)||
     !h.unresolved_proof_gates.includes('TERMINAL_BUILDER_DISTINCT_EVIDENCE_AND_BUDGET_REQUIRED')||
     !h.unresolved_proof_gates.includes('CASE_SPECIFIC_FROZEN_RED_NOT_VERIFIED')||
     h.independent_internal_ci_verified!==false)
   return reject('TERMINAL_RECOVERY_CURRENT_EVIDENCE_UNVERIFIED');
  return safe('FINAL_LOOP_GOVERNED_TRIGGER_TERMINAL_EVIDENCE_REQUALIFICATION_DUE',{
   ...base,operation_category:'RECOVERY',authority_scope:'DISTINCT_EVIDENCE_ONLY',
   dispatch_permitted:false,resume_event:null,
   evidence_readback_permitted:true,next_action:terminalAction,
   qualifier_receipt_sha256:r.source_receipt_sha256,
   previous_attempt_budget_preserved:true,new_attempt_authorized:false,
   repeat_prior_ci_dispatch_permitted:false});
 }
 if(selectedCapability!==action||
    !Array.isArray(h.unresolved_proof_gates)||
    !h.unresolved_proof_gates.includes('CASE_SPECIFIC_FROZEN_RED_NOT_VERIFIED')||
    h.unresolved_proof_gates.includes('TERMINAL_BUILDER_DISTINCT_EVIDENCE_AND_BUDGET_REQUIRED')||
    h.independent_internal_ci_verified!==false)
  return reject('CURRENT_QUALIFIED_ACTION_OR_PROOF_MISMATCH');
 // The shared reader distinguishes an unresolved effect from permission
 // to start the next one. Apply this only on the dispatch path: exact
 // evidence readback and reconciliation above must remain reachable.
 const position=h.operational_position;
 if(position!=null){
  if(position.original_work_id!==r.original_work_id||position.source_ref!==r.source_ref||
     position.qualifier_receipt_sha256!==h.qualifier_receipt_sha256||position.read_only!==true||
     position.execution_authorized!==false||position.replay_authorized!==false||
     position.new_attempt_authorized!==false||
     typeof position.reconcile_before_new_attempt!=='boolean'||
     typeof position.original_obligation_open!=='boolean')
   return reject('VERIFIED_OPERATIONAL_POSITION_SCOPE_MISMATCH');
  if(position.reconcile_before_new_attempt)
   return safe('FINAL_LOOP_GOVERNED_TRIGGER_BLOCKED',{
    ...base,reason:'VERIFIED_OPERATIONAL_POSITION_REQUIRES_RECONCILIATION',
    operational_position:position.position,
    dispatch_permitted:false,resume_event:null,new_attempt_authorized:false});
  if(!position.original_obligation_open||position.next_qualified_action!==r.next_qualified_action)
   return reject('VERIFIED_OPERATIONAL_POSITION_ACTION_NOT_CURRENT');
 }
 return safe('FINAL_LOOP_GOVERNED_TRIGGER_EXISTING_CASE_VERIFIER_READY',{
  ...base,dispatch_permitted:true,next_action:action,
  resume_event:Object.freeze({event_id:r.event_id,source_ref:r.source_ref,original_work_id:r.original_work_id})});
}


// A transport receipt is not a worker, authority or outcome receipt.
export function finalLoopEventTriggerEnabled(db,env=process.env){
 const canonical=env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='CANONICAL_BENCHMARK_PREVIEW';
 const runtimeBound=canonical?
  (env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_DB_ISOLATED!=='true'&&
   env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_STAGING_ENABLED==='true'&&
   env.REALITY_FINAL_LOOP_CHILD_EXECUTION_ENABLED!=='true'&&env.REALITY_FINAL_LOOP_PARENT_DELIVERY_ENABLED!=='true'&&
   signedShiftUUID.test(env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID||'')&&signedShiftUUID.test(env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID||'')&&
   db?.project===env.REALITY_RELEASE_CONTROL_DB_PROJECT_REF&&db?.project===env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF&&
   db?.project!==env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF):
  (env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_DB_ISOLATED==='true'&&db?.project===env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF&&db?.project!==env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF);
 return runtimeBound&& env.VERCEL_ENV==='preview'&&
  env.REALITY_FINAL_LOOP_EVENT_TRIGGER_ENABLED==='true'&&
  env.REALITY_FINAL_LOOP_ENGINE_SHADOW_ENABLED==='true'&&
  env.REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED==='true'&&
  env.REALITY_FINAL_LOOP_EVENT_RESUME_SHADOW_ENABLED==='true'&&
  env.REALITY_FINAL_LOOP_PREVIEW_SOURCE_PLAN_WAKE_ONLY!=='true'&&
  db?.strictSecrets===true&&typeof db.project==='string'&&
  db.project===env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF&&
  typeof env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF==='string'&&
  env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF.length>0&&
  db.url==='https://'+db.project+'.supabase.co';
}
export function parseFinalLoopGovernedWake(headers={}){
 const owner_id=headers['x-reality-governed-owner-id'];
 const shift_id=headers['x-reality-governed-shift-id'];
 const plan_fingerprint=headers['x-reality-governed-plan-fingerprint'];
 if([owner_id,shift_id,plan_fingerprint].every(v=>v===undefined))return null;
 if(typeof owner_id!=='string'||typeof shift_id!=='string'||
    typeof plan_fingerprint!=='string'||!signedShiftUUID.test(owner_id)||
    !signedShiftUUID.test(shift_id)||!signedShiftSHA.test(plan_fingerprint))
  fail('WAKE_SCOPE_INVALID');
 const event_id=headers['x-reality-governed-event-id'],nonce=headers['x-reality-governed-wake-nonce'],
  kind=headers['x-reality-governed-wake-kind'],release_sha=headers['x-reality-governed-release-sha'];
 if([event_id,nonce,kind,release_sha].every(v=>v===undefined))return Object.freeze({owner_id,shift_id,plan_fingerprint});
 if(typeof event_id!=='string'||!signedShiftUUID.test(event_id)||typeof nonce!=='string'||!signedShiftUUID.test(nonce)||
  !['START','RESUME','SOURCE_ADMISSION','DIAGNOSTIC'].includes(kind)||typeof release_sha!=='string'||!/^[a-f0-9]{40}$/.test(release_sha))fail('WAKE_EVENT_INVALID');
 return Object.freeze({owner_id,shift_id,plan_fingerprint,event_id,nonce,kind,release_sha});
}
// The notifier carries only an event identity. Current authority and the
// independent review are checked again in the atomic Ledger claim.
export function routeIsolateDiagnosticTestWake({db,scope,env,headers,graph}){
 if(!finalLoopEventTriggerEnabled(db,env)||db.project!=='txqgqqievsttobujcsli'||
  env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='ISOLATED_PREVIEW'||
  env.REALITY_ISOLATED_DIAGNOSTIC_TEST_DELIVERY_ENABLED!=='true'||
  env.REALITY_ISOLATED_CHECKPOINT_SIGNED_WORKER_ENABLED!=='true'||
  env.REALITY_SIGNED_WORKER_RELEASE_ATTESTATION_ENABLED!=='true'||
  env.REALITY_SIGNED_CAPABILITY_DELIVERY_ENABLED!=='true'||
  env.REALITY_FINAL_LOOP_CHILD_EXECUTION_ENABLED==='true'||env.REALITY_FINAL_LOOP_PARENT_DELIVERY_ENABLED==='true'||
  headers['x-reality-isolate-delivery-stage']!=='DIAGNOSTIC_TEST_PREPARATION'||
  headers['x-reality-governed-source-check']!=='0'||scope?.kind!=='DIAGNOSTIC'||
  scope.event_id===scope.shift_id||scope.release_sha!==env.VERCEL_GIT_COMMIT_SHA||
  scope.owner_id!==env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID||!signedShiftUUID.test(scope.shift_id||'')||
  env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!=='REQUALIFY_EXISTING_CONTINUITY_SOURCE'||
  !/^dpl_[A-Za-z0-9_-]{8,75}$/.test(env.VERCEL_DEPLOYMENT_ID||'')||
  (env.REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID&&env.VERCEL_DEPLOYMENT_ID!==env.REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID)||
  env.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA!==scope.release_sha||
  env.REALITY_ISOLATED_CHECKPOINT_WORKER_ALIAS!==env.REALITY_SIGNED_WORKER_STABLE_ALIAS||
  db.secretKey!==env.REALITY_UNIVERSE_PERSISTENCE_KEY||
  String(env.REALITY_STANDALONE_OPENAI_API_KEY||env.OPENAI_API_KEY||'').length<20)return null;
 // Start Job creates the execution shift. Bind it by exact live Ledger graph
 // and the subsequent atomic receipt claim, not an earlier deployment setting.
 // The native claim always compares the actual deployment ID to the
 // independently bound release, including when no duplicate env pin is set.
 if(graph===undefined)return 'READ_GRAPH';
 return verifyFinalLoopGovernedWakeScope(scope,graph)?'CLAIM_EXACT_DIAGNOSTIC_TEST':null;
}
export function verifyCanonicalGovernedWakeDelivery(scope,env=process.env){
 return env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='CANONICAL_BENCHMARK_PREVIEW'&&!!scope&&
  scope.owner_id===env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID&&scope.shift_id===env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID&&
  scope.release_sha===env.VERCEL_GIT_COMMIT_SHA&&/^[a-f0-9]{40}$/.test(scope.release_sha||'')&&
  signedShiftUUID.test(scope.event_id||'')&&signedShiftUUID.test(scope.nonce||'')&&
  (scope.kind==='DIAGNOSTIC'?
   env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='REQUALIFY_EXISTING_CONTINUITY_SOURCE'&&scope.event_id!==scope.shift_id:
   scope.kind==='SOURCE_ADMISSION'?
   env.REALITY_FINAL_LOOP_PARENT_ADMISSION_ENABLED==='true'&&env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL'&&scope.event_id!==scope.shift_id:
   ['PREPARE_EXACT_SAME_ORIGINAL_RECOVERY','INSTALL_EXACT_OWNER_APPROVED_ORIGINAL','INDEPENDENTLY_REVIEW_EXACT_PREPARED_CI_ASSERTION_NO_REPLAY',
    'VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL','STAGE_EXACT_SIGNED_CHILD_SOURCE',
    'GENERATE_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE','VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI','VERIFY_EXACT_SIGNED_CHAT_FULL_GOAL','RECORD_EXACT_SIGNED_CHAT_GOAL_GAP','INDEPENDENTLY_REVIEW_EXACT_SIGNED_CHAT_RECOVERY_TARGET','GENERATE_EXACT_SIGNED_CHAT_RECOVERY_DRAFT','PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW','STAGE_EXACT_SIGNED_CHAT_RECOVERY_QUARANTINE','RECONCILE_EXACT_EXPIRED_SAVED_CHAT_WORK_NO_REPLAY','GENERATE_EXACT_SIGNED_SAVED_CHAT_DEVELOPMENT_DRAFT','PUBLISH_EXACT_SIGNED_SAVED_CHAT_DEVELOPMENT_CANDIDATE','VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI'].includes(env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY)?
   scope.kind==='RESUME'&&scope.event_id!==scope.shift_id:
   env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!=='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL'&&(scope.kind==='RESUME'||(scope.kind==='START'&&scope.event_id===scope.shift_id)));
}
export function verifyFinalLoopGovernedWakeScope(scope,graph){
 return !!scope&&graph?.status==='OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED'&&
  graph.owner_id===scope.owner_id&&graph.shift_id===scope.shift_id&&
  graph.plan_fingerprint===scope.plan_fingerprint&&graph.completion_bound===true&&
  graph.execution_scope_from_owner_warrant_only===true&&
  graph.new_job_created===false&&graph.installation_authorized===false&&
  graph.production_changed===false;
}
export async function readFinalLoopGovernedShiftStart({db,ownerId,shift,env=process.env,
 invoke=shiftRpc}={}){
 const safe=(status,extra={})=>Object.freeze({status,...extra,
  execution_authorized_by_trigger:false,installation_authorized:false,
  original_job_completed:false,production_changed:false});
 if(!finalLoopEventTriggerEnabled(db,env))
  return safe('GOVERNED_START_TRANSPORT_NOT_ENABLED');
 if(!signedShiftUUID.test(ownerId||'')||!signedShiftUUID.test(shift?.shift_id||'')||
    !signedShiftSHA.test(shift.plan_fingerprint||'')||shift.planned_end_at!=='infinity')
  return safe('GOVERNED_START_SCOPE_UNVERIFIED');
 try{
  const r=await invoke(db,'reality_read_final_loop_governed_start_v1',{
   p_owner_id:ownerId,p_shift_id:shift.shift_id,p_plan_fingerprint:shift.plan_fingerprint});
  if(r?.owner_id!==ownerId||r.shift_id!==shift.shift_id||
     r.plan_fingerprint!==shift.plan_fingerprint||r.read_only!==true||
     r.execution_authorized!==false||r.installation_authorized!==false||
     r.original_job_completed!==false||r.production_changed!==false||
     !['GOVERNED_START_NOT_QUEUED','GOVERNED_START_WAKE_QUEUED',
        'GOVERNED_START_WORKER_OBSERVED','GOVERNED_START_SCHEDULED'].includes(r.status))
   return safe('GOVERNED_START_READBACK_UNVERIFIED');
  if(r.status==='GOVERNED_START_WAKE_QUEUED'||r.status==='GOVERNED_START_WORKER_OBSERVED'){
   if(!Number.isSafeInteger(r.network_request_id)||r.network_request_id<1||
      !Number.isFinite(Date.parse(r.queued_at||'')))
    return safe('GOVERNED_START_READBACK_UNVERIFIED');
  }
  if(r.status==='GOVERNED_START_WORKER_OBSERVED'&&
     (!Number.isFinite(Date.parse(r.last_worker_seen_at||''))||
      Date.parse(r.last_worker_seen_at)<Date.parse(r.queued_at)))
   return safe('GOVERNED_START_READBACK_UNVERIFIED');
  return safe(r.status,{shift_id:r.shift_id,
   wake_queued:['GOVERNED_START_WAKE_QUEUED','GOVERNED_START_WORKER_OBSERVED'].includes(r.status),
   worker_observed:r.status==='GOVERNED_START_WORKER_OBSERVED',
   queued_at:r.queued_at||null,last_worker_seen_at:r.last_worker_seen_at||null});
 }catch{return safe('GOVERNED_START_READBACK_UNAVAILABLE');}
}

// The server clock, not a phone's clock, defines an immediate start.
// Legacy callers keep their supplied timestamp; scheduling remains explicit.
export function resolveFinalLoopShiftStart(mode,plannedStart,nowMs=Date.now()){
 if(![undefined,'START_NOW','SCHEDULE'].includes(mode)||
    typeof plannedStart!=='string'||!Number.isFinite(nowMs))
  fail('START_MODE_INVALID');
 const chosen=new Date(mode==='START_NOW'?nowMs:plannedStart);
 if(!Number.isFinite(chosen.valueOf())||
    chosen.valueOf()<nowMs-120000||chosen.valueOf()>nowMs+7*86400000||
    (mode==='SCHEDULE'&&chosen.valueOf()<=nowMs))
  fail('START_TIME_INVALID');
 return chosen;
}


// Pre-admission differs from same-original RESUME. The exact source plan is
// the causal identity until the existing admission transaction creates an
// original. This is a proposal for the existing broker, not a wake claim.
export function routeQualifiedSourceAdmissionTrigger({graph,staged,guard,sourceAdmissionClaim=null}={}){
 const key='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL';
 const safe=(status,fields={})=>Object.freeze({status,...fields,read_only:true,
  original_work_id:null,execution_authorized_by_trigger:false,
  dispatch_permitted:false,owner_approval_granted:false,original_job_completed:false,production_changed:false});
 if(graph?.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||!signedShiftUUID.test(graph.owner_id||'')||
  !signedShiftUUID.test(graph.shift_id||'')||!signedShiftSHA.test(graph.plan_fingerprint||'')||
  graph.installation_authorized!==false||graph.production_changed!==false||!Array.isArray(graph.jobs)||
  staged?.status!=='FINAL_LOOP_PROPOSED_SOURCE_PLANS_NOT_EXECUTABLE'||staged.owner_id!==graph.owner_id||
  staged.shift_id!==graph.shift_id||staged.plan_fingerprint!==graph.plan_fingerprint||
  staged.read_only!==true||staged.execution_authorized!==false||staged.original_job_completed!==false||
  !Array.isArray(staged.plans)||staged.plans.length>10||
  guard?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
  guard.owner_id!==graph.owner_id||guard.shift_id!==graph.shift_id||guard.read_only!==true||
  guard.execution_authorized!==false||guard.transition_committed!==false||guard.original_job_completed!==false||
  !signedShiftUUID.test(guard.continuity_root_id||'')||!signedShiftSHA.test(guard.continuity_head_sha256||'')||
  !signedShiftSHA.test(guard.observation_sha256||'')||!Number.isSafeInteger(guard.revision)||guard.revision<1||
  !Array.isArray(guard.handoffs)||guard.handoffs.length!==graph.jobs.length)
  return safe('FINAL_LOOP_ADMISSION_TRIGGER_SCOPE_UNVERIFIED');
 if(new Set(staged.plans.map(p=>p?.plan_id)).size!==staged.plans.length||
  new Set(staged.plans.map(p=>p?.source_ref)).size!==staged.plans.length)
  return safe('FINAL_LOOP_ADMISSION_TRIGGER_AMBIGUOUS_SOURCE_PLAN');
 const claim=sourceAdmissionClaim;
 if(claim!==null&&(claim?.status!=='EXACT_SOURCE_ADMISSION_EVENT_CLAIMED'||
  claim.capability_key!==key||claim.original_work_id!==null||
  !signedShiftUUID.test(claim.event_id||'')||claim.source_plan_id!==claim.event_id||
  claim.owner_id!==graph.owner_id||claim.shift_id!==graph.shift_id||claim.plan_fingerprint!==graph.plan_fingerprint||
  claim.continuity_root_id!==guard.continuity_root_id||claim.continuity_head_sha256!==guard.continuity_head_sha256||
  claim.continuity_revision!==guard.revision||claim.execution_authorized!==false||
  claim.original_job_completed!==false||claim.production_changed!==false))
  return safe('FINAL_LOOP_ADMISSION_TRIGGER_EXACT_CLAIM_MISMATCH');
 const candidates=[];
 for(const p of staged.plans){
  // The canonical claim already names the event. Unrelated plans cannot
  // substitute for it, and they do not need to qualify on this wake.
  if(claim!==null&&p.plan_id!==claim.event_id)continue;
  if(p.parent_original_work_id!==null||p.parent_source_phase!=='NOT_ADMITTED')continue;
  const jobs=graph.jobs.filter(j=>j.source_ref===p.source_ref&&j.original_work_id===null&&
   j.phase==='NOT_ADMITTED'&&j.original_kind==='REAL_PR_REVIEW_ORIGINAL'&&
   j.independent_source_proof_verified===true&&signedShiftSHA.test(j.source_proof_sha256||''));
  const hs=guard.handoffs.filter(h=>h.source_ref===p.source_ref&&h.original_work_id===null&&
   h.status==='SOURCE_NOT_ADMITTED'&&h.continuity_identity_verified===true&&
   h.execution_authorized===false&&h.original_job_completed===false);
  if(jobs.length!==1||hs.length!==1||!signedShiftUUID.test(p.plan_id||'')||
   !/^https:\/\/github\.com\/maloney2323\/Reality\/pull\/[1-9]\d*$/.test(p.source_ref||'')||
   !SHA.test(p.source_head_sha||'')||!signedShiftSHA.test(p.source_manifest_sha256||'')||
   !signedShiftSHA.test(p.source_plan_digest_sha256||'')||
   p.state!=='PROPOSED_SOURCE_PLAN_AWAITING_INDEPENDENT_ADMISSION'||
   p.independent_source_review_verified!==false||p.owner_acceptance_verified!==false||
   p.child_originals_admitted!==0||!Number.isSafeInteger(p.file_count)||p.file_count<9||p.file_count>500||
   !Number.isSafeInteger(p.proposed_scope_count)||p.proposed_scope_count!==Math.ceil(p.file_count/8))
   return safe('FINAL_LOOP_ADMISSION_TRIGGER_SOURCE_OR_CONTINUITY_DRIFT');
  candidates.push(Object.freeze({source_plan_id:p.plan_id,source_ref:p.source_ref,
   source_proof_sha256:jobs[0].source_proof_sha256,source_head_sha:p.source_head_sha,
   source_manifest_sha256:p.source_manifest_sha256,source_plan_digest_sha256:p.source_plan_digest_sha256,
   original_work_id:null}));
 }
 if(candidates.length!==1)return safe(candidates.length?'FINAL_LOOP_ADMISSION_TRIGGER_EXACT_SOURCE_SELECTION_REQUIRED':
  'FINAL_LOOP_ADMISSION_TRIGGER_NO_ELIGIBLE_UNADMITTED_SOURCE',{candidate_count:candidates.length});
 if(claim!==null&&['source_ref','source_proof_sha256','source_head_sha',
  'source_manifest_sha256','source_plan_digest_sha256'].some(k=>claim[k]!==candidates[0][k]))
  return safe('FINAL_LOOP_ADMISSION_TRIGGER_EXACT_CLAIM_MISMATCH');
 const scope={...candidates[0],owner_id:graph.owner_id,shift_id:graph.shift_id,plan_fingerprint:graph.plan_fingerprint,
  continuity_root_id:guard.continuity_root_id,continuity_head_sha256:guard.continuity_head_sha256,
  continuity_revision:guard.revision,guard_observation_sha256:guard.observation_sha256};
 const status='FINAL_LOOP_GOVERNED_ADMISSION_SOURCE_BOUND_PROPOSAL';
 const nextAction='VERIFY_EXACT_SOURCE_BOUND_RELEASE_WARRANT_AND_EVENT_CLAIM';
 const input=Universe.inspectOperationalTriggerInput({scope,guard,evidenceDigest:scope.source_plan_digest_sha256});
 return safe(status,{
  ...scope,operational_trigger_signal:Universe.inspectOperationalTriggerReturn({input,status,nextAction}),
  required_registered_capability:key,next_action:nextAction,
  canonical_source_claim_required:true,candidate_count:1});
}

// A confirmed and durable failed read is eligible for diagnosis only.
// Keep the real signed-event/qualifier route as the sole authority boundary.
export function routeVerifiedOperationalReadbackIncident({db,env=process.env,scope,durableReceipt,graph}={}){
 const outcome=(status,extra={})=>Object.freeze({status,...extra,
  execution_authorized:false,repair_authorized:false,installation_authorized:false,
  new_shift_started:false,production_changed:false});
 if(!finalLoopEventTriggerEnabled(db,env)||scope?.scope_independently_verified!==true||scope.production!==false||
  db.project!==scope.project_ref||!verifyFinalLoopGovernedWakeScope({
   owner_id:scope.owner_id,shift_id:scope.shift_id,plan_fingerprint:scope.plan_fingerprint
  },graph)||!signedShiftSHA.test(scope.plan_fingerprint||'')||
  !WORK.test(scope.original_work_id||'')||!signedShiftSHA.test(scope.continuity_head_sha256||'')||
  !Number.isSafeInteger(scope.continuity_revision)||scope.continuity_revision<1||
  !Array.isArray(graph.jobs)||graph.jobs.filter(j=>j?.original_work_id===scope.original_work_id&&
   j.source_ref===scope.source_ref&&j.independent_source_proof_verified===true&&
   signedShiftSHA.test(j.source_proof_sha256||'')&&typeof j.phase==='string'&&
   !['SETTLED','SETTLED_ISOLATED','NOT_ADMITTED'].includes(j.phase)&&
   j.provider_final_receipt_ref===null&&j.original_job_completed_by_graph===false).length!==1||
  durableReceipt?.status!=='SIGNED_OPERATIONAL_READBACK_INCIDENT_READBACK'||
  durableReceipt.independent_verified!==true||durableReceipt.execution_authorized!==false||durableReceipt.production_changed!==false||
  durableReceipt.phase!=='DETECTED'||!signedShiftUUID.test(durableReceipt.event_id||'')||
  !signedShiftSHA.test(durableReceipt.idempotency_key||'')||
  !['owner_id','shift_id','original_work_id','source_ref','project_ref','continuity_head_sha256','continuity_revision']
   .every(k=>durableReceipt[k]===scope[k]))
  return outcome('EXACT_READBACK_INVESTIGATION_SCOPE_UNVERIFIED');
 return outcome('EXACT_SIGNED_READBACK_INVESTIGATION_ELIGIBLE_NOT_DISPATCHED',{
  event_id:durableReceipt.event_id,idempotency_key:durableReceipt.idempotency_key,diagnostic_only:true,
  next_governed_action:'QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY'});
}

// A trusted server read and its independent recheck are only observations.
// The Ledger selects and revalidates the unique existing obligation. No
// client-supplied original, generic wake, grant or fallback on a lost reply.
export async function returnConfirmedEvidenceRead({
 db,env=process.env,ownerId,shiftId,source,failure,confirm,call=shiftRpc,fetchImpl=fetch
}={}){
 const hold=(status,wake_queued=false)=>Object.freeze({status,wake_queued,execution_authorized:false,replay_authorized:false});
 if(!finalLoopEventTriggerEnabled(db,env)||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
    ownerId!==env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID||shiftId!==env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID||
    !['CHAT_OPERATIONAL_INCIDENTS','RELEASE_DIAGNOSTIC'].includes(source)||
    !['TIMEOUT','UNAVAILABLE','INVALID_RESPONSE'].includes(failure)||typeof confirm!=='function')
  return hold('READ_SCOPE_UNVERIFIED');
 let submitted=false;
 try{
  if(await confirm()!==failure)return hold('READ_FAILURE_NOT_CORROBORATED');
  const scope={p_owner_id:ownerId,p_shift_id:shiftId,p_source:source};
  const options={fetchImpl,timeoutMs:2200};
  const r=await call(db,'reality_record_confirmed_evidence_read_v1',{...scope,p_failure:failure},options);
  if(r?.status==='EXISTING_EVIDENCE_RECONCILE_ONLY')return hold(r.status);
  if(r?.status!=='CONFIRMED_EVIDENCE_READ_RECORDED'||r.owner_id!==ownerId||r.shift_id!==shiftId||
    r.source!==source||r.failure!==failure||!signedShiftUUID.test(r.incident_id||'')||
    !signedShiftSHA.test(r.evidence_sha256||'')||!signedShiftSHA.test(r.receipt_sha256||'')||
    r.cause_verified!==false||r.execution_authorized!==false||r.replay_authorized!==false||r.installation_authorized!==false)
   return hold('READ_LEDGER_RECEIPT_UNVERIFIED');
  submitted=true;
  const returned=await call(db,'reality_return_confirmed_evidence_read_v1',{...scope,
   p_incident_id:r.incident_id,p_receipt_sha256:r.receipt_sha256},options);
  if(returned?.status==='CONFIRMED_READ_RECONCILE_ONLY'&&returned.wake_queued===false&&returned.execution_authorized===false)
   return hold(returned.status);
  if(returned?.status!=='CONFIRMED_READ_DIAGNOSTIC_QUEUED'||returned.incident_id!==r.incident_id||
    returned.receipt_sha256!==r.receipt_sha256||!signedShiftUUID.test(returned.event_id||'')||
    returned.wake_queued!==true||returned.execution_authorized!==false||returned.replay_authorized!==false)
   return hold('READ_LEDGER_RECONCILIATION_REQUIRED',null);
  return Object.freeze({...hold(returned.status),wake_queued:true,event_id:returned.event_id,incident_id:r.incident_id});
 }catch{return hold('READ_RETURN_OUTCOME_UNKNOWN_NO_REPLAY',submitted?null:false)}
}

// Trusted transport -> durable evidence-only authorization -> Universe.
// The transport passes identifiers, not evidence, priorities or instructions.
// claimExact must claim the persisted event against the current owner grant
// and model budget in one transaction; receipt flags do not grant authority.
export async function readExactUniverseInquiryEvidence({
 request,readExact,readFreshEvidence,current,acquire=false
}){
 let snapshot=await readExact(request);
 if(snapshot?.status!=='UNIVERSE_FRESH_READ_REQUIRED')return snapshot;
 if(!acquire||!request.evidence_option_id||typeof readFreshEvidence!=='function'||
    !current(snapshot))return null;
 const proof=await readFreshEvidence(request);
 if(!signedShiftSHA.test(proof??''))return null;
 snapshot=await readExact(request);
 return snapshot?.selected_observation?.observation_receipt_sha256===proof?snapshot:null;
}

export async function stimulateStandaloneUniverse({
 delivery,claimExact,readExact,recordExact,claimReconsideration,recheckReconsideration,reviewDraft,admitReasoning,review,selectEvidence,readFreshEvidence,enablePreShiftWorkFormation=false,now=Date.now
}={}){
 let recordOnly=false;
 const hold=status=>Object.freeze({status,execution_authorized:false,...(recordOnly?{record_check_only:true}:{})});
 const keys=['event_id','owner_id','kind','source_ref','evidence_receipt_sha256'];
 const sourceRef=v=>typeof v==='string'&&v.length>0&&v.length<=1024;
 if(!delivery||Object.keys(delivery).length!==keys.length||
    !keys.every(k=>Object.hasOwn(delivery,k))||
    !signedShiftUUID.test(delivery.event_id||'')||!signedShiftUUID.test(delivery.owner_id||'')||
    !['EXTERNAL_BUSINESS_OBSERVATION','TEMPORAL_OBSERVATION','VERIFIED_VERDICT_CORRECTION'].includes(delivery.kind)||
    !sourceRef(delivery.source_ref)||!signedShiftSHA.test(delivery.evidence_receipt_sha256||'')||
    [claimExact,readExact,recordExact,now].some(fn=>typeof fn!=='function')||
    (claimReconsideration!==undefined&&typeof claimReconsideration!=='function')||
    (review!==undefined&&typeof review!=='function')||
    (selectEvidence!==undefined&&typeof selectEvidence!=='function')||
    (readFreshEvidence!==undefined&&typeof readFreshEvidence!=='function'))
  return hold('UNIVERSE_WAKE_SCOPE_UNVERIFIED');
 const scope=Object.freeze(Object.fromEntries(keys.map(k=>[k,delivery[k]])));
 const correction=scope.kind==='VERIFIED_VERDICT_CORRECTION';
 const matches=r=>keys.every(k=>r?.[k]===scope[k]);
 const confined=r=>r?.read_only===true&&r?.execution_authorized===false&&
  r?.installation_authorized===false&&r?.external_actions_authorized===false&&
  r?.production_changed===false;
 const [{createHash},{inspectSignalIntegrity,inspectInternalSignalTransfer},{projectOperationalInquiryHorizon,projectStandaloneInquiryHorizons,hasCurrentCausalDecisionBasis},
  {projectUniverseTimeObservation},{validateStandaloneUniverseDecision,validateRecordedUniverseDecision,validateAdvisoryChecks,inventoryRecordCheck,projectAuthorizedInventoryComparison,projectStandalonePriorAdvisory},{reviewExactEmployeeInquiry,selectStandaloneUniverseEvidence},
  {projectExternalOutcomeExperience}]=
  await Promise.all([import('node:crypto'),import('./reality-governed-fragmented-signal-cleaner-v0.1.js'),
   import('./reality-universe-cognition-v0.1.js'),import('./reality-ppf-deadline-delivery-adapter-v1.js'),
   import('./reality-dynamic-employee-inquiry-worker-v1.js'),import('./reality-model-gateway-v0.1.js'),
   import('./reality-learning-chain-v0.1.js')]);
 const digest=v=>'sha256:'+createHash('sha256').update(JSON.stringify(v)).digest('hex');
 const recorded=r=>{
  if(!matches(r)||!confined(r)||r.model_inquiry_authorized!==false||
     r.status!=='UNIVERSE_WAKE_DECISION_RECORDED'||!signedShiftUUID.test(r.claim_id||'')||
     !signedShiftSHA.test(r.basis_sha256||'')||!signedShiftSHA.test(r.decision_receipt_sha256||''))return false;
  const decision=validateRecordedUniverseDecision(r.decision,id=>/^evidence_[1-8]$/.test(id));
  return !!decision&&r.decision_sha256===digest(decision);
 };
 const lease=await claimExact(scope);
 if(recorded(lease))return Object.freeze({...hold(lease.status),decision_receipt_sha256:lease.decision_receipt_sha256,
  ...(lease.decision.record_check?{record_check_only:true}:{}),recovered:true});
 if(!matches(lease)||!confined(lease)||lease.status!=='UNIVERSE_EVIDENCE_WAKE_LEASED'||
    lease.scope!=='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'||lease.model_inquiry_authorized!==true||
    !signedShiftUUID.test(lease.claim_id||''))
  return hold('UNIVERSE_EVIDENCE_WAKE_NOT_ADMITTED');
 const request=Object.freeze({...scope,claim_id:lease.claim_id});
 const read=async(option=null,{acquire=false}={})=>{
  const exact=option?Object.freeze({...request,evidence_option_id:option.id,
   evidence_option_sha256:option.basis_sha256}):request;
  const snapshot=await readExactUniverseInquiryEvidence({request:exact,readExact,readFreshEvidence,acquire,
   current:r=>matches(r)&&confined(r)&&r.claim_id===lease.claim_id});
  if(snapshot?.observations?.[0]&&Object.hasOwn(snapshot.observations[0],'inventory_comparison'))
   recordOnly=true;
  if(!matches(snapshot)||!confined(snapshot)||snapshot.status!=='UNIVERSE_EVIDENCE_WAKE_CURRENT'||
     snapshot.model_inquiry_authorized!==true||snapshot.claim_id!==lease.claim_id||
     !Array.isArray(snapshot.observations)||!snapshot.observations.length||snapshot.observations.length>8)return null;
  const options=[];
  if(correction&&(lease.follow_up_model_reserved!==false||snapshot.observations.length!==1||
     (snapshot.authorized_read_options?.length??0)!==0||!snapshot.prior_findings||
     (snapshot.external_experiences?.length??0)!==0))return null;
  if(lease.follow_up_model_reserved===true){
   const candidates=snapshot.authorized_read_options??[];
   if(!Array.isArray(candidates)||candidates.length>4||
      (candidates.length&&snapshot.observations.length+(snapshot.external_experiences?.length??0)>=8))return null;
   for(const c of candidates){
    if(c?.id!=='read_'+(options.length+1)||c.owner_id!==scope.owner_id||c.read_only!==true||
       c.exact_read_authorized!==true||!sourceRef(c.source_ref)||!signedShiftSHA.test(c.basis_sha256||'')||
       typeof c.description!=='string'||!c.description.trim()||c.description.length>240||
       !Number.isInteger(c.max_cost_units)||c.max_cost_units<0||c.max_cost_units>1000)return null;
    options.push({id:c.id,source_ref:c.source_ref,basis_sha256:c.basis_sha256,
     description:c.description,max_cost_units:c.max_cost_units});
   }
  }
  // The binding must resolve only this Ledger-listed option, using a
  // scoped, durable evidence receipt. A repeat read revalidates that receipt;
  // it is not permission to spend on another read or acquire another grant.
  const followUp=snapshot.selected_observation;
  if(option){
   if(!options.some(c=>digest(c)===digest(option))||
      snapshot.selected_option_id!==option.id||snapshot.selected_option_sha256!==option.basis_sha256||
      followUp?.source_ref!==option.source_ref)return null;
  }else if(followUp!=null||snapshot.selected_option_id!=null)return null;
  const refs=new Set(),at=now(),rows=[];
  let anchorSignal=null,recordCheck=null;
  if(!Number.isFinite(at))return null;
  for(const [i,r] of [...snapshot.observations,...(option?[followUp]:[])].entries()){
   const known=typeof r?.known_at==='string'?Date.parse(r.known_at):NaN;
   if(r?.owner_id!==scope.owner_id||r.source_read_authorized!==true||!sourceRef(r.source_ref)||
      !signedShiftSHA.test(r.observation_receipt_sha256||'')||!signedShiftSHA.test(r.evidence_basis_sha256||'')||refs.has(r.observation_receipt_sha256)||
      !Number.isFinite(known)||known>at||
      (i===0&&(r.source_ref!==scope.source_ref||r.observation_receipt_sha256!==scope.evidence_receipt_sha256)))return null;
   // Only the trusted, scoped read adapter may provide this optional
   // envelope. Never parse permissions or constraints from observation text.
   let limits,comparisonEvidence;
   if(Object.hasOwn(r,'inventory_comparison')){
    if(scope.kind!=='EXTERNAL_BUSINESS_OBSERVATION')return null;
    const x=r.decision_limits;
    if(!x||typeof x.physical_hold!=='boolean'||typeof x.conflicted!=='boolean')return null;
    if(i===0){
     // An inventory-origin wake is still records-only. No new model call
     // or follow-up can be started on the strength of the count itself.
     if(snapshot.observations.length!==1||option||options.length||snapshot.prior_findings!=null||
        snapshot.forecast_offer!=null||snapshot.external_experiences?.length)return null;
     recordCheck=inventoryRecordCheck(r.inventory_comparison,r.known_at,x.valid_until,at,scope);
     if(!recordCheck)return null;
     limits={...recordCheck.record_check,physical_hold:x.physical_hold,conflicted:x.conflicted};
    }else{
     // A separately entitled inquiry can receive a structured pair only
     // from its own already-admitted snapshot or exact selected read.
     // Never convert provider prose into a count, permission or source read.
     if(recordOnly||x.physical_hold!==false||x.conflicted!==false)return null;
     comparisonEvidence=projectAuthorizedInventoryComparison(r.inventory_comparison,r.known_at,x.valid_until,at,{
      owner_id:scope.owner_id,source_ref:r.source_ref,evidence_receipt_sha256:r.observation_receipt_sha256
     });
     if(!comparisonEvidence)return null;
     limits={available:null,required:null,valid_until:comparisonEvidence.valid_until};
    }
   }else if(Object.hasOwn(r,'decision_limits')){
    const x=r.decision_limits;
    if(!x||Object.keys(x).sort().join(',')!=='available,conflicted,physical_hold,required,valid_until'||
       x.physical_hold!==false||x.conflicted!==false||
       typeof x.valid_until!=='string'||!/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$/.test(x.valid_until)||
       !(Date.parse(x.valid_until)>at)||new Date(x.valid_until).toISOString().replace('.000Z','Z')!==x.valid_until)return null;
    if(x.available!==null||x.required!==null){
     if(![x.available,x.required].every(n=>Number.isFinite(n)&&n>=0&&n<=Number.MAX_SAFE_INTEGER)||
        x.required>x.available)return null;
    }
    limits={available:x.available,required:x.required,valid_until:x.valid_until};
   }
   let observation;
   if(i===0&&scope.kind==='TEMPORAL_OBSERVATION'){
    if(r.temporal?.observation_receipt_sha256!==r.observation_receipt_sha256||
       r.temporal?.known_at!==r.known_at||r.temporal?.expectation_id!==scope.event_id||
       scope.source_ref!=='supabase:reality_chat_messages:'+r.temporal?.source_id)return null;
    const time=projectUniverseTimeObservation(r.temporal,at);
    if(time?.standing!=='DUE_OBSERVED_OUTCOME_UNKNOWN')return null;
    const expected=r.saved_expectation;
    if(expected!=null&&(expected.kind!=='OWNER_RECORDED_EXPECTATION'||
       Object.keys(expected).length!==4||typeof expected.truncated!=='boolean'||
       typeof expected.untrusted_text!=='string'||!expected.untrusted_text.trim()||
       Array.from(expected.untrusted_text).length>1200||
       typeof expected.known_at!=='string'||!Number.isFinite(Date.parse(expected.known_at))||
       Date.parse(expected.known_at)>known))return null;
    observation=JSON.stringify({...time,...(expected?{saved_expectation:expected}:{})});
   }else if(i===0&&correction){
    const v=r.verdict_correction;
    if(v?.kind!=='INDEPENDENT_VERDICT_CORRECTION'||v.correction_receipt_sha256!==scope.evidence_receipt_sha256||
      !signedShiftSHA.test(v.superseded_receipt_sha256||'')||v.superseded_receipt_sha256===scope.evidence_receipt_sha256||
      !signedShiftSHA.test(v.affected_decision_receipt_sha256||'')||
      !['CONFIRMED','DISPROVEN'].includes(v.disposition)||v.known_at!==r.known_at||
      !Number.isFinite(Date.parse(v.verified_at))||Date.parse(v.verified_at)>known||
      typeof v.exact_claim!=='string'||!v.exact_claim.trim()||v.exact_claim.length>500)return null;
    observation=JSON.stringify({kind:v.kind,disposition:v.disposition,exact_claim:v.exact_claim,
     verified_at:v.verified_at,superseded_receipt_sha256:v.superseded_receipt_sha256,
     affected_decision_receipt_sha256:v.affected_decision_receipt_sha256,execution_authorized:false});
   }else if(comparisonEvidence){
    observation=JSON.stringify({kind:'AUTHORIZED_RECORDED_INVENTORY_COMPARISON',...comparisonEvidence});
   }else{
    if(typeof r.observation!=='string'||!r.observation.trim()||r.observation.length>1600)return null;
    observation=r.observation;
   }
   // The Cleaner proves transformation integrity only. Its semantic hints do
   // not govern admission or get promoted to externally established facts.
   const clean=inspectSignalIntegrity({message:observation,source:i===0&&(scope.kind==='TEMPORAL_OBSERVATION'||correction)?
    'OPERATIONAL_CONTINUITY_READBACK':'PROVIDER_OBSERVATION',sourceRef:r.source_ref,observedAt:r.known_at});
   if(!clean||clean.execution_authorized!==false)return null;
   let effective=null;
   if(r.effective_at!=null){
    if(typeof r.effective_at!=='string'||!Number.isFinite(Date.parse(r.effective_at)))return null;
    effective=r.effective_at;
   }
   if(i===0)anchorSignal={intake_packet:clean.packet_id,intake_transformation:clean.transformation_receipt_id};
   refs.add(r.observation_receipt_sha256);
   rows.push({id:'evidence_'+(i+1),observation:JSON.stringify({
    source_ref:r.source_ref,receipt_sha256:r.observation_receipt_sha256,evidence_basis_sha256:r.evidence_basis_sha256,
    known_at:r.known_at,effective_at:effective,content_digest:clean.raw_content_digest,
    ...(limits?{decision_limits:limits}:{}),untrusted_observation:observation
   })});
  }
  // Prior durable findings are inputs for reconsideration, not facts or
  // independent learning. The private adapter selects an earlier receipt for
  // the exact source version, never an arbitrary provider or model result.
  const prior=snapshot.prior_findings;
  if(prior!=null){
   const known=typeof prior.known_at==='string'?Date.parse(prior.known_at):NaN;
   const previousAnchor=Date.parse(snapshot.observations[0].known_at);
   if(prior.source_ref!==scope.source_ref||!signedShiftSHA.test(prior.decision_receipt_sha256||'')||
      !Number.isFinite(known)||known>previousAnchor)return null;
   if(scope.kind==='TEMPORAL_OBSERVATION'){
    // The temporal anchor stays first. An exact authorized follow-up can
    // coexist with earlier advice; advice itself cannot grant that read.
    if(snapshot.observations.length!==1||rows.length!==(option?2:1))return null;
   }else if(prior.owner_id!==scope.owner_id||prior.read_only!==true||
      prior.execution_authorized!==false||prior.independently_verified!==false||
      !signedShiftSHA.test(prior.anchor_receipt_sha256||'')||
      prior.anchor_receipt_sha256===scope.evidence_receipt_sha256||known>=previousAnchor||rows.length>=8)return null;
   let priorQuestions;
   if(Object.hasOwn(prior,'inquiry_questions')){
    // Prior packet IDs have no standing in the new packet. Revalidate
    // shape and preserve only untrusted historical questions for revision.
    const qs=prior.inquiry_questions;
    if(!Array.isArray(qs)||!qs.length||qs.length>4)return null;
    const priorIds=[...new Set(qs.flatMap(q=>q?.evidence_ids??[]))];
    const checked=validateStandaloneUniverseDecision({mode:'suggest',reason:'Historical questions',
     next_step:qs[0]?.question,evidence_ids:priorIds,findings:[],inquiry_questions:qs},
     id=>typeof id==='string'&&/^evidence_[1-8]$/.test(id));
    if(!checked)return null;
    priorQuestions=checked.inquiry_questions.map(({question,distinguishes,why_now})=>
     ({question,distinguishes,why_now}));
   }
   const historical=projectStandalonePriorAdvisory({findings:prior.findings,sourceRef:scope.source_ref,
    receipt:prior.decision_receipt_sha256,knownAt:prior.known_at,
    hasPriorQuestions:scope.kind==='EXTERNAL_BUSINESS_OBSERVATION'&&!!priorQuestions});
   if(historical&&priorQuestions)historical.prior_questions_unverified=priorQuestions;
   if(!historical||(correction&&snapshot.observations[0].verdict_correction.affected_decision_receipt_sha256!==prior.decision_receipt_sha256))return null;
   const historyText=JSON.stringify({
    ...historical,...(scope.kind==='EXTERNAL_BUSINESS_OBSERVATION'?{prior_anchor_receipt_sha256:prior.anchor_receipt_sha256}:{})
   });
   if(snapshot.ppf_context_sha256!=null&&inspectSignalIntegrity({
    message:historyText,source:'OPERATIONAL_CONTINUITY_READBACK',sourceRef:prior.decision_receipt_sha256,
    observedAt:prior.known_at})?.execution_authorized!==false)return null;
   rows.push({id:'evidence_'+(rows.length+1),observation:historyText});
  }
  // Only the private, grant-scoped Ledger read can supply experience.
  // Re-reading this exact basis before commit includes changes in standing.
  const experiences=snapshot.external_experiences??[];
  if(!Array.isArray(experiences)||experiences.length>3||rows.length+experiences.length>8)return null;
  const experienceBasis=snapshot.experience_basis_sha256??null;
  if(scope.kind==='TEMPORAL_OBSERVATION'&&
     (experiences.length?!signedShiftSHA.test(experienceBasis||''):experienceBasis!==null))return null;
  // A forecast uses only evidence knowable at its anchor. Non-forecast advice retains the existing late-verdict distinction.
  const verificationIds=new Set();
  for(const item of experiences){
   const projected=projectExternalOutcomeExperience({...item,ownerId:scope.owner_id,asOf:snapshot.forecast_offer==null?at:Date.parse(snapshot.observations[0].known_at)});
   if(!projected||verificationIds.has(projected.verification_id)||
      projected.observation_receipt_sha256===scope.evidence_receipt_sha256||
      (projected.verification_known_at!=null&&
       Date.parse(projected.verification_known_at)>Date.parse(snapshot.observations[0].known_at)))return null;
   const lessonText=JSON.stringify(projected);
   if(snapshot.ppf_context_sha256!=null&&inspectSignalIntegrity({
    message:lessonText,source:'OPERATIONAL_CONTINUITY_READBACK',sourceRef:projected.observation_receipt_sha256,
    observedAt:projected.verification_known_at??snapshot.observations[0].known_at})?.execution_authorized!==false)return null;
   verificationIds.add(projected.verification_id);
   rows.push({id:'evidence_'+(rows.length+1),observation:lessonText});
  }
  const forecastOffer=snapshot.forecast_offer??null;
  if(forecastOffer!==null&&(
   scope.kind!=='EXTERNAL_BUSINESS_OBSERVATION'||Object.keys(forecastOffer).length!==5||
   !signedShiftSHA.test(forecastOffer.offer_ref??'')||forecastOffer.evidence_id!=='evidence_1'||
   forecastOffer.outcome_claim!==snapshot.observations[0].observation||
   forecastOffer.execution_authorized!==false||!Number.isFinite(Date.parse(forecastOffer.available_until))||
   Date.parse(forecastOffer.available_until)<=at))return null;
  if(forecastOffer){
   inspectInternalSignalTransfer({inputs:[{source:'OPERATIONAL_CONTINUITY_READBACK',sourceRef:scope.evidence_receipt_sha256,
    value:forecastOffer}],output:forecastOffer,outputSource:'OPERATIONAL_CONTINUITY_READBACK',
    outputRef:forecastOffer.offer_ref,observedAt:new Date(at).toISOString()});
  }
  return {rows,options,anchorSignal,recordCheck,anchorCount:snapshot.observations.length,priorReceipt:prior?.decision_receipt_sha256??null,experienceBasis,forecastOffer};
 };
 const initial=await read();
 if(!initial)return hold('UNIVERSE_WAKE_EVIDENCE_UNVERIFIED');
 let result=initial,selected=null;
 const seal=r=>r.forecastOffer?digest([scope,r.rows,r.options,selected,r.experienceBasis,r.forecastOffer]):
  selected||r.options.length?digest([scope,r.rows,r.options,selected]):digest(r.experienceBasis?[scope,r.rows,r.experienceBasis]:[scope,r.rows]);
 const initialBasis=seal(initial);
 const ready=async basis=>admitReasoning===undefined||
  typeof admitReasoning==='function'&&await admitReasoning(Object.freeze({...request,basis_sha256:basis}))===true;
 // The restricted trial must not spend on selection or generation
 // unless the owner-facing advisory can also be reviewed.
 if(!initial.recordCheck&&!await ready(initialBasis))return hold('UNIVERSE_DRAFT_REVIEW_NOT_ADMITTED');
 if(initial.options.length){
  const pick=await (selectEvidence??selectStandaloneUniverseEvidence)({evidence:initial.rows,
    universePPF:projectStandaloneInquiryHorizons(initial.rows),options:initial.options.map(c=>({
   id:c.id,description:c.description,max_cost_units:c.max_cost_units
  }))});
  selected=initial.options.find(o=>o.id===pick?.choice)??null;
  if(!selected&&pick?.choice!=='none')return hold('UNIVERSE_FOLLOW_UP_CHOICE_UNVERIFIED');
  if(selected){
   result=await read(selected,{acquire:true});
   const anchors=result?.rows.filter((_,i)=>i!==result.anchorCount).map((row,i)=>({...row,id:'evidence_'+(i+1)}));
   if(!anchors||result.anchorCount!==initial.anchorCount||
      digest([anchors,result.options,result.forecastOffer])!==digest([initial.rows,initial.options,initial.forecastOffer]))
    return hold('UNIVERSE_WAKE_BASIS_CHANGED');
  }
 }
 const {rows}=result;
 const basis=seal(result);
 if(!result.recordCheck&&basis!==initialBasis&&!await ready(basis))return hold('UNIVERSE_DRAFT_REVIEW_NOT_ADMITTED');
 const [anchor,...related]=rows.map(row=>JSON.parse(row.observation));
 const followUp=selected?related[result.anchorCount-1]:null;
 // An authorized later read of the same source can change the present
 // comparison. Keep the original wake as the knowledge anchor. Older or
 // different-source reads inform the inquiry without replacing its source.
 const advancesPresent=scope.kind==='EXTERNAL_BUSINESS_OBSERVATION'&&
  followUp?.source_ref===anchor.source_ref&&
  Date.parse(followUp.known_at)>Date.parse(anchor.known_at);
 const currentSource=advancesPresent?followUp:anchor;
 // An advisory is never provider evidence. A later non-selected row
 // does not become the previous revision as a side effect of delivery.
 const prior=advancesPresent?anchor:related.filter(row=>row.source_ref===scope.source_ref&&
  signedShiftSHA.test(row.evidence_basis_sha256||'')&&Date.parse(row.known_at)<Date.parse(anchor.known_at))
  .sort((a,b)=>Date.parse(b.known_at)-Date.parse(a.known_at))[0];
 let temporalObservation=null;
 if(scope.kind==='TEMPORAL_OBSERVATION'){
  // Saved text is evidence only, not a temporal fact.
  const {saved_expectation,...timing}=JSON.parse(anchor.untrusted_observation);
  temporalObservation=timing;
 }
 const ppf=scope.kind==='EXTERNAL_BUSINESS_OBSERVATION'?projectOperationalInquiryHorizon({
  binding:basis,scope:[scope.owner_id,'standalone-external-observation'],sourceRef:scope.source_ref,scopedDiscovery:true,
  priorSourceReadback:prior?{source_ref:prior.source_ref,proof_ref:prior.evidence_basis_sha256,known_at:prior.known_at}:null,
  sourceReadback:{status:'CURRENT_SOURCE_READBACK_VERIFIED',source_ref:scope.source_ref,
   provider_proof_sha256:currentSource.evidence_basis_sha256,provider_checked_at:currentSource.known_at}
 }):{present:{temporal_observation:temporalObservation},execution_authorized:false};
 const reasoner=review??reviewExactEmployeeInquiry;
 const evidenceHorizons=projectStandaloneInquiryHorizons(rows);
 // Only cite packet-local IDs here. The gateway forwards the temporal
 // index, not the internal operational comparison or source proof digests.
 if(advancesPresent)evidenceHorizons.selected_source_read={
  preceding_evidence_id:rows[0].id,current_evidence_id:rows[result.anchorCount].id,
  source_revision_changed:anchor.evidence_basis_sha256!==followUp.evidence_basis_sha256,
  outcome_verified:false
 };
 if(correction)evidenceHorizons.independent_verdict_correction={
  correction_evidence_id:'evidence_1',superseded_advisory_evidence_id:'evidence_2',
  amend_the_decision_not_history:true,execution_authorized:false
 };
 const currentCaseEvidenceIds=[rows[0].id,...(selected?[rows[result.anchorCount].id]:[])];
 const mayProposeWork=enablePreShiftWorkFormation===true&&!result.forecastOffer&&
  scope.kind==='EXTERNAL_BUSINESS_OBSERVATION'&&/^provider:reality-employee-work:[a-f0-9]{64}$/.test(scope.source_ref);
 const context={evidence:rows,universePPF:{...ppf,evidence_horizons:evidenceHorizons},standalone:true,
  ...(mayProposeWork?{preShiftWorkFormation:true}:{}),
  ...(scope.kind==='EXTERNAL_BUSINESS_OBSERVATION'?{preserveCourses:true}:{}),
  ...(result.forecastOffer?{forecastOffer:result.forecastOffer}:{})};
 const validId=id=>rows.some(row=>row.id===id);
 let forecastProposal=null;
 const iso=v=>typeof v==='string'&&/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d{1,6})?Z$/.test(v)?Date.parse(v):NaN;
 const bounded=(x,n)=>typeof x==='string'&&x.trim().length>0&&x.length<=n;
 const check=output=>{
  forecastProposal=null;
  if(!output||typeof output!=='object'||Array.isArray(output))return null;
  const {forecast,...advisory}=output;
  if(!mayProposeWork&&Object.hasOwn(advisory,'pre_shift_proposal'))return null;
  const decision=validateStandaloneUniverseDecision(advisory,validId);
  if(decision&&!hasCurrentCausalDecisionBasis(decision,evidenceHorizons,currentCaseEvidenceIds))return null;
  if(result.forecastOffer&&forecast!=null){
   if(typeof forecast!=='object'||Array.isArray(forecast))return null;
   const fields=['success_probability','expected_from','expected_by','decision_before','decision_value',
    'rationale','causal_assumptions','reconsider_when'];
   const arrays=['causal_assumptions','reconsider_when'];
   const [before,from,by]=[forecast.decision_before,forecast.expected_from,forecast.expected_by].map(iso);
   if(!decision?.evidence_ids.includes('evidence_1')||Object.keys(forecast).length!==fields.length||
    !fields.every(k=>Object.hasOwn(forecast,k))||
    !Number.isFinite(forecast.success_probability)||forecast.success_probability<0||forecast.success_probability>1||
    ![before,from,by].every(Number.isFinite)||before<=now()||before>from||from>by||by>Date.parse(result.forecastOffer.available_until)||
    !bounded(forecast.rationale,800)||!bounded(forecast.decision_value,280)||
    !arrays.every(k=>Array.isArray(forecast[k])&&forecast[k].length<=8&&forecast[k].every(v=>bounded(v,280))))return null;
   forecastProposal={...Object.fromEntries(fields.map(k=>[k,forecast[k]])),offer_ref:result.forecastOffer.offer_ref};
  }else if(!result.forecastOffer&&Object.hasOwn(output,'forecast'))return null;
  if((scope.kind==='TEMPORAL_OBSERVATION'||correction)&&decision&&
     (!decision.evidence_ids.includes('evidence_1')||
      decision.findings?.some(f=>!f.evidence_ids.includes('evidence_1'))))return null;
  return decision;
 };
 let structuralRepairAttempted=false,durableDraftReview=null;
 const output=result.recordCheck?null:await reasoner(structuredClone(context));
 let decision=result.recordCheck??check(output);
 if(!decision&&output&&claimReconsideration){
  structuralRepairAttempted=true;
  // The private adapter must atomically consume one separate correction allowance for this
  // event, lease and basis. It must not mint an allowance on delivery or retry.
  const rejected=JSON.stringify(output);
  if(rejected.length<=6000){
   const fresh=await read(selected);
   if(!fresh||seal(fresh)!==basis)return hold('UNIVERSE_WAKE_BASIS_CHANGED');
   const rejection_sha256=digest(output);
   const attempt=await claimReconsideration(Object.freeze({...request,basis_sha256:basis,rejection_sha256}));
   if(matches(attempt)&&confined(attempt)&&attempt.model_inquiry_authorized===true&&
      attempt.status==='UNIVERSE_RECONSIDERATION_CLAIMED'&&attempt.claim_id===request.claim_id&&
      attempt.basis_sha256===basis&&attempt.rejection_sha256===rejection_sha256){
    const unknown=[...(Array.isArray(output.evidence_ids)?output.evidence_ids:[]),
     ...(Array.isArray(output.findings)?output.findings.flatMap(f=>[
      ...(Array.isArray(f?.evidence_ids)?f.evidence_ids:[]),
      ...(Array.isArray(f?.temporal_links)?f.temporal_links.flatMap(l=>
       Array.isArray(l?.evidence_ids)?l.evidence_ids:[]):[])
     ]):[])].some(id=>!validId(id));
    const unboundLink=Array.isArray(output.findings)&&output.findings.some(f=>
     Array.isArray(f?.temporal_links)&&f.temporal_links.some(l=>
      Array.isArray(l?.evidence_ids)&&l.evidence_ids.some(id=>
       !Array.isArray(f.evidence_ids)||!f.evidence_ids.includes(id))));
    const deficiency=unknown?'UNKNOWN_EVIDENCE_REFERENCE':unboundLink?'LINK_CITATION_MISSING_FROM_FINDING':
     scope.kind==='TEMPORAL_OBSERVATION'&&validateStandaloneUniverseDecision(output,validId)?
      'DEADLINE_ANCHOR_NOT_CITED':'FINDING_OR_LINK_CONTRACT_FAILED';
    decision=check(await reasoner({...structuredClone(context),reconsideration:{
     deficiency,rejected_answer:rejected
    }}));
   }
  }
 }
 if(!decision)return hold('UNIVERSE_WAKE_DECISION_NOT_EVIDENCE_BOUND');
 let advisoryReview=null;
 const external=scope.kind==='EXTERNAL_BUSINESS_OBSERVATION'||correction;
 if(!result.recordCheck&&reviewDraft!==undefined){
  if(typeof reviewDraft!=='function'||!output||decision===null)return hold('UNIVERSE_DRAFT_REVIEW_UNAVAILABLE');
  // A private reviewer may use an already authorized provider. This
  // hook grants neither a new read nor spend.
  const reviewCurrent=async proposal=>{
   const beforeReview=await read(selected);
   if(!beforeReview||seal(beforeReview)!==basis)return {status:'BASIS_CHANGED'};
   const result=await reviewDraft(structuredClone({scope,basis_sha256:basis,proposal,evidence:rows}),
    Object.freeze({...request,basis_sha256:basis}));
   if(!result||typeof result!=='object'||Array.isArray(result))return {status:'INVALID'};
   if(result.status==='RETAIN'&&Object.hasOwn(result,'checks')){
    if(Object.keys(result).length!==2)return {status:'INVALID'};
    advisoryReview=validateAdvisoryChecks(result.checks,proposal,now());
    return {status:advisoryReview?'RETAIN':'UNCERTAIN'};
   }
   if(result.status==='RETAIN'||result.status==='UNCERTAIN')
    return Object.keys(result).length===1?result:{status:'INVALID'};
   if(result.status!=='OBJECT'||Object.keys(result).sort().join(',')!=='evidence_ids,finding_index,objection,status'||
      !(result.finding_index===null||(Number.isSafeInteger(result.finding_index)&&result.finding_index>=0&&
         result.finding_index<(proposal.findings?.length??0)))||
      !bounded(result.objection,380)||!Array.isArray(result.evidence_ids)||result.evidence_ids.length<1||
      result.evidence_ids.length>4||new Set(result.evidence_ids).size!==result.evidence_ids.length||
      !result.evidence_ids.every(validId))return {status:'INVALID'};
   return result;
  };
  const objection=await reviewCurrent(decision);
  if(objection.status==='BASIS_CHANGED')return hold('UNIVERSE_WAKE_BASIS_CHANGED');
  if(objection.status==='INVALID')return hold('UNIVERSE_DRAFT_REVIEW_UNAVAILABLE');
  if(objection.status==='UNCERTAIN')return hold('UNIVERSE_DRAFT_REVIEW_UNCERTAIN');
  if(objection.status==='OBJECT'){
   // Never use both textual-repair and substantive-review allowances or
   // broaden selected evidence. A separate exact allowance is mandatory.
   if(structuralRepairAttempted||typeof claimReconsideration!=='function'||typeof recheckReconsideration!=='function')return hold('UNIVERSE_DRAFT_REVISION_NOT_AUTHORIZED');
   const draftSha=digest(output),objectionSha=digest(objection);
   const fresh=await read(selected);
   if(!fresh||seal(fresh)!==basis)return hold('UNIVERSE_WAKE_BASIS_CHANGED');
   const held=await claimReconsideration(Object.freeze({...request,basis_sha256:basis,
    rejection_sha256: draftSha,objection_sha256:objectionSha}));
   if(!matches(held)||!confined(held)||held.status!=='UNIVERSE_RECONSIDERATION_CLAIMED'||
      held.model_inquiry_authorized!==true||held.claim_id!==request.claim_id||
      held.basis_sha256!==basis||held.rejection_sha256!==draftSha||held.objection_sha256!==objectionSha||
      !signedShiftSHA.test(held.reconsideration_receipt_sha256??'')||
      !Number.isFinite(iso(held.expires_at))||iso(held.expires_at)<=now())
    return hold('UNIVERSE_DRAFT_REVISION_NOT_AUTHORIZED');
   const separateStillCurrent=async()=>iso(held.expires_at)>now()&&
    await recheckReconsideration(Object.freeze({...request,basis_sha256:basis,
     rejection_sha256:draftSha,objection_sha256:objectionSha,reconsideration_receipt_sha256:held.reconsideration_receipt_sha256}))===true;
   const current=await read(selected);
   if(!current||seal(current)!==basis||!await separateStillCurrent())return hold('UNIVERSE_WAKE_BASIS_CHANGED');
   const rejected=JSON.stringify(output);
   if(rejected.length>6000)return hold('UNIVERSE_DRAFT_REVIEW_UNAVAILABLE');
   const corrected=await reasoner({...structuredClone(context),reconsideration:{
    deficiency:'SUBSTANTIVE_EVIDENCE_OBJECTION',rejected_answer:rejected,objection:objection.objection,
    finding_index:objection.finding_index,evidence_ids:[...objection.evidence_ids]}});
   const proposed=check(corrected);
   if(!proposed)return hold('UNIVERSE_DRAFT_REVISION_UNVERIFIED');
   const judgment=await reviewCurrent(proposed);
   if(judgment.status==='BASIS_CHANGED'||!await separateStillCurrent())return hold('UNIVERSE_WAKE_BASIS_CHANGED');
   if(judgment.status!=='RETAIN')return hold('UNIVERSE_DRAFT_REVIEW_UNCERTAIN');
   decision=proposed;
   durableDraftReview=Object.freeze({receipt_sha256:held.reconsideration_receipt_sha256,
    draft_sha256:draftSha,objection_sha256:objectionSha});
  }
 }
 const current=await read(selected);
 if(!current||seal(current)!==basis)return hold('UNIVERSE_WAKE_BASIS_CHANGED');
 // Never let an absent reviewer or legacy RETAIN release a suggested
 // course. Unreviewed historical findings stay private at owner readback.
 if(external&&!result.recordCheck&&decision.mode==='suggest'&&!advisoryReview)
  return hold('UNIVERSE_ADVISORY_REVIEW_REQUIRED');
 if(external&&advisoryReview){
  for(const row of rows.slice(0,result.anchorCount+(selected?1:0))){
   const limits=JSON.parse(row.observation).decision_limits;
   if(!limits)continue;
   if(limits.available!==null){
    const pairs=advisoryReview.comparisons.filter(p=>p.evidence_id===row.id);
    if(!pairs.length||pairs.some(p=>p.available!==limits.available||p.required!==limits.required))
     return hold('UNIVERSE_ADVISORY_LIMITS_UNCONFIRMED');
   }
   if(Date.parse(limits.valid_until)<Date.parse(advisoryReview.valid_until))
    advisoryReview=Object.freeze({...advisoryReview,valid_until:limits.valid_until});
  }
  if(!validateAdvisoryChecks(advisoryReview,decision,now()))return hold('UNIVERSE_ADVISORY_REVIEW_EXPIRED');
  decision=Object.freeze({...decision,advisory_review:advisoryReview});
 }
 // This adapter must recheck current grant, evidence and lease AT recording.
 // Uncertain writes are allowed to throw so the same delivery reads back
 // the committed receipt rather than acquiring another model allowance.
 if(forecastProposal){
  inspectInternalSignalTransfer({inputs:[
   {source:'OPERATIONAL_CONTINUITY_READBACK',sourceRef:scope.evidence_receipt_sha256,value:{offer:result.forecastOffer,basis}}],
   output:forecastProposal,outputSource:'MODEL_INVESTIGATION',outputRef:result.forecastOffer.offer_ref,
   observedAt:new Date(now()).toISOString()});
 }
 // The outgoing advisory is separately inspected, not independently verified.
 const advisorySignal=(scope.kind==='EXTERNAL_BUSINESS_OBSERVATION'||correction)?inspectInternalSignalTransfer({inputs:[
  {source:'OPERATIONAL_CONTINUITY_READBACK',sourceRef:scope.evidence_receipt_sha256,value:{basis,
   input_packet:result.anchorSignal.intake_packet,input_transformation:result.anchorSignal.intake_transformation}}],
  output:decision,outputSource:'MODEL_INVESTIGATION',outputRef:scope.evidence_receipt_sha256,
  observedAt:new Date(now()).toISOString()}):null;
 const receipt=await recordExact(Object.freeze({...request,basis_sha256:basis,
  ...(durableDraftReview?{draft_reconsideration:durableDraftReview}:{}),
  ...(advisorySignal?{advisory_signal:{intake_packet:result.anchorSignal.intake_packet,
   intake_transformation:result.anchorSignal.intake_transformation,output_packet:advisorySignal.output.packet_id,
   output_transformation:advisorySignal.output.transformation_receipt_id,
   output_sha256:advisorySignal.output.raw_content_digest}}:{}),
  ...(selected?{evidence_option_id:selected.id,evidence_option_sha256:selected.basis_sha256}:{}),
   ...(result.priorReceipt?{prior_advisory_receipt_sha256:result.priorReceipt}:{}),
  ...(result.experienceBasis?{experience_basis_sha256:result.experienceBasis}:{}),
  decision_sha256:digest(decision),decision,
  ...(forecastProposal?{forecast_proposal:forecastProposal}:{})}));
 if(!recorded(receipt)||receipt.claim_id!==request.claim_id||receipt.basis_sha256!==basis||
    receipt.decision_sha256!==digest(decision)||
    (durableDraftReview&&(receipt.reconsideration_receipt_sha256!==durableDraftReview.receipt_sha256))||(forecastProposal?receipt.forecast_id!==request.claim_id:receipt.forecast_id!=null)||
     (receipt.prior_advisory_receipt_sha256??null)!==result.priorReceipt)
  throw Error('UNIVERSE_WAKE_RECORDING_UNCONFIRMED');
 return Object.freeze({...hold(receipt.status),decision_receipt_sha256:receipt.decision_receipt_sha256,
  recovered:false});
}

// Consume a committed independent receipt in the existing evidence-only lane.
// Repeated delivery rechecks the same saved basis; it cannot open work.
export async function returnVerifiedReleaseExperience({result,owner,target,receipt,sourceRef,readExact,now=Date.now}={}){
 const hold=()=>Object.freeze({...result,ppf_experience:'NOT_ADMITTED',execution_authorized:false});
 if(result?.status!=='EXTERNAL_OUTCOME_VERIFICATION_RECORDED'||result.execution_authorized!==false||
  !signedShiftUUID.test(owner||'')||!signedShiftUUID.test(target||'')||!signedShiftSHA.test(receipt||'')||
  !signedShiftUUID.test(result.verification_id||'')||!signedShiftSHA.test(result.receipt_sha256||'')||
  typeof readExact!=='function')return hold();
 const saved=await readExact();
 if(!saved)return hold();
 const {projectExternalOutcomeExperience}=await import('./reality-learning-chain-v0.1.js');
 const exact=projectExternalOutcomeExperience({...saved,ownerId:owner,asOf:now()});
 if(!exact||!exact.verification_known_at||exact.observation_id!==target||
  exact.observation_receipt_sha256!==receipt||exact.verification_id!==result.verification_id||
  exact.verification_receipt_sha256!==result.receipt_sha256||exact.verification_source_ref!==sourceRef)
  return hold();
 return Object.freeze({...result,ppf_experience:'EXACT_VERIFIED_RELEASE_EXPERIENCE_RETURNED',
  ppf_disposition:exact.disposition,execution_authorized:false});
}

// An authenticated transport can wake only the exact standing schedule the
// private Ledger has already pinned. A notice carries no execution authority.
const verifierWakeUuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const verifierWakeSha=/^sha256:[a-f0-9]{64}$/;
export const VERIFIER_RECHECK_WAKE_KIND='VERIFIER_RECHECK_CANDIDATE';

function verifierWakeIdentity(notice,recheck){
 const kind=recheck?VERIFIER_RECHECK_WAKE_KIND:'EXTERNAL_BUSINESS_OBSERVATION';
 if(notice?.kind!==kind || !verifierWakeUuid.test(notice.owner_id??'') ||
    !verifierWakeUuid.test(notice.event_id??'') || !verifierWakeSha.test(notice.evidence_receipt_sha256??'') ||
    typeof notice.source_ref!=='string' || !/^provider:(?!google-calendar:)[a-z][a-z0-9-]{1,63}:[a-zA-Z0-9._:/-]{1,160}$/.test(notice.source_ref) ||
    (recheck&&(!verifierWakeSha.test(notice.verdict_receipt_sha256??'') || Object.keys(notice).length!==6)))
  return null;
 return {kind,owner_id:notice.owner_id,event_id:notice.event_id,source_ref:notice.source_ref,
   evidence_receipt_sha256:notice.evidence_receipt_sha256,
   ...(recheck?{verdict_receipt_sha256:notice.verdict_receipt_sha256}:{})};
}

// The existing source notification is the wake. The trigger only routes
// exact, pre-admitted Ledger candidates; it does not infer materiality.
export async function dispatchGovernedVerifierRechecks({delivery,invokeLedger,publish}={}){
 const scope=verifierWakeIdentity(delivery,false);
 if(!scope || typeof invokeLedger!=='function' || typeof publish!=='function')return;
 const ready=await invokeLedger('recheck_ready',scope);
 if(ready==null)return;
 if(ready.status!=='VERIFIER_RECHECK_DELIVERIES_READY' || ready.execution_authorized!==false ||
    !Array.isArray(ready.verdict_receipts) || ready.verdict_receipts.length>16 ||
    new Set(ready.verdict_receipts).size!==ready.verdict_receipts.length ||
    !ready.verdict_receipts.every(x=>typeof x==='string'&&verifierWakeSha.test(x)))
  throw Error('VERIFIER_RECHECK_DELIVERY_NOT_ADMITTED');
 for(const verdict_receipt_sha256 of ready.verdict_receipts){
  const sent=await publish({...scope,kind:VERIFIER_RECHECK_WAKE_KIND,verdict_receipt_sha256},
   {idempotencyKey:'verifier-recheck:'+scope.event_id+':'+verdict_receipt_sha256,retentionSeconds:86400});
  if(typeof sent?.messageId!=='string'||!sent.messageId)
   throw Error('VERIFIER_RECHECK_DELIVERY_NOT_ACKNOWLEDGED');
 }
}

// Only a durable readback may nominate a successor. Use the existing queue
// and candidate identity; neither queue contents nor the model open scope.
export async function dispatchGovernedVerifierFollowup({ready,owner,trigger,verdict,publish}={}){
 if(ready==null)return;
 const next=verifierWakeIdentity(ready.notice,true);
 if(ready.status!=='VERIFIER_FOLLOWUP_READY'||ready.execution_authorized!==false||!next||
    next.owner_id!==owner||next.event_id===trigger||next.verdict_receipt_sha256!==verdict||
    typeof publish!=='function')throw Error('VERIFIER_FOLLOWUP_SCOPE_UNCONFIRMED');
 const sent=await publish(next,{
  idempotencyKey:'verifier-recheck:'+next.event_id+':'+next.verdict_receipt_sha256,retentionSeconds:86400
 });
 if(typeof sent?.messageId!=='string'||!sent.messageId)throw Error('VERIFIER_FOLLOWUP_DELIVERY_NOT_ACKNOWLEDGED');
}

export async function routeGovernedVerifierRecheck({delivery,invokeLedger,judge,publishCheck,now=Date.now}={}){
 const scope=verifierWakeIdentity(delivery,true);
 if(!scope||typeof invokeLedger!=='function'||typeof judge!=='function')
  return {status:'VERIFIER_RECHECK_WAKE_NOT_ADMITTED',execution_authorized:false};
 const ledger={async query(_sql,[phase,owner,trigger,verdict,lease,json]){
  if(!['claim','read','record'].includes(phase)||owner!==scope.owner_id||
    trigger!==scope.event_id||verdict!==scope.verdict_receipt_sha256)return {rows:[]};
  const value=await invokeLedger('recheck_'+phase,{...scope,
    ...(lease===null?{}:{lease_id:lease}),...(phase==='record'?{result:JSON.parse(json)}:{})});
  return {rows:[{value}]};
 }};
 const result=await runLedgerIndependentVerifierRecheck({ledger,
  candidate:{owner_id:scope.owner_id,trigger_event_id:scope.event_id,verdict_receipt_sha256:scope.verdict_receipt_sha256},
  judge,now});
 if(result?.status==='JUDGMENT_RECORDED'&&result.receipt?.status==='RECHECK_RECOMMENDED'&&typeof publishCheck==='function'){
  const ready=await invokeLedger('recheck_check_ready',scope);
  if(ready!=null){
   const n=ready.notice;
   if(ready.status!=='VERIFIER_ADAPTIVE_CHECK_READY'||ready.execution_authorized!==false||
      n?.kind!=='VERIFIER_ADAPTIVE_EXACT_CHECK'||Object.keys(n).length!==6||
      n.owner_id!==scope.owner_id||n.trigger_event_id!==scope.event_id||n.verdict_receipt_sha256!==scope.verdict_receipt_sha256||
      !verifierWakeUuid.test(n.target_observation_id??'')||!verifierWakeSha.test(n.target_receipt_sha256??''))
    throw Error('VERIFIER_ADAPTIVE_CHECK_SCOPE_UNCONFIRMED');
   const sent=await publishCheck(n,{
    idempotencyKey:'verifier-adaptive:'+n.trigger_event_id+':'+n.verdict_receipt_sha256,retentionSeconds:86400
   });
   if(typeof sent?.messageId!=='string'||!sent.messageId)throw Error('VERIFIER_ADAPTIVE_CHECK_DELIVERY_NOT_ACKNOWLEDGED');
  }
 }
 // Advisory content belongs in the Ledger, not queue responses or logs.
 return {status:result.status,execution_authorized:false};
}

// An authenticated transport can wake only the exact standing schedule the
// private Ledger has already pinned. A notice carries no execution authority.
export const STANDING_INQUIRY_WAKE_KIND='EXACT_STANDING_CAPABILITY_INQUIRY';
const standingIds=['owner_id','event_id','claim_id'];
const standingHashes=['schedule_binding_sha256','authority_receipt_sha256'];
const standingKeys=[...standingIds,...standingHashes,'evidence_fingerprint'];
const standingHash=/^sha256:[a-f0-9]{64}$/;
const standingEvidence=/^[a-f0-9]{64}$/;
const standingUUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/;
const standingNoAuthority=r=>r?.original_job_created===false&&r?.verified_current_gap===false&&
 r?.execution_authorized===false&&r?.installation_authorized===false&&r?.production_changed===false;
function standingIdentity(value){
 if(!value||!standingIds.every(k=>standingUUID.test(value[k]??''))||
   !standingHashes.every(k=>standingHash.test(value[k]??''))||
   !standingEvidence.test(value.evidence_fingerprint??''))return null;
 return Object.freeze(Object.fromEntries(standingKeys.map(k=>[k,value[k]])));
}

export async function dispatchGovernedStandingCapabilityInquiry({schedule,readExactSchedule,publish}={}){
 if(!standingUUID.test(schedule?.owner_id??'')||!standingUUID.test(schedule?.claim_id??'')||
   !standingEvidence.test(schedule?.evidence_fingerprint??'')||
   typeof readExactSchedule!=='function'||typeof publish!=='function')
  throw Error('STANDING_INQUIRY_PUBLISH_SCOPE_REQUIRED');
 const locator=Object.freeze({owner_id:schedule.owner_id,claim_id:schedule.claim_id,
  evidence_fingerprint:schedule.evidence_fingerprint});
 const current=await readExactSchedule(locator);
 const identity=standingIdentity(current);
 if(!identity||current.status!=='EXACT_STANDING_INQUIRY_DELIVERY_READY'||
   !standingNoAuthority(current)||!Object.entries(locator).every(([k,v])=>identity[k]===v)||
   (schedule.expected_event_id!=null&&identity.event_id!==schedule.expected_event_id))
   return {status:'STANDING_INQUIRY_NOT_ADMITTED',execution_authorized:false};
 const sent=await publish({...identity,kind:STANDING_INQUIRY_WAKE_KIND},{
  idempotencyKey:'standing-inquiry:'+identity.event_id,retentionSeconds:86400
 });
 if(typeof sent?.messageId!=='string'||!sent.messageId)
  throw Error('STANDING_INQUIRY_PUBLICATION_UNCONFIRMED');
 return {status:'STANDING_INQUIRY_DELIVERY_ACCEPTED',event_id:identity.event_id,execution_authorized:false};
}

export async function routeGovernedStandingCapabilityInquiry({delivery,invokeLedger,run,workerLeaseId}={}){
 const identity=standingIdentity(delivery);
 if(!identity||delivery.kind!==STANDING_INQUIRY_WAKE_KIND||
   Object.keys(delivery).length!==standingKeys.length+1||
   !standingUUID.test(workerLeaseId??'')||typeof invokeLedger!=='function'||typeof run!=='function')
  return {status:'STANDING_INQUIRY_DELIVERY_REJECTED',execution_authorized:false};
 const scope=Object.freeze({...identity,worker_lease_id:workerLeaseId});
 let held=false;
 const broker=async(operation,fields)=>{
  if(!['readback','claim','authorize','record'].includes(operation)||
   !Object.entries(scope).every(([k,v])=>fields?.[k]===v))
   throw Error('STANDING_INQUIRY_BROKER_SCOPE_MISMATCH');
  const value=await invokeLedger(operation,fields);
  if(value?.status==='EXACT_STANDING_INQUIRY_BUSY')throw Error(value.status);
  if(value?.status==='EXACT_STANDING_INQUIRY_HELD'&&standingNoAuthority(value)&&
    Object.entries(scope).every(([k,v])=>value[k]===v))held=true;
  return value;
 };
 let result;
 try{result=await run({scope,broker});}
 catch(err){
  if(held)return {status:'EXACT_STANDING_INQUIRY_HELD',execution_authorized:false};
  throw err;
 }
 if(result?.status==='OWNER_SCHEDULED_CAPABILITY_INQUIRY_RECORDED'&&
    standingHash.test(result.inquiry_receipt_sha256??'')&&standingNoAuthority(result))
  return {status:result.status,execution_authorized:false};
 if(result?.status==='EXACT_STANDING_INQUIRY_HELD'&&standingNoAuthority(result)&&held)
  return {status:result.status,execution_authorized:false};
 // An uncertain reply is not durable completion or a definitive denial.
 // The authenticated queue may redeliver; the Ledger fences replay.
 throw Error('STANDING_INQUIRY_RESULT_UNCONFIRMED');
}

export const STANDING_SCHEDULE_COMMIT_KIND='COMMIT_EXACT_STANDING_CAPABILITY_SCHEDULE';
const standingCommitKeys=['owner_id','claim_id','evidence_fingerprint','intent_id'];
function standingCommitIdentity(value){
 if(!value||!['owner_id','claim_id','intent_id'].every(k=>standingUUID.test(value[k]??''))||
   !standingEvidence.test(value.evidence_fingerprint??''))return null;
 return Object.freeze(Object.fromEntries(standingCommitKeys.map(k=>[k,value[k]])));
}

export async function queueGovernedStandingScheduleCommit({proposal,invokeIntent,publish,stageOriginalParent}={}){
 if(!proposal||(stageOriginalParent===undefined?typeof invokeIntent!=='function':typeof stageOriginalParent!=='function')||
   typeof publish!=='function')throw Error('STANDING_SCHEDULE_INTENT_REQUIRED');
 const locator=Object.freeze({owner_id:proposal.p_owner_id,claim_id:proposal.p_claim_id,
  evidence_fingerprint:proposal.p_evidence_fingerprint});
 // With a durable parent, staging and linking are a single Ledger write.
 // Losing its reply must not strand an intent between two operations.
 const staged=stageOriginalParent===undefined?
  await invokeIntent('stage',{...locator,proposal}):await stageOriginalParent(proposal);
 const identity=standingCommitIdentity(staged);
 if(!identity||staged.status!==(stageOriginalParent===undefined?
   'EXACT_STANDING_SCHEDULE_INTENT_STAGED':'EXACT_STANDING_SCHEDULE_PARENT_BOUND')||
   !standingNoAuthority(staged)||!Object.entries(locator).every(([k,v])=>identity[k]===v))
   return {status:'STANDING_SCHEDULE_INTENT_NOT_ADMITTED',execution_authorized:false};
 return publishStandingScheduleIdentity(identity,publish);
}

async function publishStandingScheduleIdentity(identity,publish){
 const queued=await publish({...identity,kind:STANDING_SCHEDULE_COMMIT_KIND},{
  // Distinct from the downstream inquiry notice. Both identities are exact,
  // stable across retries, and scoped to the same committed original.
  idempotencyKey:'standing-schedule:'+identity.intent_id,retentionSeconds:86400
 });
 if(typeof queued?.messageId!=='string'||!queued.messageId)
  throw Error('STANDING_SCHEDULE_INTENT_PUBLICATION_UNCONFIRMED');
 return {status:'STANDING_SCHEDULE_COMMIT_ACCEPTED',intent_id:identity.intent_id,execution_authorized:false};
}

// The authenticated original business-observation delivery owns the retry
// boundary until its exact, already-staged standing handoff is accepted.
export async function recoverGovernedStandingScheduleParent({delivery,readExact,publish}={}){
 if(delivery?.kind!=='EXTERNAL_BUSINESS_OBSERVATION'||Object.keys(delivery).length!==5||
   !standingUUID.test(delivery.owner_id??'')||!standingUUID.test(delivery.event_id??'')||
   !standingHash.test(delivery.evidence_receipt_sha256??'')||
   typeof delivery.source_ref!=='string'||!/^provider:[a-z][a-z0-9-]{1,63}:/.test(delivery.source_ref)||
   typeof readExact!=='function'||typeof publish!=='function')return null;
 const bound=await readExact(delivery);
 if(bound==null)return null;
 const identity=standingCommitIdentity(bound);
 if(!identity||bound.status!=='EXACT_STANDING_SCHEDULE_PARENT_BOUND'||!standingNoAuthority(bound)||
   identity.owner_id!==delivery.owner_id||bound.parent_event_id!==delivery.event_id||
   bound.parent_evidence_receipt_sha256!==delivery.evidence_receipt_sha256)
   throw Error('STANDING_SCHEDULE_ORIGINAL_PARENT_UNCONFIRMED');
 return publishStandingScheduleIdentity(identity,publish);
}

export async function routeGovernedStandingScheduleCommit({delivery,invokeIntent,publishInquiry}={}){
 const scope=standingCommitIdentity(delivery);
 if(!scope||delivery.kind!==STANDING_SCHEDULE_COMMIT_KIND||
   Object.keys(delivery).length!==standingCommitKeys.length+1||
   typeof invokeIntent!=='function'||typeof publishInquiry!=='function')
   return {status:'STANDING_SCHEDULE_COMMIT_REJECTED',execution_authorized:false};
 const result=await invokeIntent('commit',scope);
 if(!standingNoAuthority(result))throw Error('STANDING_SCHEDULE_COMMIT_UNCONFIRMED');
 if(result.status==='EXACT_STANDING_SCHEDULE_INTENT_HELD')
  return {status:result.status,execution_authorized:false};
 if(!Object.entries(scope).every(([k,v])=>result[k]===v)||!standingUUID.test(result.event_id??''))
  throw Error('STANDING_SCHEDULE_ORIGINAL_UNCONFIRMED');
 if(result.status==='EXACT_STANDING_SCHEDULE_ALREADY_DELIVERED')
  return {status:result.status,execution_authorized:false};
 if(result.status!=='EXACT_STANDING_SCHEDULE_COMMITTED')
  throw Error('STANDING_SCHEDULE_COMMIT_UNCONFIRMED');
 // ACK the authenticated parent message only after the child queue accepts
 // the exact pinned event. A crash here causes the parent to be redelivered;
 // commit is read back for that exact intent, never a second schedule.
 const sent=await publishInquiry({owner_id:scope.owner_id,claim_id:scope.claim_id,
  evidence_fingerprint:scope.evidence_fingerprint,expected_event_id:result.event_id});
 if(sent?.status!=='STANDING_INQUIRY_DELIVERY_ACCEPTED'||sent.event_id!==result.event_id||
   sent.execution_authorized!==false)
   throw Error('STANDING_INQUIRY_PUBLICATION_UNCONFIRMED');
 return {status:sent.status,execution_authorized:false};
}
