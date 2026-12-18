import {createHash} from 'node:crypto';
import {createRealityGovernedOpenAIGateway} from './reality-governed-openai-gateway-v1.js';
// Actual authenticated original-job recovery coordinator (read-only phase).
// It connects: persisted owner Continuity checkpoint -> external GitHub
// re-observation -> existing autonomous capability loop -> bounded job decision.
// Do not mistake a successful CI rerun for autonomous repair/upgrade/closure.
import {inspectAuthenticatedOriginalWorkRepairEvidence}
 from './reality-recovery-evidence-gate-v0.1.js';
import {runAutonomousClosurePass}
 from './reality-autonomous-closure-orchestrator-v1.0.js';
import {readFreshPersonalGoalState}
 from './reality-personal-goal-readback-v0.1.js';
import {createContinuitySpine}
 from './reality-continuity-spine-v2.0.js';
import {projectRealityUpgradeDiscovery}
 from './reality-upgrade-discovery-v0.1.js';
import {validUuid}
 from './reality-private-chat-store-v0.1.js';

export const REAL_RECOVERY_COORDINATOR_VERSION='reality-real-recovery-coordinator-v0.1';
const requireScope=(ok,code)=>{if(!ok)throw Error(code)};
const SAME_WORK=/^work:[a-f0-9]{32}$/;
export function projectOriginalJobRecoveryLoop({
 originalWorkId,conversationId,evidence,cognitionState,goalId,
}={}){
 requireScope(SAME_WORK.test(String(originalWorkId||''))&&
  validUuid(conversationId)&&
  evidence?.original_work_id===originalWorkId&&
  evidence?.original_job_completed===false&&
  evidence?.external_action_performed===false&&
  evidence?.execution_authorized===false&&
  typeof evidence?.recovery_receipt_id==='string'&&
  evidence.recovery_receipt_id.length>0,
  'LIVE_LOOP_ORIGINAL_WORK_EVIDENCE_REQUIRED');
 requireScope(cognitionState?.state==='NO_CAPABILITY_GAP'||
  cognitionState?.state==='CAPABILITY_ALREADY_REGISTERED',
  'LIVE_LOOP_UNPROVEN_CAPABILITY_CLASSIFICATION');
 const later=evidence.status==='LATER_SUCCESSFUL_CI_RUN_INDEPENDENTLY_OBSERVED';
 const noMatch=evidence.status==='NO_LATER_VERIFIED_SUCCESS_IN_BOUNDED_PROVIDER_WINDOW';
 requireScope(later||noMatch,'LIVE_LOOP_PROVIDER_OBSERVATION_STATUS_INVALID');
 if(later)requireScope(
  evidence.later_success?.run_url?.startsWith(
   'https://github.com/maloney2323/Reality/actions/runs/'),
  'LIVE_LOOP_PROVIDER_SUCCESS_REF_MISSING'
 );
 const upgradeDiscovery=projectRealityUpgradeDiscovery({
  originalWorkId,providerEvidence:evidence,cognitionState,
 });
 const timeline=Object.freeze([
  {step:'ORIGINAL_JOB_RECOVERED',state:'VERIFIED',evidence_ref:evidence.recovery_receipt_id,
   description:'Restored original job and incomplete status from the owner-scoped Continuity checkpoint.'},
  {step:'HISTORICAL_FAILURES_REOBSERVED',state:'VERIFIED',
   evidence_ref:evidence.historical_run_urls?.[0]||null,
   description:'Re-read historical source failures from GitHub.'},
  {step:'CURRENT_PROVIDER_STATE_REOBSERVED',state:later?'VERIFIED':'UNRESOLVED',
   evidence_ref:later?evidence.later_success.run_url:null,
   description:later?'Independently verified a later passing run of the same workflow.':
    'A later passing run could not be established in the bounded GitHub provider window.'},
  {step:'CAPABILITY_GAP_DIAGNOSIS',state:later?'NOT_REQUIRED':'NOT_PROVEN',
   evidence_ref:null,
   description:later?'Do not invent a missing capability when later CI is passing.':
    'Historical failures alone do not prove a missing code capability.'},
  {step:'UPGRADE_EXECUTION',state:later?'SKIPPED_NOT_NEEDED':'BLOCKED_UNPROVEN_GAP',
   evidence_ref:null,
   description:later?'A new self-upgrade is not justified for this already-passing workflow.':
    'Isolated upgrade requires a verified gap and separate exact owner authorization.'},
  {step:'ORIGINAL_JOB_RESUMPTION',state:'WAITING_FOR_ACCEPTANCE',
   evidence_ref:null,
   description:'A passing workflow does not establish root cause or settle the original repair job.'},
  {step:'FINAL_SETTLEMENT',state:'NOT_COMPLETED',evidence_ref:null,
   description:'No final repair outcome has been independently accepted and recorded in Continuity.'},
 ]);
 return Object.freeze({
  version:REAL_RECOVERY_COORDINATOR_VERSION,
  original_work_id:originalWorkId,
  conversation_id:conversationId,
  original_goal_id:goalId,
  recovery_receipt_id:evidence.recovery_receipt_id,
  provider_status:evidence.status,
  provider_passing_run:evidence.later_success?.run_url||null,
  provider_passing_sha:evidence.later_success?.head_sha||null,
  capability_engine_state:cognitionState.state,
  upgrade_discovery:upgradeDiscovery,
  work_discovery:Object.freeze((cognitionState.work_discovery||[]).filter(c=>
   ['PROPOSED','EVIDENCE_NEEDED'].includes(c?.state)&&c.independent_qualification_verified===false&&
   c.execution_authorized===false&&c.external_effects_permitted===false&&c.original_work_created===false&&
   c.continuity_root_id===cognitionState.cognition?.state?.continuity_root_id&&
   c.worldline_id===cognitionState.cognition?.state?.worldline_id).map(c=>Object.freeze({
    ...c, parent_original_work_id:originalWorkId, finding_kind:'EVIDENCE_FOLLOW_UP_FOR_EXISTING_ORIGINAL',
    contextual_evidence_refs:Object.freeze(later?[evidence.later_success.run_url]:[]),
    independently_settled:false,
   }))),
  work_discovery_evidence_resolution:Object.freeze((cognitionState.work_discovery_evidence_resolution||[])
   .filter(r=>r?.status==='EVIDENCE_RESOLUTION_REQUIRED'&&r.execution_authorized===false&&
    r.continuity_root_id===cognitionState.cognition?.state?.continuity_root_id&&
    r.worldline_id===cognitionState.cognition?.state?.worldline_id)),
  current_decision:later?'RECHECK_ACCEPTANCE_NO_UPGRADE_NEEDED':
   'BLOCKED_REQUIRES_ROOT_CAUSE_DIAGNOSIS',
  timeline,
  completed_stages:timeline.filter(s=>s.state==='VERIFIED').length,
  total_stages:timeline.length,
  real_provider_observation:true,
  real_original_job_restored:true,
  real_new_upgrade_executed:false,
  original_job_resumed:false,
  original_job_completed:false,
  action_authorized:false,
  external_action_performed:false,
  requires_fresh_owner_authorization_for_code_changes:true,
 });
}

const RUN_REF='https://github.com/maloney2323/Reality/actions/runs/';
function projectScopedRecoveryObservations({ evidence, workId, goalId, canonical }){
 const input=evidence?.operational_evidence;
 // Older readbacks without observation lineage can still inform the
 // recovery report, but cannot be promoted into discovery evidence.
 if(!input) return { evidence:[],existingWork:[] };
 requireScope(input.schema==='reality-verified-original-recovery-observations-v1'&&
  input.original_work_id===workId&&input.original_goal_id===goalId&&
  input.checkpoint_receipt_id===evidence.recovery_receipt_id&&input.execution_authorized===false&&
  evidence.original_job_completed===false&&evidence.execution_authorized===false&&
  evidence.external_action_performed===false&&Number.isSafeInteger(input.workflow_id)&&input.workflow_id>0&&
  Array.isArray(input.failures)&&input.failures.length>=2&&input.failures.length<=12&&
  Array.isArray(evidence.historical_run_urls)&&input.failures.length===evidence.historical_run_urls.length&&
  new Set(input.failures.map(x=>x?.run_id)).size===input.failures.length&&
  input.failures.every((x,i)=>Number.isSafeInteger(x?.run_id)&&x.run_id>0&&
   x.operational_event_id==='github-actions-run:'+x.run_id&&x.receipt_ref===RUN_REF+x.run_id&&
   x.receipt_ref===evidence.historical_run_urls[i]&&Number.isFinite(Date.parse(x.observed_at))&&
   Date.parse(x.observed_at)<=Date.now()),
  'LIVE_LOOP_DISCOVERY_EVIDENCE_SCOPE_UNVERIFIED');
 const scope={continuity_root_id:canonical.continuity_root_id,worldline_id:canonical.worldline_id};
 const workKey='review-recurring-ci-outcome:'+input.workflow_id+':'+workId;
 const checkedAt=Date.parse(input.source_checked_at||'');
 const present=Number.isFinite(checkedAt)&&evidence.status==='NO_LATER_VERIFIED_SUCCESS_IN_BOUNDED_PROVIDER_WINDOW'&&
  input.source_success===null&&evidence.later_success===null?[{
   ...scope,id:input.checkpoint_receipt_id+':current-workflow:'+input.workflow_id,
   kind:'OBSERVED',claim:'A bounded source read found no later successful run.',
   evidence_type:'SCOPED_WORK_RECURRENCE_READBACK',work_key:workKey,objective_id:goalId,
   checked_at:input.source_checked_at,status:'NO_LATER_SUCCESS_OBSERVED_IN_BOUNDED_READ',
   evidence_refs:[input.checkpoint_receipt_id],execution_authorized:false
  }]:[];
 return {
  evidence:[...present,...input.failures.map(x=>({
   ...scope,id:x.operational_event_id,operational_event_id:x.operational_event_id,
   kind:'OBSERVED',claim:'An independently read provider receipt records a failed run of the same workflow.',
   work_key:workKey,work_kind:'RECURRING_OPERATION',occurred_at:x.observed_at,
   evidence_refs:[x.receipt_ref],
   objective:'Compare recurring workflow failures with current acceptance evidence before treating the original repair as resolved.',
   independently_verified:false,execution_authorized:false,
  }))],
  existingWork:(Array.isArray(input.existing_work_keys)?input.existing_work_keys:[])
   .filter(key=>typeof key==='string'&&key.length<=200).map(work_key=>({...scope,work_key})),
 };
}

export async function inspectAuthenticatedOriginalJobRecoveryLoop({
 session,conversationId,workId,env=process.env,
 inspectEvidence=inspectAuthenticatedOriginalWorkRepairEvidence,
 readGoal=readFreshPersonalGoalState,
 cognition=runAutonomousClosurePass,comparePPF=false,createGateway=createRealityGovernedOpenAIGateway,
}={}){
 requireScope(validUuid(session?.user_id)&&validUuid(conversationId)&&
  SAME_WORK.test(String(workId||''))&&env.VERCEL_ENV==='preview',
  'LIVE_LOOP_AUTHENTICATED_SCOPE_REQUIRED');
 const evidence=await inspectEvidence({session,conversationId,workId,env});
 const grounded=await readGoal({session,conversationId,env});
 requireScope(grounded?.principal_id===session.user_id&&
  grounded?.conversation_id===conversationId&&
  grounded?.state?.active_goal?.status==='ACTIVE'&&
  grounded?.state?.active_goal?.user_confirmed===true&&
  grounded?.state?.active_goal?.goal_id===grounded?.state?.active_goal_id&&
  grounded?.state?.continuity_root_id&&
  grounded?.scope?.worldline&&grounded?.scope?.world,
  'LIVE_LOOP_ORIGINAL_USER_GOAL_UNVERIFIED');
 const canonical=createContinuitySpine({
  continuityRootId:grounded.scope.root,
  worldlineId:grounded.scope.worldline,
  subjectId:session.user_id,
 });
 requireScope(canonical.continuity_root_id===
  grounded.state.continuity_root_id,
  'LIVE_LOOP_CANONICAL_CONTINUITY_SCOPE_CHANGED');
 const worldline=canonical.worldline_id;
 const discovery=projectScopedRecoveryObservations({evidence,workId,
  goalId:grounded.state.active_goal_id,canonical});
 // Cognition examines observed evidence without asserting a missing
 // capability, inventing a new job, or installing an upgrade.
 const original={
  id:workId,continuity_root_id:grounded.state.continuity_root_id,
  worldline_id:worldline,
  status:'BLOCKED',missing_capabilities:[],
 };
 const universe={
  worldId:grounded.scope.world,
  continuityRootId:original.continuity_root_id,
  worldlineId:worldline,
  work:[{id:workId,status:'BLOCKED',missing_capabilities:[]}],
  capabilities:[],particles:[],evidence:discovery.evidence,
 };
 requireScope(typeof original.worldline_id==='string'&&
  original.worldline_id.length>0,'LIVE_LOOP_ORIGINAL_WORLDLINE_REQUIRED');
 const result=await cognition({universe,workItem:original,existingWork:discovery.existingWork});
 const report=projectOriginalJobRecoveryLoop({
  originalWorkId:workId,conversationId,evidence,
  cognitionState:result,goalId:grounded.state.active_goal_id,
 });
 if(!comparePPF)return report;
 // Refuse an unqualified or payload-supplied case before spending model tokens.
 requireScope(env.REALITY_RECOVERY_PPF_COMPARISON_ENABLED==='true'&&evidence.operational_evidence&&
  result.cognition?.state?.continuity_root_id===canonical.continuity_root_id&&
  result.cognition?.state?.worldline_id===worldline,'LIVE_LOOP_PPF_COMPARISON_NOT_ENABLED_OR_UNSCOPED');
 const frame=(e,g)=>{
  const op=e.operational_evidence;
  const active=g.state.active_goal;
  const objective_id=g.state.active_goal_id;
  requireScope(g.principal_id===session.user_id&&g.conversation_id===conversationId&&
   g.state.continuity_root_id===canonical.continuity_root_id&&g.scope.worldline===grounded.scope.worldline&&
   active?.user_confirmed===true&&active.status==='ACTIVE'&&active.goal_id===objective_id&&
   objective_id===report.original_goal_id&&e.recovery_receipt_id===report.recovery_receipt_id&&
   e.original_work_id===workId&&e.original_job_completed===false&&e.execution_authorized===false&&
   e.external_action_performed===false&&op?.original_work_id===workId&&op.original_goal_id===objective_id&&
   op.checkpoint_receipt_id===e.recovery_receipt_id,'LIVE_LOOP_PPF_COMPARISON_EVIDENCE_CHANGED');
  projectScopedRecoveryObservations({evidence:e,workId,goalId:objective_id,canonical});
  const pass=e.later_success;
  requireScope(e.status==='LATER_SUCCESSFUL_CI_RUN_INDEPENDENTLY_OBSERVED'?
   RUN_REF+pass?.run_id===pass?.run_url&&/^[a-f0-9]{40}$/.test(pass?.head_sha||'')&&
    pass?.run_url===op.source_success?.run_url&&pass?.head_sha===op.source_success?.head_sha:
   e.status==='NO_LATER_VERIFIED_SUCCESS_IN_BOUNDED_PROVIDER_WINDOW'&&pass===null&&op.source_success===null,
   'LIVE_LOOP_PPF_COMPARISON_PROVIDER_EVIDENCE_UNVERIFIED');
  return {objective_id,objective:typeof active.title==='string'?active.title.slice(0,700):null,
   goal_receipt:active.last_transition_receipt_id??null,
   original_work_id:workId,workflow_id:op.workflow_id,past_failures:op.failures.map(x=>({receipt_ref:x.receipt_ref,run_id:x.run_id,observed_at:x.observed_at})),
   outcome_window_status:e.status,later_pass:pass,original_job_completed:false,
   refs:[e.recovery_receipt_id,...e.historical_run_urls,...(pass?[pass.run_url]:[])]};
 };
 const hash=x=>'sha256:'+createHash('sha256').update(JSON.stringify(x)).digest('hex');
 const facts=frame(evidence,grounded);
 const evidence_sha256=hash(facts);
 const gateway=createGateway({apiKey:String(env.REALITY_STANDALONE_OPENAI_API_KEY||env.OPENAI_API_KEY||''),
  model:String(env.REALITY_OPENAI_MODEL||'gpt-4.1-mini')});
 const comparison=await gateway.compareReadOnlyRecoveryAdvisories({
  scope:{owner_id:session.user_id,conversation_id:conversationId,original_work_id:workId,
   evidence_sha256,execution_authorized:false},evidence:facts,
  ppf:{past:{independently_read_failures:facts.past_failures.map(x=>x.receipt_ref)},
   present:{objective_id:facts.objective_id,later_pass:facts.later_pass?.run_url??null,
    original_job_completed:false,candidates:report.work_discovery.map(x=>({work_key:x.work_key,
     objective:x.objective,evidence_refs:x.evidence_refs}))},
   future:{conditional_consequences:result.cognition.state.work_discovery_consequences,
    uncertainty:'A prior passing run can change diagnostic priority but cannot settle the original.'}},
  recheckEvidence:async()=>{
   const [fresh,goal]=await Promise.all([inspectEvidence({session,conversationId,workId,env}),
    readGoal({session,conversationId,env})]);
   return hash(frame(fresh,goal));
  }
 });
 // This is a readback of the evidence-qualified next step, not the independent
 // original-outcome Verifier or evidence of operational benefit.
 const expected=facts.later_pass?'RECHECK_EXISTING_ACCEPTANCE':'INVESTIGATE_EXISTING_HANDOFF';
 const agrees=a=>a.decision===expected&&a.evidence_refs.includes(
  facts.later_pass?.run_url??facts.past_failures[0]?.receipt_ref);
 return Object.freeze({...report,ppf_comparison:Object.freeze({...comparison,
  evidence_gate_agreement:{expected,baseline:agrees(comparison.baseline),universe:agrees(comparison.universe)},
  independent_operational_improvement_verified:false})});
}
