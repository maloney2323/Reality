import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import chat from '../api/reality/personal-chat.js';
import {establishVerifiedPasskeySession} from '../src/reality-private-chat-auth-v0.1.js';
import {discoveryQuestionRequestId} from '../src/reality-owner-external-universe-chat-v1.js';

const id=n=>'a0000000-0000-4000-8000-'+String(n).padStart(12,'0');
const sha=c=>'sha256:'+c.repeat(64);
const project='txqgqqievsttobujcsli',url='https://'+project+'.supabase.co';
const owner=id(1),other=id(2),conversationId=id(3);
const receipt=sha('a'),otherReceipt=sha('b'),channel=id(18),connection=id(19),target=id(20),approval=id(21);
const providerEvent='fixture-handover',providerSource='provider:google-calendar:'+createHash('sha256').update(JSON.stringify([owner,connection,providerEvent])).digest('hex');
const response=()=>({headers:{},setHeader(k,v){this.headers[k]=v;return this;},status(s){this.code=s;return this;},json(x){this.data=x;return this;}});
const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,REALITY_PERSONAL_CHAT_SUPABASE_URL:url,
 REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_fixture',REALITY_CHAT_RECEIPT_HMAC_KEY:'fixture-secret-used-only-for-tests',
 REALITY_STANDALONE_OPENAI_API_KEY:'fixture-only',REALITY_UNIVERSE_PERSISTENCE_KEY:'fixture-db-key',
 REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF:project,REALITY_RELIABILITY_BENCHMARK_PROJECT_REF:project,
 REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL:url,REALITY_ISOLATE_CALENDAR_EXACT_ACCESS:JSON.stringify({owner_id:owner,
  channel_id:channel,connection_id:connection,channel_revision:sha('d'),expires_at:'2099-01-01T00:00:00Z',
  scope:'https://www.googleapis.com/auth/calendar.events.readonly',calendar_id:'private-test',access_token:'synthetic-calendar-token'})};
const cleanedDecision={
 mode:'defer',reason:'The source reports a planned shared printer; the inbound walking route was not described.',
 next_step:'',evidence_ids:['evidence_1'],findings:[{kind:'MATERIAL_UNCERTAINTY',
 finding:'A closer label printer might reduce packing travel, but inbound access is unclear.',
 reconsider_if:'A floor plan clarifies the route.',evidence_ids:['evidence_1'],
 temporal_links:[{from:'PRESENT',to:'FUTURE',assessment:'Moving the printer may change both teams’ access.',evidence_ids:['evidence_1']}]}]};
const row={source_ref:providerSource,known_at:'2026-12-19T02:00:00Z',
 evidence_receipt_sha256:sha('c'),decision_receipt_sha256:receipt,decision:cleanedDecision,advisory_signal:{
 intake_packet:'rsp:'+'a'.repeat(32),output_packet:'rsp:'+'b'.repeat(32),
 intake_transformation:'tr:'+'c'.repeat(32),output_transformation:'tr:'+'d'.repeat(32),
 output_sha256:'sha256:'+createHash('sha256').update(JSON.stringify(JSON.stringify(cleanedDecision))).digest('hex')}};
test('signed-in exact selected discovery goes through real Chat reasoning with no source/tool read, and stale or mismatched scope fails closed',async()=>{
 const prior=new Map(Object.keys(env).map(k=>[k,process.env[k]])),fetchBefore=globalThis.fetch;
 Object.assign(process.env,env);
 const messages=[],models=[];let mutationDuring=false,current=true,ambiguous=false,readCount=0,counter=30;
 let approvalState=null,approvedRequest=null,claim=null,durable=null,providerReads=0,permissionWrites=0,mutateOnProvider=false;
 const boundary={read_only:true,execution_authorized:false,installation_authorized:false,external_actions_authorized:false,production_changed:false};
 globalThis.fetch=async(u,o={})=>{
  if(u===url+'/auth/v1/user')return Response.json({id:o.headers.authorization.endsWith('foreign')?other:owner});
  if(u===url+'/rest/v1/rpc/reality_read_owner_external_universe_advisories_v1'){
   readCount++;
   const p=JSON.parse(o.body);
   return Response.json({owner_id:p.p_owner_id,coverage:'CURRENT_AUTHORIZED_RECORDED_ADVISORIES_ONLY',
    items:p.p_owner_id===owner&&current?(ambiguous?[row,row]:[row]):[]});
  }
  if(u===url+'/rest/v1/rpc/reality_read_saved_work_fresh_choices_v1'){
   const r=JSON.parse(o.body),active=r.p_request===approvedRequest;
   return Response.json({status:'EXACT_SAVED_WORK_FRESH_CHOICES',owner_id:r.p_owner,source_id:r.p_source,source_head_sha256:sha('9'),
    entries:[{entry_kind:'SAVED_CHAT_INQUIRY',entry_id:r.p_request,due_at:null,
     state:active?approvalState:'AVAILABLE',approval_id:active?approval:null,
     target_event_id:active?target:null,target_receipt_sha256:active?row.evidence_receipt_sha256:null}],
    targets:[{target_event_id:target,target_receipt_sha256:row.evidence_receipt_sha256,observed_at:row.known_at,observation_preview:'Selected'},
      {target_event_id:id(22),target_receipt_sha256:sha('f'),observed_at:row.known_at,observation_preview:'Other owner-visible record'}],
    provider_read_authorized:false,execution_authorized:false});
  }
  if(u===url+'/rest/v1/rpc/reality_set_saved_work_fresh_approval_v1'){
   const r=JSON.parse(o.body);
   assert.equal(r.p_target,target);assert.equal(r.p_target_receipt,row.evidence_receipt_sha256);
   assert.equal(r.p_kind,'SAVED_CHAT_INQUIRY');assert.equal(r.p_request,r.p_entry);
   permissionWrites++;
   approvedRequest=r.p_request;approvalState=r.p_action==='approve'?'APPROVED':'REVOKED';
   return Response.json({status:'EXACT_SAVED_WORK_FRESH_'+(approvalState==='APPROVED'?'APPROVED':'REVOKED'),
    owner_id:r.p_owner,source_id:r.p_source,source_head:r.p_head,entry_kind:r.p_kind,entry_id:r.p_entry,
    target_event_id:r.p_target,target_receipt_sha256:r.p_target_receipt,approval_id:r.p_approval,execution_authorized:false});
  }
  if(u===url+'/rest/v1/rpc/reality_saved_chat_fresh_read_v1'){
   const {p_phase:phase,p:r}=JSON.parse(o.body);
   assert.equal(r.request_id,approvedRequest);
   if(approvalState!=='APPROVED')return Response.json(null);
   const base={...boundary,kind:r.kind,owner_id:owner,request_id:r.request_id,source_basis_sha256:r.source_basis_sha256,
    source_ref:r.source_ref,claim_id:id(23)};
   if(phase==='claim'){
    if(claim)return Response.json(null);claim=id(23);
    return Response.json({...base,status:'SAVED_WORK_FRESH_INQUIRY_RESERVED',follow_up_model_reserved:true});
   }
   if(phase==='read'){
    if(r.evidence_option_id&&!durable)return Response.json({...base,status:'UNIVERSE_FRESH_READ_REQUIRED'});
    return Response.json({...base,status:'SAVED_WORK_FRESH_INQUIRY_CURRENT',snapshot_sha256:sha('8'),
     authorized_read_options:[{id:'read_1',owner_id:owner,source_ref:providerSource,read_only:true,
      exact_read_authorized:true,basis_sha256:sha('8'),max_cost_units:1,description:'One exact current Calendar read'}],
      ...(r.evidence_option_id?{selected_observation:durable,selected_option_id:'read_1',selected_option_sha256:sha('8')}:{})});
   }
   const exact={...boundary,owner_id:owner,event_id:r.request_id,claim_id:claim,source_ref:providerSource,
    evidence_receipt_sha256:row.evidence_receipt_sha256,channel_id:channel,channel_revision:sha('d'),connection_id:connection,
    evidence_option_id:'read_1',evidence_option_sha256:sha('8'),read_id:id(24)};
   if(phase==='fresh_reserve')return Response.json({...exact,status:'CALENDAR_EXACT_READ_RESERVED'});
   if(phase==='fresh_current')return Response.json({...exact,status:'CALENDAR_EXACT_READ_CURRENT'});
   if(phase==='fresh_access')return Response.json({...exact,status:'CALENDAR_EXACT_PRIVATE_LOCATOR',provider_event_id:providerEvent});
   assert.equal(phase,'fresh_commit');
   durable={...r.observation,observation_receipt_sha256:sha('7'),source_read_authorized:true,
    evidence_basis_sha256:r.observation.provider_revision_sha256};
   return Response.json({...exact,status:'CALENDAR_EXACT_READ_RECORDED',observation_receipt_sha256:sha('7'),
    provider_revision_sha256:r.observation.provider_revision_sha256});
  }
  if(u.startsWith('https://www.googleapis.com/calendar/')){
   providerReads++;
   assert.equal(o.method,'GET');assert.match(u,/\/calendars\/private-test\/events\/fixture-handover\?/);
   assert.equal(o.headers.Authorization,'Bearer synthetic-calendar-token');
   if(mutateOnProvider)current=false;
   return Response.json({id:providerEvent,status:'confirmed',summary:'Printer location remains proposed',
    updated:new Date().toISOString(),start:{dateTime:'2026-12-20T12:00:00Z'}});
  }
  if(u.startsWith(url+'/rest/v1/reality_chat_messages')){
   if(o.method==='POST'){
    const item={...JSON.parse(o.body),id:id(counter++),created_at:'2026-12-19T03:00:00Z'};
    messages.push(item);return Response.json([item]);
   }
   const params=new URL(u).searchParams;
   assert.ok(params.has('request_id'),'selected discovery should only read exact request history');
   return Response.json(messages.filter(x=>x.user_id===params.get('user_id')?.slice(3)&&
    x.request_id===params.get('request_id')?.slice(3)));
  }
  if(u===url+'/rest/v1/rpc/reality_publish_conversational_reply_v1'){
   const x=JSON.parse(o.body),reply=id(counter++);
   assert.ok(messages.some(m=>m.id===x.p_user_message_id&&m.request_id===x.p_request_id));
   messages.push({id:reply,request_id:x.p_request_id,user_id:x.p_user_id,conversation_id:x.p_conversation_id,
    role:'assistant',content:x.p_content,created_at:'2026-12-19T03:00:01Z'});
   return Response.json(reply);
  }
  if(u==='https://api.openai.com/v1/responses'){
   const request=JSON.parse(o.body);
   if(request.text?.format?.name==='reality_universe_select_evidence'){
    assert.match(request.input[1].content,/selected_discovery/);return Response.json({status:'completed',output_text:'{"choice":"read_1"}'});
   }
   const context=JSON.parse(request.input[1].content[0].text).system_context;
   assert.equal(request.store,false);assert.equal(request.tools,undefined);
   assert.deepEqual(context.conversation_continuity.recent_exchanges,[]);
   assert.equal(context.selected_saved_discovery.decision_receipt_sha256,receipt);
   assert.equal(context.selected_saved_discovery.independently_verified,false);
   assert.equal(context.selected_saved_discovery.absence_established,false);
   assert.match(context.selected_saved_discovery.findings[0].temporal_links[0].assessment,/both teams/);
   assert.match(context.selected_discovery_policy,/Do not claim a provider read/i);
   models.push(request.input.at(-1).content[0].text);
   if(context.selected_saved_discovery.approved_fresh_observation)assert.match(
    context.selected_saved_discovery.approved_fresh_observation.observation,/Printer location remains proposed/);
   if(mutationDuring)current=false;
   return Response.json({id:'resp_fixture',model:'synthetic',output_text:'The plan may shorten packing travel. Inbound access remains unresolved; a floor plan could clarify it.'});
  }
  assert.fail('Unexpected provider/tool/authority route: '+u);
 };
 try{
  const cookie=async tag=>{
   const r=response();
   await establishVerifiedPasskeySession(r,{access_token:'fixture-session-access-'+tag,
    refresh_token:'fixture-session-refresh-'+tag,expires_in:3600});
   return r.headers['Set-Cookie'].split(';')[0];
  };
  const a=await cookie('owner'),b=await cookie('foreign');
  async function send(who,settings={}){
   const {nonce=id(10),reference=receipt,question='What makes this relevant now, and what could we check next?',
    headers={},extra={},requestOverride,withoutSelection=false}=settings;
   const requestId=requestOverride??discoveryQuestionRequestId({conversationId,nonce,receipt:reference});
   const r=response();
   await chat({method:'POST',headers:{origin:'https://isolate.test',host:'isolate.test',
    'content-type':'application/json',...(who?{cookie:who}:{}),...headers},query:{},
    body:{conversation_id:conversationId,request_id:requestId,message:question,
     ...(withoutSelection?{}:{discovery_question:{nonce,receipt_sha256:reference}}),...extra}},r);
   return r;
  }
  const before=messages.length;
  assert.equal((await send(null)).code,401);
  assert.equal((await send(b)).code,409);
  assert.equal((await send(a,{reference:otherReceipt})).code,409);
  assert.equal((await send(a,{headers:{'sec-fetch-site':'cross-site'}})).code,409);
  assert.equal((await send(a,{extra:{source_text:'pretend it was verified'}})).code,409);
  assert.equal((await send(a,{extra:{goal_command:'SET_ACTIVE'}})).code,409);
  assert.equal((await send(a,{withoutSelection:true})).code,409);
  ambiguous=true;assert.equal((await send(a)).code,409);ambiguous=false;
  assert.equal(messages.length,before);assert.equal(models.length,0);
  const first=await send(a);
  assert.equal(first.code,200,JSON.stringify({error:first.data?.error,stage:first.data?.stage,readCount}));
  assert.equal(first.data.selected_discovery_receipt_sha256,receipt);
  assert.equal(first.data.provider_read_performed,false);assert.equal(first.data.execution_authorized,false);
  assert.equal(first.data.continuity.current_answer_persisted,true);
  assert.match(first.data.answer,/unverified discovery/);
  assert.match(models[0],/relevant now/);
  assert.equal(messages.length,2);
  const replay=await send(a);
  assert.equal(replay.data.replayed,true);assert.equal(replay.data.selected_discovery_receipt_sha256,receipt);
  assert.equal(replay.data.read_only_conversation,true);assert.equal(messages.length,2);assert.equal(models.length,1);
  assert.equal((await send(a,{reference:otherReceipt,requestOverride:first.data.original_request_id})).code,409);
  const readback=response();
  await chat({method:'GET',headers:{cookie:a},query:{conversation_id:conversationId,
   universe_fresh_evidence_choices:'1',request_id:first.data.original_request_id}},readback);
  assert.equal(readback.code,409);
  const selection={nonce:id(10),receipt_sha256:receipt};
  const request_id=first.data.original_request_id;
  async function selectedRequest(body,query={}){
   const r=response();
   await chat({method:body?'POST':'GET',headers:{cookie:a,origin:'https://isolate.test',host:'isolate.test',
    'content-type':'application/json'},query:{conversation_id:conversationId,request_id,...query},
    ...(body?{body:{conversation_id:conversationId,request_id,discovery_question:selection,...body}}:{})},r);
   return r;
  }
  const choices=await selectedRequest(null,{universe_fresh_evidence_choices:'1',
   discovery_nonce:selection.nonce,discovery_receipt:receipt});
  assert.equal(choices.code,200);assert.equal(choices.data.targets.length,1);
  assert.equal(choices.data.targets[0].target_event_id,target);
  const explicit={saved_work_advisory:true,approved_fresh_read_id:approval};
  assert.equal((await selectedRequest(explicit)).code,409);
  assert.equal(providerReads,0);assert.equal(permissionWrites,0);
  const grant={action:'approve',entry_kind:'SAVED_CHAT_INQUIRY',entry_id:request_id,approval_id:approval,
   source_head_sha256:sha('9'),target_event_id:target,target_receipt_sha256:row.evidence_receipt_sha256};
  assert.equal((await selectedRequest({universe_fresh_evidence_approval:{...grant,target_event_id:id(22)}})).code,409);
  assert.equal(permissionWrites,0);
  assert.equal((await selectedRequest({universe_fresh_evidence_approval:grant})).code,200);
  assert.equal(providerReads,0);
  assert.equal((await selectedRequest({...explicit,approved_fresh_read_id:id(22)})).code,409);
  const fresh=await selectedRequest(explicit);
  assert.equal(fresh.code,200,JSON.stringify(fresh.data));
  assert.equal(fresh.data.status,'EXACT_DISCOVERY_FOLLOW_UP_EVIDENCE_READ_ONLY');
  assert.equal(fresh.data.provider_read_performed,true);assert.equal(fresh.data.independently_verified,false);
  assert.equal(fresh.data.observation_receipt_sha256,sha('7'));assert.equal(providerReads,1);
  assert.equal((await selectedRequest(explicit)).data.provider_read_performed,false);assert.equal(providerReads,1);
  assert.equal((await selectedRequest({universe_fresh_evidence_approval:{...grant,action:'revoke'}})).code,200);
  assert.equal((await selectedRequest(explicit)).code,409);assert.equal(providerReads,1);
  const second=await send(a,{nonce:id(11)});
  assert.equal(second.code,200);claim=null;durable=null;
  const request2=second.data.original_request_id;
  async function secondRequest(body){
   const r=response();
   await chat({method:'POST',headers:{cookie:a,origin:'https://isolate.test',host:'isolate.test',
    'content-type':'application/json'},query:{},body:{conversation_id:conversationId,request_id:request2,
     discovery_question:{nonce:id(11),receipt_sha256:receipt},...body}},r);
   return r;
  }
  assert.equal((await secondRequest({universe_fresh_evidence_approval:{...grant,entry_id:request2}})).code,200);
  mutateOnProvider=true;
  assert.equal((await secondRequest(explicit)).code,409);
  assert.equal(providerReads,2);assert.equal(durable,null);
  assert.equal(models.length,3);assert.equal(messages.filter(x=>x.role==='assistant').length,2);
  assert.equal((await secondRequest({universe_fresh_evidence_approval:{...grant,action:'revoke',entry_id:request2}})).code,200);
  current=true;mutationDuring=true;
  const stale=await send(a,{nonce:id(12)});
  assert.equal(stale.code,409);assert.equal(models.length,4);
  assert.equal(messages.filter(x=>x.role==='assistant').length,2);
  assert.equal((await send(a)).code,409);assert.equal(models.length,4);
 }finally{
  globalThis.fetch=fetchBefore;
  for(const [k,v]of prior){if(v===undefined)delete process.env[k];else process.env[k]=v;}
 }
});
