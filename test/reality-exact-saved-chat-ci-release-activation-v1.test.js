import test from 'node:test';
import assert from 'node:assert/strict';
import {deliverOnceApprovedSignedWorkerCapability as run,SAVED_CHAT_CI_RELEASE as cap}
 from '../src/reality-signed-worker-capability-delivery-v1.js';
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const h=c=>'sha256:'+c.repeat(64);
const ownerId=id(1),shiftId=id(2),targetReleaseSha='a'.repeat(40),targetReleaseRef='fixture/chat-verifier';
const scheduledAlias='fixture-signed-worker.vercel.app', target_deployment_id='dpl_fixture12345';
const env={VERCEL_ENV:'preview',REALITY_SIGNED_CAPABILITY_DELIVERY_ENABLED:'true',
 REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',REALITY_RELEASE_CONTROL_DB_PROJECT_REF:'r'.repeat(20),
 REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF:'q'.repeat(20)};
const runtime_scope={target_environment:env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY,owner_id:ownerId,shift_id:shiftId,
 scheduled_alias:scheduledAlias,release_sha:targetReleaseSha,release_ref:targetReleaseRef,capability_key:cap,
 runtime_database_project_ref:env.REALITY_RELEASE_CONTROL_DB_PROJECT_REF,
 qualification_database_project_ref:env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF,
 target_deployment_id,continuity_root_id:id(3),continuity_head_sha256:h('e'),continuity_revision:2,
 original_work_id:'work:'+'a'.repeat(32),qualifier_receipt_sha256:h('a'),plan_fingerprint:h('b'),
 provider_release_proof_sha256:h('c'),independent_isolation_proof_sha256:h('d'),cron_job_id:1,gateway_ci_run_id:2,
 runtime_same_shift_verified:true,independent_gateway_ci_verified:true,independent_qualification_branch_verified:true,
 chat_goal_qualification_only:true,candidate_ci_only:true,child_execution_enabled:false,parent_delivery_enabled:false,
 production_changed:false,installation_authorized:false,external_publication_authorized:false,replay_authorized:false,
 source_ref:'supabase:reality_chat_messages:'+id(4),message_sha256:'b'.repeat(64),
 saved_chat_publish_event_id:id(5),saved_chat_publisher_worker_run_id:id(6),saved_chat_request_id:id(7),
 saved_chat_conversation_id:id(8),saved_chat_candidate_sha256:h('f'),saved_chat_artifact_commit_sha:'c'.repeat(40),
 saved_chat_qualification_set_sha256:h('1'),saved_chat_continuity_ci_run_id:3};
const candidate={sha:targetReleaseSha,branch:targetReleaseRef,shift_id:shiftId,capability_key:cap,scheduled_alias:scheduledAlias,
 environment:runtime_scope.target_environment,operating_lane:'NORMAL_SIGNED_SHIFT',source_staging_only:false,
 owner_packet_handler_registered:true,isolated_database_independently_verified:false,preview_only:true,provider_deployment_ready:true,production_changed:false,runtime_scope};
const ci={status:'INDEPENDENT_FROZEN_CI_PASSED',release_sha:targetReleaseSha,independently_verified:true,test_source_pinned:true,run_id:4};
function fixture({denied=false,foreign=false,drift=false,mismatch=false}={}){
 let reads=0,claims=0;
 const args={env,ownerId,shiftId,targetReleaseSha,targetReleaseRef,capabilityKey:cap,scheduledAlias,ci,releaseCandidate:candidate,
  observeAlias:async()=>({provider:'VERCEL',independently_observed:true,preview_only:true,project_verified:true,alias:scheduledAlias,
    resolved_release_sha:targetReleaseSha,resolved_branch:targetReleaseRef,
    deployment_id:foreign||(++reads===2&&drift)?'dpl_foreign12345':target_deployment_id}),
  claimApprovedRelease:async input=>{
   claims++;
   if(denied||claims>1)return {status:'SIGNED_RELEASE_EXACT_ONE_USE_AUTHORITY_MISSING'};
   assert.equal(input.previous_release_sha,targetReleaseSha);
   return {...input,status:'EXACT_SIGNED_CAPABILITY_DELIVERY_CLAIMED',claim_id:id(9),approval_receipt_sha256:h('9'),
    runtime_scope:mismatch?{...input.runtime_scope,saved_chat_publish_event_id:id(10)}:input.runtime_scope,
    target_environment:runtime_scope.target_environment,one_use_service_claim:true,owner_approved_exact_release:true,
    production_change_permitted:false};
  },
  assignAlias:()=>assert.fail('Same-deployment Chat CI verifier must never write the alias')};
 return {args,claims:()=>claims};
}
test('exact same-deployment verifier consumes one existing owner claim without alias mutation or replay',async()=>{
 const f=fixture(),r=await run(f.args);
 assert.equal(r.status,'SIGNED_CAPABILITY_DELIVERY_ALIAS_VERIFIED_AWAITING_WORKER_WAKE');
 assert.equal(r.provider_assignment_attempted,false);
 assert.equal(r.signed_worker_new_release_observed,false);
 assert.equal((await run(f.args)).status,'SIGNED_CAPABILITY_DELIVERY_EXACT_OWNER_AUTHORITY_MISSING');
});
test('wrong deployment, denied claim, changed publication and alias drift cannot activate the verifier',async()=>{
 for(const [option,status,n] of [
  ['foreign','SIGNED_SAVED_CHAT_CI_ALIAS_OR_INDEPENDENT_PROOF_UNVERIFIED',0],
  ['denied','SIGNED_CAPABILITY_DELIVERY_EXACT_OWNER_AUTHORITY_MISSING',1],
  ['mismatch','SIGNED_CAPABILITY_DELIVERY_EXACT_OWNER_AUTHORITY_MISSING',1],
  ['drift','SIGNED_CAPABILITY_DELIVERY_OLD_ALIAS_DRIFT_NO_WRITE',1]]){
  const f=fixture({[option]:true});
  assert.equal((await run(f.args)).status,status);
  assert.equal(f.claims(),n);
 }
});

test('an isolated-only release or another owner cannot borrow the verifier claim',async()=>{
 const f=fixture();
 assert.equal((await run({...f.args,releaseCandidate:{...candidate,environment:'ISOLATED_PREVIEW',
  isolated_database_independently_verified:true}})).status,'SIGNED_CAPABILITY_DELIVERY_PINNED_CI_OR_RELEASE_UNVERIFIED');
 assert.equal((await run({...f.args,ownerId:id(11)})).status,'SIGNED_SAVED_CHAT_CI_ALIAS_OR_INDEPENDENT_PROOF_UNVERIFIED');
 assert.equal(f.claims(),0);
});
