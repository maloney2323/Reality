import test from 'node:test';
import assert from 'node:assert/strict';
import {spawn,spawnSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {discoveryQuestionRequestId} from '../src/reality-owner-external-universe-chat-v1.js';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
import chat from '../api/reality/personal-chat.js';
import {establishVerifiedPasskeySession} from '../src/reality-private-chat-auth-v0.1.js';
import {configureIsolatedExternalUniverse} from '../src/reality-isolated-external-universe-host-v1.js';
import {EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from '../src/reality-external-universe-inquiry-queue-v1.js';

import {configureIsolatedIndependentOutcomeVerifier,EXTERNAL_OUTCOME_TOPIC} from '../src/reality-isolated-external-outcome-verifier-host-v1.js';

const project='txqgqqievsttobujcsli',url='https://'+project+'.supabase.co';
const id=n=>'a0000000-0000-4000-8000-'+String(n).padStart(12,'0');
const h=c=>'sha256:'+c.repeat(64);
const quote=x=>"'"+String(x).replaceAll("'","''")+"'";
const j=x=>quote(JSON.stringify(x))+'::jsonb';
const psql=(...args)=>{
 assert.equal(process.env.PGHOST,'127.0.0.1');
 assert.equal(process.env.PGDATABASE,'reality_isolate_discovery_overlay_fixture');
 const r=spawnSync('psql',['-X','-qAt','-v','ON_ERROR_STOP=1',...args],{encoding:'utf8'});
 assert.equal(r.status,0,r.stderr||r.error?.message);
 return r.stdout.trim();
};
const sql=x=>psql('-c',x);
const rpc=x=>JSON.parse(sql('SET ROLE service_role; SELECT '+x)||'null');
const apiResponse=()=>({headers:{},setHeader(k,v){this.headers[k]=v;return this;},status(s){this.code=s;return this;},json(x){this.data=x;return this;}});

test('foundation over the deployed passive overlay: existing wake to native durable receipt to signed-in Chat sharing an OpenAI trial meter, then rollback',async()=>{
 const owner=id(1),event=id(2),channel=id(3),connection=id(4),other=id(5);
 const providerEvent='fixture-handover';
 const capability='1'.repeat(64),source='provider:google-calendar:'+createHash('sha256').update(JSON.stringify([owner,connection,providerEvent])).digest('hex');
 const observation='The workspace plan puts a label printer beside packing; this source does not describe whether inbound staff can still reach it.';
 const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
  VERCEL_DEPLOYMENT_ID:'dpl_DisposableDiscoveryFixture',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
  REALITY_PERSONAL_CHAT_SUPABASE_URL:url,REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_fixture',
  REALITY_CHAT_RECEIPT_HMAC_KEY:'fixture-secret-used-only-for-tests',REALITY_UNIVERSE_PERSISTENCE_KEY:'fixture-only',
  REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF:project,REALITY_RELIABILITY_BENCHMARK_PROJECT_REF:project,
  REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL:url};
 const trialId=id(91),trialAttestation='7'.repeat(64);
 const trialEnv={REALITY_ISOLATE_PPF_OPENAI_TRIAL:JSON.stringify({trial:trialId,owner,attestation:trialAttestation,count_is_free:true}),
  REALITY_ISOLATE_PPF_OPENAI_TRIAL_KEY:'sk-fixture_not_a_provider_key'};
 const old=new Map([...Object.keys(env),...Object.keys(trialEnv)].map(k=>[k,process.env[k]])),fetchBefore=globalThis.fetch;
 Object.assign(process.env,env);
 let outcomeReceipt='',modelCalls=0,receiptReads=0,providerReads=0,explanations=0;
 const providerUrl='https://api.openai.com/v1/responses',supabaseMeter=url+'/rest/v1/rpc/reality_isolate_reserve_ppf_openai_trial_v1';
 const countRequests=[];
 const meterRpc=o=>{
  const a=JSON.parse(o.body),lit=x=>x==null?'NULL':typeof x==='number'?String(x):quote(x);
  return Response.json(rpc('public.reality_isolate_reserve_ppf_openai_trial_v1('+
   [a.p_capability,a.p_trial,a.p_owner,a.p_deployment,a.p_lane,a.p_attempt,a.p_request_sha256,a.p_input_tokens,a.p_max_output_tokens].map(lit).join(',')+')'));
 };
 const count=o=>{
  assert.equal(o.headers.authorization,'Bearer '+trialEnv.REALITY_ISOLATE_PPF_OPENAI_TRIAL_KEY);
  const normalized=JSON.parse(o.body);assert.equal(normalized.model,'gpt-5.4-2026-03-05');
  assert.equal(normalized.max_output_tokens,undefined);assert.equal(normalized.store,undefined);
  countRequests.push(normalized);
  return Response.json({object:'response.input_tokens',input_tokens:1000});
 };
 const generation=o=>{
  assert.equal(o.headers.authorization,'Bearer '+trialEnv.REALITY_ISOLATE_PPF_OPENAI_TRIAL_KEY);
  const data=JSON.parse(o.body),{max_output_tokens,service_tier,store,...prompt}=data;
  assert.equal(service_tier,'default');assert.equal(store,false);assert.deepEqual(prompt,countRequests.shift());
  return data;
 };
 const cfg={env,makeQueue:()=>({handleNodeCallback:f=>f,send:()=>assert.fail('No dispatch or shift expected')}),
  readDatabase:()=>({strictSecrets:true,project,url,secretKey:'fixture-only'}),
  fetchImpl:async(u,o)=>{
   if(u===supabaseMeter)return meterRpc(o);
   if(u===providerUrl+'/input_tokens')return count(o);
   if(u===providerUrl){
    modelCalls++;
    const request=generation(o),data=JSON.parse(request.input[1].content);
    assert.equal(request.store,false);
    assert.equal(Object.hasOwn(data,'objective'),false);
    assert.equal(Object.hasOwn(data,'forecast_offer'),false);
    assert.match(JSON.stringify(data),/label printer/);
    if(modelCalls===1) assert.doesNotMatch(JSON.stringify(data),/settlement|verified-receipt|POST_OUTCOME_FIXTURE/);
    if(modelCalls===2) assert.match(JSON.stringify(data),new RegExp(outcomeReceipt));
    return Response.json({status:'completed',output_text:JSON.stringify({
     reason:'Packing may walk less; the supplied plan does not establish inbound access.',
     evidence_ids:['evidence_1'],materiality:{significance:'SUPPORTED_OPERATIONAL_IMPLICATION',findings:[{
      kind:'MATERIAL_UNCERTAINTY',finding:'Could packing use the nearer printer without making inbound access harder?',
      reconsider_if:'A floor plan or a walk-through clarifies inbound access.',evidence_ids:['evidence_1'],temporal_links:[{
       from:'PRESENT',to:'FUTURE',assessment:'The proposed location may change how staff reach the printer.',evidence_ids:['evidence_1']}]}]},
     check_basis:{value:'NO_MATERIAL_CHANGE',mode:'defer',next_step:'',if_confirmed:'',if_not_confirmed:'',evidence_ids:[]}
    })});
   }
   assert.equal(u,url+'/rest/v1/rpc/reality_isolate_external_universe_delivery_v1');
   const a=JSON.parse(o.body);
   return Response.json(rpc('public.reality_isolate_external_universe_delivery_v1('+
    [a.p_capability,a.p_owner,a.p_channel,a.p_path,a.p_phase].map(quote).join(',')+','+j(a.p_payload)+')'));
  }};
 globalThis.fetch=async(u,o)=>{
  if(u===url+'/auth/v1/user')return Response.json({id:o.headers.authorization.endsWith('foreign')?other:owner});
  if(u===url+'/rest/v1/rpc/reality_read_owner_external_universe_advisories_v1'){
   receiptReads++;
   return Response.json(rpc('public.reality_read_owner_external_universe_advisories_v1('+quote(JSON.parse(o.body).p_owner_id)+')'));
  }
  if(u.startsWith(url+'/rest/v1/reality_chat_messages')){
   if(o.method==='POST'){
    const m=JSON.parse(o.body);
    assert.equal(m.user_id,owner);
    const saved=JSON.parse(sql('with r as (insert into public.reality_chat_messages(user_id,conversation_id,request_id,role,content) values('+
     [m.user_id,m.conversation_id,m.request_id,m.role,m.content].map(quote).join(',')+') returning *) select row_to_json(r) from r'));
    return Response.json([saved]);
   }
   const q=new URL(u).searchParams;
   assert.ok(q.has('request_id'));
   return Response.json(JSON.parse(sql("SELECT coalesce(jsonb_agg(to_jsonb(m)),'[]'::jsonb) FROM public.reality_chat_messages m where user_id="+
    quote(q.get('user_id').slice(3))+" and conversation_id="+quote(q.get('conversation_id').slice(3))+" and request_id="+quote(q.get('request_id').slice(3)))));
  }
  if(u===url+'/rest/v1/rpc/reality_publish_conversational_reply_v1'){
   const q=JSON.parse(o.body);
   return Response.json(rpc('to_json(public.reality_publish_conversational_reply_v1('+
    [q.p_user_id,q.p_conversation_id,q.p_request_id,q.p_user_message_id,q.p_content].map(quote).join(',')+'))'));
  }
  if(u===url+'/rest/v1/rpc/reality_read_saved_work_fresh_choices_v1'){
   const q=JSON.parse(o.body);return Response.json(rpc('public.reality_read_saved_work_fresh_choices_v1('+
    [q.p_owner,q.p_conversation,q.p_request,q.p_source].map(quote).join(',')+')'));
  }
  if(u===url+'/rest/v1/rpc/reality_set_saved_work_fresh_approval_v1'){
   const q=JSON.parse(o.body);return Response.json(rpc('public.reality_set_saved_work_fresh_approval_v1('+
    [q.p_owner,q.p_conversation,q.p_request,q.p_source,q.p_head,q.p_kind,q.p_entry,q.p_target,q.p_target_receipt,q.p_approval,q.p_action]
     .map(quote).join(',')+')'));
  }
  if(u===url+'/rest/v1/rpc/reality_saved_chat_fresh_read_v1'){
   const q=JSON.parse(o.body);return Response.json(rpc('public.reality_saved_chat_fresh_read_v1('+
    quote(q.p_phase)+','+quote(q.p_owner)+','+j(q.p)+')'));
  }
  if(u.startsWith('https://www.googleapis.com/calendar/')){
   providerReads++;assert.equal(o.method,'GET');assert.equal(o.headers.Authorization,'Bearer synthetic-read-token');
   return Response.json({id:providerEvent,status:'confirmed',summary:'Printer location is still proposed.',
    updated:new Date().toISOString(),start:{dateTime:'2026-12-20T12:00:00Z'}});
  }
  if(u===supabaseMeter)return meterRpc(o);
  if(u===providerUrl+'/input_tokens')return count(o);
  if(u===providerUrl){
   const request=generation(o);
   if(request.text?.format?.name==='reality_universe_select_evidence')
    return Response.json({status:'completed',output_text:'{"choice":"read_1"}'});
   explanations++;
   const context=JSON.parse(request.input[1].content[0].text).system_context;
   assert.equal(context.selected_saved_discovery.source_ref,source);
   assert.equal(context.selected_saved_discovery.independently_verified,false);
   assert.equal(Boolean(context.selected_saved_discovery.approved_fresh_observation),explanations===2);
   return Response.json({id:'resp_fixture',model:'synthetic',output_text:'This may shorten travel, but actual inbound access remains unverified.'});
  }
  if(u.startsWith(url+'/rest/v1/rpc/')&&u.includes('/reality_read_'))return Response.json(null);
  assert.fail('unexpected effect '+u);
 };
 try{
  assert.equal(sql("select has_function_privilege('anon','public.reality_read_owner_external_universe_advisories_v1(uuid)','EXECUTE') or has_function_privilege('authenticated','public.reality_read_owner_external_universe_advisories_v1(uuid)','EXECUTE')"),'f');
  assert.equal(sql('select count(*) from reality_internal.external_universe_inquiry_v1'),'1'); // Preserved pre-install receipt only.
  // No real keys, evidence or changes are needed to prove passive install.
  await assert.rejects(configureIsolatedExternalUniverse(cfg),/NOT_CONFIGURED/);
  const cookie=async tag=>{
   const r=apiResponse();
   await establishVerifiedPasskeySession(r,{access_token:'synthetic-session-access-'+tag,
    refresh_token:'synthetic-session-refresh-'+tag,expires_in:3600});
   return r.headers['Set-Cookie'].split(';')[0];
  };
  const read=async(c,more={},header={})=>{
   const r=apiResponse(); await chat({method:'GET',headers:{...(c?{cookie:c}:{}),...header},
    query:{conversation_id:id(12),incident_readback:'1',...more}},r);return r;
  };
  const token=await cookie('owner'),foreign=await cookie('foreign');
  assert.equal((await read(null)).code,401);
  assert.deepEqual((await read(token)).data.universe_discovery_readback.items,[]);
  assert.equal(modelCalls,0);
  const rev=h('a'),wake=h('b'),receipt=h('c'),now="date_trunc('second',clock_timestamp())";
  sql("INSERT INTO reality_internal.owner_routine_delegations_v1(owner_id,enabled,activated_at,expires_at) VALUES("+
   quote(owner)+",true,"+now+"-interval '10 seconds',"+now+"+interval '10 minutes');"+
   "INSERT INTO reality_internal.calendar_evidence_watch_v1(channel_id,owner_id,connection_id,resource_id,channel_revision,channel_token_sha256,expires_at,grant_activated_at,sync_token) SELECT "+
   [channel,owner,connection,'workspace',rev,h('d')].map(quote).join(',')+",expires_at,activated_at,'synthetic-cursor' FROM reality_internal.owner_routine_delegations_v1 WHERE owner_id="+quote(owner)+";"+
   "INSERT INTO reality_internal.calendar_evidence_wake_v1(wake_sha256,channel_id,envelope) VALUES ("+
   [wake,channel].map(quote).join(',')+","+j({channel_revision:rev})+");"+
   "INSERT INTO reality_internal.isolate_external_universe_delivery_v1(capability_sha256,owner_id,channel_id,channel_revision,expires_at) VALUES ("+
   "'sha256:'||encode(sha256(convert_to("+quote(capability)+",'UTF8')),'hex'),"+[owner,channel,rev].map(quote).join(',')+","+now+"+interval '10 minutes');"+
   "INSERT INTO reality_internal.external_business_observation_outbox_v1(event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation,private_provider_event_id) VALUES ("+
   [event,wake,'google-calendar',owner,source,h('f'),receipt].map(quote).join(',')+","+now+"-interval '1 second',"+quote(observation)+','+quote(providerEvent)+");");
  sql('INSERT INTO reality_internal.isolate_ppf_openai_trial_v1(trial_id,owner_id,deployment_id,capability_sha256,approved_at,expires_at) VALUES ('+
   [trialId,owner,env.VERCEL_DEPLOYMENT_ID,'sha256:'+createHash('sha256').update(trialAttestation).digest('hex')].map(quote).join(',')+
   ",clock_timestamp(),clock_timestamp()+interval '10 minutes')");
  Object.assign(process.env,trialEnv);
  cfg.env={...env,...trialEnv,
   REALITY_ISOLATE_EXTERNAL_UNIVERSE_DELIVERY:JSON.stringify({owner,channel,attestation:capability})};
  const host=await configureIsolatedExternalUniverse(cfg);
  const delivery={kind:'EXTERNAL_BUSINESS_OBSERVATION',owner_id:owner,event_id:event,source_ref:source,evidence_receipt_sha256:receipt};
  const meta={topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC};
  assert.equal((await host.callback({...delivery,owner_id:other},meta)).status,'UNIVERSE_EVIDENCE_WAKE_NOT_ADMITTED');
  const decision=await host.callback(delivery,meta);
  assert.equal(decision.status,'UNIVERSE_WAKE_DECISION_RECORDED');
  assert.equal((await host.callback(delivery,meta)).recovered,true);
  assert.equal(modelCalls,1);
  const reply=await read(token);
  assert.equal(reply.code,200,JSON.stringify({error:reply.data?.error,receiptReads}));
  assert.equal(reply.data.universe_discovery_readback.items.length,1);
  assert.equal(reply.data.universe_discovery_readback.items[0].decision_receipt_sha256,decision.decision_receipt_sha256);
  assert.match(reply.data.universe_discovery_readback.items[0].signal.output_transformation,/^tr:/);
  await assertDiscoveryVisibleInExistingChat(reply.data);
  const unrelated=apiResponse();await chat({method:'POST',headers:{cookie:token,origin:'https://isolate.test',host:'isolate.test'},
   query:{},body:{conversation_id:id(12),request_id:id(80),message:'Unrelated question'}},unrelated);
  assert.equal(unrelated.code,409);
  assert.deepEqual((await read(foreign)).data.universe_discovery_readback.items,[]);
  assert.equal((await read(foreign,{owner_id:owner})).data.universe_discovery_readback??null,null);
  assert.equal((await read(token,{}, {'sec-fetch-site':'cross-site'})).data.universe_discovery_readback??null,null);
  // The install smoke above needed neither a grant nor a model. The rest
  // uses disposable explicit approvals and simulated provider/model only.
  process.env.REALITY_STANDALONE_OPENAI_API_KEY='synthetic-model-key';
  process.env.REALITY_ISOLATE_CALENDAR_EXACT_ACCESS=JSON.stringify({owner_id:owner,channel_id:channel,
   connection_id:connection,channel_revision:rev,expires_at:'2099-01-01T00:00:00Z',
   scope:'https://www.googleapis.com/auth/calendar.events.readonly',calendar_id:'private-test',
   access_token:'synthetic-read-token'});
  const selection={nonce:id(14),receipt_sha256:decision.decision_receipt_sha256};
  const request_id=discoveryQuestionRequestId({conversationId:id(12),nonce:selection.nonce,receipt:selection.receipt_sha256});
  async function follow(body,query={}){
   const r=apiResponse();await chat({method:body?'POST':'GET',headers:{cookie:token,origin:'https://isolate.test',
    host:'isolate.test','content-type':'application/json'},query:{conversation_id:id(12),request_id,...query},
    ...(body?{body:{conversation_id:id(12),request_id,discovery_question:selection,...body}}:{})},r);
   return r;
  }
  const explained=await follow({message:'Why does this matter and what could we check?'});
  assert.equal(explained.code,200,JSON.stringify(explained.data));assert.equal(providerReads,0);
  const choices=await follow(null,{universe_fresh_evidence_choices:'1',discovery_nonce:selection.nonce,
   discovery_receipt:selection.receipt_sha256});
  assert.equal(choices.code,200,JSON.stringify(choices.data));assert.equal(choices.data.targets.length,1);
  const approval=id(15),run={saved_work_advisory:true,approved_fresh_read_id:approval};
  assert.equal((await follow(run)).code,409);assert.equal(providerReads,0);
  const consent=await follow({universe_fresh_evidence_approval:{action:'approve',entry_kind:'SAVED_CHAT_INQUIRY',
   entry_id:request_id,approval_id:approval,source_head_sha256:choices.data.source_head_sha256,
   target_event_id:event,target_receipt_sha256:receipt}});
  assert.equal(consent.code,200,JSON.stringify(consent.data));assert.equal(providerReads,0);
  const readAgain=await follow(run);
  assert.equal(readAgain.code,200,JSON.stringify(readAgain.data));
  assert.equal(readAgain.data.status,'EXACT_DISCOVERY_FOLLOW_UP_EVIDENCE_READ_ONLY');
  assert.equal(readAgain.data.independently_verified,false);assert.equal(providerReads,1);
  assert.equal(sql('select count(*) from reality_internal.ppf_saved_work_fresh_approval_v1 where read_receipt is not null'),'1');
  assert.equal((await follow(run)).data.provider_read_performed,false);assert.equal(providerReads,1);
  assert.equal(sql('select count(*) from reality_internal.external_universe_verified_readback_v1'),'0');
  const separatelyApproved=id(61),verifierCapability='2'.repeat(64);
  const proofUrl='https://independent-fixture.test/outcome',sourceSystem='audit-fixture',sourceRef='provider:audit-fixture:walkthrough';
  const targetClaim=sql("select 'sha256:'||encode(sha256(convert_to(to_json(observation)::text,'UTF8')),'hex') from reality_internal.external_business_observation_outbox_v1 where event_id="+quote(event));
  sql("INSERT INTO reality_internal.external_outcome_source_allowance_v1(source_grant_id,owner_id,target_observation_id,target_receipt_sha256,target_claim_sha256,source_system,source_ref,expires_at) VALUES("+
   [separatelyApproved,owner,event,receipt,targetClaim,sourceSystem,sourceRef].map(quote).join(',')+",clock_timestamp()+interval '10 minutes');"+
   "INSERT INTO reality_internal.isolate_external_outcome_verifier_v1(capability_sha256,source_grant_id,expires_at) VALUES('sha256:'||encode(sha256(convert_to("+
   quote(verifierCapability)+",'UTF8')),'hex'),"+quote(separatelyApproved)+",clock_timestamp()+interval '10 minutes');");
  let independentReads=0;
  const notice={owner_id:owner,target_observation_id:event,target_receipt_sha256:receipt};
  const verifier=await configureIsolatedIndependentOutcomeVerifier({...cfg,env:{...cfg.env,REALITY_ISOLATE_INDEPENDENT_OUTCOME_VERIFIER:JSON.stringify({
   owner,target:event,receipt,allowance:separatelyApproved,source_system:sourceSystem,source_ref:sourceRef,attestation:verifierCapability,
   access_token:'fixture-independent-token',proof_url:proofUrl,expires_at:'2099-01-01T00:00:00Z'})},
   fetchImpl:async(u,o)=>{
    if(u===proofUrl){
     independentReads++;
     assert.equal(o.method,'GET');assert.equal(o.headers.authorization,'Bearer fixture-independent-token');
     return Response.json({schema:'reality-independent-outcome-source-readback-v1',...notice,
      source_grant_id:separatelyApproved,source_system:sourceSystem,source_ref:sourceRef,target_claim_sha256:targetClaim,
      source_receipt_sha256:h('9'),verified_at:new Date().toISOString(),outcome_check:'MATCH',
      read_only:true,source_read_authorized:true,execution_authorized:false});
    }
    assert.equal(u,url+'/rest/v1/rpc/reality_isolate_external_outcome_verifier_v1');
    const a=JSON.parse(o.body);
    return Response.json(rpc('public.reality_isolate_external_outcome_verifier_v1('+
     [a.p_capability,a.p_owner,a.p_target,a.p_receipt,a.p_phase].map(quote).join(',')+','+j(a.p_payload)+')'));
   }});
  const vmeta={topicName:EXTERNAL_OUTCOME_TOPIC};
  assert.equal((await verifier.callback({...notice,owner_id:other},vmeta)).status,'EXTERNAL_OUTCOME_NOTICE_NOT_ADMITTED');
  assert.equal(independentReads,0);
  const verified=await verifier.callback(notice,vmeta);
  assert.equal(verified.status,'EXTERNAL_OUTCOME_VERIFICATION_RECORDED');
  outcomeReceipt=verified.receipt_sha256;
  assert.match(outcomeReceipt,/^sha256:[0-9a-f]{64}$/);
  assert.equal((await verifier.callback(notice,vmeta)).receipt_sha256,outcomeReceipt);
  assert.equal(independentReads,1);
  // A separate later evidence event can read that receipt through real native
  // scope and Learning Chain; the fixture model does not prove transfer.
  const next=id(62),laterRef='provider:google-calendar:'+createHash('sha256').update(JSON.stringify([owner,connection,'fixture-unfamiliar'])).digest('hex');
  sql("INSERT INTO reality_internal.external_business_observation_outbox_v1(event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation,private_provider_event_id) VALUES ("+
   [next,wake,'google-calendar',owner,laterRef,h('2'),h('5')].map(quote).join(',')+",clock_timestamp(),"+quote('A revised label printer plan changes the path staff can use.')+",'fixture-unfamiliar');");
  const later={...delivery,event_id:next,source_ref:laterRef,evidence_receipt_sha256:h('5')};
  assert.equal((await host.callback(later,meta)).status,'UNIVERSE_WAKE_DECISION_RECORDED');
  assert.equal((await host.callback(later,meta)).recovered,true);
  assert.equal(modelCalls,2);
  assert.equal(countRequests.length,0);
  assert.equal(sql("select string_agg(lane||':'||n,',' order by lane) from (select lane,count(*) n from reality_internal.isolate_ppf_openai_trial_calls_v1 group by lane) t"),'chat:3,universe:2');
  assert.equal(sql("select has_table_privilege('service_role','reality_internal.isolate_ppf_openai_trial_v1','UPDATE')"),'f');
  delete process.env.REALITY_STANDALONE_OPENAI_API_KEY;
  delete process.env.REALITY_ISOLATE_CALENDAR_EXACT_ACCESS;
  sql('UPDATE reality_internal.owner_routine_delegations_v1 SET enabled=false where owner_id='+quote(owner));
  assert.deepEqual((await read(token)).data.universe_discovery_readback.items,[]);
  assert.equal((await host.callback(delivery,meta)).status,'UNIVERSE_EVIDENCE_WAKE_NOT_ADMITTED');
  assert.equal(modelCalls,2);
  assert.equal(sql('select count(*) from reality_internal.external_universe_verified_readback_v1'),'1');
  for(const table of ['calendar_evidence_watch_v1','external_observation_source_scope_v1','ppf_saved_work_fresh_approval_v1','external_outcome_source_allowance_v1','isolate_external_outcome_verifier_v1'])
    sql('UPDATE reality_internal.'+table+' SET revoked_at=clock_timestamp()');
  psql('-f','sql/reality-isolate-ppf-foundation-rollback-v1.sql');
  assert.equal(sql("SELECT to_regprocedure('public.reality_read_owner_external_universe_advisories_v1(uuid)') IS NOT NULL"),'t');
  assert.equal(sql("SELECT md5(pg_get_functiondef('reality_internal.external_universe_inquiry_v1(text,jsonb)'::regprocedure))"),'cf983c3a969f5f1fd2c9db40822e775c');
  assert.equal(sql('select count(*) from reality_internal.external_universe_inquiry_v1'),'3');
  assert.equal(sql('select count(*) from reality_internal.ppf_saved_work_fresh_approval_v1 where read_receipt is not null'),'1');
  assert.equal(sql("SELECT has_table_privilege('service_role','reality_internal.verified_capability_receipt_releases_v1','SELECT')"),'f');
  assert.equal(sql("SELECT has_function_privilege('service_role','public.reality_exact_standing_schedule_intent_v1(text,jsonb)','EXECUTE')"),'f');
 }finally{
  globalThis.fetch=fetchBefore;
  for(const [k,v]of old){if(v===undefined)delete process.env[k];else process.env[k]=v;}
 }
});

async function assertDiscoveryVisibleInExistingChat(payload){
 const ids=new Map(),events=new Map(),mutations=[];
 const node=()=>({children:[],style:{},hidden:false,open:false,textContent:'',
  append(...xs){for(const x of xs){x.parentNode=this;this.children.push(x);}},
  replaceChildren(...xs){this.children=[];this.append(...xs);},
  prepend(...xs){this.append(...xs);},
  set id(v){ids.set(v,this);},
  setAttribute(){},addEventListener(){},
  insertBefore(x){this.append(x);}});
 const shell=node(),ready=node(),thread=node();ready.id='privateReady';thread.id='privateTranscript';
 shell.append(thread);ready.style.display='block';
 let failed=false;
 const existing=readFileSync(new URL('../reality-chat-operational-incident-briefing-v1.js',import.meta.url),'utf8');
 runInNewContext(existing,{
  window:{location:{pathname:'/chat'},realityActiveConversationId:()=>id(12),addEventListener:(k,f)=>events.set(k,f)},
  document:{getElementById:k=>ids.get(k),createElement:node,body:{dataset:{realityRoute:'chat'}},
   visibilityState:'visible',addEventListener(){}},
  MutationObserver:class { constructor(f){mutations.push(f);} observe(){} },
  AbortSignal, fetch:async u=>u.includes('incident_readback')?
   (failed?Response.json({}, {status:503}):Response.json(payload)):Response.json({}, {status:503})
 });
 const wait=()=>new Promise(resolve=>setImmediate(resolve));
 await wait();
 const card=ids.get('realityOwnerUniverseDiscovery');
 const all=n=>[n.textContent,...n.children.flatMap(all)].join(' ');
 assert.equal(card.parentNode,thread);assert.equal(card.hidden,false);assert.equal(card.open,true);
 assert.match(all(card),/Unverified suggestion/);
 assert.match(all(card),/Could packing/);
 assert.match(all(card),/may change how staff reach the printer/);
 failed=true;events.get('reality:saved-chat-readback')();await wait();
 assert.equal(card.hidden,true);assert.doesNotMatch(all(card),/Could packing/);
 ready.style.display='none';mutations.forEach(fn=>fn());assert.equal(card.hidden,true);
}

test('mixed native lanes atomically share cap; duplicate, owner, deployment and revoked attempts are denied',async()=>{
 const attestation='7'.repeat(64),trial=id(91),owner=id(1),d='dpl_DisposableDiscoveryFixture';
 const base=(lane,n,inputs=1000,deploy=d,subject=owner)=>[attestation,trial,subject,deploy,lane,id(n),h('4')]
  .map(quote).join(',')+','+inputs+',2000';
 const statement=(...values)=>'SET ROLE service_role; SELECT public.reality_isolate_reserve_ppf_openai_trial_v1('+base(...values)+')';
 const concurrent=query=>new Promise((resolve,reject)=>{
  const command=spawn('psql',['-X','-qAt','-v','ON_ERROR_STOP=1','-c',query]);let out='',err='';
  command.stdout.on('data',c=>out+=c);command.stderr.on('data',c=>err+=c);
  command.on('error',reject);command.on('close',status=>status===0?resolve(JSON.parse(out.trim()||'null')):reject(Error(err)));
 });
 assert.equal(await concurrent(statement('chat',100,1000,'dpl_OtherDeployment')),null);
 assert.equal(await concurrent(statement('universe',101,1000,d,id(5))),null);
 assert.equal(await concurrent(statement('chat',102,75001)),null);
 sql("UPDATE reality_internal.isolate_ppf_openai_trial_v1 SET approved_at=clock_timestamp()-interval '20 minutes',expires_at=clock_timestamp()-interval '10 minutes'");
 assert.equal(await concurrent(statement('chat',124)),null);
 sql("UPDATE reality_internal.isolate_ppf_openai_trial_v1 SET approved_at=clock_timestamp(),expires_at=clock_timestamp()+interval '10 minutes'");
 const prior=Number(sql('select reserved_microusd from reality_internal.isolate_ppf_openai_trial_v1'));
 sql('UPDATE reality_internal.isolate_ppf_openai_trial_v1 SET reserved_microusd=999990');
 assert.equal(await concurrent(statement('universe',125)),null);
 sql('UPDATE reality_internal.isolate_ppf_openai_trial_v1 SET reserved_microusd='+prior);
 const pair=await Promise.all([concurrent(statement('chat',103)),concurrent(statement('universe',103))]);
 assert.equal(pair.filter(Boolean).length,1);
 const other=await Promise.all(Array.from({length:8},(_,i)=>concurrent(statement(i%2?'chat':'universe',110+i))));
 assert.equal(other.filter(Boolean).length,2);
 assert.equal(sql('select reserved_calls from reality_internal.isolate_ppf_openai_trial_v1'),'8');
 assert.equal(sql('select (reserved_microusd<=1000000 AND reserved_microusd=(SELECT SUM(reserved_microusd) FROM reality_internal.isolate_ppf_openai_trial_calls_v1)) from reality_internal.isolate_ppf_openai_trial_v1'),'t');
 sql('UPDATE reality_internal.isolate_ppf_openai_trial_v1 SET revoked_at=clock_timestamp()');
 assert.equal(await concurrent(statement('chat',120)),null);
});
