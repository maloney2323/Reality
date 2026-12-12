import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Universe} from '../src/reality-universe-interface-v1.js';
import {inspectFinalLoopSignedWorkerOperatingLane}
 from '../src/reality-signed-worker-operating-lane-v1.js';
import {requestFinalLoopChildApprovalFromAcceptedOriginal}
 from '../src/reality-final-loop-child-approval-request-v1.js';

const owner='85eeae0b-2988-43c4-b20c-590fb51da70d';
const shift='ee80b4d8-0546-4269-9cfc-7bf6cb2b97ce';
const work='work:315562fe1bd66b30a48bb9be4f1d162a';
const source='https://github.com/maloney2323/Reality/pull/307';
const plan='bc597605-3854-4b9f-ab27-929c567868db';
const packet='18d8224b-cf1b-42af-9dd2-afc822de3395';
const dbProject='hvkfreoagbrphwghjajw';
const hash=c=>'sha256:'+c.repeat(64);
const env={
 VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_SHA:'a'.repeat(40),
 VERCEL_GIT_COMMIT_REF:'feature/final-loop-governed-qualification-handoff-20261123',
 REALITY_FINAL_LOOP_ENGINE_SHADOW_ENABLED:'true',
 REALITY_FINAL_LOOP_PR_SOURCE_PLAN_STAGING_ENABLED:'true',
 REALITY_FINAL_LOOP_CHILD_APPROVAL_PREPARATION_ENABLED:'true',
 REALITY_FINAL_LOOP_SHARED_BENCHMARK_STAGING_ENABLED:'true',
 REALITY_FINAL_LOOP_PR_SOURCE_PLANS_DB_ISOLATED:'false',
 REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:dbProject,
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:dbProject,
 REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID:owner,
 REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID:shift,
 REALITY_FINAL_LOOP_CHILD_EXECUTION_ENABLED:'false',
 REALITY_FINAL_LOOP_PARENT_DELIVERY_ENABLED:'false'
};
const graph={
 status:'UNIFIED_OWNER_JOB_CONTROL_READY',
 owner_id:owner,shift_id:shift,plan_fingerprint:hash('1'),
 jobs:[{source_ref:source,original_work_id:work,
  phase:'BLOCKED',independent_source_proof_verified:true}],
};
const db={strictSecrets:true,project:dbProject};
const preflight={
 status:'FINAL_LOOP_CHILD_GOAL_ACCEPTANCE_PREFLIGHT_READ_ONLY',
 owner_id:owner,shift_id:shift,plan_fingerprint:graph.plan_fingerprint,
 read_only:true,execution_authorized:false,
 plans:[{plan_id:plan,source_ref:source,parent_original_work_id:work,
  source_manifest_sha256:hash('2'),acceptance_contract_sha256:hash('3'),
  verified_signed_source_goal_contract_prepared:true,
  owner_goal_acceptance_pending:true,independent_goal_acceptance_verified:false,
  pending_exact_owner_approval:true}]
};
const prepared={
 status:'FINAL_LOOP_CHILD_EXACT_OWNER_APPROVAL_REQUIRED',
 packet_id:packet,owner_id:owner,shift_id:shift,
 source_ref:source,parent_original_work_id:work,
 source_manifest_sha256:hash('2'),acceptance_contract_sha256:hash('3'),
 proposal_fingerprint:hash('4'),effect_type:'READ_ONLY_INTERNAL_PR_REVIEW',
 owner_approval_granted:false,execution_authorized:false,
 original_job_completed:false
};
const workerRunId='c6e77b46-fc1a-40f5-9049-326c7dc39a16';
const call=async(_db,fn,args)=>{
 if(fn==='reality_read_final_loop_child_approval_preflight_v1'){
  assert.equal(args.p_shift_id,shift);return preflight;
 }
 if(fn==='reality_prepare_final_loop_child_approval_v1'){
  assert.equal(args.p_plan_id,plan);
  assert.equal(args.p_acceptance_contract_sha256,hash('3'));
  assert.equal(args.p_worker_run_id,workerRunId);
  return prepared;
 }
 throw Error('UNEXPECTED_DB_RPC_'+fn);
};
test('signed shared packet lane is configured but NEVER isolated or active',()=>{
 const lane=inspectFinalLoopSignedWorkerOperatingLane({env,dbProject});
 assert.equal(lane.status,'FINAL_LOOP_WORKER_SHARED_OWNER_PACKET_PREPARATION_ONLY');
 assert.equal(lane.owner_packet_preparation_configured,true);
 assert.equal(lane.independent_database_isolation_verified,false);
 assert.equal(lane.worker_execution_authorized,false);
 assert.equal(lane.child_execution_authorized,false);
 assert.equal(lane.scheduled_alias_change_authorized,false);
 assert.equal(lane.release_activation_verified,false);
});
test('same signed original can prepare an EXACT packet without approval or execution',async()=>{
 const r=await requestFinalLoopChildApprovalFromAcceptedOriginal({
  db,env,graph,workerRunId,call,fetchImpl:async()=>{throw Error('No provider call');}
 });
 assert.equal(r.status,'FINAL_LOOP_CHILD_APPROVAL_GATED_BY_EXACT_OWNER_ACTION');
 assert.equal(r.pending_exact_approval_count,1);
 assert.equal(r.approvals[0].packet_id,packet);
 assert.equal(r.approvals[0].source_ref,source);
 assert.equal(r.owner_approval_granted,false);
 assert.equal(r.execution_authorized,false);
 assert.equal(r.original_job_completed,false);
});
test('shared benchmark refuses execution, delivery, foreign owner, foreign project and wrong shift',async()=>{
 for(const modified of [
  {...env,REALITY_FINAL_LOOP_CHILD_EXECUTION_ENABLED:'true'},
  {...env,REALITY_FINAL_LOOP_PARENT_DELIVERY_ENABLED:'true'},
  {...env,REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID:'f'.repeat(36)},
  {...env,REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID:'f'.repeat(36)},
  {...env,REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:'incorrectbenchmarkref'},
  {...env,REALITY_FINAL_LOOP_SHARED_BENCHMARK_STAGING_ENABLED:'false'}
 ]){
  const lane=inspectFinalLoopSignedWorkerOperatingLane({env:modified,dbProject});
  assert.notEqual(lane.status,'FINAL_LOOP_WORKER_SHARED_OWNER_PACKET_PREPARATION_ONLY');
  const r=await requestFinalLoopChildApprovalFromAcceptedOriginal({
   db,env:modified,graph,workerRunId,call,fetchImpl:async()=>{}
  });
  assert.equal(r.status,'FINAL_LOOP_CHILD_APPROVAL_GOVERNED_SCOPE_NOT_ENABLED');
  assert.equal(r.owner_approval_granted,false);
  assert.equal(r.execution_authorized,false);
 }
});

test('the exact signed admission returns an independently observed owner packet without approval or execution',async()=>{
 const code=readFileSync(new URL('../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 const signed=code.slice(code.indexOf('if(claimedSourceAdmission){'),code.indexOf('// A canonical RESUME'));
 assert.match(signed,/await Universe\.returnAdmittedOriginalToExistingQualifier/);
 assert.match(signed,/claim:claimedSourceAdmission,release:witness\.signedWorkerDurableReleaseWake/);
 assert.doesNotMatch(signed,/owner_approval_granted:\s*true/);
 const root='aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa',releaseId='bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb';
 const releaseSha='a'.repeat(40);
 const exactGraph={...graph,installation_authorized:false,production_changed:false,
  jobs:[{...graph.jobs[0],original_kind:'REAL_PR_REVIEW_ORIGINAL',source_proof_sha256:hash('a')}]};
 const view={owner_id:owner,shift_id:shift,shared_continuity_guard:{
  status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',owner_id:owner,shift_id:shift,
  continuity_root_id:root,continuity_head_sha256:hash('c'),revision:2,execution_authorized:false}};
 const claim={status:'EXACT_SOURCE_ADMISSION_EVENT_CLAIMED',capability_key:'ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL',
  event_id:plan,source_plan_id:plan,owner_id:owner,shift_id:shift,source_ref:source,worker_run_id:workerRunId,
  plan_fingerprint:graph.plan_fingerprint,continuity_root_id:root,release_sha:releaseSha,
  source_manifest_sha256:hash('2'),source_head_sha:releaseSha,source_proof_sha256:hash('a'),
  release_claim_id:releaseId,execution_authorized:false};
 const release={status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:workerRunId,
  shift_id:shift,release_claim_id:releaseId,release_sha:releaseSha,release_activated:false,original_job_completed:false};
 const readback={status:'SOURCE_ADMISSION_ORIGINAL_INDEPENDENTLY_REOBSERVED',owner_id:owner,shift_id:shift,
  plan_fingerprint:graph.plan_fingerprint,original_work_id:work,source_plan_id:plan,source_ref:source,
  original_admitted:true,execution_authorized:false};
 const staged={schema:'reality-final-loop-pr-source-plans-readback-v1',status:'FINAL_LOOP_PROPOSED_SOURCE_PLANS_NOT_EXECUTABLE',
  owner_id:owner,shift_id:shift,plan_fingerprint:graph.plan_fingerprint,read_only:true,execution_authorized:false,
  original_job_completed:false,child_originals_admitted:0,plans:[{plan_id:plan,source_ref:source,parent_original_work_id:work,
   parent_source_phase:'BLOCKED',source_head_sha:releaseSha,source_manifest_sha256:hash('2'),
   state:'PROPOSED_SOURCE_PLAN_AWAITING_INDEPENDENT_ADMISSION',file_count:9,proposed_scope_count:2,
   child_originals_admitted:0,owner_acceptance_verified:false,independent_source_review_verified:false}]};
 const common={worker_run_id:workerRunId,new_shift_started:false,owner_approval_granted:false,installation_authorized:false,production_changed:false};
 const invoke=async({existing=false,observed=true,drift=false,claimOver={},releaseOver={}}={})=>{
  let writes=0,reads=0,packets=0;
  const result=await Universe.returnAdmittedOriginalToExistingQualifier({db,workerRunId,readback,
   claim:{...claim,...claimOver},release:{...release,...releaseOver},env,
   operatingLane:inspectFinalLoopSignedWorkerOperatingLane({env,dbProject}),
   registeredActionKeys:['PREPARE_FINAL_LOOP_CHILD_OWNER_PACKET'],readGraph:async()=>exactGraph,
   readCurrentContinuity:async()=>++reads===2&&drift?{...view,shared_continuity_guard:{...view.shared_continuity_guard,revision:3}}:view,
   fetchImpl:async()=>assert.fail('owner packet must not reach provider transport'),
   call:async(_db,rpc,args)=>{
    if(rpc==='reality_reconcile_continuous_qualification_inbox_v1')
     return {...common,status:'CONTINUOUS_QUALIFICATION_INBOX_DURABLY_RECONCILED',new_original_job_admitted:false,execution_authorized:false};
    if(rpc==='reality_reconcile_continuity_qualification_routes_v1')
     return {...common,status:'CONTINUITY_QUALIFICATION_ROUTES_RECONCILED',model_execution_authorized:false,new_original_admitted:false};
    if(rpc==='reality_read_final_loop_pr_source_plans_v1')return staged;
    if(rpc==='reality_read_final_loop_child_approval_preflight_v1'){
     packets++;
     return {...preflight,original_job_completed:false,plans:[{
      ...preflight.plans[0],child_review_automatically_authorized:false,
      ...(existing||(writes&&observed)?{pending_exact_owner_approval:false,existing_exact_owner_packet_pending:true,existing_exact_owner_packet_id:packet}:{})
     }]};
    }
    if(rpc==='reality_prepare_final_loop_child_approval_v1'){
     writes++;assert.deepEqual(args,{p_plan_id:plan,p_acceptance_contract_sha256:hash('3'),p_worker_run_id:workerRunId});
     return prepared;
    }
    assert.fail('Unexpected RPC '+rpc);
   }
  });
  return {result,writes,packets};
 };
 const good=await invoke();
 assert.equal(good.writes,1);assert.equal(good.result.packet_id,packet);
 assert.equal(good.result.status,'SOURCE_ADMISSION_EXISTING_OWNER_PACKET_INDEPENDENTLY_REOBSERVED');
 for(const k of ['owner_approval_granted','execution_authorized','original_job_completed','production_changed'])assert.equal(good.result[k],false);
 const present=await invoke({existing:true});assert.equal(present.writes,0);assert.equal(present.result.packet_id,packet);
 const missing=await invoke({observed:false});assert.equal(missing.writes,1);assert.equal(missing.result.status,'SOURCE_ADMISSION_OWNER_PACKET_READBACK_REQUIRED_NO_REPLAY');
 const stale=await invoke({drift:true});assert.equal(stale.writes,0);assert.equal(stale.result.status,'SOURCE_ADMISSION_OWNER_PACKET_SCOPE_DRIFT_NO_REPLAY');
 for(const invalid of [{claimOver:{capability_key:'REQUALIFY_EXISTING_CONTINUITY_SOURCE'}},
  {claimOver:{source_ref:source+'/other'}},{releaseOver:{release_claim_id:root}},
  {releaseOver:{worker_run_id:root}},{releaseOver:{release_activated:true}}]){
  const no=await invoke(invalid);assert.equal(no.writes,0);assert.equal(no.packets,0);assert.equal(no.result,null);
 }
});


test('owner intent is not a 12-hour lease; live signed capacity and exact acceptance remain required',()=>{
 const sql=readFileSync(new URL('../sql/reality-final-loop-child-transactional-v1.sql',import.meta.url),'utf8');
 const claim=sql.slice(sql.indexOf('CREATE OR REPLACE FUNCTION public.reality_claim_final_loop_child_review_v1('),sql.indexOf('CREATE OR REPLACE FUNCTION public.reality_read_final_loop_child_model_scope_v1('));
 assert.doesNotMatch(sql,/interval '12 hours'/);
 assert.match(claim,/r.started_at>=pg_catalog.clock_timestamp\(\)-interval '10 minutes'/);
 assert.match(claim,/s.closed_at IS NULL/);
 assert.match(claim,/w.state='ACTIVE'/);
 assert.match(claim,/scope.entry->>'source_ref'=a.source_ref/);
 assert.match(claim,/reality_read_final_loop_child_approval_preflight_v1\(p_shift_id\)/);
 assert.match(claim,/FINAL_LOOP_OWNER_ACCEPTANCE_SCOPE_NOT_CURRENT/);
 assert.match(claim,/FOR UPDATE OF a SKIP LOCKED/);
 assert.match(sql,/'signed_worker_observed',v_capacity/);
 assert.doesNotMatch(claim,/cron\.job|cron\.schedule/);
});


test('independent capacity may come from an actual signed worker rather than scheduling',()=>{
 const src=readFileSync(new URL('../src/reality-shift-unified-execution-controller-v1.js',import.meta.url),'utf8');
 assert.match(src,/signed_worker_observed\?\?/);
 const sql=readFileSync(new URL('../sql/reality-final-loop-child-transactional-v1.sql',import.meta.url),'utf8');
 assert.match(sql,/signed_worker_actual_runs_v1/);
 assert.match(sql,/'signed_worker_observed',v_capacity/);
});
