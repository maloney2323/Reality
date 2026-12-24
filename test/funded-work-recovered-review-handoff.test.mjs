import {strict as assert} from 'node:assert';
import test from 'node:test';
import {bindFundedWorkAdaptive} from '../src/bind-funded-work-adaptive.mjs';
const id=n=>`${n}1111111-1111-4111-8111-111111111111`;
const h=x=>'sha256:'+x.repeat(64);
const delivery={owner_id:id(1),event_id:id(2),evidence_receipt_sha256:h('a')};
const scope={owner_id:delivery.owner_id,trial_id:id(3),approval_receipt_sha256:h('b')};
const receipt={status:'UNIVERSE_WAKE_DECISION_RECORDED',decision_receipt_sha256:h('c'),execution_authorized:false};
const pending={status:'EXACT_PRE_SHIFT_VERIFIER_TARGET_STAGED',event_id:delivery.event_id,target_event_id:id(4),
 target_evidence_receipt_sha256:h('d'),verification_pending:true,independently_qualified:false,execution_authorized:false};
const uncalled=()=>assert.fail('recovered decision must not read new evidence, record, reserve, or call a model');
function fixture({discoveryOnly=false,alreadyTyped=true,firstStatus='WAITING_FOR_SEPARATE_SOURCE'}={}){
 let validated=0,staged=0;
 const requests=[];
 const safeWake=bindFundedWorkAdaptive({discoveryOnly,apiKey:'fixture-only',
  readFundedClaim:async()=>({status:'FUNDED_DISCOVERY_RECOVERED',receipt}),
  stimulate:async inputs=>{
   validated++;
   assert.equal(inputs.delivery,delivery);
   assert.equal(await inputs.claimExact(),receipt);
   assert.equal(inputs.review,undefined);assert.equal(inputs.selectEvidence,undefined);
   return receipt;
  },
  ledgerPorts:uncalled,invokePermit:uncalled,selectExisting:uncalled,reviewExisting:uncalled,reviewDraftExisting:uncalled,fetchImpl:uncalled,
  stagePreShiftTarget:async locator=>{
   staged++;assert.deepEqual(locator,{owner_id:delivery.owner_id,event_id:delivery.event_id});return alreadyTyped?pending:null;},
  requestExistingIndependentReview:async request=>{
   requests.push(request);
   return {...request,status:requests.length===1?firstStatus:'EXACT_INDEPENDENT_WORK_REVIEW_DELIVERY_CONFIRMED',
    independently_verified:false,execution_authorized:false};
  }});
 return {run:()=>safeWake({scope,delivery}),requests,counts:()=>({validated,staged})};
}
test('only an already saved exact proposal can re-enter independent review without another reasoning call',async()=>{
 const f=fixture();
 const first=await f.run();const second=await f.run();
 assert.equal(first.independent_verification,'WAITING_FOR_SEPARATE_SOURCE');
 assert.equal(second.independent_verification,'PENDING_RESULT');
 for(const result of [first,second]){
  assert.equal(result.execution_authorized,false);
  assert.equal(result.independently_verified,false);
  assert.equal(result.decision_receipt_sha256,receipt.decision_receipt_sha256);
 }
 assert.deepEqual(f.requests,[{
  owner_id:delivery.owner_id,original_event_id:delivery.event_id,target_observation_id:pending.target_event_id,
  target_receipt_sha256:pending.target_evidence_receipt_sha256},f.requests[0]]);
 assert.deepEqual(f.counts(),{validated:2,staged:2});
});
test('discovery-only recovery remains useful without a verifier; untyped advice does not create new Work',async()=>{
 const read=fixture({discoveryOnly:true});const saved=await read.run();
 assert.equal(saved.decision_receipt_sha256,receipt.decision_receipt_sha256);
 assert.equal(saved.execution_authorized,false);assert.deepEqual(read.counts(),{validated:1,staged:0});
 const advisory=fixture({alreadyTyped:false});
 assert.equal(await advisory.run(),receipt);assert.equal(advisory.requests.length,0);
});

test('an exact durable lost reply requests existing queue redelivery from the saved receipt',async()=>{
 const f=fixture({firstStatus:'EXACT_INDEPENDENT_WORK_REVIEW_TRANSPORT_RETRY_REQUIRED'});
 await assert.rejects(f.run(), /EXACT_INDEPENDENT_WORK_REVIEW_TRANSPORT_RETRY_REQUIRED/);
 assert.equal((await f.run()).independent_verification,'PENDING_RESULT');
 assert.deepEqual(f.counts(),{validated:2,staged:2});
});
