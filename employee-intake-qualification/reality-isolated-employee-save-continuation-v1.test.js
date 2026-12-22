import assert from 'node:assert/strict';
import {test} from 'node:test';
import {EMPLOYEE_SAVE_KIND,EMPLOYEE_SAVE_TOPIC,bindIsolatedEmployeeSaveContinuation} from '../src/reality-isolated-employee-save-continuation-v1.js';

import {bindExternalUniverseEvidenceQueue} from '../src/reality-external-universe-inquiry-queue-v1.js';

const id=n=>'00000000-0000-0000-0000-'+String(n).padStart(12,'0');
const digest=x=>'sha256:'+x.repeat(64);
const notice=Object.freeze({
 kind:EMPLOYEE_SAVE_KIND,owner_id:id(1),intent_id:id(2),
 source_ref:'provider:reality-employee-work:'+'a'.repeat(64),intent_receipt_sha256:digest('b')
});
const delivered={kind:'EXTERNAL_BUSINESS_OBSERVATION',event_id:id(3),owner_id:id(1),
 source_ref:notice.source_ref,evidence_receipt_sha256:digest('c')};
const meta={topicName:EMPLOYEE_SAVE_TOPIC};

function fixture({failOnCommit=false,failOnWake=false,loseParentReply=false}={}){
 let saved=0,emitted=0,revoked=false; const keys=new Map(), sent=[];
 const queue={handleNodeCallback(fn){return fn;},async send(topic,value,options){
  assert.equal(topic,EMPLOYEE_SAVE_TOPIC);
  const key=options.idempotencyKey;
  if(!keys.has(key)) keys.set(key,value);
  else assert.deepEqual(keys.get(key),value);
  if(loseParentReply){loseParentReply=false;throw Error('parent response lost');}
  return {messageId:key};
 }};
 const invokeIntent=async(phase,value)=>{
  assert.deepEqual(value,notice);
  const facts={...notice,execution_authorized:false};
  if(revoked)return {...facts,status:'EMPLOYEE_SAVE_REVOKED'};
  if(phase==='ready')return {...facts,status:saved?'EMPLOYEE_SAVE_COMMITTED':'EMPLOYEE_SAVE_PREPARED'};
  assert.equal(keys.size,1);
  if(!saved)saved++;
  if(failOnCommit){failOnCommit=false;throw Error('commit response lost');}
  return {...facts,status:'EMPLOYEE_SAVE_COMMITTED',delivery:delivered};
 };
 const publishExisting=async value=>{
  assert.deepEqual(value,delivered);
  emitted++;
  if(failOnWake){failOnWake=false;throw Error('no child accepted');}
  if(!sent.some(x=>x.event_id===value.event_id)) sent.push(value);
  return {status:'EXACT_EMPLOYEE_EVENT_PUBLISHED',execution_authorized:false,delivery:value};
 };
 const bound=bindIsolatedEmployeeSaveContinuation({queue,invokeIntent,publishExisting});
 const receive=bindExternalUniverseEvidenceQueue({queue,invokeLedger:()=>assert.fail('unexpected model path'),employeeSaveContinuation:bound});
 return {bound,receive,
  loaded:()=>[...keys.values()][0],counts:()=>[saved,emitted,sent.length],
  revoke:()=>{revoked=true;}};
}

test('the first child wake may never arrive; the durable same parent retries without another employee save',async()=>{
 const f=fixture({failOnWake:true});
 assert.equal((await f.bound.enqueuePrepared(notice)).status,'EMPLOYEE_SAVE_QUEUED_NOT_YET_CONFIRMED');
 assert.deepEqual(f.counts(),[0,0,0]);
 await assert.rejects(f.receive(f.loaded(),meta),/no child accepted/);
 assert.deepEqual(f.counts(),[1,1,0]);
 assert.equal((await f.receive(f.loaded(),meta)).status,'EMPLOYEE_SAVE_PUBLISHED');
 await f.receive(f.loaded(),meta);
 assert.deepEqual(f.counts(),[1,3,1]);
});
test('lost parent reply and lost commit reply keep the original intent and original receipt',async()=>{
 const f=fixture({loseParentReply:true,failOnCommit:true});
 await assert.rejects(f.bound.enqueuePrepared(notice),/parent response lost/);
 assert.deepEqual(f.counts(),[0,0,0]);
 await f.bound.enqueuePrepared(notice);
 await assert.rejects(f.receive(f.loaded(),meta),/commit response lost/);
 assert.deepEqual(f.counts(),[1,0,0]);
 await f.receive(f.loaded(),meta);
 assert.deepEqual(f.counts(),[1,1,1]);
});
test('revocation stops a previously accepted original, and malformed/unrelated inputs are ignored',async()=>{
 const f=fixture({failOnWake:true});
 await f.bound.enqueuePrepared(notice);
 await assert.rejects(f.receive(f.loaded(),meta),/no child accepted/);
 f.revoke();
 assert.equal((await f.receive(f.loaded(),meta)).status,'EMPLOYEE_SAVE_REVOKED');
 assert.equal((await f.receive(f.loaded(),{topicName:'other'})).status,'UNIVERSE_EXTERNAL_EVIDENCE_TOPIC_REJECTED');
 assert.equal((await f.bound.enqueuePrepared({...notice,extra:true})).status,'EMPLOYEE_SAVE_NOT_ADMITTED');
 assert.deepEqual(f.counts(),[1,1,0]);
});
test('a mismatched receipt and a mismatched child cannot acknowledge this parent',async()=>{
 let queued=0;
 const f=bindIsolatedEmployeeSaveContinuation({
  queue:{async send(){queued++;}},
  async invokeIntent(phase){
   return phase==='ready'?{...notice,owner_id:id(4),execution_authorized:false}:
    {...notice,execution_authorized:false,status:'EMPLOYEE_SAVE_COMMITTED',delivery:delivered};
  },
  async publishExisting(){return {status:'EXACT_EMPLOYEE_EVENT_PUBLISHED',execution_authorized:false,
   delivery:{...delivered,evidence_receipt_sha256:digest('d')}};}
 });
 await assert.rejects(f.enqueuePrepared(notice),/READBACK_UNCONFIRMED/);
 assert.equal(queued,0);
 await assert.rejects(f.deliverAuthenticated(notice,meta),/PUBLICATION_UNCONFIRMED/);
});

test('the ordinary callback admits no employee save on deployments without its exact binding',async()=>{
 const receive=bindExternalUniverseEvidenceQueue({
  queue:{handleNodeCallback(fn){return fn;}},
  invokeLedger:()=>assert.fail('unconfigured parent must not fall through to model or other lane')
 });
 assert.equal((await receive(notice,meta)).status,'EMPLOYEE_SAVE_NOT_ADMITTED');
});
