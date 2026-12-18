import test from 'node:test';
import assert from 'node:assert/strict';
import {runInNewContext} from 'node:vm';
import {readFileSync} from 'node:fs';
import {inspectSavedChatWork,processSignedSavedChatWork,advanceSignedChatDevelopment,readSignedChatDevelopmentStatus}
 from '../src/reality-saved-chat-work-adapter-v1.js';
import {shiftRpc} from '../src/reality-governed-shift-boundary-v1.js';

const owner='85eeae0b-2988-43c4-b20c-590fb51da70d';
const conversationId='a8c800f6-6848-492c-b6aa-e8deca0db3fe';
const requestId='3a2978fc-3188-44ec-a75c-a51e201a8e5a';
const messageId='71e01bbd-5a5a-4b8c-869f-247478e82ac1';
const source_ref='supabase:reality_chat_messages:'+messageId;
const workId='work:'+'a'.repeat(32);
const session={user_id:owner};
const messages=[{role:'user',request_id:requestId,source_ref,
 text:'Reality, build the exact signed Chat-to-work handoff in an isolated candidate.'}];
const args={session,conversationId,requestId,messages};
const eligible=(status,capability_id,action_eligible=true)=>({
 status,capability_id,action_eligible,source_ref,request_id:requestId,
 installation_authorized:false,production_changed:false
});
const persisted={status:'CHAT_WORK_NEW_DEVELOPMENT_DURABLY_ADMITTED',
 source_ref,request_id:requestId,original_work_id:workId,
 development_phase:'QUEUED',installation_authorized:false,
 production_changed:false,new_shift_started:false};
const readback={status:'OWNER_CHAT_NEW_DEVELOPMENT_READBACK',
 owner_id:owner,conversation_id:conversationId,installation_authorized:false,
 production_changed:false,items:[{request_id:requestId,source_ref,
 original_work_id:workId,phase:'QUEUED',installation_authorized:false,
 production_changed:false}]};

test('direct signed Chat work admission classifies once and independently reads back same work identity',async()=>{
 let classified=0,admitted=0,read=0;
 const receipt=await processSignedSavedChatWork({...args,
  inspect:async()=>{classified++;return eligible(
   'CHAT_WORK_NEW_DEVELOPMENT_ELIGIBLE','governed-chat-new-development')},
  admitNew:async input=>{
   admitted++;
   assert.equal((await input.inspect()).capability_id,'governed-chat-new-development');
   return persisted;
  },
  readNew:async()=>{read++;return readback}
 });
 assert.equal(classified,1);
 assert.equal(admitted,1);
 assert.equal(read,1);
 assert.equal(receipt.status,'CHAT_WORK_NEW_DEVELOPMENT_ADMITTED_AND_READ_BACK');
 assert.equal(receipt.original_work_id,workId);
 assert.equal(receipt.source_ref,source_ref);
 assert.equal(receipt.independent_readback_verified,true);
 assert.equal(receipt.execution_started,false);
 assert.equal(receipt.installation_authorized,false);
 assert.equal(receipt.new_shift_started,false);
});

test('ambiguous readback does not retry an already admitted development',async()=>{
 let admitted=0;
 const receipt=await processSignedSavedChatWork({...args,
  inspect:async()=>eligible('CHAT_WORK_NEW_DEVELOPMENT_ELIGIBLE',
   'governed-chat-new-development'),
  admitNew:async()=>{admitted++;return persisted},
  readNew:async()=>{throw Error('UNAVAILABLE_AFTER_COMMIT')}
 });
 assert.equal(admitted,1);
 assert.equal(receipt.status,'CHAT_WORK_NEW_DEVELOPMENT_ADMITTED_READBACK_PENDING');
 assert.equal(receipt.admission_receipt_verified,true);
 assert.equal(receipt.independent_readback_verified,false);
 assert.equal(receipt.original_work_id,workId);
});

test('already admitted signed request does not create another job or reclassify',async()=>{
 let writes=0;
 const receipt=await processSignedSavedChatWork({...args,
  inspect:async()=>({...eligible('CHAT_WORK_NEW_DEVELOPMENT_ALREADY_ADMITTED',
   'governed-chat-new-development',false),original_work_id:workId,
   development_phase:'DRAFT_GENERATED'}),
  admitNew:async()=>{writes++},
  queueOriginal:async()=>{writes++},
  continueEngineering:async()=>{writes++}
 });
 assert.equal(receipt.status,'CHAT_WORK_NEW_DEVELOPMENT_ALREADY_ADMITTED');
 assert.equal(receipt.original_work_id,workId);
 assert.equal(writes,0);
});

test('work classification without matching installed adapter leaves the signed request intact',async()=>{
 let writes=0;
 const receipt=await processSignedSavedChatWork({...args,
  inspect:async()=>eligible('CHAT_WORK_CAPABILITY_GAP',null,false),
  admitNew:async()=>{writes++},
  queueOriginal:async()=>{writes++},
  continueEngineering:async()=>{writes++}
 });
 assert.equal(receipt.status,'CHAT_WORK_CAPABILITY_GAP');
 assert.equal(receipt.execution_started,false);
 assert.equal(writes,0);
});

test('an exact authorized original is routed to its existing worker, never to new development',async()=>{
 let newBuilds=0,queues=0;
 const receipt=await processSignedSavedChatWork({...args,
  inspect:async()=>({...eligible('EXISTING_ORIGINAL_DISCOVERY_ELIGIBLE',
   'governed-original-discovery'),original_work_id:workId}),
  admitNew:async()=>{newBuilds++},
  queueOriginal:async input=>{
   queues++;
   assert.equal((await input.inspect()).original_work_id,workId);
   return {status:'CHAT_WORK_ORIGINAL_DISCOVERY_DISPATCHED',
    original_work_id:workId,request_id:requestId,source_ref,
    installation_authorized:false,production_changed:false};
  }
 });
 assert.equal(queues,1);
 assert.equal(newBuilds,0);
 assert.equal(receipt.status,'CHAT_WORK_ORIGINAL_DISCOVERY_DISPATCHED');
});

test('only owner-source-matched, scoped engineering can continue without extra classification',async()=>{
 let revisions=0;
 const receipt=await processSignedSavedChatWork({...args,
  inspect:async()=>({...eligible('CHAT_WORK_ENGINEERING_SCOPED_CI_READY',
   'governed-original-engineering'),original_work_id:workId}),
  continueEngineering:async input=>{
   revisions++;
   assert.equal((await input.inspect()).original_work_id,workId);
   return {status:'CHAT_WORK_ENGINEERING_CI_DISPATCH_VERIFIED',
    request_id:requestId,source_ref,original_work_id:workId,
    installation_authorized:false,production_changed:false};
  }
 });
 assert.equal(revisions,1);
 assert.equal(receipt.original_work_id,workId);
});

test('untrusted source or inconsistent model authority fails closed without writes',async()=>{
 let writes=0;
 for(const inspect of [
  async()=>({...eligible('CHAT_WORK_NEW_DEVELOPMENT_ELIGIBLE',
   'governed-chat-new-development'),source_ref:'supabase:reality_chat_messages:'+'f'.repeat(36)}),
  async()=>({...eligible('CHAT_WORK_NEW_DEVELOPMENT_ELIGIBLE',
   'governed-chat-new-development'),installation_authorized:true}),
 ]){
  await assert.rejects(()=>processSignedSavedChatWork({...args,inspect,
   admitNew:async()=>{writes++}
  }),/CHAT_WORK_PROCESS_SOURCE_OR_AUTHORITY_MISMATCH/);
 }
 assert.equal(writes,0);
 await assert.rejects(()=>processSignedSavedChatWork({
  ...args,messages:[{...messages[0],role:'assistant'}]
 }),/CHAT_WORK_SIGNED_USER_TURN_REQUIRED/);
});

test('preview only: saved intake feeds direct work and never mistakes Chat text for install approval',()=>{
 const read=path=>readFileSync(new URL('../'+path,import.meta.url),'utf8');
 const index=read('index.html');
 const ui=read('reality-chat-direct-work-handoff-v1.js');
 const endpoint=read('api/reality/personal-chat-work.js');
 const adapter=read('src/reality-saved-chat-work-adapter-v1.js');
 const worker=read('api/reality/governed-employee-shift-worker.js');
 assert.match(index,/reality-chat-direct-work-handoff-v1\.js/);
 assert.match(index,/realityChatDirectWorkEnabled!==true/);
 assert.match(ui,/reality:chat-intake-saved/);
 assert.match(ui,/PROCESS_SIGNED_WORK_REQUEST/);
 assert.match(ui,/duplicate_content===true/);
 assert.match(ui,/READ_SIGNED_NEW_DEVELOPMENT_STATUS/);
 assert.match(endpoint,/processSignedSavedChatWork/);
 assert.match(adapter,/readOwnerNewDevelopment/);
 // The thin worker must not invoke the unscoped shift-wide adapters.
 assert.match(worker,/claim:canonicalWakeClaim,delivery:governedWakeScope/);
 assert.match(worker,/release:witness\.signedWorkerDurableReleaseWake,runId:actualWorkerRunId,leaseId:governedWakeClaimId/);
 assert.match(worker,/runExactSavedChatDevelopmentWake\(chatAction\)/);
 assert.match(worker,/runExactSavedChatCandidatePublishWake\(chatAction\)/);
 assert.doesNotMatch(worker,/\b(?:generateNextSignedChatDevelopmentDraft|continueChatNewDevelopmentCandidate)\(/);
 assert.doesNotMatch(ui,/APPROVE_EXACT_INSTALL|installation_authorized:true/);
});


test('signed development worker leases only its own preview release and legacy worker cannot steal work',()=>{
 const read=path=>readFileSync(new URL('../'+path,import.meta.url),'utf8');
 const migration=read('supabase/migrations/20261115213939_reality_chat_new_development_release_bound_claim_v2.sql');
 const worker=read('src/reality-chat-new-development-worker-v1.js');
 assert.match(migration,/reality_claim_chat_new_development_release_v2\(/);
 assert.match(migration,/w\.development->>'release_sha'=p_release_sha/);
 assert.match(migration,/development->>'release_sha'=p_release_sha/);
 assert.match(migration,/FOR UPDATE OF w SKIP LOCKED/);
 assert.match(migration,/NO_PENDING_SIGNED_NEW_DEVELOPMENT/);
 assert.match(migration,/REVOKE ALL ON FUNCTION public\.reality_claim_chat_new_development_release_v2\(text\)/);
 assert.match(worker,/reality_claim_chat_new_development_release_v2/);
 assert.match(worker,/p_release_sha:env\.VERCEL_GIT_COMMIT_SHA/);
 assert.doesNotMatch(worker,/callRpc\(db,'reality_claim_chat_new_development_v1'/);
});


test('Chat work UI binds existing authenticated composer and dispatches one signed saved instruction',async()=>{
 const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
 const code=readFileSync(new URL('../reality-chat-direct-work-handoff-v1.js',import.meta.url),'utf8');
 assert.match(html,/id="privateReady"/);
 assert.match(html,/id="realityChatComposer"/);
 assert.doesNotMatch(html,/id="realityChatConversation"/);
 assert.match(code,/getElementById\('privateReady'\)/);
 assert.match(code,/ready\.contains\(composer\)/);
 assert.match(code,/container=composer\?\.parentElement/);
 assert.doesNotMatch(code,/composer\.parentElement!==container/);
 assert.doesNotMatch(code,/getElementById\('realityChatConversation'\)/);
 const received=new Map(),outbound=[];
 function element(){
  return {hidden:false,style:{},textContent:'',parentElement:null,children:[],
   setAttribute(){},append(...nodes){this.children.push(...nodes)},
   replaceChildren(){this.children=[]},insertBefore(node,anchor){
    assert.equal(anchor,composer);this.children.push(node)
   }};
 }
 // The premium workspace has already reparented the composer.
 const ready=element(),container=element(),composer=element();
 composer.parentElement=container;
 ready.contains=node=>node===composer;
 const nodes={privateReady:ready,realityChatComposer:composer};
 const window={
  location:{pathname:'/chat'},
  addEventListener(name,fn){received.set(name,fn)},
 };
 const fakeFetch=async(url,options)=>{
  const body=JSON.parse(options.body);
  outbound.push({url,body});
  return {ok:true,json:async()=>({
   ok:true,status:body.action==='ADVANCE_SIGNED_NEW_DEVELOPMENT'?
    'CHAT_WORK_NEW_DEVELOPMENT_DRAFT_BLOCKED':
    'CHAT_WORK_NEW_DEVELOPMENT_ADMITTED_AND_READ_BACK',
   worker_status:body.action==='ADVANCE_SIGNED_NEW_DEVELOPMENT'?
    'CHAT_NEW_DEVELOPMENT_MODEL_CREDENTIAL_UNAVAILABLE':undefined,
   request_id:requestId,source_ref,original_work_id:workId,
   installation_authorized:false,production_changed:false
  })};
 };
 runInNewContext(code,{window,document:{
  getElementById:id=>nodes[id]||null,
  createElement:element
 },fetch:fakeFetch,AbortSignal});
 assert.equal(window.realityChatDirectWorkEnabled,true);
 assert.ok(received.has('reality:chat-request-started'));
 assert.ok(received.has('reality:chat-intake-saved'));
 const detail={conversation_id:conversationId,request_id:requestId,source_ref};
 const candidate={...detail,stage:'GOVERNED_WORK_CANDIDATE',
  execution_authorized:false,installation_authorized:false};
 const start=()=>received.get('reality:chat-request-started')({detail});
 const save=(duplicate_content,replayed=false)=>received.get('reality:chat-intake-saved')({detail:{...detail,duplicate_content,replayed}});
 const observe=state=>received.get('reality:chat-activity')({detail:state});
 start();
 observe(candidate); // No durable source yet.
 save(true);
 observe(candidate); // A recovered request must not auto-replay.
 start();
 save(false,true);
 observe(candidate); // Exact request-ID replay is also read-only.
 assert.equal(outbound.length,0);
 start();
 save(false);
 assert.equal(outbound.length,0); // Saving is not a dispatch decision.
 observe({...candidate,source_ref:'supabase:reality_chat_messages:99999999-9999-4999-8999-999999999999'});
 observe({...candidate,execution_authorized:true});
 observe({...candidate,stage:'SCOPED_UNIVERSE_READ'});
 assert.equal(outbound.length,0);
 observe(candidate);
 observe(candidate); // Repeated activity does not send another handoff.
 await new Promise(resolve=>setImmediate(resolve));
 assert.equal(outbound.length,2);
 assert.equal(outbound[0].url,'/api/reality/personal-chat-work');
 assert.equal(outbound[0].body.action,'PROCESS_SIGNED_WORK_REQUEST');
 assert.equal(outbound[1].body.action,'ADVANCE_SIGNED_NEW_DEVELOPMENT');
 assert.equal(outbound[0].body.request_id,requestId);
 assert.equal(outbound[1].body.request_id,requestId);
 assert.match(container.children[0].children[1].textContent,/REAL BUILD BLOCKER/);
});

test('missing authenticated Chat DOM cannot set the direct-work installed flag',()=>{
 const code=readFileSync(new URL('../reality-chat-direct-work-handoff-v1.js',import.meta.url),'utf8');
 const window={location:{pathname:'/chat'},addEventListener(){
  throw Error('MUST_NOT_REGISTER_WITH_MISSING_CHAT_DOM')
 }};
 runInNewContext(code,{window,document:{getElementById:()=>null}});
 assert.notEqual(window.realityChatDirectWorkEnabled,true);
});


test('saved build buttons work after login without history event and distinguish read from work write',async()=>{
 const code=readFileSync(new URL('../reality-chat-direct-work-handoff-v1.js',import.meta.url),'utf8');
 const events=new Map(),requests=[];
 function element(){
  return {hidden:false,style:{},textContent:'',parentElement:null,children:[],
   setAttribute(){},append(...nodes){this.children.push(...nodes)},
   replaceChildren(){this.children=[]},insertBefore(node){this.children.push(node)}};
 }
 const ready=element(),container=element(),composer=element();
 composer.parentElement=container;
 ready.contains=node=>node===composer;
 const window={
  location:{pathname:'/chat'},realityActiveConversationId:()=>conversationId,
  addEventListener(name,fn){events.set(name,fn)}
 };
 const history=[{role:'user',request_id:requestId,source_ref,
  text:'Reality, build the source-code repair through my existing governed worker.',
  created_at:new Date().toISOString()},
  {role:'user',request_id:'95aa144f-6e18-457f-9cd9-963426803451',
   source_ref:'supabase:reality_chat_messages:71e01bbd-5a5a-4b8c-869f-247478e82aaa',
   text:'Yes I approve this',created_at:new Date().toISOString()}];
 runInNewContext(code,{window,document:{
  getElementById:id=>id==='privateReady'?ready:
   id==='realityChatComposer'?composer:null,
  createElement:element
 },fetch:async(url,options)=>{
  requests.push({url,method:options.method,body:options.body&&JSON.parse(options.body)});
  if(options.method==='GET')
   return {ok:true,status:200,json:async()=>({ok:true,
    conversation_id:conversationId,messages:history})};
  return {ok:true,status:202,json:async()=>({ok:true,
   status:requests.at(-1).body.action==='READ_SIGNED_NEW_DEVELOPMENT_STATUS'?
    'CHAT_WORK_NEW_DEVELOPMENT_NOT_ADMITTED':
    requests.at(-1).body.action==='ADVANCE_SIGNED_NEW_DEVELOPMENT'?
    'CHAT_WORK_NEW_DEVELOPMENT_DRAFT_BLOCKED':
    requests.at(-1).body.action==='INSPECT_VERIFIED_WORK'?'CHAT_WORK_NEW_DEVELOPMENT_ELIGIBLE':
    'CHAT_WORK_NEW_DEVELOPMENT_ADMITTED_AND_READ_BACK',
   worker_status:requests.at(-1).body.action==='ADVANCE_SIGNED_NEW_DEVELOPMENT'?
    'CHAT_NEW_DEVELOPMENT_MODEL_CREDENTIAL_UNAVAILABLE':undefined,
   request_id:requestId,source_ref,original_work_id:workId,
   installation_authorized:false,production_changed:false})};
 },AbortSignal,Date,encodeURIComponent});
 const panel=container.children[0];
 assert.equal(panel.hidden,false,'saved work control is visible without a history event');
 const finder=panel.children[2].children[0];
 assert.match(finder.textContent,/Find saved work/);
 assert.equal(requests.length,0,'mounting the control never starts or reads work');
 await finder.onclick();
 assert.equal(requests[0].method,'GET');
 assert.match(requests[0].url,/\/api\/reality\/personal-chat\?conversation_id=/);
 assert.ok(requests.slice(1).every(x=>x.body.action.startsWith('READ_SIGNED_')));
 const pick=panel.children[3].children.find(x=>x.textContent.includes('source-code repair'));
 assert.ok(pick);
 await pick.onclick();
 assert.equal(requests.at(-1).body.action,'INSPECT_VERIFIED_WORK');
 assert.equal(requests.at(-1).body.request_id,requestId);
 assert.match(panel.children[1].textContent,/no durable admission/);
 const advance=panel.children[3].children.find(x=>/Continue this exact saved build/.test(x.textContent));
 assert.ok(advance);
 assert.ok(!requests.some(x=>x.body?.action==='PROCESS_SIGNED_WORK_REQUEST'));
 await advance.onclick();
 assert.deepEqual(requests.slice(-2).map(x=>x.body.action),['PROCESS_SIGNED_WORK_REQUEST','ADVANCE_SIGNED_NEW_DEVELOPMENT']);
 assert.ok(requests.slice(-2).every(x=>x.body.request_id===requestId&&x.body.conversation_id===conversationId));
 assert.match(panel.children[1].textContent,/REAL BUILD BLOCKER/);
});

test('saved work lookup shows an actionable authenticated readback error, never silently fails',async()=>{
 const code=readFileSync(new URL('../reality-chat-direct-work-handoff-v1.js',import.meta.url),'utf8');
 function element(){return {hidden:false,style:{},textContent:'',parentElement:null,children:[],
  setAttribute(){},append(...nodes){this.children.push(...nodes)},
  replaceChildren(){this.children=[]},insertBefore(node){this.children.push(node)}}}
 const ready=element(),container=element(),composer=element();
 composer.parentElement=container;ready.contains=node=>node===composer;
 const window={location:{pathname:'/chat'},realityActiveConversationId:()=>conversationId,
  addEventListener(){}};
 runInNewContext(code,{window,document:{
  getElementById:id=>id==='privateReady'?ready:id==='realityChatComposer'?composer:null,
  createElement:element
 },fetch:async()=>({ok:false,status:401,json:async()=>({ok:false,error:'CHAT_SIGN_IN_REQUIRED'})}),
 AbortSignal,Date,encodeURIComponent});
 const panel=container.children[0];
 await panel.children[2].children[0].onclick();
 assert.equal(panel.hidden,false);
 assert.match(panel.children[1].textContent,/CHAT_WORK_SIGN_IN_REQUIRED/);
 assert.equal(panel.children[3].children.length,0,'no work action offered without verified saved source');
});


test('conflicting target and engineering capability never silently route to new development',async()=>{
 let existingReads=0,newReads=0;
 const instruction='Reality, build an isolated code repair so Chat recognizes my already-authorized employee shift. Use the existing Chat infrastructure and produce a GitHub code candidate; do not create a duplicate shift or install production.';
 const x=await inspectSavedChatWork({...args,
  messages:[{...messages[0],text:instruction}],
  classify:async()=>({kind:'WORK_REQUEST',explicit_request:true,
   source_quote:'build an isolated code repair',
   objective:'Build isolated Chat-to-work repair',
   capability_id:'governed-original-engineering',work_target:'NEW',action_eligible:true}),
  readNew:async()=>{newReads++;return {status:'OWNER_CHAT_NEW_DEVELOPMENT_READBACK',
   owner_id:owner,conversation_id:conversationId,items:[]}},
  readWork:async()=>{existingReads++;throw Error('INCORRECT_OLD_ORIGINAL')},
  readBuild:async()=>{existingReads++;throw Error('INCORRECT_OLD_ORIGINAL')}
 });
 assert.equal(x.status,'CHAT_WORK_INTENT_NEEDS_CLARIFICATION');
 assert.equal(x.capability_id,'governed-original-engineering');
 assert.equal(x.action_eligible,false);
 assert.equal(x.source_ref,source_ref);
 assert.equal(newReads,0);
 assert.equal(existingReads,0);
 assert.equal(x.installation_authorized,false);
});

test('named issue #185 is not quietly converted into new work and a mismatched source fails closed',async()=>{
 let newReads=0,oldReads=0;
 const message='Reality, build a corrective patch for issue #185 in the existing authorized original, run tests, do not install.';
 const actual=await inspectSavedChatWork({...args,
  messages:[{...messages[0],text:message}],
  classify:async()=>({kind:'WORK_REQUEST',explicit_request:true,
   source_quote:'build a corrective patch',objective:'Patch original issue #185',
   capability_id:'governed-chat-new-development',work_target:'NEW',action_eligible:true}),
  readWork:async()=>{oldReads++;return {status:'OWNER_CHAT_WORK_INTAKE_READBACK',
   owner_id:owner,conversation_id:conversationId,
   installation_authorized:false,production_changed:false,
   items:[{request_id:requestId,source_ref,status:'INVESTIGATED_SCOPED',
    selected_source_refs:['https://github.com/maloney2323/Reality/issues/143'],
    shift_id:'c13a7a00-2345-4d5e-95ab-8239899ef000',
    work_chain:[{source_ref:'https://github.com/maloney2323/Reality/issues/143',
      original_work_id:workId,shift_id:'c13a7a00-2345-4d5e-95ab-8239899ef000',
      current_evidence_stage:'CORRECTIVE_MODEL_DRAFT_AWAITING_INDEPENDENT_CI'}]}]}},
  readNew:async()=>{newReads++;throw Error('NEVER_ADMIT_AS_NEW')}
 });
 assert.equal(actual.status,'CHAT_WORK_INTENT_NEEDS_CLARIFICATION');
 assert.equal(oldReads,0);
 assert.equal(newReads,0);
 assert.equal(actual.installation_authorized,false);
});

test('status-only message and general approval never turn into code development',async()=>{
 for(const instruction of ['Yes I approve this',
  'How would we build a code repair in the future?']){
  let calls=0;
  const x=await inspectSavedChatWork({...args,
   messages:[{...messages[0],text:instruction}],
   classify:async()=>({kind:'CONVERSATION',explicit_request:false,
    source_quote:instruction,objective:'Discuss scope',
    capability_id:'governed-original-engineering',action_eligible:false}),
   readNew:async()=>{calls++},
   readWork:async()=>{calls++}
  });
  assert.equal(x.action_eligible,false);
  assert.equal(calls,0);
 }
});



test('shared service database boundary permits exact Chat development RPCs but rejects unregistered operations',async()=>{
 const allowed=[
  'reality_read_chat_new_development_v1',
  'reality_admit_chat_new_development_v1',
  'reality_claim_chat_new_development_release_v2',
  'reality_claim_chat_new_development_signed_v3',
  'reality_record_chat_new_development_draft_v1',
  'reality_mark_chat_new_development_unverified_v1',
  'reality_read_next_chat_new_development_candidate_v2'
 ];
 for(const name of allowed){
  let called=0;
  const value=await shiftRpc({url:'https://isolated.supabase.co',
   secretKey:'test-secret',strictSecrets:true},name,{},{
   fetchImpl:async url=>{
    called++;assert.ok(url.endsWith('/rpc/'+name));
    return {ok:true,json:async()=>({status:'READBACK_TEST'})};
   }});
  assert.equal(called,1);
  assert.equal(value.status,'READBACK_TEST');
 }
 await assert.rejects(()=>shiftRpc({url:'https://isolated.supabase.co',
  secretKey:'test-secret',strictSecrets:true},
  'reality_owner_approve_general_original_install_v1',{},{
  fetchImpl:async()=>{throw Error('MUST_NOT_CALL_PROVIDER')}
 }),/SHIFT_RPC_NOT_ALLOWLISTED/);
});

test('owner signed queued Chat job makes exactly one source-bound model draft claim',async()=>{
 let generated=0,published=0;
 const item={request_id:requestId,source_ref,original_work_id:workId,
  phase:'QUEUED',model_generated:false,
  installation_authorized:false,production_changed:false};
 const result=await advanceSignedChatDevelopment({...args,
  env:{VERCEL_ENV:'preview',
   REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'hvkfreoagbrphwghjajw'},
  session:{...session,config:{url:'https://hvkfreoagbrphwghjajw.supabase.co'}},
  readNew:async()=>({status:'OWNER_CHAT_NEW_DEVELOPMENT_READBACK',
   owner_id:owner,conversation_id:conversationId,items:[item],
   installation_authorized:false,production_changed:false}),
  dbFactory:()=>({strictSecrets:true,project:'hvkfreoagbrphwghjajw',
   url:'https://hvkfreoagbrphwghjajw.supabase.co'}),
  generate:async({ownerScope})=>{
   generated++;assert.equal(ownerScope.owner_id,owner);
   assert.equal(ownerScope.request_id,requestId);
   assert.equal(ownerScope.conversation_id,conversationId);
   return {status:'CHAT_NEW_DEVELOPMENT_CODE_DRAFT_GENERATED',
    original_work_id:workId,model_generated:true,
    source_path:'src/example.js',installation_authorized:false,
    original_job_completed:false,production_changed:false,new_shift_started:false};
  },
  publish:async()=>{published++}
 });
 assert.equal(result.status,'CHAT_WORK_NEW_DEVELOPMENT_DRAFT_GENERATED');
 assert.equal(result.original_work_id,workId);
 assert.equal(result.source_ref,source_ref);
 assert.equal(result.model_generated,true);
 assert.equal(result.installation_authorized,false);
 assert.equal(generated,1);
 assert.equal(published,0);
});

test('a queued Chat job from another owner cannot claim or stage source',async()=>{
 let effects=0;
 await assert.rejects(()=>advanceSignedChatDevelopment({...args,
  env:{VERCEL_ENV:'preview'},
  readNew:async()=>({status:'OWNER_CHAT_NEW_DEVELOPMENT_READBACK',
   owner_id:'99999999-1111-4111-8111-111111111111',
   conversation_id:conversationId,
   installation_authorized:false,production_changed:false,
   items:[{request_id:requestId,source_ref,original_work_id:workId,
    phase:'QUEUED',installation_authorized:false,production_changed:false}]}),
  generate:async()=>{effects++},
  publish:async()=>{effects++}
 }),/CHAT_WORK_NEW_DEVELOPMENT_OWNER_READBACK_REQUIRED/);
 assert.equal(effects,0);
});

test('only matching original and release may reach the existing broker and CI',async()=>{
 let published=0;
 const env={VERCEL_ENV:'preview',
  REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'hvkfreoagbrphwghjajw',
  VERCEL_GIT_COMMIT_SHA:'a'.repeat(40)};
 const sessionWithConfig={...session,config:{url:'https://hvkfreoagbrphwghjajw.supabase.co'}};
 const item={request_id:requestId,source_ref,original_work_id:workId,
  phase:'DRAFT_GENERATED',model_generated:true,installation_authorized:false,
  production_changed:false};
 const selected={status:'EXACT_SIGNED_CHAT_NEW_DEVELOPMENT_CANDIDATE',
  request_id:requestId,conversation_id:conversationId,owner_id:owner,
  original_work_id:workId,source_sha256:'b'.repeat(64),
  release_sha:'a'.repeat(40),installation_authorized:false,
  production_changed:false};
 const shared={...args,env,session:sessionWithConfig,
  readNew:async()=>({status:'OWNER_CHAT_NEW_DEVELOPMENT_READBACK',
   owner_id:owner,conversation_id:conversationId,items:[item],
   installation_authorized:false,production_changed:false}),
  dbFactory:()=>({strictSecrets:true,project:env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF,
   url:sessionWithConfig.config.url})};
 const wrong=await advanceSignedChatDevelopment({...shared,
  callRpc:async()=>({...selected,owner_id:'99999999-1111-4111-8111-111111111111'}),
  publish:async()=>{published++}
 });
 assert.equal(wrong.status,'CHAT_WORK_NEW_DEVELOPMENT_CANDIDATE_NOT_CURRENT');
 assert.equal(published,0);
 const good=await advanceSignedChatDevelopment({...shared,
  callRpc:async()=>selected,
  publish:async()=>{published++;return {
   status:'NEW_CHAT_DEVELOPMENT_PROVIDER_CANDIDATE_STAGED',
   original_work_id:workId,pr_url:'https://github.com/maloney2323/Reality/pull/350',
   artifact_commit_sha:'c'.repeat(40),
   installation_authorized:false,original_job_completed:false,
   production_changed:false,new_shift_started:false}}
 });
 assert.equal(good.status,'CHAT_WORK_NEW_DEVELOPMENT_CANDIDATE_STAGED');
 assert.equal(good.pr_url,'https://github.com/maloney2323/Reality/pull/350');
 assert.equal(good.installation_authorized,false);
 assert.equal(published,1);
});



test('read-only owner status returns precise staged PR and forbids cross-user source',async()=>{
 const input={...args};
 const exact={request_id:requestId,source_ref,original_work_id:workId,
  phase:'CANDIDATE_STAGED',model_generated:true,independent_ci_verified:false,
  installation_authorized:false,original_job_completed:false,
  production_changed:false,new_shift_started:false,
  evidence:{pr_url:'https://github.com/maloney2323/Reality/pull/309',
   artifact_commit_sha:'a'.repeat(40)}};
 const response={status:'OWNER_CHAT_NEW_DEVELOPMENT_READBACK',
  owner_id:owner,conversation_id:conversationId,items:[exact],
  installation_authorized:false,original_job_completed:false,
  production_changed:false,new_shift_started:false};
 const result=await readSignedChatDevelopmentStatus({...input,
  readNew:async()=>response});
 assert.equal(result.status,'CHAT_WORK_NEW_DEVELOPMENT_STATUS_READBACK');
 assert.equal(result.development_phase,'CANDIDATE_STAGED');
 assert.equal(result.original_work_id,workId);
 assert.equal(result.pr_url,'https://github.com/maloney2323/Reality/pull/309');
 assert.equal(result.model_generated,true);
 assert.equal(result.independent_ci_verified,false);
 assert.equal(result.installation_authorized,false);
 await assert.rejects(()=>readSignedChatDevelopmentStatus({...input,
  readNew:async()=>({...response,owner_id:'11111111-2222-4333-8444-555555555555'})
 }),/CHAT_WORK_DEVELOPMENT_STATUS_OWNER_READBACK_UNVERIFIED/);
});

test('saved PR on mobile displays independent CI next step and records actual verified receipt only after click',async()=>{
 const code=readFileSync(new URL('../reality-chat-direct-work-handoff-v1.js',import.meta.url),'utf8');
 const requests=[];
 const ownerText='Reality, build the existing Chat-to-code repair as an isolated GitHub source patch.';
 const history=[{role:'user',request_id:requestId,source_ref,text:ownerText,
  created_at:new Date().toISOString()}];
 function element(){return {hidden:false,style:{},textContent:'',parentElement:null,children:[],
   setAttribute(){},append(...nodes){this.children.push(...nodes)},
   replaceChildren(){this.children=[]},insertBefore(node){this.children.push(node)}}}
 const ready=element(),container=element(),composer=element();
 composer.parentElement=container;ready.contains=node=>node===composer;
 const window={location:{pathname:'/chat'},realityActiveConversationId:()=>conversationId,
  addEventListener(){}};
 const pr_url='https://github.com/maloney2323/Reality/pull/309';
 const draft={ok:true,status:'CHAT_WORK_NEW_DEVELOPMENT_STATUS_READBACK',
  request_id:requestId,source_ref,original_work_id:workId,
  development_phase:'CANDIDATE_STAGED',model_generated:true,
  independent_ci_verified:false,pr_url,installation_authorized:false,
  production_changed:false};
 const verified={...draft,status:'CHAT_WORK_NEW_DEVELOPMENT_CI_VERIFIED',
  development_phase:'CI_VERIFIED',independent_ci_verified:true,
  ci_run_id:43879567344,artifact_commit_sha:'a'.repeat(40)};
 runInNewContext(code,{window,document:{
  getElementById:id=>id==='privateReady'?ready:
   id==='realityChatComposer'?composer:null,createElement:element
 },fetch:async(url,options)=>{
  requests.push({url,method:options.method,body:options.body&&JSON.parse(options.body)});
  if(options.method==='GET')return {ok:true,status:200,json:async()=>({
   ok:true,conversation_id:conversationId,messages:history})};
  return {ok:true,status:200,json:async()=>requests.at(-1).body.action===
   'ADVANCE_SIGNED_NEW_DEVELOPMENT'?verified:draft};
 },AbortSignal,Date,encodeURIComponent});
 const panel=container.children[0];
 await panel.children[2].children[0].onclick();
 assert.equal(requests.length,3,'authenticated history GET and two bounded receipt reads');
 assert.deepEqual(requests.slice(1).map(x=>x.body.action),['READ_SIGNED_EXISTING_SHIFT_WAKE_STATUS','READ_SIGNED_NEW_DEVELOPMENT_STATUS']);
 assert.match(panel.children[1].textContent,/CANDIDATE_STAGED/);
 const buttons=panel.children[3].children;
 assert.equal(buttons.length,3,'read-only Inspect, link, governed CI reconciliation');
 assert.match(buttons[1].textContent,/GitHub code candidate/);
 assert.equal(buttons[1].href,pr_url);
 assert.match(buttons[2].textContent,/Check and record independent CI/);
 assert.match(panel.children[4].textContent,/GitHub draft PR contains code/);
 assert.match(panel.children[4].textContent,/○ Independent CI/);
 await buttons[2].onclick();
 assert.equal(requests.length,5,'one exact CI write plus one read-only final receipt check');
 assert.equal(requests[3].body.action,'ADVANCE_SIGNED_NEW_DEVELOPMENT');
 assert.equal(requests[4].method,'GET');
 assert.match(requests[4].url,/personal-genuine-loop-status/);
 assert.equal(requests[3].body.request_id,requestId);
 assert.match(panel.children[1].textContent,/INDEPENDENT SOURCE\/SYNTAX CI VERIFIED/);
 assert.match(panel.children[4].textContent,/✓ Independent CI recorded/);
});



test('an authenticated saved build moves the handoff box into Chat progress and only produces PDF after independent final settlement',async()=>{
 const code=readFileSync(new URL('../reality-chat-direct-work-handoff-v1.js',import.meta.url),'utf8');
 const seen=[];
 let settled=false;
 function element(tag='div'){
  return {tag,hidden:false,style:{},textContent:'',dataset:{},
   children:[],parentElement:null,classList:{contains:()=>false},
   setAttribute(){},append(...nodes){this.children.push(...nodes)},
   replaceChildren(...nodes){this.children=nodes},
   insertBefore(node){this.children.push(node)}};
 }
 const ready=element(),container=element(),composer=element();
 composer.parentElement=container;ready.contains=n=>n===composer;
 const transcript=element();
 const user=element();user.dataset.requestId=requestId;
 user.classList={contains:k=>k==='user'};
 transcript.children.push(user);
 user.after=node=>transcript.children.splice(transcript.children.indexOf(user)+1,0,node);
 const eventHandlers=new Map(),history=[
  {role:'user',request_id:requestId,source_ref,created_at:new Date().toISOString(),
   text:'Reality, build the real source-code repair and independently verify it.'}];
 const window={location:{pathname:'/chat'},
  realityActiveConversationId:()=>conversationId,
  addEventListener(name,fn){eventHandlers.set(name,fn)}};
 const staged={ok:true,status:'CHAT_WORK_NEW_DEVELOPMENT_STATUS_READBACK',
  request_id:requestId,source_ref,original_work_id:workId,
  development_phase:'CANDIDATE_STAGED',model_generated:true,
  independent_ci_verified:false,pr_url:'https://github.com/maloney2323/Reality/pull/309',
  installation_authorized:false,production_changed:false};
 const ci={...staged,status:'CHAT_WORK_NEW_DEVELOPMENT_CI_VERIFIED',
  development_phase:'CI_VERIFIED',independent_ci_verified:true,
  ci_run_id:43879567344,artifact_commit_sha:'a'.repeat(40)};
 const final={original_work_id:workId,status:'FULL_LOOP_INDEPENDENTLY_VERIFIED',
  artifact_sha256:'a'.repeat(64),installed_commit_sha:'b'.repeat(40),
  settlement_event_id:'c0bf34a1-a0eb-4b08-a457-0c3322b27a97',provider_run_id:43879567344,
  verified_at:'2026-11-16T14:40:00Z',production_changed:false};
 runInNewContext(code,{window,document:{
  getElementById:id=>({privateReady:ready,realityChatComposer:composer,
   privateTranscript:transcript})[id]||null,createElement:element
 },fetch:async(url,opts)=>{
  seen.push({url,method:opts.method,body:opts.body&&JSON.parse(opts.body)});
  if(url.includes('personal-chat?'))return {ok:true,status:200,json:async()=>({
   ok:true,conversation_id:conversationId,messages:history})};
  if(url.includes('genuine-loop-status'))return {ok:true,status:200,json:async()=>({
   status:'OWNER_GOVERNED_LOOP_READBACK',production_changed:false,
   external_action_performed:false,
   jobs:settled?[{original_work_id:workId,independently_settled:true,
    universe_settlement_verified:true}]:[],
   independent_final_receipts:settled?[final]:[]})};
  if(url.includes('job-roi-evidence'))return {ok:false,status:503,
   json:async()=>({ok:false})};
  const action=seen.at(-1).body.action;
  return {ok:true,status:200,json:async()=>action==='ADVANCE_SIGNED_NEW_DEVELOPMENT'?
   ci:staged};
 },AbortSignal,Date,encodeURIComponent});
 const panel=container.children[0];
 await panel.children[2].children[0].onclick();
 assert.equal(panel.hidden,true,'handoff box disappears after authenticated job status is found');
 assert.equal(panel.style.display,'none');
 let card=transcript.children.find(x=>x.dataset.realityBuildRequest===requestId);
 assert.ok(card,'actual user Chat bubble gets an inline work card');
 assert.equal(transcript.children.indexOf(card),1,'work card follows its exact saved user turn');
 assert.match(card.children[2].textContent,/SAVED BUILD STATUS/);
 assert.match(card.children[3].children.map(x=>x.textContent).join(' '),
  /✓ Real source committed/);
 assert.match(card.children[3].children.map(x=>x.textContent).join(' '),
  /○ Independent source\/syntax CI receipt/);
 assert.ok(card.children[4].children.some(x=>/GitHub code/.test(x.textContent)));
 assert.ok(card.children[4].children.some(x=>/Check and record independent CI/.test(x.textContent)));
 const reconcile=card.children[4].children.find(x=>/Check and record independent CI/.test(x.textContent));
 await reconcile.onclick();
 await new Promise(resolve=>setImmediate(resolve));
 card=transcript.children.find(x=>x.dataset.realityBuildRequest===requestId);
 assert.match(card.children[3].children.map(x=>x.textContent).join(' '),
  /✓ Independent source\/syntax CI receipt/);
 assert.ok(!card.children[4].children.some(x=>/Download independently verified final receipt/.test(x.textContent)),
  'CI success alone can never manufacture a customer PDF receipt');
 assert.ok(card.children[4].children.some(x=>/Check final job verification/.test(x.textContent)));
 settled=true;
 const verify=card.children[4].children.find(x=>/Check final job verification/.test(x.textContent));
 await verify.onclick();
 await new Promise(resolve=>setImmediate(resolve));
 card=transcript.children.find(x=>x.dataset.realityBuildRequest===requestId);
 assert.match(card.children[2].textContent,/VERIFIED CUSTOMER JOB COMPLETED/);
 assert.ok(card.children[4].children.some(x=>x.href===
  '/api/reality/personal-genuine-final-receipt-pdf?work_id='+encodeURIComponent(workId)));
 assert.equal(seen.filter(x=>x.method==='POST'&&x.body?.action==='ADVANCE_SIGNED_NEW_DEVELOPMENT').length,1);
});

test('existing signed shift notice has a real X; dismissal persists across saved-history hydration without deleting work',async()=>{
 const code=readFileSync(new URL('../reality-chat-direct-work-handoff-v1.js',import.meta.url),'utf8');
 const storage=new Map(),fetches=[];
 const sessionStorage={
  getItem:key=>storage.get(key)||null,
  setItem:(key,value)=>{storage.set(key,value)}
 };
 const makeFixture=({receipt=true}={})=>{
  const events=new Map(),dom={};
  function element(tag='section'){
   return {tagName:tag.toUpperCase(),textContent:'',hidden:false,style:{},children:[],
    dataset:{},classList:{contains:cls=>false},parentElement:null,
    setAttribute(){},
    append(...nodes){
     for(const child of nodes){this.children.push(child);child.parentElement=this}
    },
    replaceChildren(...nodes){this.children=[];this.append(...nodes)},
    insertBefore(child){this.append(child)},
    remove(){
     if(this.parentElement){
      const a=this.parentElement.children;
      const i=a.indexOf(this);if(i>=0)a.splice(i,1);
      this.parentElement=null;
     }
    }};
  }
  const ready=element(),composer=element(),container=element(),
   transcript=element(),work=element();
  container.append(composer);ready.contains=node=>node===composer;
  Object.assign(dom,{
   privateReady:ready,realityChatComposer:composer,
   privateTranscript:transcript,realityChatPanelWork:work
  });
  const window={location:{pathname:'/chat'},sessionStorage,
   realityActiveConversationId:()=>conversationId,
   addEventListener:(n,fn)=>events.set(n,fn)};
  runInNewContext(code,{window,document:{
   getElementById:id=>dom[id]||null,
   createElement:element
  },AbortSignal,fetch:async(url,opt)=>{
   const action=JSON.parse(opt.body).action;
   fetches.push({url,method:opt.method,action});
   if(!receipt)return {ok:true,status:200,json:async()=>({
    ok:true,status:action==='READ_SIGNED_EXISTING_SHIFT_WAKE_STATUS'?'CHAT_EXISTING_SHIFT_NO_WAKE_RECEIPT':'CHAT_WORK_NEW_DEVELOPMENT_NOT_ADMITTED',
    request_id:requestId,source_ref,installation_authorized:false,production_changed:false
   })};
   return {ok:true,status:200,json:async()=>({
    ok:true,status:'CHAT_EXISTING_SHIFT_WAKE_RECEIPT_VERIFIED',
    capability_id:'governed-existing-shift-continuation',
    request_id:requestId,source_ref,
    shift_id:'ee80b4d8-0546-4269-9cfc-7bf6cb2b97ce',
    network_request_id:19637,wake_enqueued:true,
    last_worker_safe_result:'SIGNED_MAINTENANCE_REPAIR_AND_ORIGINAL_LINEAGE_SEPARATELY_ROUTED',
    installation_authorized:false,production_changed:false
   })};
  }});
  const rehydrate=async()=>{
   events.get('reality:saved-chat-readback')({detail:{
    conversation_id:conversationId,
    messages:[{role:'user',request_id:requestId,source_ref,
     text:'Retoma lo pendiente del turno que ya autoricé.',
     created_at:'2026-11-20T23:00:00Z'}]
   }});
   for(let i=0;i<7;i++)await new Promise(resolve=>setImmediate(resolve));
  };
  return {transcript,work,rehydrate};
 };
 const first=makeFixture();
 await first.rehydrate();
 assert.equal(first.transcript.children.length,0);
 // The Work panel also contains its persistent lookup control. Identify
 // the exact saved request's receipt, not the number of unrelated children.
 const receipts=host=>host.children.filter(n=>n.dataset?.realityBuildRequest===requestId);
 assert.equal(receipts(first.work).length,1);
 const card=receipts(first.work)[0];
 const close=card.children[0].children.at(-1);
 assert.equal(close.tagName,'BUTTON');
 assert.equal(close.textContent,'×');
 assert.equal(close.className,'reality-chat-shift-notice-dismiss');
 assert.equal(close.type,'button');
 assert.ok(fetches.every(x=>x.action==='READ_SIGNED_EXISTING_SHIFT_WAKE_STATUS'));
 const before=fetches.length;
 close.onclick();
 assert.equal(card.hidden,true);
 assert.equal(receipts(first.work).length,0);
 assert.equal(first.transcript.children.length,0);
 assert.equal(fetches.length,before,'dismissal must not POST or start another shift');
 assert.equal(storage.get('reality:hide-signed-shift-note:'+requestId),'1');
 const reloaded=makeFixture();
 await reloaded.rehydrate();
 assert.equal(receipts(reloaded.work).length,0,'dismissed notice stays gone after browser reload');
 assert.equal(reloaded.transcript.children.length,0);
 assert.ok(fetches.every(x=>x.action==='READ_SIGNED_EXISTING_SHIFT_WAKE_STATUS'));
 storage.clear();
 const empty=makeFixture({receipt:false});
 const start=fetches.length;
 await empty.rehydrate();
 assert.equal(receipts(empty.work).length,0,'absence of a receipt cannot imply pending work');
 assert.deepEqual(fetches.slice(start).map(x=>x.action),[
  'READ_SIGNED_EXISTING_SHIFT_WAKE_STATUS','READ_SIGNED_NEW_DEVELOPMENT_STATUS']);

});

test('explicit existing-shift continuation retains safety PROHIBITIONS without authorizing installation',async()=>{
 const signed='Reality, continue existing authorized shift "ee80b4d8-0546-4269-9cfc-7bf6cb2b97ce".\n\n'+
  'PR #308 is independently verified and its result has returned to the Universe. '+
  'The remaining PR #307 original-work review is blocked because the governed original-work admission and execution trigger are missing.\n\n'+
  'Investigate your existing authenticated Chat instructions, original-work ledger, Governed Trigger System, and work-admission pipeline. '+
  'Determine whether a legitimate source-backed original instruction already exists for this internal development/review job.\n\n'+
  'If verified evidence exists, reconcile and qualify it through your existing governed admission system, then continue the authorized work. '+
  'If it does not, identify the exact missing owner authorization or source evidence.\n\n'+
  'Do not invent customer work, restart the shift, repeat completed CI diagnostics, install code without exact authorization, or claim completion without independent verification.\n\n'+
  'Report the actual admission result, execution result, and next governed action in this Chat.';
 let continued=0,classified=0,admissions=0;
 const r=await processSignedSavedChatWork({...args,
  messages:[{...messages[0],text:signed}],
  inspect:async()=>{classified++;return {...eligible('CHAT_WORK_EXISTING_SHIFT_INTENT_CANDIDATE',
   'governed-existing-shift-continuation'),intent_kind:'WORK_REQUEST',explicit_request:true,
   source_quote:'continue existing authorized shift',continuation_scope:'EXISTING_SHIFT_ONLY',continuation_scope_review:'FULL_TURN_AGREED'}},
  admitNew:async()=>{admissions++;throw Error('MUST_NOT_CREATE_NEW_SHIFT')},
  continueExistingShift:async()=>{
   continued++;
   return {status:'CHAT_EXISTING_SHIFT_WAKE_ENQUEUED',
    shift_id:'ee80b4d8-0546-4269-9cfc-7bf6cb2b97ce',
    new_shift_started:false,installation_authorized:false,
    original_job_completed:false,worker_execution_verified:false};
  }
 });
 assert.equal(r.status,'CHAT_EXISTING_SHIFT_WAKE_ENQUEUED');
 assert.equal(continued,1);
 assert.equal(classified,1);
 assert.equal(admissions,0);
 assert.equal(r.installation_authorized,false);
 assert.equal(r.original_job_completed,false);
});
test('a continuation scope cannot be rerouted to new work or hide another requested effect',async()=>{
 const noWrite=()=>assert.fail('No method may advance a conflicting scope');
 for(const [capability,status,scope] of [
  ['governed-chat-new-development','CHAT_WORK_NEW_DEVELOPMENT_ELIGIBLE','EXISTING_SHIFT_ONLY'],
  ['governed-existing-shift-continuation','CHAT_WORK_EXISTING_SHIFT_INTENT_CANDIDATE','MIXED_OR_UNCLEAR'],
  ['governed-existing-shift-continuation','CHAT_WORK_EXISTING_SHIFT_INTENT_CANDIDATE',undefined]
 ]){
  await assert.rejects(()=>processSignedSavedChatWork({...args,
   inspect:async()=>({...eligible(status,capability),continuation_scope:scope}),
   admitNew:noWrite,continueExistingShift:noWrite,queueOriginal:noWrite,continueEngineering:noWrite}),
  /CHAT_WORK_EXISTING_SHIFT_TARGET_CONFLICT/);
 }
});

test('saved original Chat continuation offers a separate explicit existing-shift action, not a fake read-only check',()=>{
 const ui=readFileSync(new URL('../index.html',import.meta.url),'utf8');
 assert.match(ui,/inspect\.textContent='Check available work capability'/);
 assert.match(ui,/continueSigned\.textContent='Continue existing signed shift'/);
 assert.match(ui,/continueSigned\.onclick=async\(\)=>/);
 assert.match(ui,/postWork\('PROCESS_SIGNED_WORK_REQUEST'\)/);
 assert.match(ui,/postWork\('READ_SIGNED_EXISTING_SHIFT_WAKE_STATUS'\)/);
 assert.match(ui,/controls\.append\(continueSigned\)/);
 assert.match(ui,/result\.new_shift_started!==false/);
 assert.match(ui,/result\.installation_authorized!==false/);
 assert.match(ui,/result\.worker_execution_verified!==false/);
 assert.doesNotMatch(ui,/void continueSigned\.onclick\(\)/,
  'no implicit replay of signed historical instructions or approval');
});

test('database standing-shift router accepts negated install instructions without bypassing signed owner scope',()=>{
 const sql=readFileSync(new URL('../supabase/migrations/20261121021543_signed_existing_shift_continuation_accepts_negative_safety_instructions_v1.sql',import.meta.url),'utf8');
 assert.match(sql,/for v_clause in select/);
 assert.match(sql,/regexp_split_to_table\(v_message\.content/);
 assert.match(sql,/do\[\[:space:\]\]\+not/);
 assert.match(sql,/but\|however\|instead\|then/);
 assert.match(sql,/v_clause !~\*/);
 assert.doesNotMatch(sql,/v_message\.content ~\* '\(\^\|\[\^a-z\]\)\(install\|deploy/);
 assert.match(sql,/current_user<>'service_role'/);
 assert.match(sql,/w\.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'/);
 assert.match(sql,/jsonb_array_length\(w\.source_scope\) between 1 and 4/);
 assert.match(sql,/from reality_internal\.owner_chat_existing_shift_wakes_v1/);
 assert.match(sql,/on conflict do nothing/);
 assert.match(sql,/net\.http_post\(/);
 assert.doesNotMatch(sql,/SECURITY DEFINER|GRANT ALL TO PUBLIC|reality_start_owner_shift/);
});

test('neither continuation phrasing can bypass a negative or ambiguous saved-turn interpretation',async()=>{
 for(const text of ['Resume the existing shift.','Pick up the existing shift where we left off.']){
  for(const status of ['CHAT_WORK_CONVERSATION_ONLY','CHAT_WORK_INTENT_NEEDS_CLARIFICATION']){
   const result=await processSignedSavedChatWork({...args,messages:[{...messages[0],text}],
    inspect:async()=>eligible(status,null,false),
    continueExistingShift:()=>assert.fail('a phrase cannot request a wake'),
    admitNew:()=>assert.fail('no new work')});
   assert.equal(result.status,status);assert.equal(result.execution_started,false);
  }
 }
});

test('a saved exact plan candidate opens the existing approval card without a work action',async()=>{
 const code=readFileSync(new URL('../reality-chat-direct-work-handoff-v1.js',import.meta.url),'utf8');
 const events=new Map(),calls=[],shown=[];
 const element=()=>({hidden:false,style:{},children:[],setAttribute(){},
  append(...x){this.children.push(...x)},replaceChildren(){this.children=[]},
  insertBefore(node){this.children.push(node)}});
 const ready=element(),container=element(),composer=element();
 composer.parentElement=container;
 ready.contains=node=>node===composer;
 const window={location:{pathname:'/chat'},realityActiveConversationId:()=>conversationId,
  addEventListener(name,fn){events.set(name,fn)},dispatchEvent(e){shown.push(e)}};
 const plan={duration_hours:4,all_employees:true,completion_bound:true,execution_authorized:false,
  installation_authorized:false,production_changed:false};
 runInNewContext(code,{window,document:{getElementById:id=>
  id==='privateReady'?ready:id==='realityChatComposer'?composer:null,createElement:element},
  CustomEvent:class{constructor(type,{detail}){this.type=type;this.detail=detail}},AbortSignal,
  fetch:async(url,o)=>{
   calls.push({url,...JSON.parse(o.body)});
   return {ok:true,json:async()=>({ok:true,status:'CHAT_WORK_SHIFT_PROPOSAL_READY',
    request_id:requestId,source_ref,shift_proposal:plan,new_shift_started:false,
    action_eligible:false,execution_started:false,execution_authorized:false,
    installation_authorized:false,production_changed:false})};
  }});
 const ids={conversation_id:conversationId,request_id:requestId,source_ref};
 const detail={...ids,stage:'GOVERNED_SHIFT_PLAN_CANDIDATE',
  execution_authorized:false,installation_authorized:false};
 events.get('reality:chat-request-started')({detail:ids});
 events.get('reality:chat-activity')({detail});
 assert.equal(calls.length,0);
 events.get('reality:chat-intake-saved')({detail:ids});
 events.get('reality:chat-activity')({detail:{...detail,source_ref:'wrong'}});
 assert.equal(calls.length,0);
 events.get('reality:chat-activity')({detail});
 events.get('reality:chat-activity')({detail});
 await new Promise(resolve=>setImmediate(resolve));
 assert.deepEqual(calls,[{url:'/api/reality/personal-chat-work',
  action:'INSPECT_VERIFIED_WORK',conversation_id:conversationId,request_id:requestId}]);
 assert.equal(shown.length,1);
 assert.equal(shown[0].type,'reality:open-shift-plan');
 assert.equal(shown[0].detail.duration_hours,4);
 assert.equal(shown[0].detail.execution_authorized,false);
});

function mountShiftRace({missingBinding=false,rejectStale=false}={}){
 const listeners=new Map(),elements=new Map(),reads=[],posts=[],renders=[];
 const element=tag=>({tag,hidden:false,disabled:false,value:'',style:{},children:[],events:{},
  setAttribute(){},scrollIntoView(){},insertBefore(node){this.append(node)},
  append(...nodes){for(const n of nodes){n.parentNode=this;this.children.push(n)}},
  replaceChildren(){this.children=[]},
  contains(node){return node===this||this.children.some(n=>n.contains(node))},
  addEventListener(name,fn){this.events[name]=fn}});
 for(const id of ['privateReady','realityChatComposer','realityChatConversation','realityChatShiftHome',
  'privateTranscript','privatePrompt'])elements.set(id,element('div'));
 const panel=elements.get('realityChatConversation'),composer=elements.get('realityChatComposer');
 panel.append(composer);composer.parentElement=panel;elements.get('privateReady').append(panel);
 class Event{constructor(type,{detail}={}){this.type=type;this.detail=detail}}
 let activeConversation=conversationId;
 const window={location:{pathname:'/chat'},realityActiveConversationId:()=>activeConversation,
  addEventListener(name,fn){if(!listeners.has(name))listeners.set(name,[]);listeners.get(name).push(fn)},
  dispatchEvent(e){if(e.type==='reality:open-shift-plan'&&e.detail)renders.push(e.detail.duration_hours);
   for(const fn of listeners.get(e.type)||[])fn(e)}};
 const response=data=>({ok:true,json:async()=>({ok:true,...data})});
 const shiftState={status:'OWNER_SCOPED_EMPLOYEE_SHIFT_READBACK',production_changed:false,
  shift_approval_does_not_authorize_installation:true,shifts:[]};
 const fingerprint='sha256:'+'c'.repeat(64);
 const draft=hours=>({version:'reality-eight-hour-employee-shift-draft-v1',
  status:'DRAFT_ONLY_NOT_SCHEDULED_OR_AUTHORIZED',read_only:true,owner_approval_created:false,
  job_started:false,production_changed:false,installation_authorized:false,
  expected_fingerprint:fingerprint,shift_duration_hours:hours,shift_duration_minutes:hours*60,
  slots:Array.from({length:8},(_,i)=>({sequence:i+1})),
  combined_employee_work_orders:{version:'reality-riley-taylor-combined-work-orders-v1',
   plan_fingerprint:fingerprint,operating_model:'ONE_OPENAI_MODEL_SWITCHES_EMPLOYEE_ROLE_CONTEXT',
   execution_started:false,installation_authorized:false,production_changed:false,task_count:1,
   tasks:[{source_ref:'https://github.com/maloney2323/Reality/issues/812',employees:['Riley','Taylor'],
    state:'READY_FOR_ONE_OWNER_SHIFT_AUTHORIZATION',title:'Read signed work source',
    owner_authorization_required:true,production_changed:false,installation_authorized:false}]}});
 const ctx={window,location:window.location,document:{getElementById:id=>elements.get(id),
  body:{dataset:{}},createElement:element},CustomEvent:Event,AbortSignal,
  MutationObserver:class{observe(){}},fetch:(url,o)=>{
   if(url.endsWith('/personal-chat-work')){
    const req=JSON.parse(o.body);
    assert.equal(req.action,'INSPECT_VERIFIED_WORK');
    return new Promise(resolve=>reads.push({id:req.request_id,answer:(ref,hours)=>resolve(response({
     request_id:req.request_id,source_ref:ref,status:'CHAT_WORK_SHIFT_PROPOSAL_READY',
     action_eligible:false,execution_started:false,execution_authorized:false,new_shift_started:false,
     installation_authorized:false,production_changed:false,shift_proposal:{duration_hours:hours,
      all_employees:false,installation_authorized:false,execution_authorized:false,production_changed:false},
     ...(!missingBinding?{shift_proposal_binding:{fixture_request_id:req.request_id}}:{})}))}));
   }
   if(o.method==='POST'){
    posts.push(JSON.parse(o.body));
    if(rejectStale)return Promise.resolve({ok:false,json:async()=>({
     ok:false,error:'CHAT_SHIFT_PROPOSAL_SUPERSEDED'})});
    return Promise.resolve(response({status:'SHIFT_DURABLY_AUTHORIZED',shift_id:conversationId,
     initial_authorization_recorded:true,installation_authorized:false,worker_dispatch_verified:false,production_changed:false}));
   }
   if(!url.includes('?hours='))return Promise.resolve(response(shiftState));
   const hours=Number(url.split('=').at(-1));
   return new Promise(resolve=>reads.push({hours,answer:()=>resolve(response({...shiftState,requested_shift_draft:draft(hours)}))}));
  }};
 // Same order as the page: card listens before the direct-work handoff.
 for(const name of ['reality-chat-employee-shift-card-v1.js','reality-chat-direct-work-handoff-v1.js'])
  runInNewContext(readFileSync(new URL('../'+name,import.meta.url),'utf8'),ctx);
 const tick=()=>new Promise(resolve=>setImmediate(resolve));
 const second='4b298123-3188-44ec-a75c-a51e201a8e5a';
 const secondarySource='supabase:reality_chat_messages:'+second;
 function send(id,ref){
  const detail={conversation_id:conversationId,request_id:id,source_ref:ref};
  window.dispatchEvent(new Event('reality:chat-request-started',{detail}));
  window.dispatchEvent(new Event('reality:chat-intake-saved',{detail}));
  window.dispatchEvent(new Event('reality:chat-activity',{detail:{...detail,stage:'GOVERNED_SHIFT_PLAN_CANDIDATE',
   execution_authorized:false,installation_authorized:false}}));
 }
 const card=elements.get('realityChatShiftHome').children[0];
 const buttons=card.children.at(-1).children;
 const submit=buttons[0];
 return {send,reads,posts,renders,submit,tick,second,secondarySource,
  info:()=>card.children[1].textContent,
  openWorkspacePlan(){window.dispatchEvent(new Event('reality:open-shift-plan'))},
  leave(){activeConversation='another-conversation'}};
}

test('latest saved shift proposal wins when the earlier inspection arrives last',async()=>{
 const t=mountShiftRace();
 t.send(requestId,source_ref);
 t.send(t.second,t.secondarySource);
 assert.equal(t.reads.length,2);
 t.reads[1].answer(t.secondarySource,6);
 await t.tick();t.reads[2].answer();await t.tick();
 assert.equal(t.submit.disabled,false);
 t.reads[0].answer(source_ref,4);await t.tick();
 assert.deepEqual(t.renders,[6]);
 assert.deepEqual(t.posts,[]);
 await t.submit.events.click();
 assert.equal(t.posts.length,1);
 assert.equal(t.posts[0].requested_hours,6);
 assert.equal(t.posts[0].action,"AUTHORIZE_CURRENT_CHAT_EMPLOYEE_SHIFT");
 assert.equal(t.posts[0].chat_proposal_binding.fixture_request_id,t.second);
});

test('new send retires the earlier draft before a delayed read or approval',async()=>{
 const t=mountShiftRace();
 t.send(requestId,source_ref);
 t.reads[0].answer(source_ref,4);await t.tick();
 assert.equal(t.reads[1].hours,4);
 t.send(t.second,t.secondarySource);
 t.reads[2].answer(t.secondarySource,6);await t.tick();
 await t.submit.events.click();assert.deepEqual(t.posts,[]);
 t.reads[1].answer();await t.tick();
 assert.deepEqual(t.renders,[4,6]);
 assert.equal(t.reads[3].hours,6);
 assert.equal(t.submit.hidden,true);
 t.reads[3].answer();await t.tick();
 assert.equal(t.submit.hidden,false);
 t.leave();await t.submit.events.click();assert.deepEqual(t.posts,[]);
});

test('a correction immediately disables a previously reviewable proposal',async()=>{
 const t=mountShiftRace();
 t.send(requestId,source_ref);
 t.reads[0].answer(source_ref,4);await t.tick();
 t.reads[1].answer();await t.tick();
 assert.equal(t.submit.disabled,false);
 t.send(t.second,t.secondarySource);
 assert.equal(t.submit.hidden,true);
 assert.equal(t.submit.disabled,true);
 await t.submit.events.click();assert.deepEqual(t.posts,[]);
});

test('the explicit workspace button still opens its own read-only shift planner',async()=>{
 const t=mountShiftRace();
 t.openWorkspacePlan();await t.tick();
 assert.equal(t.reads[0].hours,8);
 t.reads[0].answer();await t.tick();
 assert.equal(t.submit.hidden,false);
 assert.deepEqual(t.posts,[]);
 await t.submit.events.click();
 assert.equal(t.posts[0].action,'AUTHORIZE_EXACT_EMPLOYEE_SHIFT');
 assert.equal(Object.hasOwn(t.posts[0],'chat_proposal_binding'),false);
});

test('a Chat card without its saved-request attestation cannot fall back to manual approval',async()=>{
 const t=mountShiftRace({missingBinding:true});
 t.send(requestId,source_ref);
 t.reads[0].answer(source_ref,4);await t.tick();
 t.reads[1].answer();await t.tick();
 assert.equal(t.submit.hidden,true);
 await t.submit.events.click();
 assert.deepEqual(t.posts,[]);
});

test('cross-window supersession reported by the database retires the stale card without retry',async()=>{
 const t=mountShiftRace({rejectStale:true});
 t.send(requestId,source_ref);
 t.reads[0].answer(source_ref,4);await t.tick();
 t.reads[1].answer();await t.tick();
 await t.submit.events.click();
 assert.equal(t.posts.length,1);
 assert.equal(t.posts[0].action,'AUTHORIZE_CURRENT_CHAT_EMPLOYEE_SHIFT');
 assert.equal(t.submit.hidden,true);
 assert.match(t.info(),/No approval was recorded/);
 await t.submit.events.click();
 assert.equal(t.posts.length,1);
});
