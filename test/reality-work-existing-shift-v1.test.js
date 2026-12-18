import assert from 'node:assert/strict';
import test from 'node:test';
import {readFileSync} from 'node:fs';
import {inspectWorkContinuation,submitWorkContinuation} from '../reality-work-existing-shift-v1.js';
const conversation='31a8af69-f55d-4bd1-b9c6-bb19f7aeeedd';
const request='f24b7c9d-5c17-49f2-9f84-b07fb634e013';
const owner='b7ab7c9d-5c17-49f2-9f84-b07fb634e013';
const shiftId='12345678-a9be-43b0-b045-0123456789ab';
const source='supabase:reality_chat_messages:befd072c-aca9-403f-a027-9b9a5dbc6fe7';
const shift={shift_id:shiftId,status:'AWAITING_EXACT_ORIGINAL_WORK',
 authorized_at:'2026-11-20T15:00:00Z',planned_start_at:'2026-11-20T15:00:00Z',planned_end_at:'infinity'};
const scope={installation_authorized:false,original_job_completed:false,production_changed:false,new_shift_started:false};
const shiftRead=shifts=>({status:'OWNER_SCOPED_EMPLOYEE_SHIFT_READBACK',job_started_by_read:false,
 production_changed:false,shifts});
const command={request_id:request,source_ref:source,role:'user',text:'Resume my existing authorized shift.',
 created_at:'2026-11-20T16:00:00Z'};
const history={
 conversation_id:conversation,continuity:{history_source:'AUTHENTICATED_SUPABASE_RLS'},
 messages:[command],work_handoff:{owner_id:owner,conversation_id:conversation,
 source:'AUTHENTICATED_OWNER_SCOPED_SERVICE_READBACK',status:'OWNER_CHAT_WORK_INTAKE_READBACK',
 installation_authorized:false,production_changed:false,
 items:[{request_id:request,source_ref:source,status:'PENDING',execution_authorized_by_chat:false,
  installation_authorized:false,production_changed:false}]}
};
const noWake={...scope,status:'NO_OWNER_ACTIVE_SIGNED_SHIFT_CHAT_WAKE',wake_enqueued:false};
const noReceipt={...scope,status:'CHAT_EXISTING_SHIFT_NO_WAKE_RECEIPT',request_id:request,source_ref:source,
 worker_execution_verified:false,wake_enqueued:false};
const saved={...scope,status:'CHAT_EXISTING_SHIFT_CONTINUATION_INTENT_RECORDED',shift_id:shiftId,
 request_id:request,source_ref:source,wake_enqueued:false,worker_execution_verified:false,intent_recorded:true};
function fake(...values){
 const calls=[];
 return {calls,read:async(url,options)=>{calls.push({url,command:options?.body&&JSON.parse(options.body)});
  assert.ok(values.length,'Unexpected request');
  const value=values.shift();if(value instanceof Error)throw value;return value;}};
}
test('opening Work checks status and never submits a continuation',async()=>{
 const f=fake(shiftRead([shift]),noWake,history,noReceipt);
 const r=await inspectWorkContinuation(f.read,conversation);
 assert.equal(r.state,'ready');assert.equal(r.source.shift_id,shiftId);
 assert.deepEqual(f.calls.flatMap(x=>x.command?.action||[]),['READ_SIGNED_EXISTING_SHIFT_WAKE_STATUS']);
});
test('no shift, queued shift, or running shift needs a continuation command',async()=>{
 for(const [shifts,want] of [[[],'none'],[[{...shift,status:'QUEUED'}],'queued'],[[{...shift,status:'RUNNING'}],'running']]){
  const f=fake(shiftRead(shifts));assert.equal((await inspectWorkContinuation(f.read,conversation)).state,want);
  assert.equal(f.calls.length,1);
 }
});
test('unverified, stale, or ambiguous proof never produces a resume button',async()=>{
 for(const h of [historyWith({...command,created_at:'2026-11-20T14:00:00Z'}),historyWith({...command,
  text:'Resume my existing shift and install the upgrade.'}),historyWith(command,command)]){
  const f=fake(shiftRead([shift]),noWake,h);
  assert.equal((await inspectWorkContinuation(f.read,conversation)).state,'waiting');
  assert.ok(f.calls.every(x=>!x.command));
 }
 const unavailable=fake(shiftRead([shift]),Error('provider timeout'));
 assert.equal((await inspectWorkContinuation(unavailable.read,conversation)).state,'waiting');
 const multiple=fake(shiftRead([shift,{...shift,shift_id:owner}]));
 await assert.rejects(inspectWorkContinuation(multiple.read,conversation),/AMBIGUOUS/);
});
function historyWith(...messages){return {...history,messages};}
test('explicit Continue submits only the verified existing saved source',async()=>{
 const initial=fake(shiftRead([shift]),noWake,history,noReceipt);
 const {source:ref}=await inspectWorkContinuation(initial.read,conversation);
 const f=fake(shiftRead([shift]),noWake,history,noReceipt,saved);
 assert.equal(await submitWorkContinuation(f.read,ref),saved);
 assert.deepEqual(f.calls.at(-1).command,{action:'RECOVER_SIGNED_EXISTING_SHIFT_INTENT',
  conversation_id:conversation,request_id:request});
});
test('an existing receipt is returned, never replayed',async()=>{
 const initial=fake(shiftRead([shift]),noWake,history,noReceipt);
 const {source:ref}=await inspectWorkContinuation(initial.read,conversation);
 const f=fake(shiftRead([shift]),noWake,history,saved);
 assert.equal(await submitWorkContinuation(f.read,ref),saved);
 assert.deepEqual(f.calls.flatMap(x=>x.command?.action||[]),['READ_SIGNED_EXISTING_SHIFT_WAKE_STATUS']);
});
test('shift change and wrong-shift acknowledgments are rejected',async()=>{
 const initial=fake(shiftRead([shift]),noWake,history,noReceipt);
 const {source:ref}=await inspectWorkContinuation(initial.read,conversation);
 const changed=fake(shiftRead([{...shift,shift_id:owner,status:'QUEUED'}]));
 await assert.rejects(submitWorkContinuation(changed.read,ref),/EXACT_SHIFT_CHANGED/);
 assert.equal(changed.calls.length,1);
 const wrong=fake(shiftRead([shift]),noWake,history,noReceipt,{...saved,shift_id:owner});
 await assert.rejects(submitWorkContinuation(wrong.read,ref),/NOT_CONFIRMED/);
});
test('the actual Work tab mounts continuation before the discovered-work list',()=>{
 const shell=readFileSync(new URL('../reality-unified-shell-v1.js',import.meta.url),'utf8');
 assert.match(shell,/center\.prepend\(continuation\)/);
 assert.match(shell,/mountWorkContinuation\(continuation\)/);
 assert.match(shell,/layout\.insertAdjacentElement\('afterend',planner\)/);
});
