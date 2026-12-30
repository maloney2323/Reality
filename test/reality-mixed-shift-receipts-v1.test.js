import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {reconcileRealityMixedShiftReceipts}
 from '../src/reality-mixed-shift-receipts-v1.js';
import {buildRealityShiftConversationBrief}
 from '../src/reality-shift-conversation-brief-v1.js';
const shiftId='9460cfff-937a-4105-9093-2e41ab39a950';
const work263='work:873a6e74fd14c6beacc9042dd8021dfc';
const work57='work:94fc872f8ba9062f968920c59218c3ca';
const issue=n=>'https://github.com/maloney2323/Reality/issues/'+n;
const pr=n=>'https://github.com/maloney2323/Reality/pull/'+n;
const sha=n=>'sha256:'+n.repeat(64);
const step=(n,source,status='SOURCE_CHECKED')=>({
 step_index:n,state:status,source_ref:source,source_status:source?
  (source.includes('/pull/')?'OPEN_PULL_REQUEST':'OPEN_ISSUE'):null,
 proof_sha256:source?sha('a'):null,
 completed_at:status==='SOURCE_CHECKED'?'2026-11-08T13:39:06.296Z':null
});
const shift={
 shift_id:shiftId,status:'AWAITING_EXACT_ORIGINAL_WORK',
 planned_start_at:'2026-11-08T13:34:36.755Z',planned_end_at:'infinity',
 close_report:null,
 steps:[
 {step_index:1,state:'SOURCE_CHECKED',source_ref:null,source_status:'READBACK_VERIFIED',
  proof_sha256:null,completed_at:'2026-11-08T13:35:00Z'},
 step(2,issue(263)),step(3,issue(185)),step(4,pr(57)),step(5,issue(62)),
 step(6,null,'AWAITING_EXACT_WORK'),step(7,null,'AWAITING_EXACT_WORK'),
 step(8,null,'QUEUED')
 ]
};
const reviews={status:'OWNER_PR_REVIEW_ORIGINAL_READBACK',production_changed:false,
 jobs:[{
 shift_id:shiftId,original_work_id:work57,source_ref:pr(57),phase:'SETTLED',
 original_job_completed:true,source_review_job_only:true,
 source_code_repaired:false,installation_authorized:false,
 provider_comment_url:pr(57)+'#issuecomment-6840990886',
 settlement_receipt_ref:'supabase:riley_pr_review_originals_v1:6d699686-c233-4c9d-aad0-611474f70114',
 production_changed:false
 }]};
const repairs={status:'OWNER_SCOPED_UNATTENDED_REPAIR_ORIGINAL_READBACK',
 does_not_authorize_new_work:true,production_changed:false,jobs:[{
 shift_id:shiftId,original_work_id:work263,source_ref:issue(263),
 source_proof_sha256:sha('a'),phase:'SETTLED',
 original_job_completed:true,code_repair_completed:true,
 candidate_commit_sha:'de45ee4c557339b19aa1f320aba1cd5fba301dbb',
 candidate_artifact_sha256:sha('c'),independent_proof_run_id:43411111111,
 original_settlement_receipt_ref:'supabase:riley_native_independent_final_receipts_v1:681ce4ab-4dd0-47cf-963b-dc65087468fc',
 installation_authorized:true,production_changed:false
 }]};
test('two independently settled original jobs from one owner shift are not erased by empty legacy claims',()=>{
 const result=reconcileRealityMixedShiftReceipts(shift,{prReadback:reviews,repairReadback:repairs});
 assert.equal(result.independently_settled_original_jobs,2);
 assert.deepEqual(result.completed_original_receipts.map(x=>x.original_work_id),[work263,work57]);
 assert.deepEqual(result.source_items_without_verified_final_receipt,[issue(185),issue(62)]);
 assert.equal(result.current_shift_complete,false);
 assert.equal(result.work_dispatched_by_projection,false);
 assert.equal(result.installation_authorized,false);
 assert.equal(result.measured_net_cash_savings_usd,null);
 const briefing=buildRealityShiftConversationBrief([shift],[],new Date('2026-11-13T18:00:00Z'),result);
 assert.equal(briefing.verified_original_job_receipts,2);
 assert.equal(briefing.complete_shift_proven,false);
 assert.equal(briefing.status,'AWAITING_EXACT_ORIGINAL_WORK');
 assert.match(briefing.what_finished,/2 source-native original jobs/);
 assert.match(briefing.what_finished,/2 selected source observation/);
 assert.equal(briefing.events.filter(x=>x.code==='ORIGINAL_RECEIPT_MATCHED').length,2);
 assert.equal(briefing.verified_human_hours_saved,null);
});
test('partial or unavailable source-native readback never invents missing jobs',()=>{
 const x=reconcileRealityMixedShiftReceipts(shift,{prReadback:reviews});
 assert.equal(x.independently_settled_original_jobs,1);
 assert.deepEqual(x.source_items_without_verified_final_receipt,
  [issue(263),issue(185),issue(62)]);
 const no=reconcileRealityMixedShiftReceipts(shift,{});
 assert.equal(no.independently_settled_original_jobs,0);
 assert.equal(no.current_shift_complete,false);
});
test('closed source, wrong proof, malformed receipt and duplicate job fail closed',()=>{
 const wrong={...repairs,jobs:[{...repairs.jobs[0],source_proof_sha256:sha('f')}]};
 assert.throws(()=>reconcileRealityMixedShiftReceipts(shift,{repairReadback:wrong}),
  /NATIVE_ORIGINAL_INDEPENDENT_RECEIPT_INVALID/);
 const expired={...shift,steps:shift.steps.map(s=>
  s.step_index===4?{...s,state:'BLOCKED_PROVIDER'}:s)};
 assert.throws(()=>reconcileRealityMixedShiftReceipts(expired,{prReadback:reviews}),
  /INDEPENDENT_SOURCE_PROOF_REQUIRED/);
 const fake={...reviews,jobs:[{...reviews.jobs[0],settlement_receipt_ref:null}]};
 assert.throws(()=>reconcileRealityMixedShiftReceipts(shift,{prReadback:fake}),
  /PR_ORIGINAL_INDEPENDENT_RECEIPT_INVALID/);
 const twice={...reviews,jobs:[reviews.jobs[0],reviews.jobs[0]]};
 assert.throws(()=>reconcileRealityMixedShiftReceipts(shift,{prReadback:twice}),
  /DUPLICATE_OR_UNSETTLED_ORIGINAL/);
});
test('owner endpoint projects receipt reconciliation only after authenticated readback',()=>{
 const api=readFileSync(new URL('../api/reality/personal-governed-employee-shift.js',import.meta.url),'utf8');
 const home=readFileSync(new URL('../reality-shift-conversation-v1.js',import.meta.url),'utf8');
 assert.match(api,/reconcileRealityMixedShiftReceipts\(activeBrief/);
 assert.match(api,/shift_source_native_receipts_status/);
 assert.match(api,/riley_pr_review_jobs\.status==='OWNER_PR_REVIEW_ORIGINAL_READBACK'/);
 assert.match(api,/riley_code_repair_jobs\.status===/);
 assert.match(home,/b\.verified_original_job_receipts>4/);
 assert.match(api,/shift_source_native_receipts_status='SOURCE_NATIVE_RECEIPT_BINDING_UNVERIFIED'/);
});

test('third independently settled owner-assisted triage shows in the same shift with no replay',()=>{
 const triage='work:90353feca9e44feafa8df0a1bf272a2a';
 const triageReceipt='supabase:riley_commit_reference_triage_originals_v1:'+
  '3845f745-be6a-4253-a2da-02a58eee4551';
 const base={source_ref:issue(62),source_proof_sha256:sha('a'),
  original_kind:'REAL_COMMIT_REFERENCE_TRIAGE_ORIGINAL',
  original_work_id:triage,phase:'SETTLED',
  provider_final_receipt_ref:triageReceipt,
  capability_installation_authorized:false,
  original_job_completed_by_graph:false};
 const graph={status:'UNIFIED_OWNER_JOB_CONTROL_READY',
  shift_id:shiftId,jobs:[
   {source_ref:issue(263)},
   {source_ref:issue(185)},
   {source_ref:pr(57)},base]};
 const result=reconcileRealityMixedShiftReceipts(shift,{
  prReadback:reviews,repairReadback:repairs,unifiedGraph:graph});
 assert.equal(result.independently_settled_original_jobs,3);
 assert.deepEqual(result.completed_original_receipts.map(j=>j.original_work_id),
  [work263,work57,triage]);
 assert.deepEqual(result.source_items_without_verified_final_receipt,
  [issue(185)]);
 assert.equal(result.completed_original_receipts[2].kind,
  'OWNER_ASSISTED_COMMIT_TRIAGE');
 assert.equal(result.completed_original_receipts[2].final_receipt_ref,triageReceipt);
 assert.equal(result.current_shift_complete,false);
 assert.equal(result.measured_human_hours_saved,null);
 const forged={...graph,jobs:[...graph.jobs.slice(0,3),{
  ...base,provider_final_receipt_ref:'fake'}]};
 assert.throws(()=>reconcileRealityMixedShiftReceipts(shift,{
  prReadback:reviews,repairReadback:repairs,unifiedGraph:forged}),
  /TRIAGE_FINAL_PROVIDER_RECEIPT_SOURCE_MISMATCH/);
});

test('two selected sources and two independently reconciled unassigned slots retain exact receipts',()=>{
 const narrowed={...shift,steps:shift.steps.map(s=>[3,5].includes(s.step_index)?
  {...s,source_ref:null,source_status:'UNASSIGNED_NO_SOURCE',proof_sha256:null}:s)};
 const g={status:'UNIFIED_OWNER_JOB_CONTROL_READY',shift_id:shiftId,
  jobs:[{source_ref:issue(263)},{source_ref:pr(57)}]};
 const r=reconcileRealityMixedShiftReceipts(narrowed,{prReadback:reviews,repairReadback:repairs,unifiedGraph:g});
 assert.equal(r.source_items_in_authorized_scope,2);
 assert.equal(r.independently_settled_original_jobs,2);
 assert.equal(r.current_shift_complete,false);
 assert.throws(()=>reconcileRealityMixedShiftReceipts(narrowed,{unifiedGraph:{...g,jobs:[g.jobs[0],g.jobs[0]]}}),/TRIAGE_GRAPH_OWNER_SHIFT_READBACK_UNVERIFIED/);
 assert.throws(()=>reconcileRealityMixedShiftReceipts({...narrowed,steps:narrowed.steps.map(s=>s.step_index===3?{...s,source_status:null}:s)}),/SOURCE_SCOPE_MUST_BE_FROZEN_AND_UNIQUE/);
});

test('exact signed shift supervision read is scoped and never selects or replays another original',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const sourceItems=[issue(263),issue(185),pr(57),issue(62)];
 const g={status:'UNIFIED_OWNER_JOB_CONTROL_READY',shift_id:shiftId,owner_id:'85eeae0b-2988-43c4-b20c-590fb51da70d',
  plan_fingerprint:sha('b'),installation_authorized:false,production_changed:false,jobs:sourceItems.map((source_ref,i)=>({
   source_ref,source_step_index:i+2,source_proof_sha256:sha('a'),independent_source_proof_verified:true,
   original_work_id:[work263,null,work57,null][i],phase:['SETTLED','NOT_ADMITTED','SETTLED','NOT_ADMITTED'][i],
   original_kind:['REAL_ENGINEERING_REPAIR_ORIGINAL','SOURCE_REVIEW_NOT_YET_AN_EXECUTABLE_ORIGINAL',
    'REAL_PR_REVIEW_ORIGINAL','SOURCE_REVIEW_NOT_YET_AN_EXECUTABLE_ORIGINAL'][i],
   capability_installation_authorized:false,original_job_completed_by_graph:false,provider_effect_claimed_by_graph:false
  }))};
 const root='36f0ad48-f391-549f-8622-66cd493977e7';
 const scope={schema:'reality-canonical-approved-review-scope-v1',effect_type:'READ_ONLY_INTERNAL_PR_REVIEW',
  canonical_claim_required:true,read_only:true,execution_authorized:false,original_job_completed:false,production_changed:false,
  shift_id:shiftId,owner_id:g.owner_id,parent_original_work_id:work57,source_ref:pr(57),
  continuity_root_id:root,continuity_head_sha256:sha('f'),revision:22};
 const replies={
  reality_read_owner_employee_shifts_v1:{status:'OWNER_SCOPED_EMPLOYEE_SHIFT_READBACK',work_installation_authorized_by_read:false,
   production_changed:false,verified_human_hours_saved:null,shifts:[{...shift,plan_fingerprint:g.plan_fingerprint}]},
  reality_read_owner_riley_pr_review_v1:reviews,reality_read_owner_riley_repair_original_v1:repairs};
 const calls=[];
 const guard={status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',owner_id:g.owner_id,shift_id:shiftId,
  continuity_root_id:root,continuity_head_sha256:scope.continuity_head_sha256,revision:22,execution_authorized:false,original_job_completed:false};
 const run=(changes={})=>Universe.readExactSignedShiftSupervision({db:{strictSecrets:true},graph:g,signedScope:scope,
  call:async(_db,name,args)=>{calls.push(name);assert.equal(args.p_owner_id,g.owner_id);assert.ok(name in replies);return replies[name];},
  readCurrentContinuity:async()=>({shared_continuity_guard:guard}),...changes});
 const read=await run();
 assert.equal(read.status,'EXACT_SIGNED_SHIFT_SUPERVISION_READ_ONLY');
 assert.equal(read.original_work_id,work57);assert.equal(read.direction,'DO_NOT_REEXECUTE');
 assert.equal(read.claim_consumed,false);assert.equal(read.execution_authorized,false);
 assert.equal(JSON.stringify(read).includes(work263),false);
 assert.deepEqual(calls,Object.keys(replies));
 const mixedIdentity=await run({signedScope:{...scope,parent_original_work_id:work263}});
 assert.equal(mixedIdentity.status,'EXACT_SIGNED_SHIFT_SUPERVISION_UNAVAILABLE');assert.equal(calls.length,3);
 const stale=await run({readCurrentContinuity:async()=>({shared_continuity_guard:{...guard,revision:23}})});
 assert.equal(stale.status,'EXACT_SIGNED_SHIFT_SUPERVISION_UNAVAILABLE');assert.equal(stale.direction,undefined);
 const weekly={status:'EXISTING_WEEKLY_SOURCE_SNAPSHOT_RECONCILED_READ_ONLY',
  owner_scope_verified:true,shift_id:shiftId,plan_fingerprint:g.plan_fingerprint,
  source_sha256:'b'.repeat(64),week_start:'2026-11-16',open_issue_count:0,open_issues:[],
  snapshot_is_original_job_qualification:false,snapshot_is_new_execution_authority:false,
  execution_authorized_by_read:false,installation_authorized:false,production_changed:false};
 const capabilityFeed={status:'OWNER_GAP_INTAKE_RECONCILED',ok:true,owner_id:g.owner_id,
  read_only:true,work_started:false,production_changed:false,counts:{current_candidates:0,verified_current_gaps:0},items:[]};
 const recorded=[];
 const withIntake=(overrides={})=>run({includeIntegratedIntake:true,call:async(_db,name,args)=>{
  recorded.push([name,args]);assert.equal(args.p_owner_id,g.owner_id);
  if(name==='reality_read_owner_shift_weekly_backlog_v1'){
   assert.equal(args.p_shift_id,shiftId);return overrides.weekly??weekly;
  }
  if(name==='reality_read_owner_capability_gap_feed_v1')return capabilityFeed;
  assert.ok(name in replies);return replies[name];
 },...overrides.invocation});
 const complete=await withIntake();
 assert.equal(complete.original_work_id,work57);
 assert.equal(complete.direction,'DO_NOT_REEXECUTE');
 assert.equal(complete.integrated_intake?.shift_id,shiftId);
 assert.equal(complete.integrated_intake?.next_worker_pulse_code,'AUTO_INTAKE_2_SETTLED_2_UNQUALIFIED_0_WEEKLY_0_UPGRADES');
 assert.equal(complete.integrated_intake?.installation_authorized,false);
 assert.equal(complete.integrated_intake?.original_jobs_started,false);
 assert.equal(recorded.length,5);
 const foreign=await withIntake({weekly:{...weekly,shift_id:root}});
 assert.equal(foreign.integrated_intake,undefined);assert.equal(foreign.direction,'DO_NOT_REEXECUTE');
 const shifted=await withIntake({invocation:{readCurrentContinuity:async()=>({shared_continuity_guard:{...guard,revision:23}})}});
 assert.equal(shifted.status,'EXACT_SIGNED_SHIFT_SUPERVISION_UNAVAILABLE');
 assert.equal(shifted.integrated_intake,undefined);
});
