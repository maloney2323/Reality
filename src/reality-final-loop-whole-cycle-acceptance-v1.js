// One read-only acceptance verdict for the SAME Reality Final Loop Engine.
// NOT a controller, scheduler, owner authorization, verifier or settlement.
// Consumes independent Continuity/authority/outcome readbacks after each wake.
export const WHOLE_CYCLE_ACCEPTANCE_VERSION='reality-final-loop-whole-cycle-acceptance-v1';
const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const HASH=/^sha256:[a-f0-9]{64}$/;
const WORK=/^work:[a-f0-9]{32}$/;
const PR=/^https:\/\/github\.com\/[a-z0-9_.-]+\/[a-z0-9_.-]+\/pull\/[1-9]\d*$/i;
const CONNECTOR=/^connector:[a-z][a-z0-9_-]{2,63}:[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const base=Object.freeze({
 schema:WHOLE_CYCLE_ACCEPTANCE_VERSION,read_only:true,
 full_cycle_accepted:false,owner_approval_granted_by_evaluator:false,
 authority_extended:false,model_execution_authorized:false,
 original_job_completed_by_evaluator:false,production_changed:false,
 new_job_created:false,new_shift_started:false
});
const result=(status,extra={})=>Object.freeze({...base,status,...extra});
const stage=(name,status,verified=false)=>Object.freeze({name,status,verified});
// The existing event-triggered signed CI verifier already records an independent
// source-bound effect. Join its result to the SAME canonical post-action
// Continuity readback; a wake, queue acknowledgement, or technical-only
// recovery artifact cannot stand in for an executed original continuation.
export function reconcileVerifiedFinalLoopContinuation({graph,trigger,caseCi,continuityReturn}={}){
 const g=continuityReturn?.shared_continuity_guard;
 const t=trigger,r=caseCi;
 if(graph?.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||
  !UUID.test(graph.owner_id||'')||!UUID.test(graph.shift_id||'')||
  t?.status!=='FINAL_LOOP_GOVERNED_TRIGGER_EXISTING_CASE_VERIFIER_READY'||
  t.dispatch_permitted!==true||t.execution_authorized_by_trigger!==false||
  t.next_action!=='VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC'||
  t.owner_id!==graph.owner_id||t.shift_id!==graph.shift_id||
  !UUID.test(t.event_id||'')||!WORK.test(t.original_work_id||'')||
  !PR.test(t.source_ref||'')||!UUID.test(t.continuity_root_id||'')||
  !HASH.test(t.continuity_head_sha256||'')||
  !Number.isSafeInteger(t.continuity_revision)||t.continuity_revision<1||
  t.resume_event?.event_id!==t.event_id||t.resume_event?.source_ref!==t.source_ref||
  r?.status!=='EXACT_SIGNED_MAINTENANCE_SOURCE_CI_RED_GREEN_INDEPENDENTLY_ATTESTED'||
  r.shift_id!==t.shift_id||r.resume_event_id!==t.event_id||r.source_ref!==t.source_ref||
  !HASH.test(r.case_specific_ci_receipt_sha256||'')||
  r.case_specific_frozen_red_attested!==true||r.code_regression_green_verified!==true||
  r.repair_executed!==false||r.repair_installed!==false||
  r.original_job_completed!==false||r.installation_authorized!==false||
  r.production_changed!==false||r.new_shift_started!==false||
  g?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
  g.owner_id!==t.owner_id||g.shift_id!==t.shift_id||
  g.continuity_root_id!==t.continuity_root_id||
  g.continuity_head_sha256!==t.continuity_head_sha256||
  g.revision!==t.continuity_revision||
  continuityReturn.owner_id!==t.owner_id||continuityReturn.shift_id!==t.shift_id||
  g.read_only!==true||g.execution_authorized!==false||
  !Array.isArray(g.handoffs)||!Array.isArray(graph.jobs))return null;
 const jobs=graph.jobs.filter(j=>j.original_work_id===t.original_work_id&&
  j.source_ref===t.source_ref&&j.independent_source_proof_verified===true);
 const matches=g.handoffs.filter(h=>h.original_work_id===t.original_work_id&&
  h.source_ref===t.source_ref&&h.continuity_identity_verified===true&&
  h.qualifier_digest_verified===true&&h.independent_internal_ci_verified===true&&
  h.internal_maintenance_verifier_receipt_sha256===r.case_specific_ci_receipt_sha256);
 if(jobs.length!==1||matches.length!==1)return null;
 return Object.freeze({
  status:'FINAL_LOOP_INDEPENDENT_NEXT_ACTION_EXECUTED_AND_VERIFIED',
  owner_id:t.owner_id,shift_id:t.shift_id,original_work_id:t.original_work_id,
  source_ref:t.source_ref,continuity_root_id:t.continuity_root_id,
  resume_event_id:t.event_id,independent_resume_receipt_sha256:r.case_specific_ci_receipt_sha256,
  independent_resume_receipt_verified:true,execution_authorized:false,
  original_job_completed:false,production_changed:false
 });
}
export function evaluateRealityWholeCycleAcceptance({
 graph,ingress,continuityReturn,ownerPackets,recovery,
 parentReturn,verifiedContinuation,universeFeedback=null
}={}){
 if(graph?.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||
  !UUID.test(graph.owner_id||'')||!UUID.test(graph.shift_id||'')||
  !HASH.test(graph.plan_fingerprint||'')||
  !Array.isArray(graph.jobs)||graph.jobs.length<1||
  graph.jobs.length>25||graph.production_changed!==false||
  ingress?.status!=='FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING'||
  continuityReturn?.status!=='FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING'||
  ingress.owner_id!==graph.owner_id||
  continuityReturn.owner_id!==graph.owner_id||
  ingress.shift_id!==graph.shift_id||
  continuityReturn.shift_id!==graph.shift_id||
  ingress.shared_continuity_guard?.status!==
   'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
  continuityReturn.shared_continuity_guard?.status!==
   'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
  !UUID.test(ingress.shared_continuity_guard.continuity_root_id||'')||
  ingress.shared_continuity_guard.continuity_root_id!==
   continuityReturn.shared_continuity_guard.continuity_root_id||
  !HASH.test(continuityReturn.continuity_head_sha256||'')||
  !Number.isSafeInteger(ingress.revision)||
  !Number.isSafeInteger(continuityReturn.revision)||
  continuityReturn.revision<ingress.revision||
  continuityReturn.shared_continuity_guard.continuity_head_sha256!==
   continuityReturn.continuity_head_sha256||
  continuityReturn.shared_continuity_guard.revision!==continuityReturn.revision||
  !Array.isArray(continuityReturn.shared_continuity_guard.handoffs)||
  continuationIsUntrusted(verifiedContinuation))
  return result('FULL_CYCLE_INDEPENDENT_CONTINUITY_PROOF_UNVERIFIED',{
   next_governed_action:'VERIFY_SAME_ORIGINAL_CONTINUITY_AND_INDEPENDENT_RETURN'
  });

 const handoffs=continuityReturn.shared_continuity_guard.handoffs;
 const originals=graph.jobs.filter(j=>WORK.test(j.original_work_id||'')&&
  PR.test(j.source_ref||'')&&j.independent_source_proof_verified===true);
 const connectors=graph.jobs.filter(j=>WORK.test(j.original_work_id||'')&&
  j.original_kind==='REAL_REGISTERED_BUSINESS_ORIGINAL'&&CONNECTOR.test(j.source_ref||'')&&
  j.independent_source_proof_verified===true);
 if(originals.length+connectors.length<1||originals.length+connectors.length>10)
  return result('FULL_CYCLE_NO_INDEPENDENTLY_QUALIFIED_ORIGINAL',{
   next_governed_action:'QUALIFY_REAL_ORIGINAL_WITH_INDEPENDENT_SOURCE_PROOF'
  });
 if(originals.length>0&&(ownerPackets?.status!=='FINAL_LOOP_OWNER_EXACT_CHILD_APPROVALS_READ_ONLY'||
  ownerPackets.read_only!==true||
  ownerPackets.execution_authorized!==false||
  ownerPackets.owner_id!==graph.owner_id||
  ownerPackets.shift_id!==graph.shift_id||
  !Array.isArray(ownerPackets.packets)||ownerPackets.packets.length>25))
  return result('FULL_CYCLE_OWNER_PACKET_INDEPENDENT_READBACK_UNAVAILABLE',{
   next_governed_action:'RETRY_EXISTING_OWNER_PACKET_READBACK',
   continuity_revision:continuityReturn.revision
  });
 if(recovery?.original_job_completed!==false||
    recovery?.recovery_verified!==false||
    recovery?.owner_approval_granted!==false)
  return result('FULL_CYCLE_RECOVERY_SELF_CERTIFICATION_REJECTED');
 const reports=[];
 for(const j of originals){
  const hs=handoffs.filter(h=>h.source_ref===j.source_ref&&
   h.original_work_id===j.original_work_id);
  if(hs.length!==1||hs[0].continuity_identity_verified!==true||
   hs[0].qualifier_digest_verified!==true)
    return result('FULL_CYCLE_ORIGINAL_CONTINUITY_IDENTITY_FAILED');
  const h=hs[0];
  const packets=ownerPackets.packets.filter(p=>p.source_ref===j.source_ref&&
   p.parent_original_work_id===j.original_work_id);
  if(packets.length>1)return result('FULL_CYCLE_DUPLICATE_OWNER_APPROVAL_PACKET');
  const p=packets[0]||null;
  if(p&&(!UUID.test(p.packet_id||'')||
   !HASH.test(p.approval_fingerprint||'')||
   !HASH.test(p.acceptance_contract_sha256||'')||
   !HASH.test(p.source_manifest_sha256||'')||
   p.effect_type!=='READ_ONLY_INTERNAL_PR_REVIEW'||
   !Number.isSafeInteger(p.file_count)||p.file_count<1||
   p.approved!==Boolean(p.state==='APPROVED_ONCE')||
   p.original_job_completed!==false))
    return result('FULL_CYCLE_OWNER_PACKET_OR_EFFECT_UNVERIFIED');
  const approved=p?.state==='APPROVED_ONCE'&&p.approved===true;
  const final=h.independent_original_outcome_verified===true;
  const settled=h.universe_return_verified===true;
  const admission=h.original_claim_admitted===true;
  const resumed=verifiedContinuation?.status===
     'FINAL_LOOP_INDEPENDENT_NEXT_ACTION_EXECUTED_AND_VERIFIED'&&
   verifiedContinuation.shift_id===graph.shift_id&&
   verifiedContinuation.owner_id===graph.owner_id&&
   verifiedContinuation.original_work_id===j.original_work_id&&
   verifiedContinuation.source_ref===j.source_ref&&
   verifiedContinuation.independent_resume_receipt_verified===true&&
   verifiedContinuation.continuity_root_id===
    continuityReturn.shared_continuity_guard.continuity_root_id;
  const internalCI=h.independent_internal_ci_verified===true;
  const gates=Array.isArray(h.unresolved_proof_gates)?h.unresolved_proof_gates:[];
  const businessAuthorityMissing=gates.includes('BUSINESS_ORIGINAL_WARRANT_MISMATCH');
  const authorityAction=businessAuthorityMissing?
   'VERIFY_EXISTING_ORIGINAL_WARRANT_NO_SILENT_SCOPE_EXPANSION':null;
  const statuses=[
   stage('Original source and goal','VERIFIED',true),
   stage('Continuity and independent verifier','VERIFIED',true),
   stage('Exact owner approval',approved?'APPROVED':p?'PENDING_OWNER':'PREPARE_PACKET',approved),
   stage('Internal frozen-case CI',internalCI?'INDEPENDENTLY_VERIFIED':'RECOVER_WITHIN_EXISTING_WARRANT',internalCI),
   stage('Governed original admission',admission?'ADMITTED':'AWAITING_AUTHORITY_AND_CAPACITY',admission),
   stage('Independent original outcome',final?'VERIFIED':'NOT_VERIFIED',final),
   stage('Universe return to same original',settled?'VERIFIED':'NOT_VERIFIED',settled),
   stage('Automatic next authorized action',resumed?'INDEPENDENTLY_VERIFIED':'NOT_VERIFIED',resumed)
  ];
  const status=resumed&&settled&&final&&admission&&approved&&internalCI&&!businessAuthorityMissing?
    'FULL_CYCLE_INDEPENDENTLY_ACCEPTED':
    !p?'FULL_CYCLE_SELF_RECOVERY_PREPARE_EXACT_OWNER_PACKET':
    !approved?'FULL_CYCLE_OWNER_APPROVAL_REQUIRED_AND_INTERNAL_CI_PENDING':
    businessAuthorityMissing?'FULL_CYCLE_EXACT_BUSINESS_AUTHORITY_RECONCILIATION_REQUIRED':
    !internalCI?'FULL_CYCLE_SELF_RECOVERY_INDEPENDENT_INTERNAL_CI_REQUIRED':
    !admission?'FULL_CYCLE_GOVERNED_ORIGINAL_ADMISSION_REQUIRED':
    !final?'FULL_CYCLE_ORIGINAL_OUTCOME_VERIFICATION_REQUIRED':
    !settled?'FULL_CYCLE_UNIVERSE_RECONCILIATION_REQUIRED':
    'FULL_CYCLE_INDEPENDENT_NEXT_ACTION_REQUIRED';
  reports.push(Object.freeze({
   source_ref:j.source_ref,original_work_id:j.original_work_id,
   status,stages:Object.freeze(statuses),owner_packet_id:p?.packet_id??null,
   exact_owner_approval_required:!approved,
   business_original_authority_missing:businessAuthorityMissing,
   next_authority_action:authorityAction,
   internal_ci_evidence_missing:!internalCI,
   next_recovery_action:!internalCI?
    'VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC':null,
   next_governed_action:!p?'PREPARE_FINAL_LOOP_CHILD_OWNER_PACKET':
    !approved?'PRESENT_EXACT_OWNER_PACKET_IN_REALITY_CHAT':
    businessAuthorityMissing?authorityAction:
    !internalCI?'RESUME_REGISTERED_SIGNED_MAINTENANCE_CI_VERIFIER':
    !admission?'VERIFY_ISOLATED_ONE_USE_CHILD_EXECUTION_CLAIM':
    !final?'REQUIRE_INDEPENDENT_ORIGINAL_OUTCOME':
    !settled?'RECONCILE_VERIFIED_UNIVERSE_PARENT_TO_ORIGINAL':
    !resumed?'RESUME_NEXT_AUTHORIZED_ACTION_WITH_SIGNED_VERIFIER_RECEIPT':
    'FULL_CYCLE_ACCEPTED',
   full_cycle_accepted:!businessAuthorityMissing&&statuses.every(s=>s.verified),
   owner_approval_granted_by_evaluator:false
  }));
 }
 // Connector settlement must use the same current guard and receipt as
 // Universe feedback, never the PR publication/CI evidence contract.
 for(const j of connectors){
  const hs=handoffs.filter(h=>h.original_work_id===j.original_work_id&&h.source_ref===j.source_ref);
  const h=hs.length===1?hs[0]:null,p=h?.provider_terminal_receipt,r=p?.receipt;
  const bound=h?.continuity_identity_verified===true&&h.qualifier_digest_verified===true;
  const terminal=bound&&h.original_claim_admitted===true&&h.independent_original_outcome_verified===true&&h.universe_return_verified===true&&
   p?.status==='INDEPENDENT_PROVIDER_ORIGINAL_SETTLEMENT_READ_BACK'&&p.read_only===true&&p.execution_authorized===false&&p.production_changed===false&&
   p.original_job_completed===true&&p.independent_original_outcome_verified===true&&p.universe_return_verified===true&&
   HASH.test(p.receipt_sha256||'')&&HASH.test(p.return_head_sha256||'')&&r?.schema==='reality-provider-neutral-original-settlement-v1'&&
   r.owner_id===graph.owner_id&&r.shift_id===graph.shift_id&&r.original_work_id===j.original_work_id&&r.source_ref===j.source_ref&&
   r.continuity_root_id===continuityReturn.shared_continuity_guard.continuity_root_id&&Number.isSafeInteger(r.prior_revision)&&r.prior_revision<continuityReturn.revision&&
   UUID.test(r.receipt_id||'')&&UUID.test(r.universe_event_id||'')&&HASH.test(r.acceptance_contract_sha256||'')&&
   HASH.test(r.source_proof_sha256||'')&&r.source_proof_sha256===j.source_proof_sha256&&r.verified_effect_count===1&&
   UUID.test(r.independent_verifier_worker_run_id||'')&&UUID.test(r.publisher_worker_run_id||'')&&r.independent_verifier_worker_run_id!==r.publisher_worker_run_id&&
   r.execution_authorized===false&&r.production_changed===false;
  const f=universeFeedback;
  const returned=terminal&&f?.status==='FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY'&&
   f.owner_id===graph.owner_id&&f.shift_id===graph.shift_id&&f.continuity_root_id===r.continuity_root_id&&
   f.continuity_head_sha256===continuityReturn.continuity_head_sha256&&f.revision===continuityReturn.revision&&
   f.shared_continuity_guard_crosschecked===true&&f.read_only===true&&f.execution_authorized===false&&
   Array.isArray(f.observations)&&f.observations.filter(o=>o.original_work_id===j.original_work_id&&o.source_ref===j.source_ref&&
    o.original_job_completed===true&&o.independent_original_settlement_verified===true&&o.execution_authorized===false&&
    o.verified_experience?.parent_settlement_receipt_id===r.receipt_id&&o.verified_experience?.source_outcome_event_id===r.universe_event_id&&
    o.verified_experience?.learning_status==='RECORDED'&&o.verified_experience?.policy_mutation_authorized===false).length===1;
  // Existing PR continuation receipts attest CI, not a subsequent provider
  // action informed by this receipt. Do not pass that missing proof.
  const stages=[stage('Original source and goal',bound?'VERIFIED':'NOT_VERIFIED',bound),
   stage('Continuity and independent verifier',bound?'VERIFIED':'NOT_VERIFIED',bound),
   stage('Original acceptance and independent outcome',terminal?'VERIFIED':'CANONICAL_PROVIDER_SETTLEMENT_READBACK_REQUIRED',terminal===true),
   stage('Universe return and verified experience',returned?'VERIFIED':'CANONICAL_PROVIDER_RETURN_READBACK_REQUIRED',returned===true),
   stage('Subsequent operation using verified experience','INDEPENDENT_LEARNING_AND_CONTINUATION_REQUIRED')];
  reports.push(Object.freeze({source_ref:j.source_ref,original_work_id:j.original_work_id,
   status:returned?'FULL_CYCLE_PROVIDER_VERIFIED_EXPERIENCE_CONTINUATION_REQUIRED':
    terminal?'FULL_CYCLE_PROVIDER_UNIVERSE_FEEDBACK_REQUIRED':'FULL_CYCLE_PROVIDER_ORIGINAL_REQUIRES_INDEPENDENT_TERMINAL_READBACK',
   stages:Object.freeze(stages),full_cycle_accepted:false,owner_approval_granted_by_evaluator:false,
   next_governed_action:returned?'VERIFY_NEXT_OPERATION_USING_VERIFIED_EXPERIENCE':terminal?'RECONCILE_VERIFIED_PROVIDER_OUTCOME_TO_UNIVERSE':
    bound?(h.next_qualified_action||'READ_INDEPENDENT_PROVIDER_ORIGINAL_SETTLEMENT_NO_REPLAY'):'VERIFY_SAME_ORIGINAL_CONTINUITY_AND_INDEPENDENT_RETURN'}));
 }
 const allAccepted=reports.every(r=>r.full_cycle_accepted===true);
 // Do not quietly exclude another source selected by the original shift.
 const unadmitted=graph.jobs.filter(j=>j.original_work_id===null).length;
 // This evaluator proves PR-review originals only. Never silently omit an
 // admitted non-PR business or engineering original from a whole-shift verdict.
 const unassessed=graph.jobs.filter(j=>j.original_work_id!==null&&!originals.includes(j)&&!connectors.includes(j)).length;
 const coverageComplete=unadmitted===0&&unassessed===0&&reports.length===graph.jobs.length;
 return result(allAccepted&&coverageComplete?
  'FULL_CYCLE_INDEPENDENT_ACCEPTANCE_PASS':
  'FULL_CYCLE_ACCEPTANCE_OPEN_WITH_EXACT_BLOCKERS',{
   owner_id:graph.owner_id,shift_id:graph.shift_id,
   continuity_root_id:continuityReturn.shared_continuity_guard.continuity_root_id,
   continuity_revision:continuityReturn.revision,
   original_count:originals.length+connectors.length,
   unadmitted_source_count:unadmitted,
   unassessed_original_count:unassessed,
   original_reports:Object.freeze(reports),
   full_cycle_accepted:allAccepted&&coverageComplete,
   next_governed_action:reports.find(r=>!r.full_cycle_accepted)?
    reports.find(r=>!r.full_cycle_accepted).next_governed_action:
    unadmitted>0?'QUALIFY_NEXT_UNADMITTED_SOURCE':
    unassessed>0?'VERIFY_UNASSESSED_ORIGINAL_WITH_REGISTERED_INDEPENDENT_OUTCOME_ADAPTER':'FULL_CYCLE_ACCEPTED'
  });
}
function continuationIsUntrusted(c){
 if(c===undefined||c===null)return false;
 if(typeof c!=='object'||Array.isArray(c))return true;
 return c.execution_authorized===true||c.owner_approval_granted_by_evaluator===true;
}
