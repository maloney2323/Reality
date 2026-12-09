import test from 'node:test';
import assert from 'node:assert/strict';
import {Universe} from '../src/reality-universe-interface-v1.js';
import {shiftRpc} from '../src/reality-governed-shift-boundary-v1.js';
const db={url:'https://isolated-fixture.supabase.co',
 secretKey:'not_a_real_key_do_not_use'};
const uuid='11111111-2222-4333-8444-555555555555';
for(const [rpc,args] of [
 ['reality_claim_shift_continuity_independent_review_v1',
  {p_shift_id:uuid,p_worker_run_id:uuid}],
 ['reality_record_shift_continuity_independent_review_v1',
  {p_incident_id:uuid,p_claim_id:uuid,p_worker_run_id:uuid,
   p_source_ref:'https://github.com/maloney2323/Reality/pull/308',
   p_provider_sha256:'sha256:'+'a'.repeat(64),
   p_checked_at:'2026-11-17T22:00:00Z'}]
]){
 test('exact signed reviewer RPC reaches the configured database transport: '+rpc,
 async()=>{
  let called=0;
  const res=await shiftRpc(db,rpc,args,{fetchImpl:async(url,options)=>{
   called++;
   assert.equal(url,db.url+'/rest/v1/rpc/'+rpc);
   assert.equal(options.method,'POST');
   assert.deepEqual(JSON.parse(options.body),args);
   assert.equal(options.redirect,'error');
   return{ok:true,json:async()=>({status:'MOCKED_'+rpc})};
  }});
  assert.equal(called,1);
  assert.equal(res.status,'MOCKED_'+rpc);
 });
}
test('unlisted database RPC remains denied before provider fetch',async()=>{
 let fetched=false;
 await assert.rejects(shiftRpc(db,'reality_fake_untrusted_write_v1',{},
  {fetchImpl:async()=>{fetched=true;return{ok:true,json:async()=>({})}}}),
  /SHIFT_RPC_NOT_ALLOWLISTED/);
 assert.equal(fetched,false);
});
test('Universe preserves an uncertain exact signed review claim without retry or provider work',async()=>{
 const project='isolated-fixture';
 const event='22222222-3333-4444-8555-666666666666';
 const run='33333333-4444-4555-8666-777777777777';
 let calls=0,sourceReads=0;
 const result=await Universe.runClaimedContinuityIndependentReview({
  db:{...db,project,strictSecrets:true},env:{VERCEL_ENV:'preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project},
  shiftId:uuid,workerRunId:run,reviewEventId:event,
  fetchImpl:async(url,options)=>{
   calls++;
   assert.equal(url,db.url+'/rest/v1/rpc/reality_claim_shift_continuity_independent_review_v1');
   assert.deepEqual(JSON.parse(options.body),{p_shift_id:uuid,p_worker_run_id:run,p_event_id:event});
   throw Error('private provider detail');
  },
  readSource:async()=>{sourceReads++;throw Error('provider read must not occur');}
 });
 assert.equal(calls,1);
 assert.equal(sourceReads,0);
 assert.equal(result.status,'SIGNED_INDEPENDENT_REVIEW_CLAIM_UNVERIFIED_NO_REPLAY');
 assert.equal(result.review_event_id,event);
 assert.equal(result.review_worker_run_id,run);
 assert.equal(result.claim_outcome,'UNCONFIRMED');
 assert.equal(result.failure_code,'SIGNED_REVIEW_DATABASE_RPC_UNAVAILABLE');
 assert.equal(result.transport_unreachable,true);
 assert.equal(result.next_action,'RECONCILE_EXISTING_INDEPENDENT_REVIEW_CLAIM_WITHOUT_REPLAY');
 for(const key of ['independent_review_receipt_recorded','original_job_completed','execution_authorized',
  'installation_authorized','replay_authorized','new_attempt_authorized','production_changed'])
  assert.equal(result[key],false,key);
 assert.doesNotMatch(JSON.stringify(result),/private provider detail/);
});
test('an unconnected exact review transport is distinguished from uncertain delivery',async()=>{
 const project='isolated-fixture';
 const result=await Universe.runClaimedContinuityIndependentReview({
  db:{...db,project,strictSecrets:true},env:{VERCEL_ENV:'preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project},
  shiftId:uuid,workerRunId:uuid,reviewEventId:uuid,
  call:async()=>{throw Error('SHIFT_RPC_NOT_ALLOWLISTED');},
  readSource:async()=>{throw Error('provider read must not occur');}
 });
 assert.equal(result.claim_outcome,'NOT_SENT');
 assert.equal(result.failure_code,'REVIEW_RPC_TRANSPORT_NOT_CONNECTED');
 assert.equal(result.transport_unreachable,false);
 assert.equal(result.next_action,'RESTORE_EXISTING_REVIEW_RPC_TRANSPORT');
 assert.equal(result.replay_authorized,false);
});
