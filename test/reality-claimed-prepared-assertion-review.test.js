import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const source=readFileSync(new URL('../src/reality-universe-interface-v1.js',import.meta.url),'utf8');
const start=source.indexOf('async function publishClaimedPreparedAssertionReview(');
const end=source.indexOf('async function runClaimedOriginalDeliveryWake(',start);
assert.ok(start>=0&&end>start);
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const hash='sha256:'+'b'.repeat(64);
const invoke=new Function('UUID','freeze',source.slice(start,end)+';return publishClaimedPreparedAssertionReview;')(
 /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/,Object.freeze);
test('signed reviewer sends only its exact assertion to the Ledger and verifies independent receipt readback',async()=>{
 const q={approval_request_id:id(1),event_id:id(2),worker_run_id:id(3),lease_id:id(4),owner_id:id(5),
  shift_id:id(6),original_work_id:'work:'+'c'.repeat(32),source_ref:'issue:isolated-example',
  maintenance_id:id(9),preparation_receipt_sha256:hash,frozen_test_source_sha256:hash,
  reviewed_assertion_sha256:hash,continuity_root_id:id(7),continuity_head_sha256:hash,continuity_revision:2,
  contract:{schema:'reality-reviewed-frozen-assertion-v1',assertion_name:'isolated fixture',
   expected_failure_message:'ISOLATED_FIXTURE_NOT_READY',expected_value:'ready'}};
 const flags={execution_authorized:false,installation_authorized:false,original_job_completed:false,production_changed:false};
 const releaseSha='a'.repeat(40);
 const receipt={...q,...flags,status:'EXACT_PREPARED_CI_REVIEWED_ASSERTION_VERIFIED_READ_ONLY',
  review_event_id:q.event_id,independent_reviewer_worker_run_id:q.worker_run_id,reviewer_lease_id:q.lease_id,read_only:true};
 const calls=[];
 const args={db:{},claim:{...q,...flags,status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',
  exact_prepared_assertion_review_scope:q},delivery:{...q,kind:'RESUME',release_sha:releaseSha},
  release:{...q,status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',release_sha:releaseSha,release_activated:false},
  runId:q.worker_run_id,leaseId:q.lease_id,call:async(_db,name,body)=>{
   calls.push(name);assert.deepEqual(body,{p_request_id:q.approval_request_id,p_review_event_id:q.event_id,
    p_worker_run_id:q.worker_run_id,p_lease_id:q.lease_id,p_contract:q.contract});return receipt;
  }};
 assert.equal(await invoke({...args,leaseId:id(8)}),null);
 assert.equal(await invoke({...args,release:{...args.release,release_sha:'b'.repeat(40)}}),null);
 assert.deepEqual(calls,[]);
 const result=await invoke(args);
 assert.deepEqual(calls,['reality_publish_exact_prepared_ci_assertion_review_v1']);
 assert.equal(result.execution_authorized,false);
 assert.equal(result.contract,undefined);
 assert.equal(await invoke({...args,call:async()=>({...receipt,original_work_id:'work:'+'d'.repeat(32)})}),null);
 assert.equal(await invoke({...args,call:async()=>{throw Error('uncertain')} }),null);
});
