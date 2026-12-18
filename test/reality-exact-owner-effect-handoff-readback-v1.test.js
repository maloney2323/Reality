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
