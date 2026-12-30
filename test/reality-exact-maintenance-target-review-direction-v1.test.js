import test from 'node:test';
import assert from 'node:assert/strict';
import {selectExactMaintenanceTargetReviewDirection as select,exactMaintenanceTargetReviewerDirection as validate,
 MAINTENANCE_TARGET_REVIEW_RELEASE as cap} from '../src/reality-exact-maintenance-target-review-direction-v1.js';
const owner='10000000-0000-4000-8000-000000000001',shift='10000000-0000-4000-8000-000000000002';
const source='https://github.com/maloney2323/Reality/pull/202',work='work:'+'2'.repeat(32),h=x=>'sha256:'+x.repeat(64);
const a={shift_id:shift,maintenance_id:'10000000-0000-4000-8000-000000000003',source_ref:source,
 candidate_commit_sha:'a'.repeat(40),candidate_source_blob_sha:'b'.repeat(40),case_ci_receipt_sha256:h('c'),
 review_receipt_sha256:h('d'),github_artifact_digest:h('e'),install_target_verified:false,
 installation_authorized:false,owner_approval_ready:false,repair_installed:false,original_job_completed:false};
const node={source_ref:source,original_work_id:work,qualifier_receipt_sha256:h('f'),qualifier_digest_verified:true,
 continuity_identity_verified:true,independent_internal_ci_verified:true,internal_maintenance_verifier_receipt_sha256:a.case_ci_receipt_sha256,
 independent_original_outcome_verified:false,original_job_completed:false,execution_authorized:false};
const fixture={ownerId:owner,shiftId:shift,graph:{owner_id:owner,shift_id:shift,
 jobs:[{...node,independent_source_proof_verified:true}]},
 guard:{status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',owner_id:owner,shift_id:shift,handoffs:[node]},
 artifactReadback:{status:'OWNER_VERIFIED_MAINTENANCE_ARTIFACTS_READ_ONLY',owner_id:owner,
 installation_authorized:false,production_changed:false,items:[a],count:1}};
test('qualifies one artifact for the exact open original without granting authority',()=>{
 const r=select(fixture); assert.equal(r.next_qualified_action,cap);
 assert.equal(r.installation_authorized,false); assert.equal(r.execution_authorized,false);
 const scope={...r,owner_id:owner,shift_id:shift};
 assert.equal(validate(scope).artifact_receipt_sha256,a.review_receipt_sha256);
 for(const x of [{owner_id:shift},{shift_id:owner},{diagnostic_only:true},{installation_authorized:true}])
  assert.equal(validate({...scope,...x}),null);
});
test('foreign, changed, already reviewed and ambiguous artifacts fail closed',()=>{
 const choose=(items,extra={})=>select({...fixture,artifactReadback:{...fixture.artifactReadback,items,count:items.length},...extra});
 for(const item of [{...a,case_ci_receipt_sha256:h('1')},{...a,shift_id:owner},{...a,install_target_verified:true}])
  assert.equal(choose([item]),null);
 assert.equal(choose([a,{...a,review_receipt_sha256:h('1')}]),null);
 assert.equal(choose([a],{graph:{...fixture.graph,jobs:[]}}),null);
 assert.equal(choose([a],{guard:{...fixture.guard,handoffs:[{...node,independent_internal_ci_verified:false}]}}),null);
});
