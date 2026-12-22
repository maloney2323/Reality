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
const helper=html.slice(html.indexOf('function mountOrdinaryReplyReview('),html.indexOf('async function loadSaved()'));
async function setup(overrides={},confirmation={}){
 const button={},heading={},explanation={},calls=[];
 const c={conversation_id:'one',request_id:'two',execution_authorized:false,installation_authorized:false,
  external_actions_authorized:false,maximum_calls:8,maximum_usd:'1.00',fingerprint:'sha256:'+'a'.repeat(64),
  expires_at:new Date(Date.now()+60000).toISOString(),status:'ORDINARY_CHAT_APPROVAL_REQUIRED',...overrides};
 const mount=runInNewContext(helper+';mountOrdinaryReplyReview',{
  conversationId:()=> 'one',document:{createElement:()=>button},privateChatSending:false,AbortSignal,URLSearchParams,
  loadSaved:async()=>calls.push('reload'),fetch:async(path,options)=>{
   const body=options.body&&JSON.parse(options.body);
   calls.push(body||'lookup');
   return {ok:true,json:async()=>({ok:true,ordinary_chat_consent:{...c,...(body?{status:'ORDINARY_CHAT_APPROVED',...confirmation}:{})},
    conversation_id:'one',original_request_id:'two',read_only_conversation:true,answer:'Hi',continuity:{current_answer_persisted:true}})};
  }});
 button.remove=()=>{};
 await mount({append(){},isConnected:true},heading,explanation,'one',{request_id:'two',text:'Hello'});
 return {button,calls,explanation};
}
test('only a read on open, then a single click approves and requests exactly one reply',async()=>{
 const {button,calls,explanation}=await setup();
 assert.deepEqual(calls,['lookup']);
 assert.equal(button.textContent,'Approve & reply');
 await Promise.all([button.onclick(),button.onclick()]);
 assert.deepEqual(calls[1],{conversation_id:'one',request_id:'two',scope_fingerprint:'sha256:'+'a'.repeat(64)});
 assert.deepEqual(calls.slice(2),[{conversation_id:'one',request_id:'two',message:'Hello'},'reload']);
 assert.equal(explanation.textContent,'Hi');
});
test('expired, mismatched or broader consent cannot expose approval',async()=>{
 for(const bad of [{expires_at:'2000-01-01'},{request_id:'other'},{maximum_calls:9},{execution_authorized:true}]){
  const {button,calls}=await setup(bad);
  await button.onclick();
  assert.deepEqual(calls,['lookup','reload']);
 }
});
test('changed approval cannot start a reply',async()=>{
 const {button,calls}=await setup({},{fingerprint:'sha256:'+'b'.repeat(64)});
 await button.onclick();
 assert.equal(calls.length,2);
 assert.equal(button.textContent,'Refresh');
});
test('already claimed messages cannot replay',async()=>{
 const {button,calls}=await setup({status:'ORDINARY_CHAT_ALREADY_STARTED'});
 await button.onclick();
 assert.deepEqual(calls,['lookup','reload']);
});
test('existing approval does not auto-send or require another approval',async()=>{
 const {button,calls}=await setup({status:'ORDINARY_CHAT_APPROVED'});
 assert.deepEqual(calls,['lookup']);
 await button.onclick();
 assert.deepEqual(calls.slice(1),[{conversation_id:'one',request_id:'two',message:'Hello'},'reload']);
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
