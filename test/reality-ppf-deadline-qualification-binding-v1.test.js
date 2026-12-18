import test from 'node:test';
import assert from 'node:assert/strict';
import { bindDeadlineQualification } from '../src/reality-ppf-deadline-qualification-binding-v1.js';
import { DEADLINE_TOPIC } from '../src/reality-ppf-deadline-delivery-adapter-v1.js';

import {bindExecutiveDeadlineDecision} from '../src/reality-ceo-deadline-decision-v1.js';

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

test('authenticated deadline compares the original observation to current evidence and records one advisory decision after a lost reply',async()=>{
 const event={status:'CEO_DEADLINE_REVIEW_EVIDENCE_READY',observation_sha256:sha,
  owner_id:ownerId,shift_id:shiftId,expectation_id:id,read_only:true,
  model_inquiry_authorized:false,execution_authorized:false};
 const evidence={checkpoint_kind:'OWNER_CONFIRMED_BUSINESS_DEADLINE',checkpoint_due:true,
  non_occurrence_verified:false,execution_authorized:false,retry_authorized:false,receipt_sha256:sha,
  status:'DEADLINE_DUE_OUTCOME_UNVERIFIED',recorded_observation_status:'INDEPENDENT_VERIFIER_UNAVAILABLE',
  due_at:dueAt,checkpoint_observed_at:new Date(base+1100).toISOString()};
 const recorded=value=>({status:'CEO_DECISION_ALREADY_RECORDED',decision:value,
  observation_sha256:sha,model_inquiry_authorized:false,execution_authorized:false});
 let observed=0,claims=0,models=0,records=0,payload,decision=null;
 const ledger={async query(sql,args){
  const name=sql.match(/reality_internal\.(\w+)/)[1];
  let value;
  switch(name){
   case 'read_exact_ppf_business_deadline_v1':
    value={status:'CURRENT',expectation:{expectationId:id,ownerId,shiftId,dueAt,
     continuityRootId:shiftId,continuityHead:sha,revision:3,expectationReceipt:sha,
     kind:'OWNER_CONFIRMED_BUSINESS_DEADLINE'}};break;
   case 'read_ppf_business_deadline_publication_v1':
    value={status:'PUBLICATION_PENDING',expectation_id:id,expectation_receipt_sha256:sha,execution_authorized:false};break;
   case 'record_ppf_business_deadline_publication_v1':
    value={expectation_id:id,expectation_receipt_sha256:sha,message_id:'signed-message',execution_authorized:false};break;
   case 'observe_ppf_business_deadline_v1':
    value={status:++observed===1?'OBSERVATION_RECORDED':'OBSERVATION_ALREADY_RECORDED',receipt:sha,executionAuthorized:false};break;
   case 'read_exact_ceo_deadline_review_event_v1':value=event;break;
   case 'claim_exact_ceo_deadline_review_v1':
    assert.deepEqual(args,[ownerId,shiftId,id,sha]);
    claims++;
    value=decision?recorded(decision):{status:'EXACT_CEO_DEADLINE_REVIEW_CLAIMED',claim_id:id,
     observation_sha256:sha,basis:{...event,evidence},model_inquiry_authorized:true,execution_authorized:false};break;
   case 'record_exact_ceo_deadline_decision_v1':
    assert.deepEqual(args.slice(0,5),[ownerId,shiftId,id,sha,id]);
    records++;
    decision=JSON.parse(args[5]);
    throw Error('reply lost after durable commit');
   default:throw Error('Unexpected Ledger call: '+name);
  }
  return {rows:[{value}]};
 }};
 const review=()=>bindExecutiveDeadlineDecision({ledger,readMission:async owner=>{
  assert.equal(owner,ownerId);
  return {status:'OWNER_CONFIRMED_MISSION_EVIDENCE_READ_ONLY',owner_id:ownerId,
   execution_authorized:false,goal_mutation_authorized:false,goal_outcome_verified:false,
   mission:{goal_id:'user-goal:'+'a'.repeat(32),goal_transition_receipt_id:id,goal_revision:2,
    source_ref:'supabase:reality_chat_messages:'+id,title:'Prepare the first pilot',user_confirmed:true}};
 },review:async context=>{
  models++;
  assert.equal(context.objective,'Prepare the first pilot');
  assert.equal(context.past.at_checkpoint.observed_status,'INDEPENDENT_VERIFIER_UNAVAILABLE');
  assert.equal(context.present.choices[0].current_state,'DEADLINE_DUE_OUTCOME_UNVERIFIED');
  assert.equal(context.present.choices[0].non_occurrence_verified,false);
  return {choice:'w1',reason:'Independently reconcile the outcome before intervening.'};
 }});
 const queue={handleNodeCallback:fn=>fn,async send(_topic,body){payload=body;return {messageId:'signed-message'};}};
 const bind=()=>bindDeadlineQualification({ledger,queue,environment:'preview',enabled:true,
  now:()=>base+2000,onExecutiveReviewEvidence:review()});
 await bind().publishSaved({ownerId,shiftId,expectationId:id});
 await assert.rejects(bind().queueCallback(payload,{topicName:DEADLINE_TOPIC}),/reply lost after durable commit/);
 assert.equal((await bind().queueCallback(payload,{topicName:DEADLINE_TOPIC})).status,'OBSERVATION_ALREADY_RECORDED');
 assert.deepEqual([claims,models,records],[2,1,1]);
 assert.equal(decision.disposition,'REVIEW_EXPECTATION');
 assert.equal(decision.mission_receipt_id,id);
 assert.equal(decision.mission_revision,2);
});

test('standalone queue delivery carries exact deadline observation into authorized Universe judgment',async()=>{
 let clock=base,payload,modelCalls=0,stored;
 const observed=new Date(base+1000).toISOString(), proof='sha256:'+'b'.repeat(64);
 const obs={expectationId:id,ownerId,sourceId:shiftId,dueAt,
  continuityHead:sha,expectationReceipt:sha,kind:'OWNER_CONFIRMED_SAVED_REQUEST_DEADLINE'};
 const ledger={async query(query,args){
  const name=query.match(/reality_internal\.(\w+)/)[1];
  const result={
   read_ppf_saved_request_deadline_publication_v1:{status:'PUBLICATION_PENDING',expectation_id:id,
    expectation_receipt_sha256:sha,execution_authorized:false},
   record_ppf_saved_request_deadline_publication_v1:{expectation_id:id,expectation_receipt_sha256:sha,
    message_id:'only-message',execution_authorized:false},
   read_exact_ppf_saved_request_deadline_v1:{status:'CURRENT',expectation:obs},
   observe_ppf_saved_request_deadline_v1:{status:'OBSERVATION_RECORDED',receipt:proof,observedAt:observed,
    sourceCurrent:true,executionAuthorized:false}
  }[name];
  assert.ok(result,name);
  assert.ok(args.includes(id));
  return {rows:[{value:result}]};
 }};
 const queue={handleNodeCallback:fn=>fn,async send(topic,body){
  assert.equal(topic,DEADLINE_TOPIC);payload=body;return {messageId:'only-message'};
 }};
 const flags={read_only:true,execution_authorized:false,external_actions_authorized:false,
  production_changed:false,installation_authorized:false};
 const make=()=>bindDeadlineQualification({ledger,queue,environment:'preview',enabled:true,
  scope:'saved-request',now:()=>clock,standaloneUniverseBindings:{
   now:()=>clock,
   async claimExact(scope){
    assert.deepEqual(scope,{event_id:id,owner_id:ownerId,kind:'TEMPORAL_OBSERVATION',
     source_ref:'supabase:reality_chat_messages:'+shiftId,evidence_receipt_sha256:proof});
    return stored??{...scope,...flags,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',claim_id:shiftId,
     scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true};
   },
   async readExact(scope){
    return {...scope,...flags,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
     observations:[{owner_id:ownerId,source_ref:scope.source_ref,known_at:observed,
      observation_receipt_sha256:proof,evidence_basis_sha256:proof,source_read_authorized:true,
      temporal:{source_id:shiftId,expectation_id:id,observation_receipt_sha256:proof,
       source_head_sha256:sha,expectation_receipt_sha256:sha,due_at:dueAt,
       known_at:observed,source_current:true}
     }]};
   },
   async review({standalone,universePPF}){
    modelCalls++;
    assert.equal(standalone,true);
    assert.equal(universePPF.present.temporal_observation.outcome_status,'UNKNOWN');
    assert.equal(universePPF.present.temporal_observation.non_occurrence_verified,false);
    return {mode:'defer',reason:'No independent outcome evidence.',next_step:'',evidence_ids:['evidence_1']};
   },
   async recordExact(r){
    stored={...r,...flags,status:'UNIVERSE_WAKE_DECISION_RECORDED',
     model_inquiry_authorized:false,decision_receipt_sha256:sha};
    throw Error('lost response after commit');
   }
  }});
 await make().publishSaved({ownerId,sourceId:shiftId,expectationId:id});
 await assert.rejects(make().queueCallback(payload,{topicName:DEADLINE_TOPIC}),/NOT_YET_DUE/);
 assert.equal(modelCalls,0);
 clock+=1000;
 await assert.rejects(make().queueCallback(payload,{topicName:DEADLINE_TOPIC}),/lost response/);
 const returned=await make().queueCallback(payload,{topicName:DEADLINE_TOPIC});
 assert.equal(returned.universe_wake.recovered,true);
 assert.equal(returned.universe_wake.execution_authorized,false);
 assert.equal(modelCalls,1);
});

test('private standalone callback checks the scoped Ledger grant rather than treating delivery as permission',async()=>{
 const proof='sha256:'+'c'.repeat(64), observed=new Date(base+1000).toISOString();
 const obs={expectationId:id,ownerId,sourceId:shiftId,dueAt,
  continuityHead:sha,expectationReceipt:sha,kind:'OWNER_CONFIRMED_SAVED_REQUEST_DEADLINE'};
 let calls=0,payload,clock=base;
 const ledger={async query(query,args){
  const name=query.match(/reality_internal\.(\w+)/)[1];
  if(name==='ppf_saved_request_universe_inquiry_v1'){
   calls++;
   assert.deepEqual(args,['claim',ownerId,id,'supabase:reality_chat_messages:'+shiftId,proof,null,null,null]);
   return {rows:[{value:null}]};
  }
  const value={
   read_ppf_saved_request_deadline_publication_v1:{status:'PUBLICATION_PENDING',expectation_id:id,
    expectation_receipt_sha256:sha,execution_authorized:false},
   record_ppf_saved_request_deadline_publication_v1:{expectation_id:id,expectation_receipt_sha256:sha,
    message_id:'only-message',execution_authorized:false},
   read_exact_ppf_saved_request_deadline_v1:{status:'CURRENT',expectation:obs},
   observe_ppf_saved_request_deadline_v1:{status:'OBSERVATION_RECORDED',receipt:proof,observedAt:observed,
    sourceCurrent:true,executionAuthorized:false}
  }[name];
  assert.ok(value,name);
  return {rows:[{value}]};
 }};
 const queue={handleNodeCallback:fn=>fn,async send(topic,body){payload=body;return {messageId:'only-message'}}};
 const baseConfig={ledger,queue,environment:'preview',enabled:true,now:()=>clock,standaloneUniverseBindings:true};
 assert.throws(()=>bindDeadlineQualification(baseConfig),/EXACT_STANDALONE_UNIVERSE_BINDINGS_REQUIRED/);
 const bound=bindDeadlineQualification({...baseConfig,scope:'saved-request'});
 await bound.publishSaved({ownerId,sourceId:shiftId,expectationId:id});
 assert.equal(calls,0);
 clock+=1000;
 const result=await bound.queueCallback(payload,{topicName:DEADLINE_TOPIC});
 assert.equal(result.universe_wake.status,'UNIVERSE_EVIDENCE_WAKE_NOT_ADMITTED');
 assert.equal(result.universe_wake.execution_authorized,false);
 assert.equal(calls,1);
});
