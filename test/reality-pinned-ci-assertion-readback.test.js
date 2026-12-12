import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {spawnSync} from 'node:child_process';
import {mkdtempSync,rmSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {EXACT_PREPARED_CI_ADMISSION_ACTION,readPreparedPrivateCiCommandOutcome}
 from '../src/reality-signed-maintenance-case-ci-live-verifier-v1.js';

const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const sha=s=>'sha256:'+createHash('sha256').update(s).digest('hex');
const sourceSha='d'.repeat(40);
const contract={schema:'reality-reviewed-frozen-assertion-v1',assertion_name:'isolated progress invariant',
 expected_failure_message:'ISOLATED_FIXTURE_NOT_READY',expected_value:'ready'};
const fixture="import test from 'node:test';\nimport assert from 'node:assert/strict';\n"+
 "test('isolated progress invariant',()=>assert.equal('not ready','ready','ISOLATED_FIXTURE_NOT_READY'));\n";

function args(tap,{patch={},rows,omitReview=false,providerExit=1}={}){
 const db={project:'fixture-only',strictSecrets:true},requestId=id(5);
 const prep={maintenance_id:id(6),preparation_receipt_sha256:sha('preparation'),
  frozen_test_source_sha256:sha(fixture),source_head_sha:sourceSha};
 const direction={owner_id:id(1),shift_id:id(2),original_work_id:'work:'+'d'.repeat(32),
  source_ref:'issue:isolated-demo',continuity_root_id:id(3),continuity_head_sha256:sha('head'),
  continuity_revision:3,next_qualified_action:EXACT_PREPARED_CI_ADMISSION_ACTION,prepared_frozen_ci_admission:prep};
 const env={VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_RELEASE_CONTROL_DB_PROJECT_REF:db.project,REALITY_EXACT_PREPARED_CI_SANDBOX_PROJECT_ID:'prj_isolatedFixture',
  REALITY_VERIFIED_VERCEL_TEAM_ID:'team_isolatedFixture',
  REALITY_EXACT_PREPARED_CI_SANDBOX_READ_TOKEN:'fixture separate read token',
  REALITY_EXACT_PREPARED_CI_SANDBOX_STAGE_TOKEN:'fixture separate stage token',
  REALITY_EXACT_PREPARED_CI_SANDBOX_DISPATCH_TOKEN:'fixture separate dispatch token'};
 const pin={...direction,...prep,status:'EXACT_PREPARED_CI_PROVIDER_RUN_PINNED_AWAITING_INDEPENDENT_VERIFICATION',
  approval_request_id:requestId,dispatch_claim_id:id(7),dispatch_worker_run_id:id(8),
  runner_session_id:'sbx_isolatedFixture',provider_command_id:'cmd_isolatedFixture',runner_proof_sha256:sha('runner'),
  independent_ci_verified:false,execution_authorized:false,installation_authorized:false,
  replay_authorized:false,original_job_completed:false,production_changed:false};
 const review={...direction,...prep,approval_request_id:requestId,
  status:'EXACT_PREPARED_CI_REVIEWED_ASSERTION_VERIFIED_READ_ONLY',independently_reviewed_assertion_verified:true,
  independent_reviewer_worker_run_id:id(9),independent_review_receipt_sha256:sha('source review'),
  read_only:true,execution_authorized:false,installation_authorized:false,contract};
 review.reviewed_assertion_sha256=sha(JSON.stringify([contract.schema,review.original_work_id,review.shift_id,
  review.preparation_receipt_sha256,review.frozen_test_source_sha256,review.independent_review_receipt_sha256,
  contract.assertion_name,contract.expected_failure_message,contract.expected_value]));
 const name='reality-prepared-ci-'+prep.preparation_receipt_sha256.slice(7,47);
 let logReads=0;
 const input={db,env,direction,requestId,
  readPin:async(_db,rpc,payload)=>{
   assert.equal(rpc,'reality_read_exact_prepared_ci_provider_run_v1');
   assert.equal(payload.p_original_work_id,direction.original_work_id);
   return omitReview?pin:{...pin,reviewed_frozen_assertion:{...review,...patch}};
  },
  verifyRunner:async({openSandbox})=>{await openSandbox({});return {prepared_ci_sandbox_name:name,
   prepared_ci_sandbox_session_id:pin.runner_session_id,prepared_ci_runner_proof_sha256:pin.runner_proof_sha256};},
  openSandbox:async()=>({name,status:'running',networkPolicy:'deny-all',persistent:false,mounts:[],
   currentSession:()=>({sessionId:pin.runner_session_id,networkPolicy:'deny-all',getCommand:async cmdId=>{
    assert.equal(cmdId,pin.provider_command_id);
    return {cmdId,exitCode:providerExit,logs:async function*({signal}){
     assert.equal(signal.aborted,false);logReads++;
     for(const row of rows??[{stream:'stdout',data:tap.slice(0,40)},{stream:'stdout',data:tap.slice(40)}])yield row;
    }};
   }})})};
 return {input,reads:()=>logReads};
}

test('the already pinned reader matches a real failing assertion, without releasing logs or authority',async()=>{
 const cwd=mkdtempSync(join(tmpdir(),'reality-reviewed-assertion-'));
 try{
  writeFileSync(join(cwd,'fixture.mjs'),fixture,{flag:'wx'});
  const command=spawnSync(process.execPath,['--test','--test-reporter=tap','fixture.mjs'],{cwd,env:{},encoding:'utf8',timeout:8000});
  assert.equal(command.status,1);assert.equal(command.stderr,'');
  const {input,reads}=args(command.stdout);
  const out=await readPreparedPrivateCiCommandOutcome(input);
  assert.equal(out.status,'EXACT_PRIVATE_CI_COMMAND_EXIT_INDEPENDENTLY_OBSERVED');
  assert.equal(out.technical_assertion_readback?.asserted_outcome,'REVIEWED_ASSERTION_REPRODUCED');
  assert.equal(out.technical_assertion_readback?.transcript_sha256,sha(command.stdout));
  assert.equal(out.continuity_return_verified,false);
  assert.equal(out.next_action_authorized,false);
  assert.equal(out.reviewed_frozen_assertion,undefined);
  assert.equal(out.tap,undefined);assert.equal(reads(),1);
 }finally{rmSync(cwd,{recursive:true,force:true});}
});

test('missing, wrong-original, foreign-revision and self-reviewed assertions never read logs',async()=>{
 for(const options of [{omitReview:true},{patch:{original_work_id:'work:'+'b'.repeat(32)}},
  {patch:{continuity_revision:2}},{patch:{independent_reviewer_worker_run_id:id(8)}},
  {patch:{reviewed_assertion_sha256:sha('wrong')}}]){
  const {input,reads}=args('',options);
  const out=await readPreparedPrivateCiCommandOutcome(input);
  assert.equal(out.status,'EXACT_PRIVATE_CI_COMMAND_EXIT_INDEPENDENTLY_OBSERVED');
  assert.equal(out.technical_assertion_readback,undefined);assert.equal(reads(),0);
 }
});
test('oversized, diagnostic, or non-assertion output remains an exit observation only',async()=>{
 for(const row of [{stream:'stdout',data:'x'.repeat(32001)},{stream:'stderr',data:'fixture diagnostic'},
  {stream:'stdout',data:'TAP version 13\nnot ok 1 - a different assertion\n'}]){
  const {input,reads}=args('',{rows:[row]});
  const out=await readPreparedPrivateCiCommandOutcome(input);
  assert.equal(out.status,'EXACT_PRIVATE_CI_COMMAND_EXIT_INDEPENDENTLY_OBSERVED');
  assert.equal(out.technical_assertion_readback,undefined);assert.equal(reads(),1);
 }
});
