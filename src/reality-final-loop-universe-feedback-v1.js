import {evaluateVerifiedOutcome} from './reality-constitutional-learning-v1.0.js';
import {projectVerifiedSettlementLearning} from './reality-learning-chain-v0.1.js';
import {createRawSignalPacket,cleanFragmentedSignal,inspectOperationalSignalReturn,projectComparisonEvidence} from './reality-governed-fragmented-signal-cleaner-v0.1.js';
// Shared Universe <-> existing Final Loop read-model adapter.
// The CANONICAL signed shift and independent native+Universe settlement RPC
// remain the only sources of operational proof. This module never authorizes,
// schedules, executes, modifies ledgers or promotes an AI's assertion to truth.
export const FINAL_LOOP_UNIVERSE_FEEDBACK_VERSION=
 'reality-final-loop-universe-feedback-v1';
const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const HASH=/^sha256:[a-f0-9]{64}$/;
const WORK=/^work:[a-f0-9]{32}$/;
const REF=/^https:\/\/github\.com\/maloney2323\/Reality\/pull\/[1-9]\d*$/;
// Only extend the identity of unfinished obligations. A connector settlement
// still requires its own canonical signed outcome reader; do not reuse a
// GitHub comment as generic proof or weaken the historical settlement checks.
const PENDING_SOURCE=/^(?:https:\/\/github\.com\/maloney2323\/Reality\/(?:issues|pull)\/[1-9]\d*|connector:[a-z][a-z0-9_-]{2,63}:[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12})$/;
const COMMENT=/^https:\/\/github\.com\/maloney2323\/Reality\/pull\/[1-9]\d*#issuecomment-[1-9]\d*$/;
const ACTION=/^[A-Z][A-Z0-9_]{6,130}$/;
const base=Object.freeze({
 schema:FINAL_LOOP_UNIVERSE_FEEDBACK_VERSION,
 read_only:true,universe_is_not_a_second_truth_ledger:true,
 future_is_not_execution_authority:true,action_dispatched:false,
 execution_authorized:false,owner_approval_granted:false,
 model_certifies_nothing:true,original_job_completed:false,
 shift_completed:false,production_changed:false
});
const output=(status,more={})=>Object.freeze({...base,status,...more});
const frozen=a=>Object.freeze(a.map(x=>Object.freeze(x)));
const identity=view=>{
 const c=view?.canonical_continuity_handoff;
 const t=view?.time_horizon;
 const p=t?.present;
 if(!['FINAL_LOOP_OWNER_TIME_AND_EXECUTIVE_EVIDENCE_READY',
       'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING'].includes(view?.status)||
    view.read_only!==true||
    view.original_job_completed!==false||
    !UUID.test(view.owner_id||'')||!UUID.test(view.shift_id||'')||
    c?.status!=='CANONICAL_HANDOFF_CARRIED_WITH_UNFINISHED_PROOFS'||
    c.canonical_handoff_verified!==true||
    c.read_only!==true||
    !UUID.test(c.continuity_root_id||'')||
    !HASH.test(c.continuity_head_sha256||'')||
    !Number.isSafeInteger(c.revision)||c.revision<1||
    c.original_job_completed!==false||
    t?.status!=='FINAL_LOOP_TIME_HORIZONS_PROJECTED_READ_ONLY'||
    t.execution_authorized!==false||
    t.original_job_completed!==false||
    p?.owner_id!==view.owner_id||p?.shift_id!==view.shift_id||
    p.continuity_root_id!==c.continuity_root_id||
    p.continuity_head_sha256!==c.continuity_head_sha256||
    p.revision!==c.revision||
    !Array.isArray(p.obligations)||p.obligations.length>8||
    (view.continuity_head_sha256!==undefined&&
     view.continuity_head_sha256!==c.continuity_head_sha256))
  return null;
 const unique=new Set();
 for(const x of p.obligations){
  if(!PENDING_SOURCE.test(x?.source_ref||'')||
     !(x.original_work_id===null||WORK.test(x.original_work_id||''))||
     typeof x?.decision!=='string'||!['ADVANCE','RECOVER','REFRESH',
      'SUSPEND','SETTLE'].includes(x.decision)||
     !ACTION.test(x.next_governed_action||'')||
     x.action_executed!==false||x.settlement_committed!==false||
     unique.has(x.source_ref))return null;
  unique.add(x.source_ref);
 }
 return {owner_id:view.owner_id,shift_id:view.shift_id,
  continuity_root_id:c.continuity_root_id,
  continuity_head_sha256:c.continuity_head_sha256,
  revision:c.revision,obligations:p.obligations};
};
// Shared receipt projection for scoped operational consumers. The caller must
// supply a server-read same-owner/shift/head guard and the existing feedback,
// not model-supplied facts. No source filter means the authenticated executive
// shift scope; an employee MUST provide its exact claimed source.
export function projectGuardedUniverseExperience({ownerId,feedback:f,guard:g,sourceRef=null}={}){
 const absent=()=>Object.freeze({status:'GUARDED_UNIVERSE_EXPERIENCE_UNAVAILABLE',verified_experiences:Object.freeze([]),
  execution_authorized:false,capability_improvement_measured:false});
 if(!UUID.test(ownerId||'')||(sourceRef!==null&&!PENDING_SOURCE.test(sourceRef))||
  f?.status!=='FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY'||
  f.owner_id!==ownerId||!UUID.test(f.shift_id||'')||!UUID.test(f.continuity_root_id||'')||
  !HASH.test(f.continuity_head_sha256||'')||!Number.isSafeInteger(f.revision)||f.revision<1||
  f.read_only!==true||f.execution_authorized!==false||f.original_job_completed!==false||
  f.shared_continuity_guard_crosschecked!==true||g?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
  g.owner_id!==ownerId||g.shift_id!==f.shift_id||g.continuity_root_id!==f.continuity_root_id||
  g.continuity_head_sha256!==f.continuity_head_sha256||g.revision!==f.revision||
  !HASH.test(g.observation_sha256||'')||g.read_only!==true||g.execution_authorized!==false||
  g.transition_committed!==false||g.original_job_completed!==false||
  !Array.isArray(f.observations)||f.observations.length>24||!Array.isArray(g.handoffs))return absent();
 const rows=[],seen=new Set();
 for(const e of f.observations){
  const x=e?.verified_experience,source=e?.source_ref;
  if((sourceRef!==null&&source!==sourceRef)||!PENDING_SOURCE.test(source||'')||
   e.source_kind!=='CANONICAL_FINAL_LOOP_ATOMIC_UNIVERSE_SETTLEMENT_READBACK'||
   e.original_job_completed!==true||e.independent_original_settlement_verified!==true||
   e.execution_authorized!==false||e.installation_authorized!==false||e.production_changed!==false||
   x?.source_ref!==source||!WORK.test(e.original_work_id||'')||x.original_work_id!==e.original_work_id||
   !UUID.test(x.source_outcome_event_id||'')||e.entry_id!=='reality:final-loop:universe:'+x.source_outcome_event_id||
   !UUID.test(x.parent_settlement_receipt_id||'')||!UUID.test(x.independent_verifier_worker_run_id||'')||
   x.learning_status!=='RECORDED'||x.policy_mutation_authorized!==false||
   x.capability_improvement_measured!==false||x.execution_authorized!==false||
   typeof x.signal_cleaner_transformation_receipt_id!=='string'||
   !x.signal_cleaner_transformation_receipt_id.startsWith('tr:')||x.signal_cleaner_claims_truth!==false||
   g.handoffs.filter(h=>h.source_ref===source&&h.original_work_id===e.original_work_id&&
    h.continuity_identity_verified===true&&h.qualifier_digest_verified===true&&
    h.independent_original_outcome_verified===true&&h.universe_return_verified===true&&h.execution_authorized===false).length!==1)continue;
  if(seen.has(x.source_outcome_event_id))return absent();
  seen.add(x.source_outcome_event_id);
  // The executive must see the same verified return and next qualifier
  // receipt, not a boolean supplied by an advisory projection.
  const application=verifiedReturnApplication({identity:f,guard:g,experience:x,
   anchor:x.verified_experience_anchor,chain:x.learning_chain_projection});
  rows.push(Object.freeze({source_ref:source,original_work_id:e.original_work_id,
   source_outcome_event_id:x.source_outcome_event_id,parent_settlement_receipt_id:x.parent_settlement_receipt_id,
   disposition:'HISTORICAL_VERIFIED_SETTLEMENT_DO_NOT_REPLAY',execution_authorized:false,
   known_at:typeof e.assertion_time==='string'&&Number.isFinite(Date.parse(e.assertion_time))?e.assertion_time:null,
   // Reconstruct only from this exact guarded settlement; a supplied forecast
   // assertion cannot promote the result to an independent comparison.
   expectation_comparison:projectComparisonEvidence({kind:'EXPECTATION_OUTCOME',observationRef:'independent-settlement:'+x.parent_settlement_receipt_id}),
   // Reproject the original lineage from the same current guard and settled
   // receipt. Do not trust a supplied comparison or mint a replacement origin.
   operational_signal_integrity:inspectOperationalSignalReturn({guard:g,ownerId,shiftId:f.shift_id,
    rootId:f.continuity_root_id,head:f.continuity_head_sha256,revision:f.revision,
    sourceRef:source,originalWorkId:e.original_work_id,outcome:{
     original_work_id:e.original_work_id,source_ref:source,independent_universe_verified:true,
     original_job_completed:true,verified_universe_outcome_event_id:x.source_outcome_event_id,
     parent_settlement_receipt_id:x.parent_settlement_receipt_id}}),
   ...(x.learning_chain_projection?.status==='LEARNING_DELTA_DERIVED_FROM_DURABLE_VERIFIED_SETTLEMENT'&&
     x.learning_chain_projection.learning_delta?.source_outcome_id===x.source_outcome_event_id&&
     x.learning_chain_projection.execution_authorized===false&&x.learning_chain_projection.policy_mutation_authorized===false&&
     typeof x.learning_chain_projection.derived_delta_persisted==='boolean'&&x.learning_chain_projection.capability_improvement_measured===false?
      {learning_chain_projection:Object.freeze({...x.learning_chain_projection,
       next_qualification_application_verified:application!==null})}:{}),
   ...(application?{verified_qualification_application:application}:{}),
   next_qualification_application_verified:application!==null}));
 }
 return Object.freeze({status:'GUARDED_UNIVERSE_EXPERIENCE_READ_ONLY',verified_experiences:Object.freeze(rows.slice(0,8)),
  execution_authorized:false,capability_improvement_measured:false});
}

// Give decision makers the verified operational comparison, not a raw
// provider packet, a forecast score, or a claim about why it worked.
// The input is a row from projectGuardedUniverseExperience, whose signal
// integrity projection was reconstructed from the same independent guard.
export function summarizeVerifiedEffectExperience(row){
 const signal=row?.operational_signal_integrity;
 const acceptance=signal?.verified_original_acceptance;
 const comparison=acceptance?.frozen_effect_comparison;
 if(row?.disposition!=='HISTORICAL_VERIFIED_SETTLEMENT_DO_NOT_REPLAY'||
    row.execution_authorized!==false||!PENDING_SOURCE.test(row.source_ref||'')||
    !row.source_ref.startsWith('connector:')||!UUID.test(row.parent_settlement_receipt_id||'')||
    !UUID.test(row.source_outcome_event_id||'')||!Number.isFinite(Date.parse(row.known_at||''))||
    signal?.independent_settlement_receipt_linked!==true||
    acceptance?.status!=='EXACT_FROZEN_ACCEPTANCE_EFFECT_VERIFIED'||
    acceptance.receipt_id!==row.parent_settlement_receipt_id||
    acceptance.outcome_event_id!==row.source_outcome_event_id||
    acceptance.forecast_accuracy_measured!==false||acceptance.broader_objective_verified!==false||
    acceptance.causal_influence_verified!==false||acceptance.execution_authorized!==false||
    comparison?.status!=='FROZEN_EFFECT_EXPECTATION_MATCHED_INDEPENDENT_OBSERVATION'||
    !HASH.test(comparison.expectation_ref||'')||!HASH.test(comparison.decision_evidence_ref||'')||
    comparison.expected_state!=='COMMITTED'||comparison.observed_state!=='COMMITTED'||
    comparison.expected_effect_count!==1||comparison.observed_effect_count!==1||
    acceptance.verified_effect_count!==comparison.observed_effect_count||
    comparison.not_a_model_forecast!==true||comparison.causal_influence_verified!==false||
    comparison.execution_authorized!==false)return null;
 return Object.freeze({kind:'FROZEN_OPERATIONAL_EXPECTATION_MATCHED',known_at:row.known_at,
  expected_effect_count:comparison.expected_effect_count,observed_effect_count:comparison.observed_effect_count,
  applies_to_current_work:null,broader_objective_verified:false,causal_influence_verified:false,
  forecast_accuracy_measured:false,execution_authorized:false});
}

function verifiedReturnApplication({identity:i,guard,experience:e,anchor,chain}){
 if(chain?.derived_delta_persisted!==true||!anchor||!Array.isArray(guard?.handoffs))return null;
 const matches=guard.handoffs.filter(h=>h.original_work_id===e.original_work_id&&h.source_ref===e.source_ref&&
  h.qualifier_digest_verified===true&&h.independent_original_outcome_verified===true&&h.universe_return_verified===true);
 if(matches.length!==1)return null;
 const h=matches[0],p=h.verified_learning_application;
 if(p?.status!=='VERIFIED_UNIVERSE_RETURN_APPLIED_TO_NEXT_QUALIFICATION'||p.read_only!==true||
  p.owner_id!==i.owner_id||p.shift_id!==i.shift_id||p.continuity_root_id!==i.continuity_root_id||
  p.continuity_head_sha256!==i.continuity_head_sha256||p.continuity_revision!==i.revision||
  p.original_work_id!==e.original_work_id||p.source_ref!==e.source_ref||
  p.return_event_id!==anchor.return_event_id||p.source_outcome_event_id!==e.source_outcome_event_id||
  p.parent_settlement_receipt_id!==e.parent_settlement_receipt_id||p.learning_delta_hash!==chain.learning_delta?.learning_delta_hash||
  !HASH.test(p.qualification_receipt_sha256||'')||p.qualification_receipt_sha256!==h.qualifier_receipt_sha256||
  p.next_action!=='RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY'||p.execution_authorized!==false||
  p.policy_mutation_authorized!==false||p.capability_improvement_measured!==false)return null;
 return Object.freeze({return_event_id:p.return_event_id,qualification_receipt_sha256:p.qualification_receipt_sha256,
  learning_delta_hash:p.learning_delta_hash,next_action:p.next_action,execution_authorized:false});
}

export function projectFinalLoopUniverseFeedback({
 canonicalView,parentOutcomes,recoveryGuidance=null,
 sharedContinuityGuard=null
}={}){
 const i=identity(canonicalView);

 if(sharedContinuityGuard!==null){
  const g=sharedContinuityGuard;
  if(g.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
     g.read_only!==true||g.execution_authorized!==false||
     g.transition_committed!==false||g.original_job_completed!==false||
     g.owner_id!==i?.owner_id||g.shift_id!==i?.shift_id||
     g.continuity_root_id!==i?.continuity_root_id||
     g.continuity_head_sha256!==i?.continuity_head_sha256||
     g.revision!==i?.revision||!HASH.test(g.observation_sha256||'')||
     !Array.isArray(g.handoffs)||g.handoffs.length!==i?.obligations.length||
     i.obligations.some(o=>g.handoffs.filter(h=>
       h.source_ref===o.source_ref&&
       h.original_work_id===o.original_work_id&&
       h.continuity_identity_verified===true&&
       h.execution_authorized===false).length!==1))
   return output('FINAL_LOOP_UNIVERSE_SHARED_CONTINUITY_PROOF_MISMATCH');
 }

 if(!i)return output('FINAL_LOOP_UNIVERSE_CANONICAL_CONTINUITY_UNVERIFIED');
 if(!['FINAL_LOOP_OWNER_PARENT_OUTCOMES_READ_ONLY',
        'FINAL_LOOP_SAME_OWNER_PARENT_OUTCOMES_INDEPENDENTLY_READ']
    .includes(parentOutcomes?.status)||
    parentOutcomes.owner_id!==i.owner_id||
    parentOutcomes.shift_id!==i.shift_id||
    parentOutcomes.read_only!==true||
    parentOutcomes.owner_scope_verified!==true||
    parentOutcomes.execution_authorized!==false||
    !Array.isArray(parentOutcomes.outcomes)||
    parentOutcomes.outcomes.length>16||
    parentOutcomes.parent_delivery_count!==parentOutcomes.outcomes.length||
    !Number.isSafeInteger(parentOutcomes.verified_parent_count)||
    !Number.isSafeInteger(parentOutcomes.unfinished_parent_count)||
    parentOutcomes.verified_parent_count+
      parentOutcomes.unfinished_parent_count!==parentOutcomes.outcomes.length)
  return output('FINAL_LOOP_UNIVERSE_INDEPENDENT_OUTCOME_READBACK_REQUIRED');

 if(sharedContinuityGuard!==null){
  const g=sharedContinuityGuard;
  const gSettled=g.handoffs.filter(h=>h.universe_return_verified===true)
   .map(h=>h.original_work_id+'|'+h.source_ref).sort();
  const oSettled=parentOutcomes.outcomes.filter(o=>
   o.status==='INDEPENDENTLY_SETTLED_UNIVERSE_PAST'&&
   o.independent_universe_verified===true&&
   o.original_job_completed===true)
   .map(o=>o.original_work_id+'|'+o.source_ref).sort();
  if(JSON.stringify(gSettled)!==JSON.stringify(oSettled))
    return output('FINAL_LOOP_UNIVERSE_INDEPENDENT_SETTLEMENT_NOT_RECONCILED');
 }

 const byWork=new Map(),seen=new Set(),experiences=[],terminalReturns=[];
 for(const p of parentOutcomes.outcomes){
  const matched=i.obligations.find(o=>
   o.original_work_id===p?.original_work_id&&
   o.source_ref===p.source_ref);
  const settled=p?.status==='INDEPENDENTLY_SETTLED_UNIVERSE_PAST';
  const connector=typeof p?.source_ref==='string'&&p.source_ref.startsWith('connector:')&&PENDING_SOURCE.test(p.source_ref);
  const ph=connector?sharedContinuityGuard?.handoffs?.find(h=>h.original_work_id===p.original_work_id&&h.source_ref===p.source_ref)?.provider_terminal_receipt:null;
  const providerVerified=connector&&settled&&ph?.status==='INDEPENDENT_PROVIDER_ORIGINAL_SETTLEMENT_READ_BACK'&&
   ph.receipt_sha256===p.provider_settlement_sha256&&HASH.test(p.provider_settlement_sha256||'')&&
   ph.receipt?.source_proof_sha256===p.source_proof_sha256&&HASH.test(p.source_proof_sha256||'')&&
   ph.receipt?.receipt_id===p.parent_settlement_receipt_id&&ph.receipt?.universe_event_id===p.verified_universe_outcome_event_id&&
   ph.receipt?.original_work_id===p.original_work_id&&ph.receipt?.source_ref===p.source_ref&&p.verified_provider_comment_url==null&&
   p.verified_experience!=null&&ph.receipt?.independent_verifier_worker_run_id===p.verified_experience.independent_verifier_worker_run_id&&
   ph.independent_original_outcome_verified===true&&ph.universe_return_verified===true&&ph.execution_authorized===false;
  const general=Object.hasOwn(p??{},'general_return_event_id');
  const gen=general?sharedContinuityGuard?.handoffs?.find(h=>h.original_work_id===p.original_work_id&&h.source_ref===p.source_ref)?.exact_general_terminal_receipt:null;
  const generalVerified=general&&!connector&&settled&&gen?.status==='VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION'&&
   gen.receipt_kind==='INDEPENDENT_GENERAL_ORIGINAL_FINAL_RECEIPT'&&gen.owner_id===i.owner_id&&gen.shift_id===i.shift_id&&
   gen.continuity_root_id===i.continuity_root_id&&gen.continuity_head_sha256===i.continuity_head_sha256&&gen.continuity_revision===i.revision&&
   gen.original_work_id===p.original_work_id&&gen.source_ref===p.source_ref&&
   HASH.test(p.source_proof_sha256||'')&&gen.source_proof_sha256===p.source_proof_sha256&&
   HASH.test(p.general_settlement_sha256||'')&&gen.final_receipt_sha256===p.general_settlement_sha256&&
   gen.final_receipt_id===p.parent_settlement_receipt_id&&gen.universe_return_event_id===p.general_return_event_id&&
   (gen.verified_experience?.source_outcome_event_id??gen.universe_return_event_id)===p.verified_universe_outcome_event_id&&
   gen.read_only===true&&gen.execution_authorized===false&&gen.replay_authorized===false&&gen.production_changed===false&&
   p.verified_provider_comment_url==null;
  if(!matched||!WORK.test(p.original_work_id||'')||
     !(connector?providerVerified:general?generalVerified:REF.test(p.source_ref||'')&&HASH.test(p.source_manifest_sha256||''))||seen.has(p.original_work_id)||
     p.independent_universe_verified!==settled||
     p.original_job_completed!==settled||
     (settled&&![
       UUID.test(p.verified_universe_outcome_event_id||''),
       UUID.test(p.parent_settlement_receipt_id||''),
       connector?providerVerified:general?generalVerified:COMMENT.test(p.verified_provider_comment_url||'')
      ].every(Boolean))||
     (!settled&&(p.status!=='PARENT_DELIVERY_UNFINISHED_PRESENT'||
      p.verified_provider_comment_url!=null||
      p.verified_universe_outcome_event_id!=null||
      p.parent_settlement_receipt_id!=null)))
   return output('FINAL_LOOP_UNIVERSE_OUTCOME_SCOPE_OR_PROOF_CONFLICT');
  const applied=sharedContinuityGuard?.handoffs.find(h=>
   h.original_work_id===p.original_work_id&&h.source_ref===p.source_ref)?.verified_terminal_return_application??null;
  if(applied!==null){
   if(!settled||applied.status!=='VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION'||
     applied.owner_id!==i.owner_id||applied.shift_id!==i.shift_id||applied.continuity_root_id!==i.continuity_root_id||
     applied.continuity_head_sha256!==i.continuity_head_sha256||applied.continuity_revision!==i.revision||
     applied.original_work_id!==p.original_work_id||applied.source_ref!==p.source_ref||
     applied.parent_settlement_receipt_id!==p.parent_settlement_receipt_id||
     !UUID.test(applied.universe_return_event_id||'')||!HASH.test(applied.qualification_receipt_sha256||'')||
     applied.next_action!=='RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY'||
     applied.read_only!==true||applied.replay_authorized!==false||applied.execution_authorized!==false)
    return output('FINAL_LOOP_UNIVERSE_TERMINAL_RETURN_SCOPE_CONFLICT');
   terminalReturns.push(Object.freeze({original_work_id:p.original_work_id,source_ref:p.source_ref,
    universe_return_event_id:applied.universe_return_event_id,qualification_receipt_sha256:applied.qualification_receipt_sha256,
    parent_settlement_receipt_id:p.parent_settlement_receipt_id,
    next_action:applied.next_action,execution_authorized:false,replay_authorized:false}));
  }
  if(p.verified_experience!=null){
   const e=p.verified_experience;
   if(general&&(!gen.verified_experience||!gen.verified_experience_anchor||
      gen.verified_experience.independent_verifier_worker_run_id!==e.independent_verifier_worker_run_id||
      gen.verified_experience_anchor.parent_event_id!==e.source_outcome_event_id||
      p.verified_experience_anchor?.parent_event_id!==e.source_outcome_event_id||
      gen.verified_experience_anchor.return_event_id!==p.verified_experience_anchor?.return_event_id||
      gen.verified_experience_anchor.content_sha256!==p.verified_experience_anchor?.content_sha256||
      gen.verified_experience_anchor.lineage_sha256!==p.verified_experience_anchor?.lineage_sha256))
    return output('FINAL_LOOP_UNIVERSE_EXACT_GENERAL_LEARNING_SCOPE_CONFLICT');
   if(!settled||sharedContinuityGuard===null||
      e.schema!=='reality-final-loop-verified-experience-v1'||
      e.owner_id!==i.owner_id||e.shift_id!==i.shift_id||
      e.original_work_id!==p.original_work_id||e.source_ref!==p.source_ref||
      e.source_outcome_event_id!==p.verified_universe_outcome_event_id||
      e.parent_settlement_receipt_id!==p.parent_settlement_receipt_id||
      !UUID.test(e.independent_verifier_worker_run_id||'')||
      e.observation!=='ORIGINAL_INDEPENDENTLY_SETTLED'||
      e.verification_status!=='VERIFIED'||e.result!=='SUCCESS'||e.expected!==true||
      e.policy_mutation_authorized!==false||e.capability_improvement_measured!==false||
      e.execution_authorized!==false||e.production_changed!==false||
      !sharedContinuityGuard.handoffs.some(h=>h.original_work_id===p.original_work_id&&
       h.source_ref===p.source_ref&&h.independent_original_outcome_verified===true&&
       h.universe_return_verified===true&&h.qualifier_digest_verified===true))
    return output('FINAL_LOOP_UNIVERSE_VERIFIED_EXPERIENCE_SCOPE_CONFLICT');
   // The existing learning engine evaluates only an independently read
   // factual result. The cleaner observes a bounded representation of the
   // evidence, never an executable instruction or a new claim of truth.
   const learning=evaluateVerifiedOutcome({outcome:e});
   if(learning.learning_status!=='RECORDED'||learning.policy_mutation_authorized!==false)
    return output('FINAL_LOOP_UNIVERSE_LEARNING_RESULT_UNVERIFIED');
   const anchor=p.verified_experience_anchor??null;
   const chain=projectVerifiedSettlementLearning({experience:e,anchor,ownerId:i.owner_id,shiftId:i.shift_id,rootId:i.continuity_root_id});
   const anchored=chain.status==='LEARNING_DELTA_DERIVED_FROM_DURABLE_VERIFIED_SETTLEMENT';
   const applied=anchored?verifiedReturnApplication({identity:i,guard:sharedContinuityGuard,experience:e,anchor,chain}):null;
   const projectedChain=applied?Object.freeze({...chain,next_qualification_application_verified:true}):chain;
   // Reinspect a durable observation, never mint a new current-time origin.
   // Legacy projections keep their settlement evidence but unknown time and
   // missing anchor cannot establish a Learning Chain delta.
   const signal=cleanFragmentedSignal({packet:createRawSignalPacket({
    message:JSON.stringify({observation:e.observation,original_work_id:e.original_work_id,
     source_outcome_event_id:e.source_outcome_event_id,parent_settlement_receipt_id:e.parent_settlement_receipt_id,
     ...(anchored?{return_event_id:anchor.return_event_id,content_sha256:anchor.content_sha256,lineage_sha256:anchor.lineage_sha256}:{})}),
    source:anchored?'CANONICAL_FINAL_LOOP_VERIFIED_EXPERIENCE':'LEGACY_VERIFIED_EXPERIENCE_READBACK_TIME_UNKNOWN',
    observedAt:anchored?new Date(anchor.assertion_time).toISOString():null
   })});
   experiences.push(Object.freeze({original_work_id:e.original_work_id,
    source_ref:e.source_ref,source_outcome_event_id:e.source_outcome_event_id,
    parent_settlement_receipt_id:e.parent_settlement_receipt_id,
    independent_verifier_worker_run_id:e.independent_verifier_worker_run_id,
    // A settled original is not an independently evaluated prior forecast.
    // No immutable forecast identity is supplied by this existing receipt.
    expectation_comparison:projectComparisonEvidence({kind:'EXPECTATION_OUTCOME',observationRef:'independent-settlement:'+e.parent_settlement_receipt_id}),
    learning_status:learning.learning_status,policy_mutation_authorized:false,
    capability_improvement_measured:false,execution_authorized:false,
    signal_cleaner_transformation_receipt_id:signal.transformation_receipt.receipt_id,
    signal_cleaner_claims_truth:false,
    signal_origin_status:anchored?'PERSISTED_RETURN_EVENT_REINSPECTED':'PERSISTED_RETURN_ANCHOR_UNAVAILABLE',
    ...(anchored?{verified_experience_anchor:anchor,learning_chain_projection:projectedChain}:{}),
    ...(applied?{verified_qualification_application:applied}:{}),
    learning_delta_persisted:anchored&&chain.derived_delta_persisted===true,next_qualification_application_verified:applied!==null}));
  }
  seen.add(p.original_work_id);
  byWork.set(p.original_work_id,p);
 }
 if([...byWork.values()].filter(x=>x.original_job_completed).length!==
    parentOutcomes.verified_parent_count)
  return output('FINAL_LOOP_UNIVERSE_SETTLEMENT_COUNT_CONFLICT');
 let recovery=null;
 if(recoveryGuidance?.status===
    'FINAL_LOOP_OWNER_CANONICAL_RECOVERY_GUIDANCE_READY'&&
    recoveryGuidance.owner_id===i.owner_id&&
    recoveryGuidance.shift_id===i.shift_id&&
    recoveryGuidance.continuity_head_sha256===i.continuity_head_sha256&&
    recoveryGuidance.read_only===true&&
    recoveryGuidance.recovery_verified===false&&
    recoveryGuidance.original_job_completed===false&&
    recoveryGuidance.future?.automatically_executable===false&&
    ACTION.test(recoveryGuidance.future?.next_governed_action||'')&&
    !byWork.get(recoveryGuidance.original_work_id)?.original_job_completed&&
    i.obligations.some(o=>o.original_work_id===recoveryGuidance.original_work_id&&
      o.source_ref===recoveryGuidance.source_ref))
  recovery={original_work_id:recoveryGuidance.original_work_id,
   source_ref:recoveryGuidance.source_ref,
   next_governed_action:recoveryGuidance.future.next_governed_action};
 const pending=frozen(i.obligations.filter(o=>
  !byWork.get(o.original_work_id)?.original_job_completed).map(o=>({
  original_work_id:o.original_work_id,source_ref:o.source_ref,
  status:o.original_work_id?'ORIGINAL_WORK_STILL_OPEN':
   'SOURCE_NOT_INDEPENDENTLY_ADMITTED',
  decision:o.decision,next_governed_action:
   recovery!==null&&recovery.original_work_id===o.original_work_id&&recovery.source_ref===o.source_ref?
    recovery.next_governed_action:o.next_governed_action,
  evidence_not_authority:true
 })));
 const verified=frozen([...byWork.values()].filter(x=>
  x.original_job_completed).map(x=>({
  original_work_id:x.original_work_id,source_ref:x.source_ref,
  status:'INDEPENDENTLY_SETTLED_UNIVERSE_PAST',
  universe_outcome_event_id:x.verified_universe_outcome_event_id,
  parent_settlement_receipt_id:x.parent_settlement_receipt_id,
  verified_provider_comment_url:x.verified_provider_comment_url,
  independently_verified:true
 })));
 const nextAttention=recovery||pending[0]||null;
 // The same return proves why a finished original is fenced at the next
 // qualification. Any separate Future preparation remains a proposal.
 const future=canonicalView.time_horizon?.future;
 const permittedPreparation=nextAttention!==null&&future?.status==='GOVERNED_PREPARATIONS_NOT_AUTHORIZED_EXECUTION'&&
  Array.isArray(future.preparations)?future.preparations.filter(p=>
   p.source_ref===nextAttention.source_ref&&p.original_work_id===nextAttention.original_work_id&&
   p.proposed_next_action===nextAttention.next_governed_action&&
   p.automatically_executable===false&&p.expected_outcome_verified===false):[];
 const spineReturn=terminalReturns.length?Object.freeze({
  status:'EXACT_UNIVERSE_RETURN_CONSUMED_BY_SPINE_QUALIFICATION',
  owner_id:i.owner_id,shift_id:i.shift_id,continuity_root_id:i.continuity_root_id,
  continuity_head_sha256:i.continuity_head_sha256,revision:i.revision,
  past:Object.freeze(terminalReturns),
  present:Object.freeze({terminal_originals_excluded_from_pending:terminalReturns.length,
   pending_originals:pending.length}),
  future:permittedPreparation.length===1?Object.freeze({
   original_work_id:permittedPreparation[0].original_work_id,source_ref:permittedPreparation[0].source_ref,
   proposed_next_action:permittedPreparation[0].proposed_next_action,automatically_executable:false}):null,
  read_only:true,execution_authorized:false,shift_continued_by_read:false
 }):null;
 // These are deliberately bounded, source-bound Universe observations.
 // Ordinary Chat may use them as evidence, but must not execute their hints.
 const signalReturn=(x)=>inspectOperationalSignalReturn({guard:sharedContinuityGuard,ownerId:i.owner_id,shiftId:i.shift_id,
  rootId:i.continuity_root_id,head:i.continuity_head_sha256,revision:i.revision,sourceRef:x.source_ref,originalWorkId:x.original_work_id,
  outcome:byWork.get(x.original_work_id)||null});
 const observations=frozen([
  ...verified.map(x=>({
   entry_id:'reality:final-loop:universe:'+x.universe_outcome_event_id,
   event_kind:'owner_independent_original_job_final_receipt',
   source_kind:'CANONICAL_FINAL_LOOP_ATOMIC_UNIVERSE_SETTLEMENT_READBACK',
   source_ref:x.source_ref,original_work_id:x.original_work_id,
   settlement_receipt_id:x.parent_settlement_receipt_id,
   settlement_outcome_event_id:x.universe_outcome_event_id,
   independent_original_settlement_verified:true,
   // Carry knowledge time only from the exact persisted outcome. The
   // independently observed external effective time may still be unknown.
   assertion_time:experiences.find(e=>e.original_work_id===x.original_work_id&&
    e.source_ref===x.source_ref&&e.source_outcome_event_id===x.universe_outcome_event_id)
     ?.verified_experience_anchor?.assertion_time??null,
   effective_time:null,
   // Carry the already crosschecked learning evidence on this same receipt;
   // do not create a second observation or imply an improved capability.
   verified_experience:experiences.find(e=>e.original_work_id===x.original_work_id&&
    e.source_ref===x.source_ref&&e.source_outcome_event_id===x.universe_outcome_event_id)||null,
   operational_signal_integrity:signalReturn(x),
   original_job_completed:true,execution_authorized:false,
   installation_authorized:false,production_changed:false,
   summary:'Independently settled original '+x.original_work_id+
    ' with Universe event '+x.universe_outcome_event_id+
    ' and parent receipt '+x.parent_settlement_receipt_id+'.'
  })),
  ...pending.slice(0,8).map(x=>({
   entry_id:'reality:final-loop:pending:'+(x.original_work_id||
    encodeURIComponent(x.source_ref)),
   event_kind:'owner_final_loop_continuity_obligation_pending',
   source_kind:'CANONICAL_SIGNED_FINAL_LOOP_UNFINISHED_READBACK',
   source_ref:x.source_ref,original_work_id:x.original_work_id,
   independent_original_settlement_verified:false,
   operational_signal_integrity:signalReturn(x),
   original_job_completed:false,execution_authorized:false,
   installation_authorized:false,production_changed:false,
   summary:'Unfinished Final Loop '+(x.original_work_id||'source')+
    '; current decision '+x.decision+
    '; next governed evidence step '+x.next_governed_action+
    '. No owner consent or execution is implied.'
  }))
 ]);
 return output('FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY',{
  owner_id:i.owner_id,shift_id:i.shift_id,
  continuity_root_id:i.continuity_root_id,
  continuity_head_sha256:i.continuity_head_sha256,revision:i.revision,
  verified_parent_count:verified.length,
  unfinished_obligation_count:pending.length,
  verified_outcomes:verified,unfinished_obligations:pending,
  recorded_verified_experience_count:experiences.length,
  verified_next_qualification_application_count:experiences.filter(x=>x.next_qualification_application_verified===true).length,
  verified_experiences:Object.freeze(experiences),
  persistent_learning_improvement_verified:false,
  observations,
  next_attention:nextAttention,
  continuity_spine_return:spineReturn,
  universe_readback_verified:true,
  shared_continuity_guard_crosschecked:sharedContinuityGuard!==null,
  no_verified_parent_is_not_shift_completion:true
 });
}
