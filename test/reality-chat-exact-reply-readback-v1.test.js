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
 const start=api.indexOf("const savedWorkAdvisory=req.method==='POST'&&req.body?.saved_work_advisory===true;");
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
import {chatVerifiedExperienceAvailable} from '../src/reality-chat-verified-experience-approval-v1.js';
import {createContinuitySpine,appendContinuityNode} from '../src/reality-continuity-spine-v2.0.js';
import {reviewSavedWorkInquiry} from '../src/reality-model-gateway-v0.1.js';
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
 assert.equal(Object.hasOwn(empty,'future'),false);
 assert.notEqual(empty.present,unknown.present);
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
 let value=project(null),requested,advisory=null;
 const json=async(url,options)=>{
  requested={url:new URL(url,'https://example.invalid'),method:options.method,body:options.body};
  return {conversation_id:'conversation',request_id:id,universe_readback:value,universe_advisory:advisory};
 };
 const attach=runInNewContext(script+'\nattachUniverseReadback',{document:{createElement:element},
  textNode:(tag,textContent)=>Object.assign(element(),{tag,textContent}),json,API:'/api/reality/personal-chat',URLSearchParams,AbortSignal});
 attach(root,'conversation',id);
 const [button,ask,share,report]=root.children;
 assert.equal(share.hidden,true);
 assert.equal(requested,undefined);
 await button.click();
 assert.equal(requested.method,undefined);
 assert.equal(requested.url.searchParams.get('universe_readback'),'1');
 assert.equal(requested.url.searchParams.get('request_id'),id);
 assert.equal(requested.url.searchParams.has('message'),false);
 assert.equal(report.children[1].textContent,'Present: '+value.present);
 assert.equal(report.children.length,2);
 assert.equal(share.hidden,true);
 value=project(registry('RETURNED_OWNER_BOUND_REGISTRATIONS'));
 await button.click();
 assert.match(report.children[1].textContent,/no registrations/);
 advisory={status:'UNIVERSE_INQUIRY_SUGGESTED',reason:'Seen in current evidence.',
  next_step:'Read the supplied record.',independently_verified:false,execution_authorized:false,installation_authorized:false};
 await ask.click();
 assert.equal(requested.method,'POST');
 assert.deepEqual(JSON.parse(requested.body),{conversation_id:'conversation',request_id:id,saved_work_advisory:true});
 assert.match(report.children[2].textContent,/Read the supplied record/);
 advisory={...advisory,execution_authorized:true};
 await ask.click();
 assert.match(report.children[2].textContent,/did not provide/);
});

test('existing Universe reasoning receives materially different observed facts for the same request',async()=>{
 const objective={...source,text:'Determine what remains unknown about the already saved objective.'};
 const existing={request_id:id,source_ref:ref,status:'CLAIMED',worker_invocation_claimed:false};
 const records=registry('RETURNED_OWNER_BOUND_REGISTRATIONS');
 const before=project(records,handoff([existing]));
 const after=project(records,handoff([{...existing,worker_invocation_claimed:true}]));
 const seen=[];
 const review=async ({evidence})=>{
  seen.push(evidence);
  // This stub deliberately differs by condition: it verifies plumbing and
  // exact evidence binding, not that an actual LLM reasons well.
  return {mode:'suggest',reason:'The current record changes what is worth checking.',
   next_step:evidence.find(e=>e.id==='handoff').detail.worker_claim_observed?
    'Independently verify the possible result before any repeat.':'Qualify the available capability.',
   evidence_ids:['handoff']};
 };
 const invoke=(readback,provider=review)=>Universe.reasonAboutSavedWork({source:objective,requestId:id,readback,review:provider});
 const a=await invoke(before),b=await invoke(after);
 assert.equal(a.status,'UNIVERSE_INQUIRY_SUGGESTED');
 assert.equal(b.status,'UNIVERSE_INQUIRY_SUGGESTED');
 assert.notEqual(a.basis_id,b.basis_id);
 assert.notEqual(a.next_step,b.next_step);
 assert.equal(b.independently_verified,false);
 assert.equal(b.execution_authorized,false);
 assert.equal(b.installation_authorized,false);
 assert.equal(JSON.stringify(seen).includes(ref),false);
 assert.equal(await invoke(after,async()=>({...b,mode:'suggest',evidence_ids:['unknown']})),null);
 assert.equal(await invoke(after,async()=>({mode:'suggest',reason:'A reason',next_step:'Check.',evidence_ids:['objective']})),null);
 assert.equal(await invoke(after,async()=>({mode:'suggest',reason:'A reason',next_step:'Check.',evidence_ids:['handoff'],execution_authorized:true})),null);
 assert.equal(await invoke(after,async()=>{throw Error('provider unavailable')}),null);
 assert.equal((await invoke(after,async()=>({mode:'defer',reason:'Further checks would not help.',next_step:'',evidence_ids:['registry']}))).status,'UNIVERSE_REVIEW_DEFERRED');
});

test('saved-work review uses one bounded tool-free provider request and binds evidence',async()=>{
 const objective={...source,text:'Review what remains unknown.'};
 const response={reason:'Only partial evidence is available.',evidence_ids:['evidence_1'],
  materiality:{significance:'NO_SUPPORTED_OPERATIONAL_IMPLICATION',findings:[]},
  check_basis:{mode:'suggest',value:'MATERIAL_DECISION_CHANGE',next_step:'Read the exact provider record.',
   if_confirmed:'Treat the exact record as support.',if_not_confirmed:'Keep the conclusion unresolved.',
   evidence_ids:['evidence_1']}};
 let calls=0;
 const advice=await Universe.reasonAboutSavedWork({source:objective,requestId:id,readback:project(null),
  review:context=>reviewSavedWorkInquiry({...context,apiKey:'mock-key',model:'gpt-4.1-mini',
   fetchImpl:async(url,{body,signal})=>{
    calls++;
    const sent=JSON.parse(body);
    assert.equal(url,'https://api.openai.com/v1/responses');
    assert.equal(sent.store,false);
    assert.equal(sent.max_output_tokens,1100);
    assert.equal(sent.text.format.name,'reality_standalone_universe_inquiry');
    assert.equal(sent.tools,undefined);
    assert.ok(signal instanceof AbortSignal);
    assert.equal(body.includes(ref),false);
    const data=JSON.parse(sent.input[1].content);
    assert.deepEqual(data.evidence.map(record=>record.id),['evidence_1','evidence_2']);
    assert.equal(data.saved_work_context.objective,objective.text);
    return {ok:true,json:async()=>({status:'completed',output:[{type:'message',content:[
     {type:'output_text',text:JSON.stringify(response)}
    ]}]})};
   }})});
 assert.equal(calls,1);
 assert.equal(advice.next_step,response.check_basis.next_step);
 assert.deepEqual(advice.evidence_ids,['handoff']);
 assert.equal(advice.execution_authorized,false);
});

test('saved-work cognition receives prior evidence but rejects foreign, edited or future records',async()=>{
 const spine=createContinuitySpine({subjectId:'owner-sample',worldlineId:'owner-sample-world'});
 const original=appendContinuityNode({spine,stage:'RAW_SIGNAL',entityId:'conversation-original',
  assertionTime:'2026-12-01T09:10:00.000Z',effectiveTime:'2026-12-01T09:00:00.000Z',
  epistemicStatus:'UNVERIFIED',
  payload:{event_type:'AUTHENTICATED_CONVERSATIONAL_SIGNAL_LINEAGE',user_source_ref:ref,
   semantic_accuracy_verified:false,execution_authorized:false,
   knowledge_candidates:[{source_ref:ref,exact_source_text:'The current count may exclude the annex.',
    epistemic_status:'USER_STATEMENT_INTERPRETATION_CANDIDATE',external_truth_verified:false,execution_authorized:false}]}});
 const scope={rootId:spine.continuity_root_id,worldlineId:spine.worldline_id,knownAt:'2026-12-01T10:00:00.000Z'};
 const memory=Universe.projectSavedWorkMemory({...scope,continuityHistory:[original]});
 assert.equal(memory.status,'BOUNDED_SCOPED_MEMORY_READ');
 assert.equal(memory.entries[0].detail.epistemic_standing,'RECORDED_CONVERSATION_OR_LINEAGE_NOT_EXTERNAL_TRUTH');
 assert.equal(memory.entries[0].detail.prior_owner_statements[0],'The current count may exclude the annex.');
 assert.equal(memory.entries[0].detail.known_at,'2026-12-01T09:10:00.000Z');
 assert.equal(memory.entries[0].detail.effective_time,'2026-12-01T09:00:00.000Z');
 const later=Universe.projectSavedWorkMemory({...scope,knownAt:'2026-12-01T09:05:00.000Z',continuityHistory:[original]});
 assert.equal(later.entries.length,0);
 const edited=Universe.projectSavedWorkMemory({...scope,continuityHistory:[{...original,payload:{claimed:true}}]});
 assert.equal(edited.status,'SCOPED_MEMORY_UNAVAILABLE_NOT_ABSENCE');
 const foreign=Universe.projectSavedWorkMemory({...scope,worldlineId:id,continuityHistory:[original]});
 assert.equal(foreign.entries.length,0);
 let seen;
 const result=await Universe.reasonAboutSavedWork({source:{...source,text:'Review the count.'},requestId:id,
  readback:project(null),memory,review:async ({evidence})=>{
   seen=evidence;
   return {mode:'suggest',reason:'Validate current relevance of the earlier observation.',
    next_step:'Check current scope of the count.',evidence_ids:['past_1','handoff']};
  }});
 assert.equal(seen.find(x=>x.id==='past_1').detail.prior_owner_statements[0],'The current count may exclude the annex.');
 assert.equal(JSON.stringify(seen).includes(original.event_id),false);
 assert.equal(result.independently_verified,false);
 assert.equal(result.execution_authorized,false);
});

test('the exact saved-turn endpoint reads evidence without replaying Chat or starting work',async()=>{
 const api=readFileSync(new URL('../api/reality/personal-chat.js',import.meta.url),'utf8');
 const helperStart=api.indexOf('async function readSavedWorkUniverse(');
 const helperEnd=api.indexOf('export const maxDuration',helperStart);
 const start=api.indexOf('  const savedWorkAdvisory=');
 const end=api.indexOf('  const history=await readPrivateChat',start);
 assert.ok(helperStart>=0&&helperEnd>helperStart&&start>=0&&end>start);
 const run=runInNewContext(api.slice(helperStart,helperEnd)+'\n(async ({req,res,session,conversationId})=>{'+api.slice(start,end)+'})',{
  process:{env:{VERCEL_ENV:'preview',OPENAI_API_KEY:'mock'}},
  chatVerifiedExperienceAvailable:()=>chatVerifiedExperienceAvailable({VERCEL_ENV:'preview'}),
  reviewSavedWorkInquiry:async()=>({mode:'suggest',reason:'One reason.',next_step:'Read the registry again.',evidence_ids:['registry']}),
  validUuid:value=>value===id,
  readPrivateChatRequest:async(s,args)=>{
   assert.equal(args.conversationId,'owner-conversation');
   assert.equal(args.requestId,id);
   return {messages:s.hasSource?[{...source,text:'The already saved objective'}]:[]};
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
 assert.equal(result.body.verified_experience_approval_available,false);
 const post={method:'POST',headers:{origin:'https://example.invalid','content-type':'application/json'},
  body:{saved_work_advisory:true,conversation_id:'owner-conversation',request_id:id}};
 const advised=await run({...args,req:post,session:{hasSource:true}});
 assert.equal(advised.body.universe_advisory.status,'UNIVERSE_INQUIRY_SUGGESTED');
 await assert.rejects(run({...args,req:{...post,body:{...post.body,message:'replace source'}},session:{hasSource:true}}),{status:403});
 await assert.rejects(run({...args,req:{...post,headers:{}},session:{hasSource:true}}),{status:403});
});
}

test('Reality Chat distinguishes opening evidence choices from explicitly allowing one read',async()=>{
 const html=readFileSync(new URL('../reality-chat-simple.html',import.meta.url),'utf8');
 const script=html.slice(html.indexOf('function attachUniverseReadback('),html.indexOf('async function refreshHistory('));
 const element=()=>({children:[],append(...x){this.children.push(...x)},value:'',
  replaceChildren(...x){this.children=x},setAttribute(){},addEventListener(type,f){this[type]=f}});
 const root=element(),attempts=[];
 const target='33333333-3333-4333-8333-333333333333';
 const approval='44444444-4444-4444-8444-444444444444';
 const digest='sha256:'+'a'.repeat(64);
 const basic={conversation_id:'conversation',request_id:id};
 const json=async(url,{method,body})=>{
  const query=new URL(url,'https://example.invalid');
  attempts.push({method,params:query.searchParams,body:body?JSON.parse(body):null});
  if(method==='POST')return {...basic,status:'EXACT_SAVED_WORK_FRESH_APPROVED',approval_id:approval,
   entry_id:id,entry_kind:'SAVED_CHAT_INQUIRY',target_event_id:target,execution_authorized:false};
  if(query.searchParams.has('universe_fresh_evidence_choices'))return {...basic,
   status:'EXACT_SAVED_WORK_FRESH_CHOICES',source_head_sha256:digest,provider_read_authorized:false,
   execution_authorized:false,entries:[{entry_kind:'SAVED_CHAT_INQUIRY',entry_id:id,state:'AVAILABLE'}],
   targets:[{target_event_id:target,target_receipt_sha256:digest,
    observation_preview:'Fixture only',observed_at:'2026-12-17T12:00:00Z'}]};
  return {...basic,universe_readback:{status:'UNIVERSE_SAVED_REQUEST_EVIDENCE_READ_ONLY',execution_authorized:false,installation_authorized:false,past:'Known',present:'Current'},fresh_evidence_approval_available:true};
 };
 const attach=runInNewContext(script+'\nattachUniverseReadback',{document:{createElement:element},
  textNode:(tag,textContent)=>Object.assign(element(),{tag,textContent}),json,API:'/api/reality/personal-chat',
  uuid:v=>/^[a-f0-9-]{36}$/.test(v),crypto:{randomUUID:()=>approval},URLSearchParams,AbortSignal});
 attach(root,'conversation',id);
 const [read,,,,,manage,panel]=root.children;
 await read.click();assert.equal(manage.hidden,false);
 await manage.click();assert.equal(attempts.length,2);
 assert.equal(attempts[1].params.get('universe_fresh_evidence_choices'),'1');
 const [,select,allow]=panel.children[1].children;
 assert.equal(allow.disabled,true);
 await allow.click();assert.equal(attempts.length,2);
 select.value='0';select.change();
 await allow.click();
 assert.deepEqual(attempts[2].body,{...basic,universe_fresh_evidence_approval:{
  action:'approve',approval_id:approval,entry_kind:'SAVED_CHAT_INQUIRY',entry_id:id,
  source_head_sha256:digest,target_event_id:target,target_receipt_sha256:digest}});
 assert.equal(attempts.filter(x=>x.method==='POST').length,1);
});
