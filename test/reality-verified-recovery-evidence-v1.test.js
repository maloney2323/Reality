import test from 'node:test';
import assert from 'node:assert/strict';
import {projectVerifiedRecoveryTransfer,selectVerifiedRecoveryEvidence} from '../src/reality-learning-chain-v0.1.js';
const sha=c=>'sha256:'+c.repeat(64);
const uuid=n=>'10000000-0000-4000-8000-'+String(n).padStart(12,'0');
const scope={owner_id:uuid(1),shift_id:uuid(2),continuity_root_id:uuid(3),
 continuity_head_sha256:sha('1'),continuity_revision:5,incident_id:uuid(4),
 original_work_id:'work:'+'a'.repeat(32),source_ref:'fixture:current'};
const row={...scope,kind:'VERIFIED_FROZEN_CASE_CORRECTION',original_work_id:'work:'+'b'.repeat(32),
 source_ref:'fixture:past',origin_incident_id:uuid(5),historical_failure_kind:'SOURCE_OBSERVATIONS_DIFFERED',
 failure_baseline_receipt_sha256:sha('2'),independent_review_receipt_sha256:sha('3'),
 source_epoch_receipt_sha256:sha('4'),case_specific_ci_receipt_sha256:sha('5'),
 independent_postinstall_receipt_sha256:sha('6'),frozen_test_blob_sha:'92151ec3512d0699a2ebb0288399be754270cc21',
 signed_case_spec_blob_sha:'d5938e002fbfba8881d79954403478bd6416fc98',corrected_release_sha:'8'.repeat(40),
 installed_commit_sha:'9'.repeat(40),verified_source_blob_sha:'a'.repeat(40),verified_at:'2026-01-01T00:00:00Z',
 causal_scope:'EXACT_FROZEN_FAILURE_REPRODUCED_AND_CORRECTED',
 disposition:'CONSIDER_VERIFIED_CORRECTION_REQUALIFY_CURRENT_CAUSE_NO_REPLAY',root_cause_generalized:false,
 current_applicability_verified:false,original_job_completed:false,execution_authorized:false,replay_authorized:false,
 installation_authorized:false,policy_mutation_authorized:false,production_changed:false};

const revision={status:'PRIOR_SOURCE_BASIS_NO_LONGER_CURRENT',reconsider_source_dependent_conclusions:true,execution_authorized:false};
function evidence(record,revisionEvidence=revision){
 const candidates=projectVerifiedRecoveryTransfer({scope,readback:{...scope,
  status:'VERIFIED_SETTLEMENT_LEARNING_INPUT_READ_ONLY',verified_recovery_learning:[record],
  execution_authorized:false,policy_mutation_authorized:false,capability_improvement_measured:false},
  observedAt:'2026-01-02T00:00:00Z',currentProof:sha('7'),currentHead:'9'.repeat(40),requireSignedCaseSpec:true});
 return selectVerifiedRecoveryEvidence(candidates,revisionEvidence);
}
test('new independently verified outcomes can inform inquiry without a developer supplying the lesson',()=>{
 const unfamiliar={...row,historical_failure_kind:'FIXTURE_WRONG_RECEIPT_ORDER',
  frozen_test_blob_sha:'e'.repeat(40),signed_case_spec_blob_sha:'f'.repeat(40)};
 const rows=evidence(unfamiliar);
 assert.equal(rows.length,1);
 assert.deepEqual(rows[0],{
  candidate_id:rows[0].candidate_id,historical_failure_kind:'FIXTURE_WRONG_RECEIPT_ORDER',
  historical_verified_at:row.verified_at,historical_outcome:'EXACT_FAILURE_AND_CORRECTION_INDEPENDENTLY_VERIFIED',
  current_artifact_matches_verified_historical_install:true,current_applicability_verified:false,
  current_root_cause_verified:false,execution_authorized:false,replay_authorized:false});
 const legacy=evidence(row)[0];
 assert.equal(legacy.historical_outcome,rows[0].historical_outcome);
 assert.equal(Object.hasOwn(legacy,'finding'),false);
 assert.equal(Object.hasOwn(legacy,'verified_test_finding'),false);
});
test('unknown current applicability never becomes permission, proof, or a reason to investigate an unchanged source',()=>{
 for(const r of [{...row,owner_id:uuid(7)},{...row,original_work_id:scope.original_work_id},
  {...row,signed_case_spec_blob_sha:undefined},{...row,independent_postinstall_receipt_sha256:null},{...row,verified_at:'2026-01-03T00:00:00Z'},
  {...row,execution_authorized:true}])assert.deepEqual(evidence(r),[]);
 assert.deepEqual(evidence(row,null),[]);
 assert.deepEqual(evidence(row,{...revision,execution_authorized:true}),[]);
});
