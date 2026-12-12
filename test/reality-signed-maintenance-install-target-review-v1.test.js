import {stripTypeScriptTypes} from 'node:module';
import {exactMaintenanceTargetArtifact,matchesExactMaintenanceTargetArtifact}
 from '../supabase/functions/_shared/reality-exact-maintenance-target-artifact-v1.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {independentlyReviewSignedMaintenanceInstallTarget as review}
 from '../src/reality-signed-maintenance-verified-artifact-handoff-v1.js';
const db={project:'benchmark',strictSecrets:true,
 url:'https://benchmark.supabase.co',
 secretKey:'isolated-worker-service-key-abcdef'};
const env={VERCEL_ENV:'preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'benchmark',
 VERCEL_GIT_COMMIT_SHA:'a'.repeat(40)};
const shiftId='ee80b4d8-0546-4269-9cfc-7bf6cb2b97ce';
const workerRunId='22222222-2222-4222-8222-222222222222';
const maintenanceId='05d1e1a9-8f9e-43a5-94ba-acd367cc2611';
const ownerId='11111111-1111-4111-8111-111111111111';
const verified={ok:true,source_read_only:true,model_generated:false,
 independent_frozen_red_verified:false,independent_ci_verified:false,
 status:'EXACT_SIGNED_MAINTENANCE_INSTALL_TARGET_INDEPENDENTLY_REVIEWED',
 shift_id:shiftId,maintenance_id:maintenanceId,owner_id:ownerId,
 candidate_commit_sha:'b'.repeat(40),candidate_source_blob_sha:'c'.repeat(40),
 target_branch:'reality/chat-direct-work-handoff-20261115',
 target_head_sha:'d'.repeat(40),target_existing_blob_sha:'e'.repeat(40),
 target_review_receipt_sha256:'sha256:'+'f'.repeat(64),
 install_target_verified:true,owner_approval_ready:false,
 installation_authorized:false,repair_executed:false,repair_installed:false,
 original_job_completed:false,production_changed:false,new_shift_started:false};
function harness(receipt=verified,{ok=true}={}){
 const calls=[];
 return {calls,fetchImpl:async(url,opt)=>{
  calls.push({url,opt});
  assert.equal(url,'https://benchmark.supabase.co/functions/v1/reality-signed-maintenance-repair-source-broker-v1');
  assert.equal(opt.method,'POST');
  assert.equal(opt.redirect,'error');
  assert.equal(opt.headers.apikey,db.secretKey);
  assert.equal(opt.headers.authorization,'Bearer '+db.secretKey);
  assert.ok(opt.signal instanceof AbortSignal);
  const b=JSON.parse(opt.body);
  assert.deepEqual(b,{mode:'target',shift_id:shiftId,worker_run_id:workerRunId,
   release_sha:env.VERCEL_GIT_COMMIT_SHA});
  return {ok,json:async()=>receipt};
 }};
}
test('existing signed worker independently reconciles broker target receipt without install or owner approval',async()=>{
 const h=harness();
 const r=await review({db,env,shiftId,workerRunId,fetchImpl:h.fetchImpl});
 assert.equal(r.status,verified.status);
 assert.equal(r.install_target_verified,true);
 assert.equal(r.owner_approval_ready,false);
 assert.equal(r.installation_authorized,false);
 assert.equal(r.repair_installed,false);
 assert.equal(r.original_job_completed,false);
 assert.equal(r.target_review_receipt_sha256,verified.target_review_receipt_sha256);
 assert.equal(h.calls.length,1);
});
test('source drift and missing work both fail closed, with no installation',async()=>{
 for(const status of [
  'SIGNED_MAINTENANCE_INSTALL_TARGET_SOURCE_DRIFT_REQUALIFICATION_REQUIRED',
  'SIGNED_MAINTENANCE_INSTALL_TARGET_PROVIDER_PROOF_UNAVAILABLE',
  'NO_SIGNED_MAINTENANCE_INSTALL_TARGET_REVIEW_DUE']){
  const h=harness({...verified,status,maintenance_id:maintenanceId});
  const r=await review({db,env,shiftId,workerRunId,fetchImpl:h.fetchImpl});
  assert.equal(r.status,status);
  assert.equal(r.install_target_verified,false);
  assert.equal(r.original_job_completed,false);
  assert.equal(r.installation_authorized,false);
 }
});
test('forged install approval, wrong owner scope or unsigned broker verdict fail closed',async()=>{
 for(const bad of [
  {installation_authorized:true},{repair_installed:true},
  {owner_approval_ready:true},{source_read_only:false},
  {target_branch:'main'},{shift_id:'00000000-0000-4000-8000-000000000000'},
  {target_review_receipt_sha256:'not-a-receipt'}]){
  const h=harness({...verified,...bad});
  await assert.rejects(
   review({db,env,shiftId,workerRunId,fetchImpl:h.fetchImpl}),
   /SIGNED_REPAIR_ARTIFACT_INSTALL_TARGET_(?:BROKER_AUTHORITY_INVALID|SIGNED_RECEIPT_INVALID)/);
 }
});
test('unsigned environment and provider outage cannot grant work authority',async()=>{
 let calls=0;
 await assert.rejects(review({db,env:{...env,VERCEL_ENV:'production'},
  shiftId,workerRunId,fetchImpl:async()=>{calls++;}}),
  /SIGNED_REPAIR_ARTIFACT_INSTALL_TARGET_SIGNED_OWNER_SCOPE_REQUIRED/);
 assert.equal(calls,0);
 const h=harness({...verified},{ok:false});
 const r=await review({db,env,shiftId,workerRunId,fetchImpl:h.fetchImpl});
 assert.equal(r.install_target_verified,false);
 assert.equal(r.original_job_completed,false);
});
test('the signed worker and EXISTING broker use one owner-bound artifact receipt, not a new engine',()=>{
 const worker=readFileSync(new URL('../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 const broker=readFileSync(new URL('../supabase/functions/reality-signed-maintenance-repair-source-broker-v1/index.ts',import.meta.url),'utf8');
 const sql=readFileSync(new URL('../supabase/migrations/20261120202000_signed_maintenance_artifact_install_target_review_v1.sql',import.meta.url),'utf8');
 const universe=readFileSync(new URL('../src/reality-universe-interface-v1.js',import.meta.url),'utf8');
 assert.match(worker,/await Universe\.runClaimedSignedChatGoal\(chatAction\)/);
 assert.match(worker,/outcome\.durable_maintenance_target_review_reobserved!==true/);
 assert.match(universe,/runClaimedSignedChatGoal/);
 assert.match(universe,/reality_ack_exact_maintenance_target_review_wake_v1/);
 assert.match(broker,/if\(b\?\.mode==='target'\)/);
 assert.match(broker,/reality_read_signed_maintenance_install_target_review_v1/);
 assert.match(broker,/reality_record_signed_maintenance_install_target_review_v1/);
 assert.match(broker,/verifiedGithubBlob\(c,x\.source_path,x\.candidate_commit_sha\)/);
 assert.match(broker,/const second=await github/);
 assert.match(sql,/target_review_worker_run_id <> observed_worker_run_id/);
 assert.match(sql,/w\.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'/);
 assert.match(sql,/'owner_approval_ready',false/);
 assert.doesNotMatch(sql,/cron\.schedule|net\.http_post/);
});

const exactArtifact={owner_id:ownerId,shift_id:shiftId,maintenance_id:maintenanceId,
 source_ref:'https://github.com/maloney2323/Reality/pull/201',
 candidate_commit_sha:verified.candidate_commit_sha,candidate_source_blob_sha:verified.candidate_source_blob_sha,
 case_ci_receipt_sha256:'sha256:'+'1'.repeat(64),artifact_receipt_sha256:'sha256:'+'2'.repeat(64),
 github_artifact_digest:'sha256:'+'3'.repeat(64)};
test('canonical target reviewer requires an exact artifact and rejects any different receipt',async()=>{
 let calls=0;
 const opts={db,env:{...env,REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW'},
  shiftId,workerRunId,fetchImpl:async()=>{calls++;throw Error('unexpected provider call');}};
 assert.equal((await review(opts)).status,'EXACT_MAINTENANCE_TARGET_ARTIFACT_REQUIRED_NO_REPLAY');
 assert.equal((await review({...opts,expectedArtifact:{...exactArtifact,shift_id:ownerId}})).status,
  'EXACT_MAINTENANCE_TARGET_ARTIFACT_REQUIRED_NO_REPLAY');
 assert.equal(calls,0);
 const invoke=receipt=>review({...opts,expectedArtifact:exactArtifact,fetchImpl:async(_url,opt)=>{
  calls++;assert.deepEqual(JSON.parse(opt.body).expected_artifact,exactArtifact);
  return {ok:true,json:async()=>receipt};
 }});
 const r=await invoke({...verified,...exactArtifact});
 assert.equal(r.install_target_verified,true);
 assert.equal(r.owner_approval_ready,false);
 for(const k of ['maintenance_id','case_ci_receipt_sha256','artifact_receipt_sha256','github_artifact_digest','candidate_commit_sha']){
  await assert.rejects(invoke({...verified,...exactArtifact,[k]:null}),/INSTALL_TARGET_SIGNED_RECEIPT_INVALID/);
 }
});
test('review scope cannot be replaced by another artifact in the same shift',()=>{
 assert.deepEqual(exactMaintenanceTargetArtifact(exactArtifact),exactArtifact);
 assert.equal(matchesExactMaintenanceTargetArtifact(exactArtifact,exactArtifact),true);
 assert.equal(matchesExactMaintenanceTargetArtifact(exactArtifact,{...exactArtifact,artifact_receipt_sha256:'sha256:'+'4'.repeat(64)}),false);
 assert.equal(exactMaintenanceTargetArtifact({...exactArtifact,installation_authorized:true}),null);
 const broker=readFileSync(new URL('../supabase/functions/reality-signed-maintenance-repair-source-broker-v1/index.ts',import.meta.url),'utf8');
 const target=broker.slice(broker.indexOf('async function verifiedTarget('),broker.indexOf('async function verifiedReleaseCi('));
 const mismatch=target.indexOf('!matchesExactMaintenanceTargetArtifact(exact,x)');
 assert.ok(mismatch>=0&&mismatch<target.indexOf('await github('));
 assert.ok(mismatch<target.indexOf("'reality_record_signed_maintenance_install_target_review_v1'"));
});

test('the broker stops a foreign current artifact before fetching or recording a target',async()=>{
 const source=readFileSync(new URL('../supabase/functions/reality-signed-maintenance-repair-source-broker-v1/index.ts',import.meta.url),'utf8');
 const start=source.indexOf('async function verifiedTarget(');
 const end=source.indexOf('async function verifiedReleaseCi(',start);
 const code=stripTypeScriptTypes(source.slice(start,end));
 let ledgerReads=0;
 const readback={...exactArtifact,status:'SIGNED_MAINTENANCE_EXACT_INSTALL_TARGET_REVIEW_DUE',
  candidate_commit_sha:'d'.repeat(40),reviewer_worker_run_id:workerRunId,
  artifact_worker_run_id:'33333333-3333-4333-8333-333333333333',
  source_path:'src/isolated-fixture.js',target_branch:verified.target_branch,historical_source_blob_sha:'c'.repeat(40),
  installation_authorized:false,original_job_completed:false,owner_approval_ready:false,production_changed:false,new_shift_started:false};
 const hosted=Function('exactMaintenanceTargetArtifact','matchesExactMaintenanceTargetArtifact',
  'UUID','SHA','HASH','TARGET_BRANCH','rpc','github','response','fail',code+'\nreturn verifiedTarget;')(
  exactMaintenanceTargetArtifact,matchesExactMaintenanceTargetArtifact,/^[a-f0-9-]{36}$/,/^[a-f0-9]{40}$/,
  /^sha256:[a-f0-9]{64}$/,verified.target_branch,async(_c,name)=>{
   assert.equal(name,'reality_read_signed_maintenance_install_target_review_v1');
   ledgerReads++;return readback;
  },async()=>assert.fail('wrong artifact must not reach the provider'),
  (http,status)=>({http,status}),status=>assert.fail(status));
 const result=await hosted({}, {mode:'target',shift_id:shiftId,worker_run_id:workerRunId,
  release_sha:env.VERCEL_GIT_COMMIT_SHA,expected_artifact:exactArtifact});
 assert.equal(result.status,'EXACT_MAINTENANCE_TARGET_ARTIFACT_SCOPE_MISMATCH_NO_REPLAY');
 assert.equal(ledgerReads,1);
});

test('the signed target review routes only the exact owned artifact and reobserves a durable receipt',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const event='11111111-1111-4111-8111-111111111111',lease='22222222-2222-4222-8222-222222222222';
 const original='work:'+'a'.repeat(32), source=exactArtifact.source_ref;
 const denied={installation_authorized:false,original_job_completed:false,execution_authorized:false,production_changed:false};
 const args={db,runId:workerRunId,leaseId:lease,
  env:{...env,REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
   REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW'},
  delivery:{kind:'RESUME',event_id:event,owner_id:ownerId,shift_id:shiftId,release_sha:env.VERCEL_GIT_COMMIT_SHA},
  release:{status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',shift_id:shiftId,worker_run_id:workerRunId,
   release_sha:env.VERCEL_GIT_COMMIT_SHA,release_activated:false},
  claim:{status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',event_id:event,worker_run_id:workerRunId,shift_id:shiftId,
   original_work_id:original,source_ref:source,...denied,exact_maintenance_target_review_scope:{
    event_id:event,worker_run_id:workerRunId,lease_id:lease,release_sha:env.VERCEL_GIT_COMMIT_SHA,
    original_work_id:original,exact_target_review_artifact:exactArtifact}}};
 const reviewReceipt='sha256:'+'5'.repeat(64),trace=[];
 const invoke=(replacement=exactArtifact,claim=args.claim)=>Universe.runClaimedSignedChatGoal({...args,claim,
  reviewMaintenanceTarget:async x=>{
   trace.push('review');assert.deepEqual(x.expectedArtifact,exactArtifact);
   return {...replacement,...denied,owner_approval_ready:false,install_target_verified:true,target_review_receipt_sha256:reviewReceipt};
  },call:async(_db,method,body)=>{
   trace.push('ack');assert.equal(method,'reality_ack_exact_maintenance_target_review_wake_v1');
   assert.deepEqual(body,{p_event:event,p_run:workerRunId,p_lease:lease,p_sha:env.VERCEL_GIT_COMMIT_SHA,p_review_receipt:reviewReceipt});
   return {status:'EXACT_MAINTENANCE_TARGET_REVIEW_RECEIPT_REOBSERVED',wake_event_id:event,worker_run_id:workerRunId,
    target_review_receipt_sha256:reviewReceipt,durable_maintenance_target_review_reobserved:true,owner_approval_ready:false,...denied};
  }});
 const ok=await invoke();
 assert.equal(ok.durable_maintenance_target_review_reobserved,true);
 assert.equal(ok.installation_authorized,false);
 assert.deepEqual(trace,['review','ack']);
 trace.length=0;
 assert.equal((await invoke({...exactArtifact,artifact_receipt_sha256:'sha256:'+'0'.repeat(64)})).installation_authorized,false);
 assert.deepEqual(trace,['review']);
 trace.length=0;
 const wrong={...args.claim,original_work_id:'work:'+'b'.repeat(32)};
 assert.notEqual((await invoke(exactArtifact,wrong)).durable_maintenance_target_review_reobserved,true);
 assert.deepEqual(trace,[]);
});
