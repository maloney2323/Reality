import assert from 'node:assert/strict';
import test from 'node:test';
import { buildModelInput, invokeRealityModel } from '../src/reality-model-gateway-v0.1.js';
import {buildGovernedChatSignal} from "../src/reality-governed-fragmented-signal-cleaner-v0.1.js";

const signal = {
  cleaner_version: '0.1.0',
  packet: { packet_id: 'rsp:test', raw_content_digest: 'sha256:raw' },
  fragments: [{ fragment_id: 'sig:test', cleaned_text: 'What is Reality?' }],
  transformation_receipt: { receipt_id: 'tr:test', meaning_change_claimed: false },
  lineage: { packet_id: 'rsp:test', transformation_receipt_id: 'tr:test', continuity_required: true },
};

test('model input preserves signal lineage and does not grant authority', () => {
  const input = buildModelInput({ governedSignal: signal });
  assert.equal(input.governed_signal.packet_id, 'rsp:test');
  assert.equal(input.governed_signal.transformation_receipt.receipt_id, 'tr:test');
  assert.equal(input.authority.granted, false);
  assert.equal(input.authority.execution_authorized, false);
  assert.equal(input.materiality.mode, 'PENDING_SEMANTIC_REVIEW');
});

test('trusted Universe architecture supplies connected signal boundaries and optional mission without authority', () => {
  const input = buildModelInput({ governedSignal: signal, systemContext: {
    reality_capability_operating_context: { architecture: { foundation: 'CALLER_OVERRIDE' } }
  } });
  const architecture = input.system_context.reality_capability_operating_context.architecture;
  assert.equal(architecture.foundation, 'REALITY_UNIVERSE');
  assert.equal(architecture.epistemic_basis, 'INTENDED_ARCHITECTURE_NOT_RUNTIME_ACCEPTANCE');
  assert.match(architecture.signal_cycle.ingress, /Signal Cleaner 1.*immutable origin packet/);
  assert.match(architecture.signal_cycle.egress, /Signal Cleaner 2.*same original lineage and typed constraints/);
  assert.match(architecture.signal_cycle.relationship, /Preserve the original packet across handoffs and recovery/);
  assert.match(architecture.signal_cycle.operational_acceptance, /requires independent operational evidence/);
  assert.match(architecture.customer_mission, /Optional owner-confirmed/);
  assert.match(architecture.customer_mission, /without.*granting execution authority/);
  assert.equal(input.authority.granted, false);
  assert.equal(input.authority.execution_authorized, false);
});

test('untyped consequential language stays unresolved without blocking intelligence', () => {
  const input = buildModelInput({
    governedSignal: {
      ...signal,
      fragments: [{ fragment_id: 'sig:test', cleaned_text: 'Send the email to the customer.' }],
    },
  });
  assert.equal(input.materiality.mode, 'PENDING_SEMANTIC_REVIEW');
  assert.equal(input.materiality.governance, 'READ_ONLY_NO_EXECUTION');
  assert.equal(input.authority.granted, false);
});

test('missing API key fails closed', async () => {
  await assert.rejects(
    () => invokeRealityModel({ governedSignal: signal, apiKey: '' }),
    /OPENAI_API_KEY_REQUIRED/,
  );
});

test('provider request preserves the governed signal and uses Responses API', async () => {
  let captured = null;
  const fakeFetch = async (url, options) => {
    captured = { url, options };
    return {
      ok: true,
      async json() {
        return {
          id: 'resp_test',
          status: 'completed',
          output_text: 'Test answer',
        };
      },
    };
  };

  const result = await invokeRealityModel({
    governedSignal: signal,
    apiKey: 'test-key',
    model: 'test-model',
    fetchImpl: fakeFetch,
  });

  assert.equal(captured.url, 'https://api.openai.com/v1/responses');
  const payload = JSON.parse(captured.options.body);
  assert.equal(payload.model, 'test-model');
  assert.equal(payload.input[1].role, 'user');
  assert.match(payload.input[1].content[0].text, /rsp:test/);
  assert.equal(result.answer, 'Test answer');
  assert.equal(result.transformation_receipt_id, 'tr:test');
  assert.equal(result.authority_granted, false);
  assert.equal(result.execution_authorized, false);
});


test('HTTP 200 incomplete model output is not saved as final; continue same response and finish',async()=>{
 const savedPrefix='Reality already has the governance and receipt system. If you want, I can produce the';
 const second=' customer-ready visual report from the existing ROI evidence.';
 let calls=0;
 const events=[];
 const fetchImpl=async(url,opts)=>{
  calls++;assert.equal(url,'https://api.openai.com/v1/responses');
  const request=JSON.parse(opts.body);events.push(request);
  if(calls===1)return {ok:true,json:async()=>({
   id:'resp_first_frozen_123',status:'incomplete',
   incomplete_details:{reason:'max_output_tokens'},
   output_text:savedPrefix
  })};
  return {ok:true,json:async()=>({
   id:'resp_second_frozen_123',status:'completed',output_text:second
  })};
 };
 const result=await invokeRealityModel({governedSignal:signal,
  apiKey:'test-key',model:'test-model',fetchImpl,maxOutputTokens:1700});
 assert.equal(calls,2);
 assert.equal(events[0].max_output_tokens,1700);
 assert.equal(events[1].previous_response_id,'resp_first_frozen_123');
 assert.equal(events[1].max_output_tokens,1400);
 assert.equal(events[1].input[0].role,'user');
 assert.equal(result.provider_status,'completed');
 assert.equal(result.response_id,'resp_second_frozen_123');
 assert.equal(result.continued_from_output_limit,true);
 assert.equal(result.answer,savedPrefix+second);
 assert.equal(result.authority_granted,false);
 assert.equal(result.execution_authorized,false);
});

test('HTTP 200 incomplete result cannot silently publish an unfinished answer',async()=>{
 for(const body of [
  {id:'resp_short_12345',status:'incomplete',
   incomplete_details:{reason:'content_filter'},output_text:'Partial answer'},
  {id:'resp_short_12345',status:'incomplete',
   incomplete_details:{reason:'max_output_tokens'},output_text:''},
  {id:'resp_short_12345',status:'failed',output_text:'Partial answer'}
 ]){
  let calls=0;
  await assert.rejects(()=>invokeRealityModel({governedSignal:signal,
   apiKey:'test-key',model:'test-model',
   fetchImpl:async()=>{calls++;return {ok:true,json:async()=>body}}
  }),/MODEL_RESPONSE_INCOMPLETE_UNRECOVERABLE|MODEL_RESPONSE_NOT_COMPLETED/);
  assert.equal(calls,1);
 }
});

test('a second truncated continuation is never claimed as a saved completed answer',async()=>{
 let calls=0;
 await assert.rejects(()=>invokeRealityModel({governedSignal:signal,
  apiKey:'test-key',model:'test-model',
  fetchImpl:async()=>{
   calls++;
   return {ok:true,json:async()=>(calls===1?{
    id:'resp_original_12345',status:'incomplete',
    incomplete_details:{reason:'max_output_tokens'},
    output_text:'If you want, I can produce the'
   }:{
    id:'resp_continued_12345',status:'incomplete',
    incomplete_details:{reason:'max_output_tokens'},
    output_text:'but not enough output remains'
   })}
  }
 }),/MODEL_RESPONSE_CONTINUATION_NOT_COMPLETED/);
 assert.equal(calls,2,'one bounded continuation, never an unbounded retry');
});

test('ordinary completed model reply remains single-call and unchanged',async()=>{
 let calls=0;
 const result=await invokeRealityModel({governedSignal:signal,
  apiKey:'test-key',model:'test-model',
  fetchImpl:async()=>{
   calls++;
   return {ok:true,json:async()=>({
    id:'resp_complete_12345',status:'completed',
    output_text:'Reality already has authorization and verification.'
   })}
  }
 });
 assert.equal(calls,1);
 assert.equal(result.provider_status,'completed');
 assert.equal(result.continued_from_output_limit,false);
 assert.equal(result.answer,'Reality already has authorization and verification.');
});


test('the final model input is the EXACT current saved owner draft request, not previous capability summary',async()=>{
 const latest='Draft the exact owner approval workflow and recommend backlog jobs. Explain monitoring, recovery and drift ROI.';
 const recent={...signal,fragments:[{
  fragment_id:'sig:latest',cleaned_text:latest
 }]};
 const prior='Reality has authorization capabilities and you can request a draft later.';
 let providerInput=null;
 await invokeRealityModel({
  governedSignal:recent,apiKey:'test-only',model:'test-model',
  systemContext:{conversation_continuity:{
   recent_exchanges:[{role:'assistant',text:prior}],
  }},
  fetchImpl:async(_url,options)=>{
   providerInput=JSON.parse(options.body).input;
   return {ok:true,json:async()=>({
    id:'resp_current_draft_123',status:'completed',
    output_text:'Owner approval draft: Review job scope, approve the exact installation, verify completion.'
   })};
  }
 });
 assert.equal(providerInput[1].role,'user');
 assert.match(providerInput[1].content[0].text,/conversation_continuity/);
 assert.equal(providerInput.at(-1).role,'user');
 const last=providerInput.at(-1).content[0].text;
 assert.equal(last,latest);
 assert(!last.includes(prior),'old model advice must not become latest instruction');
});

test('natural conversation preserves governed context and denies authority without adding calls',async()=>{
 let payload,calls=0;
 const result=await invokeRealityModel({governedSignal:signal,apiKey:'fixture',model:'fixture',
  fetchImpl:async(_url,options)=>{
   calls++;payload=JSON.parse(options.body);
   return {ok:true,json:async()=>({id:'resp_natural_123',status:'completed',output_text:'Hello! How can I help?'})};
  }});
 const context=JSON.parse(payload.input[1].content[0].text);
 assert.equal(context.authority.granted,false);
 assert.equal(context.authority.execution_authorized,false);
 assert.equal(context.materiality.mode,'PENDING_SEMANTIC_REVIEW');
 assert.equal(context.governed_signal.packet_id,signal.packet.packet_id);
 assert.equal(calls,1);
 assert.equal(result.answer,'Hello! How can I help?');
 assert.equal(result.authority_granted,false);
 assert.equal(result.execution_authorized,false);
 assert.equal(payload.tools,undefined);
});


test('optional public research gives the model a choice without claiming a search occurred',async()=>{
 let payload;
 const result=await invokeRealityModel({governedSignal:signal,apiKey:'fixture',model:'fixture',publicResearchAvailable:true,
  fetchImpl:async(_url,options)=>{payload=JSON.parse(options.body);return {ok:true,json:async()=>({id:'resp_optional_123',status:'completed',output_text:'An ordinary answer.'})}}});
 assert.equal(payload.tool_choice,'auto');assert.deepEqual(payload.tools,[{type:'web_search',search_context_size:'low'}]);
 assert.equal(result.answer,'An ordinary answer.');assert.equal(result.execution_authorized,false);
});


test('shared gateway expands only selected current Universe handles; no raw dump or effects',async()=>{
 const requests=[];
 const entry={source_ref:'reality:receipt:fixture',summary:'Previous independent receipt',epistemic_status:'VERIFIED',detail:'unique-full-payload'};
 const result=await invokeRealityModel({governedSignal:signal,apiKey:'fixture',model:'fixture',universeHandleAccess:true,
  systemContext:{universe_context_entries:[entry,{summary:'Future objective',detail:'unselected-full-payload'}]},
  fetchImpl:async(_url,options)=>{
   const payload=JSON.parse(options.body);requests.push(payload);
   if(requests.length===1)return {ok:true,json:async()=>({id:'resp_handles_1',status:'completed',output:[{type:'function_call',name:'resolve_universe_handles',call_id:'call_one',arguments:JSON.stringify({handles:['u1']})}]})};
   return {ok:true,json:async()=>({id:'resp_handles_2',status:'completed',output_text:'I inspected the existing receipt.'})};
  }});
 assert.equal(requests.length,2);assert.equal(requests[0].tool_choice,'auto');
 assert.equal(requests[0].store,false);assert.doesNotMatch(JSON.stringify(requests[0]),/unique-full-payload|unselected-full-payload/);
 assert.match(JSON.stringify(requests[1].input.at(-1)),/unique-full-payload/);
 assert.doesNotMatch(JSON.stringify(requests[1]),/unselected-full-payload/);
 assert.equal(requests[1].tool_choice,'auto');assert.equal(result.universe_handle_access.resolved,1);
 assert.equal(result.universe_read_session.read_operations,1);
 assert.equal(result.execution_authorized,false);
});
test('unknown and foreign Universe handles cannot be expanded',async()=>{
 let calls=0;
 await assert.rejects(()=>invokeRealityModel({governedSignal:signal,apiKey:'fixture',model:'fixture',universeHandleAccess:true,
  systemContext:{universe_context_entries:[{summary:'local'}]},
  fetchImpl:async()=>{calls++;return {ok:true,json:async()=>({status:'completed',output:[{type:'function_call',name:'resolve_universe_handles',call_id:'call_x',arguments:'{"handles":["foreign"]}'}]})}}}),/UNIVERSE_HANDLE_NOT_IN_CURRENT_SCOPE/);
 assert.equal(calls,1);
});
test('hosted web research cannot be combined with private handle expansion',async()=>{
 let payload;
 const result=await invokeRealityModel({governedSignal:signal,apiKey:'fixture',model:'fixture',universeHandleAccess:true,publicResearchAvailable:true,
 systemContext:{universe_context_entries:[{summary:'PRIVATE_UNIVERSE_FIXTURE'}]},fetchImpl:async(_url,options)=>{payload=JSON.parse(options.body);return {ok:true,json:async()=>({status:'completed',output_text:'Public answer.'})}}});
 assert.equal(payload.tools.length,1);assert.equal(payload.tools[0].type,'web_search');assert.equal(result.universe_handle_access,null);
 assert.doesNotMatch(JSON.stringify(payload),/PRIVATE_UNIVERSE_FIXTURE/);
});


test('return signal uses existing cleaner and preserves exact released text, not authority',async()=>{
 const result=await invokeRealityModel({governedSignal:signal,apiKey:'fixture',model:'fixture',
  fetchImpl:async()=>({ok:true,json:async()=>({id:'resp_signal_fixture',status:'completed',output_text:'A possible explanation, not a verified outcome.'})})});
 const {createHash}=await import('node:crypto');
 const hash=s=>'sha256:'+createHash('sha256').update(JSON.stringify(s)).digest('hex');
 assert.equal(result.signal_integrity.candidate.source,'MODEL_RESPONSE');
 assert.equal(result.signal_integrity.released.source,'MODEL_RELEASED_RESPONSE');
 assert.equal(result.signal_integrity.released.raw_content_digest,hash(result.answer));
 assert.equal(result.signal_integrity.candidate.parent_packet_id,signal.packet.packet_id);
 assert.equal(result.signal_integrity.released.semantic_accuracy_verified,false);
 assert.equal(result.signal_integrity.released.execution_authorized,false);
});


test('authenticated historical search reaches beyond the recent window without preloading private history or granting authority',async()=>{
 const entries=Array.from({length:30},(_,i)=>({entry_id:'e'+i,source_ref:'saved:'+i,
  effective_time:'2026-11-01T00:00:00Z',assertion_time:'2026-11-01T00:00:00Z',
  event_kind:'HISTORICAL_USER_STATEMENT',epistemic_kind:'UNVERIFIED',
  payload:{text:i===0?'ORCHID original project preference':'UNRELATED_PRIVATE_'+i}}));
 const requests=[];
 const result=await invokeRealityModel({governedSignal:signal,apiKey:'fixture',model:'fixture',universeHandleAccess:true,
  systemContext:{authenticated_chat_memory:entries},fetchImpl:async(_url,options)=>{
   requests.push(JSON.parse(options.body));
   return {ok:true,json:async()=>requests.length===1?{status:'completed',output:[{type:'function_call',name:'search_universe_history',
    call_id:'history_one',arguments:'{"terms":["orchid"]}'}]}:{status:'completed',output_text:'The earlier statement was about ORCHID.'}};
  }});
 assert.equal(requests.length,2);
 assert.doesNotMatch(JSON.stringify(requests[0]),/ORCHID|UNRELATED_PRIVATE/);
 assert.match(JSON.stringify(requests[1].input.at(-1)),/ORCHID original project preference/);
 assert.doesNotMatch(JSON.stringify(requests[1]),/UNRELATED_PRIVATE/);
 assert.equal(result.universe_history_access.search_used,true);
 assert.equal(result.execution_authorized,false);
});


test('model history search reaches authenticated storage outside the prefetched window without owner or service credentials in model input',async()=>{
 const {searchPrivateChatHistory}=await import('../src/reality-private-chat-store-v0.1.js');
 const {projectAuthenticatedChatMemory}=await import('../src/reality-chat-universe-cognitive-projection-v1.js');
 const owner='11111111-1111-4111-8111-111111111111',conversationId='22222222-2222-4222-8222-222222222222',
 requestId='33333333-3333-4333-8333-333333333333';
 const row={id:'44444444-4444-4444-8444-444444444444',user_id:owner,conversation_id:conversationId,
 request_id:'55555555-5555-4555-8555-555555555555',role:'user',content:'Old preference: ORCHID.',
 created_at:'2026-10-01T00:00:00Z'};
 const session={user_id:owner,access_token:'PRIVATE_RLS_TOKEN',config:{url:'https://fixture.supabase.co',key:'public-key'}};
 let storageCalls=0;const requests=[];
 const readAuthenticatedChatHistory=async({terms})=>{
  const found=await searchPrivateChatHistory(session,{conversationId,requestId,terms},{fetchImpl:async(url,options)=>{
   storageCalls++;const q=new URL(url).searchParams;
   assert.equal(q.get('user_id'),'eq.'+owner);assert.equal(q.get('conversation_id'),'eq.'+conversationId);
   assert.equal(q.get('request_id'),'neq.'+requestId);assert.equal(q.get('content'),'ilike.*orchid*');
   assert.equal(options.method,'GET');return {ok:true,json:async()=>[row]};
  }});
  return {status:found.status,more_matches:found.more_matches,entries:projectAuthenticatedChatMemory({
   messages:found.messages,requestId,rootId:owner,worldlineId:owner})};
 };
 const result=await invokeRealityModel({governedSignal:signal,apiKey:'fixture',model:'fixture',
  universeHandleAccess:true,readAuthenticatedChatHistory,fetchImpl:async(_url,options)=>{
  requests.push(JSON.parse(options.body));return {ok:true,json:async()=>requests.length===1?
   {status:'completed',output:[{type:'function_call',name:'search_universe_history',call_id:'history',arguments:'{"terms":["orchid"]}'}]}:
   {status:'completed',output_text:'Your earlier preference was ORCHID.'}};
 }});
 assert.equal(storageCalls,1);assert.equal(requests.length,2);
 assert.doesNotMatch(JSON.stringify(requests),/PRIVATE_RLS_TOKEN|fixture\.supabase\.co/);
 assert.match(requests[1].input.at(-1).output,/AUTHENTICATED_STORAGE_SEARCH/);
 assert.match(requests[1].input.at(-1).output,/Old preference: ORCHID/);
 assert.equal(result.execution_authorized,false);
 await assert.rejects(()=>searchPrivateChatHistory(session,{conversationId,requestId,terms:['*']}),
 /CHAT_HISTORY_SEARCH_SCOPE_INVALID/);
 await assert.rejects(()=>searchPrivateChatHistory(session,{conversationId,requestId,terms:['orchid']},
 {fetchImpl:async()=>({ok:true,json:async()=>[{...row,user_id:requestId}]})}),/CHAT_HISTORY_SEARCH_ROWS_INVALID/);
});


test('one governed reasoning session can inspect Present, search Past and revisit Future evidence',async()=>{
 const requests=[],historyQueries=[];
 const entries=[
  {source_ref:'fixture:present',summary:'Present condition',detail:'CURRENT_VERIFIED_CONTEXT'},
  {source_ref:'fixture:future',summary:'Future candidate',detail:'FUTURE_OPTION_NOT_AUTHORITY'},
  {source_ref:'fixture:unselected',summary:'Unrelated entry',detail:'UNRELATED_PRIVATE_RECORD'}
 ];
 const history=[{entry_id:'past1',source_ref:'saved:past1',effective_time:'2026-11-01T00:00:00Z',
  assertion_time:'2026-11-01T00:00:00Z',event_kind:'HISTORICAL_USER_STATEMENT',
  epistemic_kind:'UNVERIFIED',payload:{text:'Earlier objective: reduce duplicate work.'}}];
 const call=(name,id,args)=>({status:'completed',output:[{type:'function_call',name,call_id:id,arguments:JSON.stringify(args)}]});
 const result=await invokeRealityModel({governedSignal:signal,apiKey:'fixture',model:'fixture',universeHandleAccess:true,
  systemContext:{universe_context_entries:entries,authenticated_chat_memory:history},
  readAuthenticatedChatHistory:async({terms})=>{
   historyQueries.push(terms);return {status:'AUTHENTICATED_CURRENT_CONVERSATION_SEARCH',entries:history,more_matches:false};
  },
  fetchImpl:async(_url,options)=>{
   requests.push(JSON.parse(options.body));
   const bodies=[
    call('resolve_universe_handles','present',{handles:['u1']}),
    call('search_universe_history','past',{terms:['duplicate']}),
    call('resolve_universe_handles','future',{handles:['u2']}),
    {status:'completed',output_text:'The earlier objective and current condition support evaluating the proposed future option.'}
   ];
   return {ok:true,json:async()=>bodies[requests.length-1]};
  }});
 assert.equal(requests.length,4);
 assert.equal(result.universe_handle_access.resolved,2);
 assert.equal(result.universe_history_access.search_used,true);
 assert.equal(result.universe_read_session.read_operations,3);
 assert.deepEqual(historyQueries,[['duplicate']]);
 assert(requests.every(p=>p.store===false&&p.tool_choice==='auto'));
 const finalInput=JSON.stringify(requests.at(-1).input);
 assert.match(finalInput,/CURRENT_VERIFIED_CONTEXT/);
 assert.match(finalInput,/Earlier objective: reduce duplicate work/);
 assert.match(finalInput,/FUTURE_OPTION_NOT_AUTHORITY/);
 assert.doesNotMatch(finalInput,/UNRELATED_PRIVATE_RECORD/);
 assert.equal(result.execution_authorized,false);
});

test('iterative read authority stays bounded and rejects foreign handles on later turns',async()=>{
 const entry={summary:'Local evidence',detail:'fixture'};
 const base={governedSignal:signal,apiKey:'fixture',model:'fixture',universeHandleAccess:true,
  systemContext:{universe_context_entries:[entry]}};
 const call=(id,handle='u1')=>({status:'completed',output:[{type:'function_call',name:'resolve_universe_handles',call_id:id,arguments:JSON.stringify({handles:[handle]})}]});
 const requests=[];
 const result=await invokeRealityModel({...base,fetchImpl:async(_url,options)=>{
  requests.push(JSON.parse(options.body));
  return {ok:true,json:async()=>requests.length<=4?call('read'+requests.length):
   {status:'completed',output_text:'I reached the available evidence limit.'}};
 }});
 assert.equal(requests.length,5);
 assert.equal(requests.at(-1).tool_choice,'none');
 assert.equal(result.universe_read_session.budget_exhausted,true);
 assert.equal(result.universe_handle_access.resolved,1);
 assert.equal(result.execution_authorized,false);
 let n=0;
 await assert.rejects(()=>invokeRealityModel({...base,fetchImpl:async()=>{
  n++;return {ok:true,json:async()=>call('read'+n,n===1?'u1':'foreign')};
 }}),/UNIVERSE_HANDLE_NOT_IN_CURRENT_SCOPE/);
 assert.equal(n,2);
 n=0;
 await assert.rejects(()=>invokeRealityModel({...base,fetchImpl:async()=>{
  n++;return {ok:true,json:async()=>call('replayed-call')};
 }}),/UNIVERSE_TOOL_RESPONSE_UNVERIFIED/);
 assert.equal(n,2);
 n=0;
 await assert.rejects(()=>invokeRealityModel({...base,fetchImpl:async()=>{
  n++;return {ok:true,json:async()=>call('read'+n)};
 }}),/UNIVERSE_TOOL_FINAL_RESPONSE_UNVERIFIED/);
 assert.equal(n,5);
});

test('semantic history browsing returns bounded exact past statements without requiring matching words',async()=>{
 const entries=Array.from({length:27},(_,i)=>({entry_id:'e'+i,source_ref:'saved:'+i,
  effective_time:new Date(Date.UTC(2026,10,i+1)).toISOString(),
  assertion_time:new Date(Date.UTC(2026,10,i+1)).toISOString(),
  event_kind:'HISTORICAL_USER_STATEMENT',epistemic_kind:'UNVERIFIED',
  payload:{text:i===8?'Nothing leaves the warehouse until the second count.':'PRIVATE_HISTORY_'+i}}));
 const requests=[];
 const result=await invokeRealityModel({governedSignal:buildGovernedChatSignal({message:'When can dispatch release stock?'}),
  apiKey:'fixture',model:'fixture',universeHandleAccess:true,
  systemContext:{authenticated_chat_memory:entries},
  readAuthenticatedChatHistory:async()=>{throw Error('BROWSE_MUST_NOT_QUERY_STORAGE');},
  fetchImpl:async(_url,options)=>{
   requests.push(JSON.parse(options.body));
   return {ok:true,json:async()=>requests.length<=2?{status:'completed',output:[{
    type:'function_call',name:'search_universe_history',call_id:'history_page_'+requests.length,arguments:'{"terms":[]}'
   }]}:{status:'completed',output_text:'The historical statement requires a second count.'}};
  }});
 assert.doesNotMatch(JSON.stringify(requests[0]),/warehouse|PRIVATE_HISTORY/);
 const one=JSON.parse(requests[1].input.at(-1).output);
 const two=JSON.parse(requests[2].input.at(-1).output);
 assert.equal(one.coverage,'BOUNDED_OLDER_CONVERSATION_WINDOW');
 assert.equal(one.records.length,4);
 assert.equal(one.records[0].text,'Nothing leaves the warehouse until the second count.');
 assert.equal(two.records.length,4);
 assert.ok(two.records.every(x=>!one.records.some(y=>x.source_ref===y.source_ref)));
 assert.equal(one.execution_authorized,false);
 assert.ok(one.records.every(x=>x.epistemic_kind==='UNVERIFIED'&&x.execution_authorized===false));
 assert.equal(result.execution_authorized,false);
});

