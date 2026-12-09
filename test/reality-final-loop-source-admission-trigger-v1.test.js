import {Universe} from '../src/reality-universe-interface-v1.js';
import test from 'node:test';
import assert from 'node:assert/strict';
import {routeQualifiedSourceAdmissionTrigger as route,parseFinalLoopGovernedWake,verifyCanonicalGovernedWakeDelivery} from '../src/reality-governed-auto-trigger-v1.0.js';
import {advanceQualifiedLargeParentAdmission as advance,verifyQualifiedSourceAdmissionReadback as reconcile,reconcileExistingOperationalQualification as qualifyReturn,returnAdmittedOriginalToExistingQualifier as returnOriginal} from '../src/reality-final-loop-pr-source-handoff-v1.js';
import {selectRegisteredSignedEventCapability as select,selectClaimedEvidenceCapability} from '../src/reality-evidence-driven-capability-router-v1.js';
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const hash=x=>'sha256:'+x.repeat(64);
const owner=id(1),shift=id(2),root=id(3),plan=id(4),run=id(5),claimId=id(6);
const source='https://github.com/maloney2323/Reality/pull/999',key='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL';
const graph={status:'UNIFIED_OWNER_JOB_CONTROL_READY',owner_id:owner,shift_id:shift,plan_fingerprint:hash('a'),installation_authorized:false,production_changed:false,jobs:[
 {source_ref:source,original_work_id:null,phase:'NOT_ADMITTED',original_kind:'REAL_PR_REVIEW_ORIGINAL',independent_source_proof_verified:true,source_proof_sha256:hash('b')}]};
const staged={status:'FINAL_LOOP_PROPOSED_SOURCE_PLANS_NOT_EXECUTABLE',owner_id:owner,shift_id:shift,plan_fingerprint:hash('a'),read_only:true,execution_authorized:false,original_job_completed:false,plans:[{
 plan_id:plan,source_ref:source,parent_original_work_id:null,parent_source_phase:'NOT_ADMITTED',source_head_sha:'c'.repeat(40),source_manifest_sha256:hash('d'),source_plan_digest_sha256:hash('e'),
 state:'PROPOSED_SOURCE_PLAN_AWAITING_INDEPENDENT_ADMISSION',independent_source_review_verified:false,owner_acceptance_verified:false,child_originals_admitted:0,file_count:9,proposed_scope_count:2}]};
const guard={status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',owner_id:owner,shift_id:shift,continuity_root_id:root,continuity_head_sha256:hash('f'),revision:3,observation_sha256:hash('1'),read_only:true,execution_authorized:false,transition_committed:false,original_job_completed:false,handoffs:[{
 source_ref:source,original_work_id:null,status:'SOURCE_NOT_ADMITTED',continuity_identity_verified:true,execution_authorized:false,original_job_completed:false}]};
const proposal=route({graph,staged,guard});
test('existing Auto Trigger can identify exact unadmitted source without inventing original or authority',()=>{
 assert.equal(proposal.status,'FINAL_LOOP_GOVERNED_ADMISSION_SOURCE_BOUND_PROPOSAL');
 assert.equal(proposal.original_work_id,null);assert.equal(proposal.source_plan_id,plan);assert.equal(proposal.required_registered_capability,key);
 assert.equal(proposal.dispatch_permitted,false);assert.equal(proposal.execution_authorized_by_trigger,false);
 const signal=proposal.operational_trigger_signal;
 assert.equal(signal.input.scope.original_work_id,null);
 assert.equal(signal.input.scope.source_plan_id,plan);
 assert.equal(signal.input.origin_packet_id,null);
 assert.equal(signal.output.parent_packet_id,signal.input.signal.packet_id);
 assert.equal(signal.comparison.state,'INDETERMINATE_MISSING_EVIDENCE');
 for(const changes of [{guard:{...guard,owner_id:id(99)}},{staged:{...staged,plans:[staged.plans[0],staged.plans[0]]}},
  {graph:{...graph,jobs:[{...graph.jobs[0],independent_source_proof_verified:false}]}},
  {guard:{...guard,handoffs:[{...guard.handoffs[0],execution_authorized:true}]}}])
  assert.notEqual(route({graph,staged,guard,...changes}).status,proposal.status);
});
const claim={...proposal,status:'EXACT_SOURCE_ADMISSION_EVENT_CLAIMED',capability_key:key,worker_run_id:run,release_claim_id:claimId,event_id:plan,release_sha:'a'.repeat(40),execution_authorized:false};
const release={status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:run,shift_id:shift,release_claim_id:claimId,release_sha:'a'.repeat(40),original_job_completed:false,release_activated:false};
const db={strictSecrets:true,project:'hvkfreoagbrphwghjajw'};
const env={VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',REALITY_FINAL_LOOP_PARENT_ADMISSION_ENABLED:'true',REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:key,REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:db.project,REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:db.project,VERCEL_GIT_COMMIT_SHA:release.release_sha};
test('a signed source event keeps its exact lineage when another source is eligible',async()=>{
 const other=id(77),otherSource='https://github.com/maloney2323/Reality/pull/998';
 const g={...graph,jobs:[...graph.jobs,{...graph.jobs[0],source_ref:otherSource}]};
 const s={...staged,plans:[{...staged.plans[0],plan_id:other,source_ref:otherSource},...staged.plans]};
 const c={...guard,handoffs:[...guard.handoffs,{...guard.handoffs[0],source_ref:otherSource}]};
 const delivery={kind:'SOURCE_ADMISSION',event_id:plan,owner_id:owner,shift_id:shift,
  plan_fingerprint:graph.plan_fingerprint,release_sha:release.release_sha};
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 function qualify(sourceAdmissionClaim,readback=s){
  const trigger=route({graph:g,staged:readback,guard:c,sourceAdmissionClaim});
  return Universe.planOriginalAdmission({registeredActionKeys:[key],signedSourceAdmission:{
   trigger,delivery,wake:{status:'SHIFT_WORKER_PULSE_DURABLY_RECORDED',shift_id:shift},
   graph:g,release,workerRunId:run,env,sourceAdmissionClaim}});
 }
 assert.equal(route({graph:g,staged:s,guard:c}).status,'FINAL_LOOP_ADMISSION_TRIGGER_EXACT_SOURCE_SELECTION_REQUIRED');
 const decision=qualify(claim).decisions;
 assert.equal(decision.length,1);assert.equal(decision[0].source_event_id,plan);
 assert.equal(decision[0].execution_authorized,false);
 for(const mismatch of [{event_id:other,source_plan_id:other},{source_ref:otherSource},
  {continuity_root_id:id(80)},{continuity_head_sha256:hash('9')},{continuity_revision:2},
  {owner_id:id(99)},{shift_id:id(98)},{source_proof_sha256:hash('0')},
  {execution_authorized:true},{release_claim_id:id(88)}])
  assert.deepEqual(qualify({...claim,...mismatch}).decisions,[]);
 assert.deepEqual(qualify(claim,{...s,plans:[s.plans[0]]}).decisions,[]);
 assert.deepEqual(qualify(claim,{...s,plans:[...s.plans,s.plans.at(-1)]}).decisions,[]);
});

const fresh={status:'FULL_MANIFEST_READ_EXACT_ORIGINAL_ADMISSION_PENDING',source_manifest_complete:true,source_manifest_sha256:proposal.source_manifest_sha256,live_head_sha:proposal.source_head_sha,source_ref:source,owner_id:owner,shift_id:shift,frozen_source_proof_sha256:proposal.source_proof_sha256,original_work_id:null,native_phase:'NOT_ADMITTED',read_only:true,model_invoked:false,github_write_performed:false,owner_approval_granted:false};
test('registered admission adapter rejects unclaimed or stale events before provider/DB and calls existing atomic transaction once on exact claim',async()=>{
 let reads=0,writes=0;
 const args={db,graph,proposal,claim,release,workerRunId:run,env,reobserve:async()=>{reads++;return fresh;},call:async(_db,name,payload)=>{writes++;
  assert.equal(name,'reality_admit_qualified_large_pr_parent_v1');assert.equal(payload.p_plan_id,plan);assert.equal(payload.p_worker_run_id,run);assert.equal(payload.p_fresh_plan,fresh);
  return {status:'LARGE_PARENT_NATIVE_ORIGINAL_BOUND_PENDING_ACCEPTANCE',owner_id:owner,shift_id:shift,plan_id:plan,source_ref:source,source_manifest_sha256:proposal.source_manifest_sha256,original_work_id:'work:'+'1'.repeat(32),original_admitted:true,execution_authorized:false,child_original_admitted:false,owner_approval_granted:false,original_job_completed:false,production_changed:false};}};
 for(const x of [{claim:null},{claim:{...claim,continuity_revision:2}},{claim:{...claim,source_plan_id:id(90)}},{claim:{...claim,event_id:id(90)}},{claim:{...claim,source_head_sha:'f'.repeat(40)}},{release:{...release,release_claim_id:id(91)}},{env:{...env,VERCEL_ENV:'production'}}]){
  assert.equal((await advance({...args,...x})).original_admitted,false);
 }
 assert.equal(reads,0);assert.equal(writes,0);
 assert.equal((await advance({...args,reobserve:async()=>({...fresh,source_manifest_sha256:hash('9')})})).original_admitted,false);assert.equal(writes,0);
 const result=await advance(args);assert.equal(result.original_admitted,true);assert.equal(result.execution_authorized,false);assert.equal(reads,1);assert.equal(writes,1);
 const ambiguous=await advance({...args,call:async()=>{throw Error('transport lost')}});
 assert.equal(ambiguous.original_admitted,null);assert.equal(ambiguous.automatic_retry_permitted,false);
});

test('source admission is a distinct signed event, never a START or ordinary RESUME',()=>{
 const headers={'x-reality-governed-owner-id':owner,'x-reality-governed-shift-id':shift,
  'x-reality-governed-plan-fingerprint':graph.plan_fingerprint,'x-reality-governed-event-id':plan,
  'x-reality-governed-wake-nonce':id(8),'x-reality-governed-wake-kind':'SOURCE_ADMISSION','x-reality-governed-release-sha':release.release_sha};
 const scope=parseFinalLoopGovernedWake(headers);
 const e={...env,REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID:owner,REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID:shift};
 assert.equal(verifyCanonicalGovernedWakeDelivery(scope,e),true);
 assert.equal(verifyCanonicalGovernedWakeDelivery(scope,{...e,REALITY_FINAL_LOOP_PARENT_ADMISSION_ENABLED:'false'}),false);
 assert.equal(verifyCanonicalGovernedWakeDelivery(scope,{...e,REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'}),false);
 assert.equal(verifyCanonicalGovernedWakeDelivery({...scope,kind:'RESUME'},e),false);
 assert.equal(verifyCanonicalGovernedWakeDelivery({...scope,event_id:shift},e),false);
 assert.equal(verifyCanonicalGovernedWakeDelivery({...scope,release_sha:'f'.repeat(40)},e),false);
});


test('uncertain admission returns only the exact independently bound original without replay',()=>{
 const work='work:'+'1'.repeat(32);
 const current={...graph,jobs:[{...graph.jobs[0],original_work_id:work,phase:'BLOCKED'}]};
 const plans={...staged,plans:[{...staged.plans[0],parent_original_work_id:work,parent_source_phase:'BLOCKED'}]};
 const args={proposal,admission:{original_admitted:null},graph:current,staged:plans};
 const r=reconcile(args);
 assert.equal(r.status,'SOURCE_ADMISSION_ORIGINAL_INDEPENDENTLY_REOBSERVED');
 assert.equal(r.original_work_id,work);assert.equal(r.execution_authorized,false);assert.equal(r.automatic_retry_permitted,false);
 for(const changed of [{graph},{staged},{staged:{...plans,plans:[{...plans.plans[0],source_head_sha:'e'.repeat(40)}]}},
  {admission:{original_admitted:true,original_work_id:'work:'+'2'.repeat(32)}},
  {graph:{...current,jobs:[current.jobs[0],current.jobs[0]]}}])
  assert.equal(reconcile({...args,...changed}).status,'SOURCE_ADMISSION_CANONICAL_READBACK_REQUIRED');
});

test('same registered event selector admits only exact source claim and installed capability',()=>{
 const delivery={kind:'SOURCE_ADMISSION',event_id:plan,owner_id:owner,shift_id:shift,plan_fingerprint:graph.plan_fingerprint,release_sha:release.release_sha};
 const args={trigger:proposal,delivery,wake:{status:'SHIFT_WORKER_PULSE_DURABLY_RECORDED',shift_id:shift},
  graph,release,workerRunId:run,registeredActionKeys:[key],env,sourceAdmissionClaim:{...claim,original_job_completed:false,production_changed:false}};
 assert.equal(select(args),key);
 const planThroughUniverse=async changes=>{
  const {Universe}=await import('../src/reality-universe-interface-v1.js');
  const {registeredActionKeys,...signedSourceAdmission}={...args,...changes};
  return Universe.planOriginalAdmission({signedSourceAdmission,registeredActionKeys});
 };
 return (async()=>{
 const planned=await planThroughUniverse({});
 assert.equal(planned.decisions.length,1);
 assert.equal(planned.decisions[0].capability_key,key);
 assert.equal(planned.decisions[0].source_event_id,plan);
 assert.equal(planned.decisions[0].proof_basis,'EXACT_SIGNED_NATIVE_ADMISSION_CLAIM');
 assert.equal(planned.original_job_admitted,false);assert.equal(planned.execution_authorized,false);
 for(const changed of [{registeredActionKeys:[]},{sourceAdmissionClaim:{...args.sourceAdmissionClaim,source_head_sha:'e'.repeat(40)}},
  {delivery:{...delivery,kind:'RESUME'}},{release:{...release,release_claim_id:id(99)}},
  {graph:{...graph,owner_id:id(99)}},{env:{...env,VERCEL_ENV:'production'}}]){
  assert.equal(select({...args,...changed}),null);
  assert.equal((await planThroughUniverse(changed)).decisions.length,0);
 }
 })();
});
test('post-admission qualification uses the existing two evidence-only RPCs, never repeats admission or grants authority',async()=>{
 const seen=[];
 const intake={status:'CONTINUOUS_QUALIFICATION_INBOX_DURABLY_RECONCILED',worker_run_id:run,new_shift_started:false,
  new_original_job_admitted:false,owner_approval_granted:false,execution_authorized:false,installation_authorized:false,production_changed:false};
 const routes={status:'CONTINUITY_QUALIFICATION_ROUTES_RECONCILED',worker_run_id:run,model_execution_authorized:false,
  owner_approval_granted:false,new_original_admitted:false,new_shift_started:false,installation_authorized:false,production_changed:false};
 const call=async(_db,name,args)=>{seen.push(name);assert.equal(args.p_worker_run_id,run);return seen.length===1?intake:routes;};
 assert.deepEqual(await qualifyReturn({db,workerRunId:run,call}),{intake,routes});
 assert.deepEqual(seen,['reality_reconcile_continuous_qualification_inbox_v1','reality_reconcile_continuity_qualification_routes_v1']);
 await assert.rejects(()=>qualifyReturn({db,workerRunId:run,call:async()=>({...intake,execution_authorized:true})}),/AUTHORITY_READBACK_INVALID/);
 assert.equal(await returnOriginal({db,workerRunId:run,readback:{status:'SOURCE_ADMISSION_CANONICAL_READBACK_REQUIRED'},call:async()=>{throw Error('unexpected call')}}),null);
});

test('admitted original uses the existing packet adapter and independently reads its pending owner decision, without model execution',async()=>{
 const work='work:'+'1'.repeat(32),packetId=id(21),acceptance=hash('8');
 const current={...graph,jobs:[{...graph.jobs[0],original_work_id:work,phase:'BLOCKED'}]};
 const plans={...staged,schema:'reality-final-loop-pr-source-plans-readback-v1',child_originals_admitted:0,plans:[{...staged.plans[0],parent_original_work_id:work,parent_source_phase:'BLOCKED'}]};
 const readback=reconcile({proposal,admission:{original_admitted:true,original_work_id:work},graph:current,staged:plans});
 const row={plan_id:plan,source_ref:source,parent_original_work_id:work,source_manifest_sha256:proposal.source_manifest_sha256,
  acceptance_contract_sha256:acceptance,verified_signed_source_goal_contract_prepared:true,owner_goal_acceptance_pending:true,
  independent_goal_acceptance_verified:false,pending_exact_owner_approval:true,child_review_automatically_authorized:false};
 const preflight={status:'FINAL_LOOP_CHILD_GOAL_ACCEPTANCE_PREFLIGHT_READ_ONLY',owner_id:owner,shift_id:shift,plan_fingerprint:graph.plan_fingerprint,read_only:true,execution_authorized:false,original_job_completed:false,plans:[row]};
 const pending={...preflight,plans:[{...row,pending_exact_owner_approval:false,existing_exact_owner_packet_pending:true,existing_exact_owner_packet_id:packetId}]};
 const e={...env,REALITY_FINAL_LOOP_ENGINE_SHADOW_ENABLED:'true',REALITY_FINAL_LOOP_PR_SOURCE_PLAN_STAGING_ENABLED:'true',REALITY_FINAL_LOOP_CHILD_APPROVAL_PREPARATION_ENABLED:'true',REALITY_FINAL_LOOP_SHARED_BENCHMARK_STAGING_ENABLED:'true',REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID:owner,REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID:shift};
 let prepared=0;const names=[];
 const call=async(_db,name,args)=>{names.push(name);switch(name){
 case 'reality_reconcile_continuous_qualification_inbox_v1':return {status:'CONTINUOUS_QUALIFICATION_INBOX_DURABLY_RECONCILED',worker_run_id:run,new_shift_started:false,new_original_job_admitted:false,owner_approval_granted:false,execution_authorized:false,installation_authorized:false,production_changed:false};
 case 'reality_reconcile_continuity_qualification_routes_v1':return {status:'CONTINUITY_QUALIFICATION_ROUTES_RECONCILED',worker_run_id:run,model_execution_authorized:false,owner_approval_granted:false,new_original_admitted:false,new_shift_started:false,installation_authorized:false,production_changed:false};
 case 'reality_read_final_loop_pr_source_plans_v1':return plans;
 case 'reality_read_final_loop_child_approval_preflight_v1':return prepared?pending:preflight;
 case 'reality_prepare_final_loop_child_approval_v1':assert.equal(args.p_plan_id,plan);assert.equal(args.p_worker_run_id,run);prepared++;return {status:'FINAL_LOOP_CHILD_EXACT_OWNER_APPROVAL_REQUIRED',packet_id:packetId,owner_id:owner,shift_id:shift,parent_original_work_id:work,source_ref:source,source_manifest_sha256:proposal.source_manifest_sha256,acceptance_contract_sha256:acceptance,proposal_fingerprint:hash('9'),effect_type:'READ_ONLY_INTERNAL_PR_REVIEW',owner_approval_granted:false,execution_authorized:false,original_job_completed:false};
 default:throw Error('unexpected RPC '+name);}};
 const opts={db,workerRunId:run,readback,claim,release,readGraph:async()=>current,
  operatingLane:{operating_lane:'NORMAL_SIGNED_SHIFT',status:'FINAL_LOOP_WORKER_SHARED_OWNER_PACKET_PREPARATION_ONLY'},
  readCurrentContinuity:async()=>({owner_id:owner,shift_id:shift,shared_continuity_guard:guard}),
  registeredActionKeys:['PREPARE_FINAL_LOOP_CHILD_OWNER_PACKET'],env:e,call};
 const result=await Universe.returnAdmittedOriginalToExistingQualifier(opts);
 assert.equal(result.status,'SOURCE_ADMISSION_EXISTING_OWNER_PACKET_INDEPENDENTLY_REOBSERVED');
 assert.equal(result.packet_id,packetId);assert.equal(result.execution_authorized,false);assert.equal(result.owner_approval_granted,false);
 const second=await Universe.returnAdmittedOriginalToExistingQualifier(opts);
 assert.equal(second.next_governed_action,'AWAIT_EXISTING_EXACT_OWNER_APPROVAL');
 for(const untrusted of [
  {claim:{...claim,capability_key:'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'}},
  {claim:{...claim,source_plan_id:id(22)}},
  {release:{...release,release_claim_id:id(22)}},
  {release:{...release,worker_run_id:id(22)}}
 ]){
  assert.equal(await Universe.returnAdmittedOriginalToExistingQualifier({...opts,...untrusted}),null);
 }
 let reads=0;
 const drift=await returnOriginal({...opts,call:async(...args)=>{
  if(args[1]==='reality_read_final_loop_child_approval_preflight_v1')return preflight;
  return call(...args);
 },readCurrentContinuity:async()=>({owner_id:owner,shift_id:shift,shared_continuity_guard:
  {...guard,continuity_head_sha256:++reads===1?guard.continuity_head_sha256:hash('f')}})});
 assert.equal(drift.status,'SOURCE_ADMISSION_OWNER_PACKET_SCOPE_DRIFT_NO_REPLAY');
 assert.equal(drift.execution_authorized,false);
 assert.equal(prepared,1);
 assert.equal(names.filter(n=>n==='reality_prepare_final_loop_child_approval_v1').length,1);
});


test('combined broker retains original-specific recovery return and all parent continuation proofs',async()=>{
 const {readFile}=await import('node:fs/promises');
 const broker=await readFile(new URL('../sql/reality-final-loop-source-admission-broker-v1.sql',import.meta.url),'utf8');
 const scope=await readFile(new URL('../sql/reality-final-loop-source-admission-release-scope-v1.sql',import.meta.url),'utf8');
 assert.match(broker,/ev\.parent_continuation_stage IN \('INTEGRATE_PREPARE','PUBLISH','VERIFY','RETURN'\)/);
 assert.match(broker,/ev\.parent_continuation_stage IS NULL AND \(\(ev\.signal_kind/);
 assert.match(broker,/PARENT_CONTINUATION_CLAIM_PROOF_UNVERIFIED/);
 assert.match(broker,/stage_final_loop_verified_review_return_v1\(NEW\.run_id\)/);
 assert.match(broker,/read_final_loop_release_successor_scope_v1\(a\.claim_id\) IS NOT NULL/);
 assert.match(broker,/finite business warrant cannot fall through/);
 assert.match(scope,/IF business_review THEN/);
 assert.match(scope,/independent_goal_acceptance_verified'='true'/);
 assert.match(scope,/owner_approval_claim_window_current'='true'/);
 assert.match(scope,/canonical_review_handoff'->>'execution_authorized'='false'/);
});

test('diagnostic-only canonical wake selects the existing investigator, never an ordinary effect lane',()=>{
 const delivery=parseFinalLoopGovernedWake({
  'x-reality-governed-owner-id':owner,'x-reality-governed-shift-id':shift,
  'x-reality-governed-plan-fingerprint':graph.plan_fingerprint,'x-reality-governed-event-id':plan,
  'x-reality-governed-wake-nonce':id(8),'x-reality-governed-wake-kind':'DIAGNOSTIC',
  'x-reality-governed-release-sha':release.release_sha});
 const e={...env,REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID:owner,REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID:shift,
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'REQUALIFY_EXISTING_CONTINUITY_SOURCE'};
 assert.equal(verifyCanonicalGovernedWakeDelivery(delivery,e),true);
 assert.equal(verifyCanonicalGovernedWakeDelivery(delivery,{...e,REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:key}),false);
 assert.equal(verifyCanonicalGovernedWakeDelivery({...delivery,event_id:shift},e),false);
 const receipt={status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',event_id:plan,worker_run_id:run,
  shift_id:shift,owner_id:owner,diagnostic_only:true,diagnostic_incident_id:id(12),diagnostic_evidence_sha256:hash('a'),
  original_work_id:'work:'+'e'.repeat(32),source_ref:source,execution_authorized:false,
  installation_authorized:false,replay_authorized:false,original_job_completed:false,production_changed:false};
 assert.equal(selectClaimedEvidenceCapability({receipt,delivery,workerRunId:run}).key,'REQUALIFY_EXISTING_CONTINUITY_SOURCE');
 for(const patch of [{diagnostic_only:false},{diagnostic_incident_id:null},{owner_id:id(99)},
  {execution_authorized:true},{replay_authorized:true},{installation_authorized:true},
  {investigation_only:true},{parent_continuation_stage:'PUBLISH'},{diagnostic_evidence_sha256:'invalid'}])
  assert.throws(()=>selectClaimedEvidenceCapability({receipt:{...receipt,...patch},delivery,workerRunId:run}));
 assert.throws(()=>selectClaimedEvidenceCapability({receipt,delivery:{...delivery,kind:'RESUME'},workerRunId:run}));
 assert.throws(()=>selectClaimedEvidenceCapability({receipt,delivery,workerRunId:id(99)}));
});
