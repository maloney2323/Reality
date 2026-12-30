import {Universe} from '../src/reality-universe-interface-v1.js';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const sql=read('../supabase/migrations/20261122034000_signed_chat_original_full_goal_gap_receipt_v1.sql');
const worker=read('../api/reality/governed-employee-shift-worker.js');
const boundary=read('../src/reality-governed-shift-boundary-v1.js');
test('signed worker writes one source-and-CI-bound goal-gap receipt without new work or authority',()=>{
 for(const term of [
  "current_user<>'service_role'","join public.reality_chat_messages",
  "m.user_id=h.owner_id","m.conversation_id=h.conversation_id",
  "h.development->>'source_sha256'=h.message_sha256",
  "h.development->>'original_work_id' ~ '^work:[a-f0-9]{32}$'",
  "'SYNTAX_AND_SOURCE_IDENTITY_ONLY'","'CI_VERIFIED'",
  "not (h.development->'evidence' ? 'goal_gap_receipt_sha256')",
  "for update of h skip locked","extensions.digest",
  "goal_gap_same_original_work_id","goal_gap_source_sha256",
  "INDEPENDENT_FULL_GOAL_FEATURE_TEST_AND_COMPATIBLE_SAME_ORIGINAL_INSTALL_ADAPTER_REQUIRED",
  "'feature_acceptance_verified',false",
  "'original_job_completed',false",
  "'installation_authorized',false",
  "'production_changed',false"])assert.ok(sql.includes(term),term);
 assert.doesNotMatch(sql,/INSERT INTO|DELETE FROM|ALTER TABLE|GRANT .* TO authenticated|SECURITY DEFINER/i);
 assert.doesNotMatch(sql,/work:[a-f0-9]{32}(?!\$)/);
 assert.match(sql,/revoke all on function public\.reality_record_next_chat_development_goal_gap_v1/);
 assert.match(sql,/to service_role/);
});

test('existing signed worker records only the exact saved Chat goal gap and requires a durable receipt',async()=>{
 const owner='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',shift='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
 const event='cccccccc-cccc-4ccc-8ccc-cccccccccccc',run='dddddddd-dddd-4ddd-8ddd-dddddddddddd',lease='eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee';
 const sha='f'.repeat(40);const calls=[];
 const flags={original_job_completed:false,installation_authorized:false,production_changed:false,execution_authorized:false};
 const opts={env:{VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'RECORD_EXACT_SIGNED_CHAT_GOAL_GAP',VERCEL_GIT_COMMIT_SHA:sha},
  delivery:{kind:'RESUME',owner_id:owner,shift_id:shift,event_id:event,release_sha:sha},leaseId:lease,runId:run,
  claim:{...flags,status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',shift_id:shift,event_id:event,worker_run_id:run},
  release:{status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:run,shift_id:shift,release_sha:sha,release_activated:false},
  call:async(_db,name,args)=>{
   calls.push(name);assert.equal(name,'reality_record_exact_signed_chat_goal_gap_v1');
   assert.deepEqual(args,{p_event:event,p_run:run,p_lease:lease,p_sha:sha});
   return {...flags,status:'CHAT_DEVELOPMENT_GOAL_GAP_SOURCE_BOUND_RECEIPTED',owner_id:owner,wake_event_id:event,
    original_work_id:'work:'+'1'.repeat(32),durable_chat_goal_receipt_reobserved:true,feature_acceptance_verified:false,
    receipt_sha256:'sha256:'+'a'.repeat(64)};
  }};
 const wrong=await Universe.runClaimedSignedChatGoal({...opts,claim:{...opts.claim,event_id:lease}});
 assert.equal(wrong.status,'SIGNED_CHAT_FULL_GOAL_EXACT_WAKE_UNVERIFIED');assert.equal(calls.length,0);
 const r=await Universe.runClaimedSignedChatGoal(opts);
 assert.equal(r.durable_chat_goal_receipt_reobserved,true);
 assert.equal(r.owner_approval_ready,false);assert.equal(r.installation_authorized,false);
 assert.equal(r.original_job_completed,false);
 assert.deepEqual(calls,['reality_record_exact_signed_chat_goal_gap_v1']);
 assert.match(worker,/Universe\.runClaimedSignedChatGoal/);
 assert.match(worker,/EXACT_SIGNED_CHAT_FULL_GOAL_RETURN_UNVERIFIED_NO_REPLAY/);
 assert.doesNotMatch(worker,/reality_record_next_chat_development_goal_gap_v1/);
 assert.match(boundary,/record_exact_signed_chat_goal_gap_v1/);
 assert.doesNotMatch(sql,/reality_owner_approve_general_original_install_v1/);
});
