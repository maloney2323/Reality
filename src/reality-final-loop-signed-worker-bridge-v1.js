import {projectExactPreparedCaseCiAdmissionHold} from './reality-signed-maintenance-case-ci-live-verifier-v1.js';
// Signed-worker integration for Reality's EXISTING unified shift controller.
// This is a feature-gated SHADOW readback until the canonical service-only
// proof-envelope RPC and atomic transition writer are independently installed.
// Nothing here invokes a model, claims work, writes to the ledger, or settles.
import {shiftRpc} from './reality-governed-shift-boundary-v1.js';
import {inspectOperationalSignalReturn} from './reality-governed-fragmented-signal-cleaner-v0.1.js';
import {projectRealityFinalLoopTimeHorizon}
 from './reality-final-loop-time-horizon-v1.js';
import {verifyFinalLoopCanonicalContinuityHandoff,
 derivePendingFinalLoopSourceDecisions}
 from './reality-final-loop-canonical-handoff-v1.js';
import {
 assertRealityUnifiedShiftGraph,evaluateRealityFinalLoopEngine
} from './reality-shift-unified-execution-controller-v1.js';

const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const HASH=/^sha256:[a-f0-9]{64}$/;
const safe=(status,details={})=>Object.freeze({
 schema:'reality-final-loop-signed-worker-bridge-v1',
 status,...details,read_only:true,shadow_mode:true,
 transition_committed:false,executor_invoked:false,
 release_activated:false,owner_approval_granted:false,
 original_job_completed:false,shift_completed:false,
 installation_authorized:false,production_changed:false,
 provider_effect_replayed:false,new_shift_started:false
});
const identity=graph=>graph?.jobs?.map(item=>[
 item.source_ref,item.original_work_id,item.source_proof_sha256
]);
// Consume the Canonical Final Loop reader's source-bound qualifier handoff.
// A qualified diagnosis describes an unresolved obligation; it never issues a
// registered capability lease, grants authority, or certifies an outcome.
function verifyCanonicalQualificationHandoffs(proof,graph){
 const items=proof?.governed_qualification_handoffs;
 if(items===undefined)return Object.freeze([]);
 if(!Array.isArray(items)||items.length>graph.jobs.length)return null;
 const seen=new Set(),out=[];
 for(const h of items){
  if(!h||typeof h!=='object'||Array.isArray(h)||
     !/^work:[a-f0-9]{32}$/.test(h.original_work_id||'')||
     !HASH.test(h.qualifier_receipt_sha256||'')||
     !/^[A-Z][A-Z0-9_]{5,120}$/.test(h.qualifier_next_action||'')||
     !Number.isFinite(Date.parse(h.qualifier_checked_at||''))||
     !Number.isInteger(h.source_step_index)||h.source_step_index<1||
     !['SUSPEND','RECOVER'].includes(h.proposed_transition)||
     (h.proposed_transition==='RECOVER'&&
       h.recovery_authority_scope!=='INTERNAL_MAINTENANCE_ONLY')||
     (h.proposed_transition==='SUSPEND'&&
       h.recovery_authority_scope!=='NO_DISPATCH')||
     !['AUTHORITY_NOT_VERIFIED','BLOCKER_ATTESTATION_PENDING']
       .includes(h.reason_code)||
     h.diagnosis_consumable!==true||
     h.independent_source_proof_verified!==true||
     h.registered_capability_lease!==false||
     h.execution_authorized!==false||
     h.owner_approval_granted!==false||
     h.original_job_completed!==false||
     h.production_changed!==false||
     !Array.isArray(h.unresolved_proof_gates)||
     h.unresolved_proof_gates.length<1||
     h.unresolved_proof_gates.length>20||
     h.unresolved_proof_gates.some(x=>
      typeof x!=='string'||!/^[A-Z][A-Z0-9_]{3,99}$/.test(x)))
   return null;
  const exact=graph.jobs.filter(j=>
   j.source_ref===h.source_ref&&
   j.original_work_id===h.original_work_id&&
   j.source_step_index===h.source_step_index&&
   j.independent_source_proof_verified===true);
  const key=h.source_ref+'|'+h.original_work_id;
  if(exact.length!==1||seen.has(key))return null;
  seen.add(key);
  out.push(Object.freeze({
   source_ref:h.source_ref,original_work_id:h.original_work_id,
   source_step_index:h.source_step_index,
   qualifier_receipt_sha256:h.qualifier_receipt_sha256,
   qualifier_checked_at:h.qualifier_checked_at,
   next_qualified_action:h.qualifier_next_action,
   unresolved_proof_gates:Object.freeze([...h.unresolved_proof_gates]),
   decision:h.proposed_transition,reason_code:h.reason_code,
   recovery_authority_scope:h.recovery_authority_scope,
   registered_capability_lease:false,transition_committed:false,
   executor_invoked:false,execution_authorized:false,
   owner_approval_granted:false,original_job_completed:false
  }));
 }
 return Object.freeze(out);
}

// Reconcile the existing qualified/categorized handoff with the same independent
// Continuity readback. A settled original must not generate a stale qualifier
// or event wake. A frozen goal reference is evidence, not execution authority.
export function reconcileGuardedQualificationHandoffs({handoffs,guard,ownerId,shiftId,rootId,head,revision}={}){
 if(!Array.isArray(handoffs)||guard?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
    guard.owner_id!==ownerId||guard.shift_id!==shiftId||guard.continuity_root_id!==rootId||
    guard.continuity_head_sha256!==head||guard.revision!==revision||guard.read_only!==true||
    guard.execution_authorized!==false||guard.transition_committed!==false||!Array.isArray(guard.handoffs))return null;
 const terminal=new Set(),active=[];
 const exactKey=h=>h.source_ref+'|'+h.original_work_id;
 for(const h of guard.handoffs){
  if(h.continuity_identity_verified===true&&h.qualifier_digest_verified===true&&
     h.independent_original_outcome_verified===true&&h.universe_return_verified===true&&
     h.execution_authorized===false&&/^work:[a-f0-9]{32}$/.test(h.original_work_id||''))
   terminal.add(exactKey(h));
 }
 for(const h of handoffs){
  const matches=guard.handoffs.filter(x=>x.source_ref===h.source_ref&&x.original_work_id===h.original_work_id);
  if(matches.length!==1||matches[0].continuity_identity_verified!==true||
     matches[0].qualifier_digest_verified!==true||matches[0].execution_authorized!==false)return null;
  if(terminal.has(exactKey(h)))continue;
  const signal=inspectOperationalSignalReturn({guard,ownerId,shiftId,rootId,head,revision,
    sourceRef:h.source_ref,originalWorkId:h.original_work_id});
  active.push(Object.freeze({...h,
    original_goal_contract_reference:signal.original_goal_contract_reference??null,
    goal_lineage_status:signal.original_goal_contract_reference?'FROZEN_ORIGINAL_GOAL_REFERENCE_LINKED':'INDETERMINATE_MISSING_EVIDENCE',
    goal_alignment_independently_verified:false}));
 }
 return Object.freeze({handoffs:Object.freeze(active),
   settled_original_keys:Object.freeze([...terminal]),execution_authorized:false});
}

// Shared pure guard verifier: both read-only release inspection and the signed
// worker consume the same database contract. This does not simulate a wake.
// Reconstruct only what the shared guard has already verified. This view is
// not an action selector, scheduling authority, or proof of provider effect.
function recoverVerifiedOperationalPosition(h){
 const invocation=h.execution_spine_readback;
 const independentlySettled=h.independent_original_outcome_verified===true&&h.universe_return_verified===true&&
  h.terminal_ledger_reconciled===true;
 const outcomeUnknown=!independentlySettled&&(
  invocation?.status==='SIGNED_INVOCATION_EVIDENCE_RECONCILIATION_REQUIRED'||
  invocation?.observations?.some(o=>o.provider_outcome_unknown===true));
 const canonicalReturnNeeded=!independentlySettled&&!outcomeUnknown&&
  invocation?.status==='SIGNED_INVOCATION_OBSERVATIONS_READY_FOR_CANONICAL_RETURN';
 const terminalReturnNeeded=h.independent_original_outcome_verified===true&&!independentlySettled;
 const state=h.original_work_id===null?'SOURCE_NOT_ADMITTED':
  independentlySettled?'INDEPENDENTLY_SETTLED':
  terminalReturnNeeded?'VERIFIED_OUTCOME_AWAITING_UNIVERSE_RETURN':
  outcomeUnknown?'PROVIDER_OUTCOME_UNKNOWN':
  canonicalReturnNeeded?'OBSERVATION_AWAITING_LEDGER_RETURN':
  invocation?.status==='SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'?'OBSERVATION_RETURNED_ORIGINAL_OPEN':
  h.prepared_frozen_ci_admission?'PREPARED_TEST_AWAITING_INDEPENDENT_ADMISSION':
  h.independent_internal_ci_verified?'INDEPENDENT_CI_VERIFIED_ORIGINAL_OPEN':'OPEN_PENDING_PROOF';
 return Object.freeze({
  source_ref:h.source_ref,original_work_id:h.original_work_id,
  position:state,qualifier_receipt_sha256:h.qualifier_receipt_sha256,
  next_qualified_action:independentlySettled||outcomeUnknown||canonicalReturnNeeded||terminalReturnNeeded?
   null:h.next_qualified_action??null,
  unresolved_proof_gates:h.unresolved_proof_gates,
  original_obligation_open:!!h.original_work_id&&!independentlySettled,
  independent_original_outcome_verified:h.independent_original_outcome_verified,
  learning_application_verified:independentlySettled&&h.verified_learning_application!=null,
  independent_ci_receipt_sha256:h.internal_maintenance_verifier_receipt_sha256??null,
  canonical_invocation_return_event_id:invocation?.canonical_return_committed===true?invocation.canonical_return_event_id:null,
  reconcile_before_new_attempt:outcomeUnknown||canonicalReturnNeeded||terminalReturnNeeded,
  read_only:true,execution_authorized:false,new_attempt_authorized:false,replay_authorized:false
 });
}

// Shared by the signed worker and the read-only owner projection after
// matching the current scope and obligation. Absence is not application.
// The owner and signed-worker views use the same exact provider proof checks.
export function validProviderTerminalHandoff({scope:p,shiftId,job:j,handoff:o}={}){
 const provider=o?.provider_terminal_receipt;
 if(!p||!j||!provider)return false;
 const r=provider.receipt;
 return !(j.original_kind!=='REAL_REGISTERED_BUSINESS_ORIGINAL'||provider.status!=='INDEPENDENT_PROVIDER_ORIGINAL_SETTLEMENT_READ_BACK'||
  provider.read_only!==true||provider.execution_authorized!==false||provider.production_changed!==false||
  provider.original_job_completed!==true||provider.independent_original_outcome_verified!==true||provider.universe_return_verified!==true||
  o.independent_original_outcome_verified!==true||o.universe_return_verified!==true||o.terminal_ledger_reconciled!==true||
  !HASH.test(provider.receipt_sha256||'')||!HASH.test(provider.return_head_sha256||'')||
  r?.schema!=='reality-provider-neutral-original-settlement-v1'||r.owner_id!==p.owner_id||r.shift_id!==shiftId||
  r.original_work_id!==j.original_work_id||r.source_ref!==j.source_ref||r.continuity_root_id!==p.continuity_root_id||
  !Number.isSafeInteger(r.prior_revision)||r.prior_revision>=p.revision||
  r.source_proof_sha256!==j.source_proof_sha256||r.qualifier_receipt_sha256!==o.qualifier_receipt_sha256||
  !UUID.test(r.receipt_id||'')||!UUID.test(r.universe_event_id||'')||
  !UUID.test(r.independent_verifier_worker_run_id||'')||!UUID.test(r.publisher_worker_run_id||'')||
  r.independent_verifier_worker_run_id===r.publisher_worker_run_id||!HASH.test(r.acceptance_contract_sha256||'')||
  r.verified_effect_count!==1||r.execution_authorized!==false||r.production_changed!==false);
}

export function finalLoopReturnConflict({scope:p,shiftId,job:j,handoff:o}){
 const learning=o.verified_learning_application??null;
 const terminalReturn=o.verified_terminal_return_application??null;
 const boundReturn=x=>x?.owner_id===p.owner_id&&x.shift_id===shiftId&&
  x.continuity_root_id===p.continuity_root_id&&x.continuity_head_sha256===p.continuity_head_sha256&&
  x.continuity_revision===p.revision&&x.original_work_id===j.original_work_id&&x.source_ref===j.source_ref&&
  x.qualification_receipt_sha256===o.qualifier_receipt_sha256&&
  o.independent_original_outcome_verified===true&&o.universe_return_verified===true&&
  x.next_action==='RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY'&&x.read_only===true&&x.execution_authorized===false;
 if(learning!==null&&(!boundReturn(learning)||
   learning.status!=='VERIFIED_UNIVERSE_RETURN_APPLIED_TO_NEXT_QUALIFICATION'||
   !UUID.test(learning.return_event_id||'')||!UUID.test(learning.source_outcome_event_id||'')||
   !UUID.test(learning.parent_settlement_receipt_id||'')||!/^[a-f0-9]{64}$/.test(learning.learning_delta_hash||'')||
   learning.policy_mutation_authorized!==false||learning.capability_improvement_measured!==false))
  return 'FINAL_LOOP_SHARED_CONTINUITY_LEARNING_RETURN_CONFLICT';
 if(terminalReturn!==null&&(!boundReturn(terminalReturn)||
   terminalReturn.status!=='VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION'||
   !UUID.test(terminalReturn.universe_return_event_id||'')||!UUID.test(terminalReturn.parent_settlement_receipt_id||'')||
   !UUID.test(terminalReturn.independent_verifier_worker_run_id||'')||
   !HASH.test(terminalReturn.return_lineage_sha256||'')||!HASH.test(terminalReturn.return_content_sha256||'')||
   terminalReturn.replay_authorized!==false||terminalReturn.production_changed!==false||o.terminal_ledger_reconciled!==true))
  return 'FINAL_LOOP_SHARED_CONTINUITY_TERMINAL_RETURN_CONFLICT';
 return null;
}

export function verifySharedFinalLoopContinuityGuard({g,p,graph,shiftId}={}){
 if(!p||!graph||!UUID.test(shiftId||'')||!Array.isArray(p.jobs)||!Array.isArray(graph.jobs)||
    p.owner_id!==graph.owner_id||p.shift_id!==shiftId||
    p.plan_fingerprint!==graph.plan_fingerprint||
    !UUID.test(p.continuity_root_id||'')||!HASH.test(p.continuity_head_sha256||'')||
    !HASH.test(p.frozen_shift_scope_sha256||'')||!Number.isSafeInteger(p.revision)||p.revision<1||
    p.jobs.length!==graph.jobs.length||p.jobs.some(j=>graph.jobs.filter(x=>x.source_ref===j.source_ref&&
     x.original_work_id===j.original_work_id&&x.source_proof_sha256===j.source_proof_sha256&&
     x.independent_source_proof_verified===j.independent_source_proof_verified).length!==1))
  return safe('FINAL_LOOP_SHARED_CONTINUITY_SCOPE_OR_PROOF_INVALID');
   if(g?.schema!=='reality-shared-cross-layer-continuity-handoff-v1'||
      !['FINAL_LOOP_SHARED_CONTINUITY_CHECKED','FINAL_LOOP_SHARED_CONTINUITY_HANDOFF_PROOF_GAP'].includes(g.status)||
      g.owner_id!==graph.owner_id||g.shift_id!==shiftId||
      g.continuity_root_id!==p.continuity_root_id||
      g.continuity_head_sha256!==p.continuity_head_sha256||
      g.frozen_shift_scope_sha256!==p.frozen_shift_scope_sha256||
      g.revision!==p.revision||
      !HASH.test(g.handoff_observation_sha256||'')||
      g.first_signal_anchor_verified!==true||
      g.worldline_parent_links_verified!==true||
      g.shift_scope_authority_event_present!==true||
      !Number.isSafeInteger(g.verified_evidence_event_count)||
      g.verified_evidence_event_count<1||

      g.read_only!==true||g.execution_authorized!==false||
      g.transition_committed!==false||g.executor_invoked!==false||
      g.installation_authorized!==false||
      g.original_job_completed!==false||g.production_changed!==false||
      g.no_new_executable_authority!==true||
      !Array.isArray(g.obligations)||
      g.obligations.length!==p.jobs.length)
    return safe('FINAL_LOOP_SHARED_CONTINUITY_SCOPE_OR_PROOF_INVALID');
   if(g.status==='FINAL_LOOP_SHARED_CONTINUITY_HANDOFF_PROOF_GAP'){
    // Preserve the exact hold even if the original still lacks lineage.
    // Never promote a gap to a verified or executable Continuity guard.
    const held=[];
    for(const j of p.jobs){
     const exact=g.obligations.filter(o=>o?.source_ref===j.source_ref&&o.original_work_id===j.original_work_id);
     if(exact.length!==1||exact[0].execution_permitted_by_handoff!==false)
      return safe('FINAL_LOOP_SHARED_CONTINUITY_SCOPE_OR_PROOF_INVALID');
     const proof=projectExactPreparedCaseCiAdmissionHold(exact[0].prepared_frozen_ci_admission,{
      owner_id:g.owner_id,shift_id:g.shift_id,continuity_root_id:g.continuity_root_id,
      continuity_head_sha256:g.continuity_head_sha256,continuity_revision:g.revision,
      source_ref:j.source_ref,original_work_id:j.original_work_id,source_proof_sha256:j.source_proof_sha256});
     if(proof)held.push(proof);
    }
    if(held.length===1)return safe(held[0].verified_assertion_return?
     'FINAL_LOOP_SHARED_CONTINUITY_PRIVATE_CI_QUALIFICATION_DUE':
     'FINAL_LOOP_SHARED_CONTINUITY_PREPARED_CI_ADMISSION_REQUIRED',{
      owner_id:g.owner_id,shift_id:g.shift_id,prepared_frozen_ci_admission:held[0],
      next_governed_action:held[0].verified_assertion_return?.next_qualified_action??held[0].next_qualified_action,
      execution_authorized:false,replay_authorized:false});
    return safe('FINAL_LOOP_SHARED_CONTINUITY_SCOPE_OR_PROOF_INVALID');
   }
   if(g.unverified_handoffs!==0)return safe('FINAL_LOOP_SHARED_CONTINUITY_SCOPE_OR_PROOF_INVALID');
   const verifiedHandoffs=[],observed=new Set();
   for(const j of p.jobs){
    const matches=g.obligations.filter(o=>
      o?.source_ref===j.source_ref&&
      o.original_work_id===j.original_work_id);
    if(matches.length!==1||observed.has(j.source_ref))
      return safe('FINAL_LOOP_SHARED_CONTINUITY_ORIGINAL_IDENTITY_MISMATCH');
    observed.add(j.source_ref);
    const o=matches[0];
    if(o.continuity_identity_verified!==true||
       o.execution_permitted_by_handoff!==false||
       o.source_proof_verified!==j.independent_source_proof_verified||
       o.universe_return_verified!==false&&
        o.independent_original_outcome_verified!==true||
       o.status==='INDEPENDENTLY_SETTLED_WITH_UNIVERSE'&&
        (o.universe_return_verified!==true||
         o.independent_original_outcome_verified!==true))
      return safe('FINAL_LOOP_SHARED_CONTINUITY_VERIFIER_OR_AUTHORITY_CONFLICT');
    if(j.original_work_id===null){
      if(o.status!=='SOURCE_NOT_ADMITTED'||
         o.execution_permitted_by_handoff!==false)
       return safe('FINAL_LOOP_SHARED_CONTINUITY_UNADMITTED_SOURCE_NOT_FENCED');
    }else if(!/^work:[a-f0-9]{32}$/.test(j.original_work_id)||
       o.qualifier_digest_verified!==true||       o.original_work_universe_event_verified!==true||

       !HASH.test(o.qualifier_receipt_sha256||'')||
       !Array.isArray(o.unresolved_proof_gates)||
       o.unresolved_proof_gates.length>20||
       o.unresolved_proof_gates.some(x=>typeof x!=='string'||
        !/^[A-Z][A-Z0-9_]{3,99}$/.test(x))||
       new Set(o.unresolved_proof_gates).size!==o.unresolved_proof_gates.length||
       o.executor_authorized_by_observation!==false||
       typeof o.original_claim_admitted!=='boolean'||
       typeof o.internal_maintenance_independent_frozen_ci_verified!=='boolean'||
       typeof o.independent_original_outcome_verified!=='boolean'||
       typeof o.universe_return_verified!=='boolean'||
       (o.internal_maintenance_independent_frozen_ci_verified&&
        !HASH.test(o.internal_maintenance_verifier_receipt_sha256||'')))
      return safe('FINAL_LOOP_SHARED_CONTINUITY_ORIGINAL_PROOF_NOT_VERIFIED');

    const executionReadback=o.execution_spine_readback??null;
    if(executionReadback!==null){
     const e=executionReadback;
     if(!['NO_FENCED_CHILD_INVOCATION_OBSERVED','SIGNED_INVOCATION_EVIDENCE_RECONCILIATION_REQUIRED',
       'SIGNED_INVOCATION_OBSERVATIONS_READY_FOR_CANONICAL_RETURN',
       'SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'].includes(e.status)||
      !Number.isSafeInteger(e.fenced_count)||e.fenced_count<0||e.fenced_count>63||
      !Number.isSafeInteger(e.signed_observation_count)||e.signed_observation_count<0||
      !Array.isArray(e.observations)||e.observations.length!==e.signed_observation_count||
      new Set(e.observations.map(x=>x?.invocation_id)).size!==e.observations.length||
      e.observations.some(x=>!/^work:[a-f0-9]{32}$/.test(x?.child_work_id||'')||
       !UUID.test(x.invocation_id||'')||!UUID.test(x.worker_run_id||'')||!UUID.test(x.event_id||'')||
       !HASH.test(x.scope_sha256||'')||!HASH.test(x.event_head_sha256||'')||
       !HASH.test(x.release_receipt_sha256||'')||!Number.isSafeInteger(x.event_revision)||x.event_revision<1||
       !/^[a-f0-9]{40}$/.test(x.release_sha||'')||
       !(x.worker_completed===true&&x.worker_failure_attested===undefined&&x.worker_terminal_status===undefined||
         x.worker_completed===false&&x.worker_terminal_status==='FAILED'&&
         x.worker_failure_attested===true&&x.provider_outcome_unknown===true&&
         x.worker_failure_stage==='EXACT_CLAIMED_REVIEW_CONTINUITY_RETURN_FENCE'&&
         x.model_artifact_recorded===false)||
       x.provider_outcome_verified!==false||x.replay_authorized!==false||
       typeof x.model_artifact_recorded!=='boolean')||
      e.canonical_return_committed!==(e.status==='SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN')||
      (e.canonical_return_committed&&(!UUID.test(e.canonical_return_event_id||'')||
       !HASH.test(e.canonical_return_head_sha256||'')||!HASH.test(e.observation_sha256||'')||
       e.fenced_count===0||e.fenced_count!==e.signed_observation_count))||
      e.execution_authorized!==false||
      e.provider_outcome_verified!==false||e.original_job_completed!==false||e.replay_authorized!==false||
      (e.status==='NO_FENCED_CHILD_INVOCATION_OBSERVED'&&(e.fenced_count!==0||e.signed_observation_count!==0))||
      (e.status==='SIGNED_INVOCATION_OBSERVATIONS_READY_FOR_CANONICAL_RETURN'&&
       (e.fenced_count===0||e.fenced_count!==e.signed_observation_count)))
      return safe('FINAL_LOOP_SHARED_CONTINUITY_EXECUTION_READBACK_CONFLICT');
    }
    const provider=o.provider_terminal_receipt??null;
    if(provider!==null){
     if(!validProviderTerminalHandoff({scope:p,shiftId,job:j,handoff:o}))
      return safe('FINAL_LOOP_SHARED_CONTINUITY_PROVIDER_SETTLEMENT_CONFLICT');
    }else if(j.original_kind==='REAL_REGISTERED_BUSINESS_ORIGINAL'&&(o.independent_original_outcome_verified===true||o.universe_return_verified===true))
     return safe('FINAL_LOOP_SHARED_CONTINUITY_PROVIDER_SETTLEMENT_REQUIRED');
    // Carry only the exact Spine proof supplied by the already verified
    // shared readback. Missing proof is not evidence of application.
    const exactGeneral=o.exact_general_terminal_receipt??null;
    if(exactGeneral!==null&&(exactGeneral.status!=='VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION'||
     exactGeneral.receipt_kind!=='INDEPENDENT_GENERAL_ORIGINAL_FINAL_RECEIPT'||
     exactGeneral.owner_id!==p.owner_id||exactGeneral.shift_id!==shiftId||exactGeneral.original_work_id!==j.original_work_id||
     exactGeneral.source_ref!==j.source_ref||exactGeneral.source_proof_sha256!==j.source_proof_sha256||
     exactGeneral.continuity_root_id!==p.continuity_root_id||exactGeneral.continuity_head_sha256!==p.continuity_head_sha256||
     exactGeneral.continuity_revision!==p.revision||!UUID.test(exactGeneral.final_receipt_id||'')||
     !UUID.test(exactGeneral.universe_return_event_id||'')||!HASH.test(exactGeneral.final_receipt_sha256||'')||
     exactGeneral.next_action!=='RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY'||
     exactGeneral.read_only!==true||exactGeneral.execution_authorized!==false||exactGeneral.replay_authorized!==false||
     exactGeneral.production_changed!==false||o.independent_original_outcome_verified!==true||o.universe_return_verified!==true||
     o.terminal_ledger_reconciled!==true))
     return safe('FINAL_LOOP_SHARED_CONTINUITY_EXACT_GENERAL_SETTLEMENT_CONFLICT');
    const learning=o.verified_learning_application??null;
    const terminalReturn=o.verified_terminal_return_application??null;
    const conflict=finalLoopReturnConflict({scope:p,shiftId,job:j,handoff:o});
    if(conflict)return safe(conflict);
    const preparedCiHold=projectExactPreparedCaseCiAdmissionHold(o.prepared_frozen_ci_admission,{
     owner_id:g.owner_id,shift_id:g.shift_id,continuity_root_id:g.continuity_root_id,
     continuity_head_sha256:g.continuity_head_sha256,continuity_revision:g.revision,
     source_ref:j.source_ref,original_work_id:j.original_work_id,source_proof_sha256:j.source_proof_sha256});
    if(o.prepared_frozen_ci_admission!=null&&(!preparedCiHold||o.internal_maintenance_independent_frozen_ci_verified===true))
     return safe('FINAL_LOOP_SHARED_CONTINUITY_PREPARED_CI_ADMISSION_SCOPE_CONFLICT');
    const verifiedHandoff=Object.freeze({
     source_ref:j.source_ref,original_work_id:j.original_work_id,
     ...(preparedCiHold?{prepared_frozen_ci_admission:preparedCiHold}:{}),
     status:o.status,continuity_identity_verified:true,
     qualifier_digest_verified:o.qualifier_digest_verified===true,
     // Preserve the independently checked diagnosis for the recovery policy.
     // Dropping these fields silently prevents a source-bound contract.
     qualifier_receipt_sha256:j.original_work_id===null?null:o.qualifier_receipt_sha256,
     next_qualified_action:j.original_work_id===null?null:o.next_qualified_action,
     unresolved_proof_gates:Object.freeze(j.original_work_id===null?[]:
      [...o.unresolved_proof_gates]),
     independent_internal_ci_verified:
      o.internal_maintenance_independent_frozen_ci_verified===true,
     internal_maintenance_verifier_receipt_sha256:
      o.internal_maintenance_independent_frozen_ci_verified===true?
       o.internal_maintenance_verifier_receipt_sha256:null,
     execution_spine_readback:executionReadback,
     source_proof_sha256:j.source_proof_sha256,
     original_signal_anchor:o.original_signal_anchor??null,
     ...(provider?{provider_terminal_receipt:provider}:{}),
     ...(exactGeneral?{exact_general_terminal_receipt:Object.freeze({...exactGeneral})}:{}),
     ...(learning?{verified_learning_application:Object.freeze({...learning})}:{}),
     ...(terminalReturn?{verified_terminal_return_application:Object.freeze({...terminalReturn})}:{}),
     original_claim_admitted:o.original_claim_admitted===true,
     independent_original_outcome_verified:
      o.independent_original_outcome_verified===true,
     universe_return_verified:o.universe_return_verified===true,
     terminal_ledger_reconciled:o.terminal_ledger_reconciled===true,
     execution_authorized:false,original_job_completed:false
    });
    verifiedHandoffs.push(Object.freeze({...verifiedHandoff,
     operational_position:recoverVerifiedOperationalPosition(verifiedHandoff)}));
   }
   return Object.freeze({
    status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',
    shift_id:shiftId,owner_id:graph.owner_id,
    continuity_root_id:p.continuity_root_id,
    continuity_head_sha256:p.continuity_head_sha256,
    revision:p.revision,
    observation_sha256:g.handoff_observation_sha256,
    shift_signal_anchor:g.shift_signal_anchor??null,
    handoffs:Object.freeze(verifiedHandoffs),
    operational_positions:Object.freeze(verifiedHandoffs.map(h=>h.operational_position)),
    read_only:true,execution_authorized:false,
    transition_committed:false,original_job_completed:false
   });
}

export async function inspectFinalLoopOnExistingSignedWorker({
 db,wake,graph,env=process.env,now=new Date().toISOString(),
 read=shiftRpc,fetchImpl=fetch
}={}){
 if(env.VERCEL_ENV!=='preview'||db?.strictSecrets!==true||
    db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF||
    wake?.status!=='SHIFT_WORKER_PULSE_DURABLY_RECORDED'||
    !UUID.test(wake.shift_id||'')||
    graph?.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||
    !UUID.test(graph.owner_id||'')||graph.shift_id!==wake.shift_id||
    !HASH.test(graph.plan_fingerprint||'')||
    graph.installation_authorized!==false||
    graph.production_changed!==false||
    typeof read!=='function')
  return safe('FINAL_LOOP_SIGNED_WORKER_OWNER_SCOPE_UNVERIFIED');
 if(env.REALITY_FINAL_LOOP_ENGINE_SHADOW_ENABLED!=='true')
  return safe('FINAL_LOOP_SHADOW_NOT_ENABLED',{
   owner_id:graph.owner_id,shift_id:graph.shift_id
  });
 let refreshed,refreshedRaw,proofEnvelope;
 try{
  // The shared controller's current native shift + original-job source
  // graph must be reread from the same service-only database. A UI request
  // or an LLM-proposed graph is not authoritative.
  refreshedRaw=await read(db,
   'reality_read_current_shift_execution_graph_v1',{},{
    fetchImpl,timeoutMs:6000
   });
  refreshed=assertRealityUnifiedShiftGraph(refreshedRaw,{
   expectedShiftId:wake.shift_id
  });
 }catch{
  return safe('FINAL_LOOP_SAME_SHIFT_PROVIDER_GRAPH_UNVERIFIED');
 }
 if(refreshed.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||
    refreshed.owner_id!==graph.owner_id||
    refreshed.plan_fingerprint!==graph.plan_fingerprint||
    JSON.stringify(identity(refreshed))!==JSON.stringify(identity(graph)))
  return safe('FINAL_LOOP_CANONICAL_SOURCE_GRAPH_DRIFT_FENCED',{
   owner_id:graph.owner_id,shift_id:wake.shift_id
  });
 try{
  // This RPC must return the frozen original goal acceptance and four
  // independently observed proof classes. The RPC is intentionally NOT
  // substituted with a synthetic shape or any existing read that merely
  // proves a shift happened. Until deployed, the result is unavailable.
  proofEnvelope=await read(db,
   'reality_read_current_final_loop_proof_envelope_v1',
   {p_shift_id:wake.shift_id},{fetchImpl,timeoutMs:6000});
 }catch{
  return safe('FINAL_LOOP_CANONICAL_PROOF_RPC_NOT_CONNECTED',{
   owner_id:graph.owner_id,shift_id:wake.shift_id,
   next_governed_action:'CONNECT_SERVICE_ONLY_CANONICAL_ACCEPTANCE_AND_PROOF_READBACK'
  });
 }
 // Read the canonical shift's real frozen scope, but never confuse the
 // shift warrant with independent acceptance of every customer original.
 if(proofEnvelope?.status===
    'FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING'){
  const p=proofEnvelope;
  if(p.schema!=='reality-final-loop-canonical-proof-readback-v1'||
    p.owner_id!==graph.owner_id||p.shift_id!==wake.shift_id||
    p.plan_fingerprint!==graph.plan_fingerprint||
    p.read_only!==true||p.independent_owner_scope_verified!==true||
    p.owner_acceptance_verified!==false||
    p.acceptance_contract_sha256!==null||
    p.execution_authorized!==false||
    p.installation_authorized!==false||
    p.original_job_completed!==false||
    p.production_changed!==false||
    !HASH.test(p.frozen_shift_scope_sha256||'')||
    !HASH.test(p.continuity_head_sha256||'')||
    !Number.isSafeInteger(p.revision)||p.revision<1||
    !Array.isArray(p.jobs)||p.jobs.length!==refreshed.jobs.length)
   return safe('FINAL_LOOP_CANONICAL_PENDING_PROOF_READBACK_INVALID');
  const pending=[];
  for(const item of p.jobs){
   const exact=refreshed.jobs.filter(j=>
    j.source_ref===item?.source_ref&&
    j.original_work_id===item?.original_work_id&&
    j.source_proof_sha256===item?.source_proof_sha256);
   if(exact.length!==1||
      item.original_acceptance_verified!==false||
      item.authority_proof_verified!==false||
      item.capacity_proof_verified!==false||
      item.final_outcome_verified!==false||
      item.settlement_eligible!==false||
      typeof item.evidence_checkpoint_recorded_on_head!=='boolean')
    return safe('FINAL_LOOP_CANONICAL_PENDING_ORIGINAL_LINEAGE_INVALID');
   if(/^work:[a-f0-9]{32}$/.test(item.original_work_id||'')&&
      item.independent_source_proof_verified===true&&
      item.evidence_checkpoint_recorded_on_head===false)
    pending.push(Object.freeze({
     original_work_id:item.original_work_id,
     source_ref:item.source_ref
    }));
  }
  let governedQualificationHandoffs=
   verifyCanonicalQualificationHandoffs(p,refreshed);
  if(governedQualificationHandoffs===null)
   return safe('FINAL_LOOP_GOVERNED_QUALIFICATION_HANDOFF_INVALID');


  // Cross-layer Continuity guard: reuse the canonical ledger and independent
  // verifier receipts, never a model-generated handoff or a second ledger.
  // The guard is required in strict rollout mode and must fail closed.
  let sharedContinuityGuard={
   status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_NOT_ENABLED',
   read_only:true,execution_authorized:false,
   transition_committed:false,original_job_completed:false
  };
  if(env.REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED==='true'){
   let g;
   try{
    g=await read(db,'reality_read_final_loop_shared_continuity_guard_v1',
     {p_shift_id:wake.shift_id},{fetchImpl,timeoutMs:6000});
   }catch{
    return safe('FINAL_LOOP_SHARED_CONTINUITY_GUARD_READ_UNAVAILABLE',{
     owner_id:graph.owner_id,shift_id:wake.shift_id
    });
   }
   sharedContinuityGuard=verifySharedFinalLoopContinuityGuard({g,p,graph:refreshed,shiftId:wake.shift_id});
   if(sharedContinuityGuard.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY')return sharedContinuityGuard;
  }

  // Apply independently verified original completion as an operational
  // qualification exclusion, without deleting any ledger history.
  let terminalQualificationKeys=new Set();
  if(sharedContinuityGuard.status==='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'){
   const reconciled=reconcileGuardedQualificationHandoffs({handoffs:governedQualificationHandoffs,
    guard:sharedContinuityGuard,ownerId:graph.owner_id,shiftId:wake.shift_id,
    rootId:p.continuity_root_id,head:p.continuity_head_sha256,revision:p.revision});
   if(reconciled===null)return safe('FINAL_LOOP_GOVERNED_QUALIFICATION_HANDOFF_INVALID');
   governedQualificationHandoffs=reconciled.handoffs;
   terminalQualificationKeys=new Set(reconciled.settled_original_keys);
  }

  // The Final Loop's durable event inbox lives in the same service-only
  // continuity database. The event is an observation, never an execution
  // instruction: no provider call, lease, retry or installation is granted.
  let eventResumeShadow={
   status:'FINAL_LOOP_EVENT_RESUME_SHADOW_DISABLED',
   shadow_ready_event_count:0,subscribed_obligation_count:0,
   event_dispatch_enabled:false,execution_authorized:false
  };
  if(env.REALITY_FINAL_LOOP_EVENT_RESUME_SHADOW_ENABLED==='true'){
   let eventRead;
   try{
    eventRead=await read(db,
     'reality_read_final_loop_event_resume_shadow_v1',
     {p_shift_id:wake.shift_id},{fetchImpl,timeoutMs:6000});
   }catch{
    return safe('FINAL_LOOP_EVENT_RESUME_READBACK_UNAVAILABLE',{
     owner_id:graph.owner_id,shift_id:wake.shift_id
    });
   }
   if(eventRead?.schema!=='reality-final-loop-event-resume-shadow-v1'||
      eventRead.status!=='FINAL_LOOP_EVENT_SUBSCRIPTIONS_AND_SIGNAL_TRACE_READ_ONLY'||
      eventRead.shift_id!==wake.shift_id||
      eventRead.event_dispatch_enabled!==false||
      eventRead.execution_authorized!==false||
      eventRead.installation_authorized!==false||
      eventRead.original_job_completed!==false||
      eventRead.production_changed!==false||
      !Array.isArray(eventRead.subscriptions)||
      !Array.isArray(eventRead.events)||
      eventRead.subscriptions.length>p.jobs.length*5||
      eventRead.events.length>128)
    return safe('FINAL_LOOP_EVENT_RESUME_SCOPE_OR_AUTHORITY_INVALID');
   const known=new Set(p.jobs.filter(j=>
    /^work:[a-f0-9]{32}$/.test(j.original_work_id||'')&&
    j.independent_source_proof_verified===true)
    .map(j=>j.source_ref+'|'+j.original_work_id));
   const ready=[];
   for(const s of eventRead.subscriptions){
    if(!known.has(s?.source_ref+'|'+s?.original_work_id)||
       !['QUALIFIER_PROOF_CHANGED','INDEPENDENT_FROZEN_CI_RECEIPT','VERIFIED_SUSPENSION_INVESTIGATION','VERIFIED_INVESTIGATION_REVIEW','VERIFIED_REVIEW_TECHNICAL_EVIDENCE'].includes(
        s.condition_kind)||
       !['SUSPENDED','SHADOW_SIGNALED'].includes(s.state)||
       !HASH.test(s.subscribed_receipt_sha256||'')||
       !Number.isSafeInteger(s.continuity_revision)||
       s.continuity_revision!==p.revision)
      return safe('FINAL_LOOP_EVENT_RESUME_SUBSCRIPTION_INVALID');
   }
   for(const e of eventRead.events){
    if(!UUID.test(e?.event_id||'')||
       !known.has(e.source_ref+'|'+e.original_work_id)||
       !['QUALIFIER_PROOF_CHANGED','INDEPENDENT_FROZEN_CI_RECEIPT','VERIFIED_SUSPENSION_INVESTIGATION','VERIFIED_INVESTIGATION_REVIEW','VERIFIED_REVIEW_TECHNICAL_EVIDENCE'].includes(
        e.event_kind)||
       !['SHADOW_PENDING','SHADOW_OBSERVED','SHADOW_STALE'].includes(
        e.event_state)||
       !HASH.test(e.source_receipt_sha256||'')||
       !HASH.test(e.event_causality_sha256||'')||
       !Number.isSafeInteger(e.continuity_revision)||e.continuity_revision<1||
       e.continuity_revision>p.revision||
       // Prior observed/stale events are immutable history, never active
       // continuation authority. Only a current pending event can resume.
       (e.continuity_revision!==p.revision&&
        (e.event_state==='SHADOW_PENDING'||e.would_resume_suspended_obligation!==false))||
       typeof e.source_current!=='boolean'||
       typeof e.would_resume_suspended_obligation!=='boolean'||
       (e.would_resume_suspended_obligation&&
        (e.event_state!=='SHADOW_PENDING'||!e.source_current)))
      return safe('FINAL_LOOP_EVENT_RESUME_EVENT_INVALID');
    if(e.would_resume_suspended_obligation){
      const subscriptions=eventRead.subscriptions.filter(s=>
       s.original_work_id===e.original_work_id&&s.source_ref===e.source_ref&&
       s.condition_kind===e.event_kind&&s.continuity_revision===e.continuity_revision);
      if(subscriptions.length!==1)
       return safe('FINAL_LOOP_EVENT_RESUME_SUBSCRIPTION_INVALID');
      if(e.event_kind==='VERIFIED_REVIEW_TECHNICAL_EVIDENCE'&&
       (e.signal_next_action!=='READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY'||
        subscriptions[0].next_qualified_action!==e.signal_next_action))
       return safe('FINAL_LOOP_EVENT_RESUME_EVENT_INVALID');
      if(e.event_kind==='VERIFIED_INVESTIGATION_REVIEW'&&
       (e.signal_next_action!=='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'||
        subscriptions[0].next_qualified_action!==e.signal_next_action))
       return safe('FINAL_LOOP_EVENT_RESUME_EVENT_INVALID');
      if(e.event_kind==='VERIFIED_SUSPENSION_INVESTIGATION'&&
       (e.signal_next_action!=='INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'||
        subscriptions[0].next_qualified_action!==e.signal_next_action))
       return safe('FINAL_LOOP_EVENT_RESUME_EVENT_INVALID');
      // The subscription describes the prior suspended state. A verified
      // current qualifier may supersede its action without changing the
      // original identity or granting a fresh attempt budget.
      const current=governedQualificationHandoffs.filter(h=>
       h.source_ref===e.source_ref&&h.original_work_id===e.original_work_id&&
       h.qualifier_receipt_sha256===e.source_receipt_sha256);
      const terminal=e.event_kind==='QUALIFIER_PROOF_CHANGED'&&
       current.length===1&&current[0].next_qualified_action==='QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY'&&
       current[0].unresolved_proof_gates.includes('TERMINAL_BUILDER_DISTINCT_EVIDENCE_AND_BUDGET_REQUIRED');
      const acceptedReview=e.event_kind==='QUALIFIER_PROOF_CHANGED'&&
       current.length===1&&current[0].next_qualified_action==='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'&&
       !current[0].unresolved_proof_gates.includes('OWNER_GOAL_ACCEPTANCE_EVENT_MISSING')&&
       !current[0].unresolved_proof_gates.includes('EXACT_ACCEPTANCE_APPROVAL_MISSING');
      // The independent terminal return takes precedence over a stale subscription.
      if(terminalQualificationKeys.has(e.source_ref+'|'+e.original_work_id))continue;
      ready.push(Object.freeze({
       event_id:e.event_id,source_ref:e.source_ref,
       original_work_id:e.original_work_id,event_kind:e.event_kind,
       event_causality_sha256:e.event_causality_sha256,
       source_receipt_sha256:e.source_receipt_sha256,
       continuity_revision:e.continuity_revision,
       continuity_head_sha256:p.continuity_head_sha256,
       next_qualified_action:terminal||acceptedReview?current[0].next_qualified_action:subscriptions[0].next_qualified_action,
       would_resume_suspended_obligation:true,
       executor_invoked:false,execution_authorized:false
      }));
    }
   }
   eventResumeShadow=Object.freeze({
    status:'FINAL_LOOP_VERIFIED_EVENT_SHADOW_CONSUMED_NO_DISPATCH',
    shadow_ready_event_count:ready.length,
    subscribed_obligation_count:eventRead.subscriptions.length,
    ready_event_refs:Object.freeze(ready),
    event_dispatch_enabled:false,execution_authorized:false,
    installation_authorized:false,original_job_completed:false
   });
  }

  const canonicalSourceDecisions=derivePendingFinalLoopSourceDecisions(p);
  if(canonicalSourceDecisions===null)
   return safe('FINAL_LOOP_CANONICAL_SOURCE_ADMISSION_POLICY_UNVERIFIED');
  const temporal=projectRealityFinalLoopTimeHorizon({engine:{
   schema:'reality-final-loop-signed-worker-bridge-v1',
   status:'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING',
   owner_id:graph.owner_id,shift_id:wake.shift_id,
   plan_fingerprint:p.plan_fingerprint,
   frozen_shift_scope_sha256:p.frozen_shift_scope_sha256,
   continuity_root_id:p.continuity_root_id,
   continuity_head_sha256:p.continuity_head_sha256,
   revision:p.revision,missing_proofs:p.missing_proofs,
   original_job_completed:false,shift_completed:false,
   installation_authorized:false,production_changed:false,
   decisions:canonicalSourceDecisions
  }});
  const handoff=verifyFinalLoopCanonicalContinuityHandoff({
   proof:p,expectedOwnerId:graph.owner_id,
   expectedShiftId:wake.shift_id,
   expectedPlanFingerprint:graph.plan_fingerprint,
   sourceGraph:refreshed,timeHorizon:temporal,
   now:Date.parse(now)
  });
  if(handoff.canonical_handoff_verified!==true)
   return safe('FINAL_LOOP_SIGNED_CONTINUITY_HANDOFF_REJECTED',{
    owner_id:graph.owner_id,shift_id:wake.shift_id,
    continuity_handoff_status:handoff.status
   });
  return safe('FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING',{
   owner_id:graph.owner_id,shift_id:wake.shift_id,
   canonical_continuity_handoff:handoff,
   time_horizon:temporal,
   frozen_shift_scope_sha256:p.frozen_shift_scope_sha256,
   continuity_head_sha256:p.continuity_head_sha256,
   revision:p.revision,checkpoint_candidates:Object.freeze(pending.filter(x=>!terminalQualificationKeys.has(x.source_ref+'|'+x.original_work_id))),
   governed_qualification_handoffs:governedQualificationHandoffs,
   event_resume_shadow:eventResumeShadow,
   shared_continuity_guard:sharedContinuityGuard,
   next_governed_action:governedQualificationHandoffs.length>0?
    governedQualificationHandoffs[0].next_qualified_action:
    canonicalSourceDecisions.some(d=>
    d.decision==='SUSPEND')?
    'QUALIFY_DISTINCT_SOURCE_TO_ORIGINAL_BEFORE_ACCEPTANCE':
    'INDEPENDENTLY_BIND_FROZEN_ORIGINAL_GOAL_ACCEPTANCE_AND_FOUR_PROOFS'
  });
 }
 let evaluation;
 try{
  // The engine revalidates the EXACT DB source graph itself. Never
  // re-wrap an already normalized view as a new source of authority.
  evaluation=evaluateRealityFinalLoopEngine({
   graph:refreshedRaw,ledger:proofEnvelope,now
  });
 }catch{
  return safe('FINAL_LOOP_FROZEN_ACCEPTANCE_OR_PROOF_EVALUATION_REJECTED',{
   owner_id:graph.owner_id,shift_id:wake.shift_id
  });
 }
 // Only a projected status is emitted. Exact write/execution requires a
 // separately proven one-use service claim, CAS and installed handler.
 return safe(evaluation.status,{
  owner_id:graph.owner_id,shift_id:wake.shift_id,
  plan_fingerprint:graph.plan_fingerprint,
  continuity_root_id:evaluation.continuity_root_id,
  continuity_head_sha256:evaluation.continuity_head_sha256,
  decision_count:evaluation.decision_count,
  time_horizon:evaluation.time_horizon,
  decisions:evaluation.decisions.map(d=>({
   original_work_id:d.original_work_id,source_ref:d.source_ref,
   decision:d.decision,next_governed_action:d.next_governed_action,
   reason:d.reason,transition_committed:false,
   ...(d.required_capability_review?{required_capability_review:d.required_capability_review,
    implementation_absence_proven:d.implementation_absence_proven,
    capability_development_authorized:d.capability_development_authorized}:{}),
   ...(d.qualification_verdict?{qualification_verdict:d.qualification_verdict}:{}),
   ...(d.settlement_disposition?{settlement_disposition:d.settlement_disposition,
    original_obligation_remains_open:true,reconciliation_claim_required:true,
    reexecution_grant_required:true,verified_learning_eligible:false}:{}),
   execution_authorized_by_engine:false,retry_external_effects_authorized:false
  })),
  all_originals_independently_settlement_eligible:
   evaluation.all_originals_independently_settlement_eligible,
  transition_requires_atomic_service_claim:true
 });
}


// Single-use evidence-only checkpoint on the EXISTING signed worker.
// The real service-only DB rechecks original/shift/lineage and CAS revision.
// Nothing here executes work, authorizes repair, installs, or settles.
export async function recordOneFinalLoopEvidenceCheckpoint({
 db,wake,workerRunId,inspection,exactCheckpointScope=null,env=process.env,
 call=shiftRpc,fetchImpl=fetch
}={}){
 if(env.VERCEL_ENV!=='preview'||
    env.REALITY_FINAL_LOOP_ENGINE_SHADOW_ENABLED!=='true'||
    env.REALITY_FINAL_LOOP_EVIDENCE_CHECKPOINT_ENABLED!=='true')
  return safe('FINAL_LOOP_DURABLE_CHECKPOINT_DISABLED');
 if(db?.strictSecrets!==true||
    db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF||
    wake?.status!=='SHIFT_WORKER_PULSE_DURABLY_RECORDED'||
    inspection?.status!=='FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING'||
    inspection.shift_id!==wake.shift_id||
    !UUID.test(wake.shift_id||'')||!UUID.test(workerRunId||'')||
    !HASH.test(inspection.frozen_shift_scope_sha256||'')||
    !HASH.test(inspection.continuity_head_sha256||'')||
    !Number.isSafeInteger(inspection.revision)||inspection.revision<1||
    !Array.isArray(inspection.checkpoint_candidates)||
    typeof call!=='function')
  return safe('FINAL_LOOP_EVIDENCE_CHECKPOINT_SCOPE_UNVERIFIED');
 if(inspection.checkpoint_candidates.length===0)
  return safe('FINAL_LOOP_PENDING_ACCEPTANCE_ALREADY_CHECKPOINTED');
 const canonical=env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='CANONICAL_BENCHMARK_PREVIEW';
 const scope=exactCheckpointScope;
 if(canonical&&!scope)return safe('FINAL_LOOP_EXACT_SIGNED_CHECKPOINT_SCOPE_REQUIRED');
 if(scope&&(scope.owner_id!==inspection.owner_id||scope.shift_id!==wake.shift_id||
  scope.worker_run_id!==workerRunId||scope.continuity_root_id!==inspection.shared_continuity_guard?.continuity_root_id||
  scope.continuity_head_sha256!==inspection.continuity_head_sha256||scope.continuity_revision!==inspection.revision||
  scope.frozen_shift_scope_sha256!==inspection.frozen_shift_scope_sha256))
  return safe('FINAL_LOOP_EXACT_SIGNED_CHECKPOINT_SCOPE_DRIFT');
 const matches=scope?inspection.checkpoint_candidates.filter(x=>
  x?.original_work_id===scope.original_work_id&&x.source_ref===scope.source_ref):
  inspection.checkpoint_candidates;
 // Even legacy isolated callers may not resolve ambiguity by list order.
 if(matches.length!==1)return safe('FINAL_LOOP_EXACT_SIGNED_CHECKPOINT_CANDIDATE_UNVERIFIED');
 const [original]=matches;
 if(!/^work:[a-f0-9]{32}$/.test(original?.original_work_id||'')||
    typeof original.source_ref!=='string')
  return safe('FINAL_LOOP_PENDING_ORIGINAL_IDENTITY_UNVERIFIED');
 let receipt;
 try{
  receipt=await call(db,
   'reality_record_final_loop_evidence_checkpoint_v1',{
    p_shift_id:wake.shift_id,
    p_original_work_id:original.original_work_id,
    p_worker_run_id:workerRunId,
    p_expected_revision:inspection.revision,
    p_expected_scope_sha256:inspection.frozen_shift_scope_sha256,
    p_expected_head_sha256:inspection.continuity_head_sha256,
    p_decision:'REFRESH',
    p_reason_code:'CANONICAL_ACCEPTANCE_PENDING'
   },{fetchImpl,timeoutMs:6000});
 }catch{
  // A timed-out RPC write may have committed. Never auto-replay it.
  return safe('FINAL_LOOP_EVIDENCE_CHECKPOINT_EFFECT_UNCERTAIN_NO_RETRY',{
   shift_id:wake.shift_id,original_work_id:original.original_work_id
  });
 }
 if(['FINAL_LOOP_EXISTING_CHECKPOINT_NO_REPLAY',
     'FINAL_LOOP_CAUSAL_HEAD_OR_SCOPE_DRIFT_NO_REPLAY',
     'FINAL_LOOP_EVENT_SUBSCRIPTION_CAUSAL_RECONCILIATION_REQUIRED'].includes(receipt?.status))
  return safe(receipt.status,{
   shift_id:wake.shift_id,original_work_id:original.original_work_id
  });
 if(receipt?.status!=='FINAL_LOOP_EVIDENCE_ONLY_CHECKPOINT_DURABLY_RECORDED'||
    receipt.shift_id!==wake.shift_id||
    receipt.original_work_id!==original.original_work_id||
    receipt.decision!=='REFRESH'||
    receipt.reason_code!=='CANONICAL_ACCEPTANCE_PENDING'||
    receipt.evidence_only!==true||
    receipt.transition_committed!==true||
    !UUID.test(receipt.receipt_id||'')||
    !HASH.test(receipt.receipt_sha256||'')||
    receipt.execution_authorized!==false||
    receipt.installation_authorized!==false||
    receipt.original_job_completed!==false||
    receipt.production_changed!==false)
  return safe('FINAL_LOOP_DB_CHECKPOINT_RECEIPT_UNVERIFIED_NO_REPLAY',{
   shift_id:wake.shift_id,original_work_id:original.original_work_id
  });

 // When shared Continuity is active, require the actual DB writer's
 // atomic revision-and-event-subscription proof too. A local receipt
 // hash alone cannot certify the next cycle.
 if(env.REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED==='true'&&
    (receipt.shared_continuity_guard_verified!==true||
     !HASH.test(receipt.shared_continuity_observation_sha256||'')||
     receipt.next_continuity_revision!==inspection.revision+1||
     !Number.isSafeInteger(receipt.event_subscriptions_rebound_to_next_revision)||
     receipt.event_subscriptions_rebound_to_next_revision<0))
  return safe('FINAL_LOOP_DURABLE_CHECKPOINT_SUBSCRIPTION_CAS_UNVERIFIED_NO_REPLAY',{
   shift_id:wake.shift_id,original_work_id:original.original_work_id
  });

 return safe('FINAL_LOOP_EVIDENCE_ONLY_CHECKPOINT_INDEPENDENTLY_ACKNOWLEDGED',{
  shift_id:wake.shift_id,original_work_id:original.original_work_id,
  checkpoint_receipt_id:receipt.receipt_id,
  checkpoint_receipt_sha256:receipt.receipt_sha256,
  evidence_checkpoint_acknowledged:true,
  // Rebinding is a CAS result, not evidence that a successor was issued.
  successor_signed_wake_verified:false,
  next_continuity_revision:receipt.next_continuity_revision??null,
  event_subscriptions_rebound_to_next_revision:
   receipt.event_subscriptions_rebound_to_next_revision??null
 });
}
