import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
import {shiftRpc} from '../src/reality-governed-shift-boundary-v1.js';

test('only the ordinary reply claim recognizes an HTTP 200 null denial',async()=>{
 const call=(action,response)=>shiftRpc({url:'https://mock.invalid',secretKey:'mock'},
  'reality_isolate_ordinary_chat_consent_v1',{p_action:action},{fetchImpl:async()=>response});
 assert.equal(await call('claim',Response.json(null)),null);
 for(const action of ['read','approve'])await assert.rejects(call(action,Response.json(null)));
 await assert.rejects(call('claim',Response.json(null,{status:403})));
 await assert.rejects(call('claim',new Response('not JSON')));
});

const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
const logic=html.slice(html.indexOf('function localSalutation('),html.indexOf('async function loadSaved()'));
const session={conversation_id:'one',request_id:'11111111-1111-4111-8111-111111111111',saved:true,replayed:false,duplicate_content:false,save_receipt_kind:'AUTHENTICATED_POSTGREST_INSERT_ROW'};
function setup(change={},confirm={}){
 const calls=[];
 const c={conversation_id:'one',request_id:'11111111-1111-4111-8111-111111111111',execution_authorized:false,installation_authorized:false,
  external_actions_authorized:false,maximum_calls:8,maximum_usd:'1.00',fingerprint:'sha256:'+'a'.repeat(64),
  expires_at:new Date(Date.now()+60000).toISOString(),status:'ORDINARY_CHAT_APPROVAL_REQUIRED',...change};
 const ctx={el:()=>({addEventListener(){}}),AbortSignal,URLSearchParams,fetch:async(path,options)=>{
  const body=options.body&&JSON.parse(options.body);
  calls.push(body||'lookup');
  return {ok:true,json:async()=>({ok:true,ordinary_chat_consent:{...c,...(body?{status:'ORDINARY_CHAT_APPROVED',...confirm}:{})}})};
 }};
 runInNewContext(logic,ctx);
 return {calls,ctx,send:(saved=session,current=()=>true)=>ctx.authorizeFreshTurn('one','11111111-1111-4111-8111-111111111111',saved,current)};
}
test('only new send binds the exact scope',async()=>{
 const {send,calls}=setup();
 assert.deepEqual(calls,[]);await send();
 assert.deepEqual(calls,['lookup',{conversation_id:'one',request_id:'11111111-1111-4111-8111-111111111111',scope_fingerprint:'sha256:'+'a'.repeat(64)}]);
 assert.doesNotMatch(html,/Approve & reply|Check reply permission/);
});
test('recovery, duplicates and changed threads do not authorize calls',async()=>{
 const {send,calls}=setup();
 for(const bad of [{replayed:true},{request_id:'other'},{duplicate_content:true},{save_receipt_kind:null}])
  await assert.rejects(send({...session,...bad}));
 await assert.rejects(send(session,()=>false));
 assert.deepEqual(calls,[]);
});
test('reject expired, broadened, changed or already claimed consent',async()=>{
 for(const bad of [{expires_at:'2000-01-01'},{maximum_calls:9},{execution_authorized:true},{status:'ORDINARY_CHAT_ALREADY_STARTED'}]){
  const {send,calls}=setup(bad);await assert.rejects(send());assert.deepEqual(calls,['lookup']);
 }
 await assert.rejects(setup({},{fingerprint:'sha256:'+'b'.repeat(64)}).send());
});
test('greeting renders before the first network result and never asks for consent',async()=>{
 const {ctx,calls}=setup();
 const api=readFileSync(new URL('../api/reality/personal-chat.js',import.meta.url),'utf8');
 assert.ok(api.includes(logic.slice(0,logic.indexOf('let ordinarySend')).trim()));
 for(const text of ['Hello, investigate this','Hey, what now?','Hello\\nstart a shift','what should I investigate?'])
  assert.equal(ctx.localSalutation(text),null);
 const messages=[],items={privatePrompt:{value:'Hello',dispatchEvent(){}},privateGoalCommand:{value:''},privateSend:{},privateTranscript:{}};
 Object.assign(ctx,{el:k=>items[k],crypto,Event,window:{},conversationId:()=>'one',status(){},
  bubble:(role,text)=>{messages.push([role,text]);return {dataset:{},querySelector:()=>({})}},
  fetch:async path=>{calls.push(path);return new Promise(()=>{})}});
 runInNewContext('ordinarySend=true;'+html.slice(html.indexOf('let privateChatSending=false;'),html.indexOf('// The Send action is the only client-side')),ctx);
 const start=performance.now();
 void items.privateSend.onclick({isTrusted:true});
 assert.deepEqual(messages,[['user','Hello'],['assistant','Hello!']]);
 assert.ok(performance.now()-start<1000);
 assert.deepEqual(calls,['/api/reality/personal-chat-intake']);
});
test('remove empty UI placeholders without changing a saved message or draft',()=>{
 const workspace=readFileSync(new URL('../reality-chat-workspace-v1.js',import.meta.url),'utf8');
 const clean=runInNewContext(workspace.slice(workspace.indexOf('function clearEmptyChrome('),
   workspace.indexOf('  clearEmptyChrome(chat);'))+';clearEmptyChrome');
 for(const scope of ['#privateTranscript','textarea','.bubble','']){
  const row={textContent:'nullnull',children:[],closest:selector=>scope&&selector.includes(scope),
   replaceChildren(){this.textContent=''},classList:{add(){}}};
  clean(row);
  assert.equal(row.textContent,scope?'nullnull':'');
 }
});
test('one saved notice replaces the live failure without masking work',()=>{
 const script=readFileSync(new URL('../reality-chat-request-status-v1.js',import.meta.url),'utf8');
 const fragment=script.slice(script.indexOf('  const savedNotice='),script.indexOf('  duration.hidden=!actualWork;'));
 for(const actualWork of [false,true]){
  const block={hidden:false};
  runInNewContext('(function(){'+fragment+'})()',{actualWork,block,validUuid:()=>true,state:{requestId:'one'},
    transcript:{querySelector:s=>s==='[data-saved-reply-for="one"]'}});
  assert.equal(block.hidden,!actualWork);
 }
 assert.doesNotMatch(html,/Check reply permission|no verified Reality reply|Reply unavailable · message saved/);
});

test('a fresh Send carries the same message through scope check and answer without a second click',async()=>{
 const {ctx,calls}=setup();
 const scopeFetch=ctx.fetch;
 const items={privatePrompt:{value:'What deserves attention?',dispatchEvent(){}},privateGoalCommand:{value:''},
   privateReady:{style:{display:'block'}},ordinarySendTerms:{hidden:false,getClientRects:()=>[{}]},
   privateSend:{},privateTranscript:{contains:()=>true}};
 const messages=[];
 Object.assign(ctx,{el:k=>items[k],crypto:{randomUUID:()=>session.request_id},Event,CustomEvent,window:{dispatchEvent(){}},
  conversationId:()=>session.conversation_id,status(){},loadConversations:async()=>{},loadSaved:async()=>{},refreshRealitySelfImprovement(){},
  bubble:(role,text)=>{messages.push(text);return {dataset:{},querySelector:()=>({})}},
  fetch:async(path,options)=>{
   if(path.includes('ordinary_chat_consent'))return scopeFetch(path,options);
   calls.push(path);
   if(path.endsWith('-intake'))return Response.json({...session,ok:true,source_ref:'supabase:reality_chat_messages:'+'a'.repeat(36)});
   return Response.json({ok:true,answer:'Test answer',read_only_conversation:true,continuity:{current_answer_persisted:true},reliability:{chat_lane:'PROPORTIONAL_READ_ONLY'}});
  },readRealityChatResponse:r=>r.json()});
 const send=html.slice(html.indexOf('let privateChatSending=false;'),html.indexOf('// The Send action is the only client-side'));
 runInNewContext('ordinarySend=true;'+send.replace("await import('/reality-owner-chat-shift-command-v1.js')","{interpretChatShiftProposal:()=>null}"),ctx);
 await items.privateSend.onclick({isTrusted:true});
 assert.deepEqual(messages,['What deserves attention?','Test answer']);
 assert.equal(calls.length,4);
 assert.equal(calls[2].request_id,session.request_id);
 assert.equal(calls[3],'/api/reality/personal-chat');
});
