import test from 'node:test';
import assert from 'node:assert/strict';
import {bindPpfOpenAiTrial,PPF_TRIAL_MODEL} from '../src/reality-isolate-ppf-openai-trial-v1.js';
const project='txqgqqievsttobujcsli';
const trial={trial:'f0000000-0000-4000-8000-000000000001',owner:'f0000000-0000-4000-8000-000000000002',attestation:'a'.repeat(64),deployment:'dpl_FixtureTestOnly',key:'fixture-only'};
const db={project,url:'https://'+project+'.supabase.co',strictSecrets:true,secretKey:'fixture-only'};
const generation='https://api.openai.com/v1/responses';
function fixture({prior=null,bad=false,loseWrite=false,loseAllWrites=false}={}){
 let paid=0,reserved=0,writes=0,saved=prior;
 const run=bindPpfOpenAiTrial({trial,db,owner:trial.owner,lane:'universe',fetchImpl:async(url,opts)=>{
  const p=JSON.parse(opts.body);
  if(url.endsWith('_github_evidence_intake_v1')){
   if(p.p_phase==='provider_checkpoint_read')return Response.json(saved??{state:'NEW'});
   writes++;
   if(!loseAllWrites)saved=p.p_payload.response?{state:'COMPLETED',response:p.p_payload.response}:{state:'HELD'};
   if(loseAllWrites||loseWrite&&writes===1)throw Error('fixture lost write acknowledgment');
   return Response.json({state:p.p_payload.state});
  }
  if(url.endsWith('_reserve_ppf_openai_trial_v1')){
   if(!p.p_attempt)return Response.json({status:'TOKEN_COUNT_ONLY',trial_id:trial.trial,request_sha256:p.p_request_sha256});
   reserved++;saved={state:'HELD'};
   const cost=Math.ceil((55*p.p_input_tokens+248*p.p_max_output_tokens)/10);
   return Response.json({status:'TRIAL_CALL_RESERVED',trial_id:trial.trial,attempt_id:p.p_attempt,request_sha256:p.p_request_sha256,
    reserved_microusd:cost,total_reserved_microusd:cost});
  }
  if(url===generation+'/input_tokens')return Response.json({object:'response.input_tokens',input_tokens:50});
  assert.equal(url,generation);paid++;
  if(bad)return new Response(null,{status:429});
  return Response.json({id:'resp_fixture',status:'completed',model:PPF_TRIAL_MODEL,output:[
   {type:'reasoning',summary:[{text:'must not be stored'}]},
   {type:'message',content:[{type:'output_text',text:'{"reason":"fixture"}'}]}]});
 }});
 return {dispatch:()=>run.fetchImpl(generation,{method:'POST',body:JSON.stringify({
  model:PPF_TRIAL_MODEL,input:[{role:'user',content:'fixture only'}],store:false,max_output_tokens:40})}),
  read:()=>({paid,reserved,writes,saved})};
}
test('recover the saved output after a lost worker response without a second provider call',async()=>{
 const t=fixture({loseWrite:true});const first=await (await t.dispatch()).json();const replay=await (await t.dispatch()).json();
 assert.deepEqual(first,replay);assert.equal(t.read().paid,1);assert.equal(t.read().reserved,1);assert.equal(t.read().writes,2);
 assert.equal(JSON.stringify(t.read().saved).includes('must not be stored'),false);
});
test('legacy reservation lacking a response never contacts the provider',async()=>{
 const t=fixture({prior:{state:'HELD'}});assert.equal((await t.dispatch()).status,409);assert.equal(t.read().paid,0);assert.equal(t.read().reserved,0);
});
test('losing both durable writes cannot authorize repeating a possibly billed call',async()=>{
 const t=fixture({loseAllWrites:true});await assert.rejects(t.dispatch(),/RESPONSE_READBACK_UNCONFIRMED/);
 assert.equal((await t.dispatch()).status,409);assert.equal(t.read().paid,1);
});
test('provider error is held, not inferred from an empty finding or retried',async()=>{
 const t=fixture({bad:true});assert.equal((await t.dispatch()).status,409);assert.equal((await t.dispatch()).status,409);assert.equal(t.read().paid,1);
});
