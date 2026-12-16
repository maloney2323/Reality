import test from 'node:test';
import assert from 'node:assert/strict';
import { bindRecoverableDeadlineIngress, DEADLINE_CONFIRMATION_TOPIC } from '../src/reality-ppf-deadline-recoverable-ingress-v1.js';
import { DEADLINE_TOPIC } from '../src/reality-ppf-deadline-delivery-adapter-v1.js';
const sourceId='82c53623-d207-4f8a-8251-a2ff1b8798f0',confirmationId='47f16d45-61ae-4146-bbda-194f594a7e04';
const user_id='c182a803-9093-4ad8-be0a-0fec0ab1dcb5';
const head='sha256:'+'a'.repeat(64);

test('a saved request can have its own deadline without an approval or shift', async()=>{
 let now=2000000000000, intent, due, saved, observation, messageId, lost=true, writes=0;
 const dueAt=new Date(now+1000).toISOString();
 const queue={handleNodeCallback:fn=>fn,async send(topic,payload){
  if(topic===DEADLINE_CONFIRMATION_TOPIC){intent=payload;return {messageId:'intent'};}
  assert.equal(topic,DEADLINE_TOPIC);assert.ok(saved);
  if(lost){lost=false;throw new Error('interrupted before publication');}
  due=payload; return {messageId:'wake'};
 }};
 const pending=()=>({status:messageId?'DELIVERY_ACCEPTED_NOT_OBSERVED':'PUBLICATION_PENDING',
  expectation_id:confirmationId,expectation_receipt_sha256:head,execution_authorized:false,message_id:messageId});
 const ledger={async query(sql,args) {
  let value;
  switch(sql.match(/reality_internal\.(\w+)/)[1]){
  case 'confirm_ppf_saved_request_deadline_v1':
   assert.deepEqual(args.slice(0,5),[user_id,sourceId,confirmationId,dueAt,head]);
   saved??=args[5];
   assert.equal(saved,args[5]); value=pending();break;
  case 'read_exact_ppf_saved_request_deadline_v1':
   value={status:'CURRENT',expectation:{kind:'OWNER_CONFIRMED_SAVED_REQUEST_DEADLINE',ownerId:user_id,
    sourceId,expectationId:confirmationId,continuityHead:head,expectationReceipt:head,dueAt}};break;
  case 'read_ppf_saved_request_deadline_publication_v1':
   assert.deepEqual(args,[user_id,sourceId,confirmationId]);value=pending();break;
  case 'record_ppf_saved_request_deadline_publication_v1':
   assert.deepEqual(args,[user_id,sourceId,confirmationId,head,'wake']);
   messageId='wake';value=pending();break;
  case 'observe_ppf_saved_request_deadline_v1':
   assert.deepEqual(args,[confirmationId,head]);
   value={status:observation?'OBSERVATION_ALREADY_RECORDED':'OBSERVATION_RECORDED',receipt:head,executionAuthorized:false};
   if(!observation){observation=value;writes++;}break;
  default:assert.fail('unexpected SQL: '+sql);
  }
  return {rows:[{value}]};
 }};
 const options={ledger,queue,environment:'preview',enabled:true,deploymentId:'isolated-preview',attestationKey:Buffer.alloc(32,1),now:()=>now};
 const make=()=>bindRecoverableDeadlineIngress({...options,scope:'saved-request'});
 const input={session:{user_id},sourceId,confirmationId,dueAt,expectedContinuityHead:head};
 await assert.rejects(make().acceptOwnerConfirmation({...input,packetId:sourceId}),/EXACT_DEADLINE_SCOPE_REQUIRED/);
 await make().acceptOwnerConfirmation(input);
 const confirmation={topicName:DEADLINE_CONFIRMATION_TOPIC};
 assert.equal((await bindRecoverableDeadlineIngress(options).queueCallback(intent,confirmation)).status,'DEADLINE_INGRESS_REJECTED');
 await assert.rejects(make().queueCallback(intent,confirmation),/interrupted before publication/);
 assert.equal((await make().queueCallback(intent,confirmation)).status,'DELIVERY_ACCEPTED_NOT_OBSERVED');
 const arrival={topicName:DEADLINE_TOPIC};
 await assert.rejects(make().queueCallback(due,arrival),/NOT_YET_DUE/);
 now+=1000;
 assert.equal((await make().queueCallback(due,arrival)).status,'OBSERVATION_RECORDED');
 assert.equal((await make().queueCallback(due,arrival)).status,'OBSERVATION_ALREADY_RECORDED');
 assert.equal(writes,1);
});
