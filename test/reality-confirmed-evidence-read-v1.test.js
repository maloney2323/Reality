import test from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {returnConfirmedEvidenceRead} from '../src/reality-governed-auto-trigger-v1.0.js';
import {collectOptionalChatEvidence,incidentReadCheck} from '../src/reality-chat-optional-evidence-v1.js';

const project='a'.repeat(20),ownerId=randomUUID(),shiftId=randomUUID(),incident=randomUUID();
const db={url:'https://'+project+'.supabase.co',project,strictSecrets:true,secretKey:'fixture'};
const env={VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
 REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID:ownerId,REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID:shiftId,
 REALITY_RELEASE_CONTROL_DB_PROJECT_REF:project,REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:project,
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project};
for(const flag of ['SHARED_BENCHMARK_STAGING','EVENT_TRIGGER','ENGINE_SHADOW','SHARED_CONTINUITY_GUARD','EVENT_RESUME_SHADOW'])
 env['REALITY_FINAL_LOOP_'+flag+'_ENABLED']='true';
const common={env,db,ownerId,shiftId,source:'CHAT_OPERATIONAL_INCIDENTS',failure:'UNAVAILABLE',confirm:async()=>'UNAVAILABLE'};
const receipt={status:'CONFIRMED_EVIDENCE_READ_RECORDED',owner_id:ownerId,shift_id:shiftId,incident_id:incident,
 source:common.source,failure:common.failure,cause_verified:false,execution_authorized:false,replay_authorized:false,
 installation_authorized:false,receipt_sha256:'sha256:'+'b'.repeat(64),evidence_sha256:'sha256:'+'c'.repeat(64)};
test('Chat distinguishes timeout, bad data and unreachable reads without raw provider errors',async()=>{
 const ctx=await collectOptionalChatEvidence([()=>{throw Error('private error')},()=>null,()=>new Promise(()=>{})]
  .map((read,i)=>({id:'src'+i,read,validate:Array.isArray,fallback:[]})),{timeoutMs:10});
 assert.deepEqual(ctx.failures,{src0:'UNAVAILABLE',src1:'INVALID_RESPONSE',src2:'TIMEOUT'});
 assert.doesNotMatch(JSON.stringify(ctx),/private error/);
});
test('no escalation on recovered reads, mismatched scope, inspection data or unknown failures',async()=>{
 let calls=0;
 for(const patch of [{confirm:()=>null},{confirm:()=>{throw Error()}},{confirm:()=>'TIMEOUT'},
  {ownerId:randomUUID()},{shiftId:randomUUID()},{source:'RELEASE_SWITCH'},{failure:'SECRET'},{env:{...env,VERCEL_ENV:'production'}}]){
  const result=await returnConfirmedEvidenceRead({...common,...patch,call:()=>calls++});
  assert.equal(result.wake_queued,false);
 }
 assert.equal(calls,0);
});
test('duplicate and uncertain writes never submit another wake',async()=>{
 for(const patch of [{owner_id:randomUUID()},{shift_id:randomUUID()},{receipt_sha256:'bad'},
  {source:'wrong'},{failure:'TIMEOUT'},{execution_authorized:true},{cause_verified:true},
  {status:'EXISTING_EVIDENCE_RECONCILE_ONLY'},null]){
  let calls=0;
  const out=await returnConfirmedEvidenceRead({...common,call:async()=>{
   calls++;if(!patch)throw Error('response lost');return {...receipt,...patch};
  }});
  assert.equal(calls,1);assert.equal(out.wake_queued,false);
 }
});
test('same RPC transport for both sources, matching durable receipt required on return',async()=>{
 for(const source of ['CHAT_OPERATIONAL_INCIDENTS','RELEASE_DIAGNOSTIC'])for(const mode of ['ok','lost','stale','held']){
  const calls=[];
  const out=await returnConfirmedEvidenceRead({...common,source,fetchImpl:async(url,init)=>{
   const body=JSON.parse(init.body);
   calls.push(url.split('/').at(-1));
   if(calls.length===1)return Response.json({...receipt,source});
   assert.equal(body.p_receipt_sha256,receipt.receipt_sha256);
   if(mode==='held')return Response.json({status:'CONFIRMED_READ_RECONCILE_ONLY',wake_queued:false,execution_authorized:false});
   if(mode==='lost')throw Error('private response lost');
   return Response.json({status:'CONFIRMED_READ_DIAGNOSTIC_QUEUED',wake_queued:true,event_id:randomUUID(),
    incident_id:mode==='stale'?randomUUID():incident,receipt_sha256:receipt.receipt_sha256,
    execution_authorized:false,replay_authorized:false});
  }});
  assert.deepEqual(calls,['reality_record_confirmed_evidence_read_v1','reality_return_confirmed_evidence_read_v1']);
  assert.equal(out.wake_queued,mode==='ok'?true:mode==='held'?false:null);
  assert.equal(out.replay_authorized,false);
 }
});
test('a missing continuity read and a failed incident briefing do not corroborate each other',async()=>{
 const nested={shift_continuity_read_status:'OWNER_SHIFT_CONTINUITY_EVIDENCE_UNAVAILABLE'};
 const ok={shift_continuity_read_status:'OWNER_SHIFT_CONTINUITY_INCIDENTS_VERIFIED_READ_ONLY'};
 for(const [first,second,expected] of [[nested,null,null],[null,nested,null],[nested,ok,null],[nested,nested,'UNAVAILABLE'],[null,null,'UNAVAILABLE']]){
  const values=[first,second];
  const readers=[{id:'operational_incidents',validate:Boolean,fallback:null,read:()=>{
   const item=values.shift();if(!item)throw Error('briefing unavailable');return item;
  }}];
  const ctx=await collectOptionalChatEvidence(readers);
  const check=incidentReadCheck(ctx,readers,100);
  assert.equal(await check.confirm(),expected);
  assert.equal(values.length,0);
  assert.equal(incidentReadCheck({values:{operational_incidents:ok}},readers,100),null);
  assert.equal(incidentReadCheck({values:{}},readers,100),null);
 }
});
