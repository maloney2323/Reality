import {describeWorkerImports} from '../supabase/functions/reality-signed-maintenance-repair-source-broker-v1/import-context.js';
import {Universe} from '../src/reality-universe-interface-v1.js';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {generateOneSignedMaintenanceRepairCandidate,generateOneSignedMaintenanceFrozenTestDraft,classifySignedModelProviderFailure} from
 '../src/reality-signed-maintenance-repair-model-candidate-v1.js';
import {selectClaimedEvidenceCapability,hasVerifiedEvidenceCapabilityOutcome} from
 '../src/reality-evidence-driven-capability-router-v1.js';
const shift='ee80b4d8-0546-4269-9cfc-7bf6cb2b97ce';
const owner='85eeae0b-2988-43c4-b20c-590fb51da70d';
const run='aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee';
const maint='b7181e5b-a01c-4cb2-b191-10dea9dbe04f';
const req='bbbbbbbb-cccc-4ddd-8eee-ffffffffffff';
const sha='a'.repeat(40),treeSha='b'.repeat(40);
const path='src/reality-shift-business-qualification-review-v1.js';
const source='// Original signed business qualification worker\n'
 +'export function guardSignedQualifiedWork(){\n'
 +'  return {original_execution_admitted:false,validation_required:true};\n}\n'
 +'// source ending with the actual deterministic guard for the original job\n'
 +'// frozen independent source baseline is retained and the model may not change shift authority\n'
 +'// this extra comment keeps this test fixture above the pinned Github minimum source size\n';
const buf=Buffer.from(source);
const blob=createHash('sha1').update('blob '+buf.length+'\0')
 .update(buf).digest('hex');
const hash=x=>'sha256:'+x.repeat(64);
const db={strictSecrets:true,project:'hvkfreoagbrphwghjajw',
 url:'https://hvkfreoagbrphwghjajw.supabase.co',
 secretKey:'local-fixture-service-key-unused'};
const env={VERCEL_ENV:'preview',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:db.project,
 VERCEL_GIT_COMMIT_SHA:sha,
 OPENAI_API_KEY:'fixture-REALITY-OPENAI-CREDENTIAL-never-sent',
 REALITY_OPENAI_MODEL:'gpt-5.4'};
const claim={
 status:'EXISTING_SIGNED_MAINTENANCE_MODEL_CANDIDATE_LEASED',
 maintenance_id:maint,owner_id:owner,shift_id:shift,request_id:req,
 release_sha:sha,source_ref:'https://github.com/maloney2323/Reality/pull/307',
 source_handoff_sha256:hash('1'),independent_baseline_receipt_sha256:hash('2'),
 independent_diagnostic_receipt_sha256:hash('3'),source_epoch_receipt_sha256:hash('4'),
 original_work_id:'work:315562fe1bd66b30a48bb9be4f1d162a',
 maintenance_kind:'EMPLOYEE_QUALIFICATION_HANDOFF_STALLED',
 historical_failure_kind:'HISTORICAL_ZERO_ORIGINAL_CLAIMS_WITH_SIGNED_INQUIRIES',
 model_invocation_authorized:true,independent_frozen_red_verified:false,
 independent_ci_verified:false,installation_authorized:false,
 original_job_completed:false,production_changed:false,new_shift_started:false};
const patch={
 find:'  return {original_execution_admitted:false,validation_required:true};',
 replace:'  return {original_execution_admitted:false,validation_required:true,repair_candidate_only:true};',
 reason:'Preserves governance while proposing a separately tested source change.'
};
const result={
 status:'SIGNED_MAINTENANCE_REPAIR_CODE_CANDIDATE_RECORDED',
 maintenance_id:maint,owner_id:owner,shift_id:shift,source_path:path,
 candidate_receipt_sha256:hash('7'),
 model_generated:true,independent_frozen_red_verified:false,
 independent_ci_verified:false,repair_executed:false,
 original_job_completed:false,installation_authorized:false,
 production_changed:false,new_shift_started:false
};
const provider={
 source_ref:claim.source_ref,source_title:'Source handoff is blocked',
 source_body:'Read-only original review found no executable original claims',
 provider_proof_sha256:hash('8'),checked_at:new Date().toISOString()
};
function scenario({
 leased=claim,recovered=null,revised=null,selectedPath=path,patchBody=patch,
 recorded=result,changedSource=false,throwProvider=false,expected=null,change=null,
 binding='',manifestFiles=[{path,sha:blob,size:buf.length}],sourcePath=path,sourceTree=treeSha,importCount=manifestFiles.length
}={}){
 const calls=[],modelCalls=[],urls=[];
 let checks=0;
 const fetchImpl=async(url,opts={})=>{
  urls.push({url,method:opts.method||'GET'});
  if(throwProvider)throw Error('PROVIDER_DOWN');
  if(url.includes('/functions/v1/reality-signed-maintenance-repair-source-broker-v1')){
   const body=JSON.parse(opts.body);
   assert.equal(body.maintenance_id,maint);
   assert.equal(body.request_id,req);
   assert.equal(body.release_sha,sha);
   const base={ok:true,maintenance_id:maint,request_id:req,
    release_sha:sha,source_read_only:true,
    independent_frozen_red_verified:false,independent_ci_verified:false,
    installation_authorized:false,original_job_completed:false,
    production_changed:false,new_shift_started:false};
   return {ok:true,json:async()=>body.mode==='manifest'?
    {...base,status:'SIGNED_MAINTENANCE_SOURCE_MANIFEST_VERIFIED',
     source_tree_sha:treeSha,worker_source_blob_sha:'c'.repeat(40),
     runtime_imports_count:importCount,files:manifestFiles}:
    {...base,status:'SIGNED_MAINTENANCE_SOURCE_FILE_VERIFIED',
     path:sourcePath,sha:blob,size:buf.length,encoding:'base64',
     source_tree_sha:sourceTree,content:buf.toString('base64')}};
  }
  if(url==='https://api.openai.com/v1/responses'){
   const request=JSON.parse(opts.body);
   modelCalls.push(request);
   const which=modelCalls.length===1?'target':'patch';
   return {ok:true,json:async()=>({
    status:'completed',id:which==='target'?'resp_target_AAAAA':'resp_patch_BBBBB',
    output_text:JSON.stringify(which==='target'?
     {path:selectedPath,binding,reason:'Signed case-specific source correction target'}:
     patchBody)
   })};
  }
  throw Error('UNAUTHORIZED_PROVIDER_'+url);
 };
 const call=async(_db,name,args)=>{
  calls.push({name,args});
  if(['reality_claim_signed_maintenance_repair_candidate_v1','reality_claim_exact_signed_maintenance_repair_candidate_v1'].includes(name))
   return leased;
  if(name==='reality_read_final_loop_shared_continuity_guard_v1'){
   checks++;
   return {status:'FINAL_LOOP_SHARED_CONTINUITY_CHECKED',owner_id:expected.owner_id,shift_id:shift,
    continuity_root_id:expected.continuity_root_id,continuity_head_sha256:expected.continuity_head_sha256,
    revision:expected.continuity_revision+(change==='continuity'&&modelCalls.length===1?1:0),
    worldline_parent_links_verified:true,unverified_handoffs:0,execution_authorized:false,production_changed:false,
    obligations:[{original_work_id:expected.original_work_id,source_ref:expected.source_ref,continuity_identity_verified:true,
     qualifier_digest_verified:true,source_proof_verified:true,independent_original_outcome_verified:false}]};
  }
  if(name==='reality_recover_signed_maintenance_repair_candidate_source_v1')
   return recovered||{
    status:'NO_SIGNED_MAINTENANCE_SOURCE_RECOVERY_READY',
    model_invocation_authorized:false,
    installation_authorized:false,production_changed:false,
    original_job_completed:false,new_shift_started:false};
  if(name==='reality_revise_signed_offtarget_maintenance_candidate_v1')
   return revised||{
    status:'NO_SIGNED_OFFTARGET_MODEL_REVISION_READY',
    model_invocation_authorized:false,
    installation_authorized:false,production_changed:false,
    original_job_completed:false,new_shift_started:false};
  if(name==='reality_record_signed_maintenance_repair_candidate_v1'){
   if(change==='lost-receipt')throw Error('write acknowledgement lost');
   return {...recorded,proposed_source_sha256:args.p_proposed_source_sha256};
  }
  if(name==='reality_mark_signed_maintenance_repair_candidate_unverified_v1')
   return {status:'MAINTENANCE_REPAIR_MODEL_CANDIDATE_NOT_VERIFIED'};
  throw Error('UNAUTHORIZED_RPC_'+name);
 };
 const readSource=async()=>({...provider,checked_at:new Date().toISOString(),
  source_head_sha:expected?(change==='queued'||change==='draft'&&modelCalls.length===2?'d'.repeat(40):expected.source_head_sha):undefined,
  provider_proof_sha256:changedSource?hash('9'):provider.provider_proof_sha256});
 return {
  calls,modelCalls,urls,get checks(){return checks;},
  run:()=>generateOneSignedMaintenanceRepairCandidate({
   db,env,shiftId:shift,workerRunId:run,fetchImpl,call,readSource,expectedSignedScope:expected
  })
 };
}
test('existing warrant produces a real pinned model patch proposal, not a test pass or installation',async()=>{
 const f=scenario();const r=await f.run();
 assert.equal(r.status,'SIGNED_MAINTENANCE_REPAIR_CODE_CANDIDATE_RECORDED');
 assert.equal(r.model_generated,true);
 assert.equal(r.original_work_id,claim.original_work_id);
 assert.equal(r.original_job_completed,false);
 assert.equal(r.independent_frozen_red_verified,false);
 assert.equal(r.independent_ci_verified,false);
 assert.equal(r.installation_authorized,false);
 assert.equal(r.production_changed,false);
 assert.equal(f.modelCalls.length,2);
 assert.deepEqual(f.calls.map(x=>x.name),[
  'reality_claim_signed_maintenance_repair_candidate_v1',
  'reality_record_signed_maintenance_repair_candidate_v1'
 ]);
 assert.deepEqual(f.urls.filter(x=>x.method==='POST').map(x=>x.url),[
  db.url+'/functions/v1/reality-signed-maintenance-repair-source-broker-v1',
  'https://api.openai.com/v1/responses',
  db.url+'/functions/v1/reality-signed-maintenance-repair-source-broker-v1',
  'https://api.openai.com/v1/responses']);
 assert.equal(f.calls[1].args.p_source_path,path);
 assert.equal(f.calls[1].args.p_candidate_patch.find,patch.find);
});
test('a signed existing source has no duplicate model invocation on reload/wake',async()=>{
 const f=scenario({leased:{status:
  'SIGNED_MAINTENANCE_MODEL_CANDIDATE_ALREADY_CLAIMED_NO_REPLAY',
  maintenance_id:maint,model_invocation_authorized:false,
  installation_authorized:false,production_changed:false,
  original_job_completed:false,new_shift_started:false}});
 const r=await f.run();
 assert.equal(r.model_generated,false);
 assert.equal(f.modelCalls.length,0);
 assert.equal(f.calls.length,1);
});
test('model cannot select unpinned source or inflate completion',async()=>{
 for(const options of [
  {selectedPath:'src/../scripts/evil.js'},
  {selectedPath:'src/nonexistent.js'},
  {recorded:{...result,independent_ci_verified:true}},
  {recorded:{...result,original_job_completed:true}},
  {patchBody:{...patch,find:'NONEXISTENT UNIQUE SOURCE BLOCK FORGERY'}},
 ]) {
  const f=scenario(options);const r=await f.run();
  assert.equal(r.status,'SIGNED_MAINTENANCE_MODEL_CANDIDATE_NOT_VERIFIED');
  assert.equal(r.model_generated,false);
  assert.equal(r.original_job_completed,false);
  assert.equal(f.calls.at(-1).name,
   'reality_mark_signed_maintenance_repair_candidate_unverified_v1');
 }
});
test('provider unavailable never mints success or replays a consumed claim',async()=>{
 const f=scenario({throwProvider:true});const r=await f.run();
 assert.equal(r.model_generated,false);
 assert.equal(r.original_job_completed,false);
 assert.equal(f.calls.at(-1).name,
  'reality_mark_signed_maintenance_repair_candidate_unverified_v1');
});
test('SQL enforces exact signed worker, immutable source, one model claim, and prohibits self-approval',()=>{
 const sql=readFileSync(new URL(
 '../supabase/migrations/20261120133000_signed_maintenance_repair_candidate_stage_v1.sql',
 import.meta.url),'utf8');
 for(const fragment of [
  "current_user<>'service_role'",
  "w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'",
  "w.state='ACTIVE'",
  "run.status='STARTED'",
  "pulse.last_worker_status='WAKE_RECEIVED'",
  "m.independent_frozen_test_receipt_sha256 is null",
  "not exists(select 1 from reality_internal.owner_maintenance_repair_candidates_v1",
  "on conflict(maintenance_id) do nothing",
  "model_response_id","revoke all on function"
 ])assert.ok(sql.includes(fragment),fragment);
 assert.doesNotMatch(sql,/net\.http_post|insert into reality_internal\.governed_employee_shifts_v1/);
 const worker=readFileSync(new URL('../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 assert.match(worker,/Universe\.runClaimedMaintenanceCandidateWake\(exact\)/);
 assert.doesNotMatch(worker,/generateOneSignedMaintenanceRepairCandidate\(\{/);
});

test('a corrected pinned release retries only through the one-use signed history-preserving recovery',async()=>{
 const f=scenario({
  leased:{status:'NO_SIGNED_MAINTENANCE_REPAIR_CANDIDATE_READY',
   model_invocation_authorized:false,installation_authorized:false,
   original_job_completed:false,production_changed:false,new_shift_started:false},
  recovered:{...claim,recovery_attempts:1,old_failed_attempt_preserved:true}
 });
 const r=await f.run();
 assert.equal(r.status,'SIGNED_MAINTENANCE_REPAIR_CODE_CANDIDATE_RECORDED');
 assert.equal(r.independent_ci_verified,false);
 assert.deepEqual(f.calls.map(x=>x.name),[
  'reality_claim_signed_maintenance_repair_candidate_v1',
  'reality_recover_signed_maintenance_repair_candidate_source_v1',
  'reality_record_signed_maintenance_repair_candidate_v1']);
});
test('no eligible new or recoverable original produces no model call or external mutation',async()=>{
 const f=scenario({leased:{
  status:'NO_SIGNED_MAINTENANCE_REPAIR_CANDIDATE_READY',
  model_invocation_authorized:false,installation_authorized:false,
  production_changed:false,original_job_completed:false,new_shift_started:false}});
 const r=await f.run();
 assert.equal(r.model_generated,false);
 assert.equal(f.modelCalls.length,0);
 assert.equal(f.calls.length,3);
 assert.equal(r.status,'NO_SIGNED_OFFTARGET_MODEL_REVISION_READY');
});
test('source broker reuses existing credential without exposing it to preview or anonymous clients',()=>{
 const broker=readFileSync(new URL(
 '../supabase/functions/reality-signed-maintenance-repair-source-broker-v1/index.ts',
 import.meta.url),'utf8');
 for(const term of [
  'REALITY_GITHUB_BROKER_TOKEN',
  "workerPath='api/reality/governed-employee-shift-worker.js'",
  'await gitBlobSha(workerBytes)',
  'eligible=files.filter',
  "same(req.headers.get('apikey')||'',c.key)",
  "reality_read_signed_maintenance_repair_source_scope_v1",
  "scope.source_read_authorized!==true",
  "FILE.test(b.target_path",
  "await gitBlobSha(data)!==match.sha"
 ])assert.ok(broker.includes(term),term);
 assert.doesNotMatch(broker,/method:'PUT'|method:'PATCH'|method:'DELETE'|\/git\/refs\/heads/);
 const scope=readFileSync(new URL(
 '../supabase/migrations/20261120140500_signed_maintenance_source_broker_scope_v1.sql',
 import.meta.url),'utf8');
 assert.match(scope,/current_user<>'service_role'/);
 assert.match(scope,/c.state='CLAIMED'/);
 assert.match(scope,/c.release_sha=p_release_sha/);
 assert.match(scope,/w.state='ACTIVE'/);
 assert.match(scope,/revoke all on function/);
 const recovery=readFileSync(new URL(
 '../supabase/migrations/20261120143000_signed_maintenance_model_bounded_source_recovery_v1.sql',
 import.meta.url),'utf8');
 assert.match(recovery,/original_failure_reason/);
 assert.match(recovery,/c.recovery_attempts=0/);
 assert.match(recovery,/c.release_sha<>p_release_sha/);
 assert.match(recovery,/for update of c skip locked/);
 assert.match(recovery,/recovery_attempts=1/);
 assert.match(recovery,/revoke all on function/);
 assert.doesNotMatch(recovery,/update reality_internal\.governed_employee_shifts_v1/);
});

test('an independently rejected off-target source may be replaced ONCE, without new original or installation',async()=>{
 const f=scenario({
  leased:{status:'NO_SIGNED_MAINTENANCE_REPAIR_CANDIDATE_READY',
   model_invocation_authorized:false,installation_authorized:false,
   original_job_completed:false,production_changed:false,new_shift_started:false},
  revised:{...claim,target_revision_attempts:1,
   old_failed_offtarget_candidate_preserved:true}
 });
 const r=await f.run();
 assert.equal(r.status,'SIGNED_MAINTENANCE_REPAIR_CODE_CANDIDATE_RECORDED');
 assert.equal(r.model_generated,true);
 assert.equal(r.independent_ci_verified,false);
 assert.equal(r.original_job_completed,false);
 assert.equal(r.new_shift_started,false);
 assert.equal(f.calls[2].name,'reality_revise_signed_offtarget_maintenance_candidate_v1');
 assert.deepEqual(f.calls.map(x=>x.name),[
  'reality_claim_signed_maintenance_repair_candidate_v1',
  'reality_recover_signed_maintenance_repair_candidate_source_v1',
  'reality_revise_signed_offtarget_maintenance_candidate_v1',
  'reality_record_signed_maintenance_repair_candidate_v1'
 ]);
});
test('SQL preserves rejected model patch and independent off-target review before any new model lease',()=>{
 const sql=readFileSync(new URL(
  '../supabase/migrations/20261120160000_signed_maintenance_offtarget_candidate_revision_v1.sql',
  import.meta.url),'utf8');
 for(const term of [
  "current_user<>'service_role'",
  "rv.target_in_worker_graph=false",
  "rv.verdict='OFF_TARGET_NOT_SIGNED_WORKER_EXECUTOR_DEPENDENCY'",
  "rv.review_receipt_sha256~'^sha256:[a-f0-9]{64}$'",
  "c.target_revision_attempts=0",
  "c.release_sha<>p_release_sha",
  "rejected_candidate_patch",
  "rejected_model_response_id",
  "independent_reviewer_receipt_sha256",
  "for update of c skip locked",
  "target_revision_attempts=1",
  "on conflict(maintenance_id,original_model_request_id) do nothing",
  "revoke all on function public.reality_revise_signed_offtarget_maintenance_candidate_v1"
 ])assert.ok(sql.includes(term),term);
 assert.doesNotMatch(sql,/net\\.http_post|insert into reality_internal\\.governed_employee_shifts_v1/);
});


test('an unused authority comparison cannot be persisted as a maintenance repair candidate',async()=>{
 const f=scenario({patchBody:{
  find:patch.find,
  replace:'  const sourceMatchesOriginal=claim.source_ref===env.REALITY_ORIGINAL_ISSUE_URL;\n'+patch.find,
  reason:'Proposed authority comparison with no change to the governed decision.'
 }});
 const r=await f.run();
 assert.equal(r.status,'SIGNED_MAINTENANCE_MODEL_CANDIDATE_NOT_VERIFIED');
 assert.equal(r.reason,'SIGNED_MAINTENANCE_MODEL_UNUSED_COMPARISON_ONLY');
 assert.equal(r.original_job_completed,false);
 assert.equal(r.installation_authorized,false);
 assert.equal(f.modelCalls.length,2);
 assert.deepEqual(f.calls.map(x=>x.name),[
  'reality_claim_signed_maintenance_repair_candidate_v1',
  'reality_mark_signed_maintenance_repair_candidate_unverified_v1'
 ]);
 assert.equal(f.calls[1].args.p_reason,'SIGNED_MAINTENANCE_MODEL_UNUSED_COMPARISON_ONLY');
});
test('a comparison that participates in the changed decision is not rejected by the narrow unused-check guard',async()=>{
 const f=scenario({patchBody:{
  find:patch.find,
  replace:'  const sourceMatchesOriginal=claim.source_ref===env.REALITY_ORIGINAL_ISSUE_URL;\n'+
   '  return {original_execution_admitted:false,validation_required:true,sourceMatchesOriginal};',
  reason:'The new comparison is consumed in the changed output for independent testing.'
 }});
 const r=await f.run();
 assert.equal(r.status,'SIGNED_MAINTENANCE_REPAIR_CODE_CANDIDATE_RECORDED');
 assert.equal(r.independent_ci_verified,false);
 assert.equal(r.original_job_completed,false);
 assert.equal(r.installation_authorized,false);
});


const boundHistoricalEvidence={
 schema:'reality-signed-frozen-test-observation-v1',owner_id:owner,shift_id:shift,
 origin_shift_id:run,maintenance_id:maint,source_ref:claim.source_ref,
 existing_original_work_id:claim.original_work_id,
 historical_failure_kind:claim.historical_failure_kind,
 baseline_receipt_sha256:claim.independent_baseline_receipt_sha256,
 diagnostic_receipt_sha256:claim.independent_diagnostic_receipt_sha256,
 source_epoch_receipt_sha256:claim.source_epoch_receipt_sha256,
 independent_review_receipt_sha256:hash('6'),investigation_receipt_sha256:hash('7'),
 diagnostic_artifact_digest:hash('8'),diagnostic_run_id:1,diagnostic_artifact_id:2,
 historical_observation:{review_status:'NO_ORIGINAL_ADMISSION_CONFIRMED',original_claim_count:0,
  prior_inquiry_count:2,source_provider_sha256:hash('a'),reviewed_at:'2026-11-21T20:40:00Z'},
 investigation_hypothesis:{diagnosis:'Observed inquiry counts without admission; cause unverified.'},
 historical_observation_only:true,root_cause_verified:false,frozen_red_verified:false,
 original_job_completed:false,installation_authorized:false
};

test('both exact qualified actions enter the existing signed builder, with one inert durable result and no CI or install claim',async()=>{
 for(const approved of [true,false]){
  const leased={...claim,status:'SIGNED_FROZEN_TEST_DRAFT_LEASED',source_revision:sha,
   authority_receipt_sha256:hash('1'),
   action:approved?'EXECUTE_NEW_INDEPENDENT_CASE_SPECIFIC_FROZEN_CI':'RUN_CASE_SPECIFIC_FROZEN_RED_AND_RECHECK_SOURCE',
   authority_basis:approved?'APPROVED_EXACT_SOURCE_SCOPE':'SIGNED_EXISTING_WARRANT',
   ...(approved?{approved_target_path:path,approved_target_blob_sha:blob}:{
    existing_original_work_id:claim.original_work_id,failure_evidence:boundHistoricalEvidence})};
  const calls=[],requests=[];
  const call=async(_db,name,args)=>{
   calls.push({name,args});
   if(name==='reality_claim_signed_maintenance_frozen_test_draft_v1')return leased;
   assert.equal(name,'reality_record_signed_maintenance_frozen_test_draft_v1');
   assert.equal(args.p_candidate.state,'DRAFT');
   assert.equal(args.p_candidate.target_blob_sha,blob);
   return {status:'SIGNED_FROZEN_TEST_BUILD_RESULT_RECORDED',maintenance_id:maint,request_id:req,
    draft_state:'DRAFT',receipt_sha256:hash('9'),independent_ci_verified:false,
    installation_authorized:false,original_job_completed:false,production_changed:false};
  };
  const fetchImpl=async(url,opts)=>{
   const b=JSON.parse(opts.body);requests.push({url,b});
   if(url.includes('/functions/v1/')){
    const base={ok:true,maintenance_id:maint,request_id:req,release_sha:sha,
     source_read_only:true,independent_frozen_red_verified:false,independent_ci_verified:false,
     installation_authorized:false,original_job_completed:false,production_changed:false,new_shift_started:false};
    assert.ok(['test_manifest','test_source'].includes(b.mode));
    return {ok:true,json:async()=>b.mode==='test_manifest'?
     {...base,status:'SIGNED_MAINTENANCE_SOURCE_MANIFEST_VERIFIED',source_tree_sha:treeSha,files:[{path,sha:blob,size:buf.length}]}:
     {...base,status:'SIGNED_MAINTENANCE_SOURCE_FILE_VERIFIED',path,sha:blob,size:buf.length,encoding:'base64',content:buf.toString('base64')}};
   }
   assert.equal(url,'https://api.openai.com/v1/responses');
   assert.equal(b.tool_choice,'none');
   if(!approved)assert.ok(b.input[1].content[0].text.includes('"original_claim_count":0'));
   return {ok:true,json:async()=>({status:'completed',id:'resp_fixture_1234',output_text:JSON.stringify(
    b.text.format.name==='reality_signed_maintenance_target_candidate'?{path,reason:'Exact runtime qualification module'}:
    {state:'DRAFT',test_source:"import test from 'node:test'; import assert from 'node:assert/strict'; test('preserve authority',()=>assert.equal(false,false));",expected_failure:'Observe exact source failure without changing authorization.'})})};
  };
  const r=await generateOneSignedMaintenanceFrozenTestDraft({db,env,shiftId:shift,workerRunId:run,call,fetchImpl});
  assert.equal(r.status,'SIGNED_FROZEN_TEST_BUILD_RESULT_RECORDED');
  assert.equal(r.model_generated,true);
  assert.equal(r.independent_ci_verified,false);
  assert.equal(r.installation_authorized,false);
  assert.equal(r.original_job_completed,false);
  assert.equal(calls.length,2);
  assert.equal(requests.length,approved?3:4);
 }
});
test('test construction has no model call without an independently leased obligation',async()=>{
 let count=0;
 const r=await generateOneSignedMaintenanceFrozenTestDraft({db,env,shiftId:shift,workerRunId:run,
  call:async()=>({status:'NO_NEW_SIGNED_FROZEN_TEST_DRAFT_READY',model_invocation_authorized:false}),
  fetchImpl:async()=>{count++;throw Error('NO_PROVIDER_CALL')}});
 assert.equal(count,0);
 assert.equal(r.model_generated,false);
});

import {observeSignedBuilderProvider,investigateOneSignedShiftContinuityIncident,triggerExactSignedBuilderFailureRecovery} from '../src/reality-shift-continuity-auto-investigation-v1.js';

test('provider failures retain bounded status and classification without leaking raw error text',async()=>{
 for(const [status,code,expected] of [[401,'invalid_api_key','AUTH_OR_SECRET_MISSING'],[429,'insufficient_quota','QUOTA_EXHAUSTED'],[429,'rate_limit_exceeded','RATE_LIMIT'],[503,'server_error','TRANSIENT_INFRA'],[400,'invalid_json_schema','MODEL_CONFIG_OR_SCHEMA']]){
  const v=await classifySignedModelProviderFailure({ok:false,status,json:async()=>({error:{code,message:'secret should never be retained'}})});
  assert.equal(v.error_class,expected);
  assert.equal(v.http_status,status);
  assert.equal(v.provider_code,code);
  assert.doesNotMatch(JSON.stringify(v),/secret should never/);
 }
 const unknown=await classifySignedModelProviderFailure(null,{name:'TimeoutError'});
 assert.equal(unknown.error_class,'UNKNOWN_PROVIDER_OUTCOME');
 assert.equal(unknown.transport_failure,'TIMEOUT_OUTCOME_UNKNOWN');
});
test('existing Continuity investigator atomically records a typed diagnostic decision on the original failed attempt',async()=>{
 const incident={status:'SIGNED_BUILDER_FAILURE_INVESTIGATION_CLAIMED',owner_id:owner,shift_id:shift,
  incident_id:maint,maintenance_id:maint,lease_id:req,attempt_count:1,evidence_sha256:hash('1'),
  source_evidence:{schema:'reality-signed-maintenance-builder-failure-v1',maintenance_id:maint,attempt_id:run,
   failure_receipt_sha256:hash('2'),authority_receipt_sha256:hash('3'),observed_state:'PROVIDER_UNVERIFIED',
   investigation_only:true,original_job_completed:false,installation_authorized:false,production_changed:false},
  investigation_only:true,execution_authorized:false,installation_authorized:false,production_changed:false};
 for(const [http,code,expected,state] of [[401,'invalid_api_key','AUTH_OR_SECRET_MISSING','TERMINAL_BOUNDARY'],[429,'insufficient_quota','QUOTA_EXHAUSTED','TERMINAL_BOUNDARY'],[200,null,'PROVIDER_READY','REENTRY_AUTHORIZED']]){
  let probes=0,records=0;
  const result=await investigateOneSignedShiftContinuityIncident({db,env,shiftId:shift,workerRunId:run,
   fetchImpl:async(url,opts)=>{
    probes++;assert.equal(url,'https://api.openai.com/v1/responses');
    const request=JSON.parse(opts.body);assert.equal(request.tool_choice,'none');assert.equal(request.max_output_tokens,128);
    return http===200?{ok:true,status:200,json:async()=>({status:'completed',id:'resp_fixture_1234',output_text:'{"ready":true}'})}:
     {ok:false,status:http,json:async()=>({error:{code,message:'do not retain'}})};
   },
   call:async(_db,name,args)=>{
    if(name==='reality_claim_next_shift_continuity_investigation_v1'){assert.equal(args.p_worker_run_id,run);return incident}
    assert.equal(name,'reality_record_signed_builder_recovery_decision_v1');records++;
    assert.equal(args.p_incident_id,maint);assert.equal(args.p_observation.error_class,expected);
    return {status:'SIGNED_BUILDER_RECOVERY_DECISION_RECORDED',incident_id:maint,maintenance_id:maint,
     recovery_state:state,error_class:expected,receipt_sha256:hash('5'),original_job_completed:false,
     installation_authorized:false,production_changed:false,execution_authorized:false};
   }});
  assert.equal(probes,1);assert.equal(records,1);assert.equal(result.recovery_state,state);
  assert.equal(result.self_repair_proven,false);assert.equal(result.original_job_completed,false);
 }
});
test('recovery migration preserves attempts and uses existing incident admission, bounded leases and explicit boundary',()=>{
 const sql=readFileSync(new URL('../sql/reality-signed-maintenance-builder-recovery-v1.sql',import.meta.url),'utf8');
 for(const term of ["NEW.build_attempt_receipts:=NEW.build_attempt_receipts||","SIGNED_MAINTENANCE_BUILDER_FAILED",
  "recovery_state IN ('READY_FOR_BUILD','REENTRY_AUTHORIZED')","jsonb_array_length(build_attempt_receipts)<3",
  "TERMINAL_BOUNDARY","reality_record_signed_builder_recovery_decision_v1","build_reentry_not_before",
  "FOR UPDATE SKIP LOCKED","p_worker_run_id","INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF"])
  assert.ok(sql.includes(term),term);
 assert.doesNotMatch(sql,/net\.http_post|INSERT INTO reality_internal\.governed_employee_shifts_v1/);
});


test('the existing signed event carries exact diagnostic scope into the frozen builder and incident recovery',()=>{
 const worker=readFileSync(new URL('../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 const boundary=readFileSync(new URL('../src/reality-governed-shift-boundary-v1.js',import.meta.url),'utf8');
 const start=worker.indexOf("['QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC',async()=>{");
 const end=worker.indexOf("['REQUALIFY_EXISTING_CONTINUITY_SOURCE',async()=>{",start);
 assert.ok(start>=0&&end>start);
 const frozen=worker.slice(start,end);
 assert.match(frozen,/workerStage='EXACT_DIAGNOSTIC_FROZEN_TEST_PREPARATION'/);
 assert.match(frozen,/Universe\.prepareClaimedDiagnosticFrozenTest\(\{[\s\S]*?claim:claimedEvidenceReceipt[\s\S]*?release:signedEvidenceWitness[\s\S]*?workerRunId:actualWorkerRunId/);
 assert.match(worker.slice(end),/investigateOneSignedShiftContinuityIncident\(\{[\s\S]*?workerRunId:actualWorkerRunId/);
 for(const rpc of ['claim_signed_maintenance_frozen_test_draft_v1','record_signed_maintenance_frozen_test_draft_v1','record_signed_builder_recovery_decision_v1'])assert.ok(boundary.includes(rpc),rpc);
});

test('missing, cross-owner, wrong source, mismatched receipt or invented RED evidence never reaches the builder model',async()=>{
 for(const failure_evidence of [undefined,{...boundHistoricalEvidence,owner_id:run},
  {...boundHistoricalEvidence,source_ref:'https://github.com/maloney2323/Reality/pull/308'},
  {...boundHistoricalEvidence,diagnostic_receipt_sha256:hash('f')},
  {...boundHistoricalEvidence,frozen_red_verified:true},
  {...boundHistoricalEvidence,historical_observation:{...boundHistoricalEvidence.historical_observation,original_claim_count:1}}]){
  const leased={...claim,status:'SIGNED_FROZEN_TEST_DRAFT_LEASED',source_revision:sha,
   authority_receipt_sha256:hash('1'),action:'RUN_CASE_SPECIFIC_FROZEN_RED_AND_RECHECK_SOURCE',
   authority_basis:'SIGNED_EXISTING_WARRANT',existing_original_work_id:claim.original_work_id,failure_evidence};
  let calls=0;
  const result=await generateOneSignedMaintenanceFrozenTestDraft({db,env,shiftId:shift,workerRunId:run,
   fetchImpl:async()=>{assert.fail('No provider or model call permitted')},
   call:async(_db,name,args)=>{
    calls++;
    if(name==='reality_claim_signed_maintenance_frozen_test_draft_v1')return leased;
    assert.equal(name,'reality_record_signed_maintenance_frozen_test_draft_v1');
    assert.equal(args.p_candidate.state,'INSUFFICIENT_EVIDENCE');
    return {status:'SIGNED_FROZEN_TEST_BUILD_RESULT_RECORDED',maintenance_id:maint,request_id:req,
     draft_state:'INSUFFICIENT_EVIDENCE',receipt_sha256:hash('9'),independent_ci_verified:false,
     installation_authorized:false,original_job_completed:false,production_changed:false};
   }});
  assert.equal(calls,2);assert.equal(result.model_generated,false);
  assert.equal(result.original_job_completed,false);
 }
});
test('existing signed SQL resolves independently observed facts before granting the frozen draft lease',()=>{
 const sql=readFileSync(new URL('../sql/reality-signed-maintenance-frozen-test-build-v1.sql',import.meta.url),'utf8');
 for(const term of ['shift_business_qualification_reviews_v1','shift_continuity_independent_reviews_v1',
  'investigation_receipt_sha256=m.investigation_receipt_sha256','receipt_sha256=m.independent_review_receipt_sha256',
  'source_epoch_receipt_sha256=h.source_epoch_receipt_sha256',
  'ci_independent_diagnostic_receipt_sha256=h.independent_diagnostic_receipt_sha256',
  "'historical_observation',facts","'root_cause_verified',false","'frozen_red_verified',false",
  "'failure_evidence',failure_evidence"])assert.ok(sql.includes(term),term);
});


test('reviewed diagnostic test preparation is bound to the exact signed event, not invented historical CI',async()=>{
 const {matchesReviewedDiagnosticTestDraftScope}=await import('../src/reality-signed-maintenance-repair-model-candidate-v1.js');
 const scope={
  schema:'reality-qualified-diagnostic-test-scope-v1',
  status:'EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED',
  owner_id:owner,shift_id:shift,maintenance_id:maint,original_work_id:claim.original_work_id,
  source_ref:claim.source_ref,source_head_sha:treeSha,source_proof_sha256:hash('1'),
  continuity_root_id:req,continuity_head_sha256:hash('2'),continuity_revision:7,
  review_receipt_sha256:hash('3'),investigation_receipt_sha256:hash('4'),
  review_worker_run_id:req,diagnostic_evidence_sha256:hash('5'),grant_receipt_sha256:hash('6'),
  authority_basis:'STANDING_DIAGNOSTIC_MAINTENANCE_GRANT',
  registered_existing_capability:'RUN_CASE_SPECIFIC_INDEPENDENT_MAINTENANCE_CI_RED',
  next_action:'QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC',
  read_only:true,test_preparation_authorized:true,local_read_only_test_authorized:true,
  ci_provider_dispatch_authorized:false,external_publication_authorized:false,
  execution_authorized:false,installation_authorized:false,business_execution_authorized:false,
  original_job_completed:false,production_changed:false,replay_authorized:false,
  root_cause_verified:false,frozen_red_verified:false,
  unresolved_proof_gates:['SOURCE_LINEAGE_UNVERIFIED','BUSINESS_ORIGINAL_WARRANT_MISMATCH']
 };
 const leased={...claim,status:'SIGNED_FROZEN_TEST_DRAFT_LEASED',source_revision:sha,
  authority_receipt_sha256:scope.grant_receipt_sha256,action:scope.next_action,
  authority_basis:'SIGNED_EXISTING_WARRANT',existing_original_work_id:scope.original_work_id,
  independent_baseline_receipt_sha256:null,independent_diagnostic_receipt_sha256:null,
  diagnostic_test_scope:scope};
 assert.equal(matchesReviewedDiagnosticTestDraftScope(leased,scope),true);
 for(const delta of [{owner_id:run},{maintenance_id:run},{review_receipt_sha256:hash('9')},
  {source_head_sha:sha},{continuity_revision:8},{grant_receipt_sha256:hash('a')},
  {ci_provider_dispatch_authorized:true},{test_preparation_authorized:false},
  {installation_authorized:true},{root_cause_verified:true},{frozen_red_verified:true},
  {unresolved_proof_gates:['SOURCE_LINEAGE_UNVERIFIED']}])
  assert.equal(matchesReviewedDiagnosticTestDraftScope({...leased,diagnostic_test_scope:{...scope,...delta}},scope),false);
 for(const delta of [{authority_receipt_sha256:hash('8')},{source_revision:treeSha},
  {independent_baseline_receipt_sha256:hash('8')},{independent_diagnostic_receipt_sha256:hash('8')}])
  assert.equal(matchesReviewedDiagnosticTestDraftScope({...leased,...delta},scope),false);
 let calls=0,providerCalls=0;
 for(const expected of [null,{...scope,review_receipt_sha256:hash('8')}])
  await assert.rejects(()=>generateOneSignedMaintenanceFrozenTestDraft({db,env,shiftId:shift,workerRunId:run,
   expectedDiagnosticScope:expected,call:async()=>{calls++;return leased},
   fetchImpl:async()=>{providerCalls++;assert.fail('No source or model call on mismatched scope')}}),
   /REVIEWED_DIAGNOSTIC_TEST_EXACT_LEASE_UNVERIFIED/);
 assert.equal(calls,2);assert.equal(providerCalls,0);
 let saved=0;
 const good=await generateOneSignedMaintenanceFrozenTestDraft({db,env,shiftId:shift,workerRunId:run,
  expectedDiagnosticScope:scope,call:async(_db,name,args)=>{
   if(name==='reality_claim_signed_maintenance_frozen_test_draft_v1')return leased;
   assert.equal(name,'reality_record_signed_maintenance_frozen_test_draft_v1');
   assert.equal(args.p_candidate.state,'DRAFT');saved++;
   return {status:'SIGNED_FROZEN_TEST_BUILD_RESULT_RECORDED',maintenance_id:maint,request_id:req,
    draft_state:'DRAFT',receipt_sha256:hash('9'),independent_ci_verified:false,
    installation_authorized:false,original_job_completed:false,production_changed:false};
  },fetchImpl:async(url,opts)=>{
   const body=JSON.parse(opts.body);
   if(url.includes('/functions/v1/')){
    const v={ok:true,maintenance_id:maint,request_id:req,release_sha:sha,
     source_read_only:true,independent_frozen_red_verified:false,independent_ci_verified:false,
     installation_authorized:false,original_job_completed:false,production_changed:false,new_shift_started:false};
    return {ok:true,json:async()=>body.mode==='test_manifest'?
     {...v,status:'SIGNED_MAINTENANCE_SOURCE_MANIFEST_VERIFIED',source_tree_sha:treeSha,files:[{path,sha:blob,size:buf.length}]}:
     {...v,status:'SIGNED_MAINTENANCE_SOURCE_FILE_VERIFIED',path,sha:blob,size:buf.length,encoding:'base64',content:buf.toString('base64')}};
   }
   assert.equal(body.tool_choice,'none');
   assert.ok(body.input[1].content[0].text.includes(scope.review_receipt_sha256));
   return {ok:true,json:async()=>({status:'completed',id:'resp_fixture_1234',output_text:JSON.stringify(
    body.text.format.name==='reality_signed_maintenance_target_candidate'?{path,reason:'Exact runtime module'}:
    {state:'DRAFT',test_source:"import test from 'node:test'; import assert from 'node:assert/strict'; test('preserve authorization',()=>assert.equal(false,false));",expected_failure:'Verify source proof without bypassing the independent authority check.'})})};
  }});
 assert.equal(saved,1);assert.equal(good.model_generated,true);assert.equal(good.independent_ci_verified,false);
 assert.equal(good.original_job_completed,false);assert.equal(good.installation_authorized,false);
});

test('signed source broker accepts large pinned roots within its bound without broadening model source access',()=>{
 const broker=readFileSync(new URL('../supabase/functions/reality-signed-maintenance-repair-source-broker-v1/index.ts',import.meta.url),'utf8');
 const from=broker.indexOf('const SIGNED_WORKER_ROOT_MAX_BYTES');
 const to=broker.indexOf('async function gitBlobSha',from);
 assert.ok(from>=0&&to>from);
 const exactHelper=broker.slice(from,to).replace('worker:any,entry:any,workerPath:string','worker,entry,workerPath');
 const {decode,limit}=new Function("const SHA=/^[a-f0-9]{40}$/;const fail=(message)=>{throw Error(message);};"+exactHelper+
  ";return {decode:decodePinnedSignedWorkerRoot,limit:SIGNED_WORKER_ROOT_MAX_BYTES};")();
 const path='api/reality/governed-employee-shift-worker.js';
 const current=readFileSync(new URL('../'+path,import.meta.url));
 assert.ok(current.length>1000&&current.length<limit);
 // Keep testing large immutable roots without requiring the thin worker
 // to be large. Padding is fixture data, never shipped source.
 const bytes=Buffer.concat([current,Buffer.from('\n/*'),Buffer.alloc(Math.max(0,220000-current.length),65),Buffer.from('*/\n')]);
 assert.ok(bytes.length>190000&&bytes.length<limit);
 const sha='a'.repeat(40);
 const root={type:'blob',path,size:bytes.length,sha};
 const encoded=bytes.toString('base64').match(/.{1,60}/g).join('\n');
 const worker={path,sha,size:bytes.length,encoding:'base64',content:encoded};
 assert.deepEqual(Buffer.from(decode(worker,root,path)),bytes);
 assert.throws(()=>decode({...worker,sha:'f'.repeat(40)},root,path),/SOURCE_UNVERIFIED/);
 assert.throws(()=>decode({...worker,content:encoded+'A'.repeat(50000)},root,path),/BASE64_OUT_OF_BOUNDS/);
 assert.throws(()=>decode({...worker,content:encoded.slice(0,-16)},root,path),/BASE64_OUT_OF_BOUNDS/);
 assert.throws(()=>decode({...worker,size:limit+1},{...root,size:limit+1},path),/SOURCE_UNVERIFIED/);
 assert.match(broker,/await gitBlobSha\(workerBytes\)!==root\.sha/);
 assert.match(broker,/SIGNED_SOURCE_BROKER_WORKER_SOURCE_TOO_LARGE/);
 assert.match(broker,/x\.size>=300&&x\.size<=60000/);
});

test('governed failure trigger claims the exact receipt and never responds to a source rejection with a model retry',async()=>{
 const evidence={schema:'reality-signed-maintenance-builder-failure-v1',maintenance_id:maint,attempt_id:req,
  failure_receipt_sha256:hash('2'),authority_receipt_sha256:hash('3'),observed_state:'PROVIDER_UNVERIFIED',
  failure_reason:'SIGNED_MAINTENANCE_MODEL_SIGNED_SOURCE_BROKER_UNVERIFIED',
  investigation_only:true,original_job_completed:false,installation_authorized:false,production_changed:false};
 const claim={status:'SIGNED_BUILDER_FAILURE_INVESTIGATION_CLAIMED',owner_id:owner,shift_id:shift,incident_id:maint,
  maintenance_id:maint,lease_id:req,attempt_count:1,evidence_sha256:hash('1'),source_evidence:evidence,
  investigation_only:true,execution_authorized:false,installation_authorized:false,production_changed:false};
 const calls=[];
 const options={db,env,shiftId:shift,workerRunId:run,maintenanceId:maint,failureReceiptSha256:hash('2'),
  fetchImpl:async()=>assert.fail('a source reader rejection must not call the model')};
 const result=await triggerExactSignedBuilderFailureRecovery({...options,call:async(_db,name,args)=>{
  calls.push(name);
  if(name==='reality_claim_exact_signed_builder_failure_v1'){
   assert.deepEqual(args,{p_shift_id:shift,p_worker_run_id:run,p_maintenance_id:maint,p_failure_receipt_sha256:hash('2')});
   return claim;
  }
  assert.equal(name,'reality_record_signed_builder_recovery_decision_v1');
  assert.equal(args.p_observation.error_class,'SIGNED_SOURCE_BROKER_PROOF_REQUIRED');
  assert.equal(args.p_observation.source_read_verified,false);
  assert.equal(args.p_observation.failure_receipt_sha256,hash('2'));
  return {status:'SIGNED_BUILDER_RECOVERY_DECISION_RECORDED',incident_id:maint,maintenance_id:maint,
   recovery_state:'TERMINAL_BOUNDARY',error_class:args.p_observation.error_class,receipt_sha256:hash('4'),
   execution_authorized:false,installation_authorized:false,production_changed:false,original_job_completed:false};
 }});
 assert.deepEqual(calls,['reality_claim_exact_signed_builder_failure_v1','reality_record_signed_builder_recovery_decision_v1']);
 assert.equal(result.next_action,'RECHECK_EXACT_SIGNED_SOURCE_READER_BEFORE_REENTRY');
 assert.equal(result.model_calls_completed,0);
 assert.equal(result.self_repair_proven,false);
 await assert.rejects(()=>triggerExactSignedBuilderFailureRecovery({...options,call:async()=>({
  ...claim,source_evidence:{...evidence,failure_receipt_sha256:hash('9')}
 })}),/EXACT_BUILDER_FAILURE_CLAIM_CHANGED_NO_REPLAY/);
 const unavailable=await triggerExactSignedBuilderFailureRecovery({...options,call:async()=>({
  status:'EXACT_BUILDER_FAILURE_UNVERIFIED',execution_authorized:false
 })});
 assert.equal(unavailable.next_action,'VERIFY_EXACT_BUILDER_FAILURE_RECEIPT_NO_REPLAY');
});

test('saved builder triage uses the signed evidence rather than a particular original job',()=>{
 const make=(fixture,digit,providerRef)=>{
  const uid=n=>`${digit.repeat(8)}-${digit.repeat(4)}-4${digit.repeat(3)}-8${digit.repeat(3)}-${String(n).padStart(12,'0')}`;
  const delivery={kind:'DIAGNOSTIC',owner_id:uid(1),shift_id:uid(2),event_id:uid(3),release_sha:fixture.repeat(40)};
  const workerRunId=uid(4);
  const receipt={status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',worker_run_id:workerRunId,
   event_id:delivery.event_id,shift_id:delivery.shift_id,owner_id:delivery.owner_id,builder_failure_triage_only:true,
   production_changed:false,original_job_completed:false,execution_authorized:false,
   builder_failure_triage_scope:{schema:'reality-saved-signed-builder-failure-for-triage-v1',
    owner_id:delivery.owner_id,shift_id:delivery.shift_id,event_id:delivery.event_id,
    failed_worker_run_id:uid(5),triage_worker_run_id:workerRunId,triage_worker_release_sha:delivery.release_sha,
    original_work_id:'work:'+fixture.repeat(32),source_ref:providerRef,
    maintenance_id:uid(6),builder_incident_id:uid(7),failure_receipt_sha256:'sha256:'+fixture.repeat(64),
    read_only:true,investigation_only:true,source_read_authorized:false,execution_authorized:false,
    replay_authorized:false,installation_authorized:false,production_changed:false,original_job_completed:false}};
  return {delivery,receipt,workerRunId};
 };
 const first=make('a','1','https://github.com/example/acme/pull/17');
 const second=make('b','2','https://github.com/example/other/issues/920');
 const key='TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY';
 for(const x of [first,second]){
  assert.equal(selectClaimedEvidenceCapability(x)?.key,key);
  assert.equal(hasVerifiedEvidenceCapabilityOutcome(key,'SIGNED_BUILDER_SOURCE_TRIAGE_RECEIPT_RECORDED'),true);
  assert.equal(hasVerifiedEvidenceCapabilityOutcome(key,'SIGNED_EXACT_BUILDER_SOURCE_READBACK_VERIFIED'),false);
  assert.throws(()=>selectClaimedEvidenceCapability({...x,receipt:{...x.receipt,diagnostic_only:true}}),/CONFLICTING_EVIDENCE_LANES/);
  for(const change of [
   {replay_authorized:true},{source_read_authorized:true},{failure_receipt_sha256:'not-a-hash'},
   {failed_worker_run_id:x.workerRunId},{triage_worker_release_sha:'f'.repeat(40)}
  ]){
   const receipt={...x.receipt,builder_failure_triage_scope:{...x.receipt.builder_failure_triage_scope,...change}};
   assert.throws(()=>selectClaimedEvidenceCapability({...x,receipt}),/BUILDER_FAILURE_TRIAGE_RUNTIME_FENCE_REJECTED/);
  }
 }
 assert.throws(()=>selectClaimedEvidenceCapability({...first,receipt:{
  ...first.receipt,builder_failure_triage_scope:second.receipt.builder_failure_triage_scope
 }}),/BUILDER_FAILURE_TRIAGE_RUNTIME_FENCE_REJECTED/);
});

test('source broker permits only its registered signed recovery RPCs',async()=>{
 const broker=readFileSync(new URL('../supabase/functions/reality-signed-maintenance-repair-source-broker-v1/index.ts',import.meta.url),'utf8');
 const start=broker.indexOf('async function rpc(');
 const end=broker.indexOf('\nasync function github(',start);
 assert(start>=0&&end>start);
 const rpcSource=broker.slice(start,end).replace(
  'c:{url:string,key:string},name:string,args:Record<string,unknown>','c,name,args');
 const seen=[];
 const invoke=new Function('fetch','fail',rpcSource+'\nreturn rpc;')(
  async(url,options)=>{
   seen.push({name:url.split('/').at(-1),method:options.method});
   return {ok:true,json:async()=>({read_only:true})};
  },reason=>{throw Error(reason)});
 const c={url:'https://example.invalid',key:'test-key'};
 const names=['reality_read_current_saved_builder_triage_release_evidence_v1',
  'reality_read_signed_builder_source_triage_scope_v1','reality_record_signed_builder_source_triage_v1'];
 for(const name of names)assert.deepEqual(await invoke(c,name,{}),{read_only:true});
 assert.deepEqual(seen,names.map(name=>({name,method:'POST'})));
 await assert.rejects(()=>invoke(c,'unregistered_recovery_scope',{}),/UNREGISTERED_SOURCE_RPC/);
 assert.equal(seen.length,3);
});

test('exact repair wake revalidates at safe checkpoints and never repeats an uncertain publication',async()=>{
 const id=n=>'aaaaaaaa-aaaa-4aaa-8aaa-'+String(n).padStart(12,'0');
 const expected={event_id:id(1),lease_id:id(2),release_claim_id:id(3),maintenance_id:maint,owner_id:owner,
  worker_run_id:run,shift_id:shift,release_sha:sha,source_ref:claim.source_ref,
  original_work_id:claim.original_work_id,source_head_sha:'b'.repeat(40),continuity_root_id:id(4),
  continuity_head_sha256:hash('5'),continuity_revision:22,independent_review_receipt_sha256:hash('6'),
  source_handoff_sha256:claim.source_handoff_sha256,source_epoch_receipt_sha256:claim.source_epoch_receipt_sha256};
 for(const [change,modelCount,writes] of [
  ['queued',0,0],['continuity',1,0],['draft',2,0],['lost-receipt',2,1],[null,2,1]]){
  const f=scenario({expected,leased:{...claim,...expected},recorded:{...result,request_id:req,source_ref:expected.source_ref},change});
  const r=await f.run();
  assert.equal(f.modelCalls.length,modelCount,String(change));
  assert.equal(f.calls.filter(x=>x.name==='reality_record_signed_maintenance_repair_candidate_v1').length,writes,String(change));
  assert.equal(r.original_job_completed,false);
  assert.equal(r.installation_authorized,false);
  if(change==='lost-receipt'){
   assert.equal(r.status,'SIGNED_MAINTENANCE_CANDIDATE_RECEIPT_OUTCOME_UNVERIFIED_NO_REPLAY');
   assert.equal(f.calls.some(x=>x.name==='reality_mark_signed_maintenance_repair_candidate_unverified_v1'),false);
  }
  if(change===null){
   assert.equal(r.status,'SIGNED_MAINTENANCE_REPAIR_CODE_CANDIDATE_RECORDED');
   assert.equal(f.checks,3);
  }
 }
});

test('canonical repair generation refuses broad, duplicate or mismatched signed scope without model calls',async()=>{
 const uid=n=>'aaaaaaaa-aaaa-4aaa-8aaa-'+String(n).padStart(12,'0');
 const signed={event_id:uid(1),lease_id:uid(2),release_claim_id:uid(3),maintenance_id:maint,owner_id:uid(4),
  worker_run_id:run,shift_id:shift,release_sha:env.VERCEL_GIT_COMMIT_SHA,source_ref:claim.source_ref,
  original_work_id:'work:'+'a'.repeat(32),source_head_sha:'b'.repeat(40),continuity_root_id:uid(5),
  continuity_head_sha256:hash('1'),continuity_revision:22,independent_review_receipt_sha256:hash('2'),
  source_handoff_sha256:hash('3'),source_epoch_receipt_sha256:hash('4')};
 const canonical={...env,REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW'};
 const flags={model_invocation_authorized:false,installation_authorized:false,production_changed:false,
  original_job_completed:false,new_shift_started:false};
 let calls=0;
 const invoke=(expectedSignedScope,result)=>generateOneSignedMaintenanceRepairCandidate({db,env:canonical,shiftId:shift,workerRunId:run,
  expectedSignedScope,fetchImpl:async()=>assert.fail('no model, source or provider call'),
  readSource:async()=>assert.fail('source read before exact scope was accepted'),
  call:async(_db,name,args)=>{
   calls++;assert.equal(name,'reality_claim_exact_signed_maintenance_repair_candidate_v1');
   assert.deepEqual(args,{p_event_id:signed.event_id,p_worker_run_id:run,p_lease_id:signed.lease_id,p_release_sha:signed.release_sha});
   return result;
  }});
 assert.equal((await invoke(null)).status,'EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE_SCOPE_REQUIRED');
 assert.equal((await invoke({...signed,worker_run_id:uid(9)})).status,'EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE_SCOPE_REQUIRED');
 assert.equal(calls,0);
 const duplicate=await invoke(signed,{status:'SIGNED_MAINTENANCE_MODEL_CANDIDATE_ALREADY_CLAIMED_NO_REPLAY',...flags});
 assert.equal(duplicate.status,'SIGNED_MAINTENANCE_MODEL_CANDIDATE_ALREADY_CLAIMED_NO_REPLAY');
 const wrong=await invoke(signed,{...signed,status:'EXISTING_SIGNED_MAINTENANCE_MODEL_CANDIDATE_LEASED',
  original_work_id:'work:'+'0'.repeat(32),model_invocation_authorized:true});
 assert.equal(wrong.status,'EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE_READBACK_MISMATCH_NO_REPLAY');
 assert.equal(calls,2);
 const sql=readFileSync(new URL('../sql/reality-exact-signed-maintenance-repair-candidate-v1.sql',import.meta.url),'utf8');
 assert.match(sql,/h\.existing_original_work_id=e\.original_work_id/);
 assert.match(sql,/sw\.worker_lease_id=p_lease_id/);
 assert.match(sql,/m\.independent_review_receipt_sha256=e\.source_receipt_sha256/);
 assert.match(sql,/FOR UPDATE OF e,l,w,m/);
 assert.match(sql,/r\.continuity_head_sha256=e\.continuity_head_sha256/);
 assert.match(sql,/ON CONFLICT\(maintenance_id\) DO NOTHING/);
 assert.doesNotMatch(sql,/LIMIT\s+1/i);
});

test('Universe runs only the exact witnessed candidate and requires a separate stored receipt readback',async()=>{
 const uid=n=>'aaaaaaaa-aaaa-4aaa-8aaa-'+String(n).padStart(12,'0');
 const scope={event_id:uid(1),lease_id:uid(2),release_claim_id:uid(3),maintenance_id:maint,owner_id:uid(4),
  worker_run_id:run,shift_id:shift,release_sha:env.VERCEL_GIT_COMMIT_SHA,source_ref:claim.source_ref,
  original_work_id:'work:'+'a'.repeat(32),source_head_sha:'b'.repeat(40),continuity_root_id:uid(5),
  continuity_head_sha256:hash('1'),continuity_revision:22,independent_review_receipt_sha256:hash('2'),
  source_handoff_sha256:hash('3'),source_epoch_receipt_sha256:hash('4')};
 const flags={execution_authorized:false,installation_authorized:false,original_job_completed:false,production_changed:false};
 const delivery={kind:'RESUME',event_id:scope.event_id,owner_id:scope.owner_id,shift_id:shift,release_sha:scope.release_sha};
 const wake={status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',event_id:scope.event_id,worker_run_id:run,shift_id:shift,
  exact_repair_candidate_scope:scope,...flags};
 const release={status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:run,shift_id:shift,
  release_sha:scope.release_sha,release_activated:false};
 const guard={status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',owner_id:scope.owner_id,shift_id:shift,
  continuity_root_id:scope.continuity_root_id,continuity_head_sha256:scope.continuity_head_sha256,revision:22,...flags};
 const receipt={...scope,request_id:uid(6),candidate_receipt_sha256:hash('5'),
  independent_frozen_red_verified:false,independent_ci_verified:false,...flags};
 const cfg={...env,VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'GENERATE_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE'};
 let generated=0,reads=0,alter=false;
 const args={db,claim:wake,delivery,release,guard,env:cfg,runId:run,leaseId:scope.lease_id,
  generate:async input=>{generated++;assert.equal(input.expectedSignedScope,scope);
   return {...receipt,status:'SIGNED_MAINTENANCE_REPAIR_CODE_CANDIDATE_RECORDED'};},
  call:async(_db,name,params)=>{reads++;assert.equal(name,'reality_read_exact_signed_maintenance_candidate_return_v1');
   assert.deepEqual(params,{p_event_id:scope.event_id,p_worker_run_id:run,p_lease_id:scope.lease_id,
    p_request_id:receipt.request_id,p_candidate_receipt_sha256:receipt.candidate_receipt_sha256});
   return {...receipt,status:'EXACT_SIGNED_MAINTENANCE_CANDIDATE_RETURN_VERIFIED',original_work_id:alter?'wrong':scope.original_work_id};}};
 const denied='EXACT_SIGNED_REPAIR_CANDIDATE_WAKE_UNVERIFIED_NO_REPLAY';
 for(const changed of [{guard:{...guard,revision:23}},{delivery:{...delivery,event_id:uid(7)}},
  {release:{...release,worker_run_id:uid(9)}},{env:{...cfg,VERCEL_GIT_COMMIT_SHA:'d'.repeat(40)}},
  {guard:{...guard,original_job_completed:true}},
  {env:{...cfg,REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'REQUALIFY_EXISTING_CONTINUITY_SOURCE'}}])
  assert.equal((await Universe.runClaimedMaintenanceCandidateWake({...args,...changed})).status,denied);
 assert.equal(generated,0);assert.equal(reads,0);
 alter=true;
 assert.equal((await Universe.runClaimedMaintenanceCandidateWake(args)).status,denied);
 alter=false;
 const outcome=await Universe.runClaimedMaintenanceCandidateWake(args);
 assert.equal(outcome.status,'EXACT_SIGNED_MAINTENANCE_CANDIDATE_RETURN_VERIFIED');
 assert.equal(outcome.original_job_completed,false);
 assert.equal(outcome.installation_authorized,false);
 assert.equal(generated,2);assert.equal(reads,2);
});

test('a dependency with no filename match remains selectable beyond 90 lexical distractors',async()=>{
 const neutral='src/zeta.js';
 const files=Array.from({length:110},(_,i)=>({path:'src/employee-qualification-'+i+'.js',sha:blob,size:buf.length}));
 files.push({path:neutral,sha:blob,size:buf.length});
 const manifestFiles=describeWorkerImports(
  "import {\n guardSignedQualifiedWork as check\n} from '../../src/zeta.js';\n"+
  "import {other} from '../../src/not-in-scope.js';",files);
 assert.equal(manifestFiles.length,111);
 const f=scenario({manifestFiles,binding:"guardSignedQualifiedWork",sourcePath:neutral,selectedPath:neutral,recorded:{...result,source_path:neutral}});
 const r=await f.run();
 assert.equal(r.status,'SIGNED_MAINTENANCE_REPAIR_CODE_CANDIDATE_RECORDED');
 const prompt=f.modelCalls[0].input[1].content[0].text;
 const graph=JSON.parse(prompt.split('\n').at(-1));
 assert.deepEqual(graph.map(x=>x.path),files.map(x=>x.path));
 assert.deepEqual(graph.at(-1).worker_imports,['guardSignedQualifiedWork']);
 assert.ok(!prompt.includes(provider.source_body));
 assert.equal(f.modelCalls.length,2);
 assert.equal(r.installation_authorized,false);
 assert.equal(r.repair_executed,false);
});
test('ambiguous manifests, abstention and source drift cannot reach a patch proposal',async()=>{
 const row={path,sha:blob,size:buf.length};
 for(const [options,count] of [
  [{manifestFiles:[row,row]},0],[{importCount:2},0],
  [{manifestFiles:[{...row,worker_imports:['bad name']} ]},0],
  [{manifestFiles:[{...row,worker_imports:['aDifferentFunction']}],binding:'invented'},1],
  [{selectedPath:''},1],[{sourceTree:'f'.repeat(40)},1]
 ]){
  const f=scenario(options);
  const r=await f.run();
  assert.equal(r.status,'SIGNED_MAINTENANCE_MODEL_CANDIDATE_NOT_VERIFIED');
  assert.equal(f.modelCalls.length,count);
  assert.ok(!f.calls.some(x=>x.name==='reality_record_signed_maintenance_repair_candidate_v1'));
 }
});
