import test from 'node:test';
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import {readFile} from 'node:fs/promises';
import sessionApi from '../api/reality/personal-session.js';
import chatApi from '../api/reality/personal-chat.js';
import horizonApi from '../api/reality/personal-time-horizon.js';
import qualifiedApi from '../api/reality/personal-qualified-capabilities.js';
const envKeys=['VERCEL_ENV','REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF',
 'REALITY_PERSONAL_CHAT_SUPABASE_URL','REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY',
 'REALITY_CHAT_RECEIPT_HMAC_KEY','REALITY_UNIVERSE_PERSISTENCE_ENABLED',
 'REALITY_CONTINUOUS_RELIABILITY_ENABLED','REALITY_SEMANTIC_REVIEW_ENABLED',
 'REALITY_DETECTOR_REPAIR_ENABLED','REALITY_RELIABILITY_EXTRACTION_ENABLED',
 'REALITY_DETECTOR_SHADOW_ENABLED','SUPABASE_URL','SUPABASE_SECRET_KEY',
 'REALITY_RELIABILITY_BENCHMARK_PROJECT_REF','REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF',
 'REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL','REALITY_ATOMIC_GOAL_PUBLICATION_ENABLED','OPENAI_API_KEY',
 'REALITY_STANDALONE_OPENAI_API_KEY','REALITY_GITHUB_TOKEN'];
function mockResponse(){
 const state={headers:{},status:null,payload:null};
 const r={state,setHeader(k,v){state.headers[k]=v;return r},
 status(n){state.status=n;return r},json(body){state.payload=body;return r},
 end(){return r}};
 return r;
}
function provider(){
 const messages=[],ledger=[],calls=[],user=crypto.randomUUID(),conversation=crypto.randomUUID();
 const access='access-token-fixture',refresh='refresh-token-fixture';
 let rejectHistory=false,serveOriginals=false,ownerValueFixture=null;
 const ownerValueModelInputs=[];
 const fetch=async(url,opts={})=>{
  const u=new URL(String(url)),method=opts.method||'GET';
  calls.push({path:u.pathname,method});
  if(u.hostname==='hvkfreoagbrphwghjajw.supabase.co'){
   if(u.pathname==='/auth/v1/token'){
    const body=JSON.parse(opts.body||'{}');
    if(body.email==='test@example.com'&&body.password==='correct'||body.refresh_token===refresh)
     return new Response(JSON.stringify({access_token:access,refresh_token:refresh,expires_in:3600}),{status:200});
    return new Response(JSON.stringify({error:'invalid'}),{status:400});
   }
   if(u.pathname==='/auth/v1/user'){
    if(opts.headers?.authorization!=='Bearer '+access)return new Response('{}',{status:401});
    return new Response(JSON.stringify({id:user,email:'test@example.com'}),{status:200});
   }
   if(u.pathname==='/auth/v1/logout')return new Response('{}',{status:200});
   if(serveOriginals&&u.pathname==='/rest/v1/rpc/reality_read_owner_qualified_capabilities_v1'){
    assert.equal(JSON.parse(opts.body).p_owner_id,user);
    assert.equal(opts.headers?.authorization,'Bearer test-only-preview-service-key');
    return Response.json([]);
   }
   if(serveOriginals&&u.pathname==='/rest/v1/rpc/reality_read_owner_riley_repair_original_v1'){
    assert.equal(JSON.parse(opts.body).p_owner_id,user);
    assert.equal(opts.headers?.authorization,'Bearer test-only-preview-service-key');
    return Response.json({status:'OWNER_SCOPED_UNATTENDED_REPAIR_ORIGINAL_READBACK',
     does_not_authorize_new_work:true,production_changed:false,jobs:[{
      original_work_id:'work:'+'a'.repeat(32),shift_id:conversation,
      source_ref:'https://github.com/example/repo/issues/7',phase:'SOURCE_ADMITTED',
      original_job_completed:false,production_changed:false
     }]});
   }
   if(ownerValueFixture&&u.pathname==='/rest/v1/rpc/reality_read_owner_shift_final_value_receipts_v1'){
    assert.equal(method,'POST');
    assert.deepEqual(JSON.parse(opts.body),{p_owner_id:user});
    assert.equal(opts.headers?.authorization,'Bearer test-only-preview-service-key');
    return Response.json(ownerValueFixture);
   }
   if(u.pathname==='/rest/v1/rpc/reality_read_execution_epoch'){
    const params=JSON.parse(opts.body||'{}');
    const ownerTurns=messages.filter(m=>m.user_id===params.p_user_id&&
     m.conversation_id===params.p_conversation_id&&m.role==='user');
    if(params.p_user_id!==user||!ownerTurns.length)
     return new Response(JSON.stringify([]),{status:200});
    return new Response(JSON.stringify([{
     goal_revision:0,goal_transition_event_id:null,
     user_message_revision:ownerTurns.length,
     latest_user_request_id:ownerTurns.at(-1).request_id
    }]),{status:200});
   }
   if(u.pathname==='/rest/v1/rpc/reality_publish_conversational_reply_v1'){
    const params=JSON.parse(opts.body||'{}');
    if(opts.headers?.authorization!=='Bearer test-only-preview-service-key')
     return new Response('{}',{status:403});
    const matching=messages.find(m=>m.id===params.p_user_message_id&&m.user_id===params.p_user_id&&
      m.conversation_id===params.p_conversation_id&&m.request_id===params.p_request_id&&m.role==='user');
    if(!matching||params.p_user_id!==user)return new Response(JSON.stringify({message:'CHAT_CONVERSATION_USER_MESSAGE_NOT_COMMITTED'}),{status:400});
    const existing=messages.find(m=>m.user_id===user&&m.conversation_id===params.p_conversation_id&&m.request_id===params.p_request_id&&m.role==='assistant');
    if(existing)return existing.content===params.p_content?
     new Response(JSON.stringify(existing.id),{status:200}):
     new Response(JSON.stringify({message:'CHAT_ATOMIC_ASSISTANT_ALREADY_PUBLISHED'}),{status:409});
    const latest=messages.filter(m=>m.user_id===user&&m.conversation_id===params.p_conversation_id&&m.role==='user').at(-1);
    if(latest?.request_id!==params.p_request_id)return new Response(JSON.stringify({message:'CHAT_NEWER_USER_MESSAGE_DURING_COGNITION_RETRY_NEW_TURN'}),{status:409});
    assert.equal(Object.hasOwn(params,'p_expected_goal_revision'),false);
    const id=crypto.randomUUID();
    messages.push({id,user_id:user,conversation_id:params.p_conversation_id,
     request_id:params.p_request_id,role:'assistant',content:params.p_content,created_at:new Date().toISOString()});
    return new Response(JSON.stringify(id),{status:200});
   }
   if(u.pathname==='/rest/v1/rpc/reality_publish_assistant_if_goal_current'){
    const params=JSON.parse(opts.body||'{}');
    // Matches the signed-in user's saved request and atomically stores exactly
    // the answer bound to the final direction Integrity receipt.
    const matching=messages.find(m=>m.user_id===params.p_user_id&&
     m.conversation_id===params.p_conversation_id&&
     m.request_id===params.p_request_id&&m.role==='user');
    const newest=messages.filter(m=>m.user_id===params.p_user_id&&
     m.conversation_id===params.p_conversation_id&&m.role==='user').at(-1);
    if(!matching||newest?.request_id!==params.p_request_id||
       params.p_expected_goal_revision!==0||
       params.p_expected_last_goal_event_id!==null||
       params.p_user_id!==user)
     return new Response(JSON.stringify({message:'CHAT_GOAL_CHANGED_DURING_COGNITION_RETRY_NEW_TURN'}),{status:409});
    const id=crypto.randomUUID();
    messages.push({id,user_id:user,conversation_id:params.p_conversation_id,
     request_id:params.p_request_id,role:'assistant',content:params.p_content,
     created_at:new Date().toISOString()});
    return new Response(JSON.stringify(id),{status:200});
   }
   if(u.pathname==='/rest/v1/universe_events'){
    if(method==='POST'){
     const evt=JSON.parse(opts.body);ledger.push(evt);
     return new Response(JSON.stringify([evt]),{status:201});
    }
    const id=u.searchParams.get('event_id')?.replace(/^eq\./,'');
    const root=u.searchParams.get('continuity_root_id')?.replace(/^eq\./,'');
    const worldline=u.searchParams.get('worldline_id')?.replace(/^eq\./,'');
    let subset=ledger.filter(e=>(!id||e.event_id===id)&&
      (!root||e.continuity_root_id===root)&&(!worldline||e.worldline_id===worldline));
    if(u.searchParams.get('limit')==='1')subset=subset.slice(-1);
    return new Response(JSON.stringify(subset),{status:200});
   }
   if(u.pathname==='/rest/v1/reality_universe_entries')
    return new Response('[]',{status:200});
   if(u.pathname==='/rest/v1/reality_chat_messages'){
    if(rejectHistory)return new Response(JSON.stringify({message:'storage failure'}),{status:503});
    if(opts.headers?.authorization!=='Bearer '+access)return new Response('{}',{status:401});
    if(method==='GET'){
     const id=u.searchParams.get('conversation_id')?.slice(3);
     const uid=u.searchParams.get('user_id')?.slice(3);
     const exactRequest=u.searchParams.get('request_id')?.slice(3);
     const out=messages.filter(m=>(!id||m.conversation_id===id)&&
      m.user_id===uid&&(!exactRequest||m.request_id===exactRequest))
      .slice().reverse().slice(0,Number(u.searchParams.get('limit')||241));
     return new Response(JSON.stringify(out),{status:200});
    }
    if(method==='POST'){
     const msg=JSON.parse(opts.body);
     if(msg.user_id!==user)return new Response('{}',{status:403});
     const record={id:crypto.randomUUID(),created_at:new Date().toISOString(),...msg};
     messages.push(record);
     return new Response(JSON.stringify([record]),{status:201});
    }
   }
  }
  if(u.hostname==='api.openai.com'){
   const body=JSON.parse(opts.body||'{}');
   if(body.text?.format?.name==='reality_semantic_review'){
    const payload=JSON.parse(body.input[1].content[0].text);
    const items=payload.conversation_evidence?.candidates||[];
    return new Response(JSON.stringify({id:'review-model',status:'completed',
      output_text:JSON.stringify({
       addresses_current_request:true,issues:[],claims:[],actions:[],
       provenance_checks:items.map(item=>({
        source_ref:item.source_ref,clause_id:item.clause_id,
        relation:'NOT_MENTIONED',answer_quote:'',verified_source_ref:'',
        reason:'Not stated in the model answer.',
       })),
      }),
    }),{status:200});
   }
   if(ownerValueFixture){
    ownerValueModelInputs.push(JSON.parse(body.input[1].content[0].text));
    return Response.json({id:'owner-value-model',status:'completed',
     output_text:'A settlement is confirmed, but independently verified net savings are unavailable.'});
   }
   if(body.input[1].content[0].text.includes('conversation_continuity')){
    const context=JSON.parse(body.input[1].content[0].text).system_context.conversation_continuity;
    if(context.source_message_count>=2&&messages.length>=3)
     return new Response(JSON.stringify({id:'model-two',status:'completed',
      output_text:'I recall the first question from our saved conversation.'}),{status:200});
   }
   return new Response(JSON.stringify({id:'model-one',status:'completed',output_text:'First answer saved.'}),{status:200});
  }
  throw Error('UNEXPECTED_PROVIDER_URL '+url);
 };
 return {fetch,messages,ledger,calls,user,conversation,ownerValueModelInputs,setOwnerValue:value=>{ownerValueFixture=value},setFailure:v=>{rejectHistory=v},serveOriginals:()=>{serveOriginals=true}};
}
async function runFixture(fn){
 const saved=Object.fromEntries(envKeys.map(x=>[x,process.env[x]]));
 const before=globalThis.fetch,providerState=provider();
 Object.assign(process.env,{
  VERCEL_ENV:'preview',
  REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'hvkfreoagbrphwghjajw',
  REALITY_PERSONAL_CHAT_SUPABASE_URL:'https://hvkfreoagbrphwghjajw.supabase.co',
  REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_fixture',
  REALITY_CHAT_RECEIPT_HMAC_KEY:'a-long-test-only-cookie-encryption-key',
  REALITY_UNIVERSE_PERSISTENCE_ENABLED:'true',
  REALITY_CONTINUOUS_RELIABILITY_ENABLED:'true',
  REALITY_SEMANTIC_REVIEW_ENABLED:'true',
  REALITY_ATOMIC_GOAL_PUBLICATION_ENABLED:'true',
  REALITY_DETECTOR_REPAIR_ENABLED:'false',
  REALITY_RELIABILITY_EXTRACTION_ENABLED:'false',
  REALITY_DETECTOR_SHADOW_ENABLED:'false',
  SUPABASE_URL:'https://hvkfreoagbrphwghjajw.supabase.co',
  SUPABASE_SECRET_KEY:'test-only-preview-service-key',
  REALITY_RELIABILITY_BENCHMARK_PROJECT_REF:'hvkfreoagbrphwghjajw',
  REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF:'hvkfreoagbrphwghjajw',
  REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL:'https://hvkfreoagbrphwghjajw.supabase.co',
  REALITY_STANDALONE_OPENAI_API_KEY:'fixture-only',
 });
 delete process.env.REALITY_GITHUB_TOKEN;
 globalThis.fetch=providerState.fetch;
 const call=async(api,method,body,cookie,queryOverride=null)=>{
  const response=mockResponse();
  await api({method,headers:{host:'localhost',...(cookie?{cookie}:{}),
    ...(body?{'content-type':'application/json'}:{})},body,
    query:queryOverride||{conversation_id:providerState.conversation}},response);
  return response.state;
 };
 try{await fn({call,provider:providerState})}
 finally{
  globalThis.fetch=before;
  for(const [k,v] of Object.entries(saved)){
   if(v===undefined)delete process.env[k];else process.env[k]=v;
  }
 }
}
test('sign in, recover signed-in session, persist two real chat turns, restore history and sign out',async()=>{
 await runFixture(async({call,provider:p})=>{
  let signed=await call(sessionApi,'POST',{email:'test@example.com',password:'correct'});
  assert.equal(signed.status,200,JSON.stringify(signed.payload));
  assert.equal(signed.payload.authenticated,true);
  assert.match(signed.headers['Set-Cookie'],/Secure; HttpOnly; SameSite=Lax/);
  assert.doesNotMatch(signed.headers['Set-Cookie'],/access-token-fixture|refresh-token-fixture/);
  const cookie=signed.headers['Set-Cookie'].split(';')[0];
  assert.equal((await call(sessionApi,'GET',null,cookie)).payload.authenticated,true);
  const firstRequest=crypto.randomUUID();
  const first=await call(chatApi,'POST',{
   conversation_id:p.conversation,request_id:firstRequest,message:'First question about the estimate.'},cookie);
  assert.equal(first.status,200,JSON.stringify(first.payload));
  assert.equal(first.payload.answer,'First answer saved.');
  assert.equal(first.payload.continuity.current_answer_persisted,true);
  assert.equal(first.payload.reliability.canonical_epistemic_state.status,'NOT_ASSERTED_FOR_READ_ONLY_CHAT');
  assert.equal(first.payload.reliability.chat_lane,'PROPORTIONAL_READ_ONLY');
  assert.equal(first.payload.reliability.business_outcome_verified,false);
  assert.equal(first.payload.reliability.independently_verified_semantic_correctness,false);
  assert.equal(p.ledger.some(x=>x.payload?.event_type==='CANONICAL_EPISTEMIC_FRAME'),false,
   'read-only discussion is not a business outcome certification');
  const second=await call(chatApi,'POST',{
   conversation_id:p.conversation,request_id:crypto.randomUUID(),message:'What did we ask first?'},cookie);
  assert.equal(second.status,200,JSON.stringify(second.payload));
  assert.match(second.payload.answer,/recall the first question/i);
  assert.equal(p.messages.length,4);
  assert.equal(p.calls.filter(x=>x.path==='/rest/v1/rpc/reality_publish_conversational_reply_v1').length,2);
  assert.equal(p.calls.some(x=>x.path==='/rest/v1/rpc/reality_publish_assistant_if_goal_current'),false);
  const exact=await call(chatApi,'GET',null,cookie,{conversation_id:p.conversation,request_id:firstRequest,reply_readback:'1'});
  assert.equal(exact.status,200);
  assert.equal(exact.payload.messages.length,2);
  assert.ok(exact.payload.messages.every(m=>m.request_id===firstRequest));
  const replay=await call(chatApi,'POST',{conversation_id:p.conversation,request_id:firstRequest,message:'First question about the estimate.'},cookie);
  assert.equal(replay.status,200);assert.equal(replay.payload.replayed,true);
  assert.equal(p.messages.length,4);
  const restored=await call(chatApi,'GET',null,cookie);
  assert.equal(restored.status,200);
  assert.equal(restored.payload.messages.length,4);
  assert.equal(restored.payload.continuity.recovered_messages,4);
  assert.ok(restored.payload.messages.every(m=>m.source_ref.startsWith('supabase:reality_chat_messages:')));
  const listing=await call(chatApi,'GET',null,cookie,{list:'1'});
  assert.equal(listing.status,200);
  assert.equal(listing.payload.conversations.length,1);
  assert.equal(listing.payload.conversations[0].conversation_id,p.conversation);
  assert.match(listing.payload.conversations[0].last_message,/recall the first question/i);
  const signedOut=await call(sessionApi,'DELETE',null,cookie);
  assert.equal(signedOut.status,200);
  assert.match(signedOut.headers['Set-Cookie'],/Max-Age=0/);
  assert.equal((await call(chatApi,'GET')).status,401);
 });
});
test('no login and failed storage readback block model calls',async()=>{
 await runFixture(async({call,provider:p})=>{
  assert.equal((await call(chatApi,'POST',{conversation_id:p.conversation,request_id:crypto.randomUUID(),message:'Hello'})).status,401);
  const signed=await call(sessionApi,'POST',{email:'test@example.com',password:'correct'});
  const cookie=signed.headers['Set-Cookie'].split(';')[0];
  p.setFailure(true);
  const outcome=await call(chatApi,'POST',{conversation_id:p.conversation,request_id:crypto.randomUUID(),message:'Hello'},cookie);
  assert.equal(outcome.status,503);
  assert.equal(p.messages.length,0);
  assert.equal(p.calls.some(x=>x.path==='/v1/responses'),false);
 });
});
test('production feature remains hidden and disabled',async()=>{
 await runFixture(async({call})=>{
  process.env.VERCEL_ENV='production';
  assert.equal((await call(sessionApi,'GET')).status,404);
  assert.equal((await call(chatApi,'GET')).status,404);
 });
});
test('consequential work never silently downgrades to unmonitored mode',async()=>{
 await runFixture(async({call,provider:p})=>{
  const login=await call(sessionApi,'POST',{email:'test@example.com',password:'correct'});
  const cookie=login.headers['Set-Cookie'].split(';')[0];
  process.env.REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF='wrongprojectwrongpr';
  const response=await call(chatApi,'POST',{
   conversation_id:p.conversation,request_id:crypto.randomUUID(),message:'Build the employee dashboard now.'},cookie);
  assert.equal(response.status,503);
  assert.match(response.payload.error,/RELIABILITY_BENCHMARK_PROJECT_NOT_ALLOWLISTED/);
  process.env.REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF='hvkfreoagbrphwghjajw';
  process.env.REALITY_CONTINUOUS_RELIABILITY_ENABLED='false';
  const downgraded=await call(chatApi,'POST',{
   conversation_id:p.conversation,request_id:crypto.randomUUID(),message:'Build the employee dashboard now.'},cookie);
  assert.equal(downgraded.status,503);
  assert.equal(downgraded.payload.error,'CHAT_UNIFIED_RELIABILITY_REQUIRED');
  assert.equal(p.messages.length,0);
  assert.equal(p.calls.some(x=>x.path==='/v1/responses'),false);
 });
});
test('read-only replies remain saved with operational reliability disabled; mismatched storage is explicitly transient',async()=>{
 await runFixture(async({call,provider:p})=>{
  const login=await call(sessionApi,'POST',{email:'test@example.com',password:'correct'});
  const cookie=login.headers['Set-Cookie'].split(';')[0];
  process.env.REALITY_CONTINUOUS_RELIABILITY_ENABLED='false';
  const saved=await call(chatApi,'POST',{conversation_id:p.conversation,request_id:crypto.randomUUID(),message:'Hello'},cookie);
  assert.equal(saved.status,200,JSON.stringify(saved.payload));
  assert.equal(saved.payload.continuity.current_answer_persisted,true);
  assert.equal(saved.payload.execution.external_actions_authorized,false);
  process.env.REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF='wrongprojectwrongpr';
  const unsaved=await call(chatApi,'POST',{conversation_id:p.conversation,request_id:crypto.randomUUID(),message:'Thank you'},cookie);
  assert.equal(unsaved.status,200);
  assert.equal(unsaved.payload.transient_answer_only,true);
  assert.equal(unsaved.payload.continuity.current_answer_persisted,false);
  assert.equal(unsaved.payload.execution.external_actions_authorized,false);
  assert.equal(p.messages.filter(m=>m.role==='assistant').length,1);
 });
});
test('preview UI is wired to authenticated chat routes, not client-side access token storage',async()=>{
 const html=await readFile(new URL('../index.html',import.meta.url),'utf8');
 assert.match(html,/id="privateChat"/);
 assert.match(html,/api\/reality\/personal-session/);
 assert.match(html,/api\/reality\/personal-chat/);
 assert.match(html,/Start a new conversation/);
 assert.match(html,/id="privateConversations"/);
 assert.match(html,/api\/reality\/personal-chat\?list=1/);
 assert.doesNotMatch(html,/localStorage\.setItem\(['"]supabase_access_token/);
});

test('authenticated Chat history reads exact owner original records without enabling worker reliability',async()=>{
 await runFixture(async({call,provider:p})=>{
  process.env.REALITY_CONTINUOUS_RELIABILITY_ENABLED='false';
  p.serveOriginals();
  const signed=await call(sessionApi,'POST',{email:'test@example.com',password:'correct'});
  const cookie=signed.headers['Set-Cookie'].split(';')[0];
  const read=await call(chatApi,'GET',null,cookie);
  assert.equal(read.status,200);
  const original=read.payload.original_work_readback;
  assert.equal(original.status,'OWNER_SCOPED_ORIGINAL_WORK_INDEPENDENT_READBACK');
  assert.equal(original.jobs[0].original_work_id,'work:'+'a'.repeat(32));
  assert.equal(original.jobs[0].independently_settled,false);
  assert.equal(original.creates_authorization,false);
  assert.equal(original.dispatches_worker,false);
 });
});

test('owner time and qualification displays share the authenticated Chat database without enabling workers',async()=>{
 await runFixture(async({call,provider:p})=>{
  process.env.REALITY_CONTINUOUS_RELIABILITY_ENABLED='false';
  p.serveOriginals();
  const signed=await call(sessionApi,'POST',{email:'test@example.com',password:'correct'});
  const cookie=signed.headers['Set-Cookie'].split(';')[0];
  assert.equal((await call(horizonApi,'GET',null,null,{})).status,401);
  const time=await call(horizonApi,'GET',null,cookie,{});
  assert.equal(time.status,200);
  assert.equal(time.payload.approved_new_work_by_read,false);
  assert.equal(time.payload.shift_started_by_read,false);
  const caps=await call(qualifiedApi,'GET',null,cookie,{});
  assert.equal(caps.status,200);
  assert.equal(caps.payload.installation_authorized,false);
  assert.equal(caps.payload.changes_performed,false);
  assert.equal((await call(qualifiedApi,'POST',{},cookie,{})).status,405);
  process.env.REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF='aaaaaaaaaaaaaaaaaaaa';
  assert.notEqual((await call(horizonApi,'GET',null,cookie,{})).status,200);
  assert.notEqual((await call(qualifiedApi,'GET',null,cookie,{})).status,200);
 });
});

test('signed-in plain economic question uses the exact owner receipt in general Chat, not a trial or action', async()=>{
 await runFixture(async({call,provider:p})=>{
  const digest='sha256:'+'2'.repeat(64);
  const receiptRef='supabase:riley_pr_review_originals_v1:'+crypto.randomUUID();
  const date=new Date(Date.now()-60000).toISOString();
  p.setOwnerValue({
   status:'OWNER_SHIFT_FINAL_VALUE_RECEIPTS_READ_ONLY',owner_scope_verified:true,
   economic_calculation:'NO_UNSUPPORTED_SAVINGS_INFERRED',installation_authorized:false,
   new_shift_created:false,original_job_replayed:false,production_changed:false,
   receipts:[{status:'INDEPENDENTLY_SETTLED_SOURCE_NATIVE_ORIGINAL',kind:'PR_CODE_REVIEW',
    original_work_id:'work:'+'a'.repeat(32),shift_id:crypto.randomUUID(),
    source_ref:'https://github.com/maloney2323/Reality/pull/20',source_proof_sha256:digest,
    final_receipt_sha256:digest,final_receipt_ref:receiptRef,final_outcome:'SUCCEEDED',
    settled_at:date,independent_verification:true,production_changed:false,
    provider_proof_ref:'https://github.com/maloney2323/Reality/pull/20#issuecomment-9',
    economic_evidence_scope:'SOURCE_RECORDED_UNVERIFIED_NET_SAVINGS',
    model_cost_usd_verified:null,infrastructure_cost_usd_verified:null,
    human_baseline_minutes_verified:null,human_supervision_minutes_verified:null,
    verified_net_savings_usd:null,verified_roi_percent:null,installed_commit_sha:null,
    model_output_tokens_recorded:null,model_usage_scope:'PR_REVIEW_USAGE_NOT_RECORDED',
    economic_observations:[{metric_type:'MODEL_PROVIDER_COST_USD',unit:'USD',value:813.625,
     source_class:'OWNER_REPORTED_UNVERIFIED',source_ref:'owner-private-line-item',
     evidence_sha256:'a'.repeat(64),observed_at:date}]}]});
  const question={conversation_id:p.conversation,request_id:crypto.randomUUID(),message:'Are we spending more than we save?'};
  const denied=await call(chatApi,'POST',question);
  assert.equal(denied.status,401,JSON.stringify(denied.payload));
  assert.equal(p.calls.filter(x=>x.path.endsWith('/reality_read_owner_shift_final_value_receipts_v1')).length,0);
  const session=await call(sessionApi,'POST',{email:'test@example.com',password:'correct'});
  assert.equal(session.status,200);
  const response=await call(chatApi,'POST',question,session.headers['Set-Cookie'].split(';')[0]);
  assert.equal(response.status,200,JSON.stringify(response.payload));
  assert.match(response.payload.answer,/verified net savings are unavailable/);
  assert.equal(response.payload.reliability.business_outcome_verified,false);
  assert.equal(p.calls.filter(x=>x.path.endsWith('/reality_read_owner_shift_final_value_receipts_v1')).length,1);
  assert.equal(p.ownerValueModelInputs.length,1);
  const reasonerInput=JSON.stringify(p.ownerValueModelInputs[0]);
  assert.ok(reasonerInput.includes(digest),reasonerInput);
  assert.ok(reasonerInput.includes(receiptRef));
  assert.doesNotMatch(reasonerInput,/813\.625|owner-private-line-item/);
  assert.doesNotMatch(p.calls.map(x=>x.path).join('\n'),/ppf.*trial|enqueue|start_shift|installation/);
 });
});
