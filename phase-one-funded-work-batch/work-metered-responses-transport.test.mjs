import test from 'node:test';
import assert from 'node:assert/strict';
import {bindWorkBatchMeteredResponsesTransport} from './work-metered-responses-transport.mjs';
const root='https://api.openai.com/v1/responses',model='gpt-5.4-2026-03-05';
const h=c=>'sha256:'+c.repeat(64);
const scope={owner_id:'11111111-1111-1111-1111-111111111111',trial_id:'22222222-2222-2222-2222-222222222222',
 deployment_id:'dpl_WorkBatchFixture',capability:'a'.repeat(64),archive_receipt_sha256:h('1'),snapshot_sha256:h('2')};
const evidence=Array.from({length:8},(_,i)=>({id:'evidence_'+(i+1),observation:'fixture '+i}));
const payload={model,store:false,max_output_tokens:1450,text:{format:{type:'json_schema',name:'reality_standalone_universe_inquiry',strict:true}},
 input:[{role:'system',content:'fixture scope'}, {role:'user',content:JSON.stringify({evidence})}]};
const call={method:'POST',redirect:'error',body:JSON.stringify(payload)};
const valid={id:'resp_fixture',model,status:'completed',output:[],usage:{input_tokens:100,output_tokens:20}};
const reply=x=>new Response(JSON.stringify(x),{headers:{'content-type':'application/json'}});
function fixture({initial='ready',providerFailure=false,denyBudget=false}={}){
 let state=initial;const operations=[];const outbound=[];
 const run=bindWorkBatchMeteredResponsesTransport({scope,apiKey:'fixture-only',expectedEvidence:evidence,async invokePermit(p){
  operations.push(p.p_phase);
  if(p.p_phase==='preflight'){
   if(state==='no grant')return null;
   if(state==='saved')return {status:'WORK_BATCH_MODEL_RESPONSE_RECOVERED',model_call_allowed:false,response:valid};
   if(state==='reserved')return {status:'WORK_BATCH_MODEL_REPLY_UNCERTAIN',model_call_allowed:false};
   return {status:'WORK_BATCH_TOKEN_COUNT_ONLY',model_call_allowed:false};
  }
  if(p.p_phase==='reserve'){
   assert.equal(p.p_input,100);assert.equal(p.p_output,1450);
   if(denyBudget)return null;
   state='reserved';
   return {status:'WORK_BATCH_MODEL_CALL_RESERVED',model_call_allowed:true,execution_authorized:false,
    attempt_id:p.p_attempt,trial_id:p.p_trial,event_id:p.p_trial,request_sha256:p.p_request};
  }
  assert.equal(p.p_phase,'record'); assert.deepEqual(p.p_response,valid);state='saved';
  return {status:'WORK_BATCH_MODEL_RESPONSE_SAVED',attempt_id:p.p_attempt,model_call_allowed:false};
 },async fetchImpl(url,options){
  outbound.push(url);assert.equal(options.headers.authorization,'Bearer fixture-only');
  if(url===root+'/input_tokens')return reply({object:'response.input_tokens',input_tokens:100});
  if(providerFailure)throw Error('lost after delivery');
  return reply(valid);
 }});
 return {run,operations,outbound};
}
test('approval gates even token counting; denied or uncertain exposure is not retried',async()=>{
 for(const initial of ['no grant','reserved']){
  const f=fixture({initial});assert.equal((await f.run(root,call)).status,403);
  assert.deepEqual(f.outbound,[]);
 }
 const x=fixture({providerFailure:true});await assert.rejects(x.run(root,call),/lost after delivery/);
 assert.equal((await x.run(root,call)).status,403);
 assert.deepEqual(x.outbound,[root+'/input_tokens',root]);
});
test('one reserved response is saved before release and retry makes no extra provider call',async()=>{
 const f=fixture();assert.deepEqual(await (await f.run(root,call)).json(),valid);assert.deepEqual(await (await f.run(root,call)).json(),valid);
 assert.deepEqual(f.operations,['preflight','reserve','record','preflight']);
 assert.deepEqual(f.outbound,[root+'/input_tokens',root]);
});
test('overspend or altered evidence schema cannot reach generation',async()=>{
 const denied=fixture({denyBudget:true});assert.equal((await denied.run(root,call)).status,403);assert.deepEqual(denied.outbound,[root+'/input_tokens']);
 const altered=fixture();assert.equal((await altered.run(root,{...call,body:JSON.stringify({...payload,tools:[{}]})})).status,403);
 assert.equal(altered.outbound.length,0);assert.equal(altered.operations.length,0);
});

test('value-of-information selection, revision and final review all use the same funded member and cap', async()=>{
 const member={...scope,event_id:'33333333-3333-3333-3333-333333333333',
  claim_id:'44444444-4444-4444-4444-444444444444',evidence_receipt_sha256:h('3')};
 const calls=new Map(),stages=[],outbound=[];
 for(const [memberStage,name,n,context] of [
  ['select','reality_universe_select_evidence',100,{options:[{id:'read_1'}],universe_ppf:{}}],
  ['revise','reality_standalone_universe_inquiry',1450,{universe_ppf:{}}],
  ['review','reality_universe_draft_signal_review',760,{proposal:{mode:'defer'}}]
 ]){
  const input=evidence.slice(0,2);
  const transport=bindWorkBatchMeteredResponsesTransport({scope:member,memberStage,expectedEvidence:input,apiKey:'fixture-only',
   async invokePermit(p){
    assert.equal(p.p_event,member.event_id);assert.equal(p.p_claim,member.claim_id);
    assert.equal(p.p_evidence,member.evidence_receipt_sha256);assert.equal(p.p_trial,scope.trial_id);
    if(p.p_phase==='preflight'){
     const saved=calls.get(p.p_request);
     return saved?.ready?{status:'WORK_BATCH_MODEL_RESPONSE_RECOVERED',model_call_allowed:false,response:valid}:
      {status:'WORK_BATCH_TOKEN_COUNT_ONLY',model_call_allowed:false};
    }
    if(p.p_phase==='reserve'){
     // The native RPC enforces the actual cumulative cap. Model callback
     // fixture denies further generation once this same trial is consumed.
     if(calls.size===2)return null;
     calls.set(p.p_request,{ready:false});stages.push(memberStage);
     return {status:'WORK_BATCH_MODEL_CALL_RESERVED',model_call_allowed:true,execution_authorized:false,
      event_id:p.p_event,trial_id:p.p_trial,attempt_id:p.p_attempt,request_sha256:p.p_request};
    }
    calls.get(p.p_request).ready=true;
    return {status:'WORK_BATCH_MODEL_RESPONSE_SAVED',attempt_id:p.p_attempt,model_call_allowed:false};
   },
   async fetchImpl(u){outbound.push(u);return u.endsWith('/input_tokens')?
    reply({object:'response.input_tokens',input_tokens:100}):reply(valid);}
  });
  const req={...call,body:JSON.stringify({...payload,max_output_tokens:n,
   text:{format:{type:'json_schema',name,strict:true}},
   input:[payload.input[0],{role:'user',content:JSON.stringify({evidence:input,...context})}]})};
  assert.equal((await transport(root,req)).status,memberStage==='review'?403:200);
  if(memberStage!=='review')assert.equal((await transport(root,req)).status,200);
 }
 assert.deepEqual(stages,['select','revise']);
 assert.equal(outbound.filter(x=>x===root).length,2);
});
