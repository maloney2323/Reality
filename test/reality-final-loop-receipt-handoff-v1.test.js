import test from 'node:test';
import assert from 'node:assert/strict';
import {classifyPreShiftPlannerSources,bindCurrentPlannerReceipts} from '../src/reality-pre-shift-planner-input-v1.js';
import {selectCorrectiveCiCapability} from '../src/reality-evidence-driven-capability-router-v1.js';
import {continueRileyCorrectiveModelIntoIndependentCI as dispatch} from '../src/reality-riley-auto-corrective-ci-bridge-v1.js';
const ownerId='10000000-0000-4000-8000-000000000001',hash=c=>'sha256:'+c.repeat(64);
const row={source_ref:'https://github.com/maloney2323/Reality/issues/188',
 qualification_receipt_sha256:hash('a'),execution_authorized:false};
const projection={status:'OWNER_PRE_SHIFT_QUALIFIED_ACTS_READ_ONLY',owner_id:ownerId,
 read_only:true,execution_authorized:false,installation_authorized:false,items:[row]};
const fingerprint=hash('f');
const bind=(snapshot,items=[row],tasks=[row])=>bindCurrentPlannerReceipts({ownerId,
 acts:classifyPreShiftPlannerSources({...projection,items},ownerId),
 combined:{tasks,task_count:tasks.length,plan_fingerprint:fingerprint,execution_started:false,installation_authorized:false},
 fingerprint,readCurrent:async()=>snapshot});
test('unchanged selected ACTs produce a deterministic read-only review basis',async()=>{
 const a=await bind(projection);
 assert.deepEqual(a,await bind(projection));
 assert.equal(a.qualification_receipts[0].receipt_sha256,hash('a'));
 const replacement={...row,qualification_receipt_sha256:hash('b')};
 assert.notEqual(a.qualification_basis_sha256,(await bind({...projection,items:[replacement]},[replacement])).qualification_basis_sha256);
});
test('late removal, requalification, cross-owner, duplicate or unselected work blocks the draft',async()=>{
 for(const patch of [{items:[]},{items:[{...row,qualification_receipt_sha256:hash('b')}]},
   {owner_id:'elsewhere'},{items:[row,row]},{execution_authorized:true}]){
  assert.equal(await bind({...projection,...patch}),null);
 }
 assert.equal(await bind(projection,[row],[row,row]),null);
 assert.equal(await bind(projection,[],[row]),null);
});
const shift_id='22222222-2222-4222-8222-222222222222';
const candidate={status:'SAME_ORIGINAL_RECOVERY_CANDIDATE_READY_FOR_CI',owner_id:ownerId,shift_id,
 original_work_id:'work:'+'a'.repeat(32),attempt_id:'33333333-3333-4333-8333-333333333333',
 attempt_number:2,source_commit_sha:'b'.repeat(40),proposed_sha256:hash('c'),model_response_id:'resp_fixture123',
 original_job_completed:false,installation_authorized:false,production_changed:false};
const selected=selectCorrectiveCiCapability({candidate,wake:{status:'SHIFT_WORKER_PULSE_DURABLY_RECORDED',
 shift_id,installation_authorized:false,production_changed:false},registeredActionKeys:['RUN_INDEPENDENT_CORRECTIVE_CI']});
const proof={...candidate,status:'CORRECTIVE_CI_PASSED_EXACT_INSTALL_REVIEW_REQUIRED',
 candidate_commit_sha:'d'.repeat(40),independent_ci_verified:true,
 independent_run_url:'https://github.com/maloney2323/Reality/actions/runs/123456'};
const request=(patch={},ok=true)=>dispatch({...selected,
 db:{url:'https://preview.supabase.co',secretKey:'x'.repeat(30),strictSecrets:true,project:'preview'},
 env:{VERCEL_ENV:'preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'preview',
 VERCEL_GIT_COMMIT_REF:'reality/isolated-review',VERCEL_GIT_COMMIT_SHA:'b'.repeat(40)},
 fetchImpl:async()=>({ok,json:async()=>({...proof,...patch})})});
test('exact recovery CI carries candidate identity but grants no install or settlement',async()=>{
 const result=await request();
 assert.equal(result.status,proof.status);
 assert.equal(result.installation_authorized,false);
 assert.equal(result.original_job_completed,false);
});
test('a status string, failed transport, different attempt or missing commit cannot substitute for CI',async()=>{
 for(const patch of [{independent_ci_verified:false},{candidate_commit_sha:null},{attempt_number:3},
  {independent_run_url:null},{proposed_sha256:hash('d')}]){
   assert.notEqual((await request(patch)).status,proof.status);
 }
 assert.notEqual((await request({},false)).status,proof.status);
});
