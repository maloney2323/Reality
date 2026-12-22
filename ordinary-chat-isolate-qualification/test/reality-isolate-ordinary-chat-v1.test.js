import assert from 'node:assert/strict';
import test from 'node:test';
import {readFileSync} from 'node:fs';
import {Script} from 'node:vm';
import {ordinaryChatConsent,trialChatRoute} from '../src/reality-isolate-ordinary-chat-v1.js';
import {bindPpfOpenAiTrial,PPF_TRIAL_MODEL} from '../src/reality-isolate-ppf-openai-trial-v1.js';
const id=n=>'10000000-0000-4000-8000-'+String(n).padStart(12,'0');
const owner=id(1),conversation=id(2),request=id(3),lease=id(4),trialId=id(5),messageId=id(6);
const project='txqgqqievsttobujcsli',deployment='dpl_ExactFixture000';
const trial={owner,trial:trialId,attestation:'a'.repeat(64),deployment,key:'not-a-real-key'};
const db={project,url:'https://'+project+'.supabase.co',strictSecrets:true,secretKey:'fixture'};
const env={VERCEL_DEPLOYMENT_ID:deployment,VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,REALITY_ISOLATE_GITHUB_DISCOVERY:'1',REALITY_ISOLATE_ORDINARY_CHAT_REVIEW:'1'};
const session={user_id:owner,access_token:'head.'+Buffer.from(JSON.stringify({sub:owner,session_id:id(9)})).toString('base64url')+'.fixture'};
const text={conversation_id:conversation,request_id:request,message:'What do you think?'};
const args={method:'POST',owner,trial,query:{},body:text,isDiscovery:false};
const reply={status:'ORDINARY_CHAT_APPROVAL_REQUIRED',conversation_id:conversation,request_id:request,expires_at:'2030-01-01T00:00:00Z',
 fingerprint:'sha256:'+'e'.repeat(64),execution_authorized:false,installation_authorized:false,external_actions_authorized:false};

test('ordinary and explicit discovery stay separate; mutations and foreign owner fail closed',()=>{
 assert.equal(trialChatRoute(args),'ordinary');
 assert.equal(trialChatRoute({...args,body:{...text,discovery_question:{receipt_sha256:reply.fingerprint}},isDiscovery:true}),'selected');
 for(const patch of [{owner:id(12)},{query:{conversation_id:id(12)}},{body:{...text,goal_command:'SET_ACTIVE'}},
  {body:{...text,saved_work_advisory:true}},{body:{...text,discovery_question:null}},{isDiscovery:true}])
  assert.equal(trialChatRoute({...args,...patch}),'denied');
 assert.equal(trialChatRoute({...args,trial:null}),'unchanged');
});

test('authenticated approval preview is non-executing and excludes raw internal ids',async()=>{
 const data=await ordinaryChatConsent({env,session,trial,db,conversationId:conversation,requestId:request,action:'read',
  call:async(dbArg,fn,p)=>{assert.equal(dbArg,db);assert.equal(fn,'reality_isolate_ordinary_chat_consent_v1');
   assert.equal(p.p_action,'read');assert.equal(p.p_lease,null);assert.match(p.p_session_sha256,/^sha256:[a-f0-9]{64}$/);
   return {...reply,consent_id:id(8),lease_id:lease};
  }});
 assert.equal(data.status,'ORDINARY_CHAT_APPROVAL_REQUIRED');
 assert.equal(data.lease_id,undefined);assert.equal(data.execution_authorized,false);
});

test('ordinary Chat cannot use approval with a different owner, preview, fingerprint, or job authority',async()=>{
 const setup={env,session,trial,db,conversationId:conversation,requestId:request,action:'approve',fingerprint:reply.fingerprint};
 for(const patch of [{session:{...session,user_id:id(8)}},{env:{...env,VERCEL_ENV:'production'}},{db:{...db,strictSecrets:false}}])
  assert.equal(await ordinaryChatConsent({...setup,...patch,call:()=>assert.fail('Must not call ledger outside exact scope')}),null);
 for(const patch of [{fingerprint:'sha256:'+'f'.repeat(64)},{execution_authorized:true},{request_id:id(8)}])
  assert.equal(await ordinaryChatConsent({...setup,call:async()=>({...reply,status:'ORDINARY_CHAT_APPROVED',...patch})}),null);
});

const api='https://api.openai.com/v1/responses';
const payload={model:PPF_TRIAL_MODEL,input:[{role:'user',content:'Policy fixture'}],max_output_tokens:100};
test('unapproved ordinary transport does not call OpenAI or borrow discovery meter',async()=>{
 let seen=0;
 const transport=bindPpfOpenAiTrial({trial,db,owner,lane:'chat',ordinaryChat:{lease},fetchImpl:async(url,opt)=>{
  seen++;assert.equal(url,db.url+'/rest/v1/rpc/reality_isolate_ordinary_chat_meter_v1');
  const p=JSON.parse(opt.body);assert.equal(p.p_lease,lease);assert.equal(p.p_capability,undefined);
  return Response.json(null);
 }});
 await assert.rejects(()=>transport.fetchImpl(api,{method:'POST',body:JSON.stringify(payload)}),/CAP_OR_AUTHORITY_UNAVAILABLE/);
 assert.equal(seen,1);
 await assert.rejects(()=>transport.fetchImpl(api,{method:'POST',body:JSON.stringify({...payload,tools:[{type:'web_search'}]})}),/REQUEST_NOT_SUPPORTED/);
 assert.equal(seen,1);
});

test('approved ordinary transport counts and reserves before calling fake provider with storage disabled',async()=>{
 const seen=[];
 const transport=bindPpfOpenAiTrial({trial,db,owner,lane:'chat',ordinaryChat:{lease},makeId:()=>id(11),fetchImpl:async(url,opt)=>{
  const p=JSON.parse(opt.body);
  if(url.endsWith('_meter_v1')){
   seen.push(p.p_attempt?'reserve':'read');
   return Response.json({status:p.p_attempt?'TRIAL_CALL_RESERVED':'TOKEN_COUNT_ONLY',trial_id:trialId,
    attempt_id:p.p_attempt,request_sha256:p.p_request_sha256,reserved_microusd:3030,total_reserved_microusd:3030});
  }
  if(url.endsWith('/input_tokens')){seen.push('count');return Response.json({object:'response.input_tokens',input_tokens:100});}
  seen.push('fake response');assert.equal(p.store,false);assert.equal(p.tools,undefined);
  return Response.json({status:'completed'});
 }});
 assert.equal((await transport.fetchImpl(api,{method:'POST',body:JSON.stringify(payload)})).ok,true);
 assert.deepEqual(seen,['read','count','reserve','fake response']);
});

test('existing discovery transport still rejects an unstored-policy mismatch and calls only its original meter',async()=>{
 let called=0;
 const transport=bindPpfOpenAiTrial({trial,db,owner,lane:'chat',fetchImpl:async(url,opt)=>{
  called++;assert.equal(url,db.url+'/rest/v1/rpc/reality_isolate_reserve_ppf_openai_trial_v1');
  assert.equal(JSON.parse(opt.body).p_capability,trial.attestation);return Response.json(null);
 }});
 await assert.rejects(()=>transport.fetchImpl(api,{method:'POST',body:JSON.stringify(payload)}),/REQUEST_NOT_SUPPORTED/);
 assert.equal(called,0);
 await assert.rejects(()=>transport.fetchImpl(api,{method:'POST',body:JSON.stringify({...payload,store:false})}),/CAP_OR_AUTHORITY_UNAVAILABLE/);
 assert.equal(called,1);
});

test('app keeps the shared PPF answer path and two visible buttons; approval cannot issue a model request',()=>{
 const route=readFileSync(new URL('../api/reality/personal-chat.js',import.meta.url),'utf8');
 assert.ok(route.indexOf("const session=await authenticatedChatSession")<route.indexOf('req.query?.ordinary_chat_consent'));
 assert.match(route,/apiKey:key,model:process.env.REALITY_CHAT_OPENAI_MODEL/);
 assert.match(route,/\.\.\.\(ordinaryModel\?\?/);
 assert.match(route,/originSignal=Universe.receiveAuthenticatedOrigin/);
 assert.match(route,/finalSignal=universe.contribute/);
 const html=readFileSync(new URL('../reality-chat-simple.html',import.meta.url),'utf8');
 const ui=html.slice(html.indexOf('async function showOrdinaryChatConsent'),html.indexOf("$('composer').onsubmit"));
 assert.match(ui,/Ask Reality to answer this message/);
 const approval=ui.slice(ui.indexOf("appendButton('Approve this reply only'"));
 assert.match(approval,/json\(consentUrl/);
 assert.doesNotMatch(approval,/json\(API/);
 for(const m of html.matchAll(/<script(?:\s[^>]*)?>([\s\S]*?)<\/script>/g)){
  if(m[0].startsWith('<script>'))new Script(m[1]);
 }
});
