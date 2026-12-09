import {projectRealityExistingShiftIntegratedIntake} from './reality-existing-shift-integrated-intake-v1.js';
import {assertShiftReadback,shiftRpc} from './reality-governed-shift-boundary-v1.js';
import {reconcileRealityMixedShiftReceipts} from './reality-mixed-shift-receipts-v1.js';
import {isCanonicalFinalLoopSourceRef,isCanonicalConnectorSourceRef} from './reality-final-loop-canonical-handoff-v1.js';
// Pure, bounded supervisor for ONE existing owner-authorized employee shift.
// It automates receipt reconciliation and next-work classification, not
// source admission, capability installation, replay, or execution authority.
// A checked GitHub issue is not an executable original job.
export const REALITY_AUTOMATIC_SHIFT_SUPERVISOR_VERSION=
 'reality-automatic-shift-supervisor-v1';
const SHA=/^sha256:[a-f0-9]{64}$/;
const WORK=/^work:[a-f0-9]{32}$/;
const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const fail=code=>{throw Error('REALITY_AUTOMATIC_SHIFT_SUPERVISOR_'+code)};
const KINDS=new Set(['REAL_ENGINEERING_REPAIR_ORIGINAL',
 'REAL_PR_REVIEW_ORIGINAL','REAL_COMMIT_REFERENCE_TRIAGE_ORIGINAL',
 'GENUINE_UNIVERSE_CAPABILITY_ORIGINAL',
 'SOURCE_REVIEW_NOT_YET_AN_EXECUTABLE_ORIGINAL','UNVERIFIED_SOURCE','REAL_REGISTERED_BUSINESS_ORIGINAL']);
const REF=/^https:\/\/github\.com\/maloney2323\/Reality\/(?:issues|pull)\/[1-9]\d*$/;
const PHASE_COMPLETED=new Set(['SETTLED','SETTLED_ISOLATED']);
const OWNER_REVIEW=new Set(['AWAITING_OWNER_APPROVAL',
 'CANDIDATE_VERIFIED_AWAITING_EXACT_APPROVAL']);
export function projectRealityAutomaticShiftSupervisor(graph,mixedReceipts){
 if(graph?.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||
  !UUID.test(graph.shift_id||'')||
  !UUID.test(graph.owner_id||'')||
  !Array.isArray(graph.jobs)||graph.jobs.length<1||graph.jobs.length>4||
  !mixedReceipts||
  mixedReceipts.version!=='reality-mixed-shift-receipts-v1'||
  mixedReceipts.shift_id!==graph.shift_id||
  mixedReceipts.current_shift_complete!==false||
  mixedReceipts.read_only!==true||
  mixedReceipts.installation_authorized!==false||
  mixedReceipts.production_changed!==false||
  !Array.isArray(mixedReceipts.completed_original_receipts)||
  !Array.isArray(mixedReceipts.source_items_without_verified_final_receipt)||
  mixedReceipts.source_items_in_authorized_scope!==graph.jobs.length)
  fail('CURRENT_OWNER_SCOPE_AND_INDEPENDENT_RECEIPTS_REQUIRED');
 const completed=new Map();
 for(const r of mixedReceipts.completed_original_receipts){
  if(!REF.test(r?.source_ref||'')||completed.has(r.source_ref)||
   !WORK.test(r.original_work_id||'')||
   !SHA.test(r.source_proof_sha256||'')||
   r.independently_settled!==true||
   r.installation_authorized_by_this_read!==false||
   r.work_replayed_by_this_read!==false)
   fail('EXACT_COMPLETED_WORK_RECEIPT_INVALID');
  completed.set(r.source_ref,r);
 }
 const seen=new Set(),proposals=[];
 let existingUnfinished=0,needsQualification=0,approvalPending=0,
  verificationPending=0,sourceProofPending=0;
 for(const j of graph.jobs){
  if(!isCanonicalFinalLoopSourceRef(j?.source_ref)||seen.has(j.source_ref)||
   !Number.isInteger(j.source_step_index)||
   j.source_step_index<2||j.source_step_index>5||
   !KINDS.has(j.original_kind)||
   (j.independent_source_proof_verified===true?!SHA.test(j.source_proof_sha256||''):
    j.independent_source_proof_verified!==false||j.original_kind!=='UNVERIFIED_SOURCE'||j.original_work_id!==null)||
   j.installation_authorized!==false&&
    j.capability_installation_authorized!==false||
   j.original_job_completed_by_graph===true||
   j.provider_effect_claimed_by_graph===true)
   fail('SIGNED_SOURCE_GRAPH_UNTRUSTED');
  seen.add(j.source_ref);
  const existing=completed.get(j.source_ref);
  let status,next;
  if(j.independent_source_proof_verified===false){
   if(existing)fail('SETTLED_ORIGINAL_NOT_MATCHED_TO_CURRENT_GRAPH');
   status='SOURCE_PROOF_PENDING_OTHER_AUTHORIZED_WORK_CONTINUES';
   next='VERIFY_EXACT_SOURCE_EVIDENCE';
   sourceProofPending++;
  }else if(existing){
   if(j.source_proof_sha256!==existing.source_proof_sha256||
      j.original_work_id!==existing.original_work_id||
      !PHASE_COMPLETED.has(j.phase))
    fail('SETTLED_ORIGINAL_NOT_MATCHED_TO_CURRENT_GRAPH');
   status='EXACT_ORIGINAL_INDEPENDENTLY_SETTLED_NO_REPLAY';
   next='DO_NOT_REEXECUTE';
  }else if(PHASE_COMPLETED.has(j.phase)){
   status='SETTLEMENT_REPORTED_BUT_INDEPENDENT_RECEIPT_UNAVAILABLE';
   next='RECONCILE_RECEIPT_BEFORE_FURTHER_EFFECT';
   verificationPending++;
  }else if(j.original_kind==='SOURCE_REVIEW_NOT_YET_AN_EXECUTABLE_ORIGINAL'||
            j.original_work_id==null){
   status='SOURCE_VALIDATED_ORIGINAL_JOB_NOT_QUALIFIED';
   next='INDEPENDENTLY_VALIDATE_DISTINCT_ORIGINAL_SCOPE';
   needsQualification++;
  }else if(j.original_kind==='REAL_REGISTERED_BUSINESS_ORIGINAL'){
   if(!isCanonicalConnectorSourceRef(j.source_ref)||!WORK.test(j.original_work_id||'')||
      !['APPROVED_ONE_USE_NOT_EXECUTED','PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'].includes(j.phase))
    fail('SIGNED_SOURCE_GRAPH_UNTRUSTED');
   status='REGISTERED_BUSINESS_ORIGINAL_REQUIRES_CANONICAL_PROVIDER_GATE';
   next=j.phase==='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'?
    'RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY':'RECHECK_REGISTERED_BUSINESS_ORIGINAL_QUALIFICATION_NO_REPLAY';
   existingUnfinished++;
  }else if(j.original_kind==='REAL_COMMIT_REFERENCE_TRIAGE_ORIGINAL'){
   status=j.phase==='EVIDENCE_VERIFIED'?
    'INDEPENDENT_COMMIT_TRIAGE_EVIDENCE_RECORDED_AWAITING_DISPOSITION':
    'EXACT_COMMIT_TRIAGE_ORIGINAL_AWAITING_INDEPENDENT_READBACK';
   next=j.phase==='EVIDENCE_VERIFIED'?
    'DO_NOT_SETTLE_BEFORE_INDEPENDENT_TRIAGE_DISPOSITION':
    'READ_CURRENT_COMMIT_AND_RECORD_EVIDENCE_ONCE';
   if(j.phase==='EVIDENCE_VERIFIED')verificationPending++;
   else existingUnfinished++;
  }else if(OWNER_REVIEW.has(j.phase)){
   status='EXACT_EXISTING_ORIGINAL_REQUIRES_OWNER_UPGRADE_REVIEW';
   next='SHOW_VERIFIED_ARTIFACT_IN_EXISTING_CHAT_ONLY';
   approvalPending++;
  }else{
   if(!WORK.test(j.original_work_id||''))
    fail('EXISTING_ORIGINAL_ID_MALFORMED');
   status='EXISTING_ORIGINAL_FOR_GOVERNED_CONTINUATION';
   next='USE_CURRENT_TRUSTED_WORKER_PREWAKE_AND_ATOMIC_CLAIM';
   existingUnfinished++;
  }
  proposals.push(Object.freeze({
   source_ref:j.source_ref,
   source_step_index:j.source_step_index,
   status,next_action:next,
   original_work_id:j.original_work_id||null,
   independently_verified_final_receipt_ref:existing?.final_receipt_ref||null,
   creates_job:false,claim_consumed:false,
   approved_installation:false,production_changed:false
  }));
 }
 if(completed.size>seen.size||
  [...completed.keys()].some(x=>!seen.has(x))||
  mixedReceipts.completed_original_receipts.length+
    mixedReceipts.source_items_without_verified_final_receipt.length!==seen.size||
  mixedReceipts.source_items_without_verified_final_receipt.some(x=>
   !seen.has(x)||completed.has(x)))
  fail('FROZEN_SOURCE_SCOPE_AND_FINAL_RECEIPTS_DIVERGED');
 const settled=completed.size;
 const code=needsQualification?
  'AUTO_TRIAGE_'+settled+'_SETTLED_'+needsQualification+'_NEED_QUALIFICATION':
  approvalPending?
  'AUTO_TRIAGE_'+settled+'_SETTLED_'+approvalPending+'_NEED_OWNER_UPGRADE_REVIEW':
  existingUnfinished?
  'AUTO_TRIAGE_'+settled+'_SETTLED_'+existingUnfinished+'_ORIGINALS_READY_TO_RECHECK':
  verificationPending?
  'AUTO_TRIAGE_'+settled+'_SETTLED_'+verificationPending+'_RECEIPTS_TO_VERIFY':
  sourceProofPending?
  'AUTO_TRIAGE_'+settled+'_SETTLED_'+sourceProofPending+'_SOURCE_PROOFS_PENDING':
  'AUTO_TRIAGE_ALL_SOURCE_RECEIPTS_VERIFIED_WAIT_FOR_CLOSER';
 if(code.length>100||!/^[A-Z0-9_]+$/.test(code))fail('PULSE_CODE_INVALID');
 return Object.freeze({
  version:REALITY_AUTOMATIC_SHIFT_SUPERVISOR_VERSION,
  status:'AUTOMATIC_SOURCE_TRIAGE_RECONCILED_NO_NEW_AUTHORITY',
  shift_id:graph.shift_id,owner_id:graph.owner_id,
  selected_source_count:seen.size,
  independently_settled_originals:settled,
  sources_needing_distinct_qualification:needsQualification,
  sources_awaiting_independent_source_proof:sourceProofPending,
  existing_originals_to_continue:existingUnfinished,
  sources_awaiting_exact_owner_upgrade_approval:approvalPending,
  sources_awaiting_final_receipt_verification:verificationPending,
  next_worker_pulse_code:code,
  jobs:Object.freeze(proposals),
  automatically_started_job_count:0,
  original_job_admission_authorized_by_triage:false,
  install_approval_authorized_by_triage:false,
  shift_completed_by_triage:false,
  measured_roi_usd:null,
  read_only:true,production_changed:false
 });
}

// Same #185 supervisor, scoped to the original chosen by the existing
// signed route. This projection never chooses a different job or claims it.
export async function readExactSignedShiftSupervision({
 db, graph, signedScope, readCurrentContinuity, includeIntegratedIntake=false, call=shiftRpc, fetchImpl=fetch
}={}){
 const result=(status,more={})=>Object.freeze({status,...more,read_only:true,
  new_job_created:false,claim_consumed:false,execution_authorized:false,
  installation_authorized:false,production_changed:false});
 const held=()=>result('EXACT_SIGNED_SHIFT_SUPERVISION_UNAVAILABLE');
 const scope=signedScope;
 if(db?.strictSecrets!==true||graph?.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||
  graph.installation_authorized!==false||graph.production_changed!==false||
  !SHA.test(graph.plan_fingerprint||'')||
  scope?.schema!=='reality-canonical-approved-review-scope-v1'||
  scope.effect_type!=='READ_ONLY_INTERNAL_PR_REVIEW'||scope.canonical_claim_required!==true||
  scope.read_only!==true||scope.execution_authorized!==false||
  scope.original_job_completed!==false||scope.production_changed!==false||
  scope.owner_id!==graph.owner_id||scope.shift_id!==graph.shift_id||
  !WORK.test(scope.parent_original_work_id||'')||!UUID.test(scope.continuity_root_id||'')||
  !SHA.test(scope.continuity_head_sha256||'')||!Number.isSafeInteger(scope.revision)||scope.revision<1||
  !Array.isArray(graph.jobs)||graph.jobs.filter(j=>
   j.original_work_id===scope.parent_original_work_id&&j.source_ref===scope.source_ref).length!==1||
  typeof readCurrentContinuity!=='function')return held();
 try{
  const args={p_owner_id:scope.owner_id};
  const options={fetchImpl,timeoutMs:3000};
  const [shiftRead,prRead,repairRead]=await Promise.all([
   call(db,'reality_read_owner_employee_shifts_v1',args,options),
   call(db,'reality_read_owner_riley_pr_review_v1',args,options),
   call(db,'reality_read_owner_riley_repair_original_v1',args,options)]);
  const eligible=assertShiftReadback(shiftRead).shifts.filter(x=>x.shift_id===scope.shift_id&&
   x.plan_fingerprint===graph.plan_fingerprint&&['AWAITING_EXACT_ORIGINAL_WORK','RUNNING'].includes(x.status)&&
   x.planned_end_at==='infinity');
  if(eligible.length!==1)return held();
  const mixed=reconcileRealityMixedShiftReceipts(eligible[0],{prReadback:prRead,repairReadback:repairRead,unifiedGraph:graph});
  const projected=projectRealityAutomaticShiftSupervisor(graph,mixed);
  let integrated=null;
  if(includeIntegratedIntake===true){
   try{
    const [weekly,capabilityFeed]=await Promise.all([
     call(db,'reality_read_owner_shift_weekly_backlog_v1',{...args,p_shift_id:scope.shift_id},options),
     call(db,'reality_read_owner_capability_gap_feed_v1',args,options)]);
    const same=projectRealityExistingShiftIntegratedIntake({graph,supervisor:projected,weekly,capabilityFeed});
    // Inventory is an observation, not a dispatch or a worker outcome pulse.
    integrated=Object.freeze({status:same.status,shift_id:scope.shift_id,
     next_worker_pulse_code:same.next_worker_pulse_code,read_only:true,
     original_jobs_created:false,original_jobs_started:false,installation_authorized:false});
   }catch{ /* Missing optional inventory does not change exact original supervision. */ }
  }
  const current=(await readCurrentContinuity()).shared_continuity_guard;
  if(current?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
   current.owner_id!==scope.owner_id||current.shift_id!==scope.shift_id||
   current.continuity_root_id!==scope.continuity_root_id||current.continuity_head_sha256!==scope.continuity_head_sha256||
   current.revision!==scope.revision||current.execution_authorized!==false||current.original_job_completed!==false)
   return held();
  const exact=projected.jobs.find(j=>j.original_work_id===scope.parent_original_work_id&&j.source_ref===scope.source_ref);
  if(!exact)return held();
  return result('EXACT_SIGNED_SHIFT_SUPERVISION_READ_ONLY',{
   original_work_id:exact.original_work_id,source_ref:exact.source_ref,
   direction:exact.next_action,source_status:exact.status,
   independently_verified_final_receipt_ref:exact.independently_verified_final_receipt_ref,
   ...(integrated?{integrated_intake:integrated}:{})
  });
 }catch{return held();}
}
