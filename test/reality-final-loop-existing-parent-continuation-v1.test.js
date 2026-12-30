import test from 'node:test';
import assert from 'node:assert/strict';
import {canonicalParentAcceptanceBoundary,verifyCanonicalParentEvent,advanceOneFinalLoopParentIntegration,qualifyParentIntegrationOutputFormat} from '../src/reality-final-loop-parent-integration-worker-v1.js';
import {advanceOneFinalLoopParentDelivery} from '../src/reality-final-loop-parent-delivery-worker-v1.js';
const id=n=>String(n).padStart(8,'0')+'-1111-4111-8111-111111111111';
const hash=n=>'sha256:'+n.repeat(64);
const project='fixturebenchmark00001',db={project,strictSecrets:true};
const env={VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
 REALITY_FINAL_LOOP_ENGINE_SHADOW_ENABLED:'true',REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED:'true',
 REALITY_FINAL_LOOP_CHILD_EXECUTION_ENABLED:'false',REALITY_FINAL_LOOP_PARENT_DELIVERY_ENABLED:'false',
 REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:project,REALITY_RELEASE_CONTROL_DB_PROJECT_REF:project,
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,VERCEL_GIT_COMMIT_SHA:'a'.repeat(40)};
const proof={status:'EXACT_PARENT_CONTINUATION_VERIFIED',stage:'INTEGRATE_PREPARE',event_id:id(1),shift_id:id(2),
 worker_run_id:id(3),owner_id:id(4),plan_id:id(5),packet_id:id(6),release_claim_id:id(7),continuity_root_id:id(8),
 original_work_id:'work:'+'b'.repeat(32),source_ref:'https://github.com/maloney2323/Reality/pull/99',
 release_sha:env.VERCEL_GIT_COMMIT_SHA,source_head_sha:'c'.repeat(40),continuity_head_sha256:hash('1'),
 child_receipts_sha256:hash('2'),prior_receipt_sha256:hash('3'),source_manifest_sha256:hash('4'),acceptance_contract_sha256:hash('5'),
 continuity_revision:21,verified_children:5,cross_scope_verified:false,new_authority_granted:false,original_job_completed:false,production_changed:false};
const args={db,env,eventId:id(1),shiftId:id(2),workerRunId:id(3)};
const mock=(p)=>async(_db,name,input)=>{
 assert.equal(name,'reality_read_final_loop_claimed_parent_continuation_v1');
 assert.deepEqual(input,{p_shift_id:id(2),p_event_id:id(1),p_worker_run_id:id(3)});return p;
};
test('exact signed parent event reuses current benchmark authority, not a broad delivery switch',async()=>{
 assert.equal(canonicalParentAcceptanceBoundary(db,env),true);
 assert.deepEqual(await verifyCanonicalParentEvent({...args,call:mock(proof)}),proof);
 for(const changed of [{event_id:id(9)},{worker_run_id:id(9)},{release_sha:'d'.repeat(40)},{new_authority_granted:true},{original_job_completed:true},{production_changed:true},{stage:'UNKNOWN'},{verified_children:0}]){
  assert.equal(await verifyCanonicalParentEvent({...args,call:mock({...proof,...changed})}),null);
 }
 assert.equal(await verifyCanonicalParentEvent({...args,env:{...env,VERCEL_ENV:'production'},call:()=>{throw Error('unexpected RPC')}}),null);
 assert.equal(await verifyCanonicalParentEvent({...args,env:{...env,REALITY_FINAL_LOOP_PARENT_DELIVERY_ENABLED:'true'},call:()=>{throw Error('unexpected RPC')}}),null);
});
test('existing child event remains distinct; stale parent events never reach model or publication',async()=>{
 assert.deepEqual(await verifyCanonicalParentEvent({...args,call:mock({status:'NOT_PARENT_CONTINUATION'})}),{status:'NOT_PARENT_CONTINUATION'});
 const noFetch=()=>{throw Error('unexpected external call')};
 const result=await advanceOneFinalLoopParentIntegration({...args,canonicalEventId:id(1),call:mock({...proof,stage:'PUBLISH'}),fetchImpl:noFetch});
 assert.equal(result.status,'FINAL_LOOP_PARENT_EXACT_CANONICAL_EVENT_REQUIRED');
 const publish=await advanceOneFinalLoopParentDelivery({...args,canonicalEventId:id(1),call:mock({...proof,stage:'PUBLISH'}),fetchImpl:noFetch});
 assert.equal(publish.status,'FINAL_LOOP_PARENT_PREVIEW_PUBLICATION_CAPABILITY_UNAVAILABLE_NO_RESERVATION');
 const verify=await advanceOneFinalLoopParentDelivery({...args,canonicalEventId:id(1),call:mock({...proof,stage:'RETURN'}),fetchImpl:noFetch});
 assert.equal(verify.status,'FINAL_LOOP_PARENT_EXACT_CANONICAL_DELIVERY_EVENT_REQUIRED');
});
test('integration uses the successful strict output strategy with exactly the frozen child identities',()=>{
 const reviews=[1,2,3,4,5].map(i=>({child_work_id:'work:'+String(i).repeat(32)}));
 const f=qualifyParentIntegrationOutputFormat(reviews);
 assert.equal(f.strict,true);
 assert.deepEqual(f.schema.properties.reviewed_child_ids.items.enum,reviews.map(x=>x.child_work_id));
 assert.equal(f.schema.properties.reviewed_child_ids.minItems,5);
 assert.equal(f.schema.properties.reviewed_child_ids.maxItems,5);
 assert.equal(f.schema.additionalProperties,false);
 assert.throws(()=>qualifyParentIntegrationOutputFormat([reviews[0],reviews[0]]));
 assert.throws(()=>qualifyParentIntegrationOutputFormat([]));
});

import {selectRegisteredSignedEventCapability} from '../src/reality-evidence-driven-capability-router-v1.js';
test('parent continuation stays inside the same signed registered capability selector',()=>{
 const key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM';
 const scope={parentContinuation:proof,claimedParentStage:proof.stage,
  continuity:{shared_continuity_guard:{status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',
   owner_id:proof.owner_id,shift_id:proof.shift_id,continuity_root_id:proof.continuity_root_id,
   continuity_head_sha256:proof.continuity_head_sha256,revision:proof.continuity_revision,execution_authorized:false,original_job_completed:false}},
  delivery:{kind:'RESUME',event_id:proof.event_id,owner_id:proof.owner_id,shift_id:proof.shift_id,release_sha:proof.release_sha,plan_fingerprint:hash('6')},
  wake:{status:'SHIFT_WORKER_PULSE_DURABLY_RECORDED',shift_id:proof.shift_id},
  graph:{status:'UNIFIED_OWNER_JOB_CONTROL_READY',owner_id:proof.owner_id,shift_id:proof.shift_id,plan_fingerprint:hash('6'),installation_authorized:false,production_changed:false,
   jobs:[{original_work_id:proof.original_work_id,source_ref:proof.source_ref,phase:'BLOCKED',original_kind:'REAL_PR_REVIEW_ORIGINAL',independent_source_proof_verified:true}]},
  release:{status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:proof.worker_run_id,shift_id:proof.shift_id,release_sha:proof.release_sha,release_claim_id:proof.release_claim_id},
  workerRunId:proof.worker_run_id,registeredActionKeys:[key],env:{...env,REALITY_FINAL_LOOP_REVIEW_TRANSPORT_ENABLED:'true',REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:key}};
 assert.equal(selectRegisteredSignedEventCapability(scope),key);
 for(const change of [{parentContinuation:null},{parentContinuation:{...proof,new_authority_granted:true}},
  {claimedParentStage:'PUBLISH'},{release:{...scope.release,release_claim_id:id(9)}},
  {graph:{...scope.graph,jobs:[]}},{continuity:{shared_continuity_guard:{...scope.continuity.shared_continuity_guard,revision:22}}}])
  assert.equal(selectRegisteredSignedEventCapability({...scope,...change}),null);
});
