import { createHash } from 'node:crypto';
import assert from 'node:assert/strict';
import test from 'node:test';
import { inspectInternalSignalTransfer } from '../src/reality-governed-fragmented-signal-cleaner-v0.1.js';
import { projectExternalOutcomeExperience } from '../src/reality-learning-chain-v0.1.js';

const at='2026-12-18T15:00:00Z';
const input = {
  source: 'PROVIDER_OBSERVATION', sourceRef: 'inventory:count',
  value: { claim: 'Count may be incomplete', unresolved: true }
};
test('scoped transfer binds the original and inspected output without certifying either', () => {
  const output={disposition:'CONFLICTING', alternatives:['late shipment','count error']};
  const receipt=inspectInternalSignalTransfer({
    inputs:[input],output,outputSource:'OPERATIONAL_CONTINUITY_READBACK',
    outputRef:'verification:count',observedAt:at
  });
  assert.equal(receipt.output.parent_packet_id,receipt.input[0].packet_id);
  assert.equal(receipt.input[0].source_ref,input.sourceRef);
  assert.equal(receipt.output.source_ref,'verification:count');
  assert.notEqual(receipt.output.raw_content_digest,receipt.input[0].raw_content_digest);
  assert.equal(receipt.semantic_accuracy_verified,false);
  assert.equal(receipt.execution_authorized,false);
  assert.equal(input.value.unresolved,true);
  assert.deepEqual(output.alternatives,['late shipment','count error']);
  assert.throws(()=>inspectInternalSignalTransfer({
    inputs:[{...input,source:'USER_MESSAGE'}],output,outputSource:'OPERATIONAL_CONTINUITY_READBACK',
    outputRef:'verification:count',observedAt:at
  }),/INTERNAL_SIGNAL_SCOPE_REQUIRED/);
});

test('the existing verifier-to-learning projection uses the scoped Cleaner and remains evidence-only', () => {
  const ownerId='00000000-0000-4000-8000-000000000001';
  const observation={
    owner_id:ownerId,observation_id:'00000000-0000-4000-8000-000000000002',
    source_ref:'inventory:published-count',receipt_sha256:'sha256:'+'a'.repeat(64),
    claim:'The order was delivered',known_at:at,effective_at:at,source_read_authorized:true
  };
  const verification={
    owner_id:ownerId,verification_id:'00000000-0000-4000-8000-000000000003',
    source_ref:'carrier:delivery-readback',receipt_sha256:'sha256:'+'b'.repeat(64),
    target_observation_id:observation.observation_id,target_receipt_sha256:observation.receipt_sha256,
    target_claim_sha256:'sha256:'+createHash('sha256').update(JSON.stringify(observation.claim)).digest('hex'),
    schema:'reality-independent-external-outcome-readback-v1',source_read_authorized:true,
    read_only:true,execution_authorized:false,standing:'CURRENT_VERIFIED',
    disposition:'DISPROVEN',verified_at:at,known_at:at
  };
  const run=(v)=>projectExternalOutcomeExperience({observation,verification:v,ownerId,asOf:Date.parse(at)});
  const result=run(verification);
  assert.equal(result.externally_reported_claim,observation.claim);
  assert.equal(result.disposition,'DISPROVEN');
  assert.equal(result.verification_receipt_sha256,verification.receipt_sha256);
  assert.equal(result.current_applicability_verified,false);
  assert.equal(result.execution_authorized,false);
  assert.equal(run({...verification,standing:'WITHDRAWN'}),null);
  assert.throws(()=>run({...verification,source_ref:'carrier:\u0000delivery'}),/INTERNAL_SIGNAL_SCOPE_REQUIRED/);
});
