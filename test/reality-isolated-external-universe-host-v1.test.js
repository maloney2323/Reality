import {createHash} from 'node:crypto';
import {test} from 'node:test';
import assert from 'node:assert/strict';
import {configureIsolatedExternalUniverse} from '../src/reality-isolated-external-universe-host-v1.js';

const project='txqgqqievsttobujcsli';
const url='https://'+project+'.supabase.co';
const owner='10000000-0000-4000-8000-000000000001';
const channel='10000000-0000-4000-8000-000000000002';
const event_id='10000000-0000-4000-8000-000000000003';
const attestation='a'.repeat(64);
const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
 VERCEL_DEPLOYMENT_ID:'exact-preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
 REALITY_PERSONAL_CHAT_SUPABASE_URL:url,REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_fixture',
 REALITY_CHAT_RECEIPT_HMAC_KEY:'synthetic-test-seal',REALITY_STANDALONE_OPENAI_API_KEY:'synthetic-test-key',
 REALITY_ISOLATE_EXTERNAL_UNIVERSE_DELIVERY:JSON.stringify({owner,channel,attestation})};

test('isolate-only host rejects unrelated environments before creating a queue',async()=>{
 for(const patch of [{VERCEL_ENV:'production'},{VERCEL_GIT_COMMIT_REF:'main'},
  {REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'wrong'},{REALITY_STANDALONE_OPENAI_API_KEY:''},{REALITY_ISOLATE_CEO_REVIEW_REHEARSAL:'1'}]){
  await assert.rejects(configureIsolatedExternalUniverse({env:{...env,...patch},
   makeQueue:()=>assert.fail('created queue outside isolate')}),/ISOLATED_EXTERNAL_UNIVERSE_NOT_CONFIGURED/);
 }
});

test('queue consumer sends only an exact owner observation to the restricted Ledger RPC',async()=>{
 const calls=[];
 const bind=await configureIsolatedExternalUniverse({env,
  makeQueue:()=>({handleNodeCallback:fn=>fn}),
  readDatabase:session=>{
   assert.equal(session.user_id,owner);
   return {strictSecrets:true,project,url,secretKey:'synthetic-test-db-key'};
  },
  fetchImpl:async(u,options)=>{
   calls.push({u,body:JSON.parse(options.body)});
   return {ok:true,json:async()=>null};
  }
 });
 const record={event_id,owner_id:owner,kind:'EXTERNAL_BUSINESS_OBSERVATION',
   source_ref:'provider:google-calendar:'+'f'.repeat(64),evidence_receipt_sha256:'sha256:'+'e'.repeat(64)};
 const topic={topicName:'reality-universe-external-evidence-v1'};
 await bind.callback(record,{topicName:'unrelated'});
 await bind.callback({...record,owner_id:channel},topic);
 assert.equal(calls.length,0);
 await bind.callback(record,topic);
 assert.equal(calls.length,1);
 assert.equal(calls[0].u,url+'/rest/v1/rpc/reality_isolate_external_universe_delivery_v1');
 assert.equal(calls[0].body.p_path,'universe');
 assert.equal(calls[0].body.p_phase,'claim');
 assert.equal(calls[0].body.p_owner,owner);
 assert.equal(calls[0].body.p_channel,channel);
 assert.equal(calls[0].body.p_payload.event_id,event_id);
});

test('authenticated Calendar ingress uses scoped read-only delivery without a model or authority change',async()=>{
 const connection='10000000-0000-4000-8000-000000000004';
 const claim='10000000-0000-4000-8000-000000000005';
 const now=()=>Date.parse('2026-12-16T12:00:00.000Z');
 const expires_at='2026-12-16T12:05:00.000Z';
 const scope='https://www.googleapis.com/auth/calendar.events.readonly';
 const sha='sha256:'+'1'.repeat(64),resource='fixture-resource',token='fixture-channel-token';
 const readOnly={read_only:true,execution_authorized:false,installation_authorized:false,
  external_actions_authorized:false,production_changed:false};
 const delivery={kind:'EXTERNAL_BUSINESS_OBSERVATION',owner_id:owner,event_id,
  source_ref:'provider:google-calendar:'+'f'.repeat(64),evidence_receipt_sha256:sha};
 const signedHeaders={'x-goog-channel-id':channel,'x-goog-resource-id':resource,
  'x-goog-channel-token':token,'x-goog-resource-state':'exists','x-goog-message-number':'2'};
 const config={owner_id:owner,connection_id:connection,channel_id:channel,channel_revision:sha,
  calendar_id:'isolate-only@example.invalid',access_token:'fixture-readonly-token',scope,expires_at};
 const calendarEnv={...env,REALITY_STANDALONE_OPENAI_API_KEY:'',REALITY_ISOLATE_CALENDAR_PAGE_ACCESS:JSON.stringify(config)};
 const output=[],operations=[];
 let saved=null,seenPage=false,published=false,providerReads=0;
 const options={mode:'calendar',env:calendarEnv,now,readDatabase:()=>({strictSecrets:true,project,url,secretKey:'fixture'}),
  makeQueue:()=>({
   handleNodeCallback:fn=>fn,
   async send(topic,payload){
    assert.equal(JSON.stringify(payload).includes(token),false);
    assert.equal(JSON.stringify(payload).includes(config.access_token),false);
    output.push({topic,payload});
    return {messageId:'synthetic'};
   }
  }),
  async fetchImpl(target,options){
   if(target.startsWith('https://www.googleapis.com/')){
    providerReads++;
    assert.equal(options.method,'GET');assert.equal(options.redirect,'error');
    assert.equal(options.headers.Authorization,'Bearer '+config.access_token);
    assert.equal(new URL(target).searchParams.get('syncToken'),'prior-checkpoint');
    return {ok:true,json:async()=>({items:[{id:'fixture-event',status:'confirmed',summary:'Receiving window revised'}],
     nextSyncToken:'new-checkpoint'})};
   }
   assert.equal(target,url+'/rest/v1/rpc/reality_isolate_external_universe_delivery_v1');
   const {p_phase,p_path,p_owner,p_channel,p_capability,p_payload}=JSON.parse(options.body);
   assert.deepEqual([p_path,p_owner,p_channel,p_capability],['calendar',owner,channel,attestation]);
   operations.push(p_phase);
   let result;
   if(p_phase==='read')result={...readOnly,status:'CURRENT_OWNER_CALENDAR_WATCH',provider:'google-calendar',
    owner_id:owner,channel_id:channel,connection_id:connection,channel_revision:sha,resource_id:resource,
    channel_token_sha256:'sha256:'+createHash('sha256').update(token).digest('hex'),expires_at};
   else if(p_phase==='enqueue'){
    assert.equal(p_payload.resource_id,resource);saved=p_payload;
    result={...readOnly,...saved,status:'CALENDAR_WAKE_RECORDED'};
   }else if(p_phase==='dispatch')result={...readOnly,...saved,status:'CALENDAR_DURABLE_OBSERVATIONS_READY',
    deliveries:seenPage&&!published?[delivery]:[]};
   else if(p_phase==='lease')result={...readOnly,...saved,...(seenPage?
    {status:'CALENDAR_EVIDENCE_PAGE_ALREADY_COMMITTED',page_receipt_sha256:sha}:
    {status:'CALENDAR_EVIDENCE_PAGE_LEASED',claim_id:claim,cursor_basis_sha256:sha,
     sync_token:'prior-checkpoint',page_token:null})};
   else if(p_phase==='access')result={...readOnly,...p_payload,status:'CALENDAR_PAGE_READ_FENCE_CURRENT'};
   else if(p_phase==='commit'){
    assert.equal(JSON.parse(p_payload.observations[0].observation).calendar_title,'Receiving window revised');
    assert.equal(p_payload.observations[0].owner_id,owner);
    delivery.source_ref=p_payload.observations[0].source_ref;
    seenPage=true;result={...readOnly,...saved,status:'CALENDAR_EVIDENCE_PAGE_COMMITTED',page_receipt_sha256:sha,
     claim_id:claim,cursor_basis_sha256:sha,more_pages_queued:false,deliveries:[delivery]};
   }else if(p_phase==='ack'){
    assert.equal(p_payload.event_id,event_id);published=true;
    result={...readOnly,...saved,status:'CALENDAR_DURABLE_OBSERVATION_ACKNOWLEDGED',
     event_id,evidence_receipt_sha256:sha};
   }else assert.fail('unexpected phase '+p_phase);
   return {ok:true,json:async()=>result};
  }
 };
 for(const bad of [{calendar_id:'primary'},{channel_id:owner},{scope:'unscoped'},
   {expires_at:'2026-12-16T11:59:59.000Z'}]){
  await assert.rejects(configureIsolatedExternalUniverse({...options,env:{...calendarEnv,
   REALITY_ISOLATE_CALENDAR_PAGE_ACCESS:JSON.stringify({...config,...bad})}}),/NOT_CONFIGURED/);
 }
 const host=await configureIsolatedExternalUniverse(options);
 assert.equal((await host.notify({...signedHeaders,'x-goog-channel-id':owner})).status,'CALENDAR_NOTIFICATION_UNVERIFIED');
 assert.deepEqual(operations,[]);
 assert.equal((await host.notify({...signedHeaders,'x-goog-channel-token':'wrong'})).status,'CALENDAR_NOTIFICATION_UNVERIFIED');
 assert.deepEqual(operations,['read']);
 assert.equal((await host.notify(signedHeaders)).status,'CALENDAR_WAKE_RECORDED');
 assert.equal(output.length,1);
 const wake=output[0];assert.equal(wake.topic,'reality-calendar-evidence-delivery-v1');
 assert.equal((await host.callback(wake.payload,{topicName:'foreign'})).status,'CALENDAR_EVIDENCE_QUEUE_INPUT_REJECTED');
 assert.equal((await host.callback(wake.payload,{topicName:wake.topic})).status,'CALENDAR_EVIDENCE_PAGE_COMMITTED');
 assert.deepEqual(output[1],{topic:'reality-universe-external-evidence-v1',payload:delivery});
 assert.equal(providerReads,1);
 assert.equal((await host.callback(wake.payload,{topicName:wake.topic})).status,'CALENDAR_EVIDENCE_PAGE_ALREADY_COMMITTED');
 assert.equal(providerReads,1);assert.equal(output.length,2);
 assert.equal(published,true);
});


test('two exact release observations can arrive on one isolate without widening either grant',async()=>{
 const epoch=Date.parse('2026-12-17T18:00:00Z');
 let at=epoch;
 const next='10000000-0000-4000-8000-000000000006';
 const config=(event,h,seconds)=>({owner,event,source_ref:'provider:reality-release:isolated-check',
  receipt:'sha256:'+h.repeat(64),scope_revision:'sha256:'+'b'.repeat(64),attestation:h.repeat(64),
  expires_at:new Date(epoch+seconds*1000).toISOString()});
 const first=config(event_id,'c',5),second=config(next,'d',60);
 const notice=b=>({kind:'EXTERNAL_BUSINESS_OBSERVATION',owner_id:b.owner,event_id:b.event,
  source_ref:b.source_ref,evidence_receipt_sha256:b.receipt});
 const topic={topicName:'reality-universe-external-evidence-v1'};
 const calls=[];
 const bind=exact=>configureIsolatedExternalUniverse({env:{...env,
  REALITY_ISOLATE_EXACT_RELEASE_OBSERVATION:JSON.stringify(exact)},now:()=>at,
  makeQueue:()=>({handleNodeCallback:fn=>fn}),
  readDatabase:session=>{
   assert.equal(session.user_id,owner);
   return {strictSecrets:true,project,url,secretKey:'fixture'};
  },
  fetchImpl:async(u,options)=>{
   assert.equal(u,url+'/rest/v1/rpc/reality_isolate_exact_release_observation_v1');
   calls.push(JSON.parse(options.body));return Response.json(null);
  }
 });
 const host=await bind([first,second]);
 for(const payload of [{...notice(first),evidence_receipt_sha256:second.receipt},
  {...notice(second),source_ref:'provider:reality-release:other'},
  {...notice(second),owner_id:channel},{...notice(second),event_id:channel}])await host.callback(payload,topic);
 assert.deepEqual(calls,[]);
 await host.callback(notice(first),topic);
 at=epoch+5000;
 await host.callback(notice(first),topic);
 await host.callback(notice(second),topic);
 const afterColdStart=await bind([first,second]);
 await afterColdStart.callback(notice(second),topic);
 assert.deepEqual(calls.map(c=>[c.p_phase,c.p_payload.event_id,c.p_capability]),
  [['claim',first.event,first.attestation],['claim',second.event,second.attestation],
   ['claim',second.event,second.attestation]]);
 const singleton=await bind(second);
 await singleton.callback(notice(second),topic);
 assert.equal(calls.length,4);
 for(const bad of [[],[first,{...first,receipt:second.receipt}],[first,{...second,expires_at:'unknown'}],
  Array.from({length:17},()=>second)])await assert.rejects(bind(bad),/NOT_CONFIGURED/);
});

test('existing isolate host publishes and reads back only an opted-in exact standing original',async()=>{
 const claim_id='10000000-0000-4000-8000-000000000004';
 const sha=(n)=>'sha256:'+n.repeat(64);
 const scope={owner_id:owner,event_id,claim_id,schedule_binding_sha256:sha('a'),
  authority_receipt_sha256:sha('b'),evidence_fingerprint:'c'.repeat(64)};
 const safe={verified_current_gap:false,original_job_created:false,execution_authorized:false,
  installation_authorized:false,production_changed:false};
 const config={owner,event:event_id,attestation,source_system:'business-fixture',
  source_ref:'provider:business-fixture:independent-observation',receipt:sha('d'),scope_revision:sha('e'),
  standing_capability_inquiry:true,expires_at:'2026-12-18T20:00:00Z'};
 let now=Date.parse('2026-12-18T19:00:00Z'),notice;
 const rpc=[];
 const host=await configureIsolatedExternalUniverse({
  env:{...env,REALITY_ISOLATE_EXACT_BUSINESS_OBSERVATION:JSON.stringify(config)},now:()=>now,
  makeQueue:()=>({handleNodeCallback:fn=>fn,async send(topic,payload,options){
   assert.equal(topic,'reality-universe-external-evidence-v1');
   assert.equal(options.idempotencyKey,'standing-inquiry:'+event_id);
   notice=payload;
   return {messageId:'fixture'};
  }}),
  readDatabase:session=>{
   assert.equal(session.user_id,owner);
   return {strictSecrets:true,project,url,secretKey:'fixture-db-key'};
  },
  async fetchImpl(target,options){
   assert.equal(options.headers.authorization,'Bearer fixture-db-key');
   const p=JSON.parse(options.body);
   rpc.push(target);
   if(target.endsWith('/reality_prepare_exact_standing_capability_inquiry_v1')){
    assert.deepEqual(p,{p_owner_id:owner,p_claim_id:claim_id,p_evidence_fingerprint:scope.evidence_fingerprint});
    return {status:200,ok:true,json:async()=>({...scope,...safe,status:'EXACT_STANDING_INQUIRY_DELIVERY_READY'})};
   }
   assert.equal(target,url+'/rest/v1/rpc/reality_exact_standing_capability_inquiry_v1');
   assert.equal(p.p_operation,'readback');
   const {worker_lease_id,...binding}=p.p_payload;
   assert.match(worker_lease_id,/^[0-9a-f-]{36}$/);
   assert.deepEqual(binding,scope);
   return {status:200,ok:true,json:async()=>({...p.p_payload,...safe,
    status:'OWNER_SCHEDULED_CAPABILITY_INQUIRY_RECORDED',independent_current_gap_verified:false,inquiry_receipt_sha256:sha('f')})};
  }
 });
 const locator={owner_id:owner,claim_id,evidence_fingerprint:scope.evidence_fingerprint};
 assert.equal((await host.publishStandingInquiry({...locator,owner_id:channel})).status,'STANDING_INQUIRY_NOT_ADMITTED');
 assert.equal(rpc.length,0);
 assert.equal((await host.publishStandingInquiry(locator)).status,'STANDING_INQUIRY_DELIVERY_ACCEPTED');
 assert.equal((await host.callback(notice,{topicName:'reality-universe-external-evidence-v1'})).status,'OWNER_SCHEDULED_CAPABILITY_INQUIRY_RECORDED');
 assert.equal(rpc.length,2);
 now=Date.parse(config.expires_at);
 assert.equal((await host.publishStandingInquiry(locator)).status,'STANDING_INQUIRY_NOT_ADMITTED');
 assert.equal((await host.callback(notice,{topicName:'reality-universe-external-evidence-v1'})).status,'STANDING_INQUIRY_DELIVERY_REJECTED');
 assert.equal(rpc.length,2);
});

test('authenticated exact parent runs the existing producer once and recovers a rejected first send',async()=>{
 const now=()=>Date.parse('2026-12-18T18:00:00Z');
 const claim='10000000-0000-4000-8000-000000000007';
 const intent='10000000-0000-4000-8000-000000000008';
 const fingerprint='e'.repeat(64);
 const scope_revision='sha256:'+'1'.repeat(64),receipt='sha256:'+'2'.repeat(64);
 const source_ref='provider:inventory-receiving:fixture-first-send';
 const topic={topicName:'reality-universe-external-evidence-v1'};
 const parent={kind:'EXTERNAL_BUSINESS_OBSERVATION',owner_id:owner,event_id,source_ref,evidence_receipt_sha256:receipt};
 const noAuthority={verified_current_gap:false,original_job_created:false,execution_authorized:false,
  installation_authorized:false,production_changed:false};
 const cap='fixture-inventory-receiving';
 const title='Original authorized receiving fixture';
 let saved=null,reserves=0,models=0,sends=0,deny=false;
 const host=await configureIsolatedExternalUniverse({
  env:{...env,REALITY_STANDALONE_OPENAI_API_KEY:'fixture-key-for-tests-only',
   REALITY_ISOLATE_EXACT_BUSINESS_OBSERVATION:JSON.stringify({owner,event:event_id,source_ref,
    source_system:'inventory-receiving',receipt,scope_revision,attestation,standing_capability_inquiry:true,
    expires_at:new Date(now()+900000).toISOString()})},
  now,readDatabase:()=>({strictSecrets:true,project,url,secretKey:'fixture-db-key'}),
  makeQueue:()=>({handleNodeCallback:fn=>fn,send:async(q,delivery,options)=>{
   assert.equal(q,topic.topicName);
   assert.equal(options.idempotencyKey,'standing-schedule:'+intent);
   assert.equal(delivery.claim_id,claim);
   assert.equal(delivery.intent_id,intent);
   assert.equal(delivery.evidence_fingerprint,fingerprint);
   assert.equal(JSON.stringify(delivery).includes(attestation),false);
   sends++;
   if(sends===1)throw Error('QUEUE_NOT_ACCEPTED');
   return {messageId:'exact-recovery-accepted'};
  }}),
  async fetchImpl(target,options){
   const body=JSON.parse(options.body);
   const reply=data=>({ok:true,json:async()=>data});
   if(target==='https://api.openai.com/v1/responses'){
    models++;
    assert.equal(body.tool_choice,'none');
    const [employee,reviewer]=body.text.format.schema.properties.employee_function_id.enum;
    return reply({id:'resp_fixture_first_send',status:'completed',output:[{type:'message',
     content:[{type:'output_text',text:JSON.stringify({capability_key:cap,employee_function_id:employee,
      reviewer_function_id:reviewer,role_rationale:'A bounded existing role checks the exact source.',
      investigation_scope:'Inspect only the currently scoped observation and its evidence.',
      independent_test_requirement:'A separate read will be required to establish the resulting condition.',
      evidence_limitations:'The original observation cannot prove its own outcome.',
      estimate_minutes_low:30,estimate_minutes_high:45})}]}]});
   }
   if(target.endsWith('/reality_isolate_exact_release_observation_v1')){
    if(body.p_phase==='standing_recover'){
     assert.deepEqual(body.p_payload,parent);
     assert.equal(body.p_scope_revision,scope_revision);
     return reply(deny?null:saved);
    }
    assert.equal(body.p_phase,'claim');
    return reply(null);
   }
   if(target.endsWith('/reality_read_owner_routine_delegation_v1')){
    assert.deepEqual(body,{p_owner_id:owner});
    return reply({status:'OWNER_STANDING_ROUTINE_DELEGATION_READ_ONLY',owner_id:owner,scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',
     owner_scope_verified:true,currently_active:true,external_actions_authorized:false,
     installation_authorized:false,shift_execution_authorized:false});
   }
   assert.equal(target,url+'/rest/v1/rpc/reality_exact_standing_schedule_intent_v1');
   if(body.p_operation==='reserve_parent'){
    reserves++;
    assert.deepEqual(body.p_request,{...parent,scope_revision});
    if(deny)return reply({status:'NO_NEW_STANDING_CAPABILITY_REQUIRING_ROLE_TRIAGE',model_triage_authorized:false,
     new_original_jobs_created:0,...noAuthority});
    return reply({status:'STANDING_CAPABILITY_ROLE_TRIAGE_CLAIMED',owner_id:owner,claim_id:claim,
     evidence_fingerprint:fingerprint,scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_triage_authorized:true,
     new_original_jobs_created:0,...noAuthority,capability_key:cap,source_title:title,
     source_observation:{key:cap,title,verified_missing_capability:false,executable_job:false,installation_authorized:false}});
   }
   assert.equal(body.p_operation,'stage_bound');
   const {proposal,...original}=body.p_request;
   assert.deepEqual(original,parent);
   assert.equal(proposal.p_owner_id,owner);assert.equal(proposal.p_claim_id,claim);
   assert.equal(proposal.p_evidence_fingerprint,fingerprint);
   saved={status:'EXACT_STANDING_SCHEDULE_PARENT_BOUND',owner_id:owner,claim_id:claim,
    evidence_fingerprint:fingerprint,intent_id:intent,parent_event_id:event_id,
    parent_evidence_receipt_sha256:receipt,...noAuthority};
   return reply(saved);
  }
 });
 await host.callback(parent,{topicName:'wrong-topic'});
 await host.callback({...parent,evidence_receipt_sha256:'sha256:'+'3'.repeat(64)},topic);
 assert.deepEqual([reserves,models,sends],[0,0,0]);
 deny=true;
 await host.callback(parent,topic);
 assert.deepEqual([reserves,models,sends],[1,0,0]);
 deny=false;
 await assert.rejects(host.callback(parent,topic),/PUBLICATION_UNCONFIRMED/);
 assert.deepEqual([reserves,models,sends],[2,1,1]);
 assert.equal(saved.intent_id,intent);
 await host.callback(parent,topic);
 assert.deepEqual([reserves,models,sends],[2,1,2]);
});
