import test from 'node:test';
import assert from 'node:assert/strict';
import {validateChatWorkIntent,classifyChatWorkIntent,classifyChatWorkWithCurrentModel} from '../src/reality-chat-work-intent-v1.js';

const capabilities=[
 {id:'governed-original-discovery',description:'Existing development work'},
 {id:'owner-employee-shift-briefing',description:'Existing shift status'},
];
test('natural explicit request maps only to an actually registered executor, without granting execution',async()=>{
 const message='Reality, please continue my existing repair job.';
 const x=await classifyChatWorkIntent({message,registeredCapabilities:capabilities,
  provider:async()=>({kind:'WORK_REQUEST',capability_id:'governed-original-discovery',
   explicit_request:true,quote:'please continue my existing repair job',objective:'Continue repair'})});
 assert.equal(x.capability_id,'governed-original-discovery');
 assert.equal(x.action_eligible,true);
});
test('hypothetical discussion and past instructions do not authorize real work',()=>{
 const x=validateChatWorkIntent({message:'Could Reality possibly do this someday?',
  registeredCapabilities:capabilities,interpretation:{
   kind:'CONVERSATION',capability_id:'governed-original-discovery',
   explicit_request:false,quote:'Could Reality possibly do this someday',
   objective:'Discuss possibility'}});
 assert.equal(x.action_eligible,false);
});
test('model cannot invent a quote from earlier turns to authorize an existing job',()=>{
 const x=validateChatWorkIntent({message:'That is interesting.',
  registeredCapabilities:capabilities,interpretation:{
   kind:'WORK_REQUEST',capability_id:'governed-original-discovery',
   explicit_request:true,quote:'continue the previous original job',objective:'Continue'}});
 assert.equal(x.status,'INTENT_SOURCE_QUOTE_UNVERIFIED');
 assert.equal(x.action_eligible,false);
});
test('missing website editing adapter is a declared capability gap, not development work',()=>{
 const message='Change the headline on my homepage to Welcome.';
 const x=validateChatWorkIntent({message,registeredCapabilities:capabilities,
  interpretation:{kind:'WORK_REQUEST',capability_id:'',
   explicit_request:true,quote:'Change the headline on my homepage',objective:'Change headline'}});
 assert.equal(x.status,'CAPABILITY_ADAPTER_NOT_REGISTERED');
 assert.equal(x.capability_id,null);
 assert.equal(x.action_eligible,false);
});
test('unregistered adapter chosen by a model cannot dispatch external work',()=>{
 const x=validateChatWorkIntent({message:'Please transfer money now.',
  registeredCapabilities:capabilities,interpretation:{
   kind:'WORK_REQUEST',capability_id:'transfer-money',explicit_request:true,
   quote:'Please transfer money now',objective:'Transfer funds'}});
 assert.equal(x.action_eligible,false);
 assert.equal(x.capability_id,null);
});
test('model transport failure cannot authorize action',async()=>{
 await assert.rejects(()=>classifyChatWorkIntent({
  message:'Please fix the site',registeredCapabilities:capabilities,
  provider:async()=>{throw Error('CONNECTION_LOST');}
 }),/CONNECTION_LOST/);
});

test('whole-turn semantic scope is required and cannot conflict with routing or hide an unread tail',()=>{
 const shift='governed-existing-shift-continuation';
 const installed=[...capabilities,{id:shift},{id:'governed-chat-new-development'}];
 const message='Use our approved maintenance coverage to pick up the open obligation.';
 const intent={kind:'WORK_REQUEST',capability_id:shift,explicit_request:true,
  quote:message,objective:'Resume existing work',continuation_scope:'EXISTING_SHIFT_ONLY'};
 assert.equal(validateChatWorkIntent({message,registeredCapabilities:installed,interpretation:intent}).action_eligible,true);
 for(const [text,x] of [
  [message,{...intent,continuation_scope:undefined}],
  [message,{...intent,continuation_scope:'MIXED_OR_UNCLEAR'}],
  [message,{...intent,capability_id:'governed-chat-new-development'}],
  [message+' '.repeat(6000)+'Separate operational effect.',intent],
 ]){
  const r=validateChatWorkIntent({message:text,registeredCapabilities:installed,interpretation:x});
  assert.equal(r.status,'INTENT_CONTINUATION_SCOPE_UNVERIFIED');
  assert.equal(r.action_eligible,false);
 }
});

test('a separate whole-turn review vetoes a plausible continuation mislabel without changing permissions',async()=>{
 const shift='governed-existing-shift-continuation';
 const installed=[{id:shift},{id:'governed-chat-new-development'}];
 const resume='Pick up the existing shift.';
 const release='Also put the repaired version in front of all our live customers.';
 const mixed=resume+' '+release;
 const provider=async()=>({kind:'WORK_REQUEST',capability_id:shift,explicit_request:true,
  quote:'Pick up the existing shift',objective:'Resume and release to customers',
  continuation_scope:'EXISTING_SHIFT_ONLY'});
 const review=effects=>({coverage:'COMPLETE',requested_effects:effects});
 const shiftEffect={effect:'RESUME_AUTHORIZED_SHIFT',quote:resume};
 const positive=await classifyChatWorkIntent({message:resume,registeredCapabilities:installed,
  provider,reviewScope:async input=>{
   assert.deepEqual(input,{message:resume,priorTurns:[]});
   return review([shiftEffect]);
  }});
 assert.equal(positive.continuation_scope_review,'FULL_TURN_AGREED');
 assert.equal(positive.action_eligible,true);
 const r=await classifyChatWorkIntent({message:mixed,registeredCapabilities:installed,
  provider,reviewScope:async ({message})=>{
   assert.equal(message,mixed);
   return review([shiftEffect,{effect:'REQUEST_SEPARATE_EFFECT',quote:release}]);
  }});
 assert.equal(r.action_eligible,false);
 assert.equal(r.status,'INTENT_CONTINUATION_REVIEW_UNVERIFIED');
 for(const reviewScope of [async()=>review([{...shiftEffect,quote:'invented'}]),async()=>null]){
  assert.equal((await classifyChatWorkIntent({message:resume,registeredCapabilities:installed,provider,reviewScope})).action_eligible,false);
 }
});

test('provider route schema binds shift scope to the registered continuation capability',async()=>{
 const shift='governed-existing-shift-continuation';
 const engineering='governed-original-engineering';
 const installed=[{id:shift},{id:engineering}];
 const message='Prepare the change for the already tracked task.';
 const payload={kind:'WORK_REQUEST',explicit_request:true,quote:message,objective:'Prepare change',
  work_target:'EXISTING',prior_source_ref:''};
 const invoke=route=>classifyChatWorkWithCurrentModel({message,registeredCapabilities:installed,
  env:{OPENAI_API_KEY:'synthetic-test-key'},fetchImpl:async (_url,req)=>{
   const schema=JSON.parse(req.body).text.format.schema;
   assert.ok(schema.required.includes('route'));
   assert.equal(schema.properties.capability_id,undefined);
   assert.deepEqual(Object.fromEntries(schema.properties.route.anyOf.map(v=>[
    v.properties.continuation_scope.enum[0],v.properties.capability_id.enum
   ])),{EXISTING_SHIFT_ONLY:[shift],NO_SHIFT_CONTINUATION:['',engineering],MIXED_OR_UNCLEAR:['']});
   return {ok:true,json:async()=>({status:'completed',output_text:JSON.stringify({...payload,route})})};
  }});
 const good=await invoke({capability_id:engineering,continuation_scope:'NO_SHIFT_CONTINUATION'});
 assert.deepEqual(good,{...payload,capability_id:engineering,continuation_scope:'NO_SHIFT_CONTINUATION'});
 const validate=interpretation=>validateChatWorkIntent({message,registeredCapabilities:installed,interpretation});
 assert.equal(validate(good).action_eligible,true);
 for(const route of [undefined,{capability_id:engineering,continuation_scope:'EXISTING_SHIFT_ONLY'},
  {capability_id:'',continuation_scope:'MIXED_OR_UNCLEAR'}]){
  assert.equal(validate(await invoke(route)).action_eligible,false);
 }
});
