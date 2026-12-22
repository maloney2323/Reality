import test from 'node:test';
import assert from 'node:assert/strict';
import {bindPpfOpenAiTrial,readPpfOpenAiTrial,PPF_TRIAL_MODEL} from '../src/reality-isolate-ppf-openai-trial-v1.js';
const id=n=>'a1000000-0000-4000-8000-'+String(n).padStart(12,'0');
const project='txqgqqievsttobujcsli';
const db={strictSecrets:true,project,url:'https://'+project+'.supabase.co',secretKey:'local-fixture-only'};
const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,VERCEL_DEPLOYMENT_ID:'dpl_UnitFixtureOnly',
 REALITY_ISOLATE_PPF_OPENAI_TRIAL:JSON.stringify({owner:id(1),trial:id(2),attestation:'a'.repeat(64),count_is_free:true}),
 REALITY_ISOLATE_PPF_OPENAI_TRIAL_KEY:'sk-synthetic_trial_credential'};
const trial=readPpfOpenAiTrial(env),url='https://api.openai.com/v1/responses';
const input={model:PPF_TRIAL_MODEL,store:false,max_output_tokens:400,input:[{role:'user',content:'Synthetic evidence only.'}]};
const call=(mock,body=input,endpoint=url)=>mock.fetchImpl(endpoint,{method:'POST',body:JSON.stringify(body)});
function fixture(mode){
 const calls=[],reservations=new Set();
 const bound=bindPpfOpenAiTrial({trial,db,owner:id(1),lane:'chat',makeId:()=>id(3),fetchImpl:async(endpoint,options)=>{
  calls.push(endpoint);
  const b=JSON.parse(options.body);
  if(endpoint===url+'/input_tokens'){
   if(mode==='count failure')return new Response(null,{status:503});
   assert.deepEqual(b,{model:input.model,input:input.input});
   return Response.json({object:'response.input_tokens',input_tokens:1000});
  }
  if(endpoint===url){
   if(mode==='transport loss')throw Error('provider reply lost');
   return Response.json({status:'completed'});
  }
  const same={trial_id:b.p_trial,request_sha256:b.p_request_sha256};
  if(!b.p_attempt)return Response.json(mode==='scope closed'?null:{...same,status:'TOKEN_COUNT_ONLY'});
  if(reservations.has(b.p_attempt))return Response.json(null);
  reservations.add(b.p_attempt);
  if(mode==='reservation loss')throw Error('database reply lost');
  return Response.json({...same,status:'TRIAL_CALL_RESERVED',attempt_id:b.p_attempt,
   total_reserved_microusd:15420,reserved_microusd:15420});
 }});
 return {calls,reservations,bound};
}
test('disabled by default; missing, foreign preview/session and database reject before token disclosure',()=>{
 assert.equal(readPpfOpenAiTrial({}),null);
 for(const args of [{...env,VERCEL_ENV:'production'},{...env,VERCEL_DEPLOYMENT_ID:''},
  {...env,REALITY_ISOLATE_PPF_OPENAI_TRIAL_KEY:undefined}])
  assert.throws(()=>readPpfOpenAiTrial(args),/NOT_CONFIGURED/);
 assert.throws(()=>bindPpfOpenAiTrial({trial,owner:id(9),lane:'chat',db}),/SCOPE_NOT_CURRENT/);
 assert.throws(()=>bindPpfOpenAiTrial({trial,owner:id(1),lane:'chat',db:{...db,project:'foreign'}}),/SCOPE_NOT_CURRENT/);
});
test('wrong snapshot, tools, conversation continuation and premium tier cannot reach provider or meter',async()=>{
 const f=fixture();
 for(const extras of [{model:'gpt-5.4'}, {store:true},{previous_response_id:'resp_fixture'},
  {tools:[{type:'web_search'}]},{service_tier:'priority'},{stream:true},{max_output_tokens:6000},
  {input:[{role:'user',content:[{type:'input_image',image_url:'https://example.test'}]}]}])
  await assert.rejects(call(f.bound,{...input,...extras}),/REQUEST_NOT_SUPPORTED/);
 await assert.rejects(call(f.bound,input,url+'/resp_example'),/REQUEST_NOT_SUPPORTED/);
 assert.deepEqual(f.calls,[]);
});
test('closed/expired grant cannot count or generate; invalid count never reserves',async()=>{
 const f=fixture('scope closed');
 await assert.rejects(call(f.bound),/CAP_OR_AUTHORITY_UNAVAILABLE/);
 assert.equal(f.calls.length,1);
 const g=fixture('count failure');
 await assert.rejects(call(g.bound),/COUNT_NOT_ESTABLISHED/);
 assert.equal(g.reservations.size,0);assert.equal(g.calls.includes(url),false);
});
test('lost reservation response and duplicate attempt fail closed; ambiguous generation is not refunded',async()=>{
 const f=fixture('reservation loss');
 await assert.rejects(call(f.bound),/CAP_OR_AUTHORITY_UNAVAILABLE/);
 await assert.rejects(call(f.bound),/CAP_OR_AUTHORITY_UNAVAILABLE/);
 assert.equal(f.reservations.size,1);assert.equal(f.calls.includes(url),false);
 const g=fixture('transport loss');
 await assert.rejects(call(g.bound),/provider reply lost/);
 await assert.rejects(call(g.bound),/CAP_OR_AUTHORITY_UNAVAILABLE/);
 assert.equal(g.calls.filter(x=>x===url).length,1);
 assert.equal(g.reservations.size,1);
});

test('active GitHub trial rejects simultaneous source bindings before any provider, Ledger, or queue read',async()=>{
 const {configureIsolatedExternalUniverse}=await import('../src/reality-isolated-external-universe-host-v1.js');
 const {configureIsolatedIndependentOutcomeVerifier,checkIsolatedPublicPpfGitHubTransport}=
  await import('../src/reality-isolated-external-outcome-verifier-host-v1.js');
 const active={...env,REALITY_ISOLATE_GITHUB_DISCOVERY:'1'};
 const never=()=>assert.fail('No network lookup/queue is allowed in a conflicting trial');
 for(const key of ['REALITY_ISOLATE_EXTERNAL_UNIVERSE_DELIVERY','REALITY_ISOLATE_CALENDAR_EXACT_ACCESS',
  'REALITY_ISOLATE_CALENDAR_PAGE_ACCESS','REALITY_ISOLATE_EXACT_RELEASE_OBSERVATION',
  'REALITY_ISOLATE_EXACT_BUSINESS_OBSERVATION','REALITY_ISOLATE_INDEPENDENT_OUTCOME_VERIFIER',
  'REALITY_ISOLATE_PPF_RELEASE_CHAT_ATTESTATION']) {
  const conflict={...active,[key]:'{}'};
  assert.throws(()=>readPpfOpenAiTrial(conflict),/REQUIRES_EXCLUSIVE_SOURCE/);
  await assert.rejects(configureIsolatedExternalUniverse({env:conflict,fetchImpl:never,makeQueue:never,readDatabase:never}),
   /REQUIRES_EXCLUSIVE_SOURCE/);
  await assert.rejects(configureIsolatedExternalUniverse({mode:'calendar',env:conflict,fetchImpl:never,makeQueue:never,readDatabase:never}),
   /REQUIRES_EXCLUSIVE_SOURCE/);
 }
 await assert.rejects(configureIsolatedExternalUniverse({mode:'calendar',env:active,fetchImpl:never,makeQueue:never,readDatabase:never}),
  /NOT_CONFIGURED/);
 await assert.rejects(configureIsolatedIndependentOutcomeVerifier({env:{...active,REALITY_ISOLATE_INDEPENDENT_OUTCOME_VERIFIER:'{}'},
  fetchImpl:never,makeQueue:never,readDatabase:never}),/NOT_CONFIGURED/);
 assert.equal(await checkIsolatedPublicPpfGitHubTransport({env:active,fetchImpl:never}),null);
});


test('explicit existing preview key is never a fallback and pins both requests to the approved provider project',async()=>{
 const {REALITY_ISOLATE_PPF_OPENAI_TRIAL_KEY:dedicated,...preview}=env;
 const project='proj_fixture_isolate';
 const fake='sk-fixture_preview_key_not_real';
 const legacy={...preview,REALITY_ISOLATE_GITHUB_DISCOVERY:'1',REALITY_STANDALONE_OPENAI_API_KEY:fake,
  OPENAI_API_KEY:'sk-fixture_not_used_production'};
 const oldPlan=JSON.parse(legacy.REALITY_ISOLATE_PPF_OPENAI_TRIAL);
 const specify=(patch={})=>({...legacy,REALITY_ISOLATE_PPF_OPENAI_TRIAL:JSON.stringify({
  ...oldPlan,credential_source:'EXISTING_ISOLATED_PREVIEW',provider_project:project,...patch
 })});
 assert.equal(readPpfOpenAiTrial({REALITY_STANDALONE_OPENAI_API_KEY:fake}),null);
 assert.throws(()=>readPpfOpenAiTrial(legacy),/NOT_CONFIGURED/);
 for(const bad of [specify({provider_project:null}),specify({provider_project:'production'}),
  specify({credential_source:'OPENAI_API_KEY'}),
  {...specify(),REALITY_STANDALONE_OPENAI_API_KEY:undefined},
  {...specify(),VERCEL_ENV:'production'},
  {...specify(),VERCEL_GIT_COMMIT_REF:'main'},
  {...specify(),REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'different'},
  {...specify(),REALITY_ISOLATE_GITHUB_DISCOVERY:undefined},
  {...specify(),REALITY_ISOLATE_PPF_OPENAI_TRIAL_KEY:dedicated}])
  assert.throws(()=>readPpfOpenAiTrial(bad),/NOT_CONFIGURED/);
 const selected=readPpfOpenAiTrial(specify());
 for(const lane of ['chat','universe']){
  const order=[];
  let permitted=false;
  const route=bindPpfOpenAiTrial({trial:selected,db,owner:id(1),lane,makeId:()=>id(3),
   fetchImpl:async(endpoint,options)=>{
    const body=JSON.parse(options.body);
    if(endpoint.startsWith(db.url)){
     assert.equal(options.headers['OpenAI-Project'],undefined);
     if(endpoint.endsWith('/reality_isolate_github_evidence_intake_v1')){
      assert.equal(lane,'universe');
      if(body.p_phase==='provider_checkpoint_read'){
       order.push('checkpoint read');
       return Response.json({state:'NEW'});
      }
      assert.equal(body.p_phase,'provider_checkpoint_write');
      assert.equal(body.p_payload.state,'COMPLETED');
      assert.equal(body.p_payload.attempt_id,id(3));
      order.push('checkpoint save');
      return Response.json({state:'COMPLETED'});
     }
     assert.equal(body.p_lane,lane);
     order.push(body.p_attempt?'reserve':'consent');
     if(!permitted)return Response.json(null);
     const exact={trial_id:body.p_trial,request_sha256:body.p_request_sha256};
     if(!body.p_attempt)return Response.json({...exact,status:'TOKEN_COUNT_ONLY'});
     return Response.json({...exact,status:'TRIAL_CALL_RESERVED',attempt_id:body.p_attempt,
      reserved_microusd:15420,total_reserved_microusd:15420});
    }
    assert.equal(options.headers['OpenAI-Project'],project);
    assert.equal(options.headers.authorization,'Bearer '+fake);
    order.push(endpoint===url?'generate':'count');
    return Response.json(endpoint===url?{status:'completed',model:PPF_TRIAL_MODEL,id:'resp_fixture',
     output:[{type:'message',content:[{type:'output_text',text:'{}'}]}]}:
     {object:'response.input_tokens',input_tokens:1000});
   }});
  await assert.rejects(call(route),/CAP_OR_AUTHORITY_UNAVAILABLE/);
  assert.deepEqual(order,lane==='universe'?['checkpoint read','consent']:['consent']);
  order.length=0;
  permitted=true;
  assert.equal((await call(route)).ok,true);
  assert.deepEqual(order,lane==='universe'?['checkpoint read','consent','count','reserve','generate','checkpoint save']:
   ['consent','count','reserve','generate']);
 }
});
