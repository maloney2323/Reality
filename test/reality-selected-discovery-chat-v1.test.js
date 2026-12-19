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
const receipt=sha('a'),otherReceipt=sha('b');
const response=()=>({headers:{},setHeader(k,v){this.headers[k]=v;return this;},status(s){this.code=s;return this;},json(x){this.data=x;return this;}});
const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,REALITY_PERSONAL_CHAT_SUPABASE_URL:url,
 REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_fixture',REALITY_CHAT_RECEIPT_HMAC_KEY:'fixture-secret-used-only-for-tests',
 REALITY_STANDALONE_OPENAI_API_KEY:'fixture-only',REALITY_UNIVERSE_PERSISTENCE_KEY:'fixture-db-key',
 REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF:project,REALITY_RELIABILITY_BENCHMARK_PROJECT_REF:project,
 REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL:url};
const cleanedDecision={
 mode:'defer',reason:'The source reports a planned shared printer; the inbound walking route was not described.',
 next_step:'',evidence_ids:['evidence_1'],findings:[{kind:'MATERIAL_UNCERTAINTY',
 finding:'A closer label printer might reduce packing travel, but inbound access is unclear.',
 reconsider_if:'A floor plan clarifies the route.',evidence_ids:['evidence_1'],
 temporal_links:[{from:'PRESENT',to:'FUTURE',assessment:'Moving the printer may change both teams’ access.',evidence_ids:['evidence_1']}]}]};
const row={source_ref:'provider:google-calendar:'+'e'.repeat(64),known_at:'2026-12-19T02:00:00Z',
 evidence_receipt_sha256:sha('c'),decision_receipt_sha256:receipt,decision:cleanedDecision,advisory_signal:{
 intake_packet:'rsp:'+'a'.repeat(32),output_packet:'rsp:'+'b'.repeat(32),
 intake_transformation:'tr:'+'c'.repeat(32),output_transformation:'tr:'+'d'.repeat(32),
 output_sha256:'sha256:'+createHash('sha256').update(JSON.stringify(JSON.stringify(cleanedDecision))).digest('hex')}};
test('signed-in exact selected discovery goes through real Chat reasoning with no source/tool read, and stale or mismatched scope fails closed',async()=>{
 const prior=new Map(Object.keys(env).map(k=>[k,process.env[k]])),fetchBefore=globalThis.fetch;
 Object.assign(process.env,env);
 const messages=[],models=[];let mutationDuring=false,current=true,ambiguous=false,readCount=0,counter=30;
 globalThis.fetch=async(u,o={})=>{
  if(u===url+'/auth/v1/user')return Response.json({id:o.headers.authorization.endsWith('foreign')?other:owner});
  if(u===url+'/rest/v1/rpc/reality_read_owner_external_universe_advisories_v1'){
   readCount++;
   const p=JSON.parse(o.body);
   return Response.json({owner_id:p.p_owner_id,coverage:'CURRENT_AUTHORIZED_RECORDED_ADVISORIES_ONLY',
    items:p.p_owner_id===owner&&current?(ambiguous?[row,row]:[row]):[]});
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
   const request=JSON.parse(o.body),context=JSON.parse(request.input[1].content[0].text).system_context;
   assert.equal(request.store,false);assert.equal(request.tools,undefined);
   assert.deepEqual(context.conversation_continuity.recent_exchanges,[]);
   assert.equal(context.selected_saved_discovery.decision_receipt_sha256,receipt);
   assert.equal(context.selected_saved_discovery.independently_verified,false);
   assert.equal(context.selected_saved_discovery.absence_established,false);
   assert.match(context.selected_saved_discovery.findings[0].temporal_links[0].assessment,/both teams/);
   assert.match(context.selected_discovery_policy,/no provider read/i);
   models.push(request.input.at(-1).content[0].text);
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
  mutationDuring=true;
  const stale=await send(a,{nonce:id(11)});
  assert.equal(stale.code,409);assert.equal(models.length,2);
  assert.equal(messages.filter(x=>x.role==='assistant').length,1);
  assert.equal((await send(a)).code,409);assert.equal(models.length,2);
 }finally{
  globalThis.fetch=fetchBefore;
  for(const [k,v]of prior){if(v===undefined)delete process.env[k];else process.env[k]=v;}
 }
});
