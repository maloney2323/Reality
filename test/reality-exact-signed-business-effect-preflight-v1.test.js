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
 assert.match(block,/await readExactSignedBusinessEffectPreflight/);
 assert.match(block,/throw Error\(handoff.status\)/);
 assert.match(block,/await attestCompletion\(db\).*await releaseCompletedWake\(db\)/);
 assert.doesNotMatch(block,/reality_claim_approved_business_original_effect_v1|reality_read_next_signed_business_effect_handoff_v1/);
});
