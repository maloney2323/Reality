import test from 'node:test';
import assert from 'node:assert/strict';
import { bindDeadlineQualification } from '../src/reality-ppf-deadline-qualification-binding-v1.js';
import { DEADLINE_TOPIC } from '../src/reality-ppf-deadline-delivery-adapter-v1.js';

const id='47f16d45-61ae-4146-bbda-194f594a7e04', ownerId='c182a803-9093-4ad8-be0a-0fec0ab1dcb5';
const shiftId='82c53623-d207-4f8a-8251-a2ff1b8798f0';
const sha='sha256:'+'a'.repeat(64);
const base=Date.parse('2026-12-16T01:00:00.000Z');
const dueAt=new Date(base+1000).toISOString();

test('owner confirmation survives publisher failure; exact reconnect and callback share the saved receipt',async () => {
 const log=[];
 let clock=base, state=null, ack=null, payload, firstSend=true, observations=0;
 const ledger={async query(query,args){
  const name=query.match(/reality_internal\.(\w+)/)[1];log.push(name);
  let value;
  switch(name){
  case 'confirm_ppf_business_deadline_v1':
   assert.equal(args[0],ownerId);
   state={status:'CURRENT',expectation:{expectationId:id,ownerId,shiftId,dueAt,
    continuityRootId:shiftId,continuityHead:sha,revision:3,expectationReceipt:sha,kind:'OWNER_CONFIRMED_BUSINESS_DEADLINE'}};
   value={expectation_id:id,expectation_receipt_sha256:sha,execution_authorized:false};break;
  case 'read_exact_ppf_business_deadline_v1':
   assert.deepEqual(args,[id]);value=state;break;
  case 'read_ppf_business_deadline_publication_v1':
   assert.deepEqual(args,[ownerId,shiftId,id]);value={status:ack?'DELIVERY_ACCEPTED_NOT_OBSERVED':'PUBLICATION_PENDING',
    expectation_id:id,expectation_receipt_sha256:sha,execution_authorized:false};break;
  case 'record_ppf_business_deadline_publication_v1':
   assert.deepEqual(args,[ownerId,shiftId,id,sha,'m1']);
   value=ack={expectation_id:id,expectation_receipt_sha256:sha,message_id:'m1',execution_authorized:false};break;
  case 'observe_ppf_business_deadline_v1':
   assert.deepEqual(args,[id,sha]);observations++;
   value={status:observations===1?'OBSERVATION_RECORDED':'OBSERVATION_ALREADY_RECORDED',receipt:sha,executionAuthorized:false};break;
  default:throw new Error(name);
  }
  return {rows:[{value}]};
 }};
 const queue={handleNodeCallback(fn){return fn;},async send(topic,body,opts){
  assert.equal(topic,DEADLINE_TOPIC);assert.equal(opts.delaySeconds,1);
  assert.ok(state);log.push('send');if(firstSend){firstSend=false;throw new Error('connection lost before acceptance');}
  payload=body;return {messageId:'m1'};
 }};
 const bind=()=>bindDeadlineQualification({ledger,queue,environment:'preview',enabled:true,now:()=>clock});
 await assert.rejects(bind().confirmAndPublish({session:{user_id:ownerId},packetId:shiftId,confirmationId:id,
  dueAt,expectedContinuityHead:sha}),/connection lost/);
 assert.equal(ack,null);
 assert.equal(log[0],'confirm_ppf_business_deadline_v1');
 assert.equal((await bind().publishSaved({ownerId,shiftId,expectationId:id})).status,'DELIVERY_ACCEPTED_NOT_OBSERVED');
 await assert.rejects(bind().queueCallback(payload,{topicName:DEADLINE_TOPIC}),/NOT_YET_DUE/);
 assert.equal(observations,0);
 clock+=1000;
 assert.equal((await bind().queueCallback(payload,{topicName:DEADLINE_TOPIC})).status,'OBSERVATION_RECORDED');
 assert.equal((await bind().queueCallback(payload,{topicName:DEADLINE_TOPIC})).status,'OBSERVATION_ALREADY_RECORDED');
 assert.equal(log.filter(name=>name==='confirm_ppf_business_deadline_v1').length,1);
 assert.equal(log.filter(name=>name==='record_ppf_business_deadline_publication_v1').length,1);
});

test('authenticated business deadline emits the same CEO evidence on retry without a browser or a grant',async()=>{
 const events=new Set();
 let payload, observed=0, calls=0, settled=false;
 const ledger={async query(query,args){
  const name=query.match(/reality_internal\.(\w+)/)[1];
  if(name==='read_exact_ppf_business_deadline_v1')return {rows:[{value:{status:'CURRENT',expectation:{
   expectationId:id,ownerId,shiftId,dueAt,continuityRootId:shiftId,continuityHead:sha,
   revision:3,expectationReceipt:sha,kind:'OWNER_CONFIRMED_BUSINESS_DEADLINE'}}}]};
  if(name==='read_ppf_business_deadline_publication_v1')return {rows:[{value:{status:'PUBLICATION_PENDING',
   expectation_id:id,expectation_receipt_sha256:sha,execution_authorized:false}}]};
  if(name==='record_ppf_business_deadline_publication_v1')return {rows:[{value:{expectation_id:id,
   expectation_receipt_sha256:sha,execution_authorized:false,message_id:'signed-message'}}]};
  if(name==='observe_ppf_business_deadline_v1')return {rows:[{value:{
   status:++observed===1?'OBSERVATION_RECORDED':'OBSERVATION_ALREADY_RECORDED',receipt:sha,executionAuthorized:false}}]};
  assert.equal(name,'read_exact_ceo_deadline_review_event_v1');
  assert.deepEqual(args,[ownerId,shiftId,id,sha]);
  return {rows:[{value:settled?null:{status:'CEO_DEADLINE_REVIEW_EVIDENCE_READY',
   observation_sha256:sha,owner_id:ownerId,shift_id:shiftId,expectation_id:id,
   read_only:true,execution_authorized:false,model_inquiry_authorized:false}}]};
 }};
 const queue={handleNodeCallback:fn=>fn,async send(_topic,body){payload=body;return {messageId:'signed-message'};}};
 const bind=opts=>bindDeadlineQualification({ledger,queue,environment:'preview',enabled:true,
  now:()=>base+2000,onExecutiveReviewEvidence:async event=>{
   assert.equal(event.model_inquiry_authorized,false);
   events.add(event.observation_sha256);
   if(++calls===1)throw Error('interrupt after the committed observation');
  },...opts});
 assert.throws(()=>bind({scope:'saved-request'}),/AUTHENTICATED_SHIFT_DEADLINE/);
 await bind().publishSaved({ownerId,shiftId,expectationId:id});
 const route=bind().queueCallback, metadata={topicName:DEADLINE_TOPIC};
 assert.equal((await route(payload,{topicName:'unrelated'})).status,'DELIVERY_REJECTED');
 await assert.rejects(route(payload,metadata),/interrupt/);
 assert.equal((await bind().queueCallback(payload,metadata)).status,'OBSERVATION_ALREADY_RECORDED');
 assert.equal(events.size,1);
 settled=true;
 await bind().queueCallback(payload,metadata);
 assert.equal(calls,2);
});
