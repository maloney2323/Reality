import test from 'node:test';
import assert from 'node:assert/strict';
import {advanceExactStandingCapabilityInquiry as advance} from '../src/reality-standing-scheduled-capability-inquiry-v1.js';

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
