import {strict as assert} from 'node:assert';
import test from 'node:test';
import {bindVerifierWakeReceiver,bindVerifierWakeSender} from '../src/reality-exact-work-verifier-wake-v1.mjs';
const notice={owner_id:'11111111-1111-4111-8111-111111111111',target_observation_id:'22222222-2222-4222-8222-222222222222',target_receipt_sha256:'sha256:'+'a'.repeat(64)};
const routing={owner:notice.owner_id,sender:'dpl_PreviewSender',recipient:'dpl_IsolatedVerifier',policy:'sha256:'+'b'.repeat(64),noticeKey:'c'.repeat(64)};
function setup(){
 let now=100000, body=null,permit=true,active=true;const queued=new Set();
 const receive=bindVerifierWakeReceiver({routing,now:()=>now,readScopedAllowance:async()=>active?{...notice,source_system:'reality-independent-work-review',verification_authorized:true}:null,
  enqueueLocal:async(n,opts)=>{assert.deepEqual(n,notice);queued.add(opts.idempotencyKey);return {messageId:'local-queue-id'};}});
 const send=bindVerifierWakeSender({routing,now:()=>now,readIssuer:async()=>permit?{...notice,status:'EXACT_WORK_VERIFIER_SCOPE_RECORDED',readiness_sha256:routing.policy,execution_authorized:false}:null,
  sendSigned:async b=>{body=b;return receive(b);}});
 return {send,receive,queued,get:()=>body,age:()=>{now+=21000;},revoked:()=>{active=false;},stall:()=>{permit=false;}};
}
test('exact issued wake reaches local queue without verdict; retry stays at one queue identity',async()=>{
 const s=setup();const a=await s.send(notice);assert.equal(a.status,'VERIFIER_WAKE_ENQUEUED');assert.equal(a.verification_received,false);
 s.age();await s.send(notice);assert.equal(s.queued.size,1);
});
test('untimely, tampered and revoked transport notices cannot enter verifier queue',async()=>{
 const s=setup();await s.send(notice);const v=s.get();assert.equal(await s.receive({...v,notice:{...notice,target_receipt_sha256:'sha256:'+'0'.repeat(64)}}),null);
 s.age();assert.equal(await s.receive(v),null);s.revoked();assert.equal(await s.send(notice),null);assert.equal(s.queued.size,1);
});
test('an absent issuer grant and extra protected input never reach receiver',async()=>{
 const s=setup();assert.equal(await s.send({...notice,evidence:'disallowed'}),null);
 s.stall();assert.equal(await s.send(notice),null);assert.equal(s.get(),null);assert.equal(s.queued.size,0);
});

import {bindRecoverableVerifierWake} from '../src/reality-exact-work-verifier-wake-v1.mjs';
test('lost reply leaves the same durable intent pending and retries with the same queue identity',async()=>{
 const transport=setup();let lost=true;let write=0;
 let saved={...notice,intent_id:'existing-continuity-intent',status:'VERIFIER_WAKE_PENDING'};
 const options={stageIntent:async()=>saved,sendWake:async n=>{
  const a=await transport.send(n);if(lost){lost=false;throw Error('lost');}return a;
 },recordWakeAck:async ({intent_id,wake_fingerprint})=>{
  write++;saved={...saved,status:'VERIFIER_WAKE_ACKNOWLEDGED',wake_fingerprint};
  return {intent_id,wake_fingerprint,status:saved.status};
 }};
 assert.equal((await bindRecoverableVerifierWake(options)(notice)).status,'VERIFIER_WAKE_PENDING');
 assert.equal((await bindRecoverableVerifierWake(options)(notice)).status,'VERIFIER_WAKE_ACKNOWLEDGED');
 assert.equal((await bindRecoverableVerifierWake(options)(notice)).verification_received,false);
 assert.equal(write,1);assert.equal(transport.queued.size,1);
});

test('a lost native acknowledgement write reply reads the original stage on retry',async()=>{
 const transport=setup();
 let writes=0;
 let saved={...notice,intent_id:'existing-continuity-intent',status:'VERIFIER_WAKE_PENDING'};
 const resume=bindRecoverableVerifierWake({stageIntent:async()=>saved,sendWake:transport.send,
  recordWakeAck:async ({wake_fingerprint})=>{
   writes++;saved={...saved,status:'VERIFIER_WAKE_ACKNOWLEDGED',wake_fingerprint};
   throw Error('native write reply lost after commit');
  }});
 assert.equal((await resume(notice)).status,'VERIFIER_WAKE_PENDING');
 assert.equal((await resume(notice)).status,'VERIFIER_WAKE_ACKNOWLEDGED');
 assert.equal(transport.queued.size,1);assert.equal(writes,1);
});
