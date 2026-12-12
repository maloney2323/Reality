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
test('settlement with a generic continuation flag does not prove a later autonomous operation',()=>{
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
 assert.equal(r.full_cycle_accepted,false);
 assert.equal(r.status,'FULL_CYCLE_ACCEPTANCE_OPEN_WITH_EXACT_BLOCKERS');
 assert.equal(r.original_reports[0].stages.at(-1).verified,false);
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
  continuity_head_sha256:digest('b'),resume_event:{event_id:event,source_ref:src,original_work_id:original}};
 const caseCi={status:'EXACT_SIGNED_MAINTENANCE_SOURCE_CI_RED_GREEN_INDEPENDENTLY_ATTESTED',
  shift_id:shift,resume_event_id:event,source_ref:src,original_work_id:original,case_specific_ci_receipt_sha256:digest('f'),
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
 assert.equal(proof.continuation_scope,'TECHNICAL_CI_READBACK_ONLY');
 assert.equal(verdict.full_cycle_accepted,false);
 assert.equal(verdict.original_reports[0].status,'FULL_CYCLE_INDEPENDENT_NEXT_ACTION_REQUIRED');
 for(const change of [
  {trigger:{...trigger,dispatch_permitted:false}},
  {caseCi:{...caseCi,resume_event_id:null}},
  {caseCi:{...caseCi,original_work_id:'work:'+'7'.repeat(32)}},
  {trigger:{...trigger,resume_event:{...trigger.resume_event,original_work_id:'work:'+'7'.repeat(32)}}},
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
 assert.equal(r.next_governed_action,'RESUME_NEXT_AUTHORIZED_ACTION_WITH_SIGNED_VERIFIER_RECEIPT');
 assert.equal(r.original_reports[0].stages.at(-1).verified,false);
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

test('only a distinct canonical successor causally bound to persisted learning completes an original cycle',()=>{
 const id=c=>c.repeat(8)+'-'+c.repeat(4)+'-4'+c.repeat(3)+'-8'+c.repeat(3)+'-'+c.repeat(12);
 const ts=i=>'2026-12-01T00:00:0'+i+'Z';
 const next='work:'+'2'.repeat(32),nextSource='https://github.com/example/Reality/pull/32';
 const proof={status:'SIGNED_POST_SETTLEMENT_OPERATION_INDEPENDENTLY_VERIFIED',
  owner_id:owner,shift_id:shift,continuity_root_id:root,receipt_head_sha256:digest('b'),receipt_revision:2,
  prior_original_work_id:original,prior_source_ref:src,settlement_receipt_id:id('1'),settled_outcome_event_id:id('2'),
  universe_return_event_id:id('3'),learning_delta_hash:digest('8'),next_original_work_id:next,next_source_ref:nextSource,
  settled_operation_identity_sha256:digest('1'),next_operation_identity_sha256:digest('2'),
  canonical_operation_identity_verified:true,signed_wake_causality_sha256:digest('3'),
  wake_predecessor_learning_delta_sha256:digest('8'),
  wake_event_id:id('4'),claimed_worker_run_id:id('5'),independent_verifier_worker_run_id:id('6'),next_outcome_event_id:id('7'),
  next_qualified_action:'QUALIFY_NEXT_UNADMITTED_SOURCE',next_outcome_receipt_sha256:digest('9'),
  qualification_receipt_sha256:digest('a'),wake_claim_receipt_sha256:digest('c'),auto_trigger_consumed_return:true,
  next_action_qualified:true,wake_claim_verified:true,execution_verified:true,outcome_return_verified:true,
  read_only:true,execution_authorized:false,replay_authorized:false,production_changed:false,
  wake_queued_at:ts(3),wake_claimed_at:ts(4),execution_completed_at:ts(5),outcome_verified_at:ts(6)};
 const experience={learning_status:'RECORDED',learning_delta_persisted:true,policy_mutation_authorized:false,
  source_outcome_event_id:proof.settled_outcome_event_id,parent_settlement_receipt_id:proof.settlement_receipt_id,
  verified_experience_anchor:{return_event_id:proof.universe_return_event_id,effective_time:ts(1),assertion_time:ts(2),
   source_outcome_event_id:proof.settled_outcome_event_id,parent_settlement_receipt_id:proof.settlement_receipt_id},
  learning_chain_projection:{return_event_id:proof.universe_return_event_id,derived_delta_persisted:true,
   learning_delta:{learning_delta_hash:proof.learning_delta_hash,source_outcome_id:proof.settled_outcome_event_id}}};
 const verdict=(receipt,verifiedExperience=experience,settlement=null,{includeNext=true,successorReady=false}={})=>assess({...args,
  graph:{...graph,jobs:[...graph.jobs,...(includeNext?[{original_work_id:next,source_ref:nextSource,independent_source_proof_verified:true}]:[])]},
  ownerPackets:{...packets,packets:[{...packets.packets[0],state:'APPROVED_ONCE',approved:true},
   ...(successorReady?[{...packets.packets[0],packet_id:id('9'),source_ref:nextSource,parent_original_work_id:next,state:'APPROVED_ONCE',approved:true}]:[])]},
  universeFeedback:{status:'FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY',owner_id:owner,shift_id:shift,
   continuity_root_id:root,continuity_head_sha256:digest('b'),revision:2,shared_continuity_guard_crosschecked:true,
   read_only:true,execution_authorized:false,observations:[{original_work_id:original,source_ref:src,
    source_kind:'CANONICAL_FINAL_LOOP_ATOMIC_UNIVERSE_SETTLEMENT_READBACK',
    original_job_completed:true,independent_original_settlement_verified:true,execution_authorized:false,production_changed:false,
    settlement_receipt_id:proof.settlement_receipt_id,settlement_outcome_event_id:proof.settled_outcome_event_id,
    verified_experience:verifiedExperience},...(settlement?[settlement]:[])]},
  continuityReturn:{...checkpoint,shared_continuity_guard:{...verifiedGuard,handoffs:[
   {...handoff,original_claim_admitted:true,independent_internal_ci_verified:true,independent_original_outcome_verified:true,
    universe_return_verified:true,verified_post_settlement_continuation:receipt},
   ...(includeNext?[{...handoff,original_work_id:next,source_ref:nextSource,
    original_claim_admitted:successorReady,independent_internal_ci_verified:successorReady,
    independent_original_outcome_verified:!!settlement,universe_return_verified:!!settlement}]:[])]}}});
 const check=(...params)=>verdict(...params).original_reports[0];
 assert.equal(check(proof).full_cycle_accepted,true);
 const sameOriginal={...proof,next_original_work_id:original,next_source_ref:src};
 assert.equal(check(sameOriginal).full_cycle_accepted,true);
 const nextSettlement={original_work_id:next,source_ref:nextSource,
  source_kind:'CANONICAL_FINAL_LOOP_ATOMIC_UNIVERSE_SETTLEMENT_READBACK',
  original_job_completed:true,independent_original_settlement_verified:true,execution_authorized:false,production_changed:false,
  settlement_receipt_id:id('8'),settlement_outcome_event_id:proof.next_outcome_event_id};
 assert.equal(verdict(proof).two_receipt_same_shift_accepted,false);
 assert.equal(verdict(sameOriginal,experience,nextSettlement).two_receipt_same_shift_accepted,false);
 assert.equal(verdict(proof,experience,{...nextSettlement,settlement_receipt_id:proof.settlement_receipt_id}).two_receipt_same_shift_accepted,false);
 assert.equal(verdict(proof,experience,{...nextSettlement,settlement_outcome_event_id:id('0')}).two_receipt_same_shift_accepted,false);
 const completed=verdict(proof,experience,nextSettlement);
 assert.equal(completed.two_receipt_same_shift_accepted,true);
 assert.equal(completed.two_receipt_same_shift_proofs[0].next_settlement_receipt_id,nextSettlement.settlement_receipt_id);
 // An operation on the same original cannot certify the entire shift.
 const onlyOne=verdict(sameOriginal,experience,null,{includeNext:false});
 assert.equal(onlyOne.original_reports[0].full_cycle_accepted,true);
 assert.equal(onlyOne.two_receipt_same_shift_accepted,false);
 assert.equal(onlyOne.full_cycle_accepted,false);
 assert.equal(onlyOne.status,'FULL_CYCLE_ACCEPTANCE_OPEN_WITH_EXACT_BLOCKERS');
 assert.notEqual(onlyOne.next_governed_action,'FULL_CYCLE_ACCEPTED');
 // A second settlement may not bypass its own authority, admission or CI.
 assert.equal(completed.full_cycle_accepted,false);
 const both=verdict(proof,experience,nextSettlement,{successorReady:true});
 assert.equal(both.two_receipt_same_shift_accepted,true);
 assert.equal(both.full_cycle_accepted,true);
 assert.equal(both.status,'FULL_CYCLE_INDEPENDENT_ACCEPTANCE_PASS');
 assert.equal(both.next_governed_action,'FULL_CYCLE_ACCEPTED');
 for(const invalid of [null,{...nextSettlement,settlement_receipt_id:proof.settlement_receipt_id},
  {...nextSettlement,settlement_outcome_event_id:id('0')}]){
  const bad=verdict(proof,experience,invalid,{successorReady:true});
  assert.equal(bad.full_cycle_accepted,false);
  assert.notEqual(bad.next_governed_action,'FULL_CYCLE_ACCEPTED');
 }
 for(const target of [proof,sameOriginal]){
  assert.equal(check({...target,next_operation_identity_sha256:target.settled_operation_identity_sha256}).full_cycle_accepted,false);
  assert.equal(check({...target,canonical_operation_identity_verified:false}).full_cycle_accepted,false);
  assert.equal(check({...target,wake_predecessor_learning_delta_sha256:digest('7')}).full_cycle_accepted,false);
 }
 assert.equal(check({...sameOriginal,next_source_ref:nextSource}).full_cycle_accepted,false);
 for(const broken of [{shift_id:id('0')},{wake_claim_verified:false},{execution_verified:false},{outcome_return_verified:false},
  {wake_queued_at:ts(1)},{learning_delta_hash:digest('d')},{next_outcome_event_id:proof.wake_event_id},
  {replay_authorized:true},{settlement_receipt_id:id('0')},{independent_verifier_worker_run_id:proof.claimed_worker_run_id}])
  assert.equal(check({...proof,...broken}).full_cycle_accepted,false);
 assert.equal(check(proof,{...experience,learning_delta_persisted:false}).full_cycle_accepted,false);
 assert.equal(check(null).full_cycle_accepted,false);
});

test('exact prepared CI changes the next proof demand without inheriting historical dispatch',async()=>{
 const action='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY';
 const prepared={status:'EXACT_PREPARED_FROZEN_CI_ADMISSION_REQUIRED',next_qualified_action:action,
  owner_id:owner,shift_id:shift,original_work_id:original,source_ref:src,continuity_root_id:root,
  continuity_revision:2,continuity_head_sha256:digest('b'),source_proof_sha256:digest('a'),source_head_sha:'a'.repeat(40),
  maintenance_id:owner,preparation_event_id:root,preparation_worker_run_id:shift,preparation_receipt_sha256:digest('c'),
  frozen_test_source_sha256:digest('d'),target_source_path:'src/reality-runtime.js',target_source_blob_sha:'e'.repeat(40),
  read_only:true,independent_admission_verified:false,ci_provider_dispatch_authorized:false,
  historical_dispatch_permitted:false,independent_ci_verified:false,execution_authorized:false,replay_authorized:false,
  external_publication_authorized:false,installation_authorized:false,original_job_completed:false,production_changed:false};
 const run=proof=>assess({...args,graph:{...graph,jobs:[{...graph.jobs[0],source_proof_sha256:digest('a')}]},
  continuityReturn:{...checkpoint,shared_continuity_guard:{...verifiedGuard,
   handoffs:[{...handoff,prepared_frozen_ci_admission:proof}]}}});
 const verdict=run(prepared);
 assert.equal(verdict.next_governed_action,action);
 assert.equal(verdict.original_reports[0].next_recovery_action,action);
 assert.equal(verdict.original_reports[0].stages.find(x=>x.name==='Internal frozen-case CI')?.verified,false);
 assert.equal(verdict.full_cycle_accepted,false);
 for(const drift of [{original_work_id:'work:'+'8'.repeat(32)},{shift_id:owner},{continuity_revision:1},
  {source_proof_sha256:digest('f')},{ci_provider_dispatch_authorized:true},{independent_admission_verified:true}])
  assert.notEqual(run({...prepared,...drift}).next_governed_action,action);
 const {verifySharedFinalLoopContinuityGuard}=await import('../src/reality-final-loop-signed-worker-bridge-v1.js');
 const jobs=[{...graph.jobs[0],source_proof_sha256:digest('a')}];
 const canon={...graph,jobs,continuity_root_id:root,continuity_head_sha256:digest('b'),
  frozen_shift_scope_sha256:digest('d'),revision:2};
 const guarded=(evidence)=>verifySharedFinalLoopContinuityGuard({p:canon,graph:{...graph,jobs},shiftId:shift,g:{
  ...canon,schema:'reality-shared-cross-layer-continuity-handoff-v1',
  status:'FINAL_LOOP_SHARED_CONTINUITY_HANDOFF_PROOF_GAP',handoff_observation_sha256:digest('f'),
  first_signal_anchor_verified:true,worldline_parent_links_verified:true,shift_scope_authority_event_present:true,
  verified_evidence_event_count:1,read_only:true,execution_authorized:false,transition_committed:false,
  executor_invoked:false,installation_authorized:false,original_job_completed:false,production_changed:false,
  no_new_executable_authority:true,unverified_handoffs:1,obligations:[{...handoff,
   qualifier_digest_verified:false,execution_permitted_by_handoff:false,prepared_frozen_ci_admission:evidence}]
 }});
 const diagnostic=guarded(prepared);
 assert.equal(diagnostic.status,'FINAL_LOOP_SHARED_CONTINUITY_PREPARED_CI_ADMISSION_REQUIRED');
 assert.equal(diagnostic.execution_authorized,false);
 assert.equal(diagnostic.next_governed_action,action);
 assert.equal(diagnostic.prepared_frozen_ci_admission.frozen_test_source_sha256,digest('d'));
 assert.equal(diagnostic.prepared_frozen_ci_admission.target_source_path,'src/reality-runtime.js');
 assert.equal(diagnostic.prepared_frozen_ci_admission.target_source_blob_sha,'e'.repeat(40));
 for(const bad of [{frozen_test_source_sha256:undefined},{frozen_test_source_sha256:'invalid'},
  {target_source_path:'src/../package.js'},{target_source_path:['src/reality-runtime.js']},
  {target_source_blob_sha:undefined}])
  assert.equal(guarded({...prepared,...bad}).status,'FINAL_LOOP_SHARED_CONTINUITY_SCOPE_OR_PROOF_INVALID');

 assert.equal(guarded({...prepared,source_ref:src+'-foreign'}).status,'FINAL_LOOP_SHARED_CONTINUITY_SCOPE_OR_PROOF_INVALID');
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const workerRunId='77777777-7777-4777-8777-777777777777';
 const eventId='88888888-8888-4888-8888-888888888888',runningSha='e'.repeat(40);
 const select=ingress=>Universe.selectClaimedPreparedCiDispatch({
  ingress,graph:{owner_id:owner},workerRunId,eligible:true,
  env:{VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_SHA:runningSha,
   REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
   REALITY_EXACT_PREPARED_CI_DISPATCH_ENABLED:'true',
   REALITY_SIGNED_WORKER_RELEASE_ATTESTATION_ENABLED:'true',
   REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:action},
  delivery:{kind:'RESUME',event_id:eventId,release_sha:runningSha,owner_id:owner,shift_id:shift},
  claim:{status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',worker_run_id:workerRunId,
   event_id:eventId,shift_id:shift,original_work_id:original,source_ref:src,
   execution_authorized:false,original_job_completed:false,production_changed:false,
   ledger_return_only:false,investigation_only:false,independent_review_only:false,terminal_technical_evidence_only:false},
  wake:{status:'SHIFT_WORKER_PULSE_DURABLY_RECORDED',shift_id:shift,installation_authorized:false}
 });
 assert.equal(select(diagnostic)?.next_qualified_action,action);
 const verified={status:'EXACT_PRIVATE_CI_ASSERTION_RETURN_VERIFIED_FOR_QUALIFICATION',
  ...Object.fromEntries(['owner_id','shift_id','original_work_id','source_ref','continuity_head_sha256',
   'continuity_revision','preparation_receipt_sha256','frozen_test_source_sha256'].map(k=>[k,prepared[k]])),
  approval_request_id:root,assertion_receipt_sha256:digest('8'),read_only:true,
  execution_authorized:false,installation_authorized:false,replay_authorized:false,
  original_job_completed:false,production_changed:false};
 for(const [asserted_outcome,next_qualified_action,stage] of [
  ['REVIEWED_ASSERTION_REPRODUCED','QUALIFY_EXACT_PRIVATE_CI_REFINEMENT_NO_REPLAY','VERIFIED_FAILURE_AWAITING_REFINEMENT_QUALIFICATION'],
  ['REVIEWED_ASSERTION_PASSED','VERIFY_EXACT_PRIVATE_CI_CORRECTION_FOR_INSTALL_REVIEW','VERIFIED_PASS_AWAITING_CORRECTION_QUALIFICATION']
 ]){
  const receipt={...verified,asserted_outcome,next_qualified_action};
  const scoped={...prepared,verified_assertion_return:receipt};
  const status=run(scoped);
  assert.equal(status.next_governed_action,next_qualified_action);
  assert.equal(status.original_reports[0].next_recovery_action,next_qualified_action);
  const ci=status.original_reports[0].stages.find(x=>x.name==='Internal frozen-case CI');
  assert.equal(ci.status,stage);
  assert.equal(ci.verified,false);
  assert.equal(status.full_cycle_accepted,false);
  const result=guarded(scoped);
  assert.equal(result.status,'FINAL_LOOP_SHARED_CONTINUITY_PRIVATE_CI_QUALIFICATION_DUE');
  assert.equal(result.next_governed_action,next_qualified_action);
  assert.equal(result.execution_authorized,false);
  assert.equal(result.replay_authorized,false);
  assert.equal(select(result),null);
  // Even an old caller reusing its exact admission envelope cannot replay
  // a completed receipt once the independently verified verdict is present.
  assert.equal(select({...diagnostic,prepared_frozen_ci_admission:result.prepared_frozen_ci_admission}),null);
  for(const drift of [{original_work_id:'work:'+'0'.repeat(32)},{continuity_revision:3},
   {frozen_test_source_sha256:digest('0')},{installation_authorized:true},{replay_authorized:true},
   {assertion_receipt_sha256:'unverified'},{next_qualified_action:action}]){
   const bad={...scoped,verified_assertion_return:{...receipt,...drift}};
   assert.notEqual(run(bad).next_governed_action,next_qualified_action);
   assert.equal(guarded(bad).status,'FINAL_LOOP_SHARED_CONTINUITY_SCOPE_OR_PROOF_INVALID');
  }
 }

});
