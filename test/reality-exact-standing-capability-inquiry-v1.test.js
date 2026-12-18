import test from 'node:test';
import assert from 'node:assert/strict';
import {advanceExactStandingCapabilityInquiry as advance} from '../src/reality-standing-scheduled-capability-inquiry-v1.js';

import {dispatchGovernedStandingCapabilityInquiry,STANDING_INQUIRY_WAKE_KIND,queueGovernedStandingScheduleCommit,STANDING_SCHEDULE_COMMIT_KIND} from '../src/reality-governed-auto-trigger-v1.0.js';
import {bindExternalUniverseEvidenceQueue,EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from '../src/reality-external-universe-inquiry-queue-v1.js';

const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const hash=c=>'sha256:'+c.repeat(64);
const issue='https://github.com/maloney2323/Reality/issues/1';
const scope={owner_id:id(1),event_id:id(2),claim_id:id(3),worker_lease_id:id(4),
 schedule_binding_sha256:hash('a'),authority_receipt_sha256:hash('b'),evidence_fingerprint:'c'.repeat(64)};
const invariant={...scope,verified_current_gap:false,original_job_created:false,execution_authorized:false,
 installation_authorized:false,production_changed:false};
const claim={...invariant,status:'OWNER_SCHEDULED_CAPABILITY_INQUIRY_LEASED',inquiry_lease_id:id(5),
 capability_key:'fixture:inventory',source_url:issue,assigned_employee:'Riley',independent_reviewer:'Quinn',
 scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true,
 source_observation:{key:'fixture:inventory',executable_job:false,verified_missing_capability:false}};
const receipt={...invariant,status:'OWNER_SCHEDULED_CAPABILITY_INQUIRY_RECORDED',independent_current_gap_verified:false,
 inquiry_receipt_sha256:hash('d'),capability_key:claim.capability_key,assigned_employee:claim.assigned_employee,
 independent_reviewer:claim.independent_reviewer,inquiry_source_kind:'GITHUB_ISSUE_INDEPENDENT_READBACK',
 model_response_id:'resp_exact_m1'};
const env={VERCEL_ENV:'preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'isolated',OPENAI_API_KEY:'fixture-not-a-secret-000'};
const db={strictSecrets:true,project:'isolated'};

function fixture({existing=false,mismatch=null,withdrawAt=null,lostReply=false,suppressReceipt=false}={}){
 const seen=[]; let stored=existing?receipt:null;
 const calls={source:0,model:0,record:0};
 const broker=async (phase,request)=>{
  seen.push([phase,request.stage??null]);
  for(const [name,value] of Object.entries(scope))assert.equal(request[name],value);
  if(phase==='readback')return stored??{...invariant,status:'EXACT_STANDING_INQUIRY_RECEIPT_NOT_FOUND'};
  if(phase==='claim')return {...claim,...(mismatch?{[mismatch]:id(99)}:{})};
  assert.equal(request.inquiry_lease_id??request.p_inquiry_lease_id,claim.inquiry_lease_id);
  if(phase==='authorize')return {...invariant,stage:request.stage,inquiry_lease_id:claim.inquiry_lease_id,
   status:'EXACT_STANDING_INQUIRY_STAGE_AUTHORIZED',model_inquiry_authorized:request.stage!==withdrawAt};
  assert.equal(phase,'record');
  assert.equal(request.p_claim_id,scope.claim_id);
  assert.equal(request.p_capability_key,claim.capability_key);
  assert.equal(request.p_evidence_fingerprint,scope.evidence_fingerprint);
  calls.record++;
  if(!suppressReceipt)stored=receipt;
  if(lostReply)throw Error('fixture record reply lost');
  return stored;
 };
 const options={env,db,scope,broker,call:async()=>{assert.fail('exact consumer called the broad worker');},
  readCustomerMission:async()=>null,fetchImpl:async url=>{
   assert.equal(url,'https://api.github.com/repos/maloney2323/Reality/issues/1');
   calls.source++;
   return {ok:true,json:async()=>({number:1,html_url:issue,state:'open',title:'Observation',updated_at:'2026-12-18'})};
  },
  modelCall:async()=>{
   calls.model++;
   return {status:'completed',id:receipt.model_response_id,output_text:JSON.stringify({
    question:'Which independent source could distinguish the disagreement?',
    findings:'The external observation alone does not independently establish the internal gap.',
    next_evidence_action:'Compare the original observation to evidence from an independent authoritative source.',
    disposition:'CURRENT_PROVIDER_SOURCE_ONLY'
   })};
  }};
 return {options,calls,seen};
}

test('exact standing inquiry recovers a committed original without a repeat claim or read',async()=>{
 const {options,calls,seen}=fixture({existing:true});
 const result=await advance(options);
 assert.equal(result.inquiry_receipt_sha256,receipt.inquiry_receipt_sha256);
 assert.equal(result.model_calls,0);
 assert.deepEqual(calls,{source:0,model:0,record:0});
 assert.deepEqual(seen,[['readback',null]]);
});

test('exact standing inquiry rejects a different event, owner, original or worker lease before reading',async()=>{
 for(const mismatch of ['owner_id','event_id','claim_id','worker_lease_id']){
  const {options,calls}=fixture({mismatch});
  await assert.rejects(advance(options),/EXACT_RECEIPT_SCOPE_UNVERIFIED/);
  assert.deepEqual(calls,{source:0,model:0,record:0});
 }
});

test('exact standing inquiry rechecks authority before reads, model and record',async()=>{
 for(const [withdrawAt,expected] of [
  ['SOURCE_READBACK',{source:0,model:0,record:0}],
  ['CUSTOMER_MISSION_READ',{source:1,model:0,record:0}],
  ['MODEL_INVESTIGATION',{source:1,model:0,record:0}],
  ['RECORD',{source:1,model:1,record:0}],
 ]){
  const {options,calls}=fixture({withdrawAt});
  const result=await advance(options);
  assert.equal(result.status,'EXACT_STANDING_INQUIRY_HELD');
  assert.equal(result.model_calls,expected.model);
  assert.deepEqual(calls,expected);
 }
});

test('a lost acknowledgment recovers the committed original without spending again',async()=>{
 const {options,calls}=fixture({lostReply:true});
 const first=await advance(options), second=await advance(options);
 assert.equal(first.inquiry_receipt_sha256,receipt.inquiry_receipt_sha256);
 assert.equal(first.model_calls,1);
 assert.equal(second.inquiry_receipt_sha256,first.inquiry_receipt_sha256);
 assert.equal(second.model_calls,0);
 assert.deepEqual(calls,{source:1,model:1,record:1});
 assert.equal(first.execution_authorized,false);
});

test('an acknowledged exact write without a durable receipt remains held',async()=>{
 const {options,calls}=fixture({suppressReceipt:true});
 const result=await advance(options);
 assert.equal(result.status,'EXACT_STANDING_INQUIRY_HELD');
 assert.equal(result.inquiry_receipt_sha256,undefined);
 assert.equal(result.model_calls,1);
 assert.deepEqual(calls,{source:1,model:1,record:1});
});

test('a normal write completes only when readback matches the acknowledged receipt',async()=>{
 const {options,calls,seen}=fixture();
 const result=await advance(options);
 assert.equal(result.status,'OWNER_SCHEDULED_CAPABILITY_INQUIRY_RECORDED');
 assert.equal(result.inquiry_receipt_sha256,receipt.inquiry_receipt_sha256);
 assert.deepEqual(seen.slice(-2),[['record',null],['readback',null]]);
 assert.deepEqual(calls,{source:1,model:1,record:1});
});


test('existing Auto Trigger publishes and delivers only the pinned standing inquiry; lost write reply redelivers without new work',async()=>{
 const {worker_lease_id,...identity}=scope;
 let notice, callback, persisted;
 const publications=[];
 const queue={handleNodeCallback(fn){callback=fn;return fn;},async send(topic,body,options){
  assert.equal(topic,EXTERNAL_UNIVERSE_EVIDENCE_TOPIC);
  publications.push(options.idempotencyKey);
  notice=body;
  if(publications.length===1)throw Error('fixture lost queue acceptance reply');
  return {messageId:'existing-queue-receipt'};
 }};
 const schedule={owner_id:scope.owner_id,claim_id:scope.claim_id,evidence_fingerprint:scope.evidence_fingerprint};
 let addressed;
 const publish=readExactSchedule=>dispatchGovernedStandingCapabilityInquiry({schedule,readExactSchedule,
  publish:(body,options)=>queue.send(EXTERNAL_UNIVERSE_EVIDENCE_TOPIC,body,options)});
 assert.equal((await publish(async()=>({...invariant,claim_id:id(99),status:'EXACT_STANDING_INQUIRY_DELIVERY_READY'}))).status,
  'STANDING_INQUIRY_NOT_ADMITTED');
 assert.equal(publications.length,0);
 const exactLookup=async request=>{
  assert.deepEqual(request,schedule);
  return {...invariant,status:'EXACT_STANDING_INQUIRY_DELIVERY_READY'};
 };
 await assert.rejects(publish(exactLookup),/lost queue acceptance/);
 assert.equal((await publish(exactLookup)).status,'STANDING_INQUIRY_DELIVERY_ACCEPTED');
 assert.equal(new Set(publications).size,1);
 assert.deepEqual(notice,{...identity,kind:STANDING_INQUIRY_WAKE_KIND});
 const {options,calls}=fixture();
 const leases=new Set();
 let claims=0, ordinaryLedgerCalls=0, recordAttempts=0;
 bindExternalUniverseEvidenceQueue({queue,invokeLedger:async()=>{ordinaryLedgerCalls++;},standingInquiry:{
  admitsOwner:owner=>owner===identity.owner_id,
  invokeLedger:async(phase,request)=>{
   assert.notEqual(request.worker_lease_id,worker_lease_id);
   leases.add(request.worker_lease_id);
   const binding={...request,verified_current_gap:false,original_job_created:false,execution_authorized:false,
    installation_authorized:false,production_changed:false};
   if(!Object.entries(identity).every(([k,v])=>request[k]===v))
    return {...binding,status:'EXACT_STANDING_INQUIRY_HELD'};
   if(phase==='readback')return {...binding,...(persisted??{status:'EXACT_STANDING_INQUIRY_RECEIPT_NOT_FOUND'})};
   if(phase==='claim'){
    addressed=request.claim_id; claims++;
    return {...claim,...binding};
   }
   if(phase==='authorize')return {...binding,status:'EXACT_STANDING_INQUIRY_STAGE_AUTHORIZED',model_inquiry_authorized:true};
   assert.equal(phase,'record');
   recordAttempts++;
   const {worker_lease_id:_lease,...readback}=receipt;
   persisted=readback;
   throw Error('fixture lost write reply after durable commit');
  },
  run:args=>advance({...options,...args})
 }});
 assert.equal((await callback(notice,{topicName:'other-topic'})).status,'UNIVERSE_EXTERNAL_EVIDENCE_TOPIC_REJECTED');
 assert.equal((await callback({...notice,owner_id:id(999)},{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC})).status,
  'STANDING_INQUIRY_DELIVERY_REJECTED');
 assert.equal((await callback({...notice,claim_id:id(999)},{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC})).status,
  'EXACT_STANDING_INQUIRY_HELD');
 assert.deepEqual(calls,{source:0,model:0,record:0});
 for(let i=0;i<2;i++){
  const result=await callback(notice,{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC});
  assert.deepEqual(result,{status:'OWNER_SCHEDULED_CAPABILITY_INQUIRY_RECORDED',execution_authorized:false});
 }
 assert.equal(addressed,identity.claim_id);
 assert.equal(claims,1);
 assert.equal(recordAttempts,1);
 assert.equal(ordinaryLedgerCalls,0);
 assert.equal(leases.size,3);
 assert.equal(persisted.inquiry_receipt_sha256,receipt.inquiry_receipt_sha256);
 assert.deepEqual(calls,{source:1,model:1,record:0});
});

test('temporary exact Ledger uncertainty keeps authenticated delivery retryable',async()=>{
 const {worker_lease_id,...notice}=scope;
 let callback;
 bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback(fn){callback=fn;}},
  invokeLedger:async()=>assert.fail('ordinary Ledger lane not authorized'),standingInquiry:{
   invokeLedger:async(_phase,request)=>({...invariant,...request,status:'EXACT_STANDING_INQUIRY_BUSY'}),
   run:args=>advance({...fixture().options,...args})
  }});
 await assert.rejects(callback({...notice,kind:STANDING_INQUIRY_WAKE_KIND},{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC}),
  /EXACT_STANDING_INQUIRY_BUSY/);
});

test('the unacknowledged parent recovers a saved schedule when child publication fails before acceptance',async()=>{
 const {owner_id,claim_id,evidence_fingerprint,event_id}=scope;
 const intent={owner_id,claim_id,evidence_fingerprint,intent_id:id(50)};
 const flags={execution_authorized:false,installation_authorized:false,production_changed:false,
  verified_current_gap:false,original_job_created:false};
 let parent,callback,scheduleWrites=0,childPublications=0;
 const calls=[];
 const queue={handleNodeCallback(fn){callback=fn;return fn;},async send(_topic,msg,options){
  parent=msg;
  assert.equal(options.idempotencyKey,'standing-schedule:'+intent.intent_id);
  return {messageId:'fixture-parent'};
 }};
 const inv=async (phase,payload)=>{
  calls.push(phase);
  if(phase==='stage'){
   assert.equal(payload.proposal.p_owner_id,owner_id);
   return {...flags,...intent,status:'EXACT_STANDING_SCHEDULE_INTENT_STAGED'};
  }
  assert.deepEqual(payload,intent);
  if(scheduleWrites===0)scheduleWrites++;
  return {...flags,...intent,event_id,status:'EXACT_STANDING_SCHEDULE_COMMITTED'};
 };
 bindExternalUniverseEvidenceQueue({queue,invokeLedger:async()=>assert.fail('unrelated Ledger lane'),standingInquiry:{
  invokeIntent:inv,publishInquiry:async packet=>{
   assert.deepEqual(packet,{owner_id,claim_id,evidence_fingerprint,expected_event_id:event_id});
   if(++childPublications===1)throw Error('publication stopped before acceptance');
   return {status:'STANDING_INQUIRY_DELIVERY_ACCEPTED',event_id,execution_authorized:false};
  }
 }});
 const result=await queueGovernedStandingScheduleCommit({
  proposal:{p_owner_id:owner_id,p_claim_id:claim_id,p_evidence_fingerprint:evidence_fingerprint},
  invokeIntent:inv,publish:(notice,options)=>queue.send(EXTERNAL_UNIVERSE_EVIDENCE_TOPIC,notice,options)
 });
 assert.equal(result.status,'STANDING_SCHEDULE_COMMIT_ACCEPTED');
 assert.deepEqual(parent,{...intent,kind:STANDING_SCHEDULE_COMMIT_KIND});
 assert.deepEqual(calls,['stage']);
 assert.equal(scheduleWrites,0);
 const metadata={topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC};
 await assert.rejects(callback(parent,metadata),/stopped before acceptance/);
 assert.equal(scheduleWrites,1);
 assert.equal((await callback(parent,metadata)).status,'STANDING_INQUIRY_DELIVERY_ACCEPTED');
 assert.deepEqual(calls,['stage','commit','commit']);
 assert.equal(scheduleWrites,1);
 assert.equal(childPublications,2);
});
