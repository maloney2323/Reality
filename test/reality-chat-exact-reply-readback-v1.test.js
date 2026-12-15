import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {readPrivateChatRequest,readLatestPrivateChatUserTurn} from '../src/reality-private-chat-store-v0.1.js';
const user='85eeae0b-2988-43c4-b20c-590fb51da70d';
const conversationId='a8c800f6-6848-492c-b6aa-e8deca0db3fe';
const requestId='3a2978fc-3188-44ec-a75c-a51e201a8e5a';
const id='3d5f5555-44e5-4d43-a7ac-af0de70b2c2b';
const id2='6e81c595-b99a-4d77-96a9-c9cd7b2b1630';
const session={user_id:user,access_token:'test-session-token',
 config:{url:'https://test.supabase.co',key:'test-publishable-key'}};
const args={conversationId,requestId};
const row=(role,rowId)=>({
 id:rowId,user_id:user,conversation_id:conversationId,request_id:requestId,
 role,content:'Verified text',created_at:'2026-11-14T15:00:00Z'
});
test('exact signed request RLS readback fetches only one request, no broader history',async()=>{
 let calls=0;
 const out=await readPrivateChatRequest(session,args,{
  fetchImpl:async(url,opts)=>{
   calls++;
   assert.ok(url.includes('conversation_id=eq.'+conversationId));
   assert.ok(url.includes('request_id=eq.'+requestId));
   assert.ok(url.includes('user_id=eq.'+user));
   assert.ok(url.includes('limit=3'));
   assert.equal(opts.headers.authorization,'Bearer test-session-token');
   assert.equal(opts.headers.apikey,'test-publishable-key');
   return {ok:true,json:async()=>[row('user',id),row('assistant',id2)]};
  }
 });
 assert.equal(calls,1);
 assert.equal(out.status,'AUTHENTICATED_EXACT_REQUEST_RLS_READBACK');
 assert.deepEqual(out.messages.map(x=>x.role),['user','assistant']);
 assert.equal(out.messages[1].source_ref,'supabase:reality_chat_messages:'+id2);
 assert.equal(out.work_execution_authorized,false);
 assert.equal(out.installation_authorized,false);
});
test('cross-conversation, cross-owner, duplicate or malformed responses fail closed',async()=>{
 for(const records of [
  [{...row('user',id),user_id:'a8c800f6-6848-492c-b6aa-e8deca0db3fe'}],
  [{...row('user',id),conversation_id:user}],
  [row('user',id),row('user',id2)],
  [{...row('assistant',id),request_id:user}]
 ]){
  await assert.rejects(()=>readPrivateChatRequest(session,args,{
   fetchImpl:async()=>({ok:true,json:async()=>records})
  }),/CHAT_REQUEST_READBACK_ROWS_INVALID/);
 }
 await assert.rejects(()=>readPrivateChatRequest(session,{
  conversationId,requestId:'invalid'
 }),/CHAT_REQUEST_READBACK_IDENTITY_INVALID/);
});
test('progress polling bypasses full history and dashboard context and remains read-only',()=>{
 const api=readFileSync(new URL('../api/reality/personal-chat.js',import.meta.url),'utf8');
 const start=api.indexOf("if(req.method==='GET'&&String(req.query?.reply_readback||'')==='1')");
 const full=api.indexOf('const history=await readPrivateChat(session,conversationId);');
 assert.ok(start>=0&&full>start);
 const exact=api.slice(start,full);
 assert.match(exact,/readPrivateChatRequest\(session/);
 assert.doesNotMatch(exact,/collectOptionalChatEvidence/);
 assert.match(exact,/work_execution_authorized:false,installation_authorized:false/);
 const progress=readFileSync(new URL('../reality-chat-request-status-v1.js',import.meta.url),'utf8');
 assert.match(progress,/reply_readback=1&request_id=/);
 assert.match(progress,/signal:AbortSignal.timeout\(8000\)/);
});

test('saved Chat work status reads the exact authenticated request, without granting execution',()=>{
 const api=readFileSync(new URL('../api/reality/personal-chat.js',import.meta.url),'utf8');
 const start=api.indexOf("if(req.method==='GET'&&String(req.query?.work_readback||'')==='1')");
 const full=api.indexOf('const history=await readPrivateChat(session,conversationId);');
 assert.ok(start>0&&start<full,'work readback must run before full Chat history');
 const route=api.slice(start,full);
 assert.match(route,/readPrivateChatRequest\(session/);
 assert.match(route,/readOwnerChatWorkHandoff\(\{session,conversationId,dbFactory:\(\)=>resolvePrivateConversationDatabase\(session\)\}\)/);
 assert.match(route,/x\.request_id===targetRequestId&&x\.source_ref===source\.source_ref/);
 assert.match(route,/CHAT_WORK_INTAKE_IDENTITY_AMBIGUOUS/);
 assert.match(route,/NO_AUTHENTICATED_SAVED_USER_TURN/);
 assert.match(route,/WORK_HANDOFF_READBACK_UNAVAILABLE/);
 assert.match(route,/execution_authorized_by_chat:false/);
 assert.match(route,/installation_authorized:false,production_changed:false/);
 assert.doesNotMatch(route,/recordPrivateMessage|reality_claim_chat_work_for_shift_v1|fetch\('https:\/\/api.openai.com/);
});
test('in-flight Chat shows only verified work intake evidence tied to matching request ID',()=>{
 const progress=readFileSync(new URL('../reality-chat-request-status-v1.js',import.meta.url),'utf8');
 assert.match(progress,/work_readback=1&request_id=/);
 assert.match(progress,/data\.request_id!==state\.requestId/);
 assert.match(progress,/work\.request_id!==state\.requestId/);
 assert.match(progress,/work\.execution_authorized_by_chat!==false/);
 assert.match(progress,/work\.installation_authorized!==false/);
 assert.match(progress,/work\.production_changed!==false/);
 assert.match(progress,/state\.monitorWork/);
 assert.match(progress,/legitimateDevelopment/);
 assert.match(progress,/state\.answer&&!actualWork/);
 assert.doesNotMatch(progress,/Show verified response stages|steps\.append/);
 assert.doesNotMatch(progress,/reality\/governed-employee-shift-worker|personal-governed-employee-shift/);
});


test('latest owner user readback uses one RLS row, not the full conversation',async()=>{
 let calls=0;
 const result=await readLatestPrivateChatUserTurn(session,conversationId,{
  fetchImpl:async(url,options)=>{
   calls++;
   assert.match(url,/role=eq\.user/);
   assert.match(url,/limit=1/);
   assert.match(url,/conversation_id=eq\./);
   assert.match(url,/user_id=eq\./);
   assert.doesNotMatch(url,/limit=24[01]/);
   assert.equal(options.method,'GET');
   return {ok:true,json:async()=>[row('user',id)]};
  }
 });
 assert.equal(calls,1);
 assert.equal(result.request_id,requestId);
 assert.equal(result.source_ref,'supabase:reality_chat_messages:'+id);
});
test('latest user readback rejects another owner and a spoofed row role',async()=>{
 for(const invalid of [
  {...row('user',id),user_id:conversationId},
  {...row('user',id),role:'assistant'},
  {...row('user',id),conversation_id:requestId}
 ]){
  await assert.rejects(()=>readLatestPrivateChatUserTurn(session,conversationId,{
   fetchImpl:async()=>({ok:true,json:async()=>[invalid]})
  }),/CHAT_LATEST_USER_READBACK_INVALID/);
 }
});

import {runInNewContext} from 'node:vm';
import {Universe} from '../src/reality-universe-interface-v1.js';
{
const id='3a2978fc-3188-44ec-a75c-a51e201a8e5a';
const ref='supabase:reality_chat_messages:3d5f5555-44e5-4d43-a7ac-af0de70b2c2b';
const source={role:'user',request_id:id,source_ref:ref};
const handoff=items=>({source:'AUTHENTICATED_OWNER_SCOPED_SERVICE_READBACK',items});
const registry=(coverage,registrations=[])=>({
 status:'OWNER_BOUND_CAPABILITY_REGISTRY_READBACK',execution_authorized:false,coverage,registrations
});
const project=(r,h=handoff([]))=>Universe.projectSavedWorkEvidence({source,requestId:id,handoff:h,registry:r});

test('the same saved request changes understanding with owner-scoped evidence and never gains authority',()=>{
 const unknown=project(null),empty=project(registry('RETURNED_OWNER_BOUND_REGISTRATIONS'));
 const partial=project(registry('BOUNDED_MORE_REGISTRATIONS_EXIST',[{}]));
 const present=project(registry('RETURNED_OWNER_BOUND_REGISTRATIONS',[{}]),
  handoff([{request_id:id,source_ref:ref}]));
 assert.match(unknown.present,/availability is unknown/);
 assert.equal(unknown.returned_registration_count,null);
 assert.match(empty.present,/returned no registrations/);
 assert.equal(empty.returned_registration_count,0);
 assert.match(partial.present,/other registrations may exist/);
 assert.match(present.present,/applicability.*not been verified/);
 assert.match(present.present,/matching work handoff was found/);
 assert.notEqual(empty.future,unknown.future);
 assert.notEqual(present.future,empty.future);
 for(const v of [unknown,empty,partial,present]){
  assert.equal(v.evidence_refs[0],ref);
  assert.equal(v.execution_authorized,false);
  assert.equal(v.installation_authorized,false);
 }
});

test('a mismatched turn, ambiguous handoff or failed read is not verified work',()=>{
 assert.equal(Universe.projectSavedWorkEvidence({source,requestId:ref}),null);
 const wrong={request_id:id,source_ref:'other-saved-turn'};
 assert.match(project(null,handoff([wrong])).present,/No matching handoff/);
 const match={request_id:id,source_ref:ref};
 assert.match(project(null,handoff([match,match])).present,/could not be verified/);
 assert.match(project(null,null).present,/handoff could not be verified/);
});

test('the signed-in Chat control renders server evidence and refreshes without resending the turn',async()=>{
 const html=readFileSync(new URL('../reality-chat-simple.html',import.meta.url),'utf8');
 const script=html.slice(html.indexOf('function attachUniverseReadback('),html.indexOf('async function refreshHistory('));
 const element=()=>({children:[],append(...x){this.children.push(...x)},
  replaceChildren(...x){this.children=x},setAttribute(){},addEventListener(_,callback){this.click=callback}});
 const root=element();
 let value=project(null),requested;
 const json=async(url,options)=>{
  assert.equal(options.method,undefined);
  requested=new URL(url,'https://example.invalid');
  return {conversation_id:'conversation',request_id:id,universe_readback:value};
 };
 const attach=runInNewContext(script+'\nattachUniverseReadback',{document:{createElement:element},
  textNode:(tag,textContent)=>Object.assign(element(),{tag,textContent}),json,API:'/api/reality/personal-chat',URLSearchParams,AbortSignal});
 attach(root,'conversation',id);
 const [button,report]=root.children;
 await button.click();
 assert.equal(requested.searchParams.get('universe_readback'),'1');
 assert.equal(requested.searchParams.get('request_id'),id);
 assert.equal(requested.searchParams.has('message'),false);
 assert.equal(report.children[1].textContent,'Present: '+value.present);
 value=project(registry('RETURNED_OWNER_BOUND_REGISTRATIONS'));
 await button.click();
 assert.equal(report.children[2].textContent,'Possible next step: '+value.future);
 assert.match(report.children[1].textContent,/no registrations/);
 value={...value,execution_authorized:true};
 await button.click();
 assert.match(report.textContent,/could not be read/);
});

test('the exact saved-turn endpoint reads evidence without replaying Chat or starting work',async()=>{
 const api=readFileSync(new URL('../api/reality/personal-chat.js',import.meta.url),'utf8');
 const helperStart=api.indexOf('async function readSavedWorkUniverse(');
 const helperEnd=api.indexOf('export const maxDuration',helperStart);
 const start=api.indexOf("  if(req.method==='GET'&&String(req.query?.work_readback");
 const end=api.indexOf('  const history=await readPrivateChat',start);
 assert.ok(helperStart>=0&&helperEnd>helperStart&&start>=0&&end>start);
 const run=runInNewContext(api.slice(helperStart,helperEnd)+'\n(async ({req,res,session,conversationId})=>{'+api.slice(start,end)+'})',{
  validUuid:value=>value===id,
  readPrivateChatRequest:async(s,args)=>{
   assert.equal(args.conversationId,'owner-conversation');
   assert.equal(args.requestId,id);
   return {messages:s.hasSource?[source]:[]};
  },
  fail:(code,status)=>{throw Object.assign(Error(code),{status})},
  resolvePrivateConversationDatabase:()=>({}),
  readOwnerChatWorkHandoff:async()=>handoff([]),
  readOwnerRegisteredCapabilities:async()=>{throw Error('READ_UNAVAILABLE')},
  collectOptionalChatEvidence:async inputs=>({values:Object.fromEntries(await Promise.all(inputs.map(async input=>{
   try{const value=await input.read();return [input.id,input.validate(value)?value:null]}
   catch{return [input.id,null]}
  })))}),
  Universe
 });
 const args={req:{method:'GET',query:{work_readback:'1',universe_readback:'1',request_id:id}},
  res:{status:code=>({json:body=>({code,body})})},conversationId:'owner-conversation'};
 const missing=await run({...args,session:{hasSource:false}});
 assert.equal(missing.body.status,'NO_AUTHENTICATED_SAVED_USER_TURN');
 assert.equal(missing.body.universe_readback,undefined);
 const result=await run({...args,session:{hasSource:true}});
 assert.equal(result.code,200);
 assert.equal(result.body.request_id,id);
 assert.match(result.body.universe_readback.present,/availability is unknown/);
 assert.equal(result.body.execution_authorized_by_chat,false);
 assert.equal(result.body.production_changed,false);
});
}
