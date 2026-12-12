import test from 'node:test';
import handleWorker from '../api/reality/governed-employee-shift-worker.js';
import {Universe} from '../src/reality-universe-interface-v1.js';
import {mayAcknowledgeCompletedShiftWake} from '../src/reality-shift-worker-durable-completion-v1.js';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const worker=readFileSync(new URL(
 '../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
const boundary=readFileSync(new URL(
 '../src/reality-governed-shift-boundary-v1.js',import.meta.url),'utf8');
const lease=readFileSync(new URL(
 '../supabase/migrations/20261119040000_bounded_preview_shift_worker_wake.sql',
 import.meta.url),'utf8');
const cron=readFileSync(new URL(
 '../supabase/migrations/20261119040500_remove_idle_standing_discovery_wake.sql',
 import.meta.url),'utf8');

const owner='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',shift='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
 event='cccccccc-cccc-4ccc-8ccc-cccccccccccc',nonce='dddddddd-dddd-4ddd-8ddd-dddddddddddd';
const fingerprint='sha256:'+'e'.repeat(64), releaseSha='f'.repeat(40);
test('only an authenticated exact preview wake can reach the durable single-flight claim',async()=>{
 const token='1'.repeat(64),project='a'.repeat(20);
 const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_SHA:releaseSha,
  REALITY_EMPLOYEE_SHIFT_WORKER_TOKEN:token,REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_CANONICAL_EVENT_ONLY_WORKER_ENABLED:'true',REALITY_FINAL_LOOP_PREVIEW_SOURCE_PLAN_WAKE_ONLY:'false',
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'REQUALIFY_EXISTING_CONTINUITY_SOURCE',
  REALITY_CONTINUOUS_RELIABILITY_ENABLED:'true',REALITY_RELIABILITY_BENCHMARK_PROJECT_REF:project,
  REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF:project,REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL:'https://'+project+'.supabase.co',
  REALITY_UNIVERSE_PERSISTENCE_KEY:'isolated-fixture-only-no-network',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
  REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:project,REALITY_RELEASE_CONTROL_DB_PROJECT_REF:project,
  REALITY_FINAL_LOOP_PR_SOURCE_PLANS_DB_ISOLATED:'false',REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF:'b'.repeat(20),
  REALITY_FINAL_LOOP_SHARED_BENCHMARK_STAGING_ENABLED:'true',REALITY_FINAL_LOOP_CHILD_EXECUTION_ENABLED:'false',
  REALITY_FINAL_LOOP_PARENT_DELIVERY_ENABLED:'false',REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID:owner,REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID:shift,
  REALITY_FINAL_LOOP_EVENT_TRIGGER_ENABLED:'true',REALITY_FINAL_LOOP_ENGINE_SHADOW_ENABLED:'true',
  REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED:'true',REALITY_FINAL_LOOP_EVENT_RESUME_SHADOW_ENABLED:'true'};
 const graph={status:'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',owner_id:owner,shift_id:shift,
  plan_fingerprint:fingerprint,completion_bound:true,execution_scope_from_owner_warrant_only:true,
  new_job_created:false,installation_authorized:false,production_changed:false};
 const headers={authorization:'Bearer '+token,'x-reality-governed-owner-id':owner,'x-reality-governed-shift-id':shift,
  'x-reality-governed-plan-fingerprint':fingerprint,'x-reality-governed-event-id':event,
  'x-reality-governed-wake-nonce':nonce,'x-reality-governed-wake-kind':'DIAGNOSTIC',
  'x-reality-governed-release-sha':releaseSha};
 const previous=Object.fromEntries(Object.keys(env).map(k=>[k,process.env[k]])),oldFetch=globalThis.fetch,calls=[];
 const run=async h=>{const res={statusCode:0,setHeader(){return this;},status(x){this.statusCode=x;return this;},json(x){this.payload=x;return this;}};
  await handleWorker({method:'POST',headers:h,body:{},query:{}},res);return res;};
 try{
  Object.assign(process.env,env);
  globalThis.fetch=async url=>{
   const rpc=new URL(url).pathname.split('/').at(-1);calls.push(rpc);
   if(rpc==='reality_read_current_shift_execution_graph_v1')return {ok:true,json:async()=>graph};
   if(rpc==='reality_claim_governed_shift_worker_run_v1')return {ok:true,json:async()=>({
    status:'WAKE_COALESCED_ACTIVE_OR_COOLDOWN',original_job_completed:false,installation_authorized:false})};
   throw Error('UNEXPECTED_RPC');
  };
  assert.equal((await run({...headers,authorization:'Bearer '+'2'.repeat(64)})).statusCode,403);
  assert.equal((await run({authorization:headers.authorization})).payload.status,'UNGOVERNED_PERIODIC_WAKE_IGNORED');
  assert.equal((await run({...headers,'x-reality-governed-release-sha':'3'.repeat(40)})).statusCode,503);
  assert.deepEqual(calls,[]);
  const coalesced=await run(headers);
  assert.equal(coalesced.payload.status,'WAKE_COALESCED_ACTIVE_OR_COOLDOWN');
  assert.equal(coalesced.payload.worker_started,false);
  assert.equal(coalesced.payload.work_completed,false);
  assert.deepEqual(calls,['reality_read_current_shift_execution_graph_v1','reality_claim_governed_shift_worker_run_v1']);
 }finally{
  globalThis.fetch=oldFetch;
  for(const [k,v] of Object.entries(previous)){if(v===undefined)delete process.env[k];else process.env[k]=v;}
 }
});
test('only allowlisted, service-role transport can claim and release leases',()=>{
 assert.match(boundary,/claim_governed_shift_worker_run_v1/);
 assert.match(boundary,/release_governed_shift_worker_run_v1/);
 assert.match(lease,/SECURITY INVOKER/);
 assert.match(lease,/REVOKE ALL ON FUNCTION public\.reality_claim_governed_shift_worker_run_v1\(uuid\)/);
 assert.match(lease,/GRANT EXECUTE ON FUNCTION public\.reality_claim_governed_shift_worker_run_v1\(uuid\)/);
 assert.match(lease,/TO service_role;/);
 assert.match(lease,/ENABLE ROW LEVEL SECURITY/);
});
test('worker releases only its own lease and falls back to bounded expiry',()=>{
 assert.match(lease,/ON CONFLICT \(worker_key\) DO UPDATE SET/);
 assert.match(lease,/WHERE current_lease\.lease_expires_at<=v_now/);
 assert.match(lease,/AND current_lease\.next_wake_at<=v_now/);
 assert.match(lease,/claim\.claim_id=p_claim_id/);
 assert.match(lease,/interval '6 minutes'/);
 assert.match(lease,/interval '4 minutes'/);
 assert.match(worker,/'reality_release_governed_shift_worker_run_v1'/);
 // Serverless runtimes can stop after the response is sent. The success
 // path must attest and release BEFORE response publication; the finally path
 // remains a bounded best-effort fallback for early failure.
 const canonical=worker.slice(worker.indexOf("workerStage='EXACT_CLAIMED_REVIEW_CONTINUITY_RETURN_FENCE'"));
 const completed=canonical.indexOf("if(!await attestCompletion(db))");
 const release=canonical.indexOf("if(!await releaseCompletedWake(db))",completed);
 const response=canonical.indexOf('return res.status(200).json({',release);
 assert.ok(completed>=0&&release>completed&&response>release);
 const fallback=worker.indexOf('}finally{');
 const pulse={status:'SHIFT_WORKER_PULSE_DURABLY_RECORDED',shift_id:shift,worker_status:'WAKE_COMPLETED',
  job_started_by_pulse:false,original_job_completed:false,installation_authorized:false,production_changed:false};
 assert.equal(mayAcknowledgeCompletedShiftWake(pulse,shift,true,true),true);
 assert.equal(mayAcknowledgeCompletedShiftWake(pulse,shift,false,true),false);
 assert.equal(mayAcknowledgeCompletedShiftWake(pulse,shift,true,false),false);
 assert.match(worker,/const receipt=await shiftRpc\(db,'reality_release_governed_shift_worker_run_v1',\{p_claim_id:governedWakeClaimId\}\)/);
 assert.ok(worker.lastIndexOf("'reality_release_governed_shift_worker_run_v1'")>fallback,
  'finally must preserve fallback release for failures');
 assert.match(worker,/if\(governedWakeClaimId&&!wakeLeaseReleasedBeforeResponse&&/);
 assert.match(worker,/workerCompletionAttestedBeforeResponse/);
 assert.match(worker,/SIGNED_WORKER_RUN_COMPLETED/);
 assert.match(worker,/original_job_completed===false/);
});
test('preview scheduler patch is fail-closed on exact command drift',()=>{
 assert.match(cron,/jobname='reality-riley-preview-original-execution-wake-v1'/);
 assert.match(cron,/md5\(v_job\.command\)<>/);
 assert.match(cron,/UNEXPECTED_STANDING_GRANT|PREVIEW_WORKER_COMMAND_DRIFT/);
 assert.match(cron,/cron\.alter_job/);
 assert.match(cron,/INDEPENDENT|READBACK_FAILED_ROLLBACK/);
 assert.ok(cron.includes("schedule=>'*/5 * * * *'"));
 assert.match(cron,/owner_capability_employee_schedule_v1/);
 assert.match(cron,/eligible_shift\.permitted/);
});

test('active-shift triage requires a distinct exact evidence-only diagnostic claim',()=>{
 const delivery={owner_id:owner,shift_id:shift,event_id:event,kind:'DIAGNOSTIC',release_sha:releaseSha};
 const workerRunId='eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee';
 const receipt={status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',owner_id:owner,shift_id:shift,event_id:event,
  worker_run_id:workerRunId,diagnostic_only:true,diagnostic_incident_id:nonce,diagnostic_evidence_sha256:fingerprint,
  original_work_id:'work:'+'f'.repeat(32),source_ref:'https://github.com/example/example/pull/1',
  execution_authorized:false,installation_authorized:false,original_job_completed:false,production_changed:false,replay_authorized:false};
 assert.equal(Universe.selectClaimedEvidenceCapability({receipt,delivery,workerRunId}).key,'REQUALIFY_EXISTING_CONTINUITY_SOURCE');
 for(const patch of [{diagnostic_only:false},{event_id:nonce},{worker_run_id:nonce},
  {installation_authorized:true},{execution_authorized:true},{replay_authorized:true},{parent_continuation_stage:'RETURN'}])
  assert.throws(()=>Universe.selectClaimedEvidenceCapability({receipt:{...receipt,...patch},delivery,workerRunId}));
 assert.throws(()=>Universe.selectClaimedEvidenceCapability({receipt,delivery:{...delivery,kind:'RESUME'},workerRunId}));
 assert.match(worker,/claimedEvidenceCapability=selectClaimedEvidenceCapability\(\{/);
 assert.match(worker,/mode\.key==='REQUALIFY_EXISTING_CONTINUITY_SOURCE'/);
 assert.match(worker,/await investigateOneSignedShiftContinuityIncident\(/);
});
