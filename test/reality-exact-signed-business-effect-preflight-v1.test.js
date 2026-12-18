import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {EXACT_BUSINESS_EFFECT_PREFLIGHT,readExactSignedBusinessEffectPreflight}
 from '../src/reality-exact-signed-business-effect-preflight-v1.js';
import {verifyCanonicalGovernedWakeDelivery} from '../src/reality-governed-auto-trigger-v1.0.js';

const id=n=>`01234567-0123-4000-8000-${String(n).padStart(12,'0')}`;
const sha='sha256:'+'a'.repeat(64), commit='b'.repeat(40);
const delivery={kind:'RESUME',owner_id:id(1),shift_id:id(2),event_id:id(3),nonce:id(4),
 plan_fingerprint:sha,release_sha:commit};
const workerRunId=id(5),workerLeaseId=id(6);
const claim={status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',shift_id:delivery.shift_id,
 event_id:delivery.event_id,worker_run_id:workerRunId,original_job_completed:false,
 execution_authorized:false,production_changed:false};
const reply={status:'EXACT_APPROVED_BUSINESS_EFFECT_REGISTERED_HANDLER_REQUIRED',
 owner_id:delivery.owner_id,shift_id:delivery.shift_id,event_id:delivery.event_id,worker_run_id:workerRunId,
 release_sha:commit,packet_id:id(7),original_work_id:'work:'+'a'.repeat(32),approval_receipt_sha256:sha,
 owner_exact_one_use_approval_verified:true,read_only:true,handler_installed_and_verified_by_read:false,
 execution_authorized_by_read:false,effect_reserved:false,original_job_completed:false,production_changed:false};

test('the signed worker issues only an exact read and returns a hold, never a claim to execute the effect',async()=>{
 const invoke=async(_,rpc,payload)=>{
   assert.equal(rpc,'reality_read_exact_signed_business_effect_preflight_v1');
   assert.deepEqual(payload,{p_owner_id:delivery.owner_id,p_shift_id:delivery.shift_id,p_event_id:delivery.event_id,
    p_nonce:delivery.nonce,p_release_sha:commit,p_plan_fingerprint:sha,p_worker_run_id:workerRunId,p_lease_id:workerLeaseId});
   return reply;
 };
 const x=await readExactSignedBusinessEffectPreflight({delivery,claim,workerRunId,workerLeaseId,call:invoke});
 assert.equal(x.status,reply.status);
 assert.equal(x.packet_id,id(7));
 assert.equal(x.effect_reserved,false);
 assert.equal(x.execution_authorized,false);
 assert.equal(x.original_job_completed,false);
});
test('unclaimed, unrelated, or no-longer-active deliveries never select another packet',async()=>{
 for(const unbound of [{...claim,event_id:id(8)},{...claim,worker_run_id:id(8)},
  {...claim,status:'CANONICAL_GOVERNED_WAKE_MISSING_STALE_OR_CONSUMED'},{...claim,ledger_return_only:true}]){
  const x=await readExactSignedBusinessEffectPreflight({delivery,claim:unbound,workerRunId,workerLeaseId,call:assert.fail});
  assert.equal(x.status,'EXACT_BUSINESS_EFFECT_HANDOFF_UNVERIFIED');
 }
 for(const r of [null,{...reply,event_id:id(8)},{...reply,effect_reserved:true},{...reply,owner_id:id(8)}]){
  const x=await readExactSignedBusinessEffectPreflight({delivery,claim,workerRunId,workerLeaseId,call:async()=>r});
  assert.equal(x.status,'EXACT_BUSINESS_EFFECT_HANDOFF_UNVERIFIED');
  assert.equal(Object.hasOwn(x,'packet_id'),false);
 }
});
test('only an exact RESUME enters this lane, and its worker dispatch has no generic fallback',()=>{
 const env={REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID:delivery.owner_id,REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID:delivery.shift_id,
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:EXACT_BUSINESS_EFFECT_PREFLIGHT,VERCEL_GIT_COMMIT_SHA:commit};
 assert.equal(verifyCanonicalGovernedWakeDelivery(delivery,env),true);
 assert.equal(verifyCanonicalGovernedWakeDelivery({...delivery,kind:'START',event_id:delivery.shift_id},env),false);
 const w=readFileSync(new URL('../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 const block=w.split('if(process.env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY===EXACT_BUSINESS_EFFECT_PREFLIGHT){')[1]
  .split('// One evidence-selected capability')[0];
 assert.match(w,/p_kind:governedWakeScope\.kind==='RESUME'&&!\[EXACT_BUSINESS_EFFECT_PREFLIGHT,EXACT_SCHEDULED_EVIDENCE\]\s*\.includes\(process\.env\.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY\)\s*\?'RESUME_WITH_LEDGER_RETURN':governedWakeScope\.kind/);
 assert.match(block,/await readExactSignedBusinessEffectPreflight/);
 assert.match(block,/throw Error\(handoff.status\)/);
 assert.match(block,/await attestCompletion\(db\).*await releaseCompletedWake\(db\)/);
 assert.doesNotMatch(block,/reality_claim_approved_business_original_effect_v1|reality_read_next_signed_business_effect_handoff_v1/);
});

test('authenticated worker consumes a signed RESUME without changing its kind and closes out a read-only HOLD',async t=>{
 const {default:worker}=await import('../api/reality/governed-employee-shift-worker.js');
 const project='hvkfreoagbrphwghjajw',dbUrl='https://'+project+'.supabase.co',token='a'.repeat(64);
 const env={
  VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_SHA:commit,REALITY_EMPLOYEE_SHIFT_WORKER_TOKEN:token,
  REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_CANONICAL_EVENT_ONLY_WORKER_ENABLED:'true',REALITY_FINAL_LOOP_SHARED_BENCHMARK_STAGING_ENABLED:'true',
  REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID:delivery.owner_id,REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID:delivery.shift_id,
  REALITY_RELEASE_CONTROL_DB_PROJECT_REF:project,REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:project,
  REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,REALITY_CONTINUOUS_RELIABILITY_ENABLED:'true',
  REALITY_RELIABILITY_BENCHMARK_PROJECT_REF:project,REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF:project,
  REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL:dbUrl,REALITY_UNIVERSE_PERSISTENCE_KEY:'fixture-only-do-not-send',
  REALITY_FINAL_LOOP_EVENT_TRIGGER_ENABLED:'true',REALITY_FINAL_LOOP_ENGINE_SHADOW_ENABLED:'true',
  REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED:'true',REALITY_FINAL_LOOP_EVENT_RESUME_SHADOW_ENABLED:'true',
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:EXACT_BUSINESS_EFFECT_PREFLIGHT,
  REALITY_FINAL_LOOP_CHILD_EXECUTION_ENABLED:'false',REALITY_FINAL_LOOP_PARENT_DELIVERY_ENABLED:'false',
  REALITY_FINAL_LOOP_PR_SOURCE_PLANS_DB_ISOLATED:'false',REALITY_FINAL_LOOP_PREVIEW_SOURCE_PLAN_WAKE_ONLY:'false',
  REALITY_PPF_DEADLINE_OBSERVATIONS_ENABLED:'false'
 };
 const before={...process.env};
 Object.assign(process.env,env);
 t.after(()=>{for(const k of Object.keys(env)){if(Object.hasOwn(before,k))process.env[k]=before[k];else delete process.env[k];}});
 const base={original_job_completed:false,installation_authorized:false,production_changed:false};
 const calls=[];
 let leaseId,runId;
 const network=t.mock.method(globalThis,'fetch',async(url,options)=>{
  assert.ok(url.startsWith(dbUrl+'/rest/v1/rpc/'));
  const rpc=url.split('/').at(-1),p=JSON.parse(options.body);
  calls.push(rpc);
  let answer;
  switch(rpc){
   case 'reality_read_current_shift_execution_graph_v1':
    answer={...base,status:'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',owner_id:delivery.owner_id,shift_id:delivery.shift_id,
     plan_fingerprint:sha,completion_bound:true,execution_scope_from_owner_warrant_only:true,new_job_created:false};break;
   case 'reality_claim_governed_shift_worker_run_v1':
    leaseId=p.p_claim_id;answer={...base,status:'WAKE_CLAIMED',claim_id:leaseId};break;
   case 'reality_record_signed_worker_actual_run_v1':
    if(p.p_status==='STARTED'){
     runId=p.p_run_id;answer={...base,status:'SIGNED_WORKER_RUN_STARTED',run_id:runId,actual_worker_process_seen:true,repair_executed:false};
    }else{
     assert.equal(p.p_status,'COMPLETED');assert.equal(p.p_run_id,runId);assert.equal(p.p_stage,'EXACT_SIGNED_BUSINESS_EFFECT_PREFLIGHT');
     answer={...base,status:'SIGNED_WORKER_RUN_COMPLETED',run_id:runId};
    }break;
   case 'reality_claim_canonical_governed_wake_v1':
    assert.deepEqual(p,{p_owner_id:delivery.owner_id,p_shift_id:delivery.shift_id,p_plan_fingerprint:sha,
     p_event_id:delivery.event_id,p_nonce:delivery.nonce,p_kind:'RESUME',p_release_sha:commit,p_worker_run_id:runId,p_lease_id:leaseId});
    answer={...claim,worker_run_id:runId};break;
   case 'reality_record_current_shift_worker_pulse_v1':
    assert.equal(p.p_status,'WAKE_RECEIVED');
    answer={...base,status:'SHIFT_WORKER_PULSE_DURABLY_RECORDED',shift_id:delivery.shift_id};break;
   case 'reality_read_exact_signed_business_effect_preflight_v1':
    assert.deepEqual(p,{p_owner_id:delivery.owner_id,p_shift_id:delivery.shift_id,p_plan_fingerprint:sha,
     p_event_id:delivery.event_id,p_nonce:delivery.nonce,p_release_sha:commit,p_worker_run_id:runId,p_lease_id:leaseId});
    answer={...reply,worker_run_id:runId};break;
   case 'reality_record_employee_shift_worker_pulse_v1':
    assert.equal(p.p_status,'WAKE_COMPLETED');assert.equal(p.p_safe_result,reply.status);
    answer={...base,status:'SHIFT_WORKER_PULSE_DURABLY_RECORDED',shift_id:delivery.shift_id,worker_status:'WAKE_COMPLETED',job_started_by_pulse:false};break;
   case 'reality_release_governed_shift_worker_run_v1':
    assert.equal(p.p_claim_id,leaseId);answer={...base,status:'WAKE_RELEASED'};break;
   default:assert.fail('unexpected worker RPC '+rpc);
  }
  return Response.json(answer);
 });
 const res={code:0,body:null,setHeader(){return this},status(code){this.code=code;return this},json(body){this.body=body;return this}};
 await worker({method:'POST',headers:{authorization:'Bearer '+token,
  'x-reality-governed-owner-id':delivery.owner_id,'x-reality-governed-shift-id':delivery.shift_id,
  'x-reality-governed-plan-fingerprint':sha,'x-reality-governed-event-id':delivery.event_id,'x-reality-governed-wake-nonce':delivery.nonce,
  'x-reality-governed-wake-kind':delivery.kind,'x-reality-governed-release-sha':commit},body:{},query:{}},res);
 assert.equal(res.code,202,JSON.stringify(res.body));
 assert.equal(res.body.status,reply.status);
 assert.equal(res.body.packet_id,id(7));
 assert.equal(res.body.original_job_completed,false);
 assert.equal(res.body.execution_authorized,false);
 assert.deepEqual(calls.slice(-4),['reality_read_exact_signed_business_effect_preflight_v1','reality_record_employee_shift_worker_pulse_v1',
  'reality_record_signed_worker_actual_run_v1','reality_release_governed_shift_worker_run_v1']);
 assert.equal(network.mock.callCount(),calls.length);
});
