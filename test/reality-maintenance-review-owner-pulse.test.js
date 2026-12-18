import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Universe} from '../src/reality-universe-interface-v1.js';
const worker=readFileSync(new URL('../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');

test('the same owner shift pulse reports a verified historical review without claiming installation or settlement',()=>{
 const owner='11111111-1111-4111-8111-111111111111',shift='22222222-2222-4222-8222-222222222222';
 const event='33333333-3333-4333-8333-333333333333',run='44444444-4444-4444-8444-444444444444';
 const digest='sha256:'+'1'.repeat(64),original='work:'+'4'.repeat(32);
 const scope={owner_id:owner,shift_id:shift,original_work_id:original,source_ref:'issue:fixture',investigation_receipt_sha256:digest};
 const falseFlags={execution_authorized:false,installation_authorized:false,original_job_completed:false,production_changed:false};
 const claim={...scope,...falseFlags,status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',event_id:event,worker_run_id:run,
  pinned_builder_review_only:true,maintenance_diagnostic_review:true,independent_review_only:true};
 const delivery={owner_id:owner,shift_id:shift,event_id:event};
 const review={...scope,...falseFlags,status:'PINNED_HISTORICAL_SOURCE_REOBSERVED',review_event_id:event,review_worker_run_id:run,
  independent_review_receipt_sha256:digest,independent_review_receipt_recorded:true,historical_source_verified:true,
  current_execution_target_qualified:false,replay_authorized:false};
 const result=Universe.projectClaimedInvestigationReviewReturn({claim,delivery,review});
 assert.equal(result.safeResult,'PINNED_HISTORICAL_SOURCE_REOBSERVED');
 assert.deepEqual(result.body.maintenance_review_progress,{
  stage:'HISTORICAL_SOURCE_REVIEWED_CURRENT_SOURCE_PENDING',original_work_id:original,shift_id:shift,
  review_receipt_sha256:digest,next_qualified_action:'VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW',
  current_source_checked:false,installation_authorized:false,original_job_completed:false,execution_authorized:false
 });
 assert.match(worker,/hasVerifiedEvidenceCapabilityOutcome[\s\S]*?p_status:'WAKE_COMPLETED',p_safe_result:outcome.safeResult/);
 for(const bad of [{original_work_id:'work:'+'0'.repeat(32)},{installation_authorized:true},{original_job_completed:true}]){
  const rejected=Universe.projectClaimedInvestigationReviewReturn({claim,delivery,review:{...review,...bad}});
  assert.equal(rejected.safeResult,'PINNED_REVIEW_RECEIPT_SCOPE_UNVERIFIED_NO_REPLAY');
  assert.equal(rejected.body.maintenance_review_progress,undefined);
 }
});

test('only the independent original-settlement path closes the original; a review or installation cannot substitute',()=>{
 const check=Universe.isVerifiedOriginalDeliveryWakeResult;
 assert.equal(check({status:'PINNED_HISTORICAL_SOURCE_REOBSERVED',production_changed:false,
  original_job_completed:true,continuity_return_committed:true}),false);
 assert.equal(check({status:'GENERAL_ORIGINAL_EXACT_SOURCE_INSTALLED_AWAITING_INDEPENDENT_SETTLEMENT',production_changed:false,
  source_installed:true,original_job_completed:true}),false);
 const final={status:'EXACT_GENERAL_ORIGINAL_RETURN_COMMITTED',production_changed:false,
  original_job_completed:true,continuity_return_committed:true};
 assert.equal(check(final),true);
 assert.equal(check({...final,continuity_return_committed:false}),false);
 assert.match(worker,/Universe\.verifySignedOriginalWorkerContinuityReturn\(/);
});
