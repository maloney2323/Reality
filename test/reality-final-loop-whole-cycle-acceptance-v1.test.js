import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Universe} from '../src/reality-universe-interface-v1.js';
import {evaluateRealityWholeCycleAcceptance as assess,reconcileVerifiedFinalLoopContinuation as reconcile}
 from '../src/reality-final-loop-whole-cycle-acceptance-v1.js';
const owner='aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa';
const shift='bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb';
const root='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const original='work:'+'1'.repeat(32);
const src='https://github.com/example/Reality/pull/31';
const digest=x=>'sha256:'+x.repeat(64);
const graph={status:'UNIFIED_OWNER_JOB_CONTROL_READY',
 owner_id:owner,shift_id:shift,plan_fingerprint:digest('a'),
 production_changed:false,jobs:[{source_ref:src,original_work_id:original,
 independent_source_proof_verified:true,phase:'BLOCKED'}]};
const handoff={source_ref:src,original_work_id:original,
 continuity_identity_verified:true,qualifier_digest_verified:true,
 independent_internal_ci_verified:false,original_claim_admitted:false,
 independent_original_outcome_verified:false,universe_return_verified:false};
const verifiedGuard={status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',
 continuity_root_id:root,continuity_head_sha256:digest('b'),
 revision:2,handoffs:[handoff]};
const checkpoint={status:'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING',
 owner_id:owner,shift_id:shift,continuity_head_sha256:digest('b'),
 revision:2,shared_continuity_guard:verifiedGuard};
const packets={status:'FINAL_LOOP_OWNER_EXACT_CHILD_APPROVALS_READ_ONLY',
 owner_id:owner,shift_id:shift,read_only:true,execution_authorized:false,
 packets:[{packet_id:'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
 source_ref:src,parent_original_work_id:original,
 approval_fingerprint:digest('c'),acceptance_contract_sha256:digest('d'),
 source_manifest_sha256:digest('e'),
 effect_type:'READ_ONLY_INTERNAL_PR_REVIEW',
 file_count:34,original_job_completed:false,
 state:'AWAITING_EXACT_OWNER_APPROVAL',approved:false}]};
const recovery={status:'FINAL_LOOP_EXACT_OWNER_APPROVAL_PACKET_DURABLY_PREPARED',
 recovery_verified:false,original_job_completed:false,owner_approval_granted:false};
const args={graph,ingress:checkpoint,continuityReturn:checkpoint,
 ownerPackets:packets,recovery};
test('one honest acceptance verdict identifies owner authority and internal CI in parallel',()=>{
 const r=assess(args);
 assert.equal(r.status,'FULL_CYCLE_ACCEPTANCE_OPEN_WITH_EXACT_BLOCKERS');
 assert.equal(r.full_cycle_accepted,false);
 assert.equal(r.original_count,1);
 assert.equal(r.continuity_revision,2);
 assert.equal(r.original_reports[0].status,
  'FULL_CYCLE_OWNER_APPROVAL_REQUIRED_AND_INTERNAL_CI_PENDING');
 assert.equal(r.original_reports[0].exact_owner_approval_required,true);
 assert.equal(r.original_reports[0].internal_ci_evidence_missing,true);
 assert.equal(r.original_reports[0].next_recovery_action,
  'VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC');
 assert.equal(r.next_governed_action,'PRESENT_EXACT_OWNER_PACKET_IN_REALITY_CHAT');
 assert.equal(r.original_reports[0].stages.length,8);
 assert.equal(r.original_reports[0].stages.filter(x=>x.verified).length,2);
 assert.equal(r.owner_approval_granted_by_evaluator,false);
 assert.equal(r.model_execution_authorized,false);
 assert.equal(r.original_job_completed_by_evaluator,false);
});
test('a missing packet is autonomously routed to registered preparation, never self-approved',()=>{
 const r=assess({...args,ownerPackets:{...packets,packets:[]}});
 assert.equal(r.next_governed_action,'PREPARE_FINAL_LOOP_CHILD_OWNER_PACKET');
 assert.equal(r.original_reports[0].status,
  'FULL_CYCLE_SELF_RECOVERY_PREPARE_EXACT_OWNER_PACKET');
 assert.equal(r.original_reports[0].exact_owner_approval_required,true);
 assert.equal(r.full_cycle_accepted,false);
});
test('approval does not authorize model, publication, settlement or internal maintenance bypass',()=>{
 const approved={...packets,packets:[{...packets.packets[0],
  state:'APPROVED_ONCE',approved:true}]};
 const r=assess({...args,ownerPackets:approved});
 assert.equal(r.original_reports[0].status,
  'FULL_CYCLE_SELF_RECOVERY_INDEPENDENT_INTERNAL_CI_REQUIRED');
 assert.equal(r.original_reports[0].next_governed_action,
  'RESUME_REGISTERED_SIGNED_MAINTENANCE_CI_VERIFIER');
 assert.equal(r.model_execution_authorized,false);
 assert.equal(r.authority_extended,false);
 assert.equal(r.full_cycle_accepted,false);
});
test('an LLM or synthetic provider-success claim is never independent original, Universe and continuation proof',()=>{
 for(const t of [
  {continuityReturn:{...checkpoint,
   shared_continuity_guard:{...verifiedGuard,
    handoffs:[{...handoff,independent_original_outcome_verified:true}]} }},
  {continuityReturn:{...checkpoint,
   shared_continuity_guard:{...verifiedGuard,
    handoffs:[{...handoff,universe_return_verified:true}]} }},
  {verifiedContinuation:{
   status:'FINAL_LOOP_INDEPENDENT_NEXT_ACTION_EXECUTED_AND_VERIFIED',
   owner_id:owner,shift_id:shift,original_work_id:original,
   source_ref:src,continuity_root_id:root,
   independent_resume_receipt_verified:true}},
  {ownerPackets:{...packets,packets:[{...packets.packets[0],
    state:'APPROVED_ONCE',approved:false}]}},
  {ingress:{...checkpoint,owner_id:'ffffffff-ffff-4fff-8fff-ffffffffffff'}},
  {continuityReturn:{...checkpoint,
   shared_continuity_guard:{...verifiedGuard,revision:0}}}
 ]){
  const r=assess({...args,...t});
  assert.equal(r.full_cycle_accepted,false);
  assert.equal(r.original_job_completed_by_evaluator,false);
  assert.equal(r.model_execution_authorized,false);
 }
});
test('full acceptance requires genuinely independent original, verified Universe and executed next action',()=>{
 const full={...handoff,independent_internal_ci_verified:true,
  original_claim_admitted:true,independent_original_outcome_verified:true,
  universe_return_verified:true};
 const next={status:'FINAL_LOOP_INDEPENDENT_NEXT_ACTION_EXECUTED_AND_VERIFIED',
  owner_id:owner,shift_id:shift,original_work_id:original,source_ref:src,
  continuity_root_id:root,independent_resume_receipt_verified:true};
 const r=assess({...args,verifiedContinuation:next,
  ownerPackets:{...packets,packets:[{...packets.packets[0],
   state:'APPROVED_ONCE',approved:true}]},
  continuityReturn:{...checkpoint,
   shared_continuity_guard:{...verifiedGuard,handoffs:[full]}}});
 assert.equal(r.full_cycle_accepted,true);
 assert.equal(r.status,'FULL_CYCLE_INDEPENDENT_ACCEPTANCE_PASS');
 assert.equal(r.original_reports[0].stages.every(x=>x.verified),true);
 assert.equal(r.original_job_completed_by_evaluator,false);
 const notAll=assess({...args,verifiedContinuation:next,
  graph:{...graph,jobs:[...graph.jobs,{source_ref:
   'https://github.com/example/Reality/pull/32',
   original_work_id:null,independent_source_proof_verified:true}]},
  ownerPackets:{...packets,packets:[{...packets.packets[0],
   state:'APPROVED_ONCE',approved:true}]},
  continuityReturn:{...checkpoint,shared_continuity_guard:{
   ...verifiedGuard,handoffs:[full]}}});
 assert.equal(notAll.full_cycle_accepted,false);
});
test('signed worker publishes a read-only verdict only after independent return evidence',async()=>{
 const worker=readFileSync(new URL('../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 const fence=worker.indexOf("workerStage='EXACT_CLAIMED_REVIEW_CONTINUITY_RETURN_FENCE'");
 const feedbackAt=worker.indexOf('await Universe.readSignedPostActionUniverseFeedback',fence);
 const verdictAt=worker.indexOf('await Universe.readSignedWholeCycleVerdict',feedbackAt);
 const pulseAt=worker.indexOf("'reality_record_employee_shift_worker_pulse_v1'",verdictAt);
 const publication=worker.indexOf('final_loop_whole_cycle_acceptance:finalLoopWholeCycleAcceptance',pulseAt);
 assert.ok(fence>=0&&feedbackAt>fence&&verdictAt>feedbackAt&&pulseAt>verdictAt&&publication>pulseAt);
 const evidence=worker.slice(worker.indexOf('if(claimedEvidenceCapability){'),
  worker.indexOf("workerStage='SHARED_CONTINUITY_VERIFIER_PREEXECUTION_FENCE'"));
 assert.doesNotMatch(evidence,/readSignedWholeCycleVerdict|evaluateRealityWholeCycleAcceptance/);
 assert.match(evidence,/original_job_completed:false/);
 assert.doesNotMatch(worker,/REALITY_FINAL_LOOP_EXACT_RECOVERY_BUILD_ENABLED/);
 const guard={...verifiedGuard,owner_id:owner,shift_id:shift,read_only:true,execution_authorized:false,original_job_completed:false};
 const exact={...checkpoint,shared_continuity_guard:guard};
 const feedback={status:'FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY',owner_id:owner,shift_id:shift,
  read_only:true,execution_authorized:false,revision:2,continuity_head_sha256:digest('b')};
 let reads=0;
 const invoke=(over={})=>Universe.readSignedWholeCycleVerdict({
  env:{VERCEL_ENV:'preview'},readGraph:async()=>({...graph,installation_authorized:false}),
  ingress:exact,continuityReturn:exact,universeFeedback:feedback,call:async(_db,rpc,args)=>{
   reads++;assert.equal(rpc,'reality_read_owner_final_loop_child_approvals_v1');
   assert.deepEqual(args,{p_owner_id:owner,p_shift_id:shift});return packets;
  },...over});
 const verdict=await invoke();
 assert.equal(verdict.status,'FULL_CYCLE_ACCEPTANCE_OPEN_WITH_EXACT_BLOCKERS');
 assert.equal(verdict.full_cycle_accepted,false);
 assert.equal(verdict.owner_approval_granted_by_evaluator,false);
 for(const over of [{universeFeedback:{...feedback,revision:1}},{universeFeedback:{...feedback,owner_id:shift}},
  {universeFeedback:{...feedback,execution_authorized:true}},
  {readGraph:async()=>({...graph,shift_id:owner,installation_authorized:false})}]){
  assert.equal((await invoke(over)).status,'FULL_CYCLE_INDEPENDENT_CONTINUITY_PROOF_UNVERIFIED');
 }
 assert.equal(reads,1);
});


test('verified review approval does not hide a separate business warrant mismatch behind CI retries',()=>{
 const approved={...packets,packets:[{...packets.packets[0],state:'APPROVED_ONCE',approved:true}]};
 const h={...handoff,unresolved_proof_gates:['CASE_SPECIFIC_FROZEN_RED_NOT_VERIFIED',
  'BUSINESS_ORIGINAL_WARRANT_MISMATCH','ORIGINAL_CLAIM_NOT_ADMITTED']};
 const r=assess({...args,ownerPackets:approved,continuityReturn:{...checkpoint,
  shared_continuity_guard:{...verifiedGuard,handoffs:[h]}}});
 assert.equal(r.original_reports[0].status,'FULL_CYCLE_EXACT_BUSINESS_AUTHORITY_RECONCILIATION_REQUIRED');
 assert.equal(r.original_reports[0].exact_owner_approval_required,false);
 assert.equal(r.original_reports[0].business_original_authority_missing,true);
 assert.equal(r.original_reports[0].internal_ci_evidence_missing,true);
 assert.equal(r.next_governed_action,'VERIFY_EXISTING_ORIGINAL_WARRANT_NO_SILENT_SCOPE_EXPANSION');
 assert.equal(r.original_reports[0].next_recovery_action,'VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC');
 assert.equal(r.full_cycle_accepted,false);
 assert.equal(r.authority_extended,false);
});

test('existing event-triggered independent CI result is bound to exact canonical continuation, no synthetic receipt',()=>{
 const event='99999999-9999-4999-8999-999999999999';
 const trigger={status:'FINAL_LOOP_GOVERNED_TRIGGER_EXISTING_CASE_VERIFIER_READY',
  dispatch_permitted:true,execution_authorized_by_trigger:false,
  next_action:'VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC',
  owner_id:owner,shift_id:shift,event_id:event,original_work_id:original,
  source_ref:src,continuity_root_id:root,continuity_revision:2,
  continuity_head_sha256:digest('b'),resume_event:{event_id:event,source_ref:src}};
 const caseCi={status:'EXACT_SIGNED_MAINTENANCE_SOURCE_CI_RED_GREEN_INDEPENDENTLY_ATTESTED',
  shift_id:shift,resume_event_id:event,source_ref:src,case_specific_ci_receipt_sha256:digest('f'),
  case_specific_frozen_red_attested:true,code_regression_green_verified:true,
  repair_executed:false,repair_installed:false,original_job_completed:false,
  installation_authorized:false,production_changed:false,new_shift_started:false};
 const full={...handoff,independent_internal_ci_verified:true,
  internal_maintenance_verifier_receipt_sha256:digest('f'),
  original_claim_admitted:true,independent_original_outcome_verified:true,
  universe_return_verified:true};
 const current={...checkpoint,shared_continuity_guard:{...verifiedGuard,
  owner_id:owner,shift_id:shift,read_only:true,execution_authorized:false,handoffs:[full]}};
 const inputs={graph,trigger,caseCi,continuityReturn:current};
 const proof=reconcile(inputs);
 assert.equal(proof.independent_resume_receipt_verified,true);
 assert.equal(proof.independent_resume_receipt_sha256,digest('f'));
 const verdict=assess({...args,verifiedContinuation:proof,continuityReturn:current,
  ownerPackets:{...packets,packets:[{...packets.packets[0],state:'APPROVED_ONCE',approved:true}]}});
 assert.equal(verdict.full_cycle_accepted,true);
 for(const change of [
  {trigger:{...trigger,dispatch_permitted:false}},
  {caseCi:{...caseCi,resume_event_id:null}},
  {caseCi:{...caseCi,case_specific_ci_receipt_sha256:digest('e')}},
  {caseCi:{...caseCi,production_changed:true}},
  {continuityReturn:{...current,shared_continuity_guard:{...current.shared_continuity_guard,revision:3}}},
  {continuityReturn:{...current,shared_continuity_guard:{...current.shared_continuity_guard,
    handoffs:[{...full,independent_internal_ci_verified:false}]}}}
 ])assert.equal(reconcile({...inputs,...change}),null);
});

test('an admitted non-PR original cannot be silently dropped from whole-cycle acceptance',()=>{
 const full={...handoff,independent_internal_ci_verified:true,original_claim_admitted:true,independent_original_outcome_verified:true,universe_return_verified:true};
 const next={status:'FINAL_LOOP_INDEPENDENT_NEXT_ACTION_EXECUTED_AND_VERIFIED',owner_id:owner,shift_id:shift,original_work_id:original,source_ref:src,continuity_root_id:root,independent_resume_receipt_verified:true};
 const connector={source_ref:'connector:calendar:dddddddd-dddd-4ddd-8ddd-dddddddddddd',original_work_id:'work:'+'2'.repeat(32),independent_source_proof_verified:true};
 const r=assess({...args,verifiedContinuation:next,graph:{...graph,jobs:[...graph.jobs,connector]},ownerPackets:{...packets,packets:[{...packets.packets[0],state:'APPROVED_ONCE',approved:true}]},continuityReturn:{...checkpoint,shared_continuity_guard:{...verifiedGuard,handoffs:[full]}}});
 assert.equal(r.full_cycle_accepted,false);assert.equal(r.unassessed_original_count,1);
 assert.equal(r.next_governed_action,'VERIFY_UNASSESSED_ORIGINAL_WITH_REGISTERED_INDEPENDENT_OUTCOME_ADAPTER');
});

test('typed connector original is covered without synthetic PR or learning evidence',()=>{
 const connector={source_ref:'connector:isolated-transactional:dddddddd-dddd-4ddd-8ddd-dddddddddddd',
 original_work_id:'work:'+'2'.repeat(32),original_kind:'REAL_REGISTERED_BUSINESS_ORIGINAL',independent_source_proof_verified:true,source_proof_sha256:digest('c')};
 const ch={...handoff,source_ref:connector.source_ref,original_work_id:connector.original_work_id,
  next_qualified_action:'RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY',original_claim_admitted:true,
  independent_original_outcome_verified:true,universe_return_verified:true};
 const input={...args,graph:{...graph,jobs:[connector]},continuityReturn:{...checkpoint,
  shared_continuity_guard:{...verifiedGuard,handoffs:[ch]}},ownerPackets:null};
 const r=assess(input);
 assert.equal(r.original_count,1);assert.equal(r.unassessed_original_count,0);
 assert.equal(r.original_reports[0].status,'FULL_CYCLE_PROVIDER_ORIGINAL_REQUIRES_INDEPENDENT_TERMINAL_READBACK');
 assert.equal(r.full_cycle_accepted,false);
 const receipt={schema:'reality-provider-neutral-original-settlement-v1',owner_id:owner,shift_id:shift,
 original_work_id:connector.original_work_id,source_ref:connector.source_ref,continuity_root_id:root,prior_revision:1,
 receipt_id:'dddddddd-dddd-4ddd-8ddd-dddddddddddd',universe_event_id:'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
 source_proof_sha256:connector.source_proof_sha256,acceptance_contract_sha256:digest('d'),verified_effect_count:1,
 independent_verifier_worker_run_id:'11111111-1111-4111-8111-111111111111',publisher_worker_run_id:'22222222-2222-4222-8222-222222222222',
 execution_authorized:false,production_changed:false};
 const terminal={status:'INDEPENDENT_PROVIDER_ORIGINAL_SETTLEMENT_READ_BACK',receipt,receipt_sha256:digest('e'),return_head_sha256:digest('b'),
 original_job_completed:true,independent_original_outcome_verified:true,universe_return_verified:true,read_only:true,execution_authorized:false,production_changed:false};
 const complete={...input,continuityReturn:{...checkpoint,shared_continuity_guard:{...verifiedGuard,handoffs:[{...ch,provider_terminal_receipt:terminal}]}}};
 assert.equal(assess(complete).original_reports[0].status,'FULL_CYCLE_PROVIDER_UNIVERSE_FEEDBACK_REQUIRED');
 const f={status:'FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY',owner_id:owner,shift_id:shift,continuity_root_id:root,
 continuity_head_sha256:digest('b'),revision:2,shared_continuity_guard_crosschecked:true,read_only:true,execution_authorized:false,
 observations:[{original_work_id:connector.original_work_id,source_ref:connector.source_ref,original_job_completed:true,
 independent_original_settlement_verified:true,execution_authorized:false,verified_experience:{parent_settlement_receipt_id:receipt.receipt_id,
 source_outcome_event_id:receipt.universe_event_id,learning_status:'RECORDED',policy_mutation_authorized:false}}]};
 const v=assess({...complete,universeFeedback:f});
 assert.equal(v.original_reports[0].status,'FULL_CYCLE_PROVIDER_VERIFIED_EXPERIENCE_CONTINUATION_REQUIRED');
 assert.equal(v.full_cycle_accepted,false);assert.equal(v.original_job_completed_by_evaluator,false);
});
