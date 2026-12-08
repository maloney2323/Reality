import {assertRealityUnifiedShiftGraph} from '../src/reality-shift-unified-execution-controller-v1.js';
import {projectOwnerFinalLoopTimeReadback} from '../src/reality-final-loop-owner-time-bridge-v1.js';
import {verifySharedFinalLoopContinuityGuard} from '../src/reality-final-loop-signed-worker-bridge-v1.js';
import {projectFinalLoopUniverseFeedback} from '../src/reality-final-loop-universe-feedback-v1.js';
import test from 'node:test';
import assert from 'node:assert/strict';
import {verifyFinalLoopCanonicalContinuityHandoff as verify}
 from '../src/reality-final-loop-canonical-handoff-v1.js';
import {projectRealityFinalLoopTimeHorizon as temporal}
 from '../src/reality-final-loop-time-horizon-v1.js';
import {projectRealityFinalLoopExecutiveBrief as executive}
 from '../src/reality-final-loop-executive-brief-v1.js';
const owner='aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa';
const shift='bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb';
const root='cccccccc-cccc-4ccc-cccc-cccccccccccc';
const hash=n=>'sha256:'+n.repeat(64);
const work='work:'+'1'.repeat(32);
const source='https://github.com/maloney2323/Reality/issues/301';
const time=Date.parse('2026-11-22T22:01:00Z');
const missing=[
 'FROZEN_CUSTOMER_ORIGINAL_ACCEPTANCE',
 'EXACT_ORIGINAL_EFFECT_AUTHORITY',
 'SCHEDULED_WORKER_CAPACITY_ATTESTATION',
 'INDEPENDENT_ORIGINAL_OUTCOME_AND_UNIVERSE_RECONCILIATION'
];
const proof={
 schema:'reality-final-loop-canonical-proof-readback-v1',
 status:'FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING',
 owner_id:owner,shift_id:shift,
 plan_fingerprint:hash('a'),frozen_shift_scope_sha256:hash('b'),
 continuity_root_id:root,continuity_head_sha256:hash('c'),
 revision:1,observed_at:'2026-11-22T22:00:00Z',
 missing_proofs:missing,
 read_only:true,independent_owner_scope_verified:true,
 owner_acceptance_verified:false,acceptance_frozen:false,
 acceptance_contract_sha256:null,
 execution_authorized:false,installation_authorized:false,
 original_job_completed:false,production_changed:false,
 jobs:[{
  source_ref:source,original_work_id:work,
  source_step_index:2,source_phase:'SOURCE_ADMITTED',
  native_next_governed_action:'GENERATE_AND_TEST_ORIGINAL',
  source_proof_sha256:hash('d'),independent_source_proof_verified:true,
  original_acceptance_verified:false,authority_proof_verified:false,
  capacity_proof_verified:false,final_outcome_verified:false,
  settlement_eligible:false,evidence_checkpoint_recorded_on_head:false
 }]
};
const sourceGraph={
 status:'UNIFIED_OWNER_JOB_CONTROL_READY',
 owner_id:owner,shift_id:shift,plan_fingerprint:hash('a'),
 installation_authorized:false,production_changed:false,
 jobs:[{source_ref:source,original_work_id:work,
  source_step_index:2,phase:'SOURCE_ADMITTED',
  next_governed_action:'GENERATE_AND_TEST_ORIGINAL',
  source_proof_sha256:hash('d'),independent_source_proof_verified:true}]
};
function bundle(raw=proof){
 const timeHorizon=temporal({engine:{
  schema:'reality-final-loop-owner-readback-v1',
  status:'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING',
  owner_id:owner,shift_id:shift,
  plan_fingerprint:raw.plan_fingerprint,
  frozen_shift_scope_sha256:raw.frozen_shift_scope_sha256,
  continuity_root_id:raw.continuity_root_id,
  continuity_head_sha256:raw.continuity_head_sha256,
  revision:raw.revision,missing_proofs:raw.missing_proofs,
  original_job_completed:false,shift_completed:false,
  installation_authorized:false,production_changed:false,
  decisions:raw.jobs.map(j=>({
   original_work_id:j.original_work_id,source_ref:j.source_ref,
   source_step_index:j.source_step_index,source_phase:j.source_phase,
   native_next_governed_action:j.native_next_governed_action,
   decision:'REFRESH',
   next_governed_action:
    'INDEPENDENTLY_BIND_FROZEN_ORIGINAL_GOAL_ACCEPTANCE_AND_FOUR_PROOFS',
   reason:'CUSTOMER_ORIGINAL_ACCEPTANCE_NOT_INDEPENDENTLY_PROVEN',
   transition_committed:false
  }))
 }});
 return {timeHorizon,executive:executive({timeHorizon})};
}
const check=(changes={})=>{
 const {timeHorizon,executive:brief}=bundle();
 return verify({
  proof,expectedOwnerId:owner,expectedShiftId:shift,
  expectedPlanFingerprint:hash('a'),sourceGraph,
  timeHorizon,executive:brief,now:time,...changes
 });
};
test('existing shift source proof Continuity time horizon and CEO brief share one bound capsule',()=>{
 const r=check();
 assert.equal(r.status,'CANONICAL_HANDOFF_CARRIED_WITH_UNFINISHED_PROOFS');
 assert.equal(r.canonical_handoff_verified,true);
 assert.equal(r.continuity_root_id,root);
 assert.deepEqual(r.missing_proofs,missing);
 assert.equal(r.source_count,1);
 assert.match(r.read_model_digest_sha256,/^sha256:[0-9a-f]{64}$/);
 assert.equal(r.original_acceptance_verified,false);
 assert.equal(r.execution_authorized,false);
 assert.equal(r.digest_is_not_independent_fact_proof,true);
 assert.equal(check().read_model_digest_sha256,r.read_model_digest_sha256);
});
test('cannot silently omit any proof obligation before CEO or Universe',()=>{
 const missingOne={...proof,missing_proofs:missing.slice(0,3)};
 const r=check({proof:missingOne});
 assert.equal(r.canonical_handoff_verified,false);
 assert.equal(r.status,'CANONICAL_HANDOFF_SCOPE_OR_REQUIRED_PROOFS_MISSING');
});
test('cross-root/shift/source tampering is rejected before a proposed next step',()=>{
 for(const input of [
  {proof:{...proof,continuity_root_id:owner}},
  {proof:{...proof,continuity_head_sha256:hash('f')}},
  {proof:{...proof,jobs:[{...proof.jobs[0],original_work_id:'work:'+'2'.repeat(32)}]}},
  {expectedOwnerId:root},
  {sourceGraph:{...sourceGraph,shift_id:root}}
 ]){
  const r=check(input);
  assert.equal(r.canonical_handoff_verified,false);
  assert.equal(r.execution_authorized,false);
 }
});
test('CEO cannot silently change Future into automatically executable work',()=>{
 const {timeHorizon,executive:brief}=bundle();
 const forged={...timeHorizon,future:{
  ...timeHorizon.future,
  preparations:[{...timeHorizon.future.preparations[0],
   automatically_executable:true}]
 }};
 const r=check({timeHorizon:forged,executive:brief});
 assert.equal(r.status,'CANONICAL_HANDOFF_FUTURE_OR_ORIGINAL_DECISION_DRIFT');
 assert.equal(r.canonical_handoff_verified,false);
});
test('a receipt checksum means payload equality, never a verified business outcome',()=>{
 const r=check();
 assert.equal(r.original_job_completed,false);
 assert.equal(r.shift_completed,false);
 assert.equal(r.owner_approval_recorded,false);
 assert.equal(r.digest_is_not_independent_fact_proof,true);
});

test('mixed native and pending connector source preserve one Continuity head through controller, temporal, CEO and Universe without fake authority',()=>{
 const ref='connector:calendar:dddddddd-dddd-4ddd-8ddd-dddddddddddd';
 const raw={...proof,jobs:[proof.jobs[0],{...proof.jobs[0],source_ref:ref,source_step_index:3,original_work_id:null,
  source_phase:'NOT_ADMITTED',source_proof_sha256:null,independent_source_proof_verified:false,native_next_governed_action:'QUALIFY_ORIGINAL_SOURCE'}]};
 const flags={capability_installation_authorized:false,original_job_completed_by_graph:false,provider_effect_claimed_by_graph:false};
 const g=assertRealityUnifiedShiftGraph({...sourceGraph,status:'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',
  completion_bound:true,execution_scope_from_owner_warrant_only:true,new_job_created:false,original_job_completed_by_graph:false,
  selected_sources:2,jobs:[{...sourceGraph.jobs[0],...flags,original_kind:'REAL_ENGINEERING_REPAIR_ORIGINAL'},
   {...flags,source_ref:ref,original_kind:'UNVERIFIED_SOURCE',source_step_index:3,original_work_id:null,phase:'NOT_ADMITTED',
    source_proof_sha256:null,independent_source_proof_verified:false,next_governed_action:'QUALIFY_ORIGINAL_SOURCE'}]});
 assert.equal(g.jobs.length,2);assert.equal(g.jobs[1].original_work_id,null);
 const v=projectOwnerFinalLoopTimeReadback({ownerId:owner,shiftId:shift,expectedPlanFingerprint:hash('a'),proof:raw,now:time});
 assert.equal(v.status,'FINAL_LOOP_OWNER_TIME_AND_EXECUTIVE_EVIDENCE_READY');
 assert.equal(v.time_horizon.present.obligations[1].source_admission_verified,false);
 assert.equal(v.time_horizon.future.preparations[1].automatically_executable,false);
 assert.equal(verify({proof:raw,expectedOwnerId:owner,expectedShiftId:shift,expectedPlanFingerprint:hash('a'),sourceGraph:g,timeHorizon:v.time_horizon,executive:v.executive,now:time}).canonical_handoff_verified,true);
 const fb=projectFinalLoopUniverseFeedback({canonicalView:v,parentOutcomes:{status:'FINAL_LOOP_OWNER_PARENT_OUTCOMES_READ_ONLY',owner_id:owner,shift_id:shift,read_only:true,owner_scope_verified:true,execution_authorized:false,outcomes:[],parent_delivery_count:0,verified_parent_count:0,unfinished_parent_count:0}});
 assert.equal(fb.unfinished_obligation_count,2);assert.equal(fb.execution_authorized,false);
 for(const invalid of [{...raw.jobs[1],original_work_id:'work:'+'f'.repeat(32)},{...raw.jobs[1],source_ref:'https://example.com/evil'},{...raw.jobs[1],independent_source_proof_verified:true}]){
  assert.equal(projectOwnerFinalLoopTimeReadback({ownerId:owner,shiftId:shift,expectedPlanFingerprint:hash('a'),proof:{...raw,jobs:[raw.jobs[0],invalid]},now:time}).owner_scope_verified,false);
 }
 const business={...g.jobs[1],original_kind:'REAL_REGISTERED_BUSINESS_ORIGINAL',original_work_id:'work:'+'f'.repeat(32),
  independent_source_proof_verified:true,source_proof_sha256:hash('f'),phase:'PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY',next_governed_action:'RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY'};
 const base={...sourceGraph,status:'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',completion_bound:true,execution_scope_from_owner_warrant_only:true,new_job_created:false,original_job_completed_by_graph:false,selected_sources:1};
 assert.equal(assertRealityUnifiedShiftGraph({...base,jobs:[business]}).pr_ready,false);
 for(const x of [{...business,phase:'PREPARED'},{...business,source_ref:source},{...business,original_kind:'REAL_PR_REVIEW_ORIGINAL'}])
  assert.throws(()=>assertRealityUnifiedShiftGraph({...base,jobs:[x]}),/REALITY_UNIFIED_SHIFT_/);
});
