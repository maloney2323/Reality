import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import signedWorker from '../api/reality/governed-employee-shift-worker.js';
import {createRileyServiceOriginalRuntime}
 from '../src/reality-riley-service-original-runtime-v1.js';
import {createRileyTrustedOriginalDriver}
 from '../src/reality-riley-trusted-original-driver-bridge-v1.js';

const OWNER='11111111-2222-4333-8444-555555555555';
const SHIFT='22222222-3333-4444-8555-666666666666';
const TRIGGER='33333333-4444-4555-8666-777777777777';
const CONVO='44444444-5555-4666-8777-888888888888';
const SOURCE_EVENT='55555555-6666-4777-8888-999999999999';
const WORK='work:'+'a'.repeat(32);
const SRC='https://github.com/maloney2323/Reality/issues/263';
const DIGEST='sha256:'+'c'.repeat(64);
const db={url:'https://isolated.supabase.co',
 secretKey:'isolated-fake-service-key',project:'isolatedproj'};
const env={VERCEL_ENV:'preview',REALITY_UNIVERSE_PERSISTENCE_ENABLED:'true',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:db.project,
 VERCEL_GIT_COMMIT_SHA:'a'.repeat(40),
 REALITY_GITHUB_TOKEN:'example-github-read-token-value'};
const ctx={
 status:'SHIFT_ORIGINAL_TRUSTED_CONTEXT_READY',
 shift_id:SHIFT,owner_id:OWNER,conversation_id:CONVO,
 goal_id:'goal:owner-accepted-live-repair-263',
 original_work_id:WORK,trigger_id:TRIGGER,
 original_work_event_id:SOURCE_EVENT,source_ref:SRC,
 source_proof_sha256:DIGEST,source_step_index:2,
 owner_scope_verified:true,source_checked:true,
 original_job_settled:false,execution_claim_consumed:false,
 installation_authorized:false,production_changed:false,
};
const args={owner_id:OWNER,shift_id:SHIFT,trigger_id:TRIGGER,
 original_work_id:WORK,source_ref:SRC,source_proof_sha256:DIGEST,
 claim_id:null,read_only:true,preflight_only:true};
function makeJob(){
 return {original_work_id:WORK,original_source_event_id:SOURCE_EVENT,
  owner_id:OWNER,conversation_id:CONVO,
  original_job_settled:false,goal_still_authorized:true,
  work_item:{work_item_id:WORK,workflow_id:'workflow:'+WORK,
   connector:null,consequential:false},
  connector:{execute:async()=>({providerExecutionId:'isolated-source'})},
  independent_verifier:{verify:async()=>({
   original_work_id:WORK,independent:true,independently_verified:true,
   evidence_kind:'OBSERVED_FAILURE',blocker_class:'MISSING_INSTRUMENT',
   provider_effect_may_have_occurred:false,external_action_performed:false
  })},
 };
}
function configured({context=ctx,job=makeJob(),runnerOutcome=null}={}){
 const calls=[],sourceCalls=[];
 const factory=createRileyServiceOriginalRuntime({
  db,env,fetchImpl:async()=>({ok:true}),
  callRpc:async(_db,name,payload)=>{
   calls.push({name,payload});
   if(name==='reality_read_shift_original_execution_context_v1')return context;
   if(name==='reality_read_owner_employee_shifts_v1')return readback();
   if(name==='reality_read_owner_genuine_loop_v1')return ledger();
   throw Error('UNEXPECTED_'+name);
  },
  loadSourceAdapters:opts=>{
   sourceCalls.push(opts);
   return {
    loadAuthorizedInternalJob:async x=>{
     assert.equal(x.original_work_id,WORK);
     assert.equal(x.owner_id,OWNER);
     assert.equal(x.conversation_id,CONVO);
     assert.equal(x.read_only,true);
     return job;
    },
    makeProviderReadback:()=>async()=>({})
   };
  },
  makeOriginalRunner:options=>async originalRequest=>{
   assert.equal(options.session.user_id,OWNER);
   assert.equal(options.conversationId,CONVO);
   assert.equal(originalRequest.originalWorkId,WORK);
   return runnerOutcome||{
    original_work_id:WORK,execution_status:'UNRESOLVED',
    capability_response:'GENUINE_CAPABILITY_GAP_DURABLY_QUEUED',
    original_job_completed:false,new_job_created:false,
    production_changed:false
   };
  }
 });
 return {factory,calls,sourceCalls};
}
function readback(){
 const steps=Array.from({length:8},(_,i)=>({
  step_index:i+1,state:i===1?'SOURCE_CHECKED':i===5?'AWAITING_EXACT_WORK':'QUEUED',
  source_ref:i===1?SRC:null,
  proof_sha256:i===1?DIGEST:null
 }));
 return {status:'OWNER_SCOPED_EMPLOYEE_SHIFT_READBACK',
  work_installation_authorized_by_read:false,
  verified_human_hours_saved:null,production_changed:false,
  shifts:[{shift_id:SHIFT,status:'AWAITING_EXACT_ORIGINAL_WORK',
   planned_start_at:'2026-11-07T13:00:00Z',
   planned_end_at:'2026-11-07T17:00:00Z',
   plan_fingerprint:'sha256:'+'d'.repeat(64),
   steps}]};
}
function ledger(){return {status:'OWNER_GOVERNED_LOOP_READBACK',
 owner_installation_authorized_by_read:false,
 external_action_performed:false,production_changed:false,
 jobs:[{original_work_id:WORK,source_issue_number:263,
  environment:'ISOLATED_PREVIEW',owner_install_approved:false,
  independently_settled:false,phase:'PENDING_FROZEN_REPRODUCTION'}]}}
test('trusted service derives owner, goal, conversation from current DB context and preflights source BEFORE claim',async()=>{
 const {factory,calls,sourceCalls}=configured();
 const loaded=await factory.loadTrustedAuthorizedOriginal(args);
 assert.equal(loaded.source_context.owner_id,OWNER);
 assert.equal(loaded.source_context.conversation_id,CONVO);
 assert.equal(loaded.qualifiedOriginal.original_work_id,WORK);
 assert.equal(loaded.workItem.connector,null);
 assert.equal(loaded.source_adapter_read_only,true);
 assert.equal(calls.length,1);
 assert.equal(calls[0].name,'reality_read_shift_original_execution_context_v1');
 assert.equal(sourceCalls.length,1);
 assert.equal(sourceCalls[0].session.user_id,OWNER);
 assert.equal(sourceCalls[0].env,env);
 assert.equal(loaded.preclaim_verified_source_digest,DIGEST);
});
test('working-version read-only preflight accepts no executable connector and preserves original identity',async()=>{
 const job=makeJob();
 delete job.connector;
 const {factory,calls}=configured({job});
 const loaded=await factory.loadTrustedAuthorizedOriginal(args);
 assert.equal(loaded.qualifiedOriginal.original_work_id,WORK);
 assert.equal(loaded.workItem.connector,null);
 assert.equal(loaded.source_adapter_read_only,true);
 assert.equal(calls.length,1);
 assert.equal(calls[0].name,'reality_read_shift_original_execution_context_v1');
 const output=await factory.runOriginal({...loaded,ownerId:OWNER,shiftId:SHIFT,
  shiftReadback:readback(),ownerLedgerReadback:ledger()});
 assert.equal(output.status,'SAME_ORIGINAL_JOB_SHARED_REPAIR_HANDOFF');
 assert.equal(output.original_job_settled,false);
 assert.equal(output.no_new_original_job_created,true);
 assert.equal(output.installation_authorized_by_employee,false);
 assert.equal(output.production_changed,false);
});
test('working-version read-only preflight still denies consequential, foreign or unverified work',async()=>{
 const valid=makeJob();
 delete valid.connector;
 for(const job of [
  {...valid,work_item:{...valid.work_item,consequential:true}},
  {...valid,work_item:{...valid.work_item,connector:'external'}},
  {...valid,owner_id:CONVO},
  {...valid,independent_verifier:null}
 ]){
  await assert.rejects(configured({job}).factory.loadTrustedAuthorizedOriginal(args),
   /CURRENT_CONTINUITY_ORIGINAL_PRECLAIM_MISMATCH/);
 }
 const bad={...valid,independent_verifier:{verify:async()=>({
  original_work_id:WORK,independent:true,independently_verified:true,
  evidence_kind:'OBSERVED_FAILURE',blocker_class:'MISSING_INSTRUMENT',
  provider_effect_may_have_occurred:true,external_action_performed:false
 })}};
 await assert.rejects(configured({job:bad}).factory.loadTrustedAuthorizedOriginal(args),
  /SOURCE_PROVIDER_PREFLIGHT_NOT_REPRODUCED_NO_CLAIM/);
});
test('custom trusted original execution uses existing source-backed Reality runner and does not certify settlement',async()=>{
 const {factory}=configured();
 const job=await factory.loadTrustedAuthorizedOriginal(args);
 const output=await factory.runOriginal({...job,
  ownerId:OWNER,shiftId:SHIFT,
  shiftReadback:readback(),ownerLedgerReadback:ledger()});
 assert.equal(output.status,'SAME_ORIGINAL_JOB_SHARED_REPAIR_HANDOFF');
 assert.equal(output.original_work_id,WORK);
 assert.equal(output.existing_reality_governed_executor_used,true);
 assert.equal(output.no_new_original_job_created,true);
 assert.equal(output.original_job_settled,false);
 assert.equal(output.independently_verified_final_receipt,false);
 assert.equal(output.installation_authorized_by_employee,false);
 assert.equal(output.production_changed,false);
});
test('source mismatch, lost goal, invalid provider proof cannot consume a job claim',async()=>{
 const badContexts=[
  {...ctx,owner_id:'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'},
  {...ctx,conversation_id:'invalid'},
  {...ctx,original_work_id:'work:'+'b'.repeat(32)},
  {...ctx,execution_claim_consumed:true},
  {...ctx,original_job_settled:true},
  {...ctx,installation_authorized:true},
  {...ctx,source_proof_sha256:'sha256:'+'b'.repeat(64)},
  {...ctx,source_ref:'https://github.com/maloney2323/Reality/issues/178'}
 ];
 for(const bad of badContexts){
  const {factory,sourceCalls}=configured({context:bad});
  await assert.rejects(factory.loadTrustedAuthorizedOriginal(args),
   /RILEY_SERVICE_ORIGINAL_/);
  assert.equal(sourceCalls.length,0);
 }
 const bad={...makeJob(),original_source_event_id:
  '66666666-7777-4888-9999-aaaaaaaaaaaa'};
 await assert.rejects(configured({job:bad}).factory.loadTrustedAuthorizedOriginal(args),
  /CURRENT_CONTINUITY_ORIGINAL_PRECLAIM_MISMATCH/);
});
// Rehearse the current exact signed delivery route in the same frozen test
// command. The legacy SQL proof and trusted driver tests remain below.
import './reality-exact-original-delivery-v1.test.js';
test('canonical worker invokes the exact trusted original route, never a model-selected job',()=>{
 const api=readFileSync(new URL('../api/reality/governed-employee-shift-worker.js',
  import.meta.url),'utf8');
 assert.match(api,/Universe\.runClaimedOriginalDeliveryWake\(exact\)/);
 assert.match(api,/claim:canonicalWakeClaim,delivery:governedWakeScope/);
 assert.match(api,/leaseId:governedWakeClaimId/);
 assert.match(api,/REALITY_EMPLOYEE_SHIFT_WORKER_TOKEN/);
 assert.doesNotMatch(api,/owner_approve_qualified_preview|install_capability/i);
 const sql=readFileSync(new URL(
  '../supabase/migrations/20261107_riley_trusted_shift_execution_context_v1.sql',
  import.meta.url),'utf8');
 for(const marker of [
  "current_user<>'service_role'",
  "reality_read_shift_capability_wake_v1",
  'original_work_event_id',
  'goal_publication_epochs',
  'genuine_independent_final_receipts_v1',
  'governed_employee_original_claims_v1',
  'execution_claim_consumed',
  'grant execute on function public.reality_read_shift_original_execution_context_v1'
 ])assert.match(sql,new RegExp(marker));
 assert.doesNotMatch(sql,/insert into|update reality_internal/i);
});
test('do not run original without exactly owner-bound executable shift and goal continuity',async()=>{
 const {factory}=configured();
 const job=await factory.loadTrustedAuthorizedOriginal(args);
 for(const bad of [
  {...job,source_context:{...job.source_context,shift_id:CONVO}},
  {...job,scope:{...job.scope,owner_id:CONVO}}
 ]){
  await assert.rejects(factory.runOriginal({...bad,
   ownerId:OWNER,shiftId:SHIFT,
   shiftReadback:readback(),ownerLedgerReadback:ledger()}),
   /CURRENT_TRUSTED_ORIGINAL_POSTCLAIM_SCOPE_REQUIRED/);
 }
});
test('trusted original runtime refuses production or missing durable goal state',()=>{
 for(const bad of [
  {...env,VERCEL_ENV:'production'},
  {...env,REALITY_UNIVERSE_PERSISTENCE_ENABLED:'false'},
  {...env,REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'other'}
 ])assert.throws(()=>createRileyServiceOriginalRuntime({
  db,env:bad,loadSourceAdapters:()=>({})
 }),/PREVIEW_SERVICE_DATABASE_BOUNDARY_REQUIRED/);
});


test('genuine durable queue status is the only accepted same-job recovery handoff',async()=>{
 for(const capability_response of [
  null,'REPAIR_HANDOFF_NEEDS_RECONCILIATION','SOME_UNVERIFIED_GAP_STATUS',
  {status:'GENUINE_CAPABILITY_GAP_DURABLY_QUEUED'},true
 ]){
  const {factory}=configured({runnerOutcome:{
   original_work_id:WORK,execution_status:'UNRESOLVED',capability_response,
   original_job_completed:false,new_job_created:false,production_changed:false
  }});
  const job=await factory.loadTrustedAuthorizedOriginal(args);
  const output=await factory.runOriginal({...job,ownerId:OWNER,shiftId:SHIFT,
   shiftReadback:readback(),ownerLedgerReadback:ledger()});
  assert.equal(output.status,'ORIGINAL_JOB_UNRESOLVED_NO_UNSAFE_RETRY');
  assert.equal(output.owner_approval_required,false);
  assert.equal(output.original_job_settled,false);
 }
});
test('no capability-response string may override BLOCKED or VERIFIED execution',async()=>{
 for(const [execution_status,expected] of [
  ['BLOCKED','ORIGINAL_JOB_AUTHORIZATION_BLOCKED'],
  ['VERIFIED','ORIGINAL_JOB_OUTCOME_NEEDS_DURABLE_SETTLEMENT'],
 ]){
  const {factory}=configured({runnerOutcome:{
   original_work_id:WORK,execution_status,
   capability_response:'GENUINE_CAPABILITY_GAP_DURABLY_QUEUED',
   original_job_completed:false,new_job_created:false,production_changed:false
  }});
  const job=await factory.loadTrustedAuthorizedOriginal(args);
  const output=await factory.runOriginal({...job,ownerId:OWNER,shiftId:SHIFT,
   shiftReadback:readback(),ownerLedgerReadback:ledger()});
  assert.equal(output.status,expected);
  assert.equal(output.original_job_settled,false);
 }
});

test('actual worker recovery lane requires a verified persisted shift and eligible work',async()=>{
 const {isBoundedCorrectiveProofWake,classifyCorrectiveProofTick}
  =await import('../src/reality-bounded-corrective-proof-tick-v1.js');
 const pulse={status:'SHIFT_WORKER_PULSE_DURABLY_RECORDED',
  shift_id:SHIFT,wake_count:1,
  installation_authorized:false,production_changed:false};
 const scope={status:'EXACT_SAME_SHIFT_CORRECTIVE_DRAFT_READY_FOR_CI',
  shift_id:SHIFT,original_work_id:WORK,
  original_job_completed:false,installation_authorized:false,
  production_changed:false};
 assert.equal(isBoundedCorrectiveProofWake(pulse,scope),true);
 assert.equal(isBoundedCorrectiveProofWake({...pulse,wake_count:7},scope),true);
 assert.equal(isBoundedCorrectiveProofWake(pulse,null),false);
 assert.equal(isBoundedCorrectiveProofWake(pulse,{...scope,
  status:'NO_UNTESTED_SAME_ORIGINAL_CORRECTIVE_REVISION'}),false);
 assert.equal(isBoundedCorrectiveProofWake({...pulse,installation_authorized:true},scope),false);
 const pending=classifyCorrectiveProofTick({
  status:'CORRECTIVE_CANDIDATE_STAGED_AWAITING_INDEPENDENT_CI',
  new_shift_started:false,original_job_completed:false,
  installation_authorized:false,production_changed:false
 });
 assert.equal(pending.worker_result,'CORRECTIVE_CANDIDATE_INDEPENDENT_CI_PENDING');
 assert.equal(pending.proof_verified,false);
 const unverified=classifyCorrectiveProofTick({
  status:'CORRECTIVE_CI_PASSED_EXACT_INSTALL_REVIEW_REQUIRED',
  new_shift_started:false,original_job_completed:false,
  installation_authorized:false,production_changed:false
 });
 assert.equal(unverified.worker_status,'WAKE_FAILED');
});

// The existing frozen owner-original proof must also exercise the CI broker.
import './reality-corrective-pr-ci-reconciliation-v1.test.js';

test('real signed worker records a safe failure and releases the same lease when independent release proof fails',async t=>{
 const owner='11111111-2222-4333-8444-555555555555',shift='11111111-2222-4333-8444-555555555556';
 const event='11111111-2222-4333-8444-555555555557',nonce='11111111-2222-4333-8444-555555555558';
 const project='abcdefghijklmnopqrst',sha='a'.repeat(40),plan='sha256:'+'b'.repeat(64),token='c'.repeat(64);
 const sensitive='fixture-private-provider-text-not-for-user';
 const environment={
  VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_SHA:sha,VERCEL_GIT_COMMIT_REF:'reality/fixture-signed-worker',
  REALITY_EMPLOYEE_SHIFT_WORKER_TOKEN:token,REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_CANONICAL_EVENT_ONLY_WORKER_ENABLED:'true',REALITY_CONTINUOUS_RELIABILITY_ENABLED:'true',
  REALITY_RELIABILITY_BENCHMARK_PROJECT_REF:project,REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF:project,
  REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL:'https://'+project+'.supabase.co',
  REALITY_UNIVERSE_PERSISTENCE_KEY:'fixture-database-service-credential',
  REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,REALITY_RELEASE_CONTROL_DB_PROJECT_REF:project,
  REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:project,REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID:owner,
  REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID:shift,REALITY_FINAL_LOOP_SHARED_BENCHMARK_STAGING_ENABLED:'true',
  REALITY_FINAL_LOOP_EVENT_TRIGGER_ENABLED:'true',REALITY_FINAL_LOOP_ENGINE_SHADOW_ENABLED:'true',
  REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED:'true',REALITY_FINAL_LOOP_EVENT_RESUME_SHADOW_ENABLED:'true',
  REALITY_FINAL_LOOP_PREVIEW_SOURCE_PLAN_WAKE_ONLY:'false',REALITY_FINAL_LOOP_PR_SOURCE_PLANS_DB_ISOLATED:'false',
  REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF:'different-fixture-project',
  REALITY_FINAL_LOOP_CHILD_EXECUTION_ENABLED:'false',REALITY_FINAL_LOOP_PARENT_DELIVERY_ENABLED:'false',
  REALITY_SIGNED_WORKER_RELEASE_ATTESTATION_ENABLED:'true',
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'REQUALIFY_EXISTING_CONTINUITY_SOURCE'
 };
 const oldEnv=Object.fromEntries(Object.keys(environment).map(k=>[k,process.env[k]]));
 Object.assign(process.env,environment);
 t.after(()=>{for(const [k,v] of Object.entries(oldEnv)){if(v===undefined)delete process.env[k];else process.env[k]=v;}});
 const flags={original_job_completed:false,installation_authorized:false,production_changed:false};
 const calls=[];let lease,run;
 t.mock.method(console,'warn',()=>{});
 t.mock.method(globalThis,'fetch',async(url,request)=>{
  const target=new URL(String(url));
  assert.equal(target.origin,'https://'+project+'.supabase.co');
  const rpc=target.pathname.split('/').at(-1),args=JSON.parse(request.body);
  calls.push({rpc,args});
  const reply=data=>({ok:true,json:async()=>data});
  if(rpc==='reality_read_current_shift_execution_graph_v1')
   return reply({...flags,status:'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',owner_id:owner,shift_id:shift,
    plan_fingerprint:plan,completion_bound:true,execution_scope_from_owner_warrant_only:true,new_job_created:false});
  if(rpc==='reality_claim_governed_shift_worker_run_v1'){
   lease=args.p_claim_id;return reply({...flags,status:'WAKE_CLAIMED',claim_id:lease});
  }
  if(rpc==='reality_record_signed_worker_actual_run_v1'){
   if(args.p_status==='STARTED')run=args.p_run_id;
   return reply({...flags,status:'SIGNED_WORKER_RUN_'+args.p_status,run_id:args.p_run_id,
    actual_worker_process_seen:true,repair_executed:false});
  }
  if(rpc==='reality_claim_canonical_governed_wake_v1')
   return reply({...flags,status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',event_id:event,shift_id:shift,
    owner_id:owner,worker_run_id:run,execution_authorized:false,source_check_only:true,
    source_check_scope:{event_id:event,shift_id:shift,owner_id:owner,worker_run_id:run,
     source_check_only:true,investigation_authorized:false,execution_authorized:false,replay_authorized:false}});
  if(rpc==='reality_record_current_shift_worker_pulse_v1')
   return reply({...flags,status:'SHIFT_WORKER_PULSE_DURABLY_RECORDED',shift_id:shift});
  if(rpc==='reality_record_signed_worker_release_wake_v1')
   return reply({status:'RELEASE_WITNESS_UNVERIFIED',provider_error:sensitive});
  if(rpc==='reality_record_employee_shift_worker_pulse_v1')return reply({status:'SHIFT_WORKER_PULSE_DURABLY_RECORDED'});
  if(rpc==='reality_release_governed_shift_worker_run_v1')return reply({...flags,status:'WAKE_RELEASED'});
  throw Error('UNEXPECTED_PROVIDER_OR_DATABASE_CALL:'+rpc);
 });
 const res={code:null,body:null,setHeader(){return this;},status(x){this.code=x;return this;},json(x){this.body=x;return this;}};
 const headers={authorization:'Bearer '+token,'x-reality-governed-owner-id':owner,'x-reality-governed-shift-id':shift,
  'x-reality-governed-plan-fingerprint':plan,'x-reality-governed-event-id':event,'x-reality-governed-wake-nonce':nonce,
  'x-reality-governed-wake-kind':'DIAGNOSTIC','x-reality-governed-release-sha':sha};
 await signedWorker({method:'POST',headers},res);
 assert.equal(res.code,503);
 assert.equal(res.body.work_completed,false);
 assert.equal(res.body.installation_authorized,false);
 const stage='CURRENT_SOURCE_CHECK_RELEASE_ATTESTATION';
 assert.deepEqual(calls.filter(c=>c.rpc==='reality_record_signed_worker_actual_run_v1').map(c=>c.args),[
  {p_run_id:run,p_status:'STARTED',p_stage:'SHIFT_DB_BOUNDARY'},{p_run_id:run,p_status:'FAILED',p_stage:stage}]);
 assert.deepEqual(calls.filter(c=>c.rpc==='reality_record_employee_shift_worker_pulse_v1').map(c=>c.args),[
  {p_shift_id:shift,p_status:'WAKE_FAILED',p_safe_result:'WORKER_'+stage+'_UNVERIFIED'}]);
 assert.deepEqual(calls.at(-1),{rpc:'reality_release_governed_shift_worker_run_v1',args:{p_claim_id:lease}});
 assert.equal(calls.length,10);
 assert.ok(!JSON.stringify({calls,response:res.body,warnings:console.warn.mock.calls.map(c=>c.arguments)}).includes(sensitive));
});
