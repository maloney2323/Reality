import './reality-claimed-prepared-assertion-review.test.js';
import './reality-pinned-ci-assertion-readback.test.js';
import {selectExactCaseCiScope} from '../supabase/functions/reality-signed-maintenance-repair-source-broker-v1/exact-case-scope.js';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {continueSignedMaintenanceCaseCiVerification,selectSignedCaseCiResumeEvent}
 from '../src/reality-signed-maintenance-case-ci-live-verifier-v1.js';
const shift='ee80b4d8-0546-4269-9cfc-7bf6cb2b97ce';
const worker='aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee';
const incident='05d1e1a9-8f9e-43a5-94ba-acd367cc2611';
const digest='sha256:'+'c'.repeat(64);
const release='b'.repeat(40);
const db={project:'hvkfreoagbrphwghjajw',strictSecrets:true,
 url:'https://hvkfreoagbrphwghjajw.supabase.co',
 secretKey:'fixture-service-only-credential-not-used'};
const env={VERCEL_ENV:'preview',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:db.project,
 VERCEL_GIT_COMMIT_SHA:release};
const verified={
 ok:true,status:'EXACT_SIGNED_MAINTENANCE_SOURCE_CI_RED_GREEN_INDEPENDENTLY_ATTESTED',
 source_read_only:true,model_generated:false,
 independent_frozen_red_verified:false,
 repair_executed:false,original_job_completed:false,
 installation_authorized:false,production_changed:false,
 new_shift_started:false,shift_id:shift,maintenance_id:incident,
 github_run_id:44770893142,case_specific_ci_receipt_sha256:digest,
 case_specific_frozen_red_attested:true,code_regression_green_verified:true
};
function mock(result=verified){
 const requests=[];
 const fetchImpl=async(url,options)=>{
  requests.push({url,options});
  return {ok:true,json:async()=>result};
 };
 return {requests,run:()=>continueSignedMaintenanceCaseCiVerification({
  db,env,shiftId:shift,workerRunId:worker,fetchImpl
 })};
}
test('signed current worker consumes independently verified exact source RED GREEN, never claims install or completion',async()=>{
 const h=mock(),r=await h.run();
 assert.equal(r.status,'EXACT_SIGNED_MAINTENANCE_SOURCE_CI_RED_GREEN_INDEPENDENTLY_ATTESTED');
 assert.equal(r.case_specific_frozen_red_attested,true);
 assert.equal(r.code_regression_green_verified,true);
 assert.equal(r.maintenance_id,incident);
 assert.equal(r.case_specific_ci_receipt_sha256,digest);
 assert.equal(r.repair_executed,false);
 assert.equal(r.repair_installed,false);
 assert.equal(r.original_job_completed,false);
 assert.equal(r.installation_authorized,false);
 assert.equal(r.production_changed,false);
 assert.equal(r.new_shift_started,false);
 assert.equal(h.requests.length,1);
 assert.equal(h.requests[0].url,db.url+
  '/functions/v1/reality-signed-maintenance-repair-source-broker-v1');
 const o=h.requests[0].options;
 assert.equal(o.method,'POST');
 assert.deepEqual(JSON.parse(o.body),{
  mode:'case_ci',shift_id:shift,worker_run_id:worker,release_sha:release
 });
 assert.equal(o.headers.authorization,'Bearer '+db.secretKey);
 assert.equal(o.redirect,'error');
});
test('unreviewed or missing exact release yields no false CI or original receipt',async()=>{
 for(const status of [
  'NO_CURRENT_SIGNED_MAINTENANCE_CASE_CI_REVIEW_WARRANT',
  'NO_UNREVIEWED_SIGNED_MAINTENANCE_CASE_CI_SCOPE',
  'NO_PINNED_SIGNED_CASE_CI_GITHUB_RUN_YET',
  'NO_MATCHING_FROZEN_SOURCE_CASE_OR_PINNED_ARTIFACT'
 ]){
  const r=await mock({...verified,status,
   case_specific_frozen_red_attested:false,
   code_regression_green_verified:false}).run();
  assert.equal(r.status,status);
  assert.equal(r.case_specific_frozen_red_attested,false);
  assert.equal(r.original_job_completed,false);
 }
});
test('fake finish, broad approval, wrong shift, tampered run or receipt are rejected',async()=>{
 for(const bad of [
  {...verified,original_job_completed:true},
  {...verified,installation_authorized:true},
  {...verified,production_changed:true},
  {...verified,independent_frozen_red_verified:true},
  {...verified,repair_executed:true},
  {...verified,shift_id:'ffffffff-aaaa-4bbb-8ccc-eeeeeeeeeeee'},
  {...verified,maintenance_id:'bogus'},
  {...verified,github_run_id:0},
  {...verified,case_specific_ci_receipt_sha256:'bogus'},
  {...verified,code_regression_green_verified:false},
  {...verified,new_shift_started:true}
 ]){
  await assert.rejects(mock(bad).run(),/SIGNED_CASE_CI_LIVE_/);
 }
});
test('unavailable broker fails closed instead of retrying an unknown provider effect',async()=>{
 const r=await continueSignedMaintenanceCaseCiVerification({
  db,env,shiftId:shift,workerRunId:worker,
  fetchImpl:async()=>{throw Error('PROVIDER_TIMEOUT_SECRET_LEAK_TEST')}
 });
 assert.equal(r.status,'EXACT_SIGNED_CASE_CI_BROKER_TRANSPORT_UNVERIFIED');
 assert.equal(r.original_job_completed,false);
 assert.equal(JSON.stringify(r).includes('SECRET_LEAK'),false);
});
test('signed live case CI only records verified GitHub evidence under original warrant',()=>{
 const sql=readFileSync(new URL(
  '../supabase/migrations/20261120172000_existing_shift_sourcecase_ci_attestation_v1.sql',
  import.meta.url),'utf8');
 for(const phrase of [
  "current_user<>'service_role'",
  "w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'",
  "w.state='ACTIVE'","run.status='STARTED'",
  "pulse.last_worker_status='WAKE_RECEIVED'",
  "m.independent_frozen_test_receipt_sha256 is null",
  "m.repaired_capability_receipt_sha256 is null",
  "m.exact_install_approval_receipt_sha256 is null",
  "independent_frozen_test_receipt_sha256=v_hash",
  "phase='FROZEN_FAILURE_VERIFIED'",
  "on conflict(maintenance_id) do nothing",
  "original_job_completed',false",
  "revoke all on function"
 ])assert.ok(sql.includes(phrase),phrase);
 assert.doesNotMatch(sql,/insert into reality_internal\.governed_employee_shifts_v1/);
 const broker=readFileSync(new URL(
 '../supabase/functions/reality-signed-maintenance-repair-source-broker-v1/index.ts',
 import.meta.url),'utf8');
 for(const phrase of [
  "REALITY_GITHUB_BROKER_TOKEN",
  "verifyOneCase",
  "signed_case_spec_blob_sha",
  "verifySuite(red,{expectsRed:true",
  "EXACT_SIGNED_MAINTENANCE_SOURCE_CI_RED_GREEN_INDEPENDENTLY_ATTESTED"
 ])assert.ok(broker.includes(phrase),phrase);
 assert.doesNotMatch(broker,/method:'PUT'|method:'DELETE'|method:'PATCH'/);
 const worker=readFileSync(new URL(
  '../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 const universe=readFileSync(new URL('../src/reality-universe-interface-v1.js',import.meta.url),'utf8');
 const start=worker.indexOf("workerStage='EXACT_SIGNED_CASE_CI_VERIFIER'");
 const invoke=worker.indexOf('await Universe.runClaimedCaseCiEvidenceReturn(',start);
 const pulse=worker.indexOf("'reality_record_employee_shift_worker_pulse_v1'",invoke);
 assert.ok(start>=0&&invoke>start&&pulse>invoke);
 assert.match(worker.slice(start,invoke),/requireFreshFinalLoopContinuity\(\)/);
 assert.match(worker.slice(invoke,pulse),/claim:canonicalWakeClaim/);
 assert.match(universe,/const proof=await verify\(\{db,env,delivery,claim,wake,workerRunId,trigger,fetchImpl\}\)/);
 assert.match(universe,/EXACT_SIGNED_CASE_CI_CONTINUITY_RETURN_UNVERIFIED_NO_REPLAY/);
 assert.match(worker.slice(pulse),/json\(outcome.body\)/);
});


test('current exact proof-change signal routes to the existing signed case verifier, never a different source',async()=>{
 const eventId='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
 const source='https://github.com/maloney2323/Reality/pull/307';
 const event={event_id:eventId,event_state:'SHADOW_PENDING',
  event_kind:'QUALIFIER_PROOF_CHANGED',source_current:true,
  would_resume_suspended_obligation:true,source_receipt_sha256:digest,
  original_work_id:'work:'+'a'.repeat(32),source_ref:source,continuity_revision:2};
 const shadow={status:'FINAL_LOOP_EVENT_SUBSCRIPTIONS_AND_SIGNAL_TRACE_READ_ONLY',
  shift_id:shift,execution_authorized:false,events:[event],
  subscriptions:[{original_work_id:event.original_work_id,source_ref:source,
   continuity_revision:2,condition_kind:event.event_kind,
   next_qualified_action:'VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC'}]};
 const selection=selectSignedCaseCiResumeEvent(shadow,shift);
 assert.deepEqual(selection,{event_id:eventId,source_ref:source,original_work_id:event.original_work_id});
 for(const bad of [
  {...shadow,execution_authorized:true},
  {...shadow,events:[{...event,source_current:false}]},
  {...shadow,events:[{...event,continuity_revision:3}]},
  {...shadow,events:[event,{...event,event_id:'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'}]},
  {...shadow,subscriptions:[]}
 ])assert.equal(selectSignedCaseCiResumeEvent(bad,shift),null);
 const args={db,env,shiftId:shift,workerRunId:worker,resumeEvent:selection};
 let calls=0;
 const fetchImpl=async(_url,opts)=>{
  calls++;
  assert.equal(JSON.parse(opts.body).resume_event_id,eventId);
  return {ok:true,json:async()=>({...verified,resume_event_id:eventId,source_ref:source,original_work_id:event.original_work_id})};
 };
 const r=await continueSignedMaintenanceCaseCiVerification({...args,fetchImpl});
 assert.equal(calls,1);
 assert.equal(r.resume_event_id,eventId);
 assert.equal(r.source_ref,source);
 assert.equal(r.case_specific_frozen_red_attested,true);
 assert.equal(r.installation_authorized,false);
 await assert.rejects(continueSignedMaintenanceCaseCiVerification({...args,
  fetchImpl:async()=>({ok:true,json:async()=>({...verified,resume_event_id:eventId,
   original_work_id:event.original_work_id,source_ref:'https://github.com/maloney2323/Reality/pull/308'})})}),
  /SIGNED_CASE_CI_LIVE_EXACT_MAINTENANCE_INDEPENDENT_FROZEN_RECEIPT_INVALID/);
});

test('existing case CI selects the signed original even with two jobs on one source',()=>{
 const event={original_work_id:'work:'+'1'.repeat(32),source_ref:'https://github.com/maloney2323/Reality/pull/307'};
 const owner='fixture-owner';
 const exact={existing_original_work_id:event.original_work_id,source_ref:event.source_ref,owner_id:owner,shift_id:shift};
 const unrelated={...exact,existing_original_work_id:'work:'+'2'.repeat(32)};
 assert.deepEqual(selectExactCaseCiScope([unrelated,exact],event,owner,shift),[exact]);
 for(const cases of [[unrelated],[{...exact,existing_original_work_id:null}],[exact,exact],
  [{...exact,shift_id:'wrong-shift'}],[{...exact,owner_id:'wrong-owner'}],
  [{...exact,source_ref:event.source_ref+'1'}]])
   assert.deepEqual(selectExactCaseCiScope(cases,event,owner,shift),[]);
 const sql=readFileSync(new URL('../supabase/migrations/20261209031500_exact_original_maintenance_case_ci_scope_v1.sql',import.meta.url),'utf8');
 assert.match(sql,/'existing_original_work_id',h\.existing_original_work_id/);
 assert.doesNotMatch(sql,/\b(insert into|update reality_internal|delete from)\b/i);
});

test('signed case CI rejects a proof for a different original on the same source',async()=>{
 const event={event_id:'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',source_ref:'https://github.com/maloney2323/Reality/pull/307',original_work_id:'work:'+'1'.repeat(32)};
 await assert.rejects(continueSignedMaintenanceCaseCiVerification({db,env,shiftId:shift,workerRunId:worker,resumeEvent:event,
  fetchImpl:async()=>({ok:true,json:async()=>({...verified,resume_event_id:event.event_id,source_ref:event.source_ref,original_work_id:'work:'+'2'.repeat(32)})})}),
  /EXACT_MAINTENANCE_INDEPENDENT_FROZEN_RECEIPT_INVALID/);
});

test('Universe re-observes only the independently saved artifact of the exact signed CI return',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const event='11111111-2222-4333-8444-555555555555',owner='11111111-2222-4333-8444-555555555556';
 const source='https://github.com/maloney2323/Reality/pull/307',original='work:'+'a'.repeat(32);
 const trigger={shift_id:shift,owner_id:owner,original_work_id:original,source_ref:source,event_id:event};
 const exactCI={...verified,shift_id:shift,original_work_id:original,source_ref:source,resume_event_id:event};
 const continuation={status:'SIGNED_CASE_CI_CANONICAL_RETURN_VERIFIED',continuation:{...trigger,
  resume_event_id:event,independent_resume_receipt_verified:true,independent_resume_receipt_sha256:digest,original_job_completed:false}};
 const item={maintenance_id:exactCI.maintenance_id,shift_id:shift,source_ref:source,
  case_ci_receipt_sha256:exactCI.case_specific_ci_receipt_sha256,candidate_commit_sha:release,
  candidate_source_blob_sha:'e'.repeat(40),review_receipt_sha256:digest,github_artifact_digest:digest,
  github_artifact_id:12,github_run_id:exactCI.github_run_id,install_target_verified:false,owner_approval_ready:false,
  installation_authorized:false,repair_installed:false,original_job_completed:false};
 let calls=0;
 const options={trigger,caseCi:exactCI,continuation,env:{VERCEL_ENV:'preview',
  REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW'}};
 const run=(items,extra={})=>Universe.readExactVerifiedMaintenanceArtifactReturn({...options,...extra,call:async(_db,name,args)=>{
  calls++;assert.equal(name,'reality_read_owner_maintenance_verified_artifacts_v1');assert.deepEqual(args,{p_owner_id:owner});
  return {status:'OWNER_VERIFIED_MAINTENANCE_ARTIFACTS_READ_ONLY',owner_id:owner,
   installation_authorized:false,production_changed:false,items,count:items.length};
 }});
 assert.equal((await run([item],{caseCi:{...exactCI,original_work_id:'work:'+'b'.repeat(32)}})).status,
  'EXACT_MAINTENANCE_ARTIFACT_RETURN_SCOPE_UNVERIFIED');
 assert.equal(calls,0);
 const unrelated={...item,case_ci_receipt_sha256:'sha256:'+'f'.repeat(64)};
 const result=await run([unrelated,item]);
 assert.equal(result.status,'EXACT_MAINTENANCE_ARTIFACT_INDEPENDENT_RECEIPT_REOBSERVED');
 assert.equal(result.original_work_id,original);assert.equal(result.installation_authorized,false);
 assert.equal(result.original_job_completed,false);
 assert.equal((await run([unrelated])).status,'EXACT_MAINTENANCE_ARTIFACT_RECEIPT_NOT_YET_RECORDED');
 assert.equal(result.next_action,'INDEPENDENT_INSTALL_TARGET_AND_OWNER_APPROVAL_REVIEW_REQUIRED');
 const reviewed={...item,install_target_verified:true,target_review_receipt_sha256:'sha256:'+'d'.repeat(64),
  target_review_worker_run_id:'11111111-2222-4333-8444-555555555557',
  target_review_branch:'reality/chat-direct-work-handoff-20261115',target_review_head_sha:'a'.repeat(40),
  target_review_existing_blob_sha:'b'.repeat(40),historical_source_blob_sha:'b'.repeat(40)};
 const returned=await Universe.readExactVerifiedMaintenanceArtifactReturn({...options,
  db:{url:'https://benchmark.invalid',secretKey:'fixture-only'},fetchImpl:async(url,req)=>{
   assert.equal(url,'https://benchmark.invalid/rest/v1/rpc/reality_read_owner_maintenance_verified_artifacts_v1');
   assert.deepEqual(JSON.parse(req.body),{p_owner_id:owner});
   return Response.json({status:'OWNER_VERIFIED_MAINTENANCE_ARTIFACTS_READ_ONLY',owner_id:owner,
    installation_authorized:false,production_changed:false,items:[unrelated,reviewed],count:2});
  }});
 assert.equal(returned.status,'EXACT_MAINTENANCE_INSTALL_TARGET_RECEIPT_REOBSERVED');
 assert.equal(returned.next_action,'EXACT_OWNER_APPROVAL_AND_ORIGINAL_RESUME_CONTRACT_REQUIRED');
 assert.equal(returned.original_work_id,original);
 assert.equal(returned.target_review_receipt_sha256,reviewed.target_review_receipt_sha256);
 assert.equal(returned.installation_authorized,false);
 assert.equal(returned.owner_approval_ready,false);
 for(const o of [{...reviewed,target_review_head_sha:'wrong'}, {...reviewed,target_review_existing_blob_sha:'c'.repeat(40)},
  {...reviewed,target_review_receipt_sha256:item.review_receipt_sha256},{...reviewed,install_target_verified:false}]){
  assert.equal((await run([o])).status,'EXACT_MAINTENANCE_ARTIFACT_LEDGER_UNVERIFIED');
 }

 for(const items of [[item,item],[{...item,github_run_id:exactCI.github_run_id+1}],
  [{...item,owner_approval_ready:true}],[{...item,original_job_completed:true}]]){
  assert.equal((await run(items)).status,'EXACT_MAINTENANCE_ARTIFACT_LEDGER_UNVERIFIED');
 }
});

test('signed CI return wakes the exact qualifier only after canonical proof and durable closeout',async()=>{
 const {Universe:actualUniverse}=await import('../src/reality-universe-interface-v1.js');
 const worker=readFileSync(new URL('../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 const start=worker.indexOf("   if(!claimedParentStage&&ingressTrigger.status==='FINAL_LOOP_GOVERNED_TRIGGER_EXISTING_CASE_VERIFIER_READY'){");
 const end=worker.indexOf('   const ingressScope=selectEngineeringDispatchScope',start);
 assert.ok(start>=0&&end>start);
 const AsyncFunction=Object.getPrototypeOf(async function(){}).constructor;
 async function run(accepted,ciProof=verified){
  const calls=[];
  const trigger={event_id:'fixture-event',status:'FINAL_LOOP_GOVERNED_TRIGGER_EXISTING_CASE_VERIFIER_READY'};
  const claim={event_id:trigger.event_id};
  const signal={shift_id:shift,event_id:trigger.event_id};
  const deps={claimedParentStage:null,ingressTrigger:trigger,db:{},process:{env:{}},
   wakeReceipt:{shift_id:shift},actualWorkerRunId:workerRun(),governedWakeScope:signal,canonicalWakeClaim:claim,
   requireFreshFinalLoopContinuity:async()=>({shared_continuity_guard:{}}),
   routeVerifiedFinalLoopResumeTrigger:()=>trigger,fetch:()=>assert.fail('unexpected real provider access'),
   Universe:{
    runClaimedCaseCiEvidenceReturn:input=>actualUniverse.runClaimedCaseCiEvidenceReturn({...input,
     verify:async params=>{calls.push('independent CI');assert.equal(params.claim,claim);return ciProof;},
     project:()=>({status:accepted?'SIGNED_CASE_CI_CANONICAL_RETURN_VERIFIED':'SIGNED_CASE_CI_CANONICAL_RETURN_PENDING',continuation:{}}),
     readFeedback:async()=>({feedback:{}}),readArtifact:async()=>({}),
     evaluate:async()=>({full_cycle_accepted:false})
    })
   },
   shiftRpc:async(_db,name)=>{calls.push(name);return {};},
   assertRealityUnifiedShiftGraph:value=>value,isDurablyCompletedShiftWorkerPulse:()=>true,
   attestCompletion:async(_db,stage)=>{calls.push(stage);return true;},
   releaseCompletedWake:async()=>{calls.push('release');return true;},
   res:{status:code=>({json:value=>{calls.push(String(code));return value;}})}
  };
  // The real helper closes over workerStage. Mirror that closure when executing the lane.
  const lane=worker.slice(start,end).replace('await attestCompletion(db)','await attestCompletion(db,workerStage)');
  const step=new AsyncFunction(...Object.keys(deps),'let workerStage,durableWorkerCompletion;\ntry{'+lane+'}catch(e){e.failedStage=workerStage;throw e;}');
  if(ciProof!==verified){
   await assert.rejects(step(...Object.values(deps)),e=>{
    assert.match(e.message,/CASE_CI_OUTCOME_UNVERIFIED/);
    assert.equal(e.failedStage,ciProof.installation_authorized===false?
     'NO_PINNED_SIGNED_CASE_CI_GITHUB_RUN_YET':'EXACT_SIGNED_CASE_CI_VERIFIER');
    return true;
   });
  }else if(accepted)await step(...Object.values(deps));
  else await assert.rejects(step(...Object.values(deps)),/CONTINUITY_RETURN_UNVERIFIED_NO_REPLAY/);
  return calls;
 }
 function workerRun(){return 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee';}
 assert.deepEqual(await run(true),['independent CI','reality_read_current_shift_execution_graph_v1',
  'reality_record_employee_shift_worker_pulse_v1','EXACT_SIGNED_CASE_CI_VERIFIER','release','200']);
 assert.deepEqual(await run(false),['independent CI','reality_read_current_shift_execution_graph_v1']);
 const blocked={status:'NO_PINNED_SIGNED_CASE_CI_GITHUB_RUN_YET',case_specific_frozen_red_attested:false,
  original_job_completed:false,installation_authorized:false,production_changed:false};
 assert.deepEqual(await run(false,blocked),['independent CI']);
 assert.deepEqual(await run(false,{...blocked,installation_authorized:true}),['independent CI']);
});

test('the signed verifier reports a preparation hold without contacting GitHub or granting replay',async()=>{
 const {verifyClaimedMaintenanceCaseCi}=await import('../src/reality-signed-maintenance-case-ci-live-verifier-v1.js');
 const action='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY';
 const out=await verifyClaimedMaintenanceCaseCi({
  trigger:{status:'FINAL_LOOP_GOVERNED_TRIGGER_EXACT_PREPARED_CI_ADMISSION_REQUIRED',
   next_action:action,dispatch_permitted:false,execution_authorized_by_trigger:false},
  fetchImpl:()=>assert.fail('a prepared test is not authority to contact the CI broker')
 });
 assert.equal(out.status,'EXACT_PREPARED_FROZEN_CI_ADMISSION_REQUIRED');
 assert.equal(out.next_action,action);
 assert.equal(out.replay_authorized,false);
 assert.equal(out.case_specific_frozen_red_attested,false);
 assert.equal(out.original_job_completed,false);
});

test('private command read uses only the exact pinned provider outcome and never authorizes next work',async()=>{
 const {readPreparedPrivateCiCommandOutcome,EXACT_PREPARED_CI_ADMISSION_ACTION}=
  await import('../src/reality-signed-maintenance-case-ci-live-verifier-v1.js');
 const original='work:'+'f'.repeat(32);
 const draft={maintenance_id:incident,preparation_receipt_sha256:digest,frozen_test_source_sha256:digest,
  source_head_sha:release};
 const direction={owner_id:worker,shift_id:shift,original_work_id:original,source_ref:'issue:test',
  continuity_root_id:worker,continuity_head_sha256:digest,continuity_revision:2,
  next_qualified_action:EXACT_PREPARED_CI_ADMISSION_ACTION,prepared_frozen_ci_admission:draft};
 const session='sbx_private_fixture',cmd='cmd_private_fixture',name='reality-prepared-ci-'+digest.slice(7,47);
 const pinned={...direction,...draft,status:'EXACT_PREPARED_CI_PROVIDER_RUN_PINNED_AWAITING_INDEPENDENT_VERIFICATION',
  approval_request_id:incident,dispatch_claim_id:worker,dispatch_worker_run_id:worker,
  runner_session_id:session,provider_command_id:cmd,runner_proof_sha256:digest,
  independent_ci_verified:false,execution_authorized:false,installation_authorized:false,
  replay_authorized:false,original_job_completed:false,production_changed:false};
 const e={...env,REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_RELEASE_CONTROL_DB_PROJECT_REF:db.project,
  REALITY_EXACT_PREPARED_CI_SANDBOX_PROJECT_ID:'prj_privatefixture',REALITY_VERIFIED_VERCEL_TEAM_ID:'team_privatefixture',
  REALITY_EXACT_PREPARED_CI_SANDBOX_READ_TOKEN:'read fixture distinct secret',
  REALITY_EXACT_PREPARED_CI_SANDBOX_STAGE_TOKEN:'stage fixture distinct secret',
  REALITY_EXACT_PREPARED_CI_SANDBOX_DISPATCH_TOKEN:'dispatch fixture distinct secret'};
 let reads=0,provider=0;
 const options={
  db,direction,requestId:incident,env:e,
  readPin:async(_,rpc,args)=>{reads++;assert.equal(rpc,'reality_read_exact_prepared_ci_provider_run_v1');
   assert.equal(args.p_original_work_id,original);return pinned;},
  verifyRunner:async({openSandbox})=>{await openSandbox({});
   return {prepared_ci_sandbox_name:name,prepared_ci_sandbox_session_id:session,prepared_ci_runner_proof_sha256:digest};},
  openSandbox:async()=>({name,status:'running',networkPolicy:'deny-all',persistent:false,mounts:[],
   currentSession:()=>({sessionId:session,networkPolicy:'deny-all',
    getCommand:async id=>{provider++;assert.equal(id,cmd);return {cmdId:cmd,exitCode:1};}})})
 };
 const observed=await readPreparedPrivateCiCommandOutcome(options);
 assert.equal(observed.status,'EXACT_PRIVATE_CI_COMMAND_EXIT_INDEPENDENTLY_OBSERVED');
 assert.equal(observed.independent_provider_command_exit_verified,true);
 assert.equal(observed.provider_exit_code,1);
 assert.equal(observed.continuity_return_verified,false);
 assert.equal(observed.next_action_authorized,false);
 assert.equal(observed.independent_ci_verified,false);
 assert.equal((await readPreparedPrivateCiCommandOutcome({...options,readPin:async()=>({...pinned,original_work_id:'work:'+'0'.repeat(32)})})).status,
  'EXACT_PRIVATE_CI_PIN_SCOPE_MISMATCH_NO_REPLAY');
 assert.equal((await readPreparedPrivateCiCommandOutcome({...options,readPin:async()=>null})).status,
  'EXACT_PRIVATE_CI_COMMAND_NOT_PINNED_NO_REPLAY');
 assert.equal(provider,1);
 assert.equal(reads,1);
});

test('Universe selects exact private dispatch only from the separate current signed wake',()=>{
 const u=readFileSync(new URL('../src/reality-universe-interface-v1.js',import.meta.url),'utf8');
 const start=u.indexOf('function selectClaimedPreparedCiDispatch(');
 const end=u.indexOf('async function runClaimedPreparedCiDispatch(',start);
 assert.ok(start>=0&&end>start);
 const select=new Function('UUID','freeze',u.slice(start,end)+';return selectClaimedPreparedCiDispatch;')(
  /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/,Object.freeze);
 const selectObservation=new Function('UUID','freeze',u.slice(start,end)+';return selectClaimedPreparedCiObservation;')(
  /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/,Object.freeze);
 const key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY';
 const original_work_id='work:'+'3'.repeat(32), source_ref='issue:test';
 const owner_id=worker, shift_id=shift, event_id=incident;
 const prep='11111111-1111-4111-8111-111111111111';
 const h={owner_id,shift_id,original_work_id,source_ref,preparation_event_id:prep,preparation_worker_run_id:prep,
  status:'EXACT_PREPARED_FROZEN_CI_ADMISSION_REQUIRED',next_qualified_action:key,read_only:true,
  installation_authorized:false,execution_authorized:false,original_job_completed:false,
  production_changed:false,replay_authorized:false,ci_provider_dispatch_authorized:false};
 const e={...env,REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_EXACT_PREPARED_CI_DISPATCH_ENABLED:'true',REALITY_SIGNED_WORKER_RELEASE_ATTESTATION_ENABLED:'true',
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:key};
 const claim={status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',worker_run_id:worker,event_id,shift_id,
  original_work_id,source_ref,execution_authorized:false,original_job_completed:false,production_changed:false,
  ledger_return_only:false,investigation_only:false,independent_review_only:false,terminal_technical_evidence_only:false};
 const args={ingress:{status:'FINAL_LOOP_SHARED_CONTINUITY_PREPARED_CI_ADMISSION_REQUIRED',owner_id,shift_id,
  next_governed_action:key,execution_authorized:false,replay_authorized:false,prepared_frozen_ci_admission:h},
  env:e,delivery:{kind:'RESUME',owner_id,shift_id,event_id,release_sha:release},graph:{owner_id},
  wake:{status:'SHIFT_WORKER_PULSE_DURABLY_RECORDED',shift_id,installation_authorized:false},
  claim,workerRunId:worker,eligible:true};
 assert.equal(select(args).event_id,event_id);
 const closed={...args.ingress,status:'FINAL_LOOP_SHARED_CONTINUITY_PRIVATE_CI_QUALIFICATION_DUE',
  next_governed_action:'QUALIFY_EXACT_PRIVATE_CI_REFINEMENT_NO_REPLAY',
  prepared_frozen_ci_admission:{...h,verified_assertion_return:{asserted_outcome:'REVIEWED_ASSERTION_REPRODUCED'}}};
 assert.equal(select({...args,ingress:closed}),null);
 assert.equal(select({...args,ingress:closed,claim:{...claim,prepared_ci_admission_only:true}}).corrective_retest_required,true);
 assert.equal(select({...args,ingress:{...closed,prepared_frozen_ci_admission:{...closed.prepared_frozen_ci_admission,
  verified_assertion_return:{asserted_outcome:'REVIEWED_ASSERTION_REPRODUCED',corrective_retest:true}}},
  claim:{...claim,prepared_ci_admission_only:true}}),null);
 assert.equal(select({...args,claim:{...claim,original_work_id:'work:'+'0'.repeat(32)}}),null);
 assert.equal(select({...args,claim:{...claim,independent_review_only:true}}),null);
 assert.equal(select({...args,delivery:{...args.delivery,event_id:prep},claim:{...claim,event_id:prep}}),null);
 assert.equal(select({...args,env:{...e,REALITY_EXACT_PREPARED_CI_DISPATCH_ENABLED:'false'}}),null);
 assert.equal(selectObservation(args),null);
 Object.assign(h,{maintenance_id:incident,continuity_root_id:worker,continuity_head_sha256:digest,
  continuity_revision:2,preparation_receipt_sha256:digest,source_head_sha:release,frozen_test_source_sha256:digest});
 const observed={...claim,prepared_ci_outcome_read_only:true,prepared_ci_outcome_scope:{...h,
  verification_read_only:true,approval_request_id:incident,dispatch_worker_run_id:prep,pin_receipt_sha256:digest}};
 assert.equal(selectObservation({...args,claim:observed}).verification_request_id,incident);
 assert.equal(selectObservation({...args,claim:{...observed,prepared_ci_outcome_scope:{
  ...observed.prepared_ci_outcome_scope,dispatch_worker_run_id:worker}}}),null);
 assert.equal(selectObservation({...args,claim:{...observed,prepared_ci_outcome_scope:{
  ...observed.prepared_ci_outcome_scope,continuity_revision:3}}}),null);

});

test('Universe only records process evidence from the separately signed outcome reader', async()=>{
 const u=readFileSync(new URL('../src/reality-universe-interface-v1.js',import.meta.url),'utf8');
 const begin=u.indexOf('async function returnClaimedPreparedCiProcessObservation(');
 const end=u.indexOf('// A provider test receipt is not a continuation receipt.',begin);
 assert.ok(begin>=0&&end>begin);
 const run=new Function('UUID','freeze',u.slice(begin,end)+';return returnClaimedPreparedCiProcessObservation;')(
  /^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/,Object.freeze);
 const requestId=incident,leaseId=incident,event_id=incident,original_work_id='work:'+'1'.repeat(32),source_ref='issue:fixture';
 const direction={event_id,shift_id:shift,original_work_id,source_ref,continuity_head_sha256:digest,
  prepared_frozen_ci_admission:{preparation_receipt_sha256:digest}};
 const claim={status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',worker_run_id:worker,
  event_id,shift_id:shift,original_work_id,source_ref,execution_authorized:false,prepared_ci_outcome_read_only:true};
 const releaseReceipt={status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:worker,shift_id:shift,
  release_sha:release,release_activated:false,original_job_completed:false};
 const outcome={...direction,status:'EXACT_PRIVATE_CI_COMMAND_EXIT_INDEPENDENTLY_OBSERVED',
  independent_provider_command_exit_verified:true,dispatch_worker_run_id:incident,approval_request_id:requestId,
  preparation_receipt_sha256:digest,next_action_authorized:false,dispatch_claim_id:incident,
  runner_session_id:'sbx_private_fixture',provider_command_id:'cmd_private_fixture',provider_exit_code:1};
 let writes=0;
 const args={db,direction,requestId,env,workerRunId:worker,leaseId,claim,release:releaseReceipt,
  read:async()=>outcome,
  call:async(_db,rpc,input)=>{writes++;assert.equal(rpc,'reality_record_exact_prepared_ci_exit_observation_v1');
   assert.equal(input.p_exit_code,1);assert.equal(input.p_verifier_run_id,worker);
   return {...outcome,status:'EXACT_PRIVATE_CI_EXIT_OBSERVATION_RECORDED',test_verdict_verified:false,
    independent_worker_run_id:worker,installation_authorized:false,receipt_sha256:digest};}};
 assert.equal((await run({...args,claim:{...claim,prepared_ci_outcome_read_only:false}})).status,
  'EXACT_PRIVATE_CI_INDEPENDENT_RETURN_WAKE_UNVERIFIED');
 assert.equal((await run({...args,read:async()=>({...outcome,dispatch_worker_run_id:worker})})).status,
  'EXACT_PRIVATE_CI_RETURN_RECONCILIATION_NEEDED_NO_REPLAY');
 const saved=await run(args);
 assert.equal(saved.receipt_sha256,digest);
 assert.equal(saved.new_attempt_authorized,false);assert.equal(saved.test_verdict_verified,false);
 assert.equal(saved.continuity_return_verified,false);assert.equal(writes,1);
 const match={status:'EXACT_PRIVATE_CI_ASSERTION_EVIDENCE_MATCHED',original_work_id,shift_id:shift,
  preparation_receipt_sha256:digest,frozen_test_source_sha256:digest,provider_command_id:outcome.provider_command_id,
  runner_session_id:outcome.runner_session_id,asserted_outcome:'REVIEWED_ASSERTION_REPRODUCED',
  continuity_return_verified:false,next_action_authorized:false,transcript_sha256:digest,reviewed_assertion_sha256:digest};
 let appends=0;
 const result=await run({...args,read:async()=>({...outcome,frozen_test_source_sha256:digest,technical_assertion_readback:match}),
  call:async(db,rpc,input)=>{
   if(rpc!=='reality_record_exact_prepared_ci_assertion_evidence_v1')return args.call(db,rpc,input);
   appends++;
   assert.equal(input.p_exit_receipt_sha256,digest);assert.equal(input.p_verifier_lease_id,leaseId);
   return {...match,status:'EXACT_PRIVATE_CI_ASSERTION_EVIDENCE_RECORDED',approval_request_id:requestId,
    independent_worker_run_id:worker,exit_receipt_sha256:digest,receipt_sha256:digest,test_verdict_verified:false};
  }});
 assert.equal(appends,1);
 assert.equal(result.technical_assertion_ledger_receipt_sha256,digest);
 assert.deepEqual(result.technical_assertion_evidence,match);
 assert.equal(result.test_verdict_verified,false);
 assert.equal(result.new_attempt_authorized,false);
 const foreign=await run({...args,read:async()=>({...outcome,frozen_test_source_sha256:digest,
  technical_assertion_readback:{...match,shift_id:incident}})});
 assert.equal(foreign.technical_assertion_evidence,undefined);
});

test('signed CI verdict readback uses only the exact RPC names through the production boundary',async()=>{
 const {shiftRpc}=await import('../src/reality-governed-shift-boundary-v1.js');
 const expected=['reality_read_exact_prepared_ci_provider_run_v1','reality_record_exact_prepared_ci_exit_observation_v1'];
 const seen=[];
 const fetchImpl=async(url,req)=>{
  assert.equal(req.method,'POST');assert.equal(req.redirect,'error');
  const rpc=url.split('/').at(-1);seen.push(rpc);
  return new Response(JSON.stringify({observed:rpc}),{status:200});
 };
 for(const rpc of expected){
  const r=await shiftRpc(db,rpc,{p_request_id:incident},{fetchImpl});
  assert.equal(r.observed,rpc);
 }
 await assert.rejects(shiftRpc(db,'reality_read_exact_prepared_ci_provider_run_v2',{}, {fetchImpl}),
  /SHIFT_RPC_NOT_ALLOWLISTED/);
 assert.deepEqual(seen,expected);
 assert.equal(await shiftRpc(db,expected[0],{}, {fetchImpl:async()=>new Response('null',{status:200})}),null);
 await assert.rejects(shiftRpc(db,expected[0],{}, {fetchImpl:async()=>new Response('null',{status:403})}),
  /UNAVAILABLE/);
});
