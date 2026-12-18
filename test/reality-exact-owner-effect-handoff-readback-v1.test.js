import test from 'node:test';
import assert from 'node:assert/strict';
import {qualifyOwnerEffectHandoffReadback} from '../api/reality/personal-exact-business-effect-approval.js';

const uuid=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const hash=c=>'sha256:'+c.repeat(64);
const expected={owner:uuid(1),packetId:uuid(2),requestId:uuid(3),proposalFingerprint:hash('a')};
const confirm={status:'OWNER_EXACT_BUSINESS_EFFECT_RECEIPT_READBACK',owner_id:expected.owner,
 packet_id:expected.packetId,approval_request_id:expected.requestId,proposal_fingerprint:expected.proposalFingerprint,
 approval_receipt_sha256:hash('b'),original_work_id:'work:'+'a'.repeat(32),shift_id:uuid(4),
 authority_state:'APPROVED_ONE_USE_NOT_EXECUTED',approval_verified:true,effect_reserved:false,
 read_only:true,execution_authorized_by_read:false,provider_effect_performed:false,
 original_job_completed:false,production_changed:false};
const receipt={approval_receipt_sha256:hash('b')};

test('a lost reply can recover only the original owner approval, not a sibling or substitute',()=>{
 const h=qualifyOwnerEffectHandoffReadback(confirm,receipt,expected);
 assert.equal(h.approval_receipt_sha256,receipt.approval_receipt_sha256);
 assert.equal(h.execution_started,false);
 for(const change of [{packet_id:uuid(5)},{owner_id:uuid(5)},{approval_request_id:uuid(5)},
  {proposal_fingerprint:hash('c')},{approval_receipt_sha256:hash('d')},{approval_verified:false}]){
  assert.equal(qualifyOwnerEffectHandoffReadback({...confirm,...change},receipt,expected),null);
 }
 assert.equal(qualifyOwnerEffectHandoffReadback(confirm,{...receipt,original_work_id:'work:'+'c'.repeat(32)},expected),null);
});

test('a reservation that already exists is read back for reconciliation only',()=>{
 const h=qualifyOwnerEffectHandoffReadback({...confirm,authority_state:'PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY',
  effect_reserved:true},receipt,expected);
 assert.equal(h.effect_reserved,true);
 assert.equal(h.next_action,'RECONCILE_EXACT_EXISTING_RESERVATION_NO_REPLAY');
 assert.equal(h.provider_effect_performed,false);
});

import {EXACT_BUSINESS_EFFECT_RELEASE,validExactBusinessEffectReleaseScope,qualifiedWorkerRuntime}
 from '../src/reality-signed-worker-capability-delivery-v1.js';

test('exact effect release requires pinned independent CI and remains read-only',()=>{
 const scope={capability_key:EXACT_BUSINESS_EFFECT_RELEASE,shift_id:uuid(4),business_effect_packet_id:uuid(2),
  business_effect_event_id:uuid(6),business_effect_approval_receipt_sha256:hash('b'),source_epoch_fingerprint:'c'.repeat(64),
  business_effect_preflight_only:true,independent_business_effect_delivery_ci_verified:true,
  business_effect_delivery_ci_run_id:22,gateway_ci_run_id:21,child_execution_enabled:false,parent_delivery_enabled:false,
  production_changed:false};
 assert.equal(validExactBusinessEffectReleaseScope(scope),true);
 assert.equal(qualifiedWorkerRuntime({environment:'ISOLATED_PREVIEW',capability_key:EXACT_BUSINESS_EFFECT_RELEASE,
  isolated_database_independently_verified:true}),false);
 for(const change of [{business_effect_delivery_ci_run_id:21},{business_effect_event_id:scope.shift_id},
  {business_effect_packet_id:null},{independent_business_effect_delivery_ci_verified:false},
  {parent_delivery_enabled:true},{diagnostic_only:true},{additional_source_authority:'EXACT_SOURCE_ADMISSION_ONLY'}]){
  assert.equal(validExactBusinessEffectReleaseScope({...scope,...change}),false);
 }
});
