import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {discoverLearningInUniverse,projectInquiryTemporalRelation,projectStandaloneInquiryHorizons}
 from '../src/reality-universe-cognition-v0.1.js';
import {projectExternalOutcomeExperience} from '../src/reality-learning-chain-v0.1.js';
import {stimulateStandaloneUniverse} from '../src/reality-governed-auto-trigger-v1.0.js';

const before='2026-04-28T08:30:00.000Z', at='2026-04-28T09:00:00.000Z', late='2026-04-28T09:20:00.000Z';
const id=n=>'00000000-0000-0000-0000-'+String(n).padStart(12,'0');
const hash=x=>'sha256:'+createHash('sha256').update(JSON.stringify(x)).digest('hex');
const owner=id(1), observationId=id(2), receipt=hash('storm anchor'), claim='Dock reconciliation was completed.';
const observation={owner_id:owner,source_ref:'provider:warehouse:trial-a',observation_id:observationId,receipt_sha256:receipt,
 known_at:before,claim,source_read_authorized:true};
const verification={owner_id:owner,source_ref:'provider:dispatch:trial-b',schema:'reality-independent-external-outcome-readback-v1',
 verification_id:id(3),target_observation_id:observationId,receipt_sha256:hash('independent'),target_receipt_sha256:receipt,
 target_claim_sha256:hash(claim),verified_at:before,known_at:late,source_read_authorized:true,standing:'CURRENT_VERIFIED',
 disposition:'DISPROVEN',read_only:true,execution_authorized:false};
test('native temporal projection separates occurred verification from learned and unknown verification',()=>{
 const projected=projectExternalOutcomeExperience({observation,verification,ownerId:owner,asOf:Date.parse(late)});
 assert.notEqual(projected,null);
 assert.equal(projectExternalOutcomeExperience({observation,verification,ownerId:owner,asOf:Date.parse(at)}),null);
 const rows=[{id:'evidence_1',observation:JSON.stringify({known_at:at})},
  {id:'evidence_2',observation:JSON.stringify(projected)},
  {id:'evidence_3',observation:JSON.stringify({...projected,verification_known_at:before})},
  {id:'evidence_4',observation:JSON.stringify({...projected,verification_known_at:undefined})}];
 const result=projectStandaloneInquiryHorizons(rows);
 assert.deepEqual(result.past.independently_checked_outcomes.map(x=>x.id),['evidence_3']);
 assert.deepEqual(result.present.independent_checks_after_anchor.map(x=>x.id),['evidence_2']);
 assert.deepEqual(result.present.independent_checks_knowledge_time_unknown.map(x=>x.id),['evidence_4']);
 assert.equal(result.execution_authorized,false);
});
test('delayed queue processing cannot use an experience learned after the inquiry began',async()=>{
 const delivery={owner_id:owner,event_id:id(10),kind:'EXTERNAL_BUSINESS_OBSERVATION',
  source_ref:'provider:inventory:arrival',evidence_receipt_sha256:hash('arrival receipt')};
 const flags={...delivery,read_only:true,execution_authorized:false,installation_authorized:false,
  external_actions_authorized:false,production_changed:false,model_inquiry_authorized:true,claim_id:id(11)};
 const no=()=>{throw Error('unexpected model, source read or decision write');};
 const result=await stimulateStandaloneUniverse({delivery,now:()=>Date.parse(late)+10,
  claimExact:async()=>({...flags,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'}),
  readExact:async()=>({...flags,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',
   observations:[{owner_id:owner,source_read_authorized:true,source_ref:delivery.source_ref,
    observation_receipt_sha256:delivery.evidence_receipt_sha256,evidence_basis_sha256:hash('inventory revision'),
    known_at:at,observation:'A delivery was reported.'}],external_experiences:[{observation,verification}]}),
  recordExact:no,review:no,selectEvidence:no,readFreshEvidence:no});
 assert.equal(result.status,'UNIVERSE_WAKE_EVIDENCE_UNVERIFIED');
});
test('native source comparison detects an exact revision change without inferring an unrelated dependency',()=>{
 const sourceRef='provider:bookings:trial-c';
 const now={source_ref:sourceRef,proof_ref:hash('updated'),known_at:at};
 const previous={source_ref:sourceRef,proof_ref:hash('previous'),known_at:before};
 assert.equal(projectInquiryTemporalRelation({sourceRef,current:now,prior:previous}).future.reconsider_source_dependent_conclusions,true);
 assert.equal(projectInquiryTemporalRelation({sourceRef,current:now,prior:{...now,known_at:before}}).future.reconsider_source_dependent_conclusions,false);
 const unrelated=projectInquiryTemporalRelation({sourceRef,current:now,prior:{...previous,source_ref:'provider:payments:other'}});
 assert.equal(unrelated.future.reconsider_source_dependent_conclusions,null);
 assert.equal(unrelated.execution_authorized,false);
});
test('without a reasoner, a valid evidence window does not invent a reusable lesson',async()=>{
 const asOf=at, context={world_id:'test-world',continuity_root_id:'test-root',worldline_id:'test-line'};
 const snapshot={snapshot_id:'diagnostic',...context,outcomes:[],evidence:[{id:'observation',kind:'OBSERVED',
  claim:'A container arrived at the depot.',source_refs:['provider:warehouse:diagnostic'],
  assertion_time:before,effective_time:before,...context,execution_authorized:false}]};
 const result=await discoverLearningInUniverse({snapshot,asOf});
 assert.match(result.basis_sha256,/^sha256:[a-f0-9]{64}$/);
 assert.equal(result.status,'LEARNING_DISCOVERY_UNAVAILABLE');
 assert.deepEqual(result.candidates,[]);
});
