import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {planGovernedCapabilitiesFromOwnerReceipts,
 planCategorizedContinuityRecovery,invokeOneRegisteredSignedCapability,hasVerifiedEvidenceCapabilityOutcome}
 from '../src/reality-evidence-driven-capability-router-v1.js';
const owner='85eeae0b-2988-43c4-b20c-590fb51da70d';
const shift='ee80b4d8-0546-4269-9cfc-7bf6cb2b97ce';
const UUID='18121212-1111-4111-8111-999988887777';
const HASH='sha256:'+'7'.repeat(64);
const scope={
 handoff_id:UUID,source_ref:'https://github.com/forge-sample/service/pull/872',
 state:'SOURCE_RECHECKED',work_scope_approved:true,
 owner_approval_receipt:HASH,source_rechecked_at:'2026-11-21T13:40:00Z',
 independent_frozen_ci_after_approval_verified:false,
 next_action:'EXECUTE_NEW_INDEPENDENT_CASE_SPECIFIC_FROZEN_CI'
};
const base={
 status:'SIGNED_OWNER_SHIFT_HANDOFF_HEALTH_READ_ONLY',
 owner_id:owner,shift_id:shift,read_only:true,
 installation_authorized:false,original_job_completed:false,
 production_changed:false,new_shift_started:false,
 original_claim_count:0,original_independent_final_receipt_count:0,
 repair_scope:scope,
 maintenance_handoffs:[
  {
   source_ref:'https://github.com/forge-sample/service/pull/873',
   status:'REPAIR_NEEDS_CASE_SPECIFIC_FROZEN_CI_OR_SOURCE_REQUALIFICATION',
   next_action:'RUN_CASE_SPECIFIC_FROZEN_RED_AND_RECHECK_SOURCE'
  },
  {
   source_ref:'https://github.com/forge-sample/service/pull/874',
   status:'REPAIR_INDEPENDENTLY_VERIFIED_PREVIEW_ONLY',
   independent_install_verified_at:'2026-11-21T13:30:00Z',
   next_action:'RECONCILE_SEPARATE_ORIGINAL_JOB_ACCEPTANCE'
  }
 ]
};
test('planner uses arbitrary source receipts, never a fixed PR or customer',()=>{
 const p=planGovernedCapabilitiesFromOwnerReceipts({
  health:base,ownerId:owner,shiftId:shift,
  registeredActionKeys:['RUN_CASE_SPECIFIC_FROZEN_RED_AND_RECHECK_SOURCE']
 });
 assert.equal(p.status,'GOVERNED_SOURCE_RECEIPT_CAPABILITY_PLAN');
 assert.equal(p.candidate_count,2);
 assert.equal(p.missing_capability_count,1);
 assert.equal(p.executable_registered_count,1);
 assert.equal(p.owner_decision_count,0);
 assert.equal(p.source_actions[0].source_ref,scope.source_ref);
 assert.equal(p.source_actions[0].next_actor,'REALITY');
 assert.equal(p.source_actions[0].execution_route,'REGISTERED_CAPABILITY_MISSING');
 assert.equal(p.source_actions[1].source_ref,base.maintenance_handoffs[0].source_ref);
 assert.equal(p.source_actions[1].execution_route,'REGISTERED_CAPABILITY_AVAILABLE');
 assert.equal(p.original_job_completed,false);
 assert.equal(p.executor_invoked,false);
});
test('unrelated non-code connected business source uses the same obligation engine',()=>{
 const h={...base,repair_scope:null,maintenance_handoffs:[
  {source_ref:'https://crm.example.org/orders/4435',
   status:'REPAIR_NEEDS_CASE_SPECIFIC_FROZEN_CI_OR_SOURCE_REQUALIFICATION',
   next_action:'READ_AND_VERIFY_VENDOR_DOCUMENT'}]};
 const p=planGovernedCapabilitiesFromOwnerReceipts({
  health:h,ownerId:owner,shiftId:shift,
  registeredActionKeys:['READ_AND_VERIFY_VENDOR_DOCUMENT']});
 assert.equal(p.candidate_count,1);
 assert.equal(p.executable_registered_count,1);
 assert.equal(p.source_actions[0].next_action,'READ_AND_VERIFY_VENDOR_DOCUMENT');
 assert.equal(p.source_actions[0].source_ref,'https://crm.example.org/orders/4435');
});
test('new source ID requires no code or handler changes',()=>{
 const h={...base,repair_scope:{...scope,
  source_ref:'https://github.com/another-org/another-repo/pull/99992'},
  maintenance_handoffs:[]};
 const p=planGovernedCapabilitiesFromOwnerReceipts({
  health:h,ownerId:owner,shiftId:shift,registeredActionKeys:[]});
 assert.equal(p.candidate_count,1);
 assert.equal(p.source_actions[0].source_ref,
  'https://github.com/another-org/another-repo/pull/99992');
});
test('no original claims cannot trigger a fake customer settlement',()=>{
 const h={...base,repair_scope:null,maintenance_handoffs:[
  base.maintenance_handoffs[2]]};
 const p=planGovernedCapabilitiesFromOwnerReceipts({
  health:h,ownerId:owner,shiftId:shift,registeredActionKeys:[]});
 assert.equal(p.candidate_count,0);
 assert.equal(p.original_job_completed,false);
});
test('an owner-click work order is never executed without an owner scope approval',()=>{
 const h={...base,repair_scope:{...scope,state:'PREPARED',
  work_scope_approved:false,owner_approval_receipt:null,
  next_action:'OWNER_APPROVE_EXACT_INVESTIGATION_AND_TESTING'},
  maintenance_handoffs:[]};
 const p=planGovernedCapabilitiesFromOwnerReceipts({
  health:h,ownerId:owner,shiftId:shift,registeredActionKeys:[
   'OWNER_APPROVE_EXACT_INVESTIGATION_AND_TESTING']});
 assert.equal(p.source_actions[0].execution_route,'OWNER_CLICK_REQUIRED');
 assert.equal(p.owner_decision_count,1);
 assert.equal(p.executable_registered_count,0);
});
test('planner refuses forged owner, shift, auth and source URLs',()=>{
 for(const forged of [
  {...base,owner_id:shift},
  {...base,shift_id:owner},
  {...base,installation_authorized:true},
  {...base,production_changed:true},
  {...base,original_job_completed:true}
 ])
  assert.throws(()=>planGovernedCapabilitiesFromOwnerReceipts({
   health:forged,ownerId:owner,shiftId:shift}),
   /GOVERNED_CAPABILITY_ROUTER_SIGNED_OWNER_WORK_LEDGER_REQUIRED/);
 const malformed={...base,repair_scope:{...scope,
  source_ref:'https://evil.example/path?token=secret'},
  maintenance_handoffs:[]};
 assert.equal(planGovernedCapabilitiesFromOwnerReceipts({
  health:malformed,ownerId:owner,shiftId:shift
 }).candidate_count,0);
});
const wake={status:'SHIFT_WORKER_PULSE_DURABLY_RECORDED',shift_id:shift};
const graph={status:'UNIFIED_OWNER_JOB_CONTROL_READY',owner_id:owner,
 shift_id:shift,installation_authorized:false,production_changed:false};
const env={VERCEL_ENV:'preview'};
const ACTION='RUN_CASE_SPECIFIC_INDEPENDENT_MAINTENANCE_CI_RED';
test('registered handler actually executes once for signed warrant and preserves real receipt',async()=>{
 let calls=0;
 const r=await invokeOneRegisteredSignedCapability({
  wake,graph,env,action:ACTION,authorityBasis:'SIGNED_EXISTING_WARRANT',
  handler:async()=>{
   calls++;
   return {status:'SIGNED_MAINTENANCE_CASE_CI_DISPATCH_CONFIRMED_RED_NOT_VERIFIED',
    installation_authorized:false,repair_executed:false,
    original_job_completed:false,production_changed:false,
    github_trigger_commit_sha:'a'.repeat(40),
    case_ci_dispatch_confirmed:true};
  }
 });
 assert.equal(calls,1);
 assert.equal(r.router_status,'REGISTERED_CAPABILITY_HANDLER_INVOKED');
 assert.equal(r.case_ci_dispatch_confirmed,true);
 assert.equal(r.original_job_completed,false);
 assert.equal(r.installation_authorized,false);
});
test('missing adapter, forged signed wake, cross-tenant scope and production do not invoke',async()=>{
 let calls=0;
 const handler=async()=>{calls++;throw Error('should never execute')};
 const inputs=[
  {wake:{...wake,status:'NOT_A_SIGNED_WAKE'}},
  {graph:{...graph,owner_id:'not-an-owner'}},
  {graph:{...graph,installation_authorized:true}},
  {authorityBasis:'APPROVED_EXACT_SOURCE_SCOPE'},
  {env:{VERCEL_ENV:'production'}},
 ];
 for(const x of inputs){
  const r=await invokeOneRegisteredSignedCapability({
   wake,graph,env,authorityBasis:'SIGNED_EXISTING_WARRANT',
   action:ACTION,handler,...x});
  assert.equal(r.executor_invoked,false);
  assert.equal(r.status,'REGISTERED_CAPABILITY_SIGNED_AUTHORITY_NOT_VERIFIED');
 }
 const missing=await invokeOneRegisteredSignedCapability({
  wake,graph,env,authorityBasis:'SIGNED_EXISTING_WARRANT',action:ACTION});
 assert.equal(missing.status,'REGISTERED_CAPABILITY_EXECUTOR_NOT_CONNECTED');
 assert.equal(missing.next_actor,'REALITY');
 assert.equal(calls,0);
});
test('unsafe or fabricated provider result can never become a completed job',async()=>{
 const r=await invokeOneRegisteredSignedCapability({
  wake,graph,env,authorityBasis:'SIGNED_EXISTING_WARRANT',action:ACTION,
  handler:async()=>({status:'SETTLED',repair_executed:true,
   installation_authorized:true,original_job_completed:true,
   production_changed:true})
 });
 assert.equal(r.status,'REGISTERED_CAPABILITY_EXECUTION_RECEIPT_UNVERIFIED');
 assert.equal(r.original_job_completed,false);
 assert.equal(r.installation_authorized,false);
});
test('the signed worker routes a real registered capability and reports missing others',()=>{
 const worker=readFileSync(new URL(
  '../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 // Planning is read-only on handoff health; execution enters through the
 // current exact Universe event or fails closed if the adapter is absent.
 assert.match(worker,/const selectedEventCapability=Universe\.qualifySignedEvent\(/);
 assert.match(worker,/const selectedEventHandler=registeredEventHandlers\.get\(selectedEventCapability\)/);
 assert.match(worker,/await Universe\.runClaimedCaseCiEvidenceReturn\(/);
 assert.match(worker,/throw Error\('EXACT_SIGNED_CAPABILITY_ADAPTER_NOT_CONNECTED'\)/);
 const module=readFileSync(new URL(
  '../src/reality-evidence-driven-capability-router-v1.js',import.meta.url),'utf8');
 assert.doesNotMatch(module,/#211|#307|#308|maloney2323|Reality\/pull\/211/);
});

test('owner Chat uses the generic plan to show missing and registered capability handoffs',()=>{
 const api=readFileSync(new URL(
  '../api/reality/personal-handoff-health.js',import.meta.url),'utf8');
 const ui=readFileSync(new URL(
  '../reality-chat-handoff-health-v1.js',import.meta.url),'utf8');
 assert.match(api,/governed_capability_plan:plan/);
 assert.match(api,/planGovernedCapabilitiesFromOwnerReceipts\(/);
 assert.match(ui,/Generic capability routing/);
 assert.match(ui,/registered executor/);
 assert.match(ui,/missing executor/);
 assert.match(ui,/OWNER_CLICK_REQUIRED/);
 assert.match(ui,/candidate_count/);
 assert.doesNotMatch(ui,/#211|#307|#308/);
});

test('worker binds registered CI dispatch to a fresh exact signed graph before handling the receipt',async()=>{
 const source=readFileSync(new URL('../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 const fence=source.slice(source.indexOf('const requireFreshFinalLoopContinuity='),source.indexOf('const deliveryCapability='));
 assert.match(fence,/assertRealityUnifiedShiftGraph\(\s*scopedGraph\?\?await shiftRpc\(db,'reality_read_current_shift_execution_graph_v1',\{\}\)/);
 assert.match(fence,/expectedShiftId:wakeReceipt\.shift_id/);
 assert.match(fence,/guard\.continuity_root_id!==prior\?\.continuity_root_id/);
 assert.match(fence,/guard\.continuity_head_sha256!==fresh\.continuity_head_sha256/);
 const begin=source.indexOf("workerStage='EXACT_SIGNED_CASE_CI_VERIFIER'");
 const end=source.indexOf('const otherQualifiedRoute=',begin);
 assert.ok(begin>0&&end>begin);
 const ci=source.slice(begin,end);
 const fresh=ci.indexOf('const current=await requireFreshFinalLoopContinuity()');
 const delegate=ci.indexOf('await Universe.runClaimedCaseCiEvidenceReturn(');
 const close=ci.indexOf("shiftRpc(db,'reality_record_employee_shift_worker_pulse_v1'",delegate);
 assert.ok(fresh>=0&&delegate>fresh&&close>delegate);
 assert.match(ci.slice(fresh,delegate),/claimedEventId:governedWakeScope\.event_id/);
 assert.match(ci.slice(delegate,close),/claim:canonicalWakeClaim,wake:wakeReceipt,workerRunId:actualWorkerRunId,trigger/);
 assert.match(ci.slice(delegate,close),/readGraph:async.*assertRealityUnifiedShiftGraph/s);
 assert.match(ci.slice(delegate,close),/readContinuity:requireFreshFinalLoopContinuity/);
 assert.doesNotMatch(ci,/graph:\s*unifiedGraph\b/);

 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const event='11111111-1111-4111-8111-111111111111';
 const trigger={status:'FINAL_LOOP_GOVERNED_TRIGGER_EXISTING_CASE_VERIFIER_READY',event_id:event};
 const delivery={event_id:event,shift_id:shift};
 const claim={event_id:event},wake={shift_id:shift};
 const graph={shift_id:shift,owner_id:owner};
 const returned={shared_continuity_guard:{continuity_root_id:'exact-root'}};
 const trace=[];
 const options={db:{},delivery,claim,wake,trigger,workerRunId:event,
  verify:async scope=>{
   trace.push('independent-ci');
   assert.equal(scope.claim,claim);
   assert.equal(scope.trigger,trigger);
   return {status:'EXACT_SIGNED_MAINTENANCE_SOURCE_CI_RED_GREEN_INDEPENDENTLY_ATTESTED'};
  },
  readGraph:async()=>{trace.push('fresh-signed-graph');return graph;},
  readContinuity:async current=>{trace.push('continuity-return');assert.equal(current,graph);return returned;},
  project:scope=>{
   trace.push('validate-return');
   assert.equal(scope.graph,graph);
   assert.equal(scope.continuityReturn,returned);
   return {status:'SIGNED_CASE_CI_CANONICAL_RETURN_PENDING'};
  },
  readFeedback:async()=>assert.fail('unverified return cannot publish feedback'),
  readArtifact:async()=>assert.fail('unverified return cannot consume an artifact'),
  evaluate:async()=>assert.fail('unverified return cannot evaluate whole-cycle success')};
 await assert.rejects(Universe.runClaimedCaseCiEvidenceReturn({
  ...options,claim:{event_id:shift}
 }),/CASE_CI_OUTCOME_UNVERIFIED/);
 assert.deepEqual(trace,[]);
 await assert.rejects(Universe.runClaimedCaseCiEvidenceReturn(options),/CONTINUITY_RETURN_UNVERIFIED_NO_REPLAY/);
 assert.deepEqual(trace,['independent-ci','fresh-signed-graph','continuity-return','validate-return']);
});

test('existing categorized incident routes to registered action type without granting execution',()=>{
 const i='cccccccc-cccc-4ccc-cccc-cccccccccccc';
 const item={
  incident_id:i,shift_id:shift,kind:'SIGNED_SHIFT_REPEATED_NO_PROGRESS',
  incident_phase:'INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF',
  continuity_state:'DIAGNOSIS_RECORDED_CORRECTIVE_ACTION_UNVERIFIED',
  investigation_receipt_sha256:HASH,
  proposed_action:'REQUALIFY_EXISTING_CONTINUITY_SOURCE',
  blocker_class:'MISSING_SOURCE_EVIDENCE',
  governed_action_receipt_sha256:null,
  original_job_completed:false,execution_permitted_by_classification:false,
  owner_approval_granted_by_classification:false,
  repair_verified_by_classification:false
 };
 const classified={
  schema:'reality-governed-continuity-recovery-handoff-v1',
  owner_id:owner,shift_id:shift,
  status:'GOVERNED_RECOVERY_DURABLE_HANDOFFS_CLASSIFIED',
  read_only:true,classification_only:true,action_dispatched:false,
  installation_authorized:false,original_job_completed:false,
  production_changed:false,items:[item],count:1
 };
 const plan=planCategorizedContinuityRecovery({
  classification:classified,ownerId:owner,shiftId:shift,
  registeredActionKeys:['REQUALIFY_EXISTING_CONTINUITY_SOURCE']});
 assert.equal(plan.status,'CONTINUITY_REGISTERED_ACTION_ROUTES_CLASSIFIED');
 assert.equal(plan.ready_for_registered_handler_count,1);
 assert.equal(plan.items[0].route,'REGISTERED_HANDLER_REQUIRES_SIGNED_CLAIM');
 assert.equal(plan.items[0].next_governed_action,
  'RECHECK_OWNER_SHIFT_WARRANT_AND_CLAIM_EXACT_INCIDENT');
 assert.equal(plan.action_dispatched,false);
 assert.equal(plan.original_job_completed,false);
 const missing=planCategorizedContinuityRecovery({
  classification:classified,ownerId:owner,shiftId:shift,
  registeredActionKeys:[]});
 assert.equal(missing.items[0].route,'REGISTERED_HANDLER_MISSING');
 assert.equal(missing.missing_registered_handler_count,1);
});

test('provider authority deficit must be independently proved, not executed by categorizer',()=>{
 const i='cccccccc-cccc-4ccc-cccc-cccccccccccc';
 const item={
  incident_id:i,shift_id:shift,kind:'SIGNED_GOVERNED_TRANSITION_STALLED',
  incident_phase:'INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF',
  continuity_state:'DIAGNOSIS_RECORDED_CORRECTIVE_ACTION_UNVERIFIED',
  investigation_receipt_sha256:HASH,
  proposed_action:'REQUEST_EXACT_OWNER_APPROVAL',
  blocker_class:'MISSING_OWNER_AUTHORITY',
  governed_action_receipt_sha256:null,
  original_job_completed:false,execution_permitted_by_classification:false,
  owner_approval_granted_by_classification:false,
  repair_verified_by_classification:false
 };
 const classified={
  schema:'reality-governed-continuity-recovery-handoff-v1',
  owner_id:owner,shift_id:shift,
  status:'GOVERNED_RECOVERY_DURABLE_HANDOFFS_CLASSIFIED',
  read_only:true,classification_only:true,action_dispatched:false,
  installation_authorized:false,original_job_completed:false,
  production_changed:false,items:[item],count:1
 };
 const plan=planCategorizedContinuityRecovery({
  classification:classified,ownerId:owner,shiftId:shift,
  registeredActionKeys:['REQUEST_EXACT_OWNER_APPROVAL']});
 assert.equal(plan.items[0].route,'INDEPENDENT_PROVIDER_AUTHORITY_PROOF_REQUIRED');
 assert.equal(plan.provider_authority_proof_count,1);
 assert.equal(plan.ready_for_registered_handler_count,0);
 assert.equal(plan.owner_approval_granted,false);
 assert.equal(plan.action_dispatched,false);
 const forged=planCategorizedContinuityRecovery({
  classification:{...classified,installation_authorized:true},
  ownerId:owner,shiftId:shift,
  registeredActionKeys:['REQUEST_EXACT_OWNER_APPROVAL']});
 assert.equal(forged.status,
  'CONTINUITY_REGISTERED_ROUTE_INDEPENDENT_READBACK_REQUIRED');
});

test('registered route never double executes reviewed or settled original work',()=>{
 const i='cccccccc-cccc-4ccc-cccc-cccccccccccc';
 const state={
  incident_id:i,shift_id:shift,kind:'DURABLE_PROVIDER_FAILURE',
  incident_phase:'INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF',
  continuity_state:'GOVERNED_ACTION_INDEPENDENTLY_REVIEWED_ORIGINAL_UNSETTLED',
  investigation_receipt_sha256:HASH,
  proposed_action:'RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY',
  blocker_class:'PROVIDER_EFFECT_UNKNOWN',
  governed_action_receipt_sha256:HASH,
  independent_action_review_receipt_sha256:HASH,
  original_job_completed:false,execution_permitted_by_classification:false,
  owner_approval_granted_by_classification:false,
  repair_verified_by_classification:false
 };
 const classified={
  schema:'reality-governed-continuity-recovery-handoff-v1',
  owner_id:owner,shift_id:shift,
  status:'GOVERNED_RECOVERY_DURABLE_HANDOFFS_CLASSIFIED',
  read_only:true,classification_only:true,action_dispatched:false,
  installation_authorized:false,original_job_completed:false,
  production_changed:false,items:[state],count:1
 };
 const plan=planCategorizedContinuityRecovery({
  classification:classified,ownerId:owner,shiftId:shift,
  registeredActionKeys:['RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY']});
 assert.equal(plan.items[0].route,'EXACT_ORIGINAL_REENTRY_GATE_REQUIRED');
 assert.equal(plan.ready_for_registered_handler_count,0);
 assert.equal(plan.action_dispatched,false);
});


test('the shared Universe boundary delegates a signed execution once and preserves native refusal',async()=>{
 const {signedUniverse}=await import('../src/reality-universe-interface-v1.js');
 let calls=0;
 const handler=async()=>{calls++;return {status:'SIGNED_MAINTENANCE_CASE_CI_DISPATCH_CONFIRMED_RED_NOT_VERIFIED',
  installation_authorized:false,repair_executed:false,original_job_completed:false,production_changed:false,case_ci_dispatch_confirmed:true};};
 const args={wake,graph,env,action:ACTION,authorityBasis:'SIGNED_EXISTING_WARRANT',handler};
 const blocked=await signedUniverse.executeRegisteredCapability({...args,authorityBasis:'NONE'});
 assert.equal(blocked.executor_invoked,false);assert.equal(calls,0);
 const accepted=await signedUniverse.executeRegisteredCapability(args);
 assert.equal(calls,1);assert.equal(accepted.case_ci_dispatch_confirmed,true);
 assert.equal(accepted.original_job_completed,false);
 const plan=signedUniverse.discover({health:base,ownerId:owner,shiftId:shift,registeredActionKeys:[ACTION]});
 assert.equal(plan.original_job_completed,false);assert.ok(plan.candidate_count>0);
});


test('signed Universe shares the existing event qualification and recovery categorizer without authority expansion',async()=>{
 const {signedUniverse}=await import('../src/reality-universe-interface-v1.js');
 const {selectRegisteredSignedEventCapability,planCategorizedContinuityRecovery}=await import('../src/reality-evidence-driven-capability-router-v1.js');
 assert.equal(signedUniverse.qualifySignedEvent({env:{VERCEL_ENV:'production'}}),null);
 assert.equal(signedUniverse.qualifySignedEvent({env,registeredActionKeys:[ACTION]}),selectRegisteredSignedEventCapability({env,registeredActionKeys:[ACTION]}));
 const read={};
 assert.deepEqual(signedUniverse.discoverRecovery(read),planCategorizedContinuityRecovery(read));
});


test('one Universe entry point preserves operation-specific scope and signed execution refusal',async()=>{
 const {Universe,signedUniverse,createUniverseInterface}=await import('../src/reality-universe-interface-v1.js');
 assert.equal(Universe,signedUniverse);
 assert.equal(Universe.forConversation,createUniverseInterface);
 assert.throws(()=>Universe.forConversation({rootId:owner,worldlineId:shift,worldId:'business:unverified'}),/UNIVERSE_INTERFACE_SCOPE_REQUIRED/);
 const lens=Universe.forConversation({rootId:owner,worldlineId:shift,worldId:'personal:chat:'+'a'.repeat(64)});
 assert.throws(()=>lens.discover({projection:{cognition_context:{world_id:'personal:chat:'+'b'.repeat(64)}}}),/DISCOVERY_SCOPE_MISMATCH/);
 let calls=0;
 const r=await Universe.executeRegisteredCapability({wake,graph,env,action:ACTION,authorityBasis:'NONE',handler:async()=>{calls++}});
 assert.equal(calls,0);assert.equal(r.executor_invoked,false);
 assert.equal(Universe.qualifySignedEvent({env:{VERCEL_ENV:'production'}}),null);
});

test('same signed architecture distinguishes current registered capability from local connection gap without dispatch or development',()=>{
 const releaseSha='a'.repeat(40),workerRunId=UUID;
 const architecture={status:'ARCHITECTURAL_SELF_KNOWLEDGE_READ_ONLY',read_only:true,
  execution_authorized:false,installation_authorized:false,production_changed:false,
  source_census:{release_sha:releaseSha},
  signed_registration_scope:{owner_id:owner,shift_id:shift,worker_run_id:workerRunId,
   release_sha:releaseSha,release_receipt_sha256:HASH,observed_at_ms:Date.now()},
  signed_registered_action_keys:[scope.next_action]};
 const args={health:base,ownerId:owner,shiftId:shift,workerRunId,releaseSha,
  registeredActionKeys:[],architecture};
 const p=planGovernedCapabilitiesFromOwnerReceipts(args);
 assert.equal(p.source_actions[0].capability_qualification.status,'CURRENT_RELEASE_REGISTRATION_OBSERVED_CONNECTION_RECHECK_REQUIRED');
 assert.equal(p.source_actions[0].next_qualification_action,'RECHECK_EXISTING_REGISTERED_CAPABILITY_CONNECTION_AND_ACTIVATION');
 assert.equal(p.source_actions[0].capability_qualification.development_authorized,false);
 assert.equal(p.source_actions[1].capability_qualification.status,'IMPLEMENTATION_AND_CONNECTION_UNKNOWN');
 assert.equal(p.executable_registered_count,0);
 assert.equal(p.executor_invoked,false);
 for(const s of [{owner_id:shift},{shift_id:owner},{worker_run_id:owner},
   {release_sha:'b'.repeat(40)},{observed_at_ms:Date.now()-61000}]){
  const a={...architecture,signed_registration_scope:{...architecture.signed_registration_scope,...s}};
  const r=planGovernedCapabilitiesFromOwnerReceipts({...args,architecture:a});
  assert.equal(r.source_actions[0].capability_qualification.status,'IMPLEMENTATION_AND_CONNECTION_UNKNOWN');
 }
 const available=planGovernedCapabilitiesFromOwnerReceipts({...args,registeredActionKeys:[scope.next_action]});
 assert.equal(available.source_actions[0].capability_qualification.status,'LANE_HANDLER_REGISTERED_CURRENT_CLAIM_REQUIRED');
 assert.equal(available.source_actions[0].capability_qualification.execution_authorized,false);
});


test('Universe is the single parent continuation selection gate; identity, source and release drift cannot select an adapter',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM';
 const source='https://github.com/example/repository/pull/17',work='work:'+'a'.repeat(32);
 const sha='b'.repeat(40),root='aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa',claim='bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb';
 const parent={status:'EXACT_PARENT_CONTINUATION_VERIFIED',stage:'VERIFY',owner_id:owner,shift_id:shift,
  worker_run_id:UUID,event_id:UUID,release_sha:sha,release_claim_id:claim,continuity_root_id:root,
  continuity_head_sha256:HASH,continuity_revision:3,original_work_id:work,source_ref:source,
  new_authority_granted:false,original_job_completed:false,production_changed:false};
 const args={claimedParentStage:'VERIFY',parentContinuation:parent,workerRunId:UUID,
  registeredActionKeys:[key],env:{VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
   REALITY_FINAL_LOOP_REVIEW_TRANSPORT_ENABLED:'true',REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:key},
  delivery:{kind:'RESUME',owner_id:owner,shift_id:shift,event_id:UUID,release_sha:sha,plan_fingerprint:HASH},
  wake:{status:'SHIFT_WORKER_PULSE_DURABLY_RECORDED',shift_id:shift},
  graph:{status:'UNIFIED_OWNER_JOB_CONTROL_READY',owner_id:owner,shift_id:shift,plan_fingerprint:HASH,
   installation_authorized:false,production_changed:false,jobs:[{original_work_id:work,source_ref:source,
    original_kind:'REAL_PR_REVIEW_ORIGINAL',independent_source_proof_verified:true,phase:'BLOCKED'}]},
  release:{status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:UUID,shift_id:shift,release_sha:sha,release_claim_id:claim},
  continuity:{shared_continuity_guard:{status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',
   owner_id:owner,shift_id:shift,continuity_root_id:root,continuity_head_sha256:HASH,revision:3,
   execution_authorized:false,original_job_completed:false}}};
 assert.equal(Universe.qualifySignedEvent(args),key);
 for(const delta of [{stage:'PUBLISH'},{owner_id:shift},{shift_id:owner},{continuity_root_id:shift},
  {continuity_head_sha256:'sha256:'+'c'.repeat(64)},{continuity_revision:4},{release_claim_id:root},
  {source_ref:source+'0'},{original_work_id:'work:'+'c'.repeat(32)},{new_authority_granted:true}]){
  assert.equal(Universe.qualifySignedEvent({...args,parentContinuation:{...parent,...delta}}),null);
 }
 assert.equal(Universe.qualifySignedEvent({...args,graph:{...args.graph,jobs:[]}}),null);
 assert.equal(Universe.qualifySignedEvent({...args,graph:{...args.graph,jobs:[...args.graph.jobs,...args.graph.jobs]}}),null);
 assert.equal(Universe.qualifySignedEvent({...args,graph:{...args.graph,jobs:[{...args.graph.jobs[0],phase:'SETTLED'}]}}),null);
 assert.equal(Universe.qualifySignedEvent({...args,claimedParentStage:'RETURN',
  parentContinuation:{...parent,stage:'RETURN'},graph:{...args.graph,jobs:[{...args.graph.jobs[0],phase:'SETTLED'}]}}),key);
});

test('distinct diagnostic maintenance review uses the existing evidence-only reviewer, not business execution',async()=>{
 const {selectClaimedEvidenceCapability}=await import('../src/reality-evidence-driven-capability-router-v1.js');
 const delivery={kind:'DIAGNOSTIC',event_id:UUID,shift_id:shift,owner_id:owner};
 const receipt={status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',
  event_id:UUID,shift_id:shift,owner_id:owner,worker_run_id:UUID,
  independent_review_only:true,maintenance_diagnostic_review:true,
  investigation_receipt_sha256:HASH,original_work_id:'work:'+'a'.repeat(32),
  source_ref:'https://github.com/example/repo/pull/1',
  execution_authorized:false,installation_authorized:false,replay_authorized:false,
  original_job_completed:false,production_changed:false};
 const invoke=(r=receipt,d=delivery)=>selectClaimedEvidenceCapability({receipt:r,delivery:d,workerRunId:UUID});
 assert.equal(invoke().key,'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY');
 for(const delta of [{maintenance_diagnostic_review:false},{owner_id:shift},{investigation_receipt_sha256:'bad'},
  {original_work_id:'unknown'},{execution_authorized:true},{replay_authorized:true},
  {installation_authorized:true},{diagnostic_only:true},{parent_continuation_stage:'PUBLISH'}])
  assert.throws(()=>invoke({...receipt,...delta}));
 assert.throws(()=>invoke(receipt,{...delivery,kind:'RESUME'}));
});

test('reviewed diagnostic selects only the existing draft builder under its signed evidence-only delivery',async()=>{
 const {selectClaimedEvidenceCapability}=await import('../src/reality-evidence-driven-capability-router-v1.js');
 const delivery={kind:'DIAGNOSTIC',event_id:UUID,shift_id:shift,owner_id:owner};
 const d={schema:'reality-qualified-diagnostic-test-scope-v1',status:'EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED',
  owner_id:owner,shift_id:shift,maintenance_id:UUID,review_worker_run_id:'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee',
  original_work_id:'work:'+'a'.repeat(32),source_ref:'https://github.com/example/repo/pull/7',
  next_action:'QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC',review_receipt_sha256:HASH,grant_receipt_sha256:HASH,
  test_preparation_authorized:true,local_read_only_test_authorized:true,read_only:true,
  ci_provider_dispatch_authorized:false,external_publication_authorized:false,execution_authorized:false,
  installation_authorized:false,business_execution_authorized:false,original_job_completed:false,production_changed:false,
  replay_authorized:false,root_cause_verified:false,frozen_red_verified:false};
 const receipt={status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',event_id:UUID,worker_run_id:UUID,
  shift_id:shift,owner_id:owner,original_work_id:d.original_work_id,source_ref:d.source_ref,
  execution_authorized:false,original_job_completed:false,production_changed:false,installation_authorized:false,
  replay_authorized:false,diagnostic_test_preparation_only:true,diagnostic_test_scope:d};
 const select=(r=receipt,del=delivery)=>selectClaimedEvidenceCapability({receipt:r,delivery:del,workerRunId:UUID});
 assert.equal(select().key,d.next_action);
 for(const delta of [{owner_id:shift},{shift_id:owner},{source_ref:d.source_ref+'1'},
  {review_worker_run_id:UUID},{ci_provider_dispatch_authorized:true},{installation_authorized:true},
  {frozen_red_verified:true},{test_preparation_authorized:false},{review_receipt_sha256:'fake'}])
  assert.throws(()=>select({...receipt,diagnostic_test_scope:{...d,...delta}}));
 assert.throws(()=>select({...receipt,independent_review_only:true}));
 assert.throws(()=>select(receipt,{...delivery,kind:'RESUME'}));
});

test('only the exact signed pinned review receipt closes its read-only wake',()=>{
 const capability='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY';
 const result='PINNED_HISTORICAL_SOURCE_REOBSERVED';
 const bound={owner_id:owner,shift_id:shift,original_work_id:'work:'+'e'.repeat(32),source_ref:scope.source_ref,
  investigation_receipt_sha256:HASH};
 const claimedReceipt={...bound,status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',worker_run_id:UUID,
  event_id:'bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb',execution_authorized:false,production_changed:false,
  pinned_builder_review_only:true,independent_review_only:true,maintenance_diagnostic_review:true};
 const review={...bound,status:result,review_event_id:claimedReceipt.event_id,review_worker_run_id:UUID,
  independent_review_receipt_sha256:HASH,independent_review_receipt_recorded:true,
  historical_source_verified:true,current_execution_target_qualified:false,execution_authorized:false,
  replay_authorized:false,installation_authorized:false,original_job_completed:false,production_changed:false};
 const verify=(c=claimedReceipt,r=review,kind=capability,status=result)=>
  hasVerifiedEvidenceCapabilityOutcome(kind,status,{claimedReceipt:c,review:r});
 assert.equal(verify(),true);
 for(const changed of [{review_event_id:UUID},{review_worker_run_id:claimedReceipt.event_id},
  {owner_id:shift},{shift_id:owner},{original_work_id:'work:'+'0'.repeat(32)},{source_ref:'wrong'},
  {investigation_receipt_sha256:'sha256:'+'e'.repeat(64)},{independent_review_receipt_sha256:null},
  {independent_review_receipt_recorded:false},{historical_source_verified:false},
  {current_execution_target_qualified:true},{original_job_completed:true},{replay_authorized:true},
  {execution_authorized:true},{installation_authorized:true},{production_changed:true}])
  assert.equal(verify(claimedReceipt,{...review,...changed}),false);
 assert.equal(verify({...claimedReceipt,pinned_builder_review_only:false}),false);
 assert.equal(verify(claimedReceipt,review,'REQUALIFY_EXISTING_CONTINUITY_SOURCE'),false);
 assert.equal(verify(claimedReceipt,review,capability,'INDEPENDENT_INVESTIGATION_REVIEW_RECORDED_ORIGINAL_OPEN'),false);
 assert.equal(hasVerifiedEvidenceCapabilityOutcome(capability,result),false);
 assert.equal(hasVerifiedEvidenceCapabilityOutcome(capability,'INDEPENDENT_INVESTIGATION_REVIEW_RECORDED_ORIGINAL_OPEN'),true);
});

test('exact child review qualifies and executes through Universe without granting a new effect',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM';
 const source='https://github.com/example/repository/pull/17',work='work:'+'a'.repeat(32),sha='b'.repeat(40);
 const routeEnv={VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_FINAL_LOOP_REVIEW_TRANSPORT_ENABLED:'true',REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:action};
 const h={schema:'reality-canonical-approved-review-scope-v1',owner_id:owner,shift_id:shift,
  parent_original_work_id:work,source_ref:source,continuity_root_id:UUID,continuity_head_sha256:HASH,
  revision:3,effect_type:'READ_ONLY_INTERNAL_PR_REVIEW',canonical_claim_required:true,read_only:true,
  execution_authorized:false,original_job_completed:false,production_changed:false};
 const trigger={status:'FINAL_LOOP_GOVERNED_TRIGGER_EXACT_REVIEW_CLAIM_ROUTE_READY',next_action:action,
  owner_id:owner,shift_id:shift,event_id:UUID,original_work_id:work,source_ref:source,
  continuity_root_id:UUID,continuity_head_sha256:HASH,continuity_revision:3,
  review_claim_route_ready:true,dispatch_permitted:false,execution_authorized_by_trigger:false,canonical_claim_required:true,
  new_attempt_authorized:false,previous_attempt_budget_preserved:true,original_job_completed:false,
  production_changed:false,canonical_claim_handoff:h};
 const route={trigger,wake,graph:{...graph,plan_fingerprint:HASH},env:routeEnv,
  workerRunId:UUID,registeredActionKeys:[action],delivery:{kind:'RESUME',owner_id:owner,shift_id:shift,event_id:UUID,release_sha:sha,plan_fingerprint:HASH},
  release:{status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:UUID,shift_id:shift,release_sha:sha}};
 let calls=0;
 const receipt={status:'FINAL_LOOP_CHILD_REVIEW_INDEPENDENTLY_VERIFIED_PARENT_OPEN',child_review_independently_verified:true,
  independent_receipt_sha256:HASH,installation_authorized:false,repair_executed:false,original_job_completed:false,production_changed:false};
 const run=(r,result=receipt)=>Universe.executeRegisteredCapability({wake:r.wake,graph:r.graph,env:r.env,
  action:Universe.qualifySignedEvent(r),authorityBasis:'SIGNED_EXISTING_WARRANT',handler:async()=>{calls++;return result}});
 for(const r of [{...route,registeredActionKeys:[]},{...route,release:{...route.release,release_sha:'e'.repeat(40)}},
  {...route,trigger:{...trigger,canonical_claim_handoff:{...h,parent_original_work_id:'work:'+'f'.repeat(32)}}}]){
  assert.equal((await run(r)).status,'REGISTERED_CAPABILITY_SIGNED_AUTHORITY_NOT_VERIFIED');
 }
 assert.equal(calls,0);
 const verified=await run(route);
 assert.equal(calls,1);assert.equal(verified.router_status,'REGISTERED_CAPABILITY_HANDLER_INVOKED');
 assert.equal(verified.independent_receipt_sha256,HASH);assert.equal(verified.original_job_completed,false);
 assert.equal((await run(route,{...receipt,installation_authorized:true})).status,'REGISTERED_CAPABILITY_EXECUTION_RECEIPT_UNVERIFIED');
 const worker=readFileSync(new URL('../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 const dispatch=worker.slice(worker.indexOf("const selectedEventHandler="),worker.indexOf("// A verified suspension"));
 assert.match(dispatch,/if\(!claimedParentStage\)\{[\s\S]*?await Universe\.executeRegisteredCapability\(/);
 assert.match(dispatch,/EXACT_CLAIMED_CAPABILITY_CONTINUITY_DRIFT_NO_REPLAY[\s\S]*?await Universe\.executeRegisteredCapability/);
});
