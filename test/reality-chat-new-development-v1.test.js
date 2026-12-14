import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {stripTypeScriptTypes} from 'node:module';
import {inspectSavedChatWork,authorizeSavedChatNewDevelopment}
 from '../src/reality-saved-chat-work-adapter-v1.js';
import {admitOwnerNewDevelopment,readOwnerNewDevelopment}
 from '../src/reality-chat-new-development-adapter-v1.js';
import {generateNextSignedChatDevelopmentDraft,runExactSavedChatDevelopmentWake}
 from '../src/reality-chat-new-development-worker-v1.js';
import {continueChatNewDevelopmentCandidate,runExactSavedChatCandidatePublishWake}
 from '../src/reality-chat-new-development-publisher-v1.js';

const owner='85eeae0b-2988-43c4-b20c-590fb51da70d';
const conversationId='a8c800f6-6848-492c-b6aa-e8deca0db3fe';
const requestId='3a2978fc-3188-44ec-a75c-a51e201a8e5a';
const messageId='71e01bbd-5a5a-4b8c-869f-247478e82ac1';
const source_ref='supabase:reality_chat_messages:'+messageId;
const workId='work:'+'d'.repeat(32);
const release='a'.repeat(40);
const session={user_id:owner,config:{url:'https://hvkfreoagbrphwghjajw.supabase.co'}};
const objective='Build a calendar widget in Reality chat';
const instructions='Reality, build a calendar widget in Reality chat.';
const messages=[{role:'user',request_id:requestId,source_ref,text:instructions}];
const modelIntent={kind:'WORK_REQUEST',work_target:'NEW',capability_id:'governed-chat-new-development',
 action_eligible:true,explicit_request:true,source_quote:instructions,
 objective};
const env={VERCEL_ENV:'preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'hvkfreoagbrphwghjajw',
 VERCEL_GIT_COMMIT_SHA:release,
 VERCEL_GIT_COMMIT_REF:'reality/chat-resilient-signed-response-20261114'};
const db={strictSecrets:true,url:session.config.url,
 project:env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF,secretKey:'x'.repeat(45)};

test('new explicit authenticated feature request does not get attached to previous repair or shift',async()=>{
 let oldQueueCalls=0;
 const x=await inspectSavedChatWork({
  session,conversationId,requestId,messages,
  classify:async()=>modelIntent,
  readNew:async()=>({status:'OWNER_CHAT_NEW_DEVELOPMENT_READBACK',
   owner_id:owner,conversation_id:conversationId,items:[]}),
  readBuild:async()=>{oldQueueCalls++;throw Error('DO_NOT_READ_OLD_ORIGINAL')},
  readWork:async()=>{throw Error('DO_NOT_READ_OLD_SHIFT')}
 });
 assert.equal(x.status,'CHAT_WORK_NEW_DEVELOPMENT_ELIGIBLE');
 assert.equal(x.action_eligible,true);
 assert.equal(x.original_work_id,null);
 assert.equal(x.capability_id,'governed-chat-new-development');
 assert.equal(x.new_shift_started,false);
 assert.equal(oldQueueCalls,0);
});
test('new development is idempotent on the same saved Chat request',async()=>{
 const x=await inspectSavedChatWork({
  session,conversationId,requestId,messages,classify:async()=>modelIntent,
  readNew:async()=>({status:'OWNER_CHAT_NEW_DEVELOPMENT_READBACK',
   owner_id:owner,conversation_id:conversationId,
   items:[{request_id:requestId,source_ref,original_work_id:workId,
    phase:'DRAFT_GENERATED'}]})
 });
 assert.equal(x.status,'CHAT_WORK_NEW_DEVELOPMENT_ALREADY_ADMITTED');
 assert.equal(x.original_work_id,workId);
 let admits=0;
 const second=await authorizeSavedChatNewDevelopment({
  session,conversationId,requestId,messages,
  inspect:async()=>x,
  admit:async()=>{admits++}
 });
 assert.equal(admits,0);
 assert.equal(second.original_work_id,workId);
 assert.equal(second.installation_authorized,false);
});
test('signed saved user source and service-only original admission are both required',async()=>{
 let count=0;
 const admission=await admitOwnerNewDevelopment({
  session,conversationId,requestId,messages,env,
  sourceQuote:instructions,expectedObjective:objective,dbFactory:()=>db,
  callRpc:async(_,name,args)=>{
   count++;assert.equal(name,'reality_admit_chat_new_development_v1');
   assert.equal(args.p_owner_id,owner);
   assert.equal(args.p_conversation_id,conversationId);
   assert.equal(args.p_request_id,requestId);
   assert.equal(args.p_message_id,messageId);
   assert.equal(args.p_quote,instructions);
   assert.equal(args.p_release_sha,release);
   return {
    status:'SIGNED_CHAT_NEW_DEVELOPMENT_ADMITTED',
    owner_id:owner,conversation_id:conversationId,request_id:requestId,
    message_id:messageId,source_ref,original_work_id:workId,
    development_phase:'QUEUED',execution_started:false,
    model_generated:false,installation_authorized:false,
    original_job_completed:false,production_changed:false,new_shift_started:false
   };
  }
 });
 assert.equal(count,1);
 assert.equal(admission.status,'CHAT_WORK_NEW_DEVELOPMENT_DURABLY_ADMITTED');
 assert.equal(admission.original_work_id,workId);
 assert.equal(admission.new_shift_started,false);
 assert.equal(admission.production_changed,false);
 assert.equal(admission.installation_authorized,false);
});
test('a model interpretation without an actual saved owner quote is never admission',async()=>{
 let count=0;
 await assert.rejects(()=>admitOwnerNewDevelopment({
  session,conversationId,requestId,messages,env,
  sourceQuote:'create an unrelated billing system',expectedObjective:objective,
  dbFactory:()=>{count++;return db}
 }),/CHAT_WORK_NEW_DEVELOPMENT_EXPLICIT_DIRECT_BUILD_INTENT_REQUIRED/);
 assert.equal(count,0);
 await assert.rejects(()=>admitOwnerNewDevelopment({
  session,conversationId,requestId,
  messages:[{...messages[0],role:'assistant'}],env,
  sourceQuote:instructions,expectedObjective:objective
 }),/CHAT_WORK_NEW_DEVELOPMENT_ONE_SIGNED_HUMAN_SOURCE_REQUIRED/);
});
test('readback rejects another owner or forged installation evidence',async()=>{
 const base={status:'OWNER_CHAT_NEW_DEVELOPMENT_READBACK',
 owner_id:owner,conversation_id:conversationId,items:[
 {request_id:requestId,message_id:messageId,source_ref,
  original_work_id:workId,phase:'DRAFT_GENERATED',
  installation_authorized:false,original_job_completed:false,
  production_changed:false,new_shift_started:false}],
 installation_authorized:false,original_job_completed:false,
 production_changed:false,new_shift_started:false};
 const valid=await readOwnerNewDevelopment({
  session,conversationId,env,dbFactory:()=>db,
  callRpc:async()=>base
 });
 assert.equal(valid.items[0].phase,'DRAFT_GENERATED');
 for(const corrupted of [
  {...base,owner_id:'7d736b3b-f43a-4acc-aad7-6a4890f2b48c'},
  {...base,items:[{...base.items[0],installation_authorized:true}]},
  {...base,items:[{...base.items[0],original_work_id:'fake'}]}
 ]){
  await assert.rejects(()=>readOwnerNewDevelopment({
   session,conversationId,env,dbFactory:()=>db,
   callRpc:async()=>corrupted
  }),/CHAT_WORK_NEW_DEVELOPMENT_OWNER_SOURCE_AND_DEVELOPMENT_READBACK_UNVERIFIED/);
 }
});
test('new development is not launched on ordinary questions',async()=>{
 let calls=0;
 const x=await inspectSavedChatWork({
  session,conversationId,requestId,messages:[
   {...messages[0],text:'Can you explain how calendars work?'}],
  classify:async()=>({kind:'CONVERSATION',capability_id:null,
   status:'CONVERSATION_ONLY',objective:'calendar explanation',
   action_eligible:false}),
  readNew:async()=>{calls++}
 });
 assert.equal(x.status,'CHAT_WORK_CONVERSATION_ONLY');
 assert.equal(x.action_eligible,false);
 assert.equal(calls,0);
});
test('new development code generator cannot claim without signed model/preview service',async()=>{
 let claims=0;
 for(const unsafe of [
  {...env,VERCEL_ENV:'production'},
  {...env,REALITY_STANDALONE_OPENAI_API_KEY:'short'},
  {...env,VERCEL_GIT_COMMIT_SHA:'invalid'}
 ]){
  const result=await generateNextSignedChatDevelopmentDraft({
   db,env:unsafe,callRpc:async()=>{claims++}
  });
  assert.equal(result.model_generated,false);
  assert.equal(result.installation_authorized,false);
  assert.equal(result.production_changed,false);
 }
 assert.equal(claims,0);
});
for(const exact of [false,true])test(exact?
 'the existing builder executes an ordinary exact saved Chat wake and returns one durable draft':
 'signed developer can draft a bounded real source change using frozen Git readbacks',async()=>{
 const cap='GENERATE_EXACT_SIGNED_SAVED_CHAT_DEVELOPMENT_DRAFT';
 const id=n=>'11111111-2222-4333-8444-'+String(n).padStart(12,'0');
 const event=id(31),run=id(32),lease=id(33),shift=id(34);
 const delivery={kind:'RESUME',event_id:event,owner_id:owner,shift_id:shift,release_sha:release};
 const claim={status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',event_id:event,shift_id:shift,worker_run_id:run,
  original_work_id:workId,source_ref,execution_authorized:false,original_job_completed:false,production_changed:false};
 const witness={status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:run,
  shift_id:shift,release_sha:release,release_activated:false};
 const sourceText='// Real module source\nexport function calendarWidget() { return \'old calendar\'; }\n'+
  'export function existingDate(){return new Date(0);}\n';
 const bytes=Buffer.from(sourceText);
 const blob=createHash('sha1').update('blob '+bytes.length+'\0').update(bytes).digest('hex');
 const tree='b'.repeat(40),path='src/reality-calendar-widget-v1.js';
 const original={status:'SIGNED_NEW_DEVELOPMENT_SOURCE_LEASED',
  message_id:messageId,request_id:requestId,owner_id:owner,conversation_id:conversationId,
  claim_id:'0f4c6960-73a4-442b-8843-b35201c424b2',
  original_work_id:workId,source_ref,
  message_sha256:'c'.repeat(64),release_sha:release,
  claim_expires_at:'2099-01-01T00:00:00Z',
  objective,original_instruction:instructions,
  installation_authorized:false,original_job_completed:false,
  production_changed:false,new_shift_started:false};
 let modelCalls=0,stored=0;
 const responses=[
  {id:'resp_targetFirst123',status:'completed',output_text:JSON.stringify({
   path,reason:'Calendar source is the right file'})},
  {id:'resp_patchNext123',status:'completed',output_text:JSON.stringify({
   find:"export function calendarWidget() { return 'old calendar'; }",
   replace:"export function calendarWidget() { return 'new calendar'; }",
   reason:'Update the existing widget in an isolated source candidate'})}
 ];
 const fetchImpl=async(url,opt)=>{
  if(url.endsWith('/git/commits/'+release))return new Response(JSON.stringify({
   sha:release,tree:{sha:tree}}),{status:200});
  if(url.includes('/git/trees/'+tree))return new Response(JSON.stringify({
   sha:tree,truncated:false,tree:[{path,type:'blob',sha:blob,size:bytes.length}]
  }),{status:200});
  if(url.includes('/contents/'+path+'?ref='+release))return new Response(JSON.stringify({
   path,encoding:'base64',sha:blob,size:bytes.length,
   content:bytes.toString('base64')
  }),{status:200});
  if(url==='https://api.openai.com/v1/responses'){
   const r=responses[modelCalls++];
   assert(r);assert.equal(opt.method,'POST');
   assert.equal(JSON.parse(opt.body).tool_choice,'none');
   return new Response(JSON.stringify(r),{status:200});
  }
  throw Error('UNEXPECTED_SOURCE_REQUEST:'+url);
 };
 const sequence=[];
 const callRpc=async(_db,name,args)=>{
  sequence.push(name);
  if(name===(exact?'reality_claim_exact_saved_chat_development_v1':'reality_claim_chat_new_development_release_v2')){
   assert.deepEqual(args,exact?{p_event:event,p_run:run,p_lease:lease,p_sha:release}:{p_release_sha:release});
   assert.equal(modelCalls,0);
   return exact?{...original,wake_event_id:event}:original;
  }
  if(exact&&name==='reality_ack_exact_saved_chat_development_v1'){
   assert.deepEqual(args,{p_event:event,p_run:run,p_lease:lease,p_sha:release,p_candidate_sha256:'sha256:'+'d'.repeat(64)});
   assert.equal(stored,1);
   return {status:'EXACT_SAVED_CHAT_DEVELOPMENT_DRAFT_REOBSERVED',owner_id:owner,shift_id:shift,wake_event_id:event,
    original_work_id:workId,candidate_sha256:'sha256:'+'d'.repeat(64),durable_chat_goal_receipt_reobserved:true,
    independent_ci_verified:false,execution_authorized:false,installation_authorized:false,
    original_job_completed:false,replay_authorized:false,production_changed:false};
  }
  if(name==='reality_record_chat_new_development_draft_v1'){
   stored++;assert.equal(args.p_target_path,path);
   assert.equal(args.p_source_blob_sha,blob);
   assert.equal(args.p_original_work_id,workId);
   assert.match(args.p_replace,/new calendar/);
   return {status:'SIGNED_NEW_DEVELOPMENT_MODEL_DRAFT_RECORDED',
    original_work_id:workId,message_id:messageId,
    candidate_sha256:'sha256:'+'d'.repeat(64),
    model_generated:true,independent_ci_verified:false,
    installation_authorized:false,original_job_completed:false,
    production_changed:false,new_shift_started:false};
  }
  throw Error('NO_OTHER_DB_WRITES:'+name);
 };
 const input={db,env:{...env,REALITY_STANDALONE_OPENAI_API_KEY:'sk-test-key-isolated-123456789012345',
   REALITY_OPENAI_MODEL:'gpt-5.4',...(exact?{REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
    REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:cap}:{})},fetchImpl,callRpc};
 if(exact){
  assert.equal((await generateNextSignedChatDevelopmentDraft(input)).status,'EXACT_SIGNED_SAVED_CHAT_DEVELOPMENT_WAKE_REQUIRED');
  const wrong=await runExactSavedChatDevelopmentWake({...input,delivery,claim:{...claim,event_id:id(35)},release:witness,runId:run,leaseId:lease});
  assert.equal(wrong.status,'EXACT_SIGNED_SAVED_CHAT_DEVELOPMENT_WAKE_UNVERIFIED_NO_REPLAY');
  assert.equal(sequence.length,0);
 }
 const actual=exact?await runExactSavedChatDevelopmentWake({...input,delivery,claim,release:witness,runId:run,leaseId:lease}):
  await generateNextSignedChatDevelopmentDraft(input);
 assert.equal(actual.status,exact?'EXACT_SAVED_CHAT_DEVELOPMENT_DRAFT_REOBSERVED':'CHAT_NEW_DEVELOPMENT_CODE_DRAFT_GENERATED');
 assert.equal(actual.original_work_id,workId);
 if(exact){
  assert.equal(actual.durable_chat_goal_receipt_reobserved,true);
  assert.deepEqual(sequence,['reality_claim_exact_saved_chat_development_v1','reality_record_chat_new_development_draft_v1',
   'reality_ack_exact_saved_chat_development_v1']);
 }else assert.equal(actual.model_generated,true);
 assert.equal(actual.independent_ci_verified,false);
 assert.equal(actual.installation_authorized,false);
 assert.equal(modelCalls,2);
 assert.equal(stored,1);
});
test('signed GitHub candidate publisher checks release, service key, safe provider receipt',async()=>{
 const receipt={status:'NEW_CHAT_DEVELOPMENT_PROVIDER_CANDIDATE_STAGED',
  original_work_id:workId,
  artifact_commit_sha:'c'.repeat(40),
  pr_url:'https://github.com/maloney2323/Reality/pull/350',
  source_installed:false,installation_authorized:false,
  original_job_completed:false,production_changed:false,
  new_shift_started:false,feature_acceptance_verified:false,
  independent_ci_verified:false,model_generated:true};
 let calls=0;
 const actual=await continueChatNewDevelopmentCandidate({
  db,env,fetchImpl:async(url,opt)=>{
   calls++;assert.equal(url,db.url+'/functions/v1/reality-chat-new-development-broker-v1');
   assert.equal(opt.headers.authorization,'Bearer '+db.secretKey);
   assert.equal(JSON.parse(opt.body).base_sha,release);
   assert.equal(JSON.parse(opt.body).base_branch,env.VERCEL_GIT_COMMIT_REF);
   return new Response(JSON.stringify(receipt),{status:200});
  }
 });
 assert.equal(calls,1);
 assert.equal(actual.status,receipt.status);
 assert.equal(actual.artifact_commit_sha,receipt.artifact_commit_sha);
 assert.equal(actual.installation_authorized,false);
 assert.equal(actual.source_installed,false);
});
test('new model code never runs or installs in broker/CI, and signed wake owns generation',()=>{
 const get=path=>readFileSync(new URL('../'+path,import.meta.url),'utf8');
 const sql=get('supabase/migrations/20261115010000_chat_new_development_admission_v1.sql');
 const worker=get('api/reality/governed-employee-shift-worker.js');
 const edge=get('supabase/functions/reality-chat-new-development-broker-v1/index.ts');
 const ci=get('test/ci/reality-chat-new-development-syntax-proof-v1.mjs');
 const workflow=get('.github/workflows/reality-chat-new-development-candidate-v1.yml');
 const index=get('index.html');
 const api=get('api/reality/personal-chat-work.js');
 assert.match(sql,/current_user<>'service_role'/);
 assert.match(sql,/public\.reality_chat_messages/);
 assert.match(sql,/development IS NULL/);
 // The thin worker must not invoke the unscoped shift-wide adapters.
 assert.match(worker,/claim:canonicalWakeClaim,delivery:governedWakeScope/);
 assert.match(worker,/release:witness\.signedWorkerDurableReleaseWake,runId:actualWorkerRunId,leaseId:governedWakeClaimId/);
 assert.match(worker,/runExactSavedChatDevelopmentWake\(chatAction\)/);
 assert.match(worker,/runExactSavedChatCandidatePublishWake\(chatAction\)/);
 assert.doesNotMatch(worker,/\b(?:generateNextSignedChatDevelopmentDraft|continueChatNewDevelopmentCandidate)\(/);
 assert.match(edge,/REALITY_GITHUB_BROKER_TOKEN/);
 assert.match(edge,/evidence\/reality-chat-development/);
 assert.match(edge,/feature_acceptance_verified:false/);
 assert.doesNotMatch(edge,/reality_owner_approve_general_original_install_v1/);
 assert.match(ci,/--check/);
 assert.match(ci,/model_code_executed:false/);
 assert.match(workflow,/persist-credentials: false/);
 assert.match(index,/ADMIT_SIGNED_NEW_DEVELOPMENT/);
 assert.match(api,/authorizeSavedChatNewDevelopment/);
 assert.doesNotMatch(api,/installation_authorized:true/);
});


test('exact saved Chat publication returns a staged artifact only from its own signed wake',async()=>{
 const id=n=>'11111111-2222-4333-8444-'+String(n).padStart(12,'0');
 const event=id(41),runId=id(42),leaseId=id(43),shift=id(44),commit='c'.repeat(40);
 const penv={...env,REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'PUBLISH_EXACT_SIGNED_SAVED_CHAT_DEVELOPMENT_CANDIDATE'};
 const flags={source_installed:false,installation_authorized:false,original_job_completed:false,production_changed:false,
  new_shift_started:false,feature_acceptance_verified:false,independent_ci_verified:false};
 const delivery={kind:'RESUME',event_id:event,owner_id:owner,shift_id:shift,release_sha:release};
 const claim={status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',event_id:event,shift_id:shift,worker_run_id:runId,
  original_work_id:workId,execution_authorized:false,original_job_completed:false,production_changed:false};
 const witness={status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:runId,
  shift_id:shift,release_sha:release,release_activated:false};
 const seen=[];
 const input={db,env:penv,delivery,claim,release:witness,runId,leaseId,
  fetchImpl:async(_url,req)=>{
   seen.push('broker');
   assert.deepEqual(JSON.parse(req.body),{
    action:'stage_or_verify_exact_saved_chat_development',base_branch:penv.VERCEL_GIT_COMMIT_REF,base_sha:release,
    event_id:event,worker_run_id:runId,lease_id:leaseId});
   return {ok:true,json:async()=>({...flags,status:'NEW_CHAT_DEVELOPMENT_PROVIDER_CANDIDATE_STAGED',
    original_work_id:workId,artifact_commit_sha:commit})};
  },
  call:async(_db,rpc,args)=>{
   seen.push(rpc);
   assert.deepEqual(args,{p_event:event,p_run:runId,p_lease:leaseId,p_sha:release,p_artifact_commit_sha:commit});
   return {...flags,status:'EXACT_SAVED_CHAT_CANDIDATE_STAGE_REOBSERVED',owner_id:owner,
    original_work_id:workId,wake_event_id:event,artifact_commit_sha:commit,durable_chat_goal_receipt_reobserved:true,
    execution_authorized:false,replay_authorized:false};
  }};
 const disabled=await continueChatNewDevelopmentCandidate({db,env:penv,fetchImpl:input.fetchImpl});
 assert.equal(disabled.status,'CHAT_NEW_DEV_EXACT_PUBLICATION_WAKE_UNVERIFIED');
 const deny=await runExactSavedChatCandidatePublishWake({...input,release:{...witness,release_sha:commit}});
 assert.equal(deny.status,'EXACT_SAVED_CHAT_PUBLICATION_UNVERIFIED_NO_REPLAY');
 assert.deepEqual(seen,[]);
 const pass=await runExactSavedChatCandidatePublishWake(input);
 assert.equal(pass.status,'EXACT_SAVED_CHAT_CANDIDATE_STAGE_REOBSERVED');
 assert.equal(pass.installation_authorized,false);
 assert.equal(pass.independent_ci_verified,false);
 assert.deepEqual(seen,['broker','reality_ack_exact_saved_chat_candidate_staged_v1']);
});

test('exact publication broker never falls back to the global candidate selector',async()=>{
 const source=readFileSync(new URL('../supabase/functions/reality-chat-new-development-broker-v1/index.ts',import.meta.url),'utf8');
 let handler;
 const id=n=>'11111111-2222-4333-8444-'+String(n).padStart(12,'0');
 const calls=[];
 const Deno={serve:x=>{handler=x;},env:{get:k=>k==='SUPABASE_URL'?db.url:k==='REALITY_GITHUB_BROKER_TOKEN'?'x'.repeat(32):undefined}};
 const http=async(url,request)=>{
  calls.push(String(url));
  assert(String(url).endsWith('/reality_read_exact_saved_chat_publish_candidate_v1'));
  assert.deepEqual(JSON.parse(request.body),{p_event:id(51),p_run:id(52),p_lease:id(53),p_sha:release});
  return {ok:true,json:async()=>({status:'NO_EXACT_SAVED_CHAT_PUBLICATION_SCOPE'})};
 };
 new Function('Deno','fetch',stripTypeScriptTypes(source))(Deno,http);
 const send=body=>handler(new Request('https://fixture.invalid/',{method:'POST',
  headers:{'content-type':'application/json',apikey:db.secretKey,authorization:'Bearer '+db.secretKey},body:JSON.stringify(body)}));
 const body={action:'stage_or_verify_exact_saved_chat_development',base_branch:env.VERCEL_GIT_COMMIT_REF,base_sha:release,
  event_id:id(51),worker_run_id:id(52),lease_id:id(53)};
 const denied=await send({...body,lease_id:'wrong'});
 assert.equal(denied.status,400);
 assert.deepEqual(calls,[]);
 const empty=await send(body);
 assert.equal((await empty.json()).status,'NO_EXACT_SAVED_CHAT_PUBLICATION_SCOPE');
 assert.equal(calls.length,1);
});

test('exact saved Chat CI return leaves installation and full-goal acceptance unproven',async()=>{
 const id=n=>'11111111-2222-4333-8444-'+String(n).padStart(12,'0');
 const event=id(61),runId=id(62),leaseId=id(63),shift=id(64),commit='d'.repeat(40);
 const penv={...env,REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI'};
 const delivery={kind:'RESUME',event_id:event,owner_id:owner,shift_id:shift,release_sha:release};
 const claim={status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',event_id:event,shift_id:shift,worker_run_id:runId,
  original_work_id:workId,execution_authorized:false,original_job_completed:false,production_changed:false};
 const witness={status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:runId,
  shift_id:shift,release_sha:release,release_activated:false};
 const good={status:'CHAT_DEVELOPMENT_INDEPENDENT_SOURCE_SYNTAX_CI_VERIFIED',original_work_id:workId,
  artifact_commit_sha:commit,ci_run_id:12222,ci_scope:'SYNTAX_AND_SOURCE_IDENTITY_ONLY',independent_ci_verified:true,
  verification_event_id:event,owner_id:owner,durable_chat_goal_receipt_reobserved:true,
  source_installed:false,installation_authorized:false,original_job_completed:false,production_changed:false,
  new_shift_started:false,feature_acceptance_verified:false,execution_authorized:false,replay_authorized:false};
 const run=receipt=>runExactSavedChatCandidatePublishWake({db,env:penv,delivery,claim,release:witness,runId,leaseId,
  fetchImpl:async(_url,req)=>{
   assert.deepEqual(JSON.parse(req.body),{action:'verify_exact_saved_chat_candidate_ci',base_branch:penv.VERCEL_GIT_COMMIT_REF,
    base_sha:release,event_id:event,worker_run_id:runId,lease_id:leaseId});
   return {ok:true,json:async()=>receipt};
  },
  call:async()=>assert.fail('Verifier records its own result; do not call the publication acknowledgement')});
 const observed=await run(good);
 assert.equal(observed.status,good.status);
 assert.equal(observed.wake_event_id,event);
 assert.equal(observed.installation_authorized,false);
 assert.equal(observed.feature_acceptance_verified,false);
 for(const drift of [{verification_event_id:id(99)},{owner_id:id(99)},{replay_authorized:true},{ci_scope:'FULL_GOAL'},
  {installation_authorized:true},{status:'NEW_CHAT_DEVELOPMENT_PROVIDER_CANDIDATE_STAGED'}]){
  assert.equal((await run({...good,...drift})).status,'EXACT_SAVED_CHAT_CANDIDATE_CI_UNVERIFIED_NO_REPLAY');
 }
});
