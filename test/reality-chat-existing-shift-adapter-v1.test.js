import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {CHAT_WORK_CAPABILITIES,
 continueSignedExistingEmployeeShift,readSignedExistingShiftWakeStatus,
 processSignedSavedChatWork,recoverSignedExistingShiftIntent}
 from '../src/reality-saved-chat-work-adapter-v1.js';

const owner='85eeae0b-2988-43c4-b20c-590fb51da70d';
const conversationId='a8c800f6-6848-492c-b6aa-e8deca0db3fe';
const requestId='3a2978fc-3188-44ec-a75c-a51e201a8e5a';
const messageId='71e01bbd-5a5a-4b8c-869f-247478e82ac1';
const sourceRef='supabase:reality_chat_messages:'+messageId;
const shiftId='ee80b4d8-0546-4269-9cfc-7bf6cb2b97ce';
const url='https://hvkfreoagbrphwghjajw.supabase.co';
const session={user_id:owner,config:{url}};
const env={VERCEL_ENV:'preview',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'hvkfreoagbrphwghjajw'};
const db={strictSecrets:true,project:env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF,url};
const message='Reality, continue the existing authorized shift.';
const args={session,conversationId,requestId,
 messages:[{request_id:requestId,role:'user',source_ref:sourceRef,text:message}]};
const classifiedIntent={
 status:'CHAT_WORK_EXISTING_SHIFT_INTENT_CANDIDATE',intent_kind:'WORK_REQUEST',
 capability_id:'governed-existing-shift-continuation',continuation_scope:'EXISTING_SHIFT_ONLY',continuation_scope_review:'FULL_TURN_AGREED',explicit_request:true,action_eligible:true,
 request_id:requestId,source_ref:sourceRef,source_quote:message,
 installation_authorized:false,production_changed:false
};
const verifiedReceipt=(status='CHAT_EXISTING_SHIFT_WAKE_ENQUEUED')=>({
 status,owner_id:owner,shift_id:shiftId,request_id:requestId,
 source_ref:sourceRef,network_request_id:19625,
 installation_authorized:false,production_changed:false,
 original_job_completed:false,new_shift_started:false,
 worker_execution_verified:false
});

test('signed existing-shift Chat continuation is a registered adapter and requires explicit command',()=>{
 assert.ok(CHAT_WORK_CAPABILITIES.some(x=>
  x.id==='governed-existing-shift-continuation'&&
  x.authorizes_installation===false));

});
test('qualified signed turn selects the existing service-only route without new shift',async()=>{
 const calls=[];
 const result=await continueSignedExistingEmployeeShift({...args,classifiedIntent,env,
  dbFactory:()=>db,
  callRpc:async(_db,rpc,payload)=>{calls.push({rpc,payload});return verifiedReceipt();}
 });
 assert.deepEqual(calls,[{
  rpc:'reality_dispatch_existing_chat_maintenance_shift_v1',
  payload:{p_owner_id:owner,p_conversation_id:conversationId,p_request_id:requestId,
   p_intent:{kind:'WORK_REQUEST',capability_id:'governed-existing-shift-continuation',
    explicit_request:true,source_quote:message,source_ref:sourceRef,request_id:requestId,
    continuation_scope:'EXISTING_SHIFT_ONLY',continuation_scope_review:'FULL_TURN_AGREED',source_sha256:createHash('sha256').update(message).digest('hex')}}
 }]);
 assert.equal(result.status,'CHAT_EXISTING_SHIFT_WAKE_ENQUEUED');
 assert.equal(result.shift_id,shiftId);
 assert.equal(result.network_request_id,19625);
 assert.equal(result.wake_enqueued,true);
 assert.equal(result.worker_execution_verified,false);
 assert.equal(result.execution_started,false);
 assert.equal(result.original_job_completed,false);
 assert.equal(result.installation_authorized,false);
 assert.equal(result.production_changed,false);
 assert.equal(result.new_shift_started,false);
});
test('repeat saved Chat delivery returns same network receipt instead of a second wake',async()=>{
 const result=await continueSignedExistingEmployeeShift({...args,classifiedIntent,env,
  dbFactory:()=>db,callRpc:async()=>verifiedReceipt(
   'CHAT_EXISTING_SHIFT_WAKE_ALREADY_QUEUED')});
 assert.equal(result.status,'CHAT_EXISTING_SHIFT_WAKE_ALREADY_QUEUED');
 assert.equal(result.network_request_id,19625);
 assert.equal(result.wake_enqueued,true);
});
test('direct saved-work route checks intent without admitting new development for exact shift continuation',async()=>{
 let calls=0;
 const result=await processSignedSavedChatWork({...args,
  inspect:async()=>({status:'CHAT_WORK_EXISTING_SHIFT_INTENT_CANDIDATE',
   intent_kind:'WORK_REQUEST',capability_id:'governed-existing-shift-continuation',continuation_scope:'EXISTING_SHIFT_ONLY',continuation_scope_review:'FULL_TURN_AGREED',
   request_id:requestId,source_ref:sourceRef,source_quote:message.slice(0,150),
   explicit_request:true,action_eligible:true,installation_authorized:false,production_changed:false}),
  admitNew:async()=>assert.fail('existing shift cannot enter new development'),
  continueExistingShift:async(input)=>{
   calls++;assert.equal(input.requestId,requestId);assert.equal(input.classifiedIntent.source_ref,sourceRef);
   return verifiedReceipt();
  }
 });
 assert.equal(result.status,'CHAT_EXISTING_SHIFT_WAKE_ENQUEUED');
 assert.equal(calls,1);
});
test('signed owner, project, preview and immutable source are required',async()=>{
 await assert.rejects(()=>continueSignedExistingEmployeeShift({...args,classifiedIntent,
  env:{...env,VERCEL_ENV:'production'},dbFactory:()=>db,
  callRpc:async()=>verifiedReceipt()}),/CHAT_WORK_EXISTING_SHIFT_PREVIEW_ONLY/);
 await assert.rejects(()=>continueSignedExistingEmployeeShift({...args,classifiedIntent,
  messages:[{...args.messages[0],source_ref:'invalid'}],
  env,dbFactory:()=>db,callRpc:async()=>verifiedReceipt()}),
  /CHAT_WORK_SIGNED_USER_TURN_REQUIRED/);
 await assert.rejects(()=>continueSignedExistingEmployeeShift({...args,classifiedIntent,
  env,dbFactory:()=>({...db,project:'wrong'}),
  callRpc:async()=>verifiedReceipt()}),/CHAT_WORK_EXISTING_SHIFT_OWNER_DATABASE_REQUIRED/);
 await assert.rejects(()=>continueSignedExistingEmployeeShift({...args,classifiedIntent,
  env,dbFactory:()=>db,callRpc:async()=>({
   ...verifiedReceipt(),installation_authorized:true})}),
  /CHAT_WORK_EXISTING_SHIFT_WAKE_RECEIPT_UNVERIFIED/);
 await assert.rejects(()=>continueSignedExistingEmployeeShift({...args,classifiedIntent,
  env,dbFactory:()=>db,callRpc:async()=>({
   ...verifiedReceipt(),network_request_id:null})}),
  /CHAT_WORK_EXISTING_SHIFT_WAKE_RECEIPT_UNVERIFIED/);
});
test('transport is an idempotent signed service-only adaptation, never an installation or invented success',()=>{
 const sql=readFileSync(new URL(
  '../supabase/migrations/20261120022000_owner_chat_existing_shift_wake_adapter_v1.sql',
  import.meta.url),'utf8');
 assert.match(sql,/current_user<>'service_role'/);
 assert.match(sql,/public\.reality_chat_messages m/);
 assert.match(sql,/m\.request_id=p_request_id and m\.role='user'/);
 assert.match(sql,/UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS/);
 assert.match(sql,/m\.independent_review_receipt_sha256/);
 assert.match(sql,/m\.original_job_completed=false and m\.production_changed=false/);
 assert.match(sql,/on conflict do nothing returning owner_id into v_created/);
 assert.match(sql,/from cron\.job j/);
 assert.match(sql,/net\.http_post/);
 assert.match(sql,/revoke all on function public\.reality_dispatch_existing_chat_maintenance_shift_v1/);
 assert.doesNotMatch(sql,/insert into reality_internal\.governed_employee_shifts_v1/);
 assert.doesNotMatch(sql,/set installation_authorized=true/);
 const ui=readFileSync(new URL('../reality-chat-direct-work-handoff-v1.js',
  import.meta.url),'utf8');
 assert.match(ui,/CHAT_EXISTING_SHIFT_WAKE_ENQUEUED/);
 assert.match(ui,/No new shift, approval, installation or completed job was inferred/);
 const api=readFileSync(new URL('../api/reality/personal-chat-work.js',
  import.meta.url),'utf8');
 assert.match(api,/CHAT_EXISTING_SHIFT_WAKE_ENQUEUED/);
 const rpc=readFileSync(new URL('../src/reality-governed-shift-boundary-v1.js',
  import.meta.url),'utf8');
 assert.match(rpc,/dispatch_existing_chat_maintenance_shift_v1/);
});

test('Chat composer uses the governed evidence route for same-shift continuation',()=>{
 const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
 assert.doesNotMatch(html,/work_status_requested:/);
 assert.match(html,/reality:chat-intake-saved/);
 const api=readFileSync(new URL('../api/reality/personal-chat.js',import.meta.url),'utf8');
 assert.match(api,/activity\('GOVERNED_WORK_CANDIDATE',\{source_ref:recordedUser\.source_ref/);
 assert.ok(api.indexOf('const ledger=requireWorkDatabase();')<
   api.indexOf("activity('GOVERNED_WORK_CANDIDATE'"));
 const adapter=readFileSync(new URL(
  '../src/reality-saved-chat-work-adapter-v1.js',import.meta.url),'utf8');
 assert.doesNotMatch(adapter,/return await continueExistingShift\(args\)/);
 assert.match(adapter,/return await continueExistingShift\(\{\.\.\.args,classifiedIntent:eligible\}\)/);
});

test('saved Chat shift wake can be independently read back after reload, with no replay',async()=>{
 let calls=0;
 const result=await readSignedExistingShiftWakeStatus({...args,env,
  dbFactory:()=>db,
  callRpc:async(_db,name,payload)=>{
   calls++;
   assert.equal(name,'reality_read_existing_chat_maintenance_wake_v1');
   assert.deepEqual(payload,{p_owner_id:owner,p_conversation_id:conversationId,
    p_request_id:requestId});
   return {...verifiedReceipt('CHAT_EXISTING_SHIFT_WAKE_RECEIPT_VERIFIED'),
    conversation_id:conversationId,wake_enqueued:true,
    worker_execution_verified_for_this_request:false,
    shift_status:'AWAITING_EXACT_ORIGINAL_WORK',
    wake_count:396,
    last_worker_safe_result:
     'SIGNED_MAINTENANCE_AUTHORIZED_CASE_SPECIFIC_FROZEN_RED_REQUIRED'};
  }
 });
 assert.equal(calls,1);
 assert.equal(result.status,'CHAT_EXISTING_SHIFT_WAKE_RECEIPT_VERIFIED');
 assert.equal(result.wake_enqueued,true);
 assert.equal(result.shift_id,shiftId);
 assert.equal(result.worker_execution_verified,false);
 assert.equal(result.original_job_completed,false);
 assert.equal(result.new_shift_started,false);
});
test('readback cannot interpret another owner receipt or installation as authorized',async()=>{
 await assert.rejects(()=>readSignedExistingShiftWakeStatus({...args,env,
  dbFactory:()=>db,callRpc:async()=>({
   ...verifiedReceipt('CHAT_EXISTING_SHIFT_WAKE_RECEIPT_VERIFIED'),
   conversation_id:conversationId,wake_enqueued:true,
   worker_execution_verified_for_this_request:false,owner_id:requestId
  })}),/CHAT_WORK_EXISTING_SHIFT_READBACK_UNVERIFIED/);
});
test('reload timeline renders persisted signed shift receipt, not a second work action',()=>{
 const js=readFileSync(new URL('../reality-chat-direct-work-handoff-v1.js',
  import.meta.url),'utf8');
 assert.match(js,/READ_SIGNED_EXISTING_SHIFT_WAKE_STATUS/);
 assert.match(js,/CHAT_EXISTING_SHIFT_WAKE_RECEIPT_VERIFIED/);
 assert.doesNotMatch(js,/signedShiftCommand|possibleShiftIntent/);
 assert.match(js,/readSavedWorkReceipt\(ref\)/);
 const api=readFileSync(new URL('../api/reality/personal-chat-work.js',
  import.meta.url),'utf8');
 assert.match(api,/await readSignedExistingShiftWakeStatus\(args\)/);
 const sql=readFileSync(new URL(
  '../supabase/migrations/20261120025000_read_signed_existing_chat_maintenance_wake_v1.sql',
  import.meta.url),'utf8');
 assert.match(sql,/current_user<>'service_role'/);
 assert.match(sql,/reality_chat_messages m/);
 assert.match(sql,/revoke all on function/);
 assert.doesNotMatch(sql,/net\.http_post|insert into|update reality_internal/);
});

test('saved continuation intent is not mislabeled as a worker wake or an execution receipt',async()=>{
 const receipt={...verifiedReceipt('CHAT_EXISTING_SHIFT_CONTINUATION_INTENT_RECORDED'),
  network_request_id:undefined,intent_recorded:true,wake_enqueued:false,execution_authorized:false};
 const result=await continueSignedExistingEmployeeShift({...args,classifiedIntent,env,dbFactory:()=>db,callRpc:async()=>receipt});
 assert.equal(result.intent_recorded,true);assert.equal(result.wake_enqueued,false);
 assert.equal(result.execution_started,false);assert.equal(result.execution_authorized,false);
 assert.equal(result.shift_id,shiftId);assert.equal(result.original_job_completed,false);
 for(const bad of [{owner_id:messageId},{request_id:messageId},{source_ref:'foreign'},{wake_enqueued:true},{execution_authorized:true}]){
  await assert.rejects(()=>continueSignedExistingEmployeeShift({...args,classifiedIntent,env,dbFactory:()=>db,callRpc:async()=>({...receipt,...bad})}),/CHAT_WORK_EXISTING_SHIFT_INTENT_RECEIPT_UNVERIFIED/);
 }
});


test('natural authenticated operational objective selects the existing intent adapter, not a new job',async()=>{
 const text='Your objective is to restore continuous autonomous operation. Begin using your existing authorized shift and capabilities.';
 const input={...args,messages:[{...args.messages[0],text}]};
 const eligible={status:'CHAT_WORK_EXISTING_SHIFT_INTENT_CANDIDATE',intent_kind:'WORK_REQUEST',
  capability_id:'governed-existing-shift-continuation',continuation_scope:'EXISTING_SHIFT_ONLY',continuation_scope_review:'FULL_TURN_AGREED',explicit_request:true,action_eligible:true,
  request_id:requestId,source_ref:sourceRef,source_quote:'Begin using your existing authorized shift and capabilities.',
  installation_authorized:false,production_changed:false};
 const result=await processSignedSavedChatWork({...input,inspect:async()=>eligible,
  admitNew:async()=>{throw Error('NEW_JOB_MUST_NOT_BE_ADMITTED')},
  continueExistingShift:async params=>continueSignedExistingEmployeeShift({...params,env,dbFactory:()=>db,
   callRpc:async(_db,rpc,payload)=>{
    assert.equal(rpc,'reality_dispatch_existing_chat_maintenance_shift_v1');
    assert.equal(payload.p_intent.source_quote,eligible.source_quote);
    assert.equal(payload.p_intent.source_ref,sourceRef);
    return {...verifiedReceipt('CHAT_EXISTING_SHIFT_CONTINUATION_INTENT_RECORDED'),intent_recorded:true,wake_enqueued:false,execution_authorized:false};
   }})});
 assert.equal(result.intent_recorded,true);assert.equal(result.wake_enqueued,false);assert.equal(result.execution_authorized,false);
 for(const bad of [{source_quote:'invented'},{source_ref:'foreign'},{explicit_request:false},{installation_authorized:true},
  {continuation_scope:undefined},{continuation_scope:'MIXED_OR_UNCLEAR'}]){
  await assert.rejects(()=>continueSignedExistingEmployeeShift({...input,env,dbFactory:()=>db,classifiedIntent:{...eligible,...bad},
   callRpc:async()=>{throw Error('MUST_NOT_DISPATCH')}}),/CHAT_WORK_EXISTING_SHIFT_EXPLICIT_CONTINUATION_REQUIRED/);
 }
});


test('natural-language signed intent is recoverable by exact read-only source without a network wake',async()=>{
 const natural={...args,messages:[{...args.messages[0],text:'Please investigate the remaining operational limitations using your existing authorized shift.'}]};
 let calls=0;
 const receipt={status:'CHAT_EXISTING_SHIFT_CONTINUATION_INTENT_RECORDED',
 owner_id:owner,conversation_id:conversationId,request_id:requestId,source_ref:sourceRef,shift_id:shiftId,
 intent_recorded:true,wake_enqueued:false,worker_execution_verified:false,execution_authorized:false,
 installation_authorized:false,original_job_completed:false,production_changed:false,new_shift_started:false};
 const result=await readSignedExistingShiftWakeStatus({...natural,env,dbFactory:()=>db,
 callRpc:async(_db,name)=>{calls++;assert.equal(name,'reality_read_existing_chat_maintenance_wake_v1');return receipt}});
 assert.equal(calls,1);assert.equal(result.intent_recorded,true);assert.equal(result.execution_started,false);
 await assert.rejects(()=>readSignedExistingShiftWakeStatus({...natural,env,dbFactory:()=>db,
 callRpc:async()=>({...receipt,owner_id:requestId})}),/CHAT_WORK_EXISTING_SHIFT_READBACK_UNVERIFIED/);
});


test('existing Chat timeline can restore the durable intent without reporting worker execution',()=>{
 const js=readFileSync(new URL('../reality-chat-direct-work-handoff-v1.js',import.meta.url),'utf8');
 assert.match(js,/readSavedWorkReceipt\(ref\)/);
 assert.match(js,/CHAT_EXISTING_SHIFT_CONTINUATION_INTENT_RECORDED/);
 assert.match(js,/Durable continuation intent recorded \(not execution\)/);
 assert.match(js,/Awaiting governed qualification and independent worker delivery/);
});


test('recovering exact pending saved instruction is restricted to existing-shift intent and never reroutes',async()=>{
 const natural={...args,messages:[{...args.messages[0],text:'Investigate current limitations using your existing authorized shift.'}]};
 const previous={status:'CHAT_EXISTING_SHIFT_NO_WAKE_RECEIPT',request_id:requestId,source_ref:sourceRef,
 installation_authorized:false,production_changed:false};
 const pending={status:'OWNER_CHAT_WORK_INTAKE_READBACK',owner_id:owner,conversation_id:conversationId,
 items:[{request_id:requestId,source_ref:sourceRef,status:'PENDING',execution_authorized_by_chat:false,installation_authorized:false,production_changed:false}]};
 let dispatches=0;
 const inputs={...natural,readStatus:async()=>previous,readHandoff:async()=>pending,
 classify:async({registeredCapabilities})=>{assert.deepEqual(registeredCapabilities.map(x=>x.id),['governed-existing-shift-continuation']);
 return {kind:'WORK_REQUEST',capability_id:'governed-existing-shift-continuation',continuation_scope:'EXISTING_SHIFT_ONLY',continuation_scope_review:'FULL_TURN_AGREED',explicit_request:true,action_eligible:true,source_quote:'existing authorized shift'}},
 continueExistingShift:async({classifiedIntent})=>{dispatches++;assert.equal(classifiedIntent.request_id,requestId);return {...previous,status:'CHAT_EXISTING_SHIFT_CONTINUATION_INTENT_RECORDED'}}};
 assert.equal((await recoverSignedExistingShiftIntent(inputs)).status,'CHAT_EXISTING_SHIFT_CONTINUATION_INTENT_RECORDED');
 assert.equal(dispatches,1);
 await recoverSignedExistingShiftIntent({...inputs,readStatus:async()=>({...previous,status:'CHAT_EXISTING_SHIFT_CONTINUATION_INTENT_RECORDED'})});
 assert.equal(dispatches,1);
 const rejected=await recoverSignedExistingShiftIntent({...inputs,classify:async()=>({kind:'WORK_REQUEST',capability_id:'governed-chat-new-development',explicit_request:true,action_eligible:true,source_quote:'existing authorized shift'})});
 assert.equal(rejected.status,'CHAT_EXISTING_SHIFT_RECOVERY_INTENT_NOT_QUALIFIED');
 assert.equal(dispatches,1);
});

test('familiar owner wording alone cannot call the shift service',async()=>{
 await assert.rejects(()=>continueSignedExistingEmployeeShift({...args,env,dbFactory:()=>db,
  callRpc:async()=>assert.fail('No phrase can dispatch without source-bound interpretation')}),
 /CHAT_WORK_EXISTING_SHIFT_EXPLICIT_CONTINUATION_REQUIRED/);
});
