import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
import {continueRileyCorrectiveModelIntoIndependentCI}
 from '../src/reality-riley-auto-corrective-ci-bridge-v1.js';
const broker=readFileSync(new URL(
 '../supabase/functions/reality-riley-auto-corrective-ci-v1/index.ts',
 import.meta.url),'utf8');
const BRANCH='reality/test-independent-recovery-preview';
const WORK='work:'+'a'.repeat(32);
const ATTEMPT='11111111-2222-4333-8444-555555555555';
const env={VERCEL_ENV:'preview',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'hvkfreoagbrphwghjajw',
 VERCEL_GIT_COMMIT_REF:BRANCH,VERCEL_GIT_COMMIT_SHA:'c'.repeat(40)};
const db={strictSecrets:true,project:'hvkfreoagbrphwghjajw',
 url:'https://hvkfreoagbrphwghjajw.supabase.co',
 secretKey:'test-only-isolated-secret-credential'};
const expectedScope={attempt_id:ATTEMPT,attempt_number:2,original_work_id:WORK,
 owner_id:'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',shift_id:'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
 source_commit_sha:'d'.repeat(40),proposed_sha256:'sha256:'+'e'.repeat(64),model_response_id:'resp_exact_fixture'};
const base={original_job_completed:false,installation_authorized:false,
 production_changed:false};
function harness(reply){
 const calls=[];
 const fetchImpl=async(url,opts)=>{
  calls.push({url,opts});
  return {ok:true,json:async()=>reply};
 };
 return {fetchImpl,calls};
}
test('version 2 uses the EXISTING authenticated corrective CI broker, no new worker or job',async()=>{
 const h=harness({...base,status:'NO_UNTESTED_SAME_ORIGINAL_RECOVERY_CANDIDATE'});
 const r=await continueRileyCorrectiveModelIntoIndependentCI({
  db,env,fetchImpl:h.fetchImpl,version:2,expectedScope});
 assert.equal(r.status,'NO_UNTESTED_SAME_ORIGINAL_RECOVERY_CANDIDATE');
 assert.equal(r.new_shift_started,false);
 assert.equal(r.original_job_completed,false);
 assert.equal(h.calls.length,1);
 assert.match(h.calls[0].url,/\/functions\/v1\/reality-riley-auto-corrective-ci-v1$/);
 assert.equal(h.calls[0].opts.headers.authorization,'Bearer '+db.secretKey);
 assert.deepEqual(JSON.parse(h.calls[0].opts.body),{
  action:'stage_or_check',base_branch:BRANCH,
  base_sha:env.VERCEL_GIT_COMMIT_SHA,version:2,expected_scope:expectedScope});
});
test('frozen exact failed CI is evidence, never installation authority',async()=>{
 const h=harness({...base,
  status:'CORRECTIVE_CI_REJECTED_ORIGINAL_REMAINS_OPEN',
  ...expectedScope,
  independent_ci_verified:true,
  independent_run_url:'https://github.com/maloney2323/Reality/actions/runs/43597941179'});
 const r=await continueRileyCorrectiveModelIntoIndependentCI({
  db,env,fetchImpl:h.fetchImpl,version:2,expectedScope});
 assert.equal(r.status,'CORRECTIVE_CI_REJECTED_ORIGINAL_REMAINS_OPEN');
 assert.equal(r.independent_ci_verified,true);
 assert.equal(r.attempt_id,ATTEMPT);
 assert.equal(r.original_job_completed,false);
 assert.equal(r.installation_authorized,false);
 assert.equal(r.production_changed,false);
});
test('a forged independent run URL cannot be treated as verified CI',async()=>{
 const h=harness({...base,
  status:'CORRECTIVE_CI_PASSED_EXACT_INSTALL_REVIEW_REQUIRED',
  ...expectedScope,
  independent_ci_verified:true,
  independent_run_url:'https://untrusted.example/actions/runs/42'});
 const r=await continueRileyCorrectiveModelIntoIndependentCI({
  db,env,fetchImpl:h.fetchImpl,version:2,expectedScope});
 assert.equal(r.status,'ISOLATED_CORRECTIVE_CI_INDEPENDENT_PROOF_INVALID');
 assert.equal(r.original_job_completed,false);
 assert.equal(r.installation_authorized,false);
});
test('isolated broker restricts v2 model candidate to a unique frozen owner-job branch and evidence',()=>{
 assert.match(broker,/reality_read_exact_same_original_recovery_ci_candidate_v2/);
 assert.match(broker,/reality_record_same_original_recovery_staging_v2/);
 assert.match(broker,/reality_record_same_original_recovery_ci_v2/);
 assert.match(broker,/recovery\?'-a'\+c\.attempt_number:''/);
 assert.match(broker,/c\.attempt_id/);
 assert.match(broker,/draft:true/);
 assert.match(broker,/prFailureRuns=\[\.\.\.byId\.values\(\)\]\.filter/);
 assert.match(broker,/r\.event==='pull_request'&&r\.conclusion==='failure'/);
 assert.match(broker,/matched&&matched\.conclusion!=='failure'/);
 assert.match(broker,/TRUSTED_ORIGINAL_FROZEN_TEST_COMMAND_MISSING/);
 assert.match(broker,/r\.name===WORKFLOW_NAME&&r\.path===WORKFLOW/);
 assert.match(broker,/Independent original-job continuity and governed handoff acceptance/);
 assert.match(broker,/current\.object\?\.sha/);
 assert.match(broker,/source_blob_sha/);
 assert.match(broker,/proposed_sha256/);
 assert.match(broker,/reality_record_riley_auto_corrective_ci_v1/);
});
test('service-only CI receipt is bound to same original and its staged SHA, not hardcoded historical jobs',()=>{
 const sql=readFileSync(new URL(
 '../supabase/migrations/20261114_same_original_recovery_ci_continuation_v2.sql',
 import.meta.url),'utf8');
 assert.match(sql,/riley_same_original_recovery_attempts_v2/);
 assert.match(sql,/r\.candidate_staged_commit_sha<>p_tested_commit_sha/);
 assert.match(sql,/reality_read_current_shift_execution_graph_v1/);
 assert.match(sql,/current_user<>'service_role'/);
 assert.doesNotMatch(sql,/grant execute[^;]*to authenticated/gi);
 assert.doesNotMatch(sql,/issues\/185|issues\/263/);
 const exact=readFileSync(new URL('../sql/reality-exact-same-original-recovery-ci-candidate-v2.sql',import.meta.url),'utf8');
 assert.match(exact,/SELECT a\.\* INTO STRICT r/);
 assert.match(exact,/a\.attempt_id::text=p_expected/);
 assert.match(exact,/a\.source_commit_sha=p_expected/);
 assert.match(exact,/current_user<>'service_role'/);
 assert.doesNotMatch(exact,/ORDER BY|LIMIT 1|grant execute[^;]*to authenticated/gi);
 const workflow=readFileSync(new URL(
 '../.github/workflows/reality-riley-auto-corrective-candidate-proof.yml',
 import.meta.url),'utf8');
 assert.match(workflow,/reality\/\*\*/);
 assert.match(workflow,/independent-corrective-frozen/);
 assert.match(workflow,/node --test/);
});

test('v2 cannot accept provider-claimed installation or silently change protocol version',async()=>{
 const forged=harness({...base,
  status:'CORRECTIVE_CI_PASSED_EXACT_INSTALL_REVIEW_REQUIRED',
  ...expectedScope,
  independent_ci_verified:true,
  independent_run_url:'https://github.com/maloney2323/Reality/actions/runs/43597941179',
  installation_authorized:true});
 const rejected=await continueRileyCorrectiveModelIntoIndependentCI({
  db,env,fetchImpl:forged.fetchImpl,version:2,expectedScope});
 assert.equal(rejected.status,'ISOLATED_CORRECTIVE_CI_PROVIDER_READBACK_UNVERIFIED');
 assert.equal(rejected.installation_authorized,false);
 const transport=harness({...base,status:'NO_UNTESTED_SAME_ORIGINAL_RECOVERY_CANDIDATE'});
 const wrongVersion=await continueRileyCorrectiveModelIntoIndependentCI({
  db,env,fetchImpl:transport.fetchImpl,version:3});
 assert.equal(wrongVersion.status,'ISOLATED_CORRECTIVE_CI_PROTOCOL_VERSION_INVALID');
 assert.equal(transport.calls.length,0);
});

test('v2 refuses unscoped dispatch and refuses CI with a different attempt even on the correct original',async()=>{
 const deselected=harness({...base,status:'NO_UNTESTED_SAME_ORIGINAL_RECOVERY_CANDIDATE'});
 const missing=await continueRileyCorrectiveModelIntoIndependentCI({db,env,fetchImpl:deselected.fetchImpl,version:2});
 assert.equal(missing.status,'ISOLATED_CORRECTIVE_CI_EXACT_RECOVERY_SCOPE_REQUIRED');
 assert.equal(deselected.calls.length,0);
 const swapped=harness({...base,status:'CORRECTIVE_CI_PASSED_EXACT_INSTALL_REVIEW_REQUIRED',
  ...expectedScope,attempt_number:3,independent_ci_verified:true,
  independent_run_url:'https://github.com/maloney2323/Reality/actions/runs/123'});
 const result=await continueRileyCorrectiveModelIntoIndependentCI({db,env,fetchImpl:swapped.fetchImpl,version:2,expectedScope});
 assert.equal(result.status,'ISOLATED_CORRECTIVE_CI_SELECTED_SCOPE_READBACK_MISMATCH');
 assert.notEqual(result.independent_ci_verified,true);
});

test('v2 requires source, patch and owner lineage even when the attempt is correct',async()=>{
 const verdict={...base,...expectedScope,status:'CORRECTIVE_CI_PASSED_EXACT_INSTALL_REVIEW_REQUIRED',
  independent_ci_verified:true,
  independent_run_url:'https://github.com/maloney2323/Reality/actions/runs/123'};
 for(const [key,value] of Object.entries({
  source_commit_sha:'f'.repeat(40),proposed_sha256:'sha256:'+'a'.repeat(64),
  shift_id:'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',owner_id:'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  model_response_id:undefined
 })){
  const h=harness({...verdict,[key]:value});
  const r=await continueRileyCorrectiveModelIntoIndependentCI({db,env,fetchImpl:h.fetchImpl,version:2,expectedScope});
  assert.equal(r.status,'ISOLATED_CORRECTIVE_CI_SELECTED_SCOPE_READBACK_MISMATCH',key);
  assert.notEqual(r.independent_ci_verified,true);
 }
 assert.match(broker,/source_commit_sha:c\.source_commit_sha/);
});
test('v2 pending receipts are bound to the source and no-candidate cannot contain verified CI',async()=>{
 const pending=harness({...base,...expectedScope,status:'CORRECTIVE_CANDIDATE_STAGED_AWAITING_EXACT_FROZEN_CI',
  independent_ci_verified:false});
 const r=await continueRileyCorrectiveModelIntoIndependentCI({db,env,fetchImpl:pending.fetchImpl,version:2,expectedScope});
 assert.equal(r.status,'CORRECTIVE_CANDIDATE_STAGED_AWAITING_EXACT_FROZEN_CI');
 assert.equal(r.source_commit_sha,expectedScope.source_commit_sha);
 const mixed=harness({...base,status:'NO_UNTESTED_SAME_ORIGINAL_RECOVERY_CANDIDATE',
  independent_ci_verified:true,original_work_id:WORK,
  independent_run_url:'https://github.com/maloney2323/Reality/actions/runs/123'});
 const rejected=await continueRileyCorrectiveModelIntoIndependentCI({db,env,fetchImpl:mixed.fetchImpl,version:2,expectedScope});
 assert.equal(rejected.status,'ISOLATED_CORRECTIVE_CI_INDEPENDENT_PROOF_INVALID');
});

test('the existing bridge and broker return a previously recorded FAIL or PASS without a GitHub effect',async()=>{
 const calls=[];
 let handler,row;
 runInNewContext(broker,{
  Deno:{serve:fn=>{handler=fn},env:{get:key=>{
   assert.equal(key,'SUPABASE_SERVICE_ROLE_KEY','readback must not require the GitHub credential');
   return db.secretKey;
  }}},
  Response,AbortSignal,console:{warn:()=>{}},
  fetch:async(url,opts)=>{
   assert.equal(url,db.url+'/rest/v1/rpc/reality_read_exact_same_original_recovery_ci_candidate_v2');
   assert.deepEqual(JSON.parse(opts.body),{p_expected:expectedScope});
   calls.push(url);
   return Response.json(row);
  }
 });
 const observe=()=>continueRileyCorrectiveModelIntoIndependentCI({db,env,version:2,expectedScope,
  fetchImpl:(url,opts)=>handler(new Request(url,opts))});
 const receipt={...base,...expectedScope,status:'SAME_ORIGINAL_RECOVERY_CI_TERMINAL_RECEIPT_READ_ONLY',
  read_only:true,independent_ci_verified:true,candidate_commit_sha:'1'.repeat(40),
  independent_run_id:12345,independent_run_url:'https://github.com/maloney2323/Reality/actions/runs/12345'};
 for(const [conclusion,status] of [
  ['failure','CORRECTIVE_CI_REJECTED_ORIGINAL_REMAINS_OPEN'],
  ['success','CORRECTIVE_CI_PASSED_EXACT_INSTALL_REVIEW_REQUIRED']
 ]){
  row={...receipt,ci_conclusion:conclusion};
  const result=await observe();
  assert.equal(result.status,status);
  assert.equal(result.read_only,true);
  assert.equal(result.independent_ci_verified,true);
  assert.equal(result.installation_authorized,false);
  assert.equal(result.original_job_completed,false);
 }
 row={...receipt,ci_conclusion:'success',independent_run_id:12346};
 assert.equal((await observe()).status,'AUTO_CORRECTIVE_EXACT_STORED_RECOVERY_CI_RECEIPT_UNVERIFIED');
 row={...receipt,ci_conclusion:'success',shift_id:expectedScope.owner_id};
 assert.equal((await observe()).status,'AUTO_CORRECTIVE_SELECTED_SCOPE_CHANGED_NO_PROVIDER_EFFECT');
 assert.equal(calls.length,4);
});
