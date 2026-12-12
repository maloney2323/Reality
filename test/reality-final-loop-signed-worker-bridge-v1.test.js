import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Universe} from '../src/reality-universe-interface-v1.js';
import {inspectFinalLoopOnExistingSignedWorker as inspect,
 recordOneFinalLoopEvidenceCheckpoint as record}
 from '../src/reality-final-loop-signed-worker-bridge-v1.js';
import {assertRealityUnifiedShiftGraph} from '../src/reality-shift-unified-execution-controller-v1.js';
import {projectRecoveryContractFromFinalLoop} from '../src/reality-final-loop-proof-carrying-recovery-v1.js';

const owner='aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa';
const shift='bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb';
const work='work:'+'1'.repeat(32);
const sha=n=>'sha256:'+n.repeat(64);
const source='https://github.com/maloney2323/Reality/issues/301';
const graph=assertRealityUnifiedShiftGraph({
 status:'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',
 owner_id:owner,shift_id:shift,plan_fingerprint:sha('c'),
 completion_bound:true,selected_sources:1,
 execution_scope_from_owner_warrant_only:true,new_job_created:false,
 installation_authorized:false,original_job_completed_by_graph:false,
 production_changed:false,jobs:[{
  source_step_index:2,source_ref:source,
  original_kind:'REAL_ENGINEERING_REPAIR_ORIGINAL',
  phase:'SOURCE_ADMITTED',original_work_id:work,
  source_proof_sha256:sha('a'),independent_source_proof_verified:true,
  next_governed_action:'GENERATE_AND_TEST_ORIGINAL',
  capability_installation_authorized:false,
  provider_effect_claimed_by_graph:false,
  original_job_completed_by_graph:false
 }]
});
const wake={status:'SHIFT_WORKER_PULSE_DURABLY_RECORDED',shift_id:shift};
const db={strictSecrets:true,project:'reality-test'};
const env={VERCEL_ENV:'preview',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'reality-test',
 REALITY_FINAL_LOOP_ENGINE_SHADOW_ENABLED:'true'};
const now='2026-11-22T22:01:00Z';
const proof={
 original_work_id:work,source_ref:source,
 acceptance_contract_sha256:sha('d'),
 continuity_head_sha256:sha('e'),ledger_revision:1,
 evidence:{independently_verified:true,receipt_sha256:sha('f'),
  observed_at:'2026-11-22T22:00:00Z'},
 authority:{status:'EXACT_WARRANT_VERIFIED',owner_id:owner,
  original_work_id:work,acceptance_contract_sha256:sha('d'),
  independently_verified:true,receipt_sha256:sha('7'),
  claim_consumed:false,requested_effects:['READ'],
  permitted_effects:['READ']},
 capacity:{status:'SIGNED_WORKER_HANDLER_ATTESTED',
  independently_attested:true,receipt_sha256:sha('8'),
  scheduled_worker_observed:true},
 outcome:{status:'NOT_VERIFIED'},universe:null,blocker:null,
 original_settled:false
};
const ledger={
 status:'OWNER_SHIFT_FINAL_LOOP_LEDGER_INDEPENDENT_READ',
 read_only:true,independent_owner_scope_verified:true,
 owner_id:owner,shift_id:shift,plan_fingerprint:sha('c'),
 continuity_root_id:'cccccccc-cccc-4ccc-cccc-cccccccccccc',
 head_sha256:sha('e'),acceptance_contract_sha256:sha('d'),
 acceptance_frozen:true,owner_acceptance_verified:true,
 observed_at:'2026-11-22T22:00:00Z',revision:1,
 installation_authorized:false,production_changed:false,jobs:[proof]
};
const caller=(read,options={})=>inspect({
 db,wake,graph,env,now,read,fetchImpl:async()=>{throw Error('NO_NETWORK');},
 ...options
});

test('disabled signed worker shadow makes zero provider calls',async()=>{
 let count=0;
 const r=await caller(async()=>{count++;throw Error('NOT_EXPECTED')},{
  env:{...env,REALITY_FINAL_LOOP_ENGINE_SHADOW_ENABLED:'false'}
 });
 assert.equal(r.status,'FINAL_LOOP_SHADOW_NOT_ENABLED');
 assert.equal(count,0);
 assert.equal(r.executor_invoked,false);
});

test('invalid signed wake never calls provider or evaluates ledger',async()=>{
 let count=0;
 const r=await caller(async()=>{count++;return null;},{
  wake:{...wake,shift_id:'dddddddd-dddd-4ddd-dddd-dddddddddddd'}
 });
 assert.equal(r.status,'FINAL_LOOP_SIGNED_WORKER_OWNER_SCOPE_UNVERIFIED');
 assert.equal(count,0);
});

test('reuses current DB shift graph and fences wrong lineage before reading proofs',async()=>{
 const drift={...graph,plan_fingerprint:sha('9')};
 let count=0;
 const r=await caller(async(db,name)=>{
  count++;assert.equal(name,'reality_read_current_shift_execution_graph_v1');
  return {...drift,status:'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',
   completion_bound:true,selected_sources:1,
   execution_scope_from_owner_warrant_only:true,
   new_job_created:false,original_job_completed_by_graph:false,
   jobs:[{...graph.jobs[0]}]};
 });
 assert.equal(count,1);
 assert.equal(r.status,'FINAL_LOOP_CANONICAL_SOURCE_GRAPH_DRIFT_FENCED');
 assert.equal(r.transition_committed,false);
});

test('uninstalled canonical proof RPC is a visible blocker, not fabricated success',async()=>{
 const r=await caller(async(db,name)=>{
  if(name==='reality_read_current_shift_execution_graph_v1')
   return {...graph,status:'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',
    completion_bound:true,selected_sources:1,
    execution_scope_from_owner_warrant_only:true,new_job_created:false,
    original_job_completed_by_graph:false,
    jobs:[{...graph.jobs[0]}]};
  assert.equal(name,'reality_read_current_final_loop_proof_envelope_v1');
  throw Error('RPC_NOT_YET_DEPLOYED');
 });
 assert.equal(r.status,'FINAL_LOOP_CANONICAL_PROOF_RPC_NOT_CONNECTED');
 assert.equal(r.next_governed_action,
  'CONNECT_SERVICE_ONLY_CANONICAL_ACCEPTANCE_AND_PROOF_READBACK');
 assert.equal(r.original_job_completed,false);
});

test('same signed shift with independent proof envelope only yields bounded decisions',async()=>{
 const r=await caller(async(db,name,payload)=>{
  if(name==='reality_read_current_shift_execution_graph_v1')
   return {...graph,status:'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',
    completion_bound:true,selected_sources:1,
    execution_scope_from_owner_warrant_only:true,new_job_created:false,
    original_job_completed_by_graph:false,
    jobs:[{...graph.jobs[0]}]};
  assert.equal(name,'reality_read_current_final_loop_proof_envelope_v1');
  assert.deepEqual(payload,{p_shift_id:shift});
  return ledger;
 });
 assert.equal(r.status,'CANONICAL_FINAL_LOOP_DECISIONS_READY');
 assert.equal(r.decisions[0].decision,'ADVANCE');
 assert.equal(r.decisions[0].original_work_id,work);
 assert.equal(r.decisions[0].transition_committed,false);
 assert.equal(r.transition_requires_atomic_service_claim,true);
 for(const k of ['executor_invoked','transition_committed',
  'installation_authorized','original_job_completed','shift_completed'])
  assert.equal(r[k],false);
});


const thinWorkerSource=()=>readFileSync(new URL('../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
const asyncFunction=Object.getPrototypeOf(async()=>{}).constructor;
const ingressFixture=(n=1,head=sha('e'))=>({
 status:'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING',owner_id:owner,shift_id:shift,
 revision:n,continuity_head_sha256:head,
 shared_continuity_guard:{status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',owner_id:owner,shift_id:shift,
  revision:n,continuity_root_id:ledger.continuity_root_id,continuity_head_sha256:head,
  execution_authorized:false,original_job_completed:false}
});
async function currentWorkerFence({views=[ingressFixture()],strict=true,signed=wake}={}){
 const worker=thinWorkerSource();
 const start=worker.indexOf("workerStage='SHARED_CONTINUITY_VERIFIER_PREEXECUTION_FENCE'");
 const end=worker.indexOf('const deliveryCapability=',start);
 assert.ok(start>=0&&end>start);
 const fn=asyncFunction('process','wakeReceipt','shiftRpc','assertRealityUnifiedShiftGraph','inspectFinalLoopOnExistingSignedWorker',
  'db','fetch','canonicalWakeClaim','let workerStage;\n'+worker.slice(start,end)+'\nreturn {finalLoopContinuityIngress,requireFreshFinalLoopContinuity};');
 const seen=[];
 const result=await fn({env:{VERCEL_ENV:'preview',REALITY_FINAL_LOOP_ENGINE_SHADOW_ENABLED:'true',
  REALITY_FINAL_LOOP_PARENT_DELIVERY_ENABLED:'true',
  REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED:String(strict)}},
  signed,async(_db,method)=>{assert.equal(method,'reality_read_current_shift_execution_graph_v1');seen.push('graph');return graph;},
  (g,o)=>{assert.equal(g,graph);assert.equal(o.expectedShiftId,shift);return g;},
  async(x)=>{assert.equal(x.graph,graph);assert.equal(x.wake,signed);seen.push('verified');return views.shift();},db,
  async()=>assert.fail('Continuity fence attempted provider transport'),null);
 return {...result,seen};
}

test('signed worker obtains read-only Continuity ingress on the authorized shift',async()=>{
 const view=ingressFixture();
 const r=await currentWorkerFence({views:[view]});
 assert.deepEqual(r.seen,['graph','verified']);
 assert.equal(r.finalLoopContinuityIngress,view);
 assert.equal(r.finalLoopContinuityIngress.shared_continuity_guard.execution_authorized,false);
 const wrong={...view,owner_id:shift};
 await assert.rejects(currentWorkerFence({views:[wrong]}),/PREEXECUTION_FENCE_REJECTED/);
 await assert.rejects(currentWorkerFence({signed:{...wake,status:'PULSE_UNVERIFIED'}}),/NO_SIGNED_WORKER_SCOPE/);
 const boundary=readFileSync(new URL('../src/reality-governed-shift-boundary-v1.js',import.meta.url),'utf8');
 assert.match(boundary,/read_final_loop_shared_continuity_guard_v1/);
 assert.match(boundary,/read_final_loop_event_resume_shadow_v1/);
 assert.match(boundary,/read_current_final_loop_proof_envelope_v1/);
});


const pendingEnvelope={
 schema:'reality-final-loop-canonical-proof-readback-v1',
 status:'FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING',
 owner_id:owner,shift_id:shift,plan_fingerprint:sha('c'),
 read_only:true,independent_owner_scope_verified:true,
 owner_acceptance_verified:false,acceptance_frozen:false,
 acceptance_contract_sha256:null,
 missing_proofs:[
  'FROZEN_CUSTOMER_ORIGINAL_ACCEPTANCE',
  'EXACT_ORIGINAL_EFFECT_AUTHORITY',
  'SCHEDULED_WORKER_CAPACITY_ATTESTATION',
  'INDEPENDENT_ORIGINAL_OUTCOME_AND_UNIVERSE_RECONCILIATION'
 ],
 execution_authorized:false,installation_authorized:false,
 original_job_completed:false,production_changed:false,
 frozen_shift_scope_sha256:sha('2'),
 continuity_root_id:'cccccccc-cccc-4ccc-cccc-cccccccccccc',
 continuity_head_sha256:sha('e'),
 observed_at:'2026-11-22T22:00:00Z',
 revision:1,jobs:[{
  source_ref:source,original_work_id:work,
  source_step_index:2,source_phase:'SOURCE_ADMITTED',
  native_next_governed_action:'GENERATE_AND_TEST_ORIGINAL',
  original_kind:'REAL_ENGINEERING_REPAIR_ORIGINAL',
  source_proof_sha256:sha('a'),
  independent_source_proof_verified:true,
  original_acceptance_verified:false,authority_proof_verified:false,
  capacity_proof_verified:false,final_outcome_verified:false,
  settlement_eligible:false,evidence_checkpoint_recorded_on_head:false
 }]
};
const rawGraph=()=>({...graph,status:'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',
 completion_bound:true,selected_sources:1,
 execution_scope_from_owner_warrant_only:true,new_job_created:false,
 original_job_completed_by_graph:false,jobs:[{...graph.jobs[0]}]});
const acceptedRead=async(db,name)=>{
 if(name==='reality_read_current_shift_execution_graph_v1')return rawGraph();
 if(name==='reality_read_current_final_loop_proof_envelope_v1')
  return pendingEnvelope;
 throw Error('UNEXPECTED_RPC');
};
test('real shift warrant is not silently treated as customer-original acceptance',async()=>{
 const r=await caller(acceptedRead);
 assert.equal(r.status,'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING');
 assert.equal(r.checkpoint_candidates[0].original_work_id,work);
 assert.equal(r.original_job_completed,false);
 assert.equal(r.transition_committed,false);
 assert.equal(r.execution_authorized_by_engine,undefined);
});
test('a forged pending acceptance or future permission never becomes a checkpoint candidate',async()=>{
 const r=await caller(async(db,name)=>{
  if(name==='reality_read_current_shift_execution_graph_v1')
   return rawGraph();
  return {...pendingEnvelope,owner_acceptance_verified:true};
 });
 assert.equal(r.status,'FINAL_LOOP_CANONICAL_PENDING_PROOF_READBACK_INVALID');
});
test('already-checkpointed original is not repeated by the same head',async()=>{
 const r=await caller(async(db,name)=>{
  if(name==='reality_read_current_shift_execution_graph_v1')
   return rawGraph();
  return {...pendingEnvelope,jobs:[{
   ...pendingEnvelope.jobs[0],evidence_checkpoint_recorded_on_head:true
  }]};
 });
 assert.equal(r.status,'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING');
 assert.equal(r.checkpoint_candidates.length,0);
});
const run='dddddddd-dddd-4ddd-dddd-dddddddddddd';
const checkpointEnv={...env,
 REALITY_FINAL_LOOP_EVIDENCE_CHECKPOINT_ENABLED:'true'};
const expectedInspection={
 status:'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING',shift_id:shift,
 frozen_shift_scope_sha256:sha('2'),
 continuity_head_sha256:sha('e'),revision:1,
 checkpoint_candidates:[{original_work_id:work,source_ref:source}]
};
const receipt={
 status:'FINAL_LOOP_EVIDENCE_ONLY_CHECKPOINT_DURABLY_RECORDED',
 receipt_id:'eeeeeeee-eeee-4eee-eeee-eeeeeeeeeeee',
 receipt_sha256:sha('f'),shift_id:shift,original_work_id:work,
 decision:'REFRESH',reason_code:'CANONICAL_ACCEPTANCE_PENDING',
 evidence_only:true,transition_committed:true,
 execution_authorized:false,installation_authorized:false,
 original_job_completed:false,production_changed:false
};
test('evidence checkpoint writer disabled means zero DB calls',async()=>{
 let count=0;
 const r=await record({db,wake,workerRunId:run,
  inspection:expectedInspection,env,call:async()=>{count++}});
 assert.equal(r.status,'FINAL_LOOP_DURABLE_CHECKPOINT_DISABLED');
 assert.equal(count,0);
});
test('exact signed wake reserves only one evidence-only REFRESH checkpoint',async()=>{
 let called=0;
 const r=await record({db,wake,workerRunId:run,
  inspection:expectedInspection,env:checkpointEnv,
  call:async(db,name,payload)=>{
   called++;
   assert.equal(name,'reality_record_final_loop_evidence_checkpoint_v1');
   assert.equal(payload.p_original_work_id,work);
   assert.equal(payload.p_expected_revision,1);
   assert.equal(payload.p_decision,'REFRESH');
   assert.equal(payload.p_reason_code,'CANONICAL_ACCEPTANCE_PENDING');
   assert.equal(payload.p_worker_run_id,run);
   return receipt;
  }});
 assert.equal(called,1);
 assert.equal(r.status,'FINAL_LOOP_EVIDENCE_ONLY_CHECKPOINT_INDEPENDENTLY_ACKNOWLEDGED');
 assert.equal(r.evidence_checkpoint_acknowledged,true);
 assert.equal(r.original_job_completed,false);
 assert.equal(r.transition_committed,false);
});
test('unknown database write effect is fenced without a second call',async()=>{
 let called=0;
 const r=await record({db,wake,workerRunId:run,
  inspection:expectedInspection,env:checkpointEnv,
  call:async()=>{called++;throw Error('TRANSIENT_TIMEOUT')}});
 assert.equal(called,1);
 assert.equal(r.status,'FINAL_LOOP_EVIDENCE_CHECKPOINT_EFFECT_UNCERTAIN_NO_RETRY');
 assert.equal(r.original_job_completed,false);
});
test('write receipt cannot authorize installation or original settlement',async()=>{
 const r=await record({db,wake,workerRunId:run,
  inspection:expectedInspection,env:checkpointEnv,
  call:async()=>({...receipt,original_job_completed:true})});
 assert.equal(r.status,'FINAL_LOOP_DB_CHECKPOINT_RECEIPT_UNVERIFIED_NO_REPLAY');
});

async function exerciseWorkerCheckpoint({inspection,claim,release,delivery,lease,env,dbResult}){
 // Run the exact handler branch, not a second implementation. Network,
 // worker signature, and database results remain controlled fixtures.
 const worker=readFileSync(new URL('../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 const start=worker.indexOf('if(canonicalWakeClaim?.exact_checkpoint_scope){');
 const end=worker.indexOf('// Admission is its own exact source-bound event',start);
 assert.ok(start>=0&&end>start,'checkpoint dispatch branch is missing');
 const execute=Object.getPrototypeOf(async()=>{}).constructor(
  'canonicalWakeClaim','requireFreshFinalLoopContinuity','assertRealityUnifiedShiftGraph','shiftRpc',
  'db','wakeReceipt','readSignedWorkerReleaseWitness','Universe','governedWakeScope','actualWorkerRunId',
  'governedWakeClaimId','isDurablyCompletedShiftWorkerPulse','attestCompletion','releaseCompletedWake','res',
  'let workerStage,durableWorkerCompletion;\n'+worker.slice(start,end));
 const calls=[];
 const cas=async(_db,rpc,args)=>{
  assert.equal(rpc,'reality_record_final_loop_evidence_checkpoint_v1');
  assert.equal(args.p_original_work_id,claim.exact_checkpoint_scope.original_work_id);
  assert.equal(args.p_expected_revision,inspection.revision);
  assert.equal(args.p_worker_run_id,run);
  calls.push('checkpoint');return dbResult;
 };
 const universe={
  async recordExactSignedFinalLoopCheckpoint(args){
   return Universe.recordExactSignedFinalLoopCheckpoint({...args,env,call:cas});
  },
  readSignedPostActionUniverseFeedback(){assert.fail('published before the next signed wake');}
 };
 const response=execute(claim,async()=>{calls.push('fresh');return inspection;},
  (g,options)=>{assert.equal(options.expectedShiftId,shift);return g;},
  async(_db,rpc,args)=>{
   if(rpc==='reality_read_current_shift_execution_graph_v1')return graph;
   assert.equal(rpc,'reality_record_employee_shift_worker_pulse_v1');
   assert.equal(args.p_status,'WAKE_COMPLETED');assert.equal(args.p_shift_id,shift);
   calls.push('pulse');return wake;
  },db,wake,async g=>{assert.equal(g,graph);calls.push('witness');return {signedWorkerDurableReleaseWake:release};},
  universe,delivery,run,lease,(pulse,id)=>pulse===wake&&id===shift,
  async()=>{calls.push('attest');return true;},async()=>{calls.push('lease_release');return true;},
  {status:(code)=>({json:(body)=>{calls.push('publish_receipt_only');return {code,body};}})});
 try{return {result:await response,calls};}catch(error){return {error,calls};}
}



test('canonical Final Loop consumes current qualified next action without granting execution',async()=>{
 const h={
  source_ref:source,original_work_id:work,source_step_index:2,
  qualifier_receipt_sha256:sha('9'),
  qualifier_checked_at:'2026-11-22T22:00:00Z',
  qualifier_next_action:'VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC',
  unresolved_proof_gates:['CASE_SPECIFIC_FROZEN_RED_NOT_VERIFIED','BUSINESS_ORIGINAL_WARRANT_MISMATCH'],
  independent_source_proof_verified:true,proposed_transition:'SUSPEND',
  reason_code:'AUTHORITY_NOT_VERIFIED',diagnosis_consumable:true,
  recovery_authority_scope:'NO_DISPATCH',
  registered_capability_lease:false,execution_authorized:false,
  owner_approval_granted:false,original_job_completed:false,production_changed:false
 };
 const p={...pendingEnvelope,governed_qualification_handoffs:[h]};
 const r=await caller(async(db,name)=>{
  if(name==='reality_read_current_shift_execution_graph_v1')return rawGraph();
  if(name==='reality_read_current_final_loop_proof_envelope_v1')return p;
  throw Error('UNEXPECTED_RPC');
 });
 assert.equal(r.status,'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING');
 assert.equal(r.next_governed_action,h.qualifier_next_action);
 assert.equal(r.governed_qualification_handoffs[0].decision,'SUSPEND');
 assert.deepEqual(r.governed_qualification_handoffs[0].unresolved_proof_gates,
  h.unresolved_proof_gates);
 assert.equal(r.governed_qualification_handoffs[0].executor_invoked,false);

 const recovering=await caller(async(db,name)=>{
  if(name==='reality_read_current_shift_execution_graph_v1')return rawGraph();
  return {...p,governed_qualification_handoffs:[{
   ...h,proposed_transition:'RECOVER',
   reason_code:'BLOCKER_ATTESTATION_PENDING',
   recovery_authority_scope:'INTERNAL_MAINTENANCE_ONLY'
  }]};
 });
 assert.equal(recovering.status,'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING');
 assert.equal(recovering.governed_qualification_handoffs[0].decision,'RECOVER');
 assert.equal(recovering.governed_qualification_handoffs[0].recovery_authority_scope,
  'INTERNAL_MAINTENANCE_ONLY');
 assert.equal(recovering.transition_committed,false);
 assert.equal(recovering.governed_qualification_handoffs[0].executor_invoked,false);

 assert.equal(r.transition_committed,false);
 assert.equal(r.installation_authorized,false);
 const forged=await caller(async(db,name)=>{
  if(name==='reality_read_current_shift_execution_graph_v1')return rawGraph();
  return {...p,governed_qualification_handoffs:[{...h,owner_approval_granted:true}]};
 });
 assert.equal(forged.status,'FINAL_LOOP_GOVERNED_QUALIFICATION_HANDOFF_INVALID');
 const swapped=await caller(async(db,name)=>{
  if(name==='reality_read_current_shift_execution_graph_v1')return rawGraph();
  return {...p,governed_qualification_handoffs:[{...h,original_work_id:'work:'+'2'.repeat(32)}]};
 });
 assert.equal(swapped.status,'FINAL_LOOP_GOVERNED_QUALIFICATION_HANDOFF_INVALID');
});


test('signed Final Loop consumes event shadow only for the same original, never dispatches',async()=>{
 const qualifier={
  source_ref:source,original_work_id:work,source_step_index:2,
  qualifier_receipt_sha256:sha('9'),
  qualifier_checked_at:'2026-11-22T22:00:00Z',
  qualifier_next_action:'COMPLETE_EXISTING_SIGNED_MAINTENANCE_FROZEN_CI',
  unresolved_proof_gates:['CASE_SPECIFIC_FROZEN_RED_NOT_VERIFIED'],
  independent_source_proof_verified:true,proposed_transition:'RECOVER',
  reason_code:'BLOCKER_ATTESTATION_PENDING',diagnosis_consumable:true,
  recovery_authority_scope:'INTERNAL_MAINTENANCE_ONLY',
  registered_capability_lease:false,execution_authorized:false,
  owner_approval_granted:false,original_job_completed:false,production_changed:false
 };
 const event={
  event_id:'66666666-6666-4666-8666-666666666666',
  original_work_id:work,source_ref:source,
  event_kind:'INDEPENDENT_FROZEN_CI_RECEIPT',
  source_receipt_sha256:sha('5'),
  event_causality_sha256:sha('6'),
  event_state:'SHADOW_PENDING',continuity_revision:1,
  source_current:true,would_resume_suspended_obligation:true
 };
 const shadow={
  schema:'reality-final-loop-event-resume-shadow-v1',
  status:'FINAL_LOOP_EVENT_SUBSCRIPTIONS_AND_SIGNAL_TRACE_READ_ONLY',
  shift_id:shift,subscriptions:[{
   original_work_id:work,source_ref:source,
   condition_kind:'INDEPENDENT_FROZEN_CI_RECEIPT',
   subscribed_receipt_sha256:sha('9'),state:'SHADOW_SIGNALED',
   continuity_revision:1
  }],events:[event],
  event_dispatch_enabled:false,execution_authorized:false,
  installation_authorized:false,original_job_completed:false,
  production_changed:false
 };
 const pending={...pendingEnvelope,governed_qualification_handoffs:[qualifier]};
 const state={...env,REALITY_FINAL_LOOP_EVENT_RESUME_SHADOW_ENABLED:'true'};
 const collect=async(db,name)=>{
  if(name==='reality_read_current_shift_execution_graph_v1')return rawGraph();
  if(name==='reality_read_current_final_loop_proof_envelope_v1')return pending;
  if(name==='reality_read_final_loop_event_resume_shadow_v1')return shadow;
  throw Error('UNEXPECTED_RPC');
 };
 const r=await caller(collect,{env:state});
 assert.equal(r.status,'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING');
 assert.equal(r.event_resume_shadow.shadow_ready_event_count,1);
 assert.equal(r.event_resume_shadow.event_dispatch_enabled,false);
 assert.equal(r.event_resume_shadow.ready_event_refs[0].executor_invoked,false);
 assert.equal(r.original_job_completed,false);
 const terminalAction='QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY';
 const terminal=await caller(async(db,name)=>{
  if(name==='reality_read_current_final_loop_proof_envelope_v1')
   return {...pending,governed_qualification_handoffs:[{...qualifier,qualifier_next_action:terminalAction,
    unresolved_proof_gates:[...qualifier.unresolved_proof_gates,'TERMINAL_BUILDER_DISTINCT_EVIDENCE_AND_BUDGET_REQUIRED']}]};
  if(name==='reality_read_final_loop_event_resume_shadow_v1')
   return {...shadow,subscriptions:[{...shadow.subscriptions[0],condition_kind:'QUALIFIER_PROOF_CHANGED',
    next_qualified_action:'VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC'}],
    events:[{...event,event_kind:'QUALIFIER_PROOF_CHANGED',source_receipt_sha256:qualifier.qualifier_receipt_sha256}]};
  return collect(db,name);
 },{env:state});
 assert.equal(terminal.event_resume_shadow.ready_event_refs[0].next_qualified_action,terminalAction);
 assert.equal(terminal.event_resume_shadow.ready_event_refs[0].execution_authorized,false);
 const forged=await caller(async(db,name)=>{
  if(name!=='reality_read_final_loop_event_resume_shadow_v1')
   return collect(db,name);
  return {...shadow,event_dispatch_enabled:true};
 },{env:state});
 assert.equal(forged.status,'FINAL_LOOP_EVENT_RESUME_SCOPE_OR_AUTHORITY_INVALID');
 const foreign=await caller(async(db,name)=>{
  if(name!=='reality_read_final_loop_event_resume_shadow_v1')
   return collect(db,name);
  return {...shadow,events:[{...event,original_work_id:'work:'+'f'.repeat(32)}]};
 },{env:state});
 assert.equal(foreign.status,'FINAL_LOOP_EVENT_RESUME_EVENT_INVALID');
 const stale=await caller(async(db,name)=>{
  if(name!=='reality_read_final_loop_event_resume_shadow_v1')
   return collect(db,name);
  return {...shadow,events:[{...event,event_state:'SHADOW_STALE',
   source_current:false,would_resume_suspended_obligation:false}]};
 },{env:state});
 assert.equal(stale.status,'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING');
 assert.equal(stale.event_resume_shadow.shadow_ready_event_count,0);
 // Model a successor head after the previous observation was committed.
 // Historical observations remain visible but never qualify a new wake.
 const successor={...pending,revision:2,continuity_head_sha256:sha('4')};
 const history={...event,event_state:'SHADOW_OBSERVED',
  source_current:true,would_resume_suspended_obligation:false};
 const current={...event,event_id:'77777777-7777-4777-8777-777777777777',continuity_revision:2};
 const readSuccessor=(events)=>caller(async(db,name)=>{
  if(name==='reality_read_current_final_loop_proof_envelope_v1')return successor;
  if(name==='reality_read_final_loop_event_resume_shadow_v1')
   return {...shadow,subscriptions:[{...shadow.subscriptions[0],continuity_revision:2}],events};
  return collect(db,name);
 },{env:state});
 const historical=await readSuccessor([history,{...history,event_id:'88888888-8888-4888-8888-888888888888',
  event_state:'SHADOW_STALE',source_current:false},current]);
 assert.equal(historical.status,'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING');
 assert.equal(historical.event_resume_shadow.shadow_ready_event_count,1);
 assert.equal(historical.event_resume_shadow.ready_event_refs[0].event_id,current.event_id);
 for(const invalid of [{...history,event_state:'SHADOW_PENDING'},
  {...history,would_resume_suspended_obligation:true},{...history,continuity_revision:3},
  {...history,continuity_revision:0}]){
  assert.equal((await readSuccessor([invalid,current])).status,'FINAL_LOOP_EVENT_RESUME_EVENT_INVALID');
 }
});


test('event-driven Final Loop schema records receipts but never invents execution',()=>{
 const sql=readFileSync(new URL(
  '../supabase/migrations/20261123235957_final_loop_event_driven_resume_shadow_v1.sql',
  import.meta.url),'utf8');
 assert.match(sql,/final_loop_resume_conditions_v1/);
 assert.match(sql,/final_loop_resume_events_v1/);
 assert.match(sql,/QUALIFIER_PROOF_CHANGED/);
 assert.match(sql,/INDEPENDENT_FROZEN_CI_RECEIPT/);
 assert.match(sql,/on_final_loop_qualifier_receipt_change_v1/);
 assert.match(sql,/on_final_loop_independent_frozen_ci_v1/);
 assert.match(sql,/current_user<>'service_role'/);
 assert.match(sql,/event_dispatch_enabled',false/);
 assert.match(sql,/execution_authorized',false/);
 assert.match(sql,/ENABLE ROW LEVEL SECURITY/);
 assert.doesNotMatch(sql,/net\.http_post|send_governed_wake_hint_v1|cron\.unschedule/);
 assert.doesNotMatch(sql,/github\.com\/maloney2323\/Reality\/pull\/307/);
});


test('same-ledger cross-layer guard requires independent receipts and denies invented authority',async()=>{
 const guard={
  schema:'reality-shared-cross-layer-continuity-handoff-v1',
  status:'FINAL_LOOP_SHARED_CONTINUITY_CHECKED',
  owner_id:owner,shift_id:shift,
  continuity_root_id:pendingEnvelope.continuity_root_id,
  continuity_head_sha256:pendingEnvelope.continuity_head_sha256,
  frozen_shift_scope_sha256:pendingEnvelope.frozen_shift_scope_sha256,
  revision:pendingEnvelope.revision,handoff_observation_sha256:sha('8'),
  read_only:true,no_new_executable_authority:true,
  first_signal_anchor_verified:true,
  worldline_parent_links_verified:true,
  shift_scope_authority_event_present:true,
  verified_evidence_event_count:2,
  unverified_handoffs:0,transition_committed:false,
  executor_invoked:false,execution_authorized:false,
  installation_authorized:false,original_job_completed:false,
  production_changed:false,
  obligations:[{
   source_ref:source,original_work_id:work,
   status:'CONTINUITY_OPEN_PENDING_PROOFS',
   source_proof_verified:true,continuity_identity_verified:true,
   original_work_universe_event_verified:true,
   qualifier_digest_verified:true,qualifier_receipt_sha256:sha('9'),
   unresolved_proof_gates:['CASE_SPECIFIC_FROZEN_RED_NOT_VERIFIED'],
   internal_maintenance_independent_frozen_ci_verified:false,
   original_claim_admitted:false,
   independent_original_outcome_verified:false,
   universe_return_verified:false,
   executor_authorized_by_observation:false,
   execution_permitted_by_handoff:false
  }]
 };
 const state={...env,REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED:'true'};
 const load=async(db,name)=>{
  if(name==='reality_read_current_shift_execution_graph_v1')return rawGraph();
  if(name==='reality_read_current_final_loop_proof_envelope_v1')
   return pendingEnvelope;
  if(name==='reality_read_final_loop_shared_continuity_guard_v1')
   return guard;
  throw Error('UNEXPECTED_RPC_'+name);
 };
 const good=await caller(load,{env:state});
 assert.equal(good.status,'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING');
 assert.equal(good.shared_continuity_guard.status,
  'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY');
 assert.equal(good.shared_continuity_guard.handoffs[0].original_work_id,work);
 assert.equal(good.shared_continuity_guard.handoffs[0].qualifier_receipt_sha256,sha('9'));
 assert.deepEqual(good.shared_continuity_guard.handoffs[0].unresolved_proof_gates,
  ['CASE_SPECIFIC_FROZEN_RED_NOT_VERIFIED']);
 const frontier=good.shared_continuity_guard.operational_positions[0];
 assert.equal(frontier,good.shared_continuity_guard.handoffs[0].operational_position);
 assert.equal(frontier.position,'OPEN_PENDING_PROOF');
 assert.equal(frontier.source_ref,source);
 assert.equal(frontier.original_work_id,work);
 assert.equal(frontier.new_attempt_authorized,false);
 assert.equal(frontier.learning_application_verified,false);
 // Exercise the actual bridge output, not a manually enriched recovery fixture.
 const pr='https://github.com/maloney2323/Reality/pull/307';
 const raw=rawGraph();
 raw.jobs=[{...raw.jobs[0],source_ref:pr,original_kind:'REAL_PR_REVIEW_ORIGINAL',
  phase:'BLOCKED'}];
 const prGraph=assertRealityUnifiedShiftGraph(raw);
 const prEnvelope={...pendingEnvelope,jobs:[{...pendingEnvelope.jobs[0],
  source_ref:pr,original_kind:'REAL_PR_REVIEW_ORIGINAL',source_phase:'BLOCKED'}]};
 const prGuard={...guard,obligations:[{...guard.obligations[0],source_ref:pr,
  unresolved_proof_gates:['CASE_SPECIFIC_FROZEN_RED_NOT_VERIFIED',
   'BUSINESS_ORIGINAL_WARRANT_MISMATCH','ORIGINAL_CLAIM_NOT_ADMITTED']}]};
 const actual=await caller(async(db,name)=>{
  if(name==='reality_read_current_shift_execution_graph_v1')return raw;
  if(name==='reality_read_current_final_loop_proof_envelope_v1')return prEnvelope;
  if(name==='reality_read_final_loop_shared_continuity_guard_v1')return prGuard;
  throw Error('UNEXPECTED_RPC');
 },{env:state,graph:prGraph});
 assert.equal(actual.status,'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING');
 const contract=projectRecoveryContractFromFinalLoop({graph:prGraph,
  continuityReturn:actual,stagedRoutes:{
   status:'FINAL_LOOP_STAGED_PLANS_VERIFIED_AND_NEXT_HANDLERS_CLASSIFIED',
   routes:[{source_ref:pr,parent_original_work_id:work,source_head_sha:'a'.repeat(40)}]},
  ownerPackets:{status:'FINAL_LOOP_OWNER_EXACT_CHILD_APPROVALS_READ_ONLY',
   owner_id:owner,shift_id:shift,packets:[]}});
 assert.equal(contract.status,'RECOVERY_PROOF_CONTRACT_CANDIDATE_NEEDS_DURABLE_FREEZE');
 assert.equal(contract.contract_candidate.blocker_evidence_sha256,sha('9'));
 assert.equal(contract.contract_candidate.obligation_id,work);
 assert.equal(contract.execution_authorized,false);
 assert.equal(contract.contract_candidate.ledger_freeze_verified,false);
 const evidence={status:'NO_FENCED_CHILD_INVOCATION_OBSERVED',fenced_count:0,
  signed_observation_count:0,observations:[],canonical_return_committed:false,
  execution_authorized:false,provider_outcome_verified:false,original_job_completed:false,replay_authorized:false};
 const observe=async(e)=>caller(async(db,name)=>name==='reality_read_final_loop_shared_continuity_guard_v1'?
  {...guard,obligations:[{...guard.obligations[0],execution_spine_readback:e}]}:load(db,name),{env:state});
 assert.deepEqual((await observe(evidence)).shared_continuity_guard.handoffs[0].execution_spine_readback,evidence);
 // Historical receipt can be genuine while a new invocation is still active.
 const historic={child_work_id:'work:'+'a'.repeat(32),scope_sha256:sha('a'),
  invocation_id:'00000000-0000-4000-8000-000000000011',
  worker_run_id:'00000000-0000-4000-8000-000000000012',
  event_id:'00000000-0000-4000-8000-000000000013',event_head_sha256:sha('b'),
  event_revision:5,release_sha:'a'.repeat(40),release_receipt_sha256:sha('c'),
  worker_completed:true,provider_outcome_verified:false,replay_authorized:false,
  model_artifact_recorded:false};
 const partial={...evidence,status:'SIGNED_INVOCATION_EVIDENCE_RECONCILIATION_REQUIRED',
  fenced_count:2,signed_observation_count:1,observations:[historic],
  observation_sha256:sha('d'),canonical_return_event_id:null,canonical_return_head_sha256:null,
  historical_subset_return_event_id:'00000000-0000-4000-8000-000000000014',
  historical_subset_return_head_sha256:sha('e')};
 const acceptedPartial=await observe(partial);
 assert.equal(acceptedPartial.status,'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING');
 assert.deepEqual(acceptedPartial.shared_continuity_guard.handoffs[0].execution_spine_readback,partial);
 const uncertain=acceptedPartial.shared_continuity_guard.operational_positions[0];
 assert.equal(uncertain.position,'PROVIDER_OUTCOME_UNKNOWN');
 assert.equal(uncertain.original_obligation_open,true);
 assert.equal(uncertain.reconcile_before_new_attempt,true);
 assert.equal(uncertain.replay_authorized,false);
 assert.equal((await observe({...partial,canonical_return_committed:true,
  canonical_return_event_id:partial.historical_subset_return_event_id,
  canonical_return_head_sha256:partial.historical_subset_return_head_sha256})).status,
  'FINAL_LOOP_SHARED_CONTINUITY_EXECUTION_READBACK_CONFLICT');
 // A terminal failed worker can return evidence but is never a successful
 // provider operation. The earlier completed observation remains unchanged.
 const failed={...historic,child_work_id:'work:'+'b'.repeat(32),
  invocation_id:'00000000-0000-4000-8000-000000000021',
  worker_run_id:'00000000-0000-4000-8000-000000000022',
  event_id:'00000000-0000-4000-8000-000000000023',
  worker_completed:false,worker_terminal_status:'FAILED',
  worker_failure_attested:true,provider_outcome_unknown:true,
  worker_failure_stage:'EXACT_CLAIMED_REVIEW_CONTINUITY_RETURN_FENCE'};
 const terminal={...partial,status:'SIGNED_INVOCATION_OBSERVATIONS_READY_FOR_CANONICAL_RETURN',
  signed_observation_count:2,observations:[historic,failed],
  historical_subset_return_event_id:null,historical_subset_return_head_sha256:null};
 const observedFailed=await observe(terminal);
 assert.equal(observedFailed.status,'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING');
 assert.equal(observedFailed.shared_continuity_guard.operational_positions[0].position,'PROVIDER_OUTCOME_UNKNOWN');
 const observedCompleted=await observe({...terminal,fenced_count:1,signed_observation_count:1,observations:[historic]});
 const pendingReturn=observedCompleted.shared_continuity_guard.operational_positions[0];
 assert.equal(pendingReturn.position,'OBSERVATION_AWAITING_LEDGER_RETURN');
 assert.equal(pendingReturn.independent_original_outcome_verified,false);
 assert.equal(pendingReturn.reconcile_before_new_attempt,true);
 const committed=await observe({...terminal,fenced_count:1,signed_observation_count:1,observations:[historic],
  status:'SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN',canonical_return_committed:true,
  canonical_return_event_id:partial.historical_subset_return_event_id,canonical_return_head_sha256:sha('e')});
 assert.equal(committed.shared_continuity_guard.operational_positions[0].position,'OBSERVATION_RETURNED_ORIGINAL_OPEN');
 assert.equal(committed.shared_continuity_guard.operational_positions[0].original_obligation_open,true);
 for(const bad of [{worker_failure_attested:false},{provider_outcome_unknown:false},
  {worker_failure_stage:'FOREIGN_STAGE'},{worker_completed:true},
  {model_artifact_recorded:true},{provider_outcome_verified:true},{replay_authorized:true}]){
  assert.equal((await observe({...terminal,observations:[historic,{...failed,...bad}]})).status,
   'FINAL_LOOP_SHARED_CONTINUITY_EXECUTION_READBACK_CONFLICT');
 }
 assert.equal((await observe({...evidence,replay_authorized:true})).status,
  'FINAL_LOOP_SHARED_CONTINUITY_EXECUTION_READBACK_CONFLICT');
 assert.equal((await observe({...evidence,signed_observation_count:1})).status,
  'FINAL_LOOP_SHARED_CONTINUITY_EXECUTION_READBACK_CONFLICT');
 assert.equal(good.shared_continuity_guard.handoffs[0].universe_return_verified,false);
 assert.equal(good.executor_invoked,false);
 const terminalLedger=async(reconciled)=>caller(async(db,name)=>name==='reality_read_final_loop_shared_continuity_guard_v1'?
  {...guard,obligations:[{...guard.obligations[0],status:'INDEPENDENTLY_SETTLED_WITH_UNIVERSE',
   independent_original_outcome_verified:true,universe_return_verified:true,terminal_ledger_reconciled:reconciled,
   next_qualified_action:'RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY'}]}:load(db,name),{env:state});
 const uncommitted=(await terminalLedger(false)).shared_continuity_guard.operational_positions[0];
 assert.equal(uncommitted.position,'VERIFIED_OUTCOME_AWAITING_UNIVERSE_RETURN');
 assert.equal(uncommitted.original_obligation_open,true);
 const settled=(await terminalLedger(true)).shared_continuity_guard.operational_positions[0];
 assert.equal(settled.position,'INDEPENDENTLY_SETTLED');
 assert.equal(settled.original_obligation_open,false);
 assert.equal(settled.next_qualified_action,null);
 assert.equal(settled.learning_application_verified,false);
 for(const [mutation,expected] of [
  [{...guard,execution_authorized:true},
   'FINAL_LOOP_SHARED_CONTINUITY_SCOPE_OR_PROOF_INVALID'],
  [{...guard,continuity_head_sha256:sha('f')},
   'FINAL_LOOP_SHARED_CONTINUITY_SCOPE_OR_PROOF_INVALID'],
  [{...guard,first_signal_anchor_verified:false},
   'FINAL_LOOP_SHARED_CONTINUITY_SCOPE_OR_PROOF_INVALID'],
  [{...guard,worldline_parent_links_verified:false},
   'FINAL_LOOP_SHARED_CONTINUITY_SCOPE_OR_PROOF_INVALID'],
  [{...guard,revision:2},
   'FINAL_LOOP_SHARED_CONTINUITY_SCOPE_OR_PROOF_INVALID'],
  [{...guard,obligations:[{...guard.obligations[0],
    original_work_id:'work:'+'f'.repeat(32)}]},
   'FINAL_LOOP_SHARED_CONTINUITY_ORIGINAL_IDENTITY_MISMATCH'],
  [{...guard,obligations:[{...guard.obligations[0],
    qualifier_digest_verified:false}]},
   'FINAL_LOOP_SHARED_CONTINUITY_ORIGINAL_PROOF_NOT_VERIFIED'],
  [{...guard,obligations:[{...guard.obligations[0],
    universe_return_verified:true}]},
   'FINAL_LOOP_SHARED_CONTINUITY_VERIFIER_OR_AUTHORITY_CONFLICT']
 ]){
  const r=await caller(async(db,name)=>name===
    'reality_read_final_loop_shared_continuity_guard_v1'?mutation:
    load(db,name),{env:state});
  assert.equal(r.status,expected);
  assert.equal(r.original_job_completed,false);
  assert.equal(r.transition_committed,false);
 }
 const down=await caller(async(db,name)=>{
  if(name==='reality_read_final_loop_shared_continuity_guard_v1')
   throw Error('TEMPORARY_READ_UNAVAILABLE');
  return load(db,name);
 },{env:state});
 assert.equal(down.status,'FINAL_LOOP_SHARED_CONTINUITY_GUARD_READ_UNAVAILABLE');
});


test('shared guard is enforced by the existing checkpoint writer, not by a model',()=>{
 const file=readFileSync(new URL(
 '../supabase/migrations/20261124005000_final_loop_shared_continuity_verifier_guard_v1.sql',
 import.meta.url),'utf8');
 assert.match(file,/reality_read_final_loop_shared_continuity_guard_v1/);
 assert.match(file,/reality_record_final_loop_evidence_checkpoint_v1/);
 assert.match(file,/v_shared:=public\.reality_read_final_loop_shared_continuity_guard_v1/);
 assert.match(file,/FINAL_LOOP_SHARED_CONTINUITY_PROOF_OR_IDENTITY_GAP_NO_EFFECT/);
 assert.match(file,/independent_original_outcome_verified/);
 assert.match(file,/universe_return_verified/);
 assert.match(file,/qualifier_digest_verified/);
 assert.match(file,/UNIVERSE/);
 assert.doesNotMatch(file,/net\.http_post|cron\.unschedule/);
 assert.doesNotMatch(file,/github\.com\/maloney2323\/Reality\/pull\/307/);
});



test('worker verifies the same Continuity root before dispatch and on return',async()=>{
 const r=await currentWorkerFence({views:[ingressFixture(),ingressFixture(),ingressFixture(2,sha('a'))]});
 const before=await r.requireFreshFinalLoopContinuity();
 const after=await r.requireFreshFinalLoopContinuity();
 assert.equal(before.shared_continuity_guard.continuity_root_id,after.shared_continuity_guard.continuity_root_id);
 assert.equal(after.revision,2);assert.equal(after.continuity_head_sha256,sha('a'));
 assert.deepEqual(r.seen,['graph','verified','graph','verified','graph','verified']);
 const worker=thinWorkerSource();
 const exact=worker.slice(worker.indexOf('if(claimedEvidenceCapability){'),worker.indexOf("workerStage='SHARED_CONTINUITY_VERIFIER_PREEXECUTION_FENCE'"));
 const witness=exact.indexOf('const witness=await shiftRpc'), invoke=exact.indexOf('const outcome=await handler()');
 const verified=exact.indexOf('Universe.hasVerifiedEvidenceCapabilityOutcome(mode.key,outcome.safeResult');
 const close=exact.indexOf('const pulse=await shiftRpc');
 assert.ok(witness>=0&&witness<invoke&&invoke<verified&&verified<close);
 assert.match(exact,/Universe\.runClaimedSuspensionInvestigation\(\{db,claim:claimedEvidenceReceipt,/);
 assert.match(exact,/delivery:governedWakeScope,release:signedEvidenceWitness,workerRunId:actualWorkerRunId/);
 assert.doesNotMatch(exact,/reality_observe_final_loop_suspension_investigation_v1/);
 const recoveredEvent='eeeeeeee-eeee-4eee-eeee-eeeeeeeeeeee';
 const workerRun='eeeeeeee-eeee-4eee-eeee-eeeeeeeeeeef';
 const releaseSha='1'.repeat(40);
 const noEffect={execution_authorized:false,original_job_completed:false,production_changed:false,
  replay_authorized:false,new_attempt_authorized:false,installation_authorized:false};
 const delivery={kind:'RESUME',event_id:recoveredEvent,shift_id:shift,owner_id:owner,release_sha:releaseSha};
 const claim={...noEffect,status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',investigation_only:true,
  event_id:recoveredEvent,shift_id:shift,owner_id:owner,worker_run_id:workerRun};
 const release={...noEffect,status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',
  worker_run_id:workerRun,shift_id:shift,release_sha:releaseSha};
 const receipt=sha('d');
 const outcome=await Universe.runClaimedSuspensionInvestigation({db,delivery,claim,release,workerRunId:workerRun,
  investigate:async input=>{
   assert.equal(input.suspensionEventId,recoveredEvent);
   return {status:'SHIFT_CONTINUITY_INVESTIGATION_RECORDED',incident_id:recoveredEvent,investigation_receipt_sha256:receipt};
  },
  call:async(_db,rpc,args)=>{
   assert.equal(rpc,'reality_observe_final_loop_suspension_investigation_v1');
   assert.deepEqual(args,{p_shift_id:shift,p_event_id:recoveredEvent,p_worker_run_id:workerRun,
    p_incident_id:recoveredEvent,p_receipt_sha256:receipt});
   return {...noEffect,status:'SUSPENSION_INVESTIGATION_RECEIPT_INDEPENDENTLY_READ_BACK',
    event_id:recoveredEvent,worker_run_id:workerRun,incident_id:recoveredEvent,
    investigation_receipt_sha256:receipt,previous_attempt_budget_preserved:true};
  }});
 assert.equal(outcome.safeResult,'SUSPENSION_INVESTIGATION_RECEIPT_INDEPENDENTLY_READ_BACK');
 assert.doesNotMatch(exact,/claim_final_loop_child_review_v1|execute_signed_continuity_recovery_v1/);
 const fence=worker.indexOf("workerStage='EXACT_CLAIMED_REVIEW_CONTINUITY_RETURN_FENCE'");
 const feedback=worker.indexOf('await Universe.readSignedPostActionUniverseFeedback({',fence);
 const pulse=worker.indexOf("'reality_record_employee_shift_worker_pulse_v1'",feedback);
 assert.ok(fence>0&&feedback>fence&&pulse>feedback);
 assert.match(worker.slice(fence,feedback),/await requireFreshFinalLoopContinuity\(\)/);
 assert.match(worker.slice(feedback,pulse),/ingress:currentReviewContinuity.shared_continuity_guard/);
});


test('first layer was observed in same Universe worldline, not inferred from a digest',()=>{
 const migration=readFileSync(new URL(
  '../supabase/migrations/20261124012000_final_loop_continuity_first_signal_worldline_guard_v1.sql',
  import.meta.url),'utf8');
 assert.match(migration,/first_signal_anchor_verified/);
 assert.match(migration,/worldline_parent_links_verified/);
 assert.match(migration,/original_work_universe_event_verified/);
 assert.match(migration,/parent_event_id/);
 assert.match(migration,/v_broken_links/);
 assert.match(migration,/FINAL_LOOP_SHARED_CONTINUITY_FIRST_SIGNAL_OR_WORLDLINE_UNVERIFIED/);
 assert.doesNotMatch(migration,/net\.http_post|cron\.unschedule/);
});


test('signed cross-source recovery cannot relabel one original as another',()=>{
 const sql=readFileSync(new URL(
  '../supabase/migrations/20261124013500_final_loop_original_source_identity_guard_v1.sql',
  import.meta.url),'utf8');
 assert.match(sql,/original_source_ref'=v_source/);
 assert.match(sql,/m\.owner_id=v_owner/);
 assert.match(sql,/m\.claimed_shift_id=p_shift_id/);
 assert.match(sql,/original_work_universe_event_verified/);
 assert.match(sql,/original_job_completed'='false/);
 assert.doesNotMatch(sql,/net\.http_post|cron\.unschedule/);
 assert.doesNotMatch(sql,/github\.com\/maloney2323\/Reality\/pull\/307/);
});


test('independent provider settlement returns to the ORIGINAL canonical Continuity workline without a second scheduler',async()=>{
 const boundary=readFileSync(new URL('../src/reality-governed-shift-boundary-v1.js',import.meta.url),'utf8');
 const worker=readFileSync(new URL('../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 const root=readFileSync(new URL(
  '../supabase/migrations/20261124015100_final_loop_shift_genesis_root_partition_v1.sql',
  import.meta.url),'utf8');
 const bridge=readFileSync(new URL(
  '../supabase/migrations/20261124015200_final_loop_independent_parent_universe_return_v1.sql',
  import.meta.url),'utf8');
 const guard=readFileSync(new URL(
  '../supabase/migrations/20261124015300_final_loop_cross_worldline_return_shared_guard_v1.sql',
  import.meta.url),'utf8');
 assert.match(boundary,/reconcile_verified_parent_universe_return_v1/);
 assert.match(worker,/reality_reconcile_verified_parent_universe_return_v1/);
 const start=worker.indexOf("if(parent.stage==='RETURN'){");
 const end=worker.indexOf("throw Error('FINAL_LOOP_PARENT_UNKNOWN_STAGE')",start);
 assert.ok(start>=0&&end>start);
 const actualReturn=asyncFunction('parent','shiftRpc','db','wakeReceipt','actualWorkerRunId','governedWakeScope',
  worker.slice(start,end));
 const event='eeeeeeee-eeee-4eee-eeee-eeeeeeeeeeee';
 const parent={stage:'RETURN',owner_id:owner,shift_id:shift,original_work_id:work,source_ref:source,
  continuity_root_id:ledger.continuity_root_id,continuity_head_sha256:sha('e'),continuity_revision:1};
 const receipt={...parent,status:'FINAL_LOOP_VERIFIED_PARENT_RETURN_DURABLY_RECONCILED',
  signed_return_event_id:event,signed_return_worker_run_id:run,
  prior_continuity_head_sha256:parent.continuity_head_sha256,prior_continuity_revision:parent.continuity_revision,
  return_appended:true,same_original_independently_verified:true,new_effect_executed:false,new_authority_granted:false,
  production_changed:false};
 const invoke=result=>actualReturn(parent,async(_db,rpc,args)=>{
  assert.equal(rpc,'reality_reconcile_verified_parent_universe_return_v1');
  assert.deepEqual(args,{p_shift_id:shift,p_worker_run_id:run});
  return result;
 },db,wake,run,{event_id:event});
 assert.equal((await invoke(receipt)).verified_parent_return,true);
 for(const drift of [{original_work_id:'work:'+'f'.repeat(32)},{source_ref:source+'/other'},
  {signed_return_event_id:shift},{signed_return_worker_run_id:shift},
  {prior_continuity_head_sha256:sha('b')},{continuity_root_id:shift},
  {prior_continuity_revision:2},{new_effect_executed:true},{new_authority_granted:true}])
  await assert.rejects(invoke({...receipt,...drift}),/FINAL_LOOP_PARENT_CANONICAL_RETURN_UNVERIFIED/);
 const installed=readFileSync(new URL('../sql/reality-final-loop-existing-parent-continuation-v1.sql',import.meta.url),'utf8');
 const writer=installed.slice(installed.indexOf('CREATE OR REPLACE FUNCTION public.reality_reconcile_verified_parent_universe_return_v1'));
 assert.match(writer,/reality_read_final_loop_claimed_parent_continuation_v1\(p_shift_id,v_return_event,p_worker_run_id\)/);
 assert.match(writer,/delivery\.parent_original_work_id=v_scope->>'original_work_id'/);
 assert.match(writer,/FOR UPDATE OF e,l/);
 assert.doesNotMatch(writer.slice(0,writer.indexOf('END $function$')),/ORDER BY delivery\.settled_at/);
 assert.match(root,/FINAL_LOOP_CANONICAL_FIRST_SIGNAL_ROOT_UNVERIFIED/);
 assert.match(root,/event_kind='RAW_SIGNAL'/);
 assert.match(bridge,/source_universe_outcome_event_id/);
 assert.match(bridge,/reality_final_loop_verified_cross_worldline_return_v1/);
 assert.match(bridge,/independent_verifier_worker_run_id IS DISTINCT FROM/);
 assert.match(bridge,/FINAL_LOOP_NO_NEW_INDEPENDENTLY_SETTLED_PARENT_TO_RETURN/);
 assert.match(bridge,/return_appended',true/);
 assert.match(bridge,/new_effect_executed',false/);
 assert.match(bridge,/new_authority_granted',false/);
 assert.match(guard,/isolated\.continuity_root_id=d\.shift_id/);
 assert.match(guard,/returned\.continuity_root_id=v_root/);
 assert.match(guard,/returned\.payload->>'original_work_id'=d\.parent_original_work_id/);
 assert.match(guard,/independent_verifier_worker_run_id/);
 assert.match(guard,/has_final:=has_final OR has_universe/);
 assert.doesNotMatch(bridge,/net\.http_post|cron\.schedule|cron\.unschedule/);
 assert.doesNotMatch(bridge,/github\.com\/maloney2323\/Reality\/pull\/307/);
});


test('signed checkpoint acknowledges only independently rebounded event subscriptions',async()=>{
 const strict={...checkpointEnv,
  REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED:'true'};
 const verified={
  ...receipt,shared_continuity_guard_verified:true,
  shared_continuity_observation_sha256:sha('e'),
  next_continuity_revision:2,
  event_subscriptions_rebound_to_next_revision:2
 };
 const good=await record({
  db,wake,workerRunId:run,inspection:expectedInspection,env:strict,
  call:async()=>verified
 });
 assert.equal(good.status,'FINAL_LOOP_EVIDENCE_ONLY_CHECKPOINT_INDEPENDENTLY_ACKNOWLEDGED');
 assert.equal(good.next_continuity_revision,2);
 assert.equal(good.event_subscriptions_rebound_to_next_revision,2);
 assert.equal(good.executor_invoked,false);
 for(const response of [
  {...verified,next_continuity_revision:3},
  {...verified,event_subscriptions_rebound_to_next_revision:-1},
  {...verified,shared_continuity_guard_verified:false},
  {...verified,shared_continuity_observation_sha256:'UNVERIFIED'}
 ]){
  const result=await record({
   db,wake,workerRunId:run,inspection:expectedInspection,env:strict,
   call:async()=>response
  });
  assert.equal(result.status,
   'FINAL_LOOP_DURABLE_CHECKPOINT_SUBSCRIPTION_CAS_UNVERIFIED_NO_REPLAY');
  assert.equal(result.original_job_completed,false);
 }
 const writer=readFileSync(new URL(
  '../supabase/migrations/20261124015400_final_loop_evidence_checkpoint_atomic_resume_rebind_v1.sql',
  import.meta.url),'utf8');
 assert.match(writer,/FINAL_LOOP_EVENT_SUBSCRIPTION_CAUSAL_RECONCILIATION_REQUIRED/);
 assert.match(writer,/FINAL_LOOP_ATOMIC_SUBSCRIPTION_REVISION_REBIND_FAILED/);
 assert.match(writer,/continuity_revision=p_expected_revision\+1/);
 assert.match(writer,/event_subscriptions_rebound_to_next_revision/);
 assert.doesNotMatch(writer,/net\.http_post|cron\.unschedule/);
 // Worker closeout ordering is exercised through the exact dispatch branch
 // with both acknowledged and refused database outcomes below.
});



test('effect-capable Final Loop refuses stale, foreign or authorizing Continuity after an independent read',async()=>{
 await assert.rejects(currentWorkerFence({strict:false}),/EFFECTS_REQUIRE_SHARED_CONTINUITY_FENCE/);
 const live=ingressFixture(2,sha('a'));
 for(const view of [
  ingressFixture(),ingressFixture(2,sha('b')),
  {...live,shared_continuity_guard:{...live.shared_continuity_guard,continuity_root_id:shift}},
  {...live,shared_continuity_guard:{...live.shared_continuity_guard,execution_authorized:true}}
 ]){
  const route=await currentWorkerFence({views:[live,view]});
  await assert.rejects(route.requireFreshFinalLoopContinuity(),/INTERLAYER_CONTINUITY_FENCE_REJECTED/);
 }
 const src=thinWorkerSource();
 const start=src.indexOf('if(selectedEventHandler){'),end=src.indexOf('finalLoopChildReview=await selectedEventHandler();',start);
 assert.ok(start>=0&&end>start);
 const branch=src.slice(start,end);
 assert.match(branch,/await requireFreshFinalLoopContinuity\(\)/);
 assert.match(branch,/atDispatch\.revision!==currentReviewContinuity\.revision/);
 assert.match(branch,/atDispatch\.continuity_head_sha256!==currentReviewContinuity\.continuity_head_sha256/);
 assert.match(branch,/EXACT_CLAIMED_CAPABILITY_CONTINUITY_DRIFT_NO_REPLAY/);
 assert.match(src,/readCurrentContinuity:requireFreshFinalLoopContinuity/);
});

test('canonical observation return preserves event lineage and never replays stale work',()=>{
 const sql=readFileSync(new URL('../sql/reality-final-loop-execution-spine-return-v1.sql',import.meta.url),'utf8');
 assert.match(sql,/FINAL_LOOP_SPINE_RETURN_PRECLAIM_EVENT_REQUIRED/);
 assert.match(sql,/v\.event_id=current_event_id/);
 assert.match(sql,/STALE_SIGNAL_OBLIGATION_PRESERVED/);
 assert.match(sql,/v\.governed_wake_request_id IS NULL AND v\.governed_wake_queued_at IS NULL/);
 assert.match(sql,/TERMINAL_BUILDER_DISTINCT_EVIDENCE_AND_BUDGET_REQUIRED/);
 assert.match(sql,/CASE_SPECIFIC_FROZEN_RED_NOT_VERIFIED/);
 assert.match(sql,/SHADOW_STALE/);
 assert.match(sql,/FINAL_LOOP_SPINE_RETURN_EVENT_CAS_FAILED/);
 // The nonce may be checked for existence only; never serialize, update or return it.
 assert.match(sql,/v\.governed_wake_nonce IS NOT NULL/);
 assert.equal((sql.match(/governed_wake_nonce/g)||[]).length,1);
 assert.doesNotMatch(sql,/pg_catalog\.to_jsonb\(v\)|DELETE FROM|net\.http_post/);
});

test('completed prior preclaim events remain observations rather than fabricated provider outcomes',()=>{
 const sql=readFileSync(new URL('../sql/reality-final-loop-execution-spine-return-v1.sql',import.meta.url),'utf8');
 assert.match(sql,/SIGNED_WORKER_FINISHED_NO_CANONICAL_CHILD_CLAIM_OBSERVED/);
 assert.match(sql,/r\.status='COMPLETED' AND r\.finished_at IS NOT NULL\s+AND r\.worker_stage IN \('WORKER_RESPONSE_PUBLICATION','SHARED_CONTINUITY_VERIFIER_RETURN_FENCE'\)/);
 assert.match(sql,/v\.governed_wake_queued_at<=r\.started_at AND r\.started_at<=r\.finished_at/);
 assert.match(sql,/a\.provider_alias_observed_deployment_id=a\.runtime_scope->>'target_deployment_id'/);
 assert.match(sql,/'observed_worker_stage',r\.worker_stage/);
 assert.match(sql,/a\.claim_id=v\.release_continuation_claim_id/);
 assert.match(sql,/a\.runtime_scope->>'continuity_revision'=v\.continuity_revision::text/);
 assert.match(sql,/a\.runtime_scope->>'qualifier_receipt_sha256'=v\.source_receipt_sha256/);
 assert.match(sql,/c\.claimant_worker_run_id=r\.run_id OR c\.canonical_verify_invocation_run_id=r\.run_id/);
 assert.match(sql,/'canonical_child_claim_observed',false,'provider_outcome_verified',false/);
 assert.match(sql,/'prior_preclaim_worker_observations',prior_preclaim_events/);
});


import {selectClaimedEvidenceCapability} from '../src/reality-evidence-driven-capability-router-v1.js';

test('signed event selects one installed evidence-only capability, not a fixed workflow',()=>{
 const event='11111111-1111-4111-8111-111111111111';
 const shift='22222222-2222-4222-8222-222222222222';
 const run='33333333-3333-4333-8333-333333333333';
 const delivery={kind:'RESUME',event_id:event,shift_id:shift};
 const receipt={status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',event_id:event,
  shift_id:shift,worker_run_id:run,execution_authorized:false,
  original_job_completed:false,production_changed:false};
 const args={receipt,delivery,workerRunId:run};
 assert.equal(selectClaimedEvidenceCapability(args),null);
 for(const [flag,key] of [
  ['terminal_technical_evidence_only','READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY'],
  ['independent_review_only','INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'],
  ['investigation_only','INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY']
 ]){
  const selected=selectClaimedEvidenceCapability({...args,receipt:{...receipt,[flag]:true}});
  assert.equal(selected.key,key);
  assert.ok(Object.isFrozen(selected));
  assert.throws(()=>selectClaimedEvidenceCapability({...args,receipt:{...receipt,[flag]:true},
   delivery:{...delivery,kind:'START'}}),/RUNTIME_FENCE_REJECTED/);
 }
 for(const changed of [
  {...receipt,event_id:shift},{...receipt,worker_run_id:shift},{...receipt,shift_id:run},
  {...receipt,execution_authorized:true},{...receipt,original_job_completed:true},
  {...receipt,production_changed:true},{...receipt,status:'UNVERIFIED'}
 ])assert.throws(()=>selectClaimedEvidenceCapability({...args,receipt:changed}),/NOT_DURABLY_CLAIMED/);
 assert.throws(()=>selectClaimedEvidenceCapability({...args,receipt:{...receipt,
  terminal_technical_evidence_only:true,independent_review_only:true}}),/CONFLICTING_EVIDENCE_LANES/);
});


test('signed Final Loop bridge does not discard the qualification and unresolved-state evidence',()=>{
 const source=readFileSync(new URL('../src/reality-final-loop-signed-worker-bridge-v1.js',import.meta.url),'utf8');
 assert.match(source,/qualification_verdict:d.qualification_verdict/);
 assert.match(source,/settlement_disposition:d.settlement_disposition/);
 assert.match(source,/reexecution_grant_required:true,verified_learning_eligible:false/);
 assert.match(source,/execution_authorized_by_engine:false,retry_external_effects_authorized:false/);
});

test('qualified handoff consumes the same original goal and excludes independently returned terminal work without altering authority',async()=>{
 const {reconcileGuardedQualificationHandoffs}=await import('../src/reality-final-loop-signed-worker-bridge-v1.js');
 const root='11111111-1111-4111-8111-111111111111';
 const event='22222222-2222-4222-8222-222222222222';
 const goalEvent='33333333-3333-4333-8333-333333333333';
 const second='work:'+'e'.repeat(32);
 const secondSource='https://github.com/maloney2323/Reality/pull/308';
 const anchor={event_id:event,content_sha256:sha('a'),lineage_sha256:sha('b'),
  assertion_time:'2026-12-01T12:00:00Z',source_proof_sha256:sha('c'),
  goal_event_id:goalEvent,acceptance_contract_sha256:sha('d')};
 const h={source_ref:source,original_work_id:work,continuity_identity_verified:true,qualifier_digest_verified:true,
  source_proof_sha256:sha('c'),original_signal_anchor:anchor,independent_original_outcome_verified:false,universe_return_verified:false,execution_authorized:false};
 const settled={...h,source_ref:secondSource,original_work_id:second,independent_original_outcome_verified:true,universe_return_verified:true};
 const guard={status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',owner_id:owner,shift_id:shift,
  continuity_root_id:root,continuity_head_sha256:sha('1'),revision:2,read_only:true,execution_authorized:false,transition_committed:false,
  shift_signal_anchor:{event_id:'44444444-4444-4444-8444-444444444444',worldline_id:root,content_sha256:sha('e'),lineage_sha256:sha('f')},
  handoffs:[h,settled]};
 const pending=[{source_ref:source,original_work_id:work,execution_authorized:false},{source_ref:secondSource,original_work_id:second,execution_authorized:false}];
 const args={handoffs:pending,guard,ownerId:owner,shiftId:shift,rootId:root,head:sha('1'),revision:2};
 const r=reconcileGuardedQualificationHandoffs(args);
 assert.equal(r.handoffs.length,1);
 assert.equal(r.handoffs[0].original_goal_contract_reference.goal_event_id,goalEvent);
 assert.equal(r.handoffs[0].goal_alignment_independently_verified,false);
 assert.deepEqual(r.settled_original_keys,[secondSource+'|'+second]);
 assert.equal(r.execution_authorized,false);
 assert.equal(pending.length,2);
 assert.equal(reconcileGuardedQualificationHandoffs({...args,revision:3}),null);
 assert.equal(reconcileGuardedQualificationHandoffs({...args,guard:{...guard,handoffs:[h]}}),null);
 const missing=reconcileGuardedQualificationHandoffs({...args,guard:{...guard,handoffs:[{...h,original_signal_anchor:null},settled]}});
 assert.equal(missing.handoffs[0].goal_lineage_status,'INDETERMINATE_MISSING_EVIDENCE');
 assert.equal(missing.handoffs[0].execution_authorized,false);
});

test('signed release wake binds the live lease generation under lock before publishing',()=>{
 const sql=readFileSync(new URL('../sql/reality-final-loop-provider-worker-lease-binding-v1.sql',import.meta.url),'utf8');
 const lock=sql.indexOf('FOR UPDATE OF l,run;');
 const recheck=sql.indexOf('IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l',lock);
 const publication=sql.indexOf('INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1',recheck);
 assert.ok(lock>=0&&recheck>lock&&publication>recheck);
 const fence=sql.slice(recheck,publication);
 assert.match(fence,/l.claim_id=p_wake_claim_id/);
 assert.match(fence,/l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp\(\)/);
 assert.match(fence,/run.status='STARTED' AND run.finished_at IS NULL/);
 assert.match(fence,/SIGNED_RELEASE_WAKE_CANONICAL_CLAIM_OR_LEASE_UNVERIFIED/);
 assert.match(sql,/ON CONFLICT \(worker_run_id\) DO NOTHING/);
});

test('registered evidence modes cannot mark a missing outcome as a successful wake',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const verified=[
  ['QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC','DIAGNOSTIC_TEST_PREPARATION_RECORDED_ORIGINAL_OPEN'],
  ['REQUALIFY_EXISTING_CONTINUITY_SOURCE','DIAGNOSTIC_INVESTIGATION_RECORDED_INDEPENDENT_REVIEW_REQUIRED'],
  ['RETURN_VERIFIED_INVOCATION_OBSERVATIONS_NO_REPLAY','LEDGER_RETURN_INDEPENDENTLY_OBSERVED_ORIGINAL_OPEN'],
  ['READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY','TERMINAL_TECHNICAL_EVIDENCE_RETURNED_ORIGINAL_OPEN'],
  ['INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY','INDEPENDENT_INVESTIGATION_REVIEW_RECORDED_ORIGINAL_OPEN'],
  ['INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY','SUSPENSION_INVESTIGATION_RECEIPT_INDEPENDENTLY_READ_BACK']];
 for(const [key,status] of verified){
  assert.equal(Universe.hasVerifiedEvidenceCapabilityOutcome(key,status),true);
  for(const missing of [null,undefined,'WAKE_COMPLETED','OUTCOME_UNKNOWN','LEDGER_RETURN_UNVERIFIED_NO_REPLAY','INDEPENDENT_INVESTIGATION_REVIEW_UNVERIFIED','TERMINAL_TECHNICAL_EVIDENCE_UNVERIFIED','SUSPENSION_INVESTIGATION_OUTCOME_UNVERIFIED'])
   assert.equal(Universe.hasVerifiedEvidenceCapabilityOutcome(key,missing),false);
  for(const [other,otherStatus] of verified)if(other!==key)
   assert.equal(Universe.hasVerifiedEvidenceCapabilityOutcome(key,otherStatus),false);
 }
 assert.equal(Universe.hasVerifiedEvidenceCapabilityOutcome('unknown',verified[0][1]),false);
 for(const status of ['SIGNED_PROVIDER_REVIEW_EVIDENCE_ARCHIVED_ORIGINAL_OPEN','PROVIDER_COMMITTED_SETTLEMENT_QUALIFICATION_REQUIRED','PROVIDER_FENCED_SUCCESSOR_QUALIFICATION_REQUIRED','PROVIDER_ORIGINAL_SETTLEMENT_COMMITTED_AWAITING_INDEPENDENT_READBACK'])
  assert.equal(Universe.hasVerifiedEvidenceCapabilityOutcome('INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',status),true);
});

test('signed exact checkpoint uses the second candidate only and preserves the database causal fence',async()=>{
 const first=work,second='work:'+'2'.repeat(32);
 const other='https://github.com/maloney2323/Reality/issues/302';
 const event='eeeeeeee-eeee-4eee-eeee-eeeeeeeeeeee',lease='ffffffff-ffff-4fff-ffff-ffffffffffff';
 const root='cccccccc-cccc-4ccc-cccc-cccccccccccc',releaseSha='a'.repeat(40);
 const strict={...checkpointEnv,REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED:'true',VERCEL_GIT_COMMIT_SHA:releaseSha};
 const guard={status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',owner_id:owner,shift_id:shift,
  continuity_root_id:root,continuity_head_sha256:sha('e'),revision:1,execution_authorized:false};
 const scope={owner_id:owner,shift_id:shift,event_id:event,worker_run_id:run,lease_id:lease,original_work_id:second,
  source_ref:other,continuity_root_id:root,continuity_head_sha256:sha('e'),continuity_revision:1,
  frozen_shift_scope_sha256:sha('2'),decision:'REFRESH',reason_code:'CANONICAL_ACCEPTANCE_PENDING'};
 const inspection={...expectedInspection,owner_id:owner,shared_continuity_guard:guard,checkpoint_candidates:[
  {original_work_id:first,source_ref:source},{original_work_id:second,source_ref:other}]};
 const claim={status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',event_id:event,worker_run_id:run,
  execution_authorized:false,production_changed:false,exact_checkpoint_scope:scope};
 const release={status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:run,shift_id:shift,
  release_sha:releaseSha,release_activated:false};
 const calls=[];
 const invoke=(response,changes={})=>Universe.recordExactSignedFinalLoopCheckpoint({
  db,wake,claim,release,inspection,delivery:{kind:'RESUME',event_id:event,owner_id:owner,shift_id:shift,release_sha:releaseSha},
  runId:run,leaseId:lease,env:strict,call:async(_db,rpc,args)=>{
   assert.equal(rpc,'reality_record_final_loop_evidence_checkpoint_v1');
   assert.equal(args.p_original_work_id,second);assert.equal(args.p_expected_revision,1);
   calls.push(args);return response;
  },...changes});
 const durable={...receipt,original_work_id:second,shared_continuity_guard_verified:true,
  shared_continuity_observation_sha256:sha('e'),next_continuity_revision:2,event_subscriptions_rebound_to_next_revision:0};
 for(const bad of [{leaseId:event},{claim:{...claim,event_id:lease}},
  {claim:{...claim,exact_checkpoint_scope:{...scope,continuity_revision:2}}},
  {claim:{...claim,exact_checkpoint_scope:{...scope,source_ref:source}}},
  {inspection:{...inspection,checkpoint_candidates:[...inspection.checkpoint_candidates,inspection.checkpoint_candidates[1]]}}]){
  const rejected=await invoke(durable,bad);
  assert.notEqual(rejected.evidence_checkpoint_acknowledged,true);
 }
 assert.equal(calls.length,0);
 const refused=await invoke({status:'FINAL_LOOP_EVENT_SUBSCRIPTION_CAUSAL_RECONCILIATION_REQUIRED'});
 assert.equal(refused.status,'FINAL_LOOP_EVENT_SUBSCRIPTION_CAUSAL_RECONCILIATION_REQUIRED');
 assert.notEqual(refused.evidence_checkpoint_acknowledged,true);
 const result=await invoke(durable);
 assert.equal(calls.length,2);
 assert.equal(result.original_work_id,second);
 assert.equal(result.evidence_checkpoint_acknowledged,true);
 assert.equal(result.event_subscriptions_rebound_to_next_revision,0);
 assert.equal(result.successor_signed_wake_verified,false);
 const unsigned=await record({db,wake,workerRunId:run,inspection,env:strict,call:async()=>assert.fail('unsigned checkpoint wrote')});
 assert.equal(unsigned.status,'FINAL_LOOP_EXACT_SIGNED_CHECKPOINT_SCOPE_REQUIRED');
 const branch={inspection,claim,release,lease,env:strict,
  delivery:{kind:'RESUME',event_id:event,owner_id:owner,shift_id:shift,release_sha:releaseSha}};
 const close=await exerciseWorkerCheckpoint({...branch,dbResult:{...durable,event_subscriptions_rebound_to_next_revision:2}});
 assert.ifError(close.error);
 assert.deepEqual(close.calls,['fresh','witness','checkpoint','pulse','attest','lease_release','publish_receipt_only']);
 assert.equal(close.result.code,200);
 assert.equal(close.result.body.event_subscriptions_rebound_to_next_revision,2);
 assert.equal(close.result.body.universe_publication_deferred_until_next_signed_wake,true);
 assert.equal(close.result.body.successor_signed_wake_verified,false);
 assert.equal(close.result.body.final_loop_universe_feedback,undefined);
 assert.equal(close.result.body.final_loop_executive_brief,undefined);
 for(const [dbResult,code] of [
  [{status:'FINAL_LOOP_EVENT_SUBSCRIPTION_CAUSAL_RECONCILIATION_REQUIRED'},'FINAL_LOOP_EVENT_SUBSCRIPTION_CAUSAL_RECONCILIATION_REQUIRED'],
  [{...durable,next_continuity_revision:3},'FINAL_LOOP_DURABLE_CHECKPOINT_SUBSCRIPTION_CAS_UNVERIFIED_NO_REPLAY']
 ]){
  const hold=await exerciseWorkerCheckpoint({...branch,dbResult});
  assert.equal(hold.error?.message,code);
  assert.deepEqual(hold.calls,['fresh','witness','checkpoint']);
 }
});

test('Universe returns invocation evidence to the same original and same root before acknowledging it',async()=>{
 const event='eeeeeeee-eeee-4eee-eeee-eeeeeeeeeeee', runId='eeeeeeee-eeee-4eee-eeee-eeeeeeeeeeef';
 const rootId='99999999-9999-4999-8999-999999999999';
 const releaseSha='1'.repeat(40),head=sha('a'),nextHead=sha('b'),observationHash=sha('d');
 const noEffect={execution_authorized:false,original_job_completed:false,production_changed:false,replay_authorized:false};
 const delivery={kind:'RESUME',event_id:event,shift_id:shift,owner_id:owner,release_sha:releaseSha};
 const claim={...noEffect,status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',ledger_return_only:true,
  event_id:event,shift_id:shift,owner_id:owner,worker_run_id:runId,original_work_id:work,source_ref:source,
  continuity_head_sha256:head,continuity_revision:8,observation_sha256:observationHash};
 const release={...noEffect,status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',
  worker_run_id:runId,shift_id:shift,release_sha:releaseSha};
 const obligation={original_work_id:work,source_ref:source,continuity_identity_verified:true,qualifier_digest_verified:true,
  source_proof_verified:true,independent_original_outcome_verified:false,execution_spine_readback:{
   status:'SIGNED_INVOCATION_OBSERVATIONS_READY_FOR_CANONICAL_RETURN',observation_sha256:observationHash,
   provider_outcome_verified:false,replay_authorized:false}};
 const guard={...noEffect,status:'FINAL_LOOP_SHARED_CONTINUITY_CHECKED',owner_id:owner,shift_id:shift,
  continuity_root_id:rootId,continuity_head_sha256:head,revision:8,obligations:[obligation]};
 const written={...noEffect,status:'FINAL_LOOP_SPINE_OBSERVATIONS_RETURNED_ORIGINAL_OPEN',canonical_return_committed:true,
  revision:9,event_id:event,continuity_head_sha256:nextHead,observation_sha256:observationHash};
 const after={...guard,revision:9,continuity_head_sha256:nextHead,obligations:[{...obligation,execution_spine_readback:{
  status:'SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN',canonical_return_committed:true,
  canonical_return_event_id:event,canonical_return_head_sha256:nextHead,observation_sha256:observationHash}}]};
 const input={db,claim,delivery,release,workerRunId:runId};
 const runWith=(responses,calls)=>Universe.returnClaimedUniverseInvocationEvidence({...input,
  call:async(_db,rpc,args)=>{
   calls.push([rpc,args]);assert.ok(responses.length>0);return responses.shift();
  }});
 const accepted=[], denied=[],crossed=[];
 const yes=await runWith([guard,written,after],accepted);
 assert.equal(yes.safeResult,'LEDGER_RETURN_INDEPENDENTLY_OBSERVED_ORIGINAL_OPEN');
 assert.deepEqual(accepted.map(x=>x[0]),['reality_read_final_loop_shared_continuity_guard_v1',
  'reality_return_final_loop_invocation_observations_v1','reality_read_final_loop_shared_continuity_guard_v1']);
 assert.equal(accepted[1][1].p_original_work_id,work);
 assert.equal(accepted[1][1].p_expected_head_sha256,head);
 await assert.rejects(runWith([{...guard,obligations:[{...obligation,original_work_id:'work:'+'9'.repeat(32)}]}],denied),
  /LEDGER_RETURN_CURRENT_EVIDENCE_UNVERIFIED/);
 assert.equal(denied.length,1);
 assert.equal((await runWith([guard,written,{...after,continuity_root_id:event}],crossed)).safeResult,
  'LEDGER_RETURN_UNVERIFIED_NO_REPLAY');
 assert.equal(crossed.filter(x=>x[0]==='reality_return_final_loop_invocation_observations_v1').length,1);
});
