import test from 'node:test';
import assert from 'node:assert/strict';
import {bindPpfOpenAiTrial,PPF_TRIAL_MODEL} from '../src/reality-isolate-ppf-openai-trial-v1.js';
const owner='10000000-0000-4000-8000-000000000001';
const trial={trial:'10000000-0000-4000-8000-000000000002',owner,deployment:'dpl_TestPreview',attestation:'a'.repeat(64),key:'fixture'};
const db={project:'txqgqqievsttobujcsli',url:'https://txqgqqievsttobujcsli.supabase.co',strictSecrets:true,secretKey:'fixture'};
const body=(name)=>JSON.stringify({model:PPF_TRIAL_MODEL,input:[{role:'user',content:'Evidence-only test fixture'}],
 text:{format:{type:'json_schema',name,strict:true,schema:{type:'object'}}},store:false,max_output_tokens:100});
const saved={id:'resp_fixture',model:PPF_TRIAL_MODEL,status:'completed',output:[]};
test('reasoning and final review reuse exact saved results, not Github consent or provider',async()=>{
 const calls=[];
 const transport=bindPpfOpenAiTrial({trial,db,owner,lane:'universe',exactEmployee:true,fetchImpl:async(url,options)=>{
  calls.push(url);
  assert.equal(url,db.url+'/rest/v1/rpc/reality_isolate_exact_employee_provider_checkpoint_v1');
  assert.equal(JSON.parse(options.body).p_trial,trial.trial);
  return Response.json({state:'COMPLETED',response:saved});
 }});
 for(const name of ['reality_standalone_universe_inquiry','reality_universe_draft_signal_review'])
  assert.deepEqual(await (await transport.fetchImpl('https://api.openai.com/v1/responses',{method:'POST',body:body(name)})).json(),saved);
 await assert.rejects(() => transport.fetchImpl('https://api.openai.com/v1/responses',{method:'POST',body:body('reality_verifier_recheck')}),
  /EXACT_EMPLOYEE_MODEL_OPERATION_NOT_PERMITTED/);
 assert.equal(calls.length,2);
 assert.throws(()=>bindPpfOpenAiTrial({trial,db,owner,lane:'chat',exactEmployee:true}),/PPF_OPENAI_TRIAL_SCOPE_NOT_CURRENT/);
});