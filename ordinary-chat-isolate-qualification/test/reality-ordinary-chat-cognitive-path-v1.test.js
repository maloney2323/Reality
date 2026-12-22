import assert from 'node:assert/strict';
import test from 'node:test';
import {generateProportionalReadOnlyReply} from '../src/reality-chat-proportional-readonly-v1.js';
import {Universe} from '../src/reality-universe-interface-v1.js';
import {createContinuitySpine} from '../src/reality-continuity-spine-v2.0.js';
import {bindPpfOpenAiTrial,PPF_TRIAL_MODEL} from '../src/reality-isolate-ppf-openai-trial-v1.js';

test('ordinary signed-in Chat carries the exact origin and existing context through the real cognitive path without provider tools',async()=>{
 const id=n=>'10000000-0000-4000-8000-'+String(n).padStart(12,'0');
 const ownerId=id(1),conversationId=id(2),requestId=id(3),lease=id(4),trialId=id(5);
 const sourceRef='supabase:reality_chat_messages:'+id(6);
 const worldlineId='personal:chat:'+'a'.repeat(64);
 const project='txqgqqievsttobujcsli',db={project,url:'https://'+project+'.supabase.co',strictSecrets:true,secretKey:'fixture'};
 const trial={owner:ownerId,trial:trialId,deployment:'dpl_OrdinaryFixture',key:'fake'};
 const actions=[];
 const model=bindPpfOpenAiTrial({trial,db,owner:ownerId,lane:'chat',ordinaryChat:{lease},makeId:()=>id(10),fetchImpl:async(url,opt)=>{
  const p=JSON.parse(opt.body);
  if(url.endsWith('_meter_v1')){
   actions.push(p.p_attempt?'reserve':'read');
   const cost=Math.ceil((55*120+248*p.p_max_output_tokens)/10);
   return Response.json({status:p.p_attempt?'TRIAL_CALL_RESERVED':'TOKEN_COUNT_ONLY',trial_id:trialId,
    attempt_id:p.p_attempt,request_sha256:p.p_request_sha256,reserved_microusd:cost,total_reserved_microusd:cost});
  }
  if(url.endsWith('/input_tokens')){actions.push('count');return Response.json({object:'response.input_tokens',input_tokens:120});}
  actions.push('fake model');
  assert.equal(p.store,false);assert.equal(p.tools,undefined);assert.match(JSON.stringify(p.input),/approach this decision/);
  const answer='Compare the likely costs and make the assumptions explicit.';
  return Response.json({model:PPF_TRIAL_MODEL,id:'resp_ordinary_chat_fixture',status:'completed',
   output_text:p.text?JSON.stringify({sections:[{text:answer,assertions:[]}]}):answer});
 }});
 const message='How would you approach this decision?',observedAt='2026-12-22T18:00:00Z';
 const originSignal=Universe.receiveAuthenticatedOrigin({message,requestId,sourceRef,observedAt});
 const r=await generateProportionalReadOnlyReply({message,conversationId,requestId,ownerId,sourceRef,worldlineId,originSignal,
  integratedClaimReview:true,publicResearchEnabled:false,publicResearchAvailable:false,
  ownerContext:{sourceStatus:{past:'VERIFIED_IN_FIXTURE'}},...model});
 assert.equal(r.answer,'Compare the likely costs and make the assumptions explicit.');
 assert.equal(r.execution_authorized,false);assert.equal(r.installation_authorized,false);
 const spine=createContinuitySpine({continuityRootId:worldlineId,worldlineId,subjectId:ownerId});
 const u=Universe.forConversation({rootId:spine.continuity_root_id,worldlineId:spine.worldline_id,worldId:worldlineId});
 assert.ok(u.contribute({message,answer:r.answer,requestId,sourceRef,originSignal}));
 assert.deepEqual(actions,['read','count','reserve','fake model']);
});
