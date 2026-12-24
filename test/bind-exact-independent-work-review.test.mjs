import {strict as assert} from 'node:assert';
import test from 'node:test';
import {bindVerifierWakeReceiver} from '../src/reality-exact-work-verifier-wake-v1.mjs';
import {bindExactIndependentWorkReview} from '../src/bind-exact-independent-work-review.mjs';
const uuid=(n)=>`${n}1111111-1111-4111-8111-111111111111`;
const sha=(x)=>'sha256:'+x.repeat(64);
const notice={owner_id:uuid(1),target_observation_id:uuid(2),target_receipt_sha256:sha('c')};
const request={...notice,original_event_id:uuid(3)};
const sourceRef='provider:reality-independent-work-review:'+'d'.repeat(64);
const at=Date.parse('2026-01-01T00:00:00Z');
const routing={owner:notice.owner_id,sender:'dpl_TestSender',recipient:'dpl_TestReceiver',policy:sha('e'),noticeKey:'a'.repeat(64)};
function setup(){
 let allow=true,lost=false,ackCount=0,now=at;
 const ids=new Set();
 let pending={...notice,intent_id:'existing-continuity-intent',status:'VERIFIER_WAKE_PENDING'};
 const receive=bindVerifierWakeReceiver({routing,now:()=>now,
  readScopedAllowance:async()=>allow?{...notice,source_system:'reality-independent-work-review',verification_authorized:true}:null,
  enqueueLocal:async (actual,{idempotencyKey})=>{assert.deepEqual(actual,notice);ids.add(idempotencyKey);return{messageId:'existing-independent-queue-id'};}});
 const ports={routing,sourceRef,now:()=>now,
  invokeIssuer:async exact=>{
   assert.deepEqual(exact,{p_owner:notice.owner_id,p_original:request.original_event_id,p_target:notice.target_observation_id,p_target_receipt:notice.target_receipt_sha256});
   return allow?{...notice,status:'EXACT_WORK_VERIFIER_SCOPE_RECORDED',readiness_sha256:routing.policy,source_ref:sourceRef,
    read_only:true,execution_authorized:false,independently_qualified:false,source_grant_id:uuid(4),expires_at:new Date(at+10000).toISOString()}:null;
  },
  stageIntent:async actual=>{assert.deepEqual(actual,notice);return pending;},
  recordWakeAck:async({intent_id,notice:actual,wake_fingerprint})=>{
   assert.equal(intent_id,pending.intent_id);assert.deepEqual(actual,notice);
   ackCount++;pending={...pending,status:'VERIFIER_WAKE_ACKNOWLEDGED',wake_fingerprint};return pending;
  },
  sendSigned:async body=>{
   const result=await receive(body);if(lost){lost=false;throw Error('reply interrupted');}return result;
  }};
 return {ports,ids,lose:()=>{lost=true;},revoke:()=>{allow=false;},age:()=>{now+=11000;},getAckCount:()=>ackCount};
}

test('scoped handoff survives a lost acknowledgement without re-queueing logical work',async()=>{
 const m=setup();const review=bindExactIndependentWorkReview(m.ports);
 m.lose();assert.equal((await review(request)).status,'EXACT_INDEPENDENT_WORK_REVIEW_TRANSPORT_RETRY_REQUIRED');
 assert.equal(m.getAckCount(),0);
 const after=await review(request);
 assert.deepEqual(after,{...notice,status:'EXACT_INDEPENDENT_WORK_REVIEW_DELIVERY_CONFIRMED',execution_authorized:false,independently_verified:false});
 assert.equal((await review(request)).status,after.status);
 assert.equal(m.ids.size,1);assert.equal(m.getAckCount(),1);
 m.revoke();assert.equal((await review(request)).status,'WAITING_FOR_SEPARATE_SOURCE');
});

test('optional exact ports fail closed without reading or exposing evidence',async()=>{
 const m=setup();
 assert.equal(bindExactIndependentWorkReview({...m.ports,stageIntent:null}),null);
 const review=bindExactIndependentWorkReview(m.ports);
 assert.equal((await review({...request,evidence:'never forwarded'})).status,'WAITING_FOR_SEPARATE_SOURCE');
 assert.equal((await review({...request,original_event_id:request.target_observation_id})).status,'WAITING_FOR_SEPARATE_SOURCE');
 m.age();assert.equal((await review(request)).status,'WAITING_FOR_SEPARATE_SOURCE');
 assert.equal(m.ids.size,0);
});
