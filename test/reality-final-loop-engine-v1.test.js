import test from 'node:test';
import assert from 'node:assert/strict';
import {
 evaluateRealityFinalLoopEngine,evaluateRealityFinalLoopChildRecovery,
 REALITY_FINAL_LOOP_ENGINE_VERSION
} from '../src/reality-shift-unified-execution-controller-v1.js';

const owner='aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa';
const shift='bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb';
const root='cccccccc-cccc-4ccc-cccc-cccccccccccc';
const work1='work:'+'1'.repeat(32),work2='work:'+'2'.repeat(32);
const hash=x=>'sha256:'+x.repeat(64);
const time='2026-11-22T22:00:00Z';
const now='2026-11-22T22:01:00Z';
const issue=n=>'https://github.com/maloney2323/Reality/issues/'+n;
const pr=n=>'https://github.com/maloney2323/Reality/pull/'+n;
const jobs=[
 {source_step_index:2,source_ref:issue(300),original_kind:'REAL_ENGINEERING_REPAIR_ORIGINAL',
  phase:'SOURCE_ADMITTED',original_work_id:work1,
  next_governed_action:'GENERATE_AND_TEST_ORIGINAL',
  independent_source_proof_verified:true,source_proof_sha256:hash('a'),
  capability_installation_authorized:false,provider_effect_claimed_by_graph:false,
  original_job_completed_by_graph:false},
 {source_step_index:3,source_ref:pr(301),original_kind:'REAL_PR_REVIEW_ORIGINAL',
  phase:'PREPARED',original_work_id:work2,
  next_governed_action:'INDEPENDENTLY_REVIEW_ORIGINAL',
  independent_source_proof_verified:true,source_proof_sha256:hash('b'),
  capability_installation_authorized:false,provider_effect_claimed_by_graph:false,
  original_job_completed_by_graph:false}
];
const graph={
 status:'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',owner_id:owner,shift_id:shift,
 plan_fingerprint:hash('c'),completion_bound:true,selected_sources:2,
 execution_scope_from_owner_warrant_only:true,new_job_created:false,
 installation_authorized:false,original_job_completed_by_graph:false,
 production_changed:false,jobs
};
const proof=(item)=>({
 original_work_id:item.original_work_id,source_ref:item.source_ref,
 acceptance_contract_sha256:hash('d'),continuity_head_sha256:hash('e'),
 ledger_revision:1,original_settled:false,
 evidence:{independently_verified:true,receipt_sha256:hash('f'),observed_at:time},
 authority:{status:'EXACT_WARRANT_VERIFIED',owner_id:owner,
  original_work_id:item.original_work_id,acceptance_contract_sha256:hash('d'),
  independently_verified:true,receipt_sha256:hash('0'),claim_consumed:false,
  permitted_effects:['READ','PREPARE'],requested_effects:['READ']},
 capacity:{status:'SIGNED_WORKER_HANDLER_ATTESTED',independently_attested:true,
  receipt_sha256:hash('1'),scheduled_worker_observed:true},
 outcome:{status:'NOT_VERIFIED'},universe:{independently_reconciled:false},
 blocker:null
});
const ledger=(ps=jobs.map(proof))=>({
 status:'OWNER_SHIFT_FINAL_LOOP_LEDGER_INDEPENDENT_READ',
 read_only:true,independent_owner_scope_verified:true,owner_id:owner,
 shift_id:shift,plan_fingerprint:hash('c'),
 continuity_root_id:root,head_sha256:hash('e'),
 acceptance_contract_sha256:hash('d'),acceptance_frozen:true,
 owner_acceptance_verified:true,revision:1,observed_at:time,
 installation_authorized:false,production_changed:false,jobs:ps
});
const run=(l=ledger(),g=graph,extras={})=>
 evaluateRealityFinalLoopEngine({graph:g,ledger:l,now,...extras});

test('Final Loop Engine is bound to existing unified shift, not a new worker or warrant',()=>{
 const r=run();
 assert.equal(r.schema,REALITY_FINAL_LOOP_ENGINE_VERSION);
 assert.equal(r.status,'CANONICAL_FINAL_LOOP_DECISIONS_READY');
 assert.deepEqual(r.decisions.map(x=>x.decision),['ADVANCE','ADVANCE']);
 assert.equal(r.decisions[0].next_governed_action,
  'CLAIM_ONE_USE_GOVERNED_EXECUTION_FOR_SAME_ORIGINAL');
 assert.equal(r.decisions[0].execution_authorized_by_engine,false);
 assert.equal(r.decisions[0].atomic_service_transition_required,true);
 assert.equal(r.decisions[0].qualification_verdict.disposition,'ELIGIBLE_FOR_ATOMIC_CLAIM');
 assert.equal(r.decisions[0].qualification_verdict.execution_authorized,false);
 assert.equal(r.decisions[0].qualification_verdict.provider_idempotency_posture_verified,false);
 assert.equal(r.canonical_ledger_mutated,false);
 assert.equal(r.all_selected_settled,false);
 assert.equal(r.shift_completed,false);
});

test('missing ledger cannot create original authority or an execution path',()=>{
 const r=run(null);
 assert.equal(r.status,'CANONICAL_LEDGER_UNVERIFIED');
 assert.deepEqual(r.decisions.map(x=>x.decision),['SUSPEND','SUSPEND']);
 assert.equal(r.installation_authorized,false);
});

test('one job can recover without blocking unrelated ready job',()=>{
 const p=jobs.map(proof);
 p[0].blocker={status:'FROZEN_REPRODUCED',independently_attested:true,
  receipt_sha256:hash('5'),provider_effect_uncertain:false,
  recovery_permitted_without_new_authority:true};
 const r=run(ledger(p));
 assert.deepEqual(r.decisions.map(x=>x.decision),['RECOVER','ADVANCE']);
 assert.equal(r.decisions[0].original_work_id,work1);
 assert.equal(r.decisions[1].original_work_id,work2);
 assert.equal(r.all_selected_settled,false);
});

test('uncertain provider effects are fenced, never automatically retried',()=>{
 const p=jobs.map(proof);
 p[0].blocker={status:'PROVIDER_EFFECT_UNCERTAIN',
  independently_attested:true,receipt_sha256:hash('6'),
  provider_effect_uncertain:true,recovery_permitted_without_new_authority:true};
 const r=run(ledger(p));
 assert.equal(r.decisions[0].decision,'SUSPEND');
 assert.equal(r.decisions[0].next_governed_action,
  'RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY');
 assert.equal(r.decisions[0].retry_external_effects_authorized,false);
 assert.equal(r.decisions[1].decision,'ADVANCE');
});

test('unattested blocker is not an invented capability gap',()=>{
 const p=jobs.map(proof);
 p[0].blocker={status:'SOME_PROBLEM',independently_attested:false};
 assert.equal(run(ledger(p)).decisions[0].decision,'REFRESH');
});

test('capability acquisition remains gated on independent missing-capacity evidence',()=>{
 const p=jobs.map(proof);
 p[0].capacity={status:'INDEPENDENT_CAPABILITY_MISSING',
  independently_attested:true,receipt_sha256:hash('9')};
 const r=run(ledger(p));
 assert.equal(r.decisions[0].decision,'RECOVER');
 assert.equal(r.decisions[0].next_governed_action,
  'QUALIFY_MISSING_CAPABILITY_WITH_EXISTING_GOVERNED_ENGINE');
 assert.equal(r.decisions[0].required_capability_review,'REUSE_CONNECT_ACTIVATE_OR_REPAIR_BEFORE_BUILD');
 assert.equal(r.decisions[0].implementation_absence_proven,false);
 assert.equal(r.decisions[0].capability_development_authorized,false);
 for(const row of [r.time_horizon.present.obligations[0],r.time_horizon.future.preparations[0]]){
  assert.equal(row.required_capability_review,'REUSE_CONNECT_ACTIVATE_OR_REPAIR_BEFORE_BUILD');
  assert.equal(row.implementation_absence_proven,false);
  assert.equal(row.capability_development_authorized,false);
 }
 assert.equal(r.decisions[0].installation_authorized,false);
 p[0].capacity={status:'INDEPENDENT_CAPABILITY_MISSING',
  independently_attested:false,receipt_sha256:hash('9')};
 assert.equal(run(ledger(p)).decisions[0].decision,'REFRESH');
});

test('authority cannot widen the approved effect scope',()=>{
 const p=jobs.map(proof);
 p[0].authority.requested_effects=['INSTALL_PREVIEW'];
 const r=run(ledger(p));
 assert.equal(r.decisions[0].decision,'SUSPEND');
 assert.equal(r.decisions[0].new_authority_granted,false);
});

test('outcome receipt is not settlement until independent Universe reconciliation',()=>{
 const p=jobs.map(proof);
 p[0].outcome={status:'INDEPENDENT_FINAL_VERIFIED',
  verifier_independent:true,original_work_id:work1,
  acceptance_contract_sha256:hash('d'),receipt_sha256:hash('a')};
 let r=run(ledger(p));
 assert.equal(r.decisions[0].decision,'ADVANCE');
 assert.equal(r.decisions[0].next_governed_action,
  'RECONCILE_INDEPENDENT_ORIGINAL_RECEIPT_TO_UNIVERSE');
 p[0].universe={independently_reconciled:true,receipt_sha256:hash('b'),
  original_work_id:work1,outcome_receipt_sha256:hash('a')};
 r=run(ledger(p));
 assert.equal(r.decisions[0].decision,'SETTLE');
 assert.equal(r.decisions[0].independent_settlement_committed,false);
 assert.equal(r.decisions[0].original_job_completed,false);
 assert.equal(r.all_selected_settled,false);
 assert.equal(r.all_originals_independently_settlement_eligible,false);
});

test('independent final receipt from another original or acceptance contract cannot settle',()=>{
 const p=jobs.map(proof);
 p[0].outcome={status:'INDEPENDENT_FINAL_VERIFIED',
  verifier_independent:true,original_work_id:work2,
  acceptance_contract_sha256:hash('d'),receipt_sha256:hash('a')};
 p[0].universe={independently_reconciled:true,receipt_sha256:hash('b')};
 assert.equal(run(ledger(p)).decisions[0].decision,'SUSPEND');
 p[0].outcome.original_work_id=work1;
 p[0].outcome.acceptance_contract_sha256=hash('f');
 assert.equal(run(ledger(p)).decisions[0].decision,'SUSPEND');
});

test('independent outcome alone does not bypass authority and capacity proofs',()=>{
 const p=jobs.map(proof);
 p[0].outcome={status:'INDEPENDENT_FINAL_VERIFIED',
  verifier_independent:true,original_work_id:work1,
  acceptance_contract_sha256:hash('d'),receipt_sha256:hash('a')};
 p[0].universe={independently_reconciled:true,receipt_sha256:hash('b'),
  original_work_id:work1,outcome_receipt_sha256:hash('a')};
 p[0].authority.independently_verified=false;
 let r=run(ledger(p));
 assert.equal(r.decisions[0].decision,'SUSPEND');
 assert.equal(r.decisions[0].next_governed_action,
  'RECHECK_FROZEN_ORIGINAL_AUTHORITY_BEFORE_SETTLEMENT');
 assert.equal(r.decisions[1].decision,'ADVANCE');
 p[0].authority.independently_verified=true;
 p[0].capacity.scheduled_worker_observed=false;
 r=run(ledger(p));
 assert.equal(r.decisions[0].decision,'SUSPEND');
 assert.equal(r.decisions[0].next_governed_action,
  'RECHECK_INDEPENDENT_EXECUTION_CAPACITY_BEFORE_SETTLEMENT');
 assert.equal(r.all_originals_independently_settlement_eligible,false);
});

test('foreign Universe return cannot settle and already settled original is never re-issued',()=>{
 const p=jobs.map(proof);
 p[0].outcome={status:'INDEPENDENT_FINAL_VERIFIED',
  verifier_independent:true,original_work_id:work1,
  acceptance_contract_sha256:hash('d'),receipt_sha256:hash('a')};
 p[0].universe={independently_reconciled:true,receipt_sha256:hash('b'),
  original_work_id:work2,outcome_receipt_sha256:hash('a')};
 assert.equal(run(ledger(p)).decisions[0].decision,'ADVANCE');
 p[0].universe.original_work_id=work1;
 p[0].original_settled=true;
 const r=run(ledger(p));
 assert.equal(r.decisions[0].decision,'SUSPEND');
 assert.equal(r.decisions[0].next_governed_action,
  'INDEPENDENTLY_READ_PREVIOUS_ATOMIC_SETTLEMENT_NO_REPLAY');
 assert.equal(r.decisions[0].original_job_completed,false);
});

test('stale source evidence or changed causal head leads to REFRESH, not replay',()=>{
 const p=jobs.map(proof);
 p[0].evidence.observed_at='2026-11-22T21:40:00Z';
 assert.equal(run(ledger(p)).decisions[0].decision,'REFRESH');
 const checkpoint={shift_id:shift,acceptance_contract_sha256:hash('d'),
  head_sha256:hash('f'),revision:1};
 const r=run(ledger(),graph,{previousCheckpoint:checkpoint});
 assert.deepEqual(r.decisions.map(x=>x.decision),['REFRESH','REFRESH']);
});

test('foreign, duplicate, or rewritten originals are rejected without action',()=>{
 const p=jobs.map(proof);
 p[1].original_work_id=work1;
 assert.equal(run(ledger(p)).status,'CANONICAL_LEDGER_UNVERIFIED');
 const x=jobs.map(proof);
 x[0].acceptance_contract_sha256=hash('a');
 assert.equal(run(ledger(x)).status,'CANONICAL_LEDGER_UNVERIFIED');
 const y=jobs.map(proof);
 y[0].source_ref=issue(999);
 assert.equal(run(ledger(y)).status,'CANONICAL_LEDGER_UNVERIFIED');
});

test('no original is created for a source pending admission',()=>{
 const g={...graph,jobs:[{...jobs[0],original_work_id:null,
  original_kind:'SOURCE_REVIEW_NOT_YET_AN_EXECUTABLE_ORIGINAL',phase:'NOT_ADMITTED'}],
  selected_sources:1};
 const r=run(ledger([]),g);
 assert.equal(r.decisions[0].decision,'SUSPEND');
 assert.equal(r.decisions[0].next_governed_action,'QUALIFY_CANONICAL_ORIGINAL_WORK');
 assert.equal(r.decisions[0].original_job_completed,false);
});

test('all independently proven jobs request settlement but are not declared settled',()=>{
 const p=jobs.map(proof);
 for(const x of p){
  x.outcome={status:'INDEPENDENT_FINAL_VERIFIED',verifier_independent:true,
   original_work_id:x.original_work_id,
   acceptance_contract_sha256:hash('d'),receipt_sha256:hash('a')};
  x.universe={independently_reconciled:true,receipt_sha256:hash('b'),
   original_work_id:x.original_work_id,outcome_receipt_sha256:hash('a')};
 }
 const r=run(ledger(p));
 assert.equal(r.all_originals_independently_settlement_eligible,true);
 assert.deepEqual(r.decisions.map(x=>x.decision),['SETTLE','SETTLE']);
 assert.equal(r.shift_completed,false);
});

const parentSourcePlan=(item=jobs[0])=>{
 const total=17,scopes=[];
 for(let first=0;first<total;first+=8){
  const files=Array.from({length:Math.min(8,total-first)},(_,i)=>({
   path:'src/example-'+(first+i)+'.js',status:'modified',
   blob_sha:'f'.repeat(40),patch_proof_verified:false
  }));
  scopes.push({index:scopes.length,file_count:files.length,
   proposed_scope_sha256:hash(String(scopes.length+1)),
   source_head_sha:'a'.repeat(40),
   proposed_only:true,native_child_original_admitted:false,
   child_execution_authorized:false,files});
 }
 return {owner_id:owner,shift_id:shift,source_ref:item.source_ref,
  original_work_id:item.original_work_id,
  native_phase:item.phase,
  frozen_source_proof_sha256:item.source_proof_sha256,
  source_manifest_sha256:hash('7'),live_head_sha:'a'.repeat(40),
  read_only:true,proposed_only:true,
  parent_obligation_remains_open:true,
  native_admission_unchanged:true,
  worker_claim_consumed:false,owner_approval_granted:false,
  original_job_completed:false,source_manifest_complete:true,
  independent_review_completed:false,cross_scope_review_verified:false,
  manifest_file_count:total,bounded_scope_count:scopes.length,
  bounded_scopes:scopes};
};
const childReadback=(plan)=>({
 schema:'reality-final-loop-independent-child-readback-v1',
 independent_service_readback_verified:true,
 owner_id:owner,shift_id:shift,
 parent_original_work_id:work1,parent_source_ref:plan.source_ref,
 source_manifest_sha256:plan.source_manifest_sha256,
 source_head_sha:plan.live_head_sha,
 acceptance_contract_sha256:hash('d'),
 authority:{independently_verified:true,owner_id:owner,
  parent_original_work_id:work1,
  acceptance_contract_sha256:hash('d'),receipt_sha256:hash('9'),
  permitted_effects:['READ','PREPARE'],requested_effects:['READ']},
 capacity:{independently_attested:true,scheduled_worker_observed:true,
  receipt_sha256:hash('8')},
 provider_effect_uncertain:false,
 children:plan.bounded_scopes.map((x,i)=>({
  index:i,scope_sha256:x.proposed_scope_sha256,
  parent_original_work_id:work1,
  source_manifest_sha256:plan.source_manifest_sha256,
  acceptance_contract_sha256:hash('d'),
  phase:'VERIFIED',child_original_work_id:'work:'+String(i+3).repeat(32),
  independently_verified:true,verifier_independent:true,
  independent_receipt_sha256:hash('6')
 })),
 cross_scope:{independently_verified:true,receipt_sha256:hash('5')}
});
test('one Final Loop controller owns parent/child recovery and rejects plan-only admission',()=>{
 const parent={...jobs[0],phase:'BLOCKED'};
 const plan=parentSourcePlan(parent);
 const p=jobs.map(proof);p[0].child_recovery={source_plan:plan};
 const g={...graph,jobs:[parent,jobs[1]]};
 const x=run(ledger(p),g);
 assert.equal(x.decisions[0].decision,'SUSPEND');
 assert.equal(x.decisions[0].next_governed_action,
  'BIND_SIGNED_PARENT_ACCEPTANCE_AND_CHILD_AUTHORITY');
 assert.equal(x.decisions[1].decision,'ADVANCE');
 assert.equal(x.decisions[0].original_job_completed,false);
 const policy=evaluateRealityFinalLoopChildRecovery({
  parent,sourcePlan:plan,ownerId:owner,shiftId:shift});
 assert.equal(policy.schema,'reality-final-loop-child-policy-v1');
 assert.equal(policy.proposed_child_scope_count,3);
 assert.equal(policy.parent_obligation_remains_open,true);
 assert.equal(policy.child_original_admitted_by_engine,false);
});
test('complete verified children cannot replace independent final parent receipt',()=>{
 const parent={...jobs[0],phase:'BLOCKED'};
 const plan=parentSourcePlan(parent),independentChildren=childReadback(plan);
 const p=jobs.map(proof);
 p[0].child_recovery={source_plan:plan,independent_children:independentChildren};
 const g={...graph,jobs:[parent,jobs[1]]};
 let r=run(ledger(p),g);
 assert.equal(r.decisions[0].decision,'ADVANCE');
 assert.equal(r.decisions[0].next_governed_action,
  'INDEPENDENTLY_VERIFY_PARENT_ACCEPTANCE_AND_UNIVERSE');
 assert.equal(r.all_originals_independently_settlement_eligible,false);
 p[0].outcome={status:'INDEPENDENT_FINAL_VERIFIED',
  verifier_independent:true,original_work_id:work1,
  acceptance_contract_sha256:hash('d'),receipt_sha256:hash('a')};
 r=run(ledger(p),g);
 assert.equal(r.decisions[0].decision,'ADVANCE');
 assert.equal(r.decisions[0].next_governed_action,
  'RECONCILE_INDEPENDENT_ORIGINAL_RECEIPT_TO_UNIVERSE');
 p[0].universe={independently_reconciled:true,
  original_work_id:work1,outcome_receipt_sha256:hash('a'),
  receipt_sha256:hash('b')};
 r=run(ledger(p),g);
 assert.equal(r.decisions[0].decision,'SETTLE');
 assert.equal(r.decisions[0].independent_settlement_committed,false);
 assert.equal(r.decisions[0].original_job_completed,false);
});
test('partially verified children recover only under independent same-parent readback',()=>{
 const parent={...jobs[0],phase:'BLOCKED'};
 const plan=parentSourcePlan(parent),proofs=childReadback(plan);
 proofs.children[1].phase='ADMITTED';
 delete proofs.children[1].independently_verified;
 const r=evaluateRealityFinalLoopChildRecovery({
  parent,sourcePlan:plan,independentChildren:proofs,
  ownerId:owner,shiftId:shift,acceptanceContractSha256:hash('d')});
 assert.equal(r.decision,'RECOVER');
 assert.equal(r.next_governed_action,
  'CONTINUE_NEXT_AUTHORIZED_CHILD_WITH_ATOMIC_CLAIM');
 assert.equal(r.verified_child_count,2);
 assert.equal(r.execution_authorized,false);
});
test('no child approval from unadmitted parents, provider uncertainty or source drift',()=>{
 const parent={...jobs[0],phase:'BLOCKED'},plan=parentSourcePlan(parent);
 const options={ownerId:owner,shiftId:shift,sourcePlan:plan};
 const notAdmitted={...parent,original_work_id:null,phase:'NOT_ADMITTED'};
 const r=evaluateRealityFinalLoopChildRecovery({
  ...options,parent:notAdmitted,sourcePlan:parentSourcePlan(notAdmitted)});
 assert.equal(r.decision,'SUSPEND');
 assert.equal(r.next_governed_action,'ADMIT_EXACT_PARENT_ORIGINAL_BEFORE_RECOVERY');
 const publishing={...parent,phase:'PUBLISHING'};
 const q=evaluateRealityFinalLoopChildRecovery({
  ...options,parent:publishing,sourcePlan:parentSourcePlan(publishing)});
 assert.equal(q.next_governed_action,'RECONCILE_PARENT_PROVIDER_EFFECT_WITHOUT_REPLAY');
 const drift=evaluateRealityFinalLoopChildRecovery({
  ...options,parent,sourcePlan:{...plan,source_manifest_sha256:'bad'}});
 assert.equal(drift.decision,'REFRESH');
 const missing=evaluateRealityFinalLoopChildRecovery({
  ...options,parent,sourcePlan:{...plan,bounded_scopes:plan.bounded_scopes.slice(1)}});
 assert.equal(missing.decision,'REFRESH');
});
test('foreign child ledger, uncertain effects and missing cross-scope proof fail closed',()=>{
 const parent={...jobs[0],phase:'BLOCKED'};
 const plan=parentSourcePlan(parent),children=childReadback(plan);
 const base={parent,sourcePlan:plan,ownerId:owner,shiftId:shift,
  acceptanceContractSha256:hash('d')};
 const wrong=evaluateRealityFinalLoopChildRecovery({
  ...base,independentChildren:{...children,owner_id:root}});
 assert.equal(wrong.decision,'SUSPEND');
 const uncertain=evaluateRealityFinalLoopChildRecovery({
  ...base,independentChildren:{...children,provider_effect_uncertain:true}});
 assert.equal(uncertain.next_governed_action,
  'RECONCILE_CHILD_PROVIDER_EFFECT_WITHOUT_REPLAY');
 const integration=evaluateRealityFinalLoopChildRecovery({
  ...base,independentChildren:{...children,cross_scope:{independently_verified:false}}});
 assert.equal(integration.decision,'ADVANCE');
 assert.equal(integration.next_governed_action,
  'INDEPENDENTLY_VERIFY_CROSS_CHILD_INTEGRATION');
});

test('child effects cannot widen parent owner authority or bypass uncertain parent effects',()=>{
 const parent={...jobs[0],phase:'BLOCKED'};
 const plan=parentSourcePlan(parent),children=childReadback(plan);
 const scope={parent,sourcePlan:plan,independentChildren:children,
  ownerId:owner,shiftId:shift,acceptanceContractSha256:hash('d')};
 const bad=evaluateRealityFinalLoopChildRecovery({...scope,
  independentChildren:{...children,authority:{
   ...children.authority,requested_effects:['INSTALL_PREVIEW']}}});
 assert.equal(bad.decision,'SUSPEND');
 assert.equal(bad.execution_authorized,false);
 const ps=jobs.map(proof);
 ps[0].child_recovery={source_plan:plan,independent_children:children};
 ps[0].blocker={status:'PROVIDER_EFFECT_UNCERTAIN',
  independently_attested:true,receipt_sha256:hash('6'),
  provider_effect_uncertain:true,recovery_permitted_without_new_authority:true};
 const g={...graph,jobs:[parent,jobs[1]]};
 const r=run(ledger(ps),g);
 assert.equal(r.decisions[0].decision,'SUSPEND');
 assert.equal(r.decisions[0].next_governed_action,
  'RECONCILE_PARENT_PROVIDER_EFFECT_WITHOUT_REPLAY');
 assert.equal(r.decisions[1].decision,'ADVANCE');
});


test('explicit pending settlement and unresolved recovery never become another execution claim',()=>{
 for(const status of ['SETTLEMENT_PENDING_VERIFICATION','UNRESOLVED_RECOVERY']){
  const p=jobs.map(proof);p[0].outcome={status};
  const r=run(ledger(p));
  assert.equal(r.decisions[0].settlement_disposition,status);
  assert.equal(r.decisions[0].decision,'SUSPEND');
  assert.equal(r.decisions[0].reexecution_grant_required,true);
  assert.equal(r.decisions[0].retry_external_effects_authorized,false);
  assert.equal(r.decisions[0].verified_learning_eligible,false);
  assert.equal(r.decisions[1].decision,'ADVANCE');
  assert.equal(r.shift_completed,false);
 }
});


test('pending outcome takes precedence over parent child recovery routing',()=>{
 const parent={...jobs[0],phase:'BLOCKED'};
 const plan=parentSourcePlan(parent);
 const p=jobs.map(proof);p[0].child_recovery={source_plan:plan};
 p[0].outcome={status:'SETTLEMENT_PENDING_VERIFICATION'};
 const r=run(ledger(p),{...graph,jobs:[parent,jobs[1]]});
 assert.equal(r.decisions[0].next_governed_action,'RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY');
 assert.equal(r.decisions[0].settlement_disposition,'SETTLEMENT_PENDING_VERIFICATION');
 assert.equal(r.decisions[1].decision,'ADVANCE');
});


test('same Final Loop qualification and pending disposition reach executive attention without granting claims',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const p=jobs.map(proof);p[0].outcome={status:'UNRESOLVED_RECOVERY'};
 const r=run(ledger(p)),h=r.time_horizon;
 assert.equal(h.present.pending_provider_outcome_count,1);
 assert.equal(h.present.atomic_claim_candidate_count,1);
 assert.equal(h.present.obligations[0].settlement_disposition,'UNRESOLVED_RECOVERY');
 assert.equal(h.present.obligations[1].qualification_verdict.continuity_revision,1);
 const guard={status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',read_only:true,execution_authorized:false,
  transition_committed:false,original_job_completed:false,owner_id:owner,shift_id:shift,continuity_root_id:root,
  continuity_head_sha256:hash('e'),revision:1,observation_sha256:hash('2'),handoffs:jobs.map(j=>({source_ref:j.source_ref,
   original_work_id:j.original_work_id,continuity_identity_verified:true,qualifier_digest_verified:true,
   independent_original_outcome_verified:false,execution_authorized:false}))};
 const x=Universe.projectRealityFinalLoopExecutiveBrief({timeHorizon:h,sharedContinuityGuard:guard});
 assert.equal(x.primary_attention.original_work_id,work1);
 assert.equal(x.atomic_claim_candidates.length,1);assert.equal(x.atomic_claim_candidates[0].original_work_id,work2);
 assert.equal(x.dependency_and_current_authority_recheck_required,true);assert.equal(x.execution_authorized,false);
});
