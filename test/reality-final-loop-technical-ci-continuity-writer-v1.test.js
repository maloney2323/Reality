import {Universe} from '../src/reality-universe-interface-v1.js';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {attachVerifiedTechnicalCiToContinuity as attach}
 from '../src/reality-final-loop-technical-ci-continuity-writer-v1.js';
const sha=x=>'sha256:'+x.repeat(64);
const owner='85eeae0b-2988-43c4-b20c-590fb51da70d';
const shift='ee80b4d8-0546-4269-9cfc-7bf6cb2b97ce';
const root='36f0ad48-f391-549f-8622-66cd493977e7';
const work='work:315562fe1bd66b30a48bb9be4f1d162a';
const source='https://github.com/maloney2323/Reality/pull/307';
const head='ef66038297480f5da9444072e5e79f5c59b27184';
const release='d81f6c0e64360fc33d3d61668a2c84fc7c4e647b';
const run='12345678-1234-4123-8123-123456789abc';
const project='isolated-recovery';
const proposal={status:'RECOVERY_PROOF_CONTRACT_CANDIDATE_NEEDS_DURABLE_FREEZE',
 read_only:true,contract_candidate:{contract_id:sha('a'),owner_id:owner,
  shift_id:shift,continuity_root_id:root,obligation_id:work,
  source_ref:source,source_revision:head}};
const p={status:'RECOVERY_TECHNICAL_CI_PROVIDER_ATTESTED_BUSINESS_PROOF_PENDING',
 independent_technical_ci_verified:true,frozen_technical_red_verified:true,
 original_business_case_red_verified:false,
 business_original_warrant_verified:false,
 original_job_completed:false,production_changed:false,
 execution_authorized:false,contract_id:sha('a'),
 owner_id:owner,shift_id:shift,obligation_id:work,source_ref:source,
 source_revision:head,maintenance_id:'b7181e5b-a01c-4cb2-b191-10dea9dbe04f',
 github_artifact_digest:sha('b'),github_artifact_id:4562,
 github_run_id:1234,github_job_id:5678,
 github_release_sha:release,
 signed_case_spec_git_blob_sha:'a'.repeat(40),
 existing_diagnostic_receipt_sha256:sha('e')};
const db={strictSecrets:true,project};
const env={VERCEL_ENV:'preview',
 REALITY_FINAL_LOOP_PROOF_RECOVERY_ENABLED:'true',
 REALITY_FINAL_LOOP_PR_SOURCE_PLANS_DB_ISOLATED:'true',
 REALITY_SIGNED_WORKER_RELEASE_ATTESTATION_ENABLED:'true',
 REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF:project,
 REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:'hvkfreoagbrphwghjajw',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project};
const wake={status:'SHIFT_WORKER_PULSE_DURABLY_RECORDED',shift_id:shift};
const signedRecovery={contract_id:sha('a'),contract_frozen:true,
 freeze_receipt_sha256:sha('f')};
const args={db,env,wake,workerRunId:run,contractProposal:proposal,
 signedRecovery,technicalCiProviderProof:p};
const read={
 status:'RECOVERY_TECHNICAL_CI_SOURCE_BOUND_OBSERVATION_RECORDED',
 contract_id:sha('a'),obligation_id:work,source_ref:source,
 source_revision:head,owner_id:owner,shift_id:shift,
 continuity_root_id:root,maintenance_id:p.maintenance_id,
 github_job_id:p.github_job_id,signed_case_spec_git_blob_sha:p.signed_case_spec_git_blob_sha,
 technical_ci_independently_observed:true,read_only:true,
 github_run_id:p.github_run_id,github_artifact_id:p.github_artifact_id,
 github_artifact_digest:p.github_artifact_digest,
 github_release_sha:release,
 observation_receipt_sha256:sha('d'),
 business_original_red_verified:false,original_job_completed:false,
 execution_authorized:false,production_changed:false
};
test('exact isolated signed worker stores external technical CI once then reconciles independent readback',async()=>{
 const seen=[];
 const r=await attach({...args,call:async(_db,method,payload)=>{
  seen.push({method,payload});
  if(method==='reality_read_final_loop_technical_ci_observation_v1')
   return seen.filter(x=>x.method===method).length===1?
    {status:'RECOVERY_TECHNICAL_CI_NOT_DURABLY_OBSERVED'}:read;
  if(method==='reality_record_final_loop_technical_ci_observation_v1')
   return {status:'RECOVERY_TECHNICAL_CI_OBSERVATION_ATOMICALLY_RECORDED',
    contract_id:sha('a'),obligation_id:work,
    github_artifact_digest:sha('b'),observation_receipt_sha256:sha('d'),
    business_original_red_verified:false,
    original_job_completed:false,execution_authorized:false};
  throw Error('unexpected '+method);
 }});
 assert.deepEqual(seen.map(x=>x.method),[
  'reality_read_final_loop_technical_ci_observation_v1',
  'reality_record_final_loop_technical_ci_observation_v1',
  'reality_read_final_loop_technical_ci_observation_v1']);
 assert.equal(seen[1].payload.p_proof.github_artifact_digest,sha('b'));
 assert.equal(r.status,'RECOVERY_TECH_CI_OBSERVATION_DURABLY_RECONCILED');
 assert.equal(r.technical_observation_recorded,true);
 assert.equal(r.original_job_completed,false);
 assert.equal(r.original_business_red_verified,false);
 assert.equal(r.execution_authorized,false);
 assert.equal(r.independent_next_action_executed,false);
});
test('existing exact receipt is idempotent: never issue another write',async()=>{
 const seen=[];
 const r=await attach({...args,call:async(_db,method)=>{
  seen.push(method);return read;
 }});
 assert.equal(r.status,'RECOVERY_TECH_CI_DURABLE_OBSERVATION_ALREADY_RECONCILED');
 assert.deepEqual(seen,['reality_read_final_loop_technical_ci_observation_v1']);
});
test('shared benchmark cannot write or attach a receipt',async()=>{
 let called=0;
 const r=await attach({...args,db:{strictSecrets:true,project:'hvkfreoagbrphwghjajw'},
  call:async()=>{called++;throw Error('do not call')}});
 assert.equal(called,0);
 assert.equal(r.status,'RECOVERY_TECH_CI_PROVIDER_PROOF_READY_ISOLATED_ATTESTATION_REQUIRED');
 assert.equal(r.technical_observation_recorded,false);
});
test('uncertain write never repeats and does not self-certify',async()=>{
 const seen=[];
 const r=await attach({...args,call:async(_db,method)=>{
  seen.push(method);
  if(method==='reality_read_final_loop_technical_ci_observation_v1')
   return {status:'RECOVERY_TECHNICAL_CI_NOT_DURABLY_OBSERVED'};
  throw Error('provider timeout after effect unknown');
 }});
 assert.equal(r.status,'RECOVERY_TECH_CI_WRITE_OUTCOME_UNCERTAIN_NO_REPLAY');
 assert.deepEqual(seen,['reality_read_final_loop_technical_ci_observation_v1',
  'reality_record_final_loop_technical_ci_observation_v1']);
 assert.equal(r.technical_observation_recorded,false);
 assert.equal(r.original_job_completed,false);
});
test('missing external proof, changed source and mutable owner response do not create a receipt',async()=>{
 const changes=[
  {technicalCiProviderProof:{...p,independent_technical_ci_verified:false}},
  {technicalCiProviderProof:{...p,source_ref:
   'https://github.com/maloney2323/Reality/pull/308'}},
  {technicalCiProviderProof:{...p,original_business_case_red_verified:true}},
  {technicalCiProviderProof:{...p,original_job_completed:true}},
  {signedRecovery:{...signedRecovery,contract_frozen:false}}
 ];
 for(const change of changes){
  let calls=0;
  const r=await attach({...args,...change,call:async()=>{
   calls++;throw Error('do not write')}});
  assert.equal(calls,0);
  assert.equal(r.technical_observation_recorded,false);
  assert.equal(r.original_job_completed,false);
 }
});
test('post-write conflicting provider artifact does not verify the attachment',async()=>{
 let n=0;
 const r=await attach({...args,call:async(_db,method)=>{
  if(method==='reality_read_final_loop_technical_ci_observation_v1')
   return ++n===1?{status:'RECOVERY_TECHNICAL_CI_NOT_DURABLY_OBSERVED'}:
    {...read,github_artifact_digest:sha('0')};
  return {status:'RECOVERY_TECHNICAL_CI_OBSERVATION_ATOMICALLY_RECORDED',
   contract_id:sha('a'),obligation_id:work,github_artifact_digest:sha('b'),
   observation_receipt_sha256:sha('d'),
   original_job_completed:false,execution_authorized:false,
   business_original_red_verified:false};
 }});
 assert.equal(r.status,'RECOVERY_TECH_CI_POSTWRITE_READBACK_MISMATCH');
 assert.equal(r.technical_observation_recorded,false);
});
test('new isolated SQL observation schema is service-only, source-bound, and no business-RED promotion',()=>{
 const sql=readFileSync(new URL(
  '../supabase/migrations/20261124041000_final_loop_technical_ci_continuity_observation_v1.sql',
  import.meta.url),'utf8');
 for(const expected of [
  'final_loop_recovery_contracts_v1(contract_id)',
  'final_loop_technical_ci_observations_v1',
  'reality_read_final_loop_technical_ci_observation_v1',
  'reality_record_final_loop_technical_ci_observation_v1',
  'owner_internal_maintenance_jobs_v1',
  'signed_maintenance_executor_claims_v1',
  'signed_worker_actual_runs_v1','final_loop_pr_source_plans_v1',
  'reality_read_current_final_loop_proof_envelope_v1',
  'reality_read_final_loop_shared_continuity_guard_v1',
  'current_user<>\'service_role\'',
  'original_business_red_proven=false','ENABLE ROW LEVEL SECURITY'])
  assert.ok(sql.includes(expected),expected);
 assert.doesNotMatch(sql,/GRANT EXECUTE ON FUNCTION[^;]+TO authenticated/is);
 const worker=readFileSync(new URL(
  '../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 assert.match(worker,/Universe\.returnClaimedTerminalTechnicalEvidence/);
 assert.doesNotMatch(worker,/attachVerifiedTechnicalCiToContinuity/);
});


test('independent readback cannot attach evidence to another continuity root, maintenance incident, job or case blob',async()=>{
 const variants=[
  {continuity_root_id:'11111111-1111-4111-8111-111111111111'},
  {maintenance_id:'11111111-1111-4111-8111-111111111111'},
  {github_job_id:9999},
  {signed_case_spec_git_blob_sha:'b'.repeat(40)},
  {technical_ci_independently_observed:false},
  {read_only:false}
 ];
 for(const change of variants){
  const calls=[];
  const r=await attach({...args,call:async(_db,method)=>{
   calls.push(method);return {...read,...change};
  }});
  assert.equal(r.status,'RECOVERY_TECH_CI_EXISTING_RECORD_MISMATCH_NO_REPLAY');
  assert.equal(r.technical_observation_recorded,false);
  assert.deepEqual(calls,['reality_read_final_loop_technical_ci_observation_v1']);
 }
});
test('post-write readback must confirm the exact atomic receipt digest',async()=>{
 let n=0;
 const r=await attach({...args,call:async(_db,method)=>{
  if(method==='reality_read_final_loop_technical_ci_observation_v1')
   return ++n===1?{status:'RECOVERY_TECHNICAL_CI_NOT_DURABLY_OBSERVED'}:
    {...read,observation_receipt_sha256:sha('0')};
  return {status:'RECOVERY_TECHNICAL_CI_OBSERVATION_ATOMICALLY_RECORDED',
   contract_id:sha('a'),obligation_id:work,github_artifact_digest:sha('b'),
   observation_receipt_sha256:sha('d'),original_job_completed:false,
   execution_authorized:false,business_original_red_verified:false};
 }});
 assert.equal(r.status,'RECOVERY_TECH_CI_POSTWRITE_READBACK_MISMATCH');
 assert.equal(r.technical_observation_recorded,false);
 assert.equal(r.original_job_completed,false);
});

test('canonical terminal engineering evidence returns through Universe only after exact ledger and event readback',async()=>{
 const ev=run.slice(0,-1)+'1', post=run.slice(0,-1)+'2', checkpoint=run.slice(0,-1)+'3';
 const updated=sha('9'), old=sha('8'), receipt=sha('7');
 const env2={...env,REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:project,
  REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',VERCEL_GIT_COMMIT_SHA:release};
 const d={kind:'RESUME',event_id:ev,shift_id:shift,owner_id:owner,release_sha:release};
 const flags={original_job_completed:false,execution_authorized:false,installation_authorized:false,production_changed:false,
  previous_attempt_budget_preserved:true,new_attempt_authorized:false,replay_authorized:false};
 const c={status:'TERMINAL_TECHNICAL_CONTEXT_VERIFIED_READ_ONLY',...flags,read_only:true,owner_id:owner,
  shift_id:shift,event_id:ev,original_work_id:work,source_ref:source,continuity_root_id:root,
  continuity_head_sha256:old,continuity_revision:3,frozen_source_head_sha:head,review_receipt_sha256:sha('6'),
  qualifier_receipt_sha256:sha('5'),review_worker_run_id:post,investigation_worker_run_id:checkpoint,
  terminal_history:{remaining_attempts:0,maintenance_id:p.maintenance_id,independent_diagnostic_receipt_sha256:p.existing_diagnostic_receipt_sha256}};
 const proof={...p,...flags,status:'RECOVERY_TERMINAL_TECHNICAL_CI_ATTESTED_BUDGET_UNCHANGED',
  contract_id:null,qualifier_receipt_sha256:c.qualifier_receipt_sha256,independent_ci_provider_observation:true,
  repeat_prior_ci_dispatch_permitted:false};
 const success={status:'TERMINAL_TECHNICAL_EVIDENCE_RETURNED_ORIGINAL_OPEN',...flags,event_id:post,
  checkout_receipt_id:checkpoint,checkpoint_receipt_id:checkpoint,observation_receipt_sha256:receipt,original_work_id:work,
  continuity_head_sha256:updated,revision:4,technical_observation_recorded:true,original_business_red_verified:false};
 const stored={...flags,status:'EXACT_TERMINAL_TECHNICAL_CI_RETURN_INDEPENDENTLY_READ',wake_event_id:ev,
  owner_id:owner,shift_id:shift,original_work_id:work,source_ref:source,continuity_root_id:root,
  continuity_head_sha256:updated,continuity_revision:4,technical_evidence_only:true,original_business_red_verified:false,
  canonical_event_id:post,worker_run_id:run,checkpoint_receipt_id:checkpoint,observation_receipt_sha256:receipt,
  next_action:'INDEPENDENTLY_QUALIFY_BUSINESS_ORIGINAL_AND_CASE_SPECIFIC_RED'};
 const calls=[];
 let guards=0,stale=false,wrongReceipt=false,promoted=false;
 const options={db,env:env2,wake,workerRunId:run,delivery:d,
  claim:{...flags,status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',terminal_technical_evidence_only:true,
   worker_run_id:run,event_id:ev,shift_id:shift},
  fetchImpl:async()=>assert.fail('unexpected external provider call'),
  verifyProvider:async opts=>{calls.push('independent provider');assert.equal(opts.terminalContext,c);
   return promoted?{...proof,original_business_case_red_verified:true}:proof;},
  call:async(_db,method,params)=>{
   calls.push(method);
   if(method==='reality_read_final_loop_terminal_technical_context_v1')return c;
   if(method==='reality_read_owner_internal_maintenance_v1'){
    const item={owner_id:owner,source_ref:source,origin_incident_id:p.maintenance_id,origin_shift_id:checkpoint,
     independent_review_receipt_sha256:c.review_receipt_sha256,independent_failure_baseline_receipt_sha256:sha('1'),
     signed_executor_state:'COMPLETED',signed_executor_action:'RUN_CASE_SPECIFIC_INDEPENDENT_MAINTENANCE_CI_RED',
     ci_dispatch_receipt_sha256:sha('2'),ci_independent_diagnostic_receipt_sha256:p.existing_diagnostic_receipt_sha256,
     frozen_reproduction_verified:false,independent_frozen_test_receipt_sha256:null,original_customer_job_completed:false,
     installation_authorized_by_read:false,external_action_authorized_by_read:false,production_changed:false};
    return {status:'OWNER_VERIFIED_INTERNAL_MAINTENANCE_READ_ONLY',owner_id:owner,read_only:true,production_changed:false,
     count:1,items:[item],active_maintenance_warrant:{status:'VERIFIED_ACTIVE_OWNER_MAINTENANCE_WARRANT_SCOPE',
      shift_id:shift,state:'ACTIVE',mode:'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS',
      source_scope:[{source_ref:source,maintenance_id:p.maintenance_id,origin_shift_id:checkpoint,
       independent_review_receipt_sha256:c.review_receipt_sha256}]}};
   }
   if(method==='reality_read_final_loop_shared_continuity_guard_v1'){
    const revision=++guards===1?(stale?2:3):4;
    return {status:'FINAL_LOOP_SHARED_CONTINUITY_CHECKED',owner_id:owner,shift_id:shift,continuity_root_id:root,
     continuity_head_sha256:revision===4?updated:old,revision,execution_authorized:false,
     obligations:[{original_work_id:work,source_ref:source,continuity_identity_verified:true,
      qualifier_digest_verified:true,source_proof_verified:true,independent_original_outcome_verified:false}]};
   }
   if(method==='reality_record_final_loop_technical_ci_observation_v1'){assert.equal(params.p_proof,proof);return success;}
   assert.equal(method,'reality_read_exact_terminal_technical_ci_return_v1');
   assert.deepEqual(params,{p_wake_event:ev,p_worker_run:run,p_canonical_event:post,p_checkpoint_receipt:checkpoint,p_observation_sha256:receipt});
   return wrongReceipt?{...stored,original_work_id:'work:'+'f'.repeat(32)}:stored;
  }};
 assert.equal((await Universe.returnClaimedTerminalTechnicalEvidence({...options,claim:{...options.claim,event_id:post}})).body.reason,
  'EXACT_TERMINAL_TECHNICAL_WAKE_UNVERIFIED');
 assert.deepEqual(calls,[]);
 stale=true;
 assert.equal((await Universe.returnClaimedTerminalTechnicalEvidence(options)).body.reason,
  'TERMINAL_TECHNICAL_CONTINUITY_SCOPE_UNVERIFIED');
 assert.equal(calls.includes('independent provider'),false);
 stale=false;guards=0;calls.length=0;promoted=true;
 assert.equal((await Universe.returnClaimedTerminalTechnicalEvidence(options)).safeResult,'TERMINAL_TECHNICAL_EVIDENCE_UNVERIFIED');
 assert.equal(calls.includes('reality_record_final_loop_technical_ci_observation_v1'),false);
 promoted=false;guards=0;calls.length=0;wrongReceipt=true;
 const wrong=await Universe.returnClaimedTerminalTechnicalEvidence(options);
 assert.equal(wrong.safeResult,'TERMINAL_TECHNICAL_EVIDENCE_UNVERIFIED');
 assert.equal(wrong.body.continuity_return.status,'TERMINAL_TECHNICAL_RECEIPT_INDEPENDENT_READBACK_MISMATCH_NO_REPLAY');
 assert.equal(calls.filter(k=>k==='reality_record_final_loop_technical_ci_observation_v1').length,1);
 wrongReceipt=false;guards=0;calls.length=0;
 const result=await Universe.returnClaimedTerminalTechnicalEvidence(options);
 assert.equal(result.safeResult,'TERMINAL_TECHNICAL_EVIDENCE_RETURNED_ORIGINAL_OPEN');
 assert.equal(result.body.continuity_return.exact_technical_return_receipt,stored);
 assert.equal(result.body.operational_trigger_signal.input.scope.original_work_id,work);
 assert.equal(result.body.operational_trigger_signal.input.scope.continuity_root_id,root);
 assert.equal(result.body.operational_trigger_signal.output.parent_packet_id,result.body.operational_trigger_signal.input.signal.packet_id);
 assert.equal(result.body.next_signed_wake_required,true);
 assert.equal(result.body.learning_verified,false);
 assert.equal(result.body.original_business_red_verified,false);
 assert.equal(result.body.original_job_completed,false);
 assert.equal(result.body.final_loop_governed_engineering.status,'ENGINEERING_TECHNICAL_EVIDENCE_VERIFIED_BUSINESS_ORIGINAL_OPEN');
});
