import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync,existsSync} from 'node:fs';
import {assertShiftReadback,shiftRpc}
 from '../src/reality-governed-shift-boundary-v1.js';

const shift='22222222-3333-4444-8555-666666666666';
const run='55555555-6666-4777-8888-999999999999';
const source=readFileSync(new URL(
 '../src/reality-governed-shift-boundary-v1.js',import.meta.url),'utf8');
const worker=readFileSync(new URL(
 '../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
const sqlPath=new URL(
 '../supabase/migrations/20261119161500_signed_maintenance_ci_preflight_v1.sql',
 import.meta.url);
const hash='sha256:'+'a'.repeat(64);
const shiftItem=(i)=>({
 shift_id:'11111111-2222-4333-8444-'+String(i).padStart(12,'0'),
 status:'ENDED_READ_ONLY',plan_fingerprint:hash,
 steps:Array.from({length:8},(_,j)=>({
  step_index:j+1,state:'QUEUED',proof_sha256:null
 }))
});
const readback=(n)=>({
 status:'OWNER_SCOPED_EMPLOYEE_SHIFT_READBACK',
 work_installation_authorized_by_read:false,
 production_changed:false,verified_human_hours_saved:null,
 shifts:Array.from({length:n},(_,i)=>shiftItem(i+1))
});

test('signed shift reader accepts all 7 real shift records, but rejects unbounded history',()=>{
 assert.equal(assertShiftReadback(readback(7)).shifts.length,7);
 assert.equal(assertShiftReadback(readback(25)).shifts.length,25);
 assert.throws(()=>assertShiftReadback(readback(26)),
  /SHIFT_INDEPENDENT_READBACK_INVALID/);
 assert.throws(()=>assertShiftReadback({
  ...readback(7),production_changed:true
 }),/SHIFT_INDEPENDENT_READBACK_INVALID/);
});

test('existing shared signed transport admits exactly one service-only maintenance CI preflight',async()=>{
 assert.match(source,/read_signed_maintenance_ci_preflight_v1/);
 const db={url:'https://fixture.supabase.co',secretKey:'test-only'};
 const response=await shiftRpc(db,'reality_read_signed_maintenance_ci_preflight_v1',{
  p_shift_id:shift,p_worker_run_id:run
 },{fetchImpl:async(url,opts)=>{
  assert.equal(url,'https://fixture.supabase.co/rest/v1/rpc/reality_read_signed_maintenance_ci_preflight_v1');
  assert.equal(opts.method,'POST');
  assert.match(opts.body,/p_worker_run_id/);
  return {ok:true,json:async()=>({status:'NO_SIGNED_MAINTENANCE_FROZEN_CI_SCOPE'})};
 }});
 assert.equal(response.status,'NO_SIGNED_MAINTENANCE_FROZEN_CI_SCOPE');
 await assert.rejects(shiftRpc(db,'reality_maintenance_autoinstall_v1',{},{
  fetchImpl:async()=>{throw Error('FORBIDDEN')}
 }),/SHIFT_RPC_NOT_ALLOWLISTED/);
});

test('frozen migration requires same signed run and exact active maintenance warrant without authorization escalation',()=>{
 assert.equal(existsSync(sqlPath),true,'CI preflight migration missing');
 const sql=readFileSync(sqlPath,'utf8');
 for(const required of [
  'reality_read_signed_maintenance_ci_preflight_v1',
  "current_user<>'service_role'",
  "run.status='STARTED'",
  "w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'",
  "w.state='ACTIVE'",
  'sh.plan_fingerprint=w.plan_fingerprint',
  "scope->>'maintenance_id'=m.incident_id::text",
  "scope->>'origin_shift_id'=m.origin_shift_id::text",
  "scope->>'source_ref'=m.source_ref",
  "scope->>'independent_review_receipt_sha256'=m.independent_review_receipt_sha256",
  "m.handling_state='FAILURE_BASELINE_REPRODUCED_NEEDS_CI_RED'",
  'm.independent_failure_baseline_receipt_sha256',
  'm.independent_frozen_test_receipt_sha256 IS NULL',
  'm.exact_install_approval_receipt_sha256 IS NULL',
  'm.repaired_capability_receipt_sha256 IS NULL',
  "REVOKE ALL ON FUNCTION public.reality_read_signed_maintenance_ci_preflight_v1(uuid,uuid) FROM PUBLIC",
  "GRANT EXECUTE ON FUNCTION public.reality_read_signed_maintenance_ci_preflight_v1(uuid,uuid) TO service_role"
 ]) assert.ok(sql.includes(required),required);
 assert.doesNotMatch(sql,/\b(insert into|update reality_internal|delete from|cron.schedule|net.http_post)\b/i);
});


test('signed worker delegates CI admission and Universe cannot run an unapproved frozen test',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const {EXACT_PREPARED_CI_ADMISSION_ACTION,projectExactPreparedCaseCiAdmissionHold}=
  await import('../src/reality-signed-maintenance-case-ci-live-verifier-v1.js');
 assert.match(worker,/FINAL_LOOP_SHARED_CONTINUITY_PREPARED_CI_ADMISSION_REQUIRED/);
 assert.match(worker,/await Universe\.runClaimedCaseCiEvidenceReturn\(/);
 const owner='11111111-1111-4111-8111-111111111111',maintenance='33333333-3333-4333-8333-333333333333';
 const scope={owner_id:owner,shift_id:shift,original_work_id:'work:'+'a'.repeat(32),
  source_ref:'https://github.com/maloney2323/Reality/pull/7',
  continuity_root_id:shift,continuity_head_sha256:hash,continuity_revision:3,source_proof_sha256:hash};
 const flags={independent_admission_verified:false,ci_provider_dispatch_authorized:false,
  historical_dispatch_permitted:false,independent_ci_verified:false,execution_authorized:false,
  replay_authorized:false,external_publication_authorized:false,installation_authorized:false,
  original_job_completed:false,production_changed:false};
 const candidate={...scope,...flags,status:'EXACT_PREPARED_FROZEN_CI_ADMISSION_REQUIRED',
  next_qualified_action:EXACT_PREPARED_CI_ADMISSION_ACTION,read_only:true,maintenance_id:maintenance,
  preparation_event_id:maintenance,preparation_worker_run_id:run,source_head_sha:'a'.repeat(40),
  preparation_receipt_sha256:hash,frozen_test_source_sha256:hash,target_source_path:'src/fixture.js',
  target_source_blob_sha:'b'.repeat(40)};
 assert.ok(projectExactPreparedCaseCiAdmissionHold(candidate,scope));
 assert.equal(projectExactPreparedCaseCiAdmissionHold(candidate,{...scope,original_work_id:'work:'+'b'.repeat(32)}),null);
 assert.equal(projectExactPreparedCaseCiAdmissionHold({...candidate,ci_provider_dispatch_authorized:true},scope),null);
 const held=await Universe.verifyClaimedMaintenanceCaseCi({
  trigger:{status:'FINAL_LOOP_GOVERNED_TRIGGER_EXACT_PREPARED_CI_ADMISSION_REQUIRED',
   next_action:EXACT_PREPARED_CI_ADMISSION_ACTION,dispatch_permitted:false,execution_authorized_by_trigger:false},
  fetchImpl:()=>assert.fail('An admission hold must not contact a provider')
 });
 assert.equal(held.status,'EXACT_PREPARED_FROZEN_CI_ADMISSION_REQUIRED');
 assert.equal(held.case_specific_frozen_red_attested,false);
 assert.equal(held.original_job_completed,false);
 assert.equal(held.installation_authorized,false);
});

test('the benchmark delegation overlay cannot turn a test packet into a release switch',()=>{
 const overlay=readFileSync(new URL('../sql/reality-governed-benchmark-activation-delegation-v1.sql',import.meta.url),'utf8');
 assert.match(overlay,/scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY'/);
 assert.match(overlay,/IF p_scope->>'capability_key'='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY' THEN RETURN false;/);
 assert.equal((overlay.match(/AND p_capability_key<>'INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'/g)??[]).length,2);
});
