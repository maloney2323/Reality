import test from 'node:test';
import assert from 'node:assert/strict';
import {Universe} from '../src/reality-universe-interface-v1.js';

const uuid=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const hash=c=>'sha256:'+c.repeat(64);
function fixture(){
 const owner_id=uuid(1),shift_id=uuid(2),event_id=uuid(3),workerRunId=uuid(4),release_sha='a'.repeat(40);
 const original_work_id='work:'+'b'.repeat(32), source_ref='https://github.com/maloney2323/Reality/pull/308';
 const scope={schema:'reality-qualified-diagnostic-test-scope-v1',status:'EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED',
  next_action:'QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC',
  owner_id,shift_id,original_work_id,source_ref,maintenance_id:uuid(5),review_worker_run_id:uuid(6),
  investigation_receipt_sha256:hash('c'),review_receipt_sha256:hash('d'),read_only:true,
  test_preparation_authorized:true,local_read_only_test_authorized:true,
  ci_provider_dispatch_authorized:false,external_publication_authorized:false,execution_authorized:false,
  installation_authorized:false,business_execution_authorized:false,original_job_completed:false,
  production_changed:false,replay_authorized:false,root_cause_verified:false,frozen_red_verified:false};
 return {workerRunId,delivery:{kind:'DIAGNOSTIC',owner_id,shift_id,event_id,release_sha},
  env:{VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_SHA:release_sha,
   REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'REQUALIFY_EXISTING_CONTINUITY_SOURCE'},
  claim:{status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',diagnostic_test_preparation_only:true,worker_run_id:workerRunId,
   owner_id,shift_id,event_id,original_work_id,source_ref,diagnostic_test_scope:scope,
   execution_authorized:false,installation_authorized:false,original_job_completed:false,production_changed:false,replay_authorized:false},
  release:{status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:workerRunId,shift_id,release_sha,
   original_job_completed:false,production_changed:false}};
}
function draft({maintenance_id},state='DRAFT'){
 return {status:'SIGNED_FROZEN_TEST_BUILD_RESULT_RECORDED',maintenance_id,draft_state:state,receipt_sha256:hash('e'),
  independent_ci_verified:false,installation_authorized:false,original_job_completed:false,production_changed:false};
}
test('Universe passes the exact reviewed obligation to the existing preparation adapter; neither RED nor execution is granted',async()=>{
 const f=fixture();const r=await Universe.prepareClaimedDiagnosticFrozenTest({...f,generate:async input=>{
  assert.equal(input.expectedDiagnosticScope,f.claim.diagnostic_test_scope);
  assert.equal(input.workerRunId,f.workerRunId);
  return draft(input.expectedDiagnosticScope);
 }});
 assert.equal(r.status,'DIAGNOSTIC_TEST_PREPARATION_RECORDED_ORIGINAL_OPEN');
 assert.equal(r.independent_ci_verified,false);
 assert.equal(r.execution_authorized,false);
 assert.equal(r.original_job_completed,false);
});
test('Universe refuses historical observation alone, cross-obligation evidence, replay and expanded authority before calling the builder',async()=>{
 for(const mutate of [
  f=>{f.claim.diagnostic_test_scope=null;f.claim.source_check_scope={receipt_sha256:hash('c')};},
  f=>{f.claim.diagnostic_test_scope.original_work_id='work:'+'c'.repeat(32);},
  f=>{f.claim.diagnostic_test_scope.source_ref+='9';},
  f=>{f.claim.diagnostic_test_scope.review_worker_run_id=f.workerRunId;},
  f=>{f.release.worker_run_id=uuid(10);},
  f=>{f.claim.replay_authorized=true;},
  f=>{f.claim.diagnostic_test_scope.ci_provider_dispatch_authorized=true;},
  f=>{f.claim.diagnostic_test_scope.frozen_red_verified=true;}
 ]){
  const f=fixture(); mutate(f);
  const r=await Universe.prepareClaimedDiagnosticFrozenTest({...f,generate:async()=>assert.fail('builder must not run')});
  assert.equal(r.status,'DIAGNOSTIC_TEST_PREPARATION_UNVERIFIED');
 }
});
test('only a matching recorded builder failure reaches the existing bounded recovery adapter',async()=>{
 const f=fixture();
 const r=await Universe.prepareClaimedDiagnosticFrozenTest({...f,generate:async x=>draft(x.expectedDiagnosticScope,'INSUFFICIENT_EVIDENCE'),
  requestBuilderRecovery:async x=>{
   assert.equal(x.maintenanceId,f.claim.diagnostic_test_scope.maintenance_id);
   assert.equal(x.failureReceiptSha256,hash('e'));
   return {status:'SIMULATED_EXACT_BUILDER_FAILURE_RECOVERY'};
  }});
 assert.equal(r.builder_recovery.status,'SIMULATED_EXACT_BUILDER_FAILURE_RECOVERY');
 for (const override of [{maintenance_id:uuid(33)},{installation_authorized:true},{receipt_sha256:null},
  {original_job_completed:true},{independent_ci_verified:true}]) {
  const bad=await Universe.prepareClaimedDiagnosticFrozenTest({...f,
   generate:async()=>({...draft(f.claim.diagnostic_test_scope,'INSUFFICIENT_EVIDENCE'),...override}),
   requestBuilderRecovery:async()=>assert.fail('mismatched result must not trigger recovery')});
  assert.equal(bad.status,'DIAGNOSTIC_TEST_PREPARATION_UNVERIFIED');
 }
});
