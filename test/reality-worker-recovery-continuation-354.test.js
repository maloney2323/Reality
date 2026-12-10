import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const sql=readFileSync(new URL(
 '../supabase/migrations/20261119134500_reconcile_signed_worker_recovery_5min_v1.sql',
 import.meta.url),'utf8');
const worker=readFileSync(new URL(
 '../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');

test('existing bounded scheduler retained and trusted baseline drift is fenced',()=>{
 assert.match(sql,/schedule='\*\/5 \* \* \* \*'/);
 assert.match(sql,/REALITY_RECOVERY_SCHEDULE_DRIFT_FAIL_CLOSED/);
 assert.match(sql,/REALITY_RECOVERY_FUNCTION_DRIFT_FAIL_CLOSED/);
 assert.doesNotMatch(sql,/cron\.alter_job|cron\.schedule\(|net\.http_post\(/);
});
test('recovery health needs post-assignment model plan and signed worker proof',()=>{
 assert.match(sql,/v\.assigned_at is null/);
 assert.match(sql,/a\.status='COMPLETED'/);
 assert.match(sql,/a\.worker_stage='WORKER_RESPONSE_PUBLICATION'/);
 assert.match(sql,/a\.started_at>v\.assigned_at/);
 assert.match(sql,/pulse\.owner_id=v\.owner_id/);
 assert.match(sql,/sh\.authorized_at is not null/);
 assert.match(sql,/pulse\.last_worker_completed_at>v\.assigned_at/);
 assert.match(sql,/if not found then continue;end if;/);
});
test('separate current cron verification and other employee inquiry stay read-only',()=>{
 assert.match(sql,/if successes<3/);
 assert.match(sql,/d\.status='failed'/);
 assert.match(sql,/d\.runid>v\.last_failed_runid/);
 assert.match(sql,/t\.finished_at>v\.assigned_at/);
 assert.match(sql,/inquiry_is_generic_worker_health_not_incident_diagnosis/);
 assert.match(sql,/current_missing_capability_verified',false/);
 assert.match(sql,/independent_employee_review_conclusion_claimed',false/);
 assert.match(sql,/EXTERNALLY_CORRECTED_NOT_SELF_REPAIRED/);
 assert.match(sql,/CONTINUITY_INDEPENDENTLY_VERIFIED_NO_SELF_REPAIR_CLAIM/);
 assert.doesNotMatch(sql,/insert into reality_internal\.governed_employee_shifts_v1/i);
});
test('active-shift worker delegates the signed investigation to Universe; Universe reads back that exact receipt',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 assert.match(worker,/return Universe\.runClaimedSuspensionInvestigation\(\{db,claim:claimedEvidenceReceipt,/);
 assert.match(worker,/return Universe\.runClaimedSavedBuilderSourceTriage\(\{db,claim:claimedEvidenceReceipt,/);
 assert.doesNotMatch(worker,/reality_observe_final_loop_suspension_investigation_v1|mode:'saved_builder_source_triage'/);
 const shift='11111111-1111-4111-8111-111111111111',owner='22222222-2222-4222-8222-222222222222';
 const event='33333333-3333-4333-8333-333333333333',run='44444444-4444-4444-8444-444444444444';
 const incident='55555555-5555-4555-8555-555555555555';
 const sha='a'.repeat(40),receipt='sha256:'+'b'.repeat(64);
 const flags={execution_authorized:false,original_job_completed:false,installation_authorized:false,
  replay_authorized:false,production_changed:false,new_attempt_authorized:false};
 const delivery={kind:'RESUME',event_id:event,owner_id:owner,shift_id:shift,release_sha:sha};
 const claim={status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',investigation_only:true,
  event_id:event,owner_id:owner,shift_id:shift,worker_run_id:run,...flags};
 const release={status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:run,
  shift_id:shift,release_sha:sha,original_job_completed:false,production_changed:false};
 const calls=[];
 const input={db:{},delivery,claim,release,workerRunId:run,
  investigate:async opts=>{
   calls.push('investigate');assert.equal(opts.suspensionEventId,event);
   assert.equal(opts.shiftId,shift);assert.equal(opts.workerRunId,run);
   return {status:'SHIFT_CONTINUITY_INVESTIGATION_RECORDED',incident_id:incident,investigation_receipt_sha256:receipt};
  },
  call:async(_db,rpc,args)=>{
   calls.push('verify');assert.equal(rpc,'reality_observe_final_loop_suspension_investigation_v1');
   assert.deepEqual(args,{p_shift_id:shift,p_event_id:event,p_worker_run_id:run,p_incident_id:incident,p_receipt_sha256:receipt});
   return {status:'SUSPENSION_INVESTIGATION_RECEIPT_INDEPENDENTLY_READ_BACK',event_id:event,worker_run_id:run,
    incident_id:incident,investigation_receipt_sha256:receipt,previous_attempt_budget_preserved:true,...flags};
  }};
 for(const wrong of [{claim:{...claim,worker_run_id:incident}},{release:{...release,release_sha:'c'.repeat(40)}}]){
  await assert.rejects(Universe.runClaimedSuspensionInvestigation({...input,...wrong}),/UNVERIFIED|DURABLY_CLAIMED/);
 }
 assert.deepEqual(calls,[]);
 const result=await Universe.runClaimedSuspensionInvestigation(input);
 assert.equal(result.safeResult,'SUSPENSION_INVESTIGATION_RECEIPT_INDEPENDENTLY_READ_BACK');
 assert.equal(result.body.observation.original_job_completed,false);
 assert.deepEqual(calls,['investigate','verify']);
 const unverified=await Universe.runClaimedSuspensionInvestigation({...input,call:async()=>({...flags,
  status:'SUSPENSION_INVESTIGATION_RECEIPT_INDEPENDENTLY_READ_BACK',event_id:event,worker_run_id:run,
  incident_id:incident,investigation_receipt_sha256:'sha256:'+'f'.repeat(64),previous_attempt_budget_preserved:true})});
 assert.equal(unverified.safeResult,'SUSPENSION_INVESTIGATION_OUTCOME_UNVERIFIED');
});

test('Universe sends only the saved builder failure and rejects a mismatched broker receipt',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const shift='11111111-1111-4111-8111-111111111111',owner='22222222-2222-4222-8222-222222222222';
 const event='33333333-3333-4333-8333-333333333333',run='44444444-4444-4444-8444-444444444444';
 const incident='55555555-5555-4555-8555-555555555555',prior='66666666-6666-4666-8666-666666666666';
 const maintenance='77777777-7777-4777-8777-777777777777';
 const sha='a'.repeat(40),oldSha='c'.repeat(40),receipt='sha256:'+'b'.repeat(64);
 const flags={execution_authorized:false,original_job_completed:false,installation_authorized:false,
  replay_authorized:false,production_changed:false,source_read_authorized:false};
 const delivery={kind:'DIAGNOSTIC',event_id:event,owner_id:owner,shift_id:shift,release_sha:sha};
 const claim={status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',builder_failure_triage_only:true,
  event_id:event,owner_id:owner,shift_id:shift,worker_run_id:run,...flags,builder_failure_triage_scope:{
   schema:'reality-saved-signed-builder-failure-for-triage-v1',owner_id:owner,shift_id:shift,event_id:event,
   triage_worker_run_id:run,triage_worker_release_sha:sha,builder_incident_id:incident,maintenance_id:maintenance,
   failed_worker_run_id:prior,failed_worker_release_sha:oldSha,failure_receipt_sha256:receipt,
   source_ref:'https://github.com/maloney2323/Reality/pull/7',read_only:true,investigation_only:true,...flags}};
 const release={status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:run,
  shift_id:shift,release_sha:sha,original_job_completed:false,production_changed:false};
 const db={project:'abcdefghijklmnopqrst',url:'https://abcdefghijklmnopqrst.supabase.co',secretKey:'synthetic-credential-for-unit-test',strictSecrets:true};
 let count=0;
 const invoke=(drift,extra)=>Universe.runClaimedSavedBuilderSourceTriage({db,delivery,claim,release,workerRunId:run,
  fetchImpl:async(url,options)=>{
   count++;assert.equal(url,db.url+'/functions/v1/reality-signed-maintenance-repair-source-broker-v1');
   assert.deepEqual(JSON.parse(options.body),{mode:'saved_builder_source_triage',
    event_id:event,worker_run_id:run,failure_receipt_sha256:receipt});
   return Response.json({status:'SIGNED_BUILDER_SOURCE_TRIAGE_RECEIPT_RECORDED',event_id:event,worker_run_id:run,
    shift_id:shift,maintenance_id:maintenance,failure_receipt_sha256:drift?'sha256:'+'f'.repeat(64):receipt,
    pinned_release_sha:oldSha,receipt_sha256:'sha256:'+'d'.repeat(64),source_read_only:true,reentry_authorized:false,...flags});
  },...extra});
 await assert.rejects(invoke(false,{release:{...release,shift_id:maintenance}}),/UNIVERSE_EXACT_RECOVERY_WITNESS_UNVERIFIED/);
 assert.equal(count,0);
 const ok=await invoke(false);
 assert.equal(ok.safeResult,'SIGNED_BUILDER_SOURCE_TRIAGE_RECEIPT_RECORDED');
 assert.equal(ok.body.reentry_authorized,false);
 assert.equal(ok.body.failure_receipt_sha256,receipt);
 await assert.rejects(invoke(true),/SIGNED_BUILDER_SOURCE_TRIAGE_RECEIPT_UNVERIFIED_NO_REPLAY/);
 assert.equal(count,2);
});

test('Universe, not the executor, interprets independent review and refuses a different original',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 assert.match(worker,/return Universe\.projectClaimedInvestigationReviewReturn\(/);
 assert.doesNotMatch(worker,/PROVIDER_FENCED_SUCCESSOR_QUALIFICATION_REQUIRED/);
 const d={owner_id:'owner',shift_id:'shift',event_id:'review'};
 const flags={execution_authorized:false,new_attempt_authorized:false,replay_authorized:false,
  original_job_completed:false,production_changed:false};
 const next={...flags,owner_id:d.owner_id,shift_id:d.shift_id,review_event_id:d.event_id,
  original_work_id:'work:'+'c'.repeat(32),verified_learning_eligible:false,
  status:'PROVIDER_FENCED_SUCCESSOR_QUALIFICATION_REQUIRED'};
 const review={...flags,status:'SIGNED_PROVIDER_EVIDENCE_ARCHIVED_NOT_QUALIFIED',
  review_event_id:d.event_id,original_work_id:next.original_work_id,historical_provider_signatures_verified:true,
  provider_outcome_verified:false,provider_decision:{final_loop_transition:next}};
 const exact=Universe.projectClaimedInvestigationReviewReturn({delivery:d,claim:{},review});
 assert.equal(exact.safeResult,next.status);
 assert.equal(exact.body.final_loop_next_qualification.execution_authorized,false);
 const different=Universe.projectClaimedInvestigationReviewReturn({delivery:d,claim:{},review:{
  ...review,provider_decision:{final_loop_transition:{...next,original_work_id:'work:'+'d'.repeat(32)}}}});
 assert.equal(different.safeResult,'SIGNED_PROVIDER_REVIEW_EVIDENCE_ARCHIVED_ORIGINAL_OPEN');
 assert.equal(different.body.final_loop_next_qualification,undefined);
});
