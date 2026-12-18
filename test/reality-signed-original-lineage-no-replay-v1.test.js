import assert from 'node:assert/strict';
import test from 'node:test';
import {stageVerifiedSignedOriginalLineagePacket} from '../src/reality-signed-original-lineage-packet-v1.js';
const owner='40000000-0000-4000-8000-000000000001';
const shift='40000000-0000-4000-8000-000000000002';
const work='work:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const hash='sha256:'+'a'.repeat(64);
const p='https://github.com/maloney2323/Reality/pull/77315';
const gate={
 status:'EXISTING_ORIGINAL_AUTHORIZED_INTERNAL_MAINTENANCE',
 next_action:'VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI',
 canonical_owner_business_original_missing:true,
 case_specific_maintenance_ci_red_attested:false,
 original_job_completed:false,installation_authorized:false,
 production_changed:false,read_only:true,
 shift_id:shift,owner_id:owner,original_work_id:work,
 source_ref:p,signed_external_review_receipt_sha256:hash,
 scoped_maintenance_case_ci_receipts:[]
};
const stage={
 status:'SIGNED_ORIGINAL_LINEAGE_EVIDENCE_PACKET_DURABLE',
 owner_id:owner,shift_id:shift,original_work_id:work,
 source_ref:p,source_claim_id:'418ee1f1-7d78-42d2-88e7-c3a2efc1cd0b',
 maintenance_id:'b7181e5b-a01c-4cb2-b191-10dea9dbe04f',
 packet_id:'a9c70bb0-dc74-4ef6-aec2-d3ab053eeaf8',evidence_sha256:hash,
 source_bound:true,customer_original_verified:false,
 original_claim_admitted:false,independent_final_receipt_verified:false,
 independent_review_required:true,read_only_for_execution:true,
 next_action:'VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI',
 original_job_completed:false,installation_authorized:false,
 production_changed:false,new_shift_started:false
};
const read={
 ...stage,status:'SIGNED_ORIGINAL_LINEAGE_EVIDENCE_INDEPENDENTLY_READ',
 packet_verified:true,canonical_customer_original_present:false,
 continuity_observation_verified:true,
 continuity_event_id:'e70bba18-9570-5a15-b58f-a3c52b2cb492',
 continuity_root_id:'36f0ad48-f391-549f-8622-66cd493977e7',
 continuity_worldline_id:'694f30e8-2bdb-5221-b2b2-539ea59472d4',
 continuity_fact:'CURRENT_ORIGINAL_REMAINS_UNFINISHED'
};
const db={strictSecrets:true,project:'test',
 url:'https://test.supabase.co',secretKey:'not-a-real-key'};
const env={VERCEL_ENV:'preview',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'test'};
const runner='e6cb61d9-a919-423c-8dd1-30b788af4b46';
const empty={status:'NO_SIGNED_ORIGINAL_LINEAGE_PACKET',owner_id:owner,
 packet_verified:false,original_job_completed:false,installation_authorized:false,
 production_changed:false};

const release='b'.repeat(40);
const signed={event_id:'40000000-0000-4000-8000-000000000003',lease_id:'40000000-0000-4000-8000-000000000004',release_sha:release};
const signedEnv={...env,REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',VERCEL_GIT_COMMIT_SHA:release};
const signedGate={...gate,...signed,worker_run_id:runner,continuity_root_id:read.continuity_root_id,
 existing_maintenance_id:stage.maintenance_id,execution_authorized:false};
const readRpc='reality_read_exact_signed_original_lineage_packet_v1';
const writeRpc='reality_stage_exact_signed_original_lineage_packet_v1';
const timeout=rpc=>Error('SHIFT_DATABASE_RPC_'+rpc+'_TIMEOUT');

function simulate({after=read,writeError=timeout(writeRpc),readErrors=0}={}){
 const calls=[];let committed=false;
 const run=()=>stageVerifiedSignedOriginalLineagePacket({db,env:signedEnv,gate:signedGate,shiftId:shift,
  workerRunId:runner,expectedContinuityRootId:read.continuity_root_id,expectedSignedWake:signed,fetchImpl:async()=>{},
  call:async(_db,method,args)=>{
   calls.push(method);
   assert.deepEqual(args,{p_event:signed.event_id,p_run:runner,p_lease:signed.lease_id,p_sha:release});
   if(method===writeRpc){
    assert.equal(committed,false,'no second lineage write');committed=true;
    if(writeError)throw writeError;
    return stage;
   }
   assert.equal(method,readRpc);
   if(!committed)return empty;
   if(readErrors-->0)throw timeout(readRpc);
   return after;
  }});
 return {calls,run};
}
test('lost lineage write response recovers the same durable signed proof and never grants execution',async()=>{
 const {calls,run}=simulate();
 const out=await run();
 assert.equal(out.status,'SIGNED_ORIGINAL_LINEAGE_EXISTING_EVIDENCE_INDEPENDENTLY_READ');
 assert.equal(out.write_response_recovered,true);
 assert.equal(out.source_reconciled,true);
 assert.equal(out.original_work_id,work);
 assert.equal(out.original_claim_admitted,false);
 assert.equal(out.original_job_completed,false);
 assert.equal(out.installation_authorized,false);
 assert.deepEqual(calls,[readRpc,writeRpc,readRpc]);
 const later=await run();
 assert.equal(later.packet_id,out.packet_id);
 assert.deepEqual(calls,[readRpc,writeRpc,readRpc,readRpc]);
});
test('no staged proof, unrelated receipts, and read errors do not continue or replay the original',async()=>{
 for(const options of [{after:empty},{after:null},{after:{...read,source_ref:p+'9'}},
  {after:{...read,maintenance_id:signed.lease_id}},{after:{...read,owner_id:shift}},
  {after:{...read,continuity_root_id:signed.event_id}},{after:{...read,shift_id:owner}},
  {after:{...read,original_work_id:'work:'+'9'.repeat(32)}},{after:{...read,original_claim_admitted:true}},{readErrors:2}]){
  const {calls,run}=simulate(options);
  const out=await run();
  assert.equal(out.source_reconciled,false);
  assert.equal(out.original_job_completed,false);
  assert.deepEqual(calls,[readRpc,writeRpc,readRpc]);
 }
});
test('a nontransport denial never asks the reader to overturn the denial',async()=>{
 const {calls,run}=simulate({writeError:Error('ORIGINAL_LINEAGE_AUTHORITY_REVOKED')});
 assert.equal((await run()).source_reconciled,false);
 assert.deepEqual(calls,[readRpc,writeRpc]);
});
test('a transient read timeout following an acknowledged stage retries the read only once',async()=>{
 for(const errors of [1,2]){
  const {calls,run}=simulate({writeError:null,readErrors:errors});
  assert.equal((await run()).source_reconciled,errors===1);
  assert.deepEqual(calls,[readRpc,writeRpc,readRpc,readRpc]);
 }
});
