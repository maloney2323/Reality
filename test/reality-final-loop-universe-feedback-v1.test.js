import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Universe} from '../src/reality-universe-interface-v1.js';
import {projectFinalLoopUniverseFeedback as feedback}
 from '../src/reality-final-loop-universe-feedback-v1.js';
const owner='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const shift='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const root='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const universe='dddddddd-dddd-4ddd-8ddd-dddddddddddd';
const receipt='eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee';
const pr307='https://github.com/maloney2323/Reality/pull/307';
const pr308='https://github.com/maloney2323/Reality/pull/308';
const work='work:'+'1'.repeat(32);
const hash=c=>'sha256:'+c.repeat(64);
const obligations=[{
 original_work_id:work,source_ref:pr307,
 decision:'RECOVER',next_governed_action:
  'RECONCILE_EXISTING_PARENT_BLOCKER_AND_REQUIRE_EXACT_ACCEPTANCE',
 action_executed:false,settlement_committed:false
},{
 original_work_id:null,source_ref:pr308,
 decision:'SUSPEND',next_governed_action:
  'QUALIFY_DISTINCT_PARENT_ORIGINAL_BEFORE_CHILD_REVIEW',
 action_executed:false,settlement_committed:false
}];
const view={
 status:'FINAL_LOOP_OWNER_TIME_AND_EXECUTIVE_EVIDENCE_READY',
 read_only:true,owner_id:owner,shift_id:shift,
 continuity_head_sha256:hash('1'),
 original_job_completed:false,
 canonical_continuity_handoff:{
  status:'CANONICAL_HANDOFF_CARRIED_WITH_UNFINISHED_PROOFS',
  canonical_handoff_verified:true,read_only:true,
  continuity_root_id:root,continuity_head_sha256:hash('1'),
  revision:3,original_job_completed:false
 },
 time_horizon:{
  status:'FINAL_LOOP_TIME_HORIZONS_PROJECTED_READ_ONLY',
  execution_authorized:false,original_job_completed:false,
  present:{owner_id:owner,shift_id:shift,continuity_root_id:root,
   continuity_head_sha256:hash('1'),revision:3,obligations}
 }
};
const outcomes=(items=[])=>({
 status:'FINAL_LOOP_SAME_OWNER_PARENT_OUTCOMES_INDEPENDENTLY_READ',
 owner_id:owner,shift_id:shift,read_only:true,
 owner_scope_verified:true,execution_authorized:false,
 outcomes:items,parent_delivery_count:items.length,
 verified_parent_count:items.filter(x=>x.original_job_completed).length,
 unfinished_parent_count:items.filter(x=>!x.original_job_completed).length
});
const verified={
 original_work_id:work,source_ref:pr307,
 source_manifest_sha256:hash('5'),
 status:'INDEPENDENTLY_SETTLED_UNIVERSE_PAST',
 independent_universe_verified:true,original_job_completed:true,
 verified_provider_comment_url:pr307+'#issuecomment-123',
 verified_universe_outcome_event_id:universe,
 parent_settlement_receipt_id:receipt
};
test('empty independently read Universe still preserves unresolved original and source',()=>{
 const r=feedback({canonicalView:view,parentOutcomes:outcomes()});
 assert.equal(r.status,'FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY');
 assert.equal(r.verified_parent_count,0);
 assert.equal(r.unfinished_obligation_count,2);
 assert.equal(r.universe_readback_verified,true);
 assert.equal(r.original_job_completed,false);
 assert.equal(r.execution_authorized,false);
 assert.equal(r.universe_is_not_a_second_truth_ledger,true);
 assert.equal(r.continuity_head_sha256,hash('1'));
 assert.equal(r.observations.length,2);
 assert.equal(r.observations[0].original_job_completed,false);
 assert.equal(r.observations[1].original_work_id,null);
});
test('independent Universe receipt becomes verified Past but does not close entire shift',()=>{
 const r=feedback({canonicalView:view,parentOutcomes:outcomes([verified])});
 assert.equal(r.status,'FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY');
 assert.equal(r.verified_parent_count,1);
 assert.equal(r.unfinished_obligation_count,1);
 assert.equal(r.original_job_completed,false);
 assert.equal(r.shift_completed,false);
 assert.equal(r.verified_outcomes[0].universe_outcome_event_id,universe);
 assert.equal(r.observations[0].event_kind,
  'owner_independent_original_job_final_receipt');
 assert.equal(r.observations[0].independent_original_settlement_verified,true);
 assert.equal(r.observations[1].original_job_completed,false);
});
test('reviewed recovery can guide next step, never self-authorize it',()=>{
 const recoveryGuidance={
  status:'FINAL_LOOP_OWNER_CANONICAL_RECOVERY_GUIDANCE_READY',
  owner_id:owner,shift_id:shift,
  continuity_head_sha256:hash('1'),
  read_only:true,recovery_verified:false,original_job_completed:false,
  original_work_id:work,source_ref:pr307,
  future:{
   next_governed_action:'PREPARE_EXACT_SOURCE_BOUND_OWNER_APPROVAL_PACKET',
   automatically_executable:false
  }
 };
 const r=feedback({canonicalView:view,parentOutcomes:outcomes(),
  recoveryGuidance});
 assert.equal(r.next_attention.original_work_id,work);
 assert.equal(r.next_attention.next_governed_action,
  'PREPARE_EXACT_SOURCE_BOUND_OWNER_APPROVAL_PACKET');
 assert.equal(r.action_dispatched,false);
 assert.equal(r.owner_approval_granted,false);
 assert.equal(r.observations[0].summary.includes('No owner consent'),true);
});
test('foreign owner, forged outcome, broken continuity head and missing readback fail closed',()=>{
 const cases=[
  {canonicalView:{...view,owner_id:root},parentOutcomes:outcomes()},
  {canonicalView:{...view,continuity_head_sha256:hash('2')},
   parentOutcomes:outcomes()},
  {canonicalView:view,parentOutcomes:undefined},
  {canonicalView:view,parentOutcomes:outcomes([{
   ...verified,verified_universe_outcome_event_id:null}])},
  {canonicalView:view,parentOutcomes:outcomes([{
   ...verified,source_ref:pr308}])},
  {canonicalView:view,parentOutcomes:outcomes([verified,verified])},
  {canonicalView:view,parentOutcomes:outcomes([{
   ...verified,original_job_completed:false}])}
 ];
 for(const c of cases){
  const r=feedback(c);
  assert.notEqual(r.status,
   'FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY');
  assert.equal(r.execution_authorized,false);
  assert.equal(r.original_job_completed,false);
 }
});
test('owner and Chat use one optional authenticated Universe feedback projection',()=>{
 const ownerApi=readFileSync(new URL(
  '../api/reality/personal-time-horizon.js',import.meta.url),'utf8');
 const chat=readFileSync(new URL(
  '../api/reality/personal-chat.js',import.meta.url),'utf8');
 assert.match(ownerApi,/projectFinalLoopOperationalIntelligence/);
 assert.match(ownerApi,/final_loop_universe_feedback:finalLoopUniverseFeedback/);
 assert.match(ownerApi,/REALITY_FINAL_LOOP_UNIVERSE_FEEDBACK_ENABLED/);
 assert.match(chat,/readChatOwnerTimeHorizonEvidence/);
 assert.match(ownerApi,/export async function readChatOwnerTimeHorizonEvidence/);
 assert.match(ownerApi,/readOwnerTimeHorizonEvidence\(\{ownerId,db,call:boundedCall/);
 assert.match(chat,/Universe\.projectOwnerScopedFinalLoopObservations\(\{/);
 assert.match(chat,/\.\.\.finalLoopUniverseObservations/);
 assert.match(chat,/ownerId:session\.user_id,shiftId:verifiedOwnerShift\?\.active_owner_shift_id/);
 assert.doesNotMatch(chat,/reality_record_final_loop_parent_settlement_v1/);
});


const feedbackEnv={VERCEL_ENV:'preview',REALITY_FINAL_LOOP_UNIVERSE_FEEDBACK_ENABLED:'true'};
const signedView={...view,status:'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING',revision:3,
 shared_continuity_guard:{status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',owner_id:owner,shift_id:shift,
  continuity_root_id:root,continuity_head_sha256:hash('1'),revision:3,observation_sha256:hash('9'),read_only:true,execution_authorized:false,
  transition_committed:false,original_job_completed:false,handoffs:[
   {source_ref:pr307,original_work_id:work,continuity_identity_verified:true,execution_authorized:false,
    independent_original_outcome_verified:true,universe_return_verified:true,qualifier_digest_verified:true},
   {source_ref:pr308,original_work_id:null,continuity_identity_verified:true,execution_authorized:false,universe_return_verified:false}]}};

test('signed worker reuses the exact owner Universe readback without invoking authority',async()=>{
 const calls=[];
 const result=await Universe.readSignedPostActionUniverseFeedback({
  ingress:signedView.shared_continuity_guard,env:feedbackEnv,
  readCurrentContinuity:async()=>{calls.push('fresh-continuity');return signedView;},
  call:async(_db,rpc,args)=>{
   calls.push(rpc);assert.equal(rpc,'reality_read_owner_final_loop_parent_outcomes_v1');
   assert.deepEqual(args,{p_owner_id:owner,p_shift_id:shift});
   return outcomes([verified]);
  }});
 assert.deepEqual(calls,['fresh-continuity','reality_read_owner_final_loop_parent_outcomes_v1']);
 assert.equal(result.feedback.status,'FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY');
 assert.equal(result.feedback.verified_parent_count,1);
 assert.equal(result.feedback.execution_authorized,false);
 assert.equal(result.feedback.original_job_completed,false);
});

test('owner and signed worker resolve identical Universe facts from one canonical head',()=>{
 const ownerRead=feedback({canonicalView:view,parentOutcomes:outcomes([verified])});
 const workerRead=feedback({
  canonicalView:{...view,status:'FINAL_LOOP_ORIGINAL_GOAL_ACCEPTANCE_PENDING'},
  parentOutcomes:{...outcomes([verified]),
   status:'FINAL_LOOP_OWNER_PARENT_OUTCOMES_READ_ONLY'}
 });
 assert.equal(ownerRead.status,
  'FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY');
 assert.deepEqual(workerRead,ownerRead);
 assert.equal(workerRead.execution_authorized,false);
 assert.equal(workerRead.shift_completed,false);
});


test('Universe rejects settlement not reconciled by the shared continuity verifier',()=>{
 const guard={
  status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',
  owner_id:owner,shift_id:shift,continuity_root_id:root,
  continuity_head_sha256:hash('1'),revision:3,observation_sha256:hash('9'),
  read_only:true,execution_authorized:false,
  transition_committed:false,original_job_completed:false,
  handoffs:[
   {source_ref:pr307,original_work_id:work,
    continuity_identity_verified:true,execution_authorized:false,
    independent_original_outcome_verified:false,
    universe_return_verified:false},
   {source_ref:pr308,original_work_id:null,
    continuity_identity_verified:true,execution_authorized:false,
    universe_return_verified:false}
  ]
 };
 const synced={...view,time_horizon:{...view.time_horizon,
  present:{...view.time_horizon.present,revision:3}}};
 const okay=feedback({canonicalView:synced,
  parentOutcomes:outcomes(),sharedContinuityGuard:guard});
 assert.equal(okay.status,'FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY');
 assert.equal(okay.shared_continuity_guard_crosschecked,true);
 assert.equal(okay.original_job_completed,false);
 const invented=feedback({canonicalView:synced,
  parentOutcomes:outcomes([verified]),sharedContinuityGuard:guard});
 assert.equal(invented.status,
  'FINAL_LOOP_UNIVERSE_INDEPENDENT_SETTLEMENT_NOT_RECONCILED');
 const foreign=feedback({canonicalView:synced,parentOutcomes:outcomes(),
  sharedContinuityGuard:{...guard,continuity_head_sha256:hash('2')}});
 assert.equal(foreign.status,'FINAL_LOOP_UNIVERSE_SHARED_CONTINUITY_PROOF_MISMATCH');
});


test('owner Chat and temporal Universe readback require same service-only Continuity guard',()=>{
 const ownerTime=readFileSync(new URL(
  '../api/reality/personal-time-horizon.js',import.meta.url),'utf8');
 const chat=readFileSync(new URL(
  '../api/reality/personal-chat.js',import.meta.url),'utf8');
 assert.match(ownerTime,/reality_read_final_loop_shared_continuity_guard_v1/);
 assert.match(ownerTime,/final_loop_shared_continuity_guard:finalLoopSharedContinuityGuard/);
 assert.match(ownerTime,/sharedContinuityGuard:finalLoopSharedContinuityGuard\.status/);
 assert.match(ownerTime,/REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED/);
 // Guard validation has moved from the Chat consumer into Universe.
 const universe=readFileSync(new URL(
  '../src/reality-universe-interface-v1.js',import.meta.url),'utf8');
 assert.match(chat,/Universe\.projectOwnerScopedFinalLoopObservations\(\{/);
 assert.match(chat,/ownerId:session\.user_id,shiftId:verifiedOwnerShift\?\.active_owner_shift_id/);
 assert.match(chat,/requireSharedGuard:process\.env\.REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED==='true'/);
 const projection=universe.slice(universe.indexOf('function projectOwnerScopedFinalLoopObservations'),universe.indexOf('export const Universe='));
 assert.match(projection,/const g=ownerTime\?\.final_loop_shared_continuity_guard/);
 assert.match(projection,/g\?\.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'/);
 assert.match(projection,/f\.owner_id!==ownerId\|\|f\.shift_id!==shiftId/);
 assert.match(projection,/f\.shared_continuity_guard_crosschecked!==true/);
 assert.match(projection,/g\.continuity_head_sha256!==f\.continuity_head_sha256\|\|g\.revision!==f\.revision/);
 assert.doesNotMatch(ownerTime,/cron\.schedule\(|net\.http_post/);
});


test('Universe fences temporal projections from an earlier continuity revision or head',()=>{
 for(const change of [{revision:2},{continuity_head_sha256:hash('2')}]) {
  const stale={...view,time_horizon:{...view.time_horizon,
   present:{...view.time_horizon.present,...change}}};
  const r=feedback({canonicalView:stale,parentOutcomes:outcomes([verified])});
  assert.equal(r.status,'FINAL_LOOP_UNIVERSE_CANONICAL_CONTINUITY_UNVERIFIED');
  assert.equal(r.execution_authorized,false);
  assert.equal(r.original_job_completed,false);
 }
});

test('worker only refreshes Universe and executive priorities from fresh same-worldline evidence',async()=>{
 let reads=0;
 const nextView={...signedView,continuity_head_sha256:hash('2'),revision:4,
  canonical_continuity_handoff:{...signedView.canonical_continuity_handoff,continuity_head_sha256:hash('2'),revision:4},
  time_horizon:{...signedView.time_horizon,present:{...signedView.time_horizon.present,continuity_head_sha256:hash('2'),revision:4}},
  shared_continuity_guard:{...signedView.shared_continuity_guard,continuity_head_sha256:hash('2'),revision:4}};
 const read=(current,checkpoint)=>Universe.readSignedPostActionUniverseFeedback({
  env:feedbackEnv,ingress:signedView.shared_continuity_guard,checkpoint,
  readCurrentContinuity:async()=>{reads++;return current;},
  call:async()=>outcomes([verified])});
 const result=await read(nextView);
 assert.equal(result.feedback.continuity_head_sha256,hash('2'));
 assert.equal(result.feedback.revision,4);
 assert.equal(result.feedback.execution_authorized,false);
 const foreign=await read({...nextView,shared_continuity_guard:{...nextView.shared_continuity_guard,continuity_root_id:shift}});
 assert.equal(foreign.feedback.status,'FINAL_LOOP_UNIVERSE_OUTCOME_READBACK_UNAVAILABLE');
 assert.equal(foreign.executive,null);
 const checkpoint=await read(nextView,{evidence_checkpoint_acknowledged:true});
 assert.equal(checkpoint.feedback.status,'FINAL_LOOP_UNIVERSE_CHECKPOINT_REBOUND_NEXT_WAKE_REQUIRED');
 assert.equal(checkpoint.executive,null);
 assert.equal(reads,2);
});

test('newly acknowledged atomic checkpoint defers Universe and executive publication until the next signed wake',async()=>{
 const r=await Universe.readSignedPostActionUniverseFeedback({
  env:feedbackEnv,ingress:signedView.shared_continuity_guard,
  checkpoint:{evidence_checkpoint_acknowledged:true,next_continuity_revision:4},
  readCurrentContinuity:async()=>assert.fail('stale wake attempted fresh Continuity read for publication'),
  call:async()=>assert.fail('stale wake attempted verified outcomes read for publication')
 });
 assert.equal(r.feedback.status,'FINAL_LOOP_UNIVERSE_CHECKPOINT_REBOUND_NEXT_WAKE_REQUIRED');
 assert.equal(r.executive,null);
});

test('terminal independent Universe outcome supersedes stale recovery guidance and returns attention to the next unfinished source',()=>{
 const guidance={status:'FINAL_LOOP_OWNER_CANONICAL_RECOVERY_GUIDANCE_READY',owner_id:owner,shift_id:shift,
  continuity_head_sha256:hash('1'),read_only:true,recovery_verified:false,original_job_completed:false,
  original_work_id:work,source_ref:pr307,future:{next_governed_action:'PREPARE_EXACT_SOURCE_BOUND_OWNER_APPROVAL_PACKET',automatically_executable:false}};
 const r=feedback({canonicalView:view,parentOutcomes:outcomes([verified]),recoveryGuidance:guidance});
 assert.equal(r.verified_parent_count,1);assert.equal(r.next_attention.source_ref,pr308);
 assert.equal(r.next_attention.original_work_id,null);assert.equal(r.action_dispatched,false);
});

test('durable verified experience crosses Signal Cleaner and constitutional learning only after matching independent return',()=>{
 const experience={schema:'reality-final-loop-verified-experience-v1',owner_id:owner,shift_id:shift,original_work_id:work,source_ref:pr307,
  source_outcome_event_id:universe,parent_settlement_receipt_id:receipt,independent_verifier_worker_run_id:root,
  observation:'ORIGINAL_INDEPENDENTLY_SETTLED',verification_status:'VERIFIED',result:'SUCCESS',expected:true,
  policy_mutation_authorized:false,capability_improvement_measured:false,execution_authorized:false,production_changed:false};
 const guard={status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',owner_id:owner,shift_id:shift,continuity_root_id:root,
  continuity_head_sha256:hash('1'),revision:3,observation_sha256:hash('9'),read_only:true,execution_authorized:false,transition_committed:false,
  original_job_completed:false,handoffs:[{source_ref:pr307,original_work_id:work,continuity_identity_verified:true,execution_authorized:false,
   independent_original_outcome_verified:true,universe_return_verified:true,qualifier_digest_verified:true},
   {source_ref:pr308,original_work_id:null,continuity_identity_verified:true,execution_authorized:false,universe_return_verified:false}]};
 const read=(e,g=guard)=>feedback({canonicalView:view,parentOutcomes:outcomes([{...verified,verified_experience:e}]),sharedContinuityGuard:g});
 const r=read(experience);
 assert.equal(r.status,'FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY');
 assert.equal(r.recorded_verified_experience_count,1);
 assert.equal(r.verified_experiences[0].learning_status,'RECORDED');
 assert.equal(r.verified_experiences[0].expectation_comparison.state,'INDETERMINATE_MISSING_EVIDENCE');
 assert.equal(r.verified_experiences[0].expectation_comparison.settlement_proven_by_comparison,false);
 assert.equal(r.verified_experiences[0].expectation_comparison.policy_mutation_authorized,false);
 assert.deepEqual(r.observations[0].verified_experience,r.verified_experiences[0]);
 assert.match(r.verified_experiences[0].signal_cleaner_transformation_receipt_id,/^tr:/);
 assert.equal(r.persistent_learning_improvement_verified,false);
 assert.equal(r.next_attention.source_ref,pr308);
 for(const e of [{...experience,owner_id:shift},{...experience,source_outcome_event_id:root},
  {...experience,policy_mutation_authorized:true},{...experience,capability_improvement_measured:true}])
  assert.equal(read(e).status,'FINAL_LOOP_UNIVERSE_VERIFIED_EXPERIENCE_SCOPE_CONFLICT');
 assert.equal(read(experience,null).status,'FINAL_LOOP_UNIVERSE_VERIFIED_EXPERIENCE_SCOPE_CONFLICT');
 assert.equal(read(null).recorded_verified_experience_count,0);
});


test('same guarded receipt enters subsequent Universe cognition without promoting authority',async()=>{
 const {projectOwnerRealityUniverseForChat}=await import('../src/reality-chat-universe-cognitive-projection-v1.js');
 const experience={schema:'reality-final-loop-verified-experience-v1',owner_id:owner,shift_id:shift,original_work_id:work,source_ref:pr307,
  source_outcome_event_id:universe,parent_settlement_receipt_id:receipt,independent_verifier_worker_run_id:root,
  observation:'ORIGINAL_INDEPENDENTLY_SETTLED',verification_status:'VERIFIED',result:'SUCCESS',expected:true,
  policy_mutation_authorized:false,capability_improvement_measured:false,execution_authorized:false,production_changed:false};
 const guard={status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',owner_id:owner,shift_id:shift,continuity_root_id:root,
  continuity_head_sha256:hash('1'),revision:3,observation_sha256:hash('9'),read_only:true,execution_authorized:false,transition_committed:false,
  original_job_completed:false,handoffs:[{source_ref:pr307,original_work_id:work,continuity_identity_verified:true,execution_authorized:false,
   independent_original_outcome_verified:true,universe_return_verified:true,qualifier_digest_verified:true},
   {source_ref:pr308,original_work_id:null,continuity_identity_verified:true,execution_authorized:false,universe_return_verified:false}]};
 const result=feedback({canonicalView:view,parentOutcomes:outcomes([{...verified,verified_experience:experience}]),sharedContinuityGuard:guard});
 const project=observations=>projectOwnerRealityUniverseForChat({rootId:root,worldlineId:root,worldId:'personal:chat:'+'a'.repeat(64),continuityHistory:[],currentObservations:observations}).cognition_context;
 const context=project(result.observations);
 assert.equal(context.verified_operational_experiences.length,1);
 assert.equal(context.verified_operational_experiences[0].source_outcome_event_id,universe);
 assert.equal(context.verified_operational_experiences[0].execution_authorized,false);
 const comparison=result.verified_experiences[0].expectation_comparison;
 assert.deepEqual(context.verified_operational_experiences[0].expectation_comparison,comparison);
 assert.equal(comparison.state,'INDETERMINATE_MISSING_EVIDENCE');
 const forged={...result.observations[0],verified_experience:{...result.observations[0].verified_experience,expectation_comparison:{...comparison,state:'ALIGNED',forecast_accuracy_measured:true,execution_authorized:true}}};
 assert.deepEqual(project([forged]).verified_operational_experiences[0].expectation_comparison,comparison);
 assert.equal(context.persistent_learning_improvement_verified,false);
 for(const patch of [{source_ref:pr308},{policy_mutation_authorized:true},{source_outcome_event_id:root},{capability_improvement_measured:true}])
  assert.equal(project([{...result.observations[0],verified_experience:{...result.observations[0].verified_experience,...patch}}]).verified_operational_experiences.length,0);
 const chat=readFileSync(new URL('../api/reality/personal-chat.js',import.meta.url),'utf8');
 assert.match(chat,/const finalLoopUniverseObservations=Universe\.projectOwnerScopedFinalLoopObservations\(/);
 assert.match(chat,/\.\.\.finalLoopUniverseObservations/);
 const universeInterface=readFileSync(new URL('../src/reality-universe-interface-v1.js',import.meta.url),'utf8');
 assert.match(chat,/finalLoopObservations:scopedReturn/);
 assert.match(universeInterface,/universe_feedback:finalLoopObservations\.length\?ownerTime\.final_loop_universe_feedback:/);
});


test('owner time, Chat, workforce, executive and signed worker consume the shared Universe entry point',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const {projectRealityFinalLoopExecutiveBrief}=await import('../src/reality-final-loop-executive-brief-v1.js');
 const {projectRealityEmployeeTimeInquiryContext}=await import('../src/reality-employee-time-inquiry-context-v1.js');
 assert.equal(Universe.projectRealityFinalLoopExecutiveBrief,projectRealityFinalLoopExecutiveBrief);
 assert.equal(Universe.projectRealityEmployeeTimeInquiryContext,projectRealityEmployeeTimeInquiryContext);
 assert.deepEqual(Universe.reconcile({canonicalView:view,parentOutcomes:outcomes([verified])}),feedback({canonicalView:view,parentOutcomes:outcomes([verified])}));
 for(const path of ['personal-chat','personal-time-horizon','personal-employee-roster','personal-employee-work-audit','governed-employee-shift-worker']){
  const source=readFileSync(new URL('../api/reality/'+path+'.js',import.meta.url),'utf8');
  assert.match(source,/import \{Universe\} from ['"]\.\.\/\.\.\/src\/reality-universe-interface-v1\.js['"]/);
 }
 assert.equal(Universe.projectRealityFinalLoopExecutiveBrief({}).execution_authorized,false);
 assert.throws(()=>Universe.projectRealityEmployeeTimeInquiryContext({ownerId:owner}),/OWNER_ROSTER_NOT_VERIFIED/);
});


test('employee Universe experience uses only same-owner guarded source receipt',async()=>{
 const {Universe:U}=await import('../src/reality-universe-interface-v1.js');
 const guard={status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',owner_id:owner,shift_id:shift,continuity_root_id:root,
  continuity_head_sha256:hash('1'),revision:3,observation_sha256:hash('9'),read_only:true,execution_authorized:false,transition_committed:false,
  original_job_completed:false,handoffs:[{source_ref:pr307,original_work_id:work,continuity_identity_verified:true,execution_authorized:false,
   independent_original_outcome_verified:true,universe_return_verified:true,qualifier_digest_verified:true},
   {source_ref:pr308,original_work_id:null,continuity_identity_verified:true,execution_authorized:false,universe_return_verified:false}]};
 const x={schema:'reality-final-loop-verified-experience-v1',owner_id:owner,shift_id:shift,original_work_id:work,source_ref:pr307,
  source_outcome_event_id:universe,parent_settlement_receipt_id:receipt,independent_verifier_worker_run_id:root,
  observation:'ORIGINAL_INDEPENDENTLY_SETTLED',verification_status:'VERIFIED',result:'SUCCESS',expected:true,
  policy_mutation_authorized:false,capability_improvement_measured:false,execution_authorized:false,production_changed:false};
 const f=feedback({canonicalView:view,parentOutcomes:outcomes([{...verified,verified_experience:x}]),sharedContinuityGuard:guard});
 const time={status:'REALITY_OWNER_TIME_HORIZON_READ_ONLY',owner_id:owner,owner_scope_verified:true,read_only:true,
  approved_new_work_by_read:false,shift_started_by_read:false,final_loop_universe_feedback:f,final_loop_shared_continuity_guard:guard};
 const got=U.projectEmployeeSourceExperience({ownerId:owner,sourceRef:pr307,time});
 assert.equal(got.verified_source_experiences.length,1);
 assert.equal(got.verified_source_experiences[0].disposition,'HISTORICAL_VERIFIED_SETTLEMENT_DO_NOT_REPLAY');
 // A historical settlement is not evidence of complete original intent.
 const signal=got.verified_source_experiences[0].operational_signal_integrity;
 assert.equal(signal.state,'INDETERMINATE_MISSING_EVIDENCE');
 assert.equal(signal.execution_authorized,false);
 const forged={...f,observations:f.observations.map(o=>({...o,
  operational_signal_integrity:{state:'ALIGNED',raw_original_intent_preserved:true,execution_authorized:true}}))};
 assert.deepEqual(U.projectEmployeeSourceExperience({ownerId:owner,sourceRef:pr307,
  time:{...time,final_loop_universe_feedback:forged}}).verified_source_experiences[0].operational_signal_integrity,signal);
 for(const patch of [{owner_id:shift},{final_loop_shared_continuity_guard:{...guard,revision:4}},
  {final_loop_universe_feedback:{...f,shared_continuity_guard_crosschecked:false}}])
  assert.equal(U.projectEmployeeSourceExperience({ownerId:owner,sourceRef:pr307,time:{...time,...patch}}).verified_source_experiences.length,0);
 assert.equal(U.projectEmployeeSourceExperience({ownerId:owner,sourceRef:pr308,time}).verified_source_experiences.length,0);
});


test('executive and employee use the same guarded experience rather than separate memory',async()=>{
 const {Universe:U}=await import('../src/reality-universe-interface-v1.js');
 const {projectGuardedUniverseExperience}=await import('../src/reality-final-loop-universe-feedback-v1.js');
 const guard={status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',owner_id:owner,shift_id:shift,continuity_root_id:root,
  continuity_head_sha256:hash('1'),revision:3,observation_sha256:hash('9'),read_only:true,execution_authorized:false,transition_committed:false,
  original_job_completed:false,handoffs:[{source_ref:pr307,original_work_id:work,continuity_identity_verified:true,execution_authorized:false,
   independent_original_outcome_verified:true,universe_return_verified:true,qualifier_digest_verified:true},
   {source_ref:pr308,original_work_id:null,continuity_identity_verified:true,execution_authorized:false,universe_return_verified:false}]};
 const x={schema:'reality-final-loop-verified-experience-v1',owner_id:owner,shift_id:shift,original_work_id:work,source_ref:pr307,
  source_outcome_event_id:universe,parent_settlement_receipt_id:receipt,independent_verifier_worker_run_id:root,
  observation:'ORIGINAL_INDEPENDENTLY_SETTLED',verification_status:'VERIFIED',result:'SUCCESS',expected:true,
  policy_mutation_authorized:false,capability_improvement_measured:false,execution_authorized:false,production_changed:false};
 const f=feedback({canonicalView:view,parentOutcomes:outcomes([{...verified,verified_experience:x}]),sharedContinuityGuard:guard});
 const shared=projectGuardedUniverseExperience({ownerId:owner,feedback:f,guard});
 assert.equal(shared.verified_experiences.length,1);
 assert.equal(shared.verified_experiences[0].operational_signal_integrity.state,'INDETERMINATE_MISSING_EVIDENCE');
 const h={...view.time_horizon,schema:'reality-final-loop-time-horizon-v1',installation_authorized:false,shift_completed:false,
  future:{status:'GOVERNED_PREPARATIONS_NOT_AUTHORIZED_EXECUTION',preparations:obligations.map(o=>({source_ref:o.source_ref,
   original_work_id:o.original_work_id,basis_decision:o.decision,proposed_next_action:o.next_governed_action,
   automatically_executable:false,expected_outcome_verified:false}))}};
 const ceo=U.projectRealityFinalLoopExecutiveBrief({timeHorizon:h,sharedContinuityGuard:guard,universeFeedback:f});
 assert.equal(ceo.status,'EXECUTIVE_SIGNED_SHIFT_PRIORITIES_READY');
 assert.deepEqual(ceo.universe_verified_experience,shared);assert.equal(ceo.verified_terminal_excluded_count,1);
 assert.equal(ceo.primary_attention.source_ref,pr308);assert.equal(ceo.execution_authorized,false);
 assert.equal(projectGuardedUniverseExperience({ownerId:shift,feedback:f,guard}).verified_experiences.length,0);
 assert.equal(projectGuardedUniverseExperience({ownerId:owner,feedback:{...f,observations:[f.observations[0],f.observations[0]]},guard}).verified_experiences.length,0);
});


test('Universe distributes one canonical operational return and rejects stale or foreign consumer scope',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const guard={status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',
  owner_id:owner,shift_id:shift,continuity_root_id:root,
  continuity_head_sha256:hash('1'),revision:3,observation_sha256:hash('9'),
  read_only:true,execution_authorized:false,transition_committed:false,original_job_completed:false,
  handoffs:[{source_ref:pr307,original_work_id:work,continuity_identity_verified:true,
   qualifier_digest_verified:true,independent_original_outcome_verified:true,
   universe_return_verified:true,execution_authorized:false},
   {source_ref:pr308,original_work_id:null,continuity_identity_verified:true,
    universe_return_verified:false,execution_authorized:false}]};
 const args={canonicalView:view,parentOutcomes:outcomes([verified]),sharedContinuityGuard:guard};
 const returned=Universe.projectFinalLoopOperationalIntelligence(args);
 assert.deepEqual(returned.feedback,feedback(args));
 assert.equal(returned.feedback.status,'FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY');
 assert.equal(returned.feedback.verified_parent_count,1);
 assert.deepEqual(returned.executive,Universe.projectRealityFinalLoopExecutiveBrief({
  timeHorizon:view.time_horizon,sharedContinuityGuard:guard,universeFeedback:returned.feedback}));
 assert.equal(returned.executive.execution_authorized,false);
 const time={status:'REALITY_OWNER_TIME_HORIZON_READ_ONLY',owner_id:owner,owner_scope_verified:true,
  read_only:true,approved_new_work_by_read:false,final_loop_universe_feedback:returned.feedback,
  final_loop_shared_continuity_guard:guard};
 const scope={ownerId:owner,shiftId:shift,time,requireSharedGuard:true};
 assert.deepEqual(Universe.projectOwnerScopedFinalLoopObservations(scope),returned.feedback.observations);
 for(const mismatch of [{ownerId:root},{shiftId:root},
  {time:{...time,owner_id:root}},
  {time:{...time,final_loop_shared_continuity_guard:null}},
  {time:{...time,final_loop_universe_feedback:{...returned.feedback,shared_continuity_guard_crosschecked:false}}},
  {time:{...time,final_loop_shared_continuity_guard:{...guard,revision:2}}},
  {time:{...time,final_loop_shared_continuity_guard:{...guard,continuity_head_sha256:hash('2')}}},
  {time:{...time,final_loop_universe_feedback:{...returned.feedback,execution_authorized:true}}},
  {time:{...time,final_loop_universe_feedback:{...returned.feedback,
   observations:[{...returned.feedback.observations[0],installation_authorized:true}]}}}])
  assert.deepEqual(Universe.projectOwnerScopedFinalLoopObservations({...scope,...mismatch}),[]);
 const rejected=Universe.projectFinalLoopOperationalIntelligence({...args,sharedContinuityGuard:{...guard,revision:2}});
 assert.equal(rejected.executive,null);
 assert.notEqual(rejected.feedback.status,'FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY');
});


test('existing operational anchors cross recovery and independent settlement without minting an original or claiming constraint alignment',async()=>{
 const {inspectOperationalSignalReturn}=await import('../src/reality-governed-fragmented-signal-cleaner-v0.1.js');
 const anchor={event_id:'11111111-1111-4111-8111-111111111111',content_sha256:hash('a'),lineage_sha256:hash('b'),assertion_time:'2026-12-01T12:00:00Z',source_proof_sha256:hash('5')};
 const h={source_ref:pr307,original_work_id:work,continuity_identity_verified:true,qualifier_digest_verified:true,execution_authorized:false,
  source_proof_sha256:hash('5'),original_signal_anchor:anchor,independent_original_outcome_verified:false,universe_return_verified:false,
  execution_spine_readback:{observations:[{event_id:'22222222-2222-4222-8222-222222222222'}]}};
 const guard={status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',owner_id:owner,shift_id:shift,continuity_root_id:root,
  continuity_head_sha256:hash('1'),revision:3,observation_sha256:hash('9'),read_only:true,execution_authorized:false,transition_committed:false,original_job_completed:false,
  shift_signal_anchor:{event_id:'33333333-3333-4333-8333-333333333333',worldline_id:root,content_sha256:hash('c'),lineage_sha256:hash('d')},
  handoffs:[h,{source_ref:pr308,original_work_id:null,continuity_identity_verified:true,execution_authorized:false,universe_return_verified:false}]};
 const args={guard,ownerId:owner,shiftId:shift,rootId:root,head:hash('1'),revision:3,sourceRef:pr307,originalWorkId:work};
 const first=inspectOperationalSignalReturn(args);
 assert.equal(first.original_anchor_event_id,anchor.event_id);
 assert.equal(first.recovery_observation_count,1);
 assert.equal(first.state,'INDETERMINATE_MISSING_EVIDENCE');
 assert.equal(first.execution_authorized,false);
 assert.equal(first.return_signal.parent_packet_id,null);
 assert.equal(first.return_signal.parent_continuity_event_id,anchor.event_id);
 assert.equal(first.return_signal.source,'OPERATIONAL_CONTINUITY_READBACK');
 assert.deepEqual(inspectOperationalSignalReturn(args),first);
 const settledGuard={...guard,handoffs:[{...h,independent_original_outcome_verified:true,universe_return_verified:true},guard.handoffs[1]]};
 const result=feedback({canonicalView:view,parentOutcomes:outcomes([verified]),sharedContinuityGuard:settledGuard});
 assert.equal(result.status,'FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY');
 const returned=result.observations[0].operational_signal_integrity;
 assert.equal(returned.original_anchor_event_id,anchor.event_id);
 assert.equal(returned.independent_settlement_receipt_linked,true);
 assert.equal(returned.state,'INDETERMINATE_MISSING_EVIDENCE');
 assert.equal(returned.raw_original_intent_preserved,null);
 assert.equal(returned.policy_mutation_authorized,false);
 for(const wrong of [{...args,head:hash('2')},{...args,sourceRef:pr308},{...args,guard:{...guard,handoffs:[{...h,source_proof_sha256:hash('6')}]}},{...args,guard:{...guard,shift_signal_anchor:null}}]){
  const r=inspectOperationalSignalReturn(wrong);
  assert.equal(r.state,'INDETERMINATE_MISSING_EVIDENCE');assert.equal(r.original_anchor_event_id,undefined);assert.equal(r.execution_authorized,false);
 }
});

function ownerReturnFixture(){
 const scope={owner_id:owner,shift_id:shift,continuity_root_id:root,continuity_head_sha256:hash('1'),revision:3,
  frozen_shift_scope_sha256:hash('3'),plan_fingerprint:hash('4')};
 const shared={schema:'reality-shared-cross-layer-continuity-handoff-v1',...scope,status:'FINAL_LOOP_SHARED_CONTINUITY_CHECKED',
  handoff_observation_sha256:hash('d'),first_signal_anchor_verified:true,worldline_parent_links_verified:true,
  shift_scope_authority_event_present:true,verified_evidence_event_count:1,read_only:true,
  execution_authorized:false,transition_committed:false,executor_invoked:false,installation_authorized:false,
  original_job_completed:false,production_changed:false,no_new_executable_authority:true,unverified_handoffs:0};
 const row=x=>({source_ref:x.source_ref,original_work_id:x.original_work_id,
  status:'CONTINUITY_OPEN_PENDING_PROOFS',continuity_identity_verified:true,execution_permitted_by_handoff:false,
  source_proof_verified:true,qualifier_digest_verified:true,original_work_universe_event_verified:true,
  qualifier_receipt_sha256:hash('7'),unresolved_proof_gates:[],executor_authorized_by_observation:false,
  original_claim_admitted:true,internal_maintenance_independent_frozen_ci_verified:false,
  independent_original_outcome_verified:false,universe_return_verified:false});
 const terminal={...row(obligations[0]),status:'INDEPENDENTLY_SETTLED_WITH_UNIVERSE',terminal_ledger_reconciled:true,
  independent_original_outcome_verified:true,universe_return_verified:true};
 const application={status:'VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION',...scope,continuity_revision:scope.revision,
  source_ref:terminal.source_ref,original_work_id:work,qualification_receipt_sha256:terminal.qualifier_receipt_sha256,
  universe_return_event_id:'11111111-1111-4111-8111-111111111111',parent_settlement_receipt_id:receipt,
  independent_verifier_worker_run_id:'22222222-2222-4222-8222-222222222222',
  return_lineage_sha256:hash('9'),return_content_sha256:hash('8'),next_action:'RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY',
  read_only:true,execution_authorized:false,replay_authorized:false,production_changed:false};
 return {scope,shared,row,terminal,application};
}

// Exercise the owner route, not just feedback with an already-projected guard.
// All reads below are synthetic; no worker, provider or settlement is invoked.
async function ownerReturnRead({scope,jobs,raw,parent=verified}){
 const {readOwnerTimeHorizonEvidence}=await import('../api/reality/personal-time-horizon.js');
 const now=Date.parse('2026-12-10T12:00:00Z');
 const proof={...scope,schema:'reality-final-loop-canonical-proof-readback-v1',
  status:'FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING',
  read_only:true,independent_owner_scope_verified:true,owner_acceptance_verified:false,
  acceptance_frozen:false,acceptance_contract_sha256:null,missing_proofs:[
   'FROZEN_CUSTOMER_ORIGINAL_ACCEPTANCE','EXACT_ORIGINAL_EFFECT_AUTHORITY',
   'SCHEDULED_WORKER_CAPACITY_ATTESTATION','INDEPENDENT_ORIGINAL_OUTCOME_AND_UNIVERSE_RECONCILIATION'],
  execution_authorized:false,installation_authorized:false,original_job_completed:false,
  production_changed:false,observed_at:new Date(now).toISOString(),
  jobs:jobs.map((j,i)=>({source_ref:j.source_ref,original_work_id:j.original_work_id,
   source_step_index:i+2,source_phase:'SOURCE_ADMITTED',native_next_governed_action:'GENERATE_AND_TEST_ORIGINAL',
   original_kind:'REAL_ENGINEERING_REPAIR_ORIGINAL',source_proof_sha256:hash('2'),independent_source_proof_verified:true,
   original_acceptance_verified:false,authority_proof_verified:false,capacity_proof_verified:false,
   final_outcome_verified:false,settlement_eligible:false,evidence_checkpoint_recorded_on_head:false}))};
 const responses={
  reality_read_owner_employee_shifts_v1:{status:'OWNER_SCOPED_EMPLOYEE_SHIFT_READBACK',
   work_installation_authorized_by_read:false,production_changed:false,verified_human_hours_saved:null,
   shifts:[{shift_id:shift,plan_fingerprint:scope.plan_fingerprint,status:'RUNNING',planned_end_at:'infinity',
    steps:Array.from({length:8},(_,i)=>({step_index:i+1,state:'QUEUED'}))}]},
  reality_read_current_final_loop_proof_envelope_v1:proof,
  reality_read_final_loop_shared_continuity_guard_v1:raw,
  reality_read_owner_final_loop_parent_outcomes_v1:{...outcomes([parent]),
   status:'FINAL_LOOP_OWNER_PARENT_OUTCOMES_READ_ONLY',shift_completed_by_read:false}};
 const env={VERCEL_ENV:'preview',REALITY_FINAL_LOOP_OWNER_TIME_VIEW_ENABLED:'true',
  REALITY_FINAL_LOOP_PARENT_OUTCOME_OWNER_VIEW_ENABLED:'true',REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED:'true',
  REALITY_FINAL_LOOP_UNIVERSE_FEEDBACK_ENABLED:'true'};
 return readOwnerTimeHorizonEvidence({ownerId:owner,db:{},env,now,call:async(_,name)=>responses[name]??null});
}

test('durable return anchor produces a stable Learning Chain projection, not a new signal or authority',async()=>{
 const e={schema:'reality-final-loop-verified-experience-v1',owner_id:owner,shift_id:shift,original_work_id:work,source_ref:pr307,
  source_outcome_event_id:universe,parent_settlement_receipt_id:receipt,independent_verifier_worker_run_id:root,
  observation:'ORIGINAL_INDEPENDENTLY_SETTLED',verification_status:'VERIFIED',result:'SUCCESS',expected:true,
  policy_mutation_authorized:false,capability_improvement_measured:false,execution_authorized:false,production_changed:false};
 const a={schema:'reality-verified-experience-anchor-v1',owner_id:owner,shift_id:shift,original_work_id:work,source_ref:pr307,
  source_outcome_event_id:universe,parent_settlement_receipt_id:receipt,independent_verifier_worker_run_id:root,
  return_event_id:'11111111-1111-4111-8111-111111111111',parent_event_id:'22222222-2222-4222-8222-222222222222',
  continuity_root_id:root,worldline_id:root,content_sha256:hash('3'),lineage_sha256:hash('4'),prior_lineage_sha256:hash('5'),
  assertion_time:'2026-12-01T12:00:00.000Z',effective_time:'2026-12-01T12:00:00.000Z',
  read_only:true,execution_authorized:false,policy_mutation_authorized:false};
 const g={status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',owner_id:owner,shift_id:shift,continuity_root_id:root,
  continuity_head_sha256:hash('1'),revision:3,observation_sha256:hash('9'),read_only:true,execution_authorized:false,transition_committed:false,
  original_job_completed:false,handoffs:[{source_ref:pr307,original_work_id:work,continuity_identity_verified:true,
   qualifier_digest_verified:true,independent_original_outcome_verified:true,universe_return_verified:true,execution_authorized:false},
   {source_ref:pr308,original_work_id:null,continuity_identity_verified:true,universe_return_verified:false,execution_authorized:false}]};
 const read=(anchor,guard=g)=>feedback({canonicalView:view,parentOutcomes:outcomes([{...verified,verified_experience:e,verified_experience_anchor:anchor}]),sharedContinuityGuard:guard});
 const f=read(a),x=f.verified_experiences[0],c=x.learning_chain_projection;
 assert.equal(c.status,'LEARNING_DELTA_DERIVED_FROM_DURABLE_VERIFIED_SETTLEMENT');
 assert.equal(c.verified_outcome.execution_receipt_hash,null);
 assert.equal(c.verified_outcome.prior_state_kind,'CANONICAL_CONTINUITY_LEDGER_HEAD_NOT_MODEL_STATE');
 assert.equal(c.learning_delta.source_outcome_id,universe);
 assert.equal(c.learning_delta.source_outcome_hash,c.verified_outcome.outcome_hash);
 assert.equal(c.learning_delta.changed_claims[0].disposition,'DO_NOT_REPLAY_SETTLED_ORIGINAL');
 assert.equal(c.derived_delta_persisted,false);assert.equal(c.next_qualification_application_verified,false);
 assert.equal(c.policy_mutation_authorized,false);assert.equal(c.capability_improvement_measured,false);
 assert.deepEqual(read(a).verified_experiences[0],x);
 const {projectGuardedUniverseExperience}=await import('../src/reality-final-loop-universe-feedback-v1.js');
 assert.deepEqual(projectGuardedUniverseExperience({ownerId:owner,feedback:f,guard:g}).verified_experiences[0].learning_chain_projection,c);
 const {projectOwnerRealityUniverseForChat}=await import('../src/reality-chat-universe-cognitive-projection-v1.js');
 const cognition=projectOwnerRealityUniverseForChat({rootId:root,worldlineId:root,worldId:'personal:chat:'+'a'.repeat(64),continuityHistory:[],currentObservations:f.observations}).cognition_context;
 assert.deepEqual(cognition.verified_operational_experiences[0].learning_chain_projection,c);
 assert.equal(f.next_attention.source_ref,pr308);
 for(const bad of [null,{...a,owner_id:shift},{...a,continuity_root_id:shift},{...a,parent_settlement_receipt_id:root},{...a,content_sha256:'bad'},{...a,policy_mutation_authorized:true}]){
  const unknown=read(bad).verified_experiences[0];
  assert.equal(unknown.learning_chain_projection,undefined);
  assert.equal(unknown.signal_origin_status,'PERSISTED_RETURN_ANCHOR_UNAVAILABLE');
  assert.equal(unknown.next_qualification_application_verified,false);
 }
 const crypto=await import('node:crypto');
 const stable=v=>v===null||typeof v!=='object'?v:Array.isArray(v)?v.map(stable):Object.fromEntries(Object.keys(v).sort().map(k=>[k,stable(v[k])]));
 const digest=v=>crypto.createHash('sha256').update(JSON.stringify(stable(v))).digest('hex');
 const {outcome_hash,settlement_return_content_sha256,...record}=c.verified_outcome;
 const experienceHash='sha256:'+digest(e);
 const persistedOutcome={...record,verification_basis:'CANONICAL_INDEPENDENT_SETTLEMENT_EXPERIENCE',
  settlement_experience_content_sha256:experienceHash,evidence_references:[e.source_ref,'universe-event:'+a.return_event_id,
   'universe-event:'+e.source_outcome_event_id,'independent-settlement:'+e.parent_settlement_receipt_id,experienceHash,a.prior_lineage_sha256]};
 persistedOutcome.outcome_hash=digest(persistedOutcome);
 const {learning_delta_hash,...delta}=c.learning_delta;
 const persistedDelta={...delta,source_outcome_hash:persistedOutcome.outcome_hash,evidence_references:persistedOutcome.evidence_references};
 persistedDelta.learning_delta_hash=digest(persistedDelta);
 const stored={verified_outcome:persistedOutcome,learning_delta:persistedDelta};
 const persisted=read({...a,stored_learning:stored});
 assert.equal(persisted.verified_experiences[0].learning_delta_persisted,true);
 assert.equal(persisted.verified_experiences[0].next_qualification_application_verified,false);
 const application={status:'VERIFIED_UNIVERSE_RETURN_APPLIED_TO_NEXT_QUALIFICATION',read_only:true,owner_id:owner,
  shift_id:shift,continuity_root_id:root,continuity_head_sha256:hash('1'),continuity_revision:3,
  original_work_id:work,source_ref:pr307,return_event_id:a.return_event_id,source_outcome_event_id:universe,
  parent_settlement_receipt_id:receipt,learning_delta_hash:persistedDelta.learning_delta_hash,
  qualification_receipt_sha256:hash('8'),next_action:'RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY',
  execution_authorized:false,policy_mutation_authorized:false,capability_improvement_measured:false};
 const withApplication=p=>({...g,handoffs:[{...g.handoffs[0],qualifier_receipt_sha256:hash('8'),verified_learning_application:p},g.handoffs[1]]});
 const applied=read({...a,stored_learning:stored},withApplication(application));
 assert.equal(applied.verified_next_qualification_application_count,1);
 assert.equal(applied.verified_experiences[0].next_qualification_application_verified,true);
 assert.equal(applied.verified_experiences[0].verified_qualification_application.return_event_id,a.return_event_id);
 assert.equal(applied.verified_experiences[0].learning_chain_projection.next_qualification_application_verified,true);
 const ceoVerified=projectGuardedUniverseExperience({ownerId:owner,feedback:applied,guard:withApplication(application)}).verified_experiences[0];
 assert.equal(ceoVerified.next_qualification_application_verified,true);
 assert.equal(ceoVerified.verified_qualification_application.qualification_receipt_sha256,hash('8'));
 assert.equal(ceoVerified.execution_authorized,false);
 const {scope,shared,terminal}=ownerReturnFixture();
 const ownerLearning=patch=>ownerReturnRead({scope,jobs:[obligations[0]],
  parent:{...verified,verified_experience:e,verified_experience_anchor:{...a,stored_learning:stored}},
  raw:{...shared,obligations:[{...terminal,qualifier_receipt_sha256:hash('8'),
   verified_learning_application:{...application,...patch}}]}});
 const ownerResult=await ownerLearning({});
 assert.equal(ownerResult.final_loop_universe_feedback.verified_next_qualification_application_count,1);
 const experience=ownerResult.final_loop_owner.executive.universe_verified_experience.verified_experiences[0];
 assert.equal(experience.next_qualification_application_verified,true);
 assert.equal(experience.verified_qualification_application.return_event_id,a.return_event_id);
 assert.equal(experience.execution_authorized,false);
 const differentDelta=await ownerLearning({learning_delta_hash:'f'.repeat(64)});
 assert.equal(differentDelta.final_loop_universe_feedback.verified_next_qualification_application_count,0);
 const elevated=await ownerLearning({policy_mutation_authorized:true});
 assert.equal(elevated.final_loop_shared_continuity_guard.status,'FINAL_LOOP_SHARED_CONTINUITY_OWNER_SCOPE_OR_PROOF_UNVERIFIED');

 const ceoWithoutCurrentReceipt=projectGuardedUniverseExperience({ownerId:owner,feedback:applied,guard:g}).verified_experiences[0];
 assert.equal(ceoWithoutCurrentReceipt.next_qualification_application_verified,false);
 assert.equal(ceoWithoutCurrentReceipt.verified_qualification_application,undefined);
 assert.equal(ceoWithoutCurrentReceipt.learning_chain_projection.next_qualification_application_verified,false);

 assert.equal(applied.execution_authorized,false);
 for(const bad of [{continuity_head_sha256:hash('7')},{original_work_id:'work:'+'f'.repeat(32)},
  {learning_delta_hash:'f'.repeat(64)},{qualification_receipt_sha256:hash('7')},{parent_settlement_receipt_id:root},
  {execution_authorized:true}]){
  const rejected=read({...a,stored_learning:stored},withApplication({...application,...bad}));
  assert.equal(rejected.verified_next_qualification_application_count,0);
  assert.equal(rejected.verified_experiences[0].next_qualification_application_verified,false);
 }
 assert.equal(read(a,withApplication(application)).verified_next_qualification_application_count,0);

 assert.equal(projectGuardedUniverseExperience({ownerId:owner,feedback:persisted,guard:g}).verified_experiences[0].learning_chain_projection.derived_delta_persisted,true);
 assert.equal(read({...a,stored_learning:{...stored,learning_delta:{...persistedDelta,learning_delta_hash:'bad'}}}).verified_experiences[0].learning_delta_persisted,false);
 assert.deepEqual(read(null).verified_experiences[0],read(null).verified_experiences[0]);
 // The exact original route uses a typed final receipt and a separate
 // anchored source fact, not a fabricated PR provider-comment receipt.
 const ga={...a,parent_event_id:universe,stored_learning:stored};
 const gp={status:'VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION',
  receipt_kind:'INDEPENDENT_GENERAL_ORIGINAL_FINAL_RECEIPT',owner_id:owner,shift_id:shift,continuity_root_id:root,
  continuity_head_sha256:hash('1'),continuity_revision:3,original_work_id:work,source_ref:pr307,source_proof_sha256:hash('5'),
  final_receipt_id:receipt,final_receipt_sha256:hash('6'),universe_return_event_id:ga.return_event_id,
  verified_experience:e,verified_experience_anchor:ga,read_only:true,execution_authorized:false,replay_authorized:false,production_changed:false};
 const gread=(proof=gp,delta={})=>feedback({canonicalView:view,
  parentOutcomes:outcomes([{...verified,verified_provider_comment_url:null,source_proof_sha256:hash('5'),
   general_settlement_sha256:hash('6'),general_return_event_id:ga.return_event_id,
   verified_experience:e,verified_experience_anchor:ga,...delta}]),
  sharedContinuityGuard:{...g,handoffs:[{...g.handoffs[0],exact_general_terminal_receipt:proof},g.handoffs[1]]}});
 const general=gread();
 assert.equal(general.verified_experiences[0].learning_delta_persisted,true);
 assert.equal(general.verified_experiences[0].next_qualification_application_verified,false);
 assert.equal(general.verified_experiences[0].capability_improvement_measured,false);
 assert.equal(general.next_attention.source_ref,pr308);
 for(const bad of [{final_receipt_sha256:hash('9')},{original_work_id:'work:'+'a'.repeat(32)},{replay_authorized:true}]){
  assert.equal(gread({...gp,...bad}).status,'FINAL_LOOP_UNIVERSE_OUTCOME_SCOPE_OR_PROOF_CONFLICT');
 }
 assert.equal(gread(gp,{verified_experience_anchor:{...ga,content_sha256:hash('9')}}).status,
  'FINAL_LOOP_UNIVERSE_EXACT_GENERAL_LEARNING_SCOPE_CONFLICT');

});

test('connector signal return requires actual goal contract identity and does not equate settlement with goal alignment',async()=>{
 const {inspectOperationalSignalReturn}=await import('../src/reality-governed-fragmented-signal-cleaner-v0.1.js');
 const source='connector:construction:11111111-1111-4111-8111-111111111111';
 const goalEvent='44444444-4444-4444-8444-444444444444';
 const receipt='55555555-5555-4555-8555-555555555555';
 const event='66666666-6666-4666-8666-666666666666';
 const anchor={event_id:'11111111-1111-4111-8111-111111111111',content_sha256:hash('a'),lineage_sha256:hash('b'),
  assertion_time:'2026-12-01T12:00:00Z',source_proof_sha256:hash('5'),goal_event_id:goalEvent,acceptance_contract_sha256:hash('6')};
 const h={source_ref:source,original_work_id:work,continuity_identity_verified:true,qualifier_digest_verified:true,execution_authorized:false,
  source_proof_sha256:hash('5'),original_signal_anchor:anchor,independent_original_outcome_verified:true,universe_return_verified:true,
  provider_terminal_receipt:{receipt:{source_proof_sha256:hash('5'),goal_event_id:goalEvent,acceptance_contract_sha256:hash('6'),receipt_id:receipt,universe_event_id:event}}};
 const guard={status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',owner_id:owner,shift_id:shift,continuity_root_id:root,
  continuity_head_sha256:hash('1'),revision:3,read_only:true,execution_authorized:false,transition_committed:false,
  shift_signal_anchor:{event_id:'33333333-3333-4333-8333-333333333333',worldline_id:root,content_sha256:hash('c'),lineage_sha256:hash('d')},handoffs:[h]};
 const args={guard,ownerId:owner,shiftId:shift,rootId:root,head:hash('1'),revision:3,sourceRef:source,originalWorkId:work,
  outcome:{original_work_id:work,source_ref:source,independent_universe_verified:true,original_job_completed:true,
   verified_universe_outcome_event_id:event,parent_settlement_receipt_id:receipt}};
 const linked=inspectOperationalSignalReturn(args);
 assert.equal(linked.independent_settlement_receipt_linked,true);
 assert.equal(linked.original_goal_contract_reference.goal_event_id,goalEvent);
 assert.equal(linked.original_goal_outcome_comparison.state,'INDETERMINATE_MISSING_EVIDENCE');
 assert.equal(linked.original_goal_outcome_comparison.execution_authorized,false);
 const missing=inspectOperationalSignalReturn({...args,guard:{...guard,handoffs:[{...h,
  original_signal_anchor:{...anchor,goal_event_id:undefined,acceptance_contract_sha256:undefined},
  provider_terminal_receipt:{receipt:{source_proof_sha256:hash('5'),receipt_id:receipt,universe_event_id:event}}}]}});
 assert.equal(missing.independent_settlement_receipt_linked,false);
 assert.equal(missing.original_goal_contract_reference,null);
 assert.equal(missing.original_goal_outcome_comparison.state,'INDETERMINATE_MISSING_EVIDENCE');

 // The same independently checked receipt goes through the guarded
 // history projection and reaches both actual reasoning entry points.
 const {projectGuardedUniverseExperience}=await import('../src/reality-final-loop-universe-feedback-v1.js');
 const {assessExecutiveAttention}=await import('../src/reality-final-loop-executive-brief-v1.js');
 const {projectOperationalInquiryHorizon}=await import('../src/reality-universe-cognition-v0.1.js');
 const frozenComparison={status:'FROZEN_EFFECT_EXPECTATION_MATCHED_INDEPENDENT_OBSERVATION',
  expectation_ref:hash('e'),decision_evidence_ref:hash('f'),expected_state:'COMMITTED',observed_state:'COMMITTED',
  expected_effect_count:1,observed_effect_count:1,not_a_model_forecast:true,causal_influence_verified:false,execution_authorized:false};
 const verified={...h.provider_terminal_receipt,status:'INDEPENDENT_PROVIDER_ORIGINAL_SETTLEMENT_READ_BACK',
  receipt_sha256:hash('8'),read_only:true,execution_authorized:false,production_changed:false,original_job_completed:true,
  independent_original_outcome_verified:true,universe_return_verified:true,
  ppf_effect_comparison:frozenComparison,
  receipt:{...h.provider_terminal_receipt.receipt,owner_id:owner,shift_id:shift,continuity_root_id:root,
   source_ref:source,original_work_id:work,acceptance_kind:'EXACT_REGISTERED_DRAFT_COMMIT',verified_effect_count:1,
   independent_verifier_worker_run_id:'77777777-7777-4777-8777-777777777777',
   publisher_worker_run_id:'88888888-8888-4888-8888-888888888888',execution_authorized:false,production_changed:false}};
 const guarded=provider=>projectGuardedUniverseExperience({ownerId:owner,
  guard:{...guard,original_job_completed:false,observation_sha256:hash('9'),handoffs:[{...h,provider_terminal_receipt:provider}]},
  feedback:{status:'FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY',
   owner_id:owner,shift_id:shift,continuity_root_id:root,continuity_head_sha256:hash('1'),revision:3,
   read_only:true,execution_authorized:false,original_job_completed:false,shared_continuity_guard_crosschecked:true,
   observations:[{source_kind:'CANONICAL_FINAL_LOOP_ATOMIC_UNIVERSE_SETTLEMENT_READBACK',
    source_ref:source,original_work_id:work,entry_id:'reality:final-loop:universe:'+event,
    assertion_time:'2026-12-02T12:00:00Z',original_job_completed:true,
    independent_original_settlement_verified:true,execution_authorized:false,installation_authorized:false,
    production_changed:false,verified_experience:{source_ref:source,original_work_id:work,
     source_outcome_event_id:event,parent_settlement_receipt_id:receipt,
     independent_verifier_worker_run_id:verified.receipt.independent_verifier_worker_run_id,
     learning_status:'RECORDED',policy_mutation_authorized:false,capability_improvement_measured:false,
     execution_authorized:false,signal_cleaner_transformation_receipt_id:'tr:fixture',signal_cleaner_claims_truth:false}}]}});
 const history=guarded(verified);
 const forecast=guarded({...verified,ppf_effect_comparison:{...frozenComparison,not_a_model_forecast:false}});
 const input={binding:hash('1'),scope:[owner,shift],sourceRef:source,mission:{goal_transition_receipt_id:goalEvent},
  sourceReadback:{status:'CURRENT_SOURCE_READBACK_VERIFIED',source_ref:source,
   provider_proof_sha256:hash('5'),provider_checked_at:'2026-12-03T12:00:00Z'}};
 const readHistory=history=>projectOperationalInquiryHorizon({...input,guardedHistory:history.verified_experiences})
  .course_comparison.prior_verified_outcomes[0]?.verified_operational_comparison;
 const fact=readHistory(history);
 assert.equal(fact.kind,'FROZEN_OPERATIONAL_EXPECTATION_MATCHED');
 assert.equal(fact.observed_effect_count,1);
 assert.equal(fact.causal_influence_verified,false);
 assert.equal(fact.applies_to_current_work,null);
 assert.equal(readHistory(forecast),undefined);

 const obligations=['new-a','new-b'].map((source_ref,i)=>({source_ref,original_work_id:'work:'+String(i+2).repeat(32),
  decision:'ADVANCE',next_governed_action:'READ_EVIDENCE'}));
 const timeHorizon={present:{owner_id:owner,shift_id:shift,continuity_root_id:root,
  continuity_head_sha256:hash('1'),revision:3,obligations},
  future:{preparations:obligations.map(o=>({...o,proposed_next_action:'READ_EVIDENCE',
   automatically_executable:false,expected_outcome_verified:false}))}};
 const makeExecutive=history=>({status:'EXECUTIVE_SIGNED_SHIFT_PRIORITIES_READY',
  decision_support_only:true,execution_authorized:false,shared_continuity_guard_crosschecked:true,
  owner_id:owner,shift_id:shift,continuity_root_id:root,continuity_head_sha256:hash('1'),continuity_revision:3,
  customer_mission:{title:'Select the next worthwhile obligation',goal_revision:1,user_confirmed:true},
  universe_verified_experience:history,priority_items:obligations.map(o=>({...o,engine_decision:'ADVANCE',
   required_next_evidence_action:'READ_EVIDENCE',execution_authorized:false,approval_granted:false}))});
 for(const [past,comparisons] of [[history,[fact]],[forecast,[]],[undefined,null]]){
  const advice=await assessExecutiveAttention({executive:makeExecutive(past),timeHorizon,review:async context=>{
   assert.deepEqual(context.past.verified_operational_comparisons,comparisons);
   assert.ok(!JSON.stringify(context).includes(receipt));
   return {choice:'defer',reason:'A prior match alone does not determine which new obligation is more valuable.'};
  }});
  assert.equal(advice.status,'EXECUTIVE_ATTENTION_DEFERRED');
  assert.equal(advice.execution_authorized,false);
 }
});


test('verified terminal return remains bound through Spine, Universe Past/Present/Future, and next qualification',async()=>{
 const {verifySharedFinalLoopContinuityGuard,reconcileGuardedQualificationHandoffs}=
  await import('../src/reality-final-loop-signed-worker-bridge-v1.js');
 const workNext='work:'+'6'.repeat(32);
 const sourceNext='https://github.com/maloney2323/Reality/pull/601';
 const next={...obligations[1],original_work_id:workNext,source_ref:sourceNext};
 const current={...view,time_horizon:{...view.time_horizon,
  present:{...view.time_horizon.present,obligations:[obligations[0],next]},
  future:{status:'GOVERNED_PREPARATIONS_NOT_AUTHORIZED_EXECUTION',preparations:[{
   original_work_id:workNext,source_ref:sourceNext,proposed_next_action:next.next_governed_action,
   automatically_executable:false,expected_outcome_verified:false}]}}};
 const jobs=[obligations[0],next].map(x=>({...x,source_proof_sha256:hash('2'),independent_source_proof_verified:true}));
 const {scope,shared,row,terminal,application}=ownerReturnFixture();
 const proof={...scope,jobs};
 const guardFor=(patch={})=>verifySharedFinalLoopContinuityGuard({
  g:{...shared,obligations:[{...terminal,verified_terminal_return_application:{...application,...patch}},row(next)]},
  p:proof,graph:proof,shiftId:shift});
 const guard=guardFor();
 assert.equal(guard.status,'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY');
 assert.equal(guard.handoffs[0].verified_terminal_return_application.qualification_receipt_sha256,hash('7'));
 const r=feedback({canonicalView:current,parentOutcomes:outcomes([verified]),sharedContinuityGuard:guard});
 assert.equal(r.continuity_spine_return.status,'EXACT_UNIVERSE_RETURN_CONSUMED_BY_SPINE_QUALIFICATION');
 assert.equal(r.continuity_spine_return.past[0].qualification_receipt_sha256,hash('7'));
 assert.equal(r.continuity_spine_return.present.terminal_originals_excluded_from_pending,1);
 assert.equal(r.continuity_spine_return.future.original_work_id,workNext);
 assert.equal(r.continuity_spine_return.future.automatically_executable,false);
 const resumed=reconcileGuardedQualificationHandoffs({handoffs:[row(obligations[0]),row(next)],guard,
  ownerId:owner,shiftId:shift,rootId:root,head:hash('1'),revision:3});
 assert.deepEqual(resumed.handoffs.map(x=>x.original_work_id),[workNext]);
 assert.equal(resumed.execution_authorized,false);
 assert.equal(guardFor({continuity_head_sha256:hash('5')}).status,'FINAL_LOOP_SHARED_CONTINUITY_TERMINAL_RETURN_CONFLICT');
 assert.equal(guardFor({qualification_receipt_sha256:hash('8')}).status,'FINAL_LOOP_SHARED_CONTINUITY_TERMINAL_RETURN_CONFLICT');
 assert.equal(guardFor({execution_authorized:true}).status,'FINAL_LOOP_SHARED_CONTINUITY_TERMINAL_RETURN_CONFLICT');
 const wrong=feedback({canonicalView:current,parentOutcomes:outcomes([{...verified,parent_settlement_receipt_id:shift}]),sharedContinuityGuard:guard});
 assert.equal(wrong.status,'FINAL_LOOP_UNIVERSE_TERMINAL_RETURN_SCOPE_CONFLICT');
});

test('owner PPF links the exact terminal return to pending attention without granting execution',async()=>{
 const {scope,shared,row,terminal,application}=ownerReturnFixture();
 const workNext='work:'+'6'.repeat(32);
 const next={original_work_id:workNext,source_ref:'https://github.com/maloney2323/Reality/pull/601'};
 const jobs=[obligations[0],next];
 const ownerRead=(patch={},parent=verified)=>ownerReturnRead({scope,jobs,parent,
  raw:{...shared,obligations:[{...terminal,verified_terminal_return_application:{
   ...application,private_extra:'not-for-projection',...patch}},row(next)]}});
 const readback=await ownerRead();
 const spine=readback.final_loop_universe_feedback.continuity_spine_return;
 assert.equal(spine?.status,'EXACT_UNIVERSE_RETURN_CONSUMED_BY_SPINE_QUALIFICATION');
 assert.equal(spine.past[0].qualification_receipt_sha256,hash('7'));
 assert.equal(spine.present.terminal_originals_excluded_from_pending,1);
 assert.equal(spine.present.pending_originals,1);
 assert.equal(spine.future.original_work_id,workNext);
 assert.equal(spine.future.automatically_executable,false);
 assert.equal(readback.final_loop_owner.executive.primary_attention.original_work_id,workNext);
 assert.equal(readback.final_loop_universe_feedback.execution_authorized,false);
 assert.doesNotMatch(JSON.stringify(readback),/not-for-projection/);
 for(const patch of [{owner_id:shift},{continuity_revision:2},{qualification_receipt_sha256:hash('8')},
  {original_work_id:workNext},{execution_authorized:true},{replay_authorized:true}]){
  const bad=await ownerRead(patch);
  assert.equal(bad.final_loop_shared_continuity_guard.status,'FINAL_LOOP_SHARED_CONTINUITY_OWNER_SCOPE_OR_PROOF_UNVERIFIED');
  assert.ok(!bad.final_loop_universe_feedback.continuity_spine_return);
 }
 const mismatch=await ownerRead({},{...verified,parent_settlement_receipt_id:shift});
 assert.equal(mismatch.final_loop_universe_feedback.status,'FINAL_LOOP_UNIVERSE_TERMINAL_RETURN_SCOPE_CONFLICT');
 const legacy=await ownerReturnRead({scope,jobs,raw:{...shared,obligations:[terminal,row(next)]}});
 assert.equal(legacy.final_loop_universe_feedback.continuity_spine_return,null);
});


test('independent operational return informs contextual CEO attention but never advances a claim',async()=>{
 const {assessExecutiveAttention}=await import('../src/reality-final-loop-executive-brief-v1.js');
 const {projectRealityFinalLoopTimeHorizon}=await import('../src/reality-final-loop-time-horizon-v1.js');
 const pendingRef='https://github.com/maloney2323/Reality/issues/1042';
 const newRef='https://github.com/maloney2323/Reality/issues/1043';
 const active=[
  {original_work_id:'work:'+'2'.repeat(32),source_ref:pendingRef,decision:'REFRESH',
   next_governed_action:'REOBSERVE_CURRENT_SOURCE',reason:'STALE_SOURCE_EVIDENCE',transition_committed:false},
  {original_work_id:'work:'+'3'.repeat(32),source_ref:newRef,decision:'RECOVER',
   next_governed_action:'RECONCILE_EXISTING_PARENT_BLOCKER',reason:'UNRESOLVED_PROVIDER_EVIDENCE',transition_committed:false}
 ];
 const sourceWork=[{...obligations[0],transition_committed:false,reason:'INDEPENDENT_RECOVERY_CANDIDATE_REQUIRED'},...active];
 const engine={schema:'reality-final-loop-engine-v1',owner_id:owner,shift_id:shift,
  continuity_root_id:root,continuity_head_sha256:hash('1'),revision:3,decisions:sourceWork,
  original_job_completed:false,shift_completed:false,installation_authorized:false,production_changed:false};
 const h=projectRealityFinalLoopTimeHorizon({engine});
 const guard={status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',
  owner_id:owner,shift_id:shift,continuity_root_id:root,continuity_head_sha256:hash('1'),
  revision:3,observation_sha256:hash('8'),read_only:true,execution_authorized:false,
  transition_committed:false,original_job_completed:false,
  handoffs:sourceWork.map((o,i)=>({source_ref:o.source_ref,original_work_id:o.original_work_id,
   continuity_identity_verified:true,qualifier_digest_verified:true,independent_original_outcome_verified:i===0,
   universe_return_verified:i===0,execution_authorized:false}))};
 const mission={status:'OWNER_CONFIRMED_MISSION_EVIDENCE_READ_ONLY',owner_id:owner,
  execution_authorized:false,goal_mutation_authorized:false,goal_outcome_verified:false,
  mission:{title:'Determine whether a previously requested shipment was received before issuing a replacement.',
   goal_revision:2,user_confirmed:true}};
 const current=Universe.projectFinalLoopOperationalIntelligence({
  canonicalView:{...view,time_horizon:h},parentOutcomes:outcomes([verified]),
  sharedContinuityGuard:guard,customerMission:mission});
 assert.equal(current.feedback.status,'FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY');
 assert.equal(current.feedback.verified_parent_count,1);
 assert.equal(current.executive.status,'EXECUTIVE_SIGNED_SHIFT_PRIORITIES_READY');
 assert.equal(current.executive.verified_terminal_excluded_count,1);
 assert.equal(current.executive.primary_attention.source_ref,pendingRef);
 let calls=0;
 const request={executive:current.executive,timeHorizon:h,review:ctx=>{
  calls++;
  assert.deepEqual(ctx.present.choices.map(x=>x.id),['w1','w2']);
  assert.equal(ctx.present.choices[1].required_evidence_action,active[1].next_governed_action);
  assert.ok(!JSON.stringify(ctx).includes(receipt));
  assert.ok(!JSON.stringify(ctx).includes(newRef));
  assert.equal(ctx.objective,mission.mission.title);
  return {choice:'w2',reason:'Reconcile the unresolved receipt before considering another shipment.'};
 }};
 const answer=await assessExecutiveAttention(request);
 assert.equal(answer.status,'EXECUTIVE_ATTENTION_SUGGESTED_PROVISIONALLY');
 assert.equal(answer.source_ref,newRef);
 assert.equal(answer.next_evidence_action,active[1].next_governed_action);
 assert.equal(answer.independent_verification,false);
 assert.equal(answer.original_job_completed,false);
 assert.equal(answer.execution_authorized,false);
 assert.equal(current.executive.primary_attention.source_ref,pendingRef);
 assert.deepEqual(current.executive.atomic_claim_candidates,[]);
 assert.equal((await assessExecutiveAttention({...request,review:()=>({choice:'defer',
  reason:'The evidence does not distinguish the options.'})})).original_work_id,null);
 for(const malformed of [{choice:'w3',reason:'unknown'}, {choice:'w1',reason:'x'.repeat(280)},
  {choice:'w1',reason:'test',execution_authorized:true}]){
  assert.equal(await assessExecutiveAttention({...request,review:()=>malformed}),null);
 }
 assert.equal(await assessExecutiveAttention({...request,timeHorizon:{...h,
  present:{...h.present,continuity_head_sha256:hash('2')}}}),null);
 assert.equal(await assessExecutiveAttention({...request,executive:{...current.executive,customer_mission:null}}),null);
 assert.equal(calls,1);
});
