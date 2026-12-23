import test from 'node:test';
import {createHash} from 'node:crypto';
import {readFile} from 'node:fs/promises';
import assert from 'node:assert/strict';
import {stimulateStandaloneUniverse} from '../src/reality-governed-auto-trigger-v1.0.js';
const proof=JSON.parse(await readFile(process.env.REALITY_VERIFIER_FIXTURE_OUT,'utf8'));
const owner=proof.observation.owner_id;
const futureTime=Date.parse(proof.verification.known_at)+600000;
const known=new Date(futureTime).toISOString();
const sha=c=>'sha256:'+c.repeat(64);
const delivery={event_id:'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',owner_id:owner,kind:'EXTERNAL_BUSINESS_OBSERVATION',
 source_ref:'provider:reality-release:fixture-later-unfamiliar',evidence_receipt_sha256:sha('a')};
const lease={...delivery,claim_id:'cccccccc-cccc-4ccc-8ccc-cccccccccccc',read_only:true,execution_authorized:false,
 external_actions_authorized:false,installation_authorized:false,production_changed:false};
function subsequentInquiry(experience){
 let receipt,reads=0,calls=0;
 const args={delivery,now:()=>futureTime+1000,
 async claimExact(x){assert.deepEqual(x,delivery);return receipt??{...lease,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
  scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true};},
 async readExact(){
  reads++;
  return {...lease,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
   observations:[{owner_id:owner,source_read_authorized:true,source_ref:delivery.source_ref,
    observation_receipt_sha256:delivery.evidence_receipt_sha256,evidence_basis_sha256:sha('c'),
    known_at:known,observation:'A different release passed a readiness check; its own independent acceptance result is unknown.'}],
   external_experiences:experience?[experience]:[]};
 },
 async review({evidence}){
  calls++;
  const previous=evidence.slice(1).map(x=>JSON.parse(x.observation)).find(x=>x.verification_receipt_sha256===proof.verification.receipt_sha256);
  if(previous){
   assert.equal(previous.disposition,'DISPROVEN');
   assert.equal(previous.current_applicability_verified,false);
   assert.equal(previous.causal_explanation_verified,false);
  }
  return {mode:'defer',next_step:'',evidence_ids:previous?['evidence_1','evidence_2']:['evidence_1'],
   reason:previous?'The prior false acceptance claim makes independent approval evidence material for the later release.':
    'Readiness was observed; independent acceptance for this release is not yet established.'};
 },
 async recordExact(s){return receipt={...s,...lease,model_inquiry_authorized:false,
  status:'UNIVERSE_WAKE_DECISION_RECORDED',decision_receipt_sha256:sha('e')};}};
 return {args,read:()=>({receipt,reads,calls})};
}
test('the real native verifier projection reaches a later unfamiliar inquiry without becoming authority',async()=>{
 assert.equal(proof.verification.disposition,'DISPROVEN');
 assert.notEqual(proof.observation.observation_id,delivery.event_id);
 const present=subsequentInquiry(proof),control=subsequentInquiry(null);
 for(const c of [present,control]){
  const start=await stimulateStandaloneUniverse(c.args);
  assert.equal(start.status,'UNIVERSE_WAKE_DECISION_RECORDED');
  assert.equal(start.execution_authorized,false);
  const replay=await stimulateStandaloneUniverse(c.args);
  assert.equal(replay.recovered,true);
  assert.equal(c.read().calls,1);
 }
 assert.notEqual(present.read().receipt.decision.reason,control.read().receipt.decision.reason);
 assert.deepEqual(present.read().receipt.decision.evidence_ids,['evidence_1','evidence_2']);
 assert.deepEqual(control.read().receipt.decision.evidence_ids,['evidence_1']);
});

test('reasoning records paired Cleaner receipts, but withheld review releases no decision',async()=>{
 const pass=subsequentInquiry(proof);
 const r=await stimulateStandaloneUniverse(pass.args);
 assert.equal(r.status,'UNIVERSE_WAKE_DECISION_RECORDED');
 const {receipt}=pass.read();
 assert.match(receipt.advisory_signal.intake_packet,/^rsp:[0-9a-f]{32}$/);
 assert.match(receipt.advisory_signal.output_packet,/^rsp:[0-9a-f]{32}$/);
 assert.notEqual(receipt.advisory_signal.intake_packet,receipt.advisory_signal.output_packet);
 for(const field of ['intake_transformation','output_transformation'])
  assert.match(receipt.advisory_signal[field],/^tr:[0-9a-f]{32}$/);
 assert.equal(receipt.advisory_signal.output_sha256,'sha256:'+createHash('sha256')
  .update(JSON.stringify(JSON.stringify(receipt.decision))).digest('hex'));
 const withheld=subsequentInquiry(proof);
 const x=await stimulateStandaloneUniverse({...withheld.args,reviewDraft:async()=>({status:'UNCERTAIN'})});
 assert.equal(x.status,'UNIVERSE_DRAFT_REVIEW_UNCERTAIN');
 assert.equal(withheld.read().receipt,undefined);
 assert.equal(withheld.read().calls,1);
});
