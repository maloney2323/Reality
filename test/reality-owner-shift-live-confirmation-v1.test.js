import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const source=path=>readFileSync(new URL('../'+path,import.meta.url),'utf8');
test('owner clicking Start Jobs sees pending request and separately verified signed-in start receipt',()=>{
 const ui=source('reality-chat-simple.html');
 const api=source('api/reality/personal-governed-employee-shift.js');
 assert.match(ui,/id="rileyStartConfirmation"/);
 assert.match(ui,/showPendingStartRequest\(\)/);
 assert.match(ui,/showDurableStartConfirmation\(receipt\.start_confirmation\)/);
 assert.match(ui,/AUTHORIZATION CONFIRMED/);
 assert.match(ui,/worker_execution_verified!==false/);
 assert.match(api,/start_confirmation=Object\.freeze\(/);
 assert.match(api,/OWNER_WORK_BATCH_AUTHORIZATION_CONFIRMED/);
 assert.match(api,/authorized_at:exact\.authorized_at/);
 assert.match(api,/selected_sources:exact\.steps/);
 assert.match(api,/worker_execution_verified:false/);
 assert.match(api,/start_confirmation,/);
 assert.match(api,/await authenticatedChatSession\(req,res\)/);
 assert.match(api,/assertSameOrigin\(req\)/);
});
test('UI shows actual worker timestamp, exact original phases and independently dated actions',()=>{
 const ui=source('reality-chat-simple.html');
 assert.match(ui,/id="rileyActualWorkerReceipt"/);
 assert.match(ui,/id="rileyOriginalActivityRows"/);
 assert.match(ui,/renderShiftStartProof\(data\)/);
 assert.match(ui,/renderRileyAuditedActivity\(readback,current,timeline\)/);
 assert.match(ui,/first_worker_seen_at/);
 assert.match(ui,/last_worker_completed_at/);
 assert.match(ui,/last_worker_safe_result/);
 assert.match(ui,/source_events/);
 assert.match(ui,/original_jobs/);
 assert.match(ui,/verified_final_receipt===true/);
 assert.match(ui,/independent final receipt/i);
 assert.match(ui,/Worker has not yet been confirmed/i);
 assert.match(ui,/refreshShiftStatus\(\)\},15000\)/);
});
test('the actual preview worker records server-verified start and safe end/failure statuses',()=>{
 const worker=source('api/reality/governed-employee-shift-worker.js');
 assert.match(worker,/validSecret\(req,process\.env\)/);
 assert.match(worker,/process\.env\.VERCEL_ENV!=='preview'/);
 assert.match(worker,/reality_record_current_shift_worker_pulse_v1/);
 assert.match(worker,/p_status:'WAKE_RECEIVED'/);
 assert.match(worker,/reality_record_employee_shift_worker_pulse_v1/);
 assert.match(worker,/p_status:'WAKE_COMPLETED'/);
 assert.match(worker,/p_status:'WAKE_FAILED'/);
 assert.match(worker,/WORKER_PROVIDER_OR_DATABASE_UNVERIFIED/);
 assert.match(worker,/actual_worker_wake_receipt:wakeReceipt/);
 assert.match(worker,/actual_worker_completion_receipt:completedPulse/);
 assert.match(worker,/No HTTP user-supplied owner or shift ID/);
});
test('activity readback is owned by current signed-in user and inaccessible to normal browser roles',()=>{
 const api=source('api/reality/personal-governed-employee-shift.js');
 const rpc=source('src/reality-governed-shift-boundary-v1.js');
 const sql=source('supabase/migrations/20261108_owner_shift_live_activity_receipts_v1.sql');
 assert.match(api,/p_owner_id:session\.user_id,p_shift_id:chosen\.shift_id/);
 assert.match(api,/shift_activity_status='VERIFIED_OWNER_ACTIVITY'/);
 assert.match(api,/ACTIVITY_READBACK_UNAVAILABLE/);
 assert.match(rpc,/read_owner_shift_live_activity_v1/);
 assert.match(rpc,/record_current_shift_worker_pulse_v1/);
 assert.match(sql,/current_user<>'service_role'/);
 assert.match(sql,/s\.owner_id=p_owner_id and s\.shift_id=p_shift_id/);
 assert.match(sql,/last_worker_completed_at/);
 assert.match(sql,/source_events/);
 assert.match(sql,/original_jobs/);
 assert.match(sql,/revoke all on function public\.reality_read_owner_shift_live_activity_v1/);
 assert.match(sql,/from public,anon,authenticated/);
 assert.doesNotMatch(sql,/grant execute[^;]*to authenticated/);
});

test('real queued repair blocker is displayed instead of generic healthy worker status',()=>{
 const worker=source('api/reality/governed-employee-shift-worker.js');
 const ui=source('reality-chat-simple.html');
 assert.match(worker,/\?\('WORKER_'\+safeStage\+'_UNVERIFIED'\)|\?\?\('WORKER_'\+safeStage\+'_UNVERIFIED'\)/);
 for(const stage of ['EXACT_SAME_ORIGINAL_RECOVERY','EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE',
  'EXACT_SIGNED_CAPABILITY_ADAPTER_NOT_CONNECTED']){
  assert.ok(worker.includes("'"+stage+"'"),stage);
  assert.ok(ui.includes("'WORKER_"+stage+"_UNVERIFIED'"),stage);
 }
 assert.match(worker,/p_status:'WAKE_COMPLETED',p_safe_result:draft\.status/);
 assert.match(ui,/data\.shift_activity\?\.shift_id===activeState\.shift_id\?/);
 assert.match(ui,/CORRECTION RECORDED · Independent test not confirmed/);
 assert.ok(ui.indexOf('}else if(exactRepairUnverified)')<ui.indexOf("showRileyNextAction('WORK IN PROGRESS"));
 assert.match(ui,/BLOCKED AT REPAIR EXECUTION/);
 assert.match(ui,/The scheduler is still waking successfully/);
 assert.match(ui,/Do not start a duplicate shift/);
 assert.match(ui,/no canonical capability job is eligible/);
 assert.doesNotMatch(worker,/original_job_completed:true/);
});
