import {inspectOperationalTriggerInput,inspectOperationalTriggerReturn} from './reality-governed-fragmented-signal-cleaner-v0.1.js';
import {reobserveQualifiedLargePrManifest} from './reality-pr-large-source-qualification-v1.js';
// Canonical signed-worker -> native-scope -> evidence-only DB -> Continuity
// handoff for large PRs. This NEVER dispatches a child or overrides the
// existing <=8-file native admission gate; no parallel engine or worker.
import {inspectCurrentRileyPrReviewSourceReadiness} from './reality-riley-authorized-pr-review-job-v1.js';
import {shiftRpc} from './reality-governed-shift-boundary-v1.js';
import {classifySignedFinalLoopStagedPlanActions,selectStagedRegisteredCapabilities}
 from './reality-final-loop-staged-plan-action-router-v1.js';
import {requestFinalLoopChildApprovalFromAcceptedOriginal} from './reality-final-loop-child-approval-request-v1.js';
import {evaluateRealityFinalLoopChildRecovery}
 from './reality-shift-unified-execution-controller-v1.js';
export const FINAL_LOOP_PR_SOURCE_HANDOFF_VERSION=
 'reality-final-loop-pr-source-handoff-v1';
const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const HASH=/^sha256:[a-f0-9]{64}$/;
const WORK=/^work:[a-f0-9]{32}$/;
const NO_EFFECT=Object.freeze({
 read_only:true,child_execution_authorized:false,
 child_original_admitted:false,owner_approval_granted:false,
 reviewer_effect_produced:false,independent_review_completed:false,
 parent_obligation_remains_open:true,original_job_completed:false,
 shift_completed:false,installation_authorized:false,
 production_changed:false
});
const result=(status,fields={})=>Object.freeze({
 version:FINAL_LOOP_PR_SOURCE_HANDOFF_VERSION,
 status,...NO_EFFECT,...fields
});
const actionFor=phase=>phase==='NOT_ADMITTED'?
 'QUALIFY_DISTINCT_PARENT_ORIGINAL_BEFORE_CHILD_REVIEW':
 phase==='BLOCKED'?
 'RECONCILE_EXISTING_PARENT_BLOCKER_AND_REQUIRE_EXACT_ACCEPTANCE':
 'VERIFY_EXISTING_PARENT_EFFECT_BEFORE_SOURCE_REQUALIFICATION';
export async function connectFinalLoopPrSourcePlanToSignedShift({
 db,graph,inspection,workerRunId,env=process.env,
 call=shiftRpc,fetchImpl=fetch
}={}){
 if(env.VERCEL_ENV!=='preview'||
  env.REALITY_FINAL_LOOP_ENGINE_SHADOW_ENABLED!=='true'||
  graph?.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||
  !UUID.test(graph.owner_id||'')||!UUID.test(graph.shift_id||'')||
  !HASH.test(graph.plan_fingerprint||'')||
  graph.installation_authorized!==false||
  graph.production_changed!==false||
  inspection?.status!=='SIGNED_PR_SOURCE_COMPATIBILITY_OBSERVED_READ_ONLY'||
  inspection.owner_id!==graph.owner_id||
  inspection.shift_id!==graph.shift_id||
  inspection.read_only!==true||
  inspection.worker_claim_consumed!==false||
  !Array.isArray(inspection.source_diagnostics)||
  !Array.isArray(graph.jobs))
  return result('FINAL_LOOP_CHILD_SOURCE_SIGNED_SCOPE_UNVERIFIED');
 const jobs=graph.jobs.filter(j=>
  j.original_kind==='REAL_PR_REVIEW_ORIGINAL'&&
  j.independent_source_proof_verified===true&&j.phase!=='SETTLED');
 if(!jobs.length||jobs.length!==inspection.source_diagnostics.length)
  return result('FINAL_LOOP_CHILD_SOURCE_EXACT_GRAPH_MISMATCH');
 const proposals=[];
 // A corrupt cross-owner/source identity remains a whole-batch rejection.
 // A genuine provider read failure is instead local to that exact source.
 if(new Set(inspection.source_diagnostics.map(d=>d?.source_ref)).size!==jobs.length||
    inspection.source_diagnostics.some(d=>jobs.filter(j=>j.source_ref===d?.source_ref&&
      j.original_work_id===d.original_work_id&&j.phase===d.native_phase).length!==1))
  return result('FINAL_LOOP_CHILD_SOURCE_MANIFEST_SCOPE_MISMATCH');
 for(const d of inspection.source_diagnostics){
  const parents=jobs.filter(j=>
   j.source_ref===d.source_ref&&j.original_work_id===d.original_work_id&&
   j.phase===d.native_phase&&
   j.source_proof_sha256===
    d.large_source_qualification?.frozen_source_proof_sha256);
  const p=d.large_source_qualification;
  if(p===null||p===undefined){
   proposals.push(Object.freeze({
    source_ref:d.source_ref,status:'FULL_SOURCE_MANIFEST_NOT_YET_VERIFIED',
    native_phase:d.native_phase,proposed_scope_count:0,
    next_governed_action:actionFor(d.native_phase)
   }));
   continue;
  }
  if(p.status==='LARGE_PR_FULL_SOURCE_QUALIFICATION_UNVERIFIED'&&
     p.source_ref===d.source_ref&&p.read_only===true&&
     p.source_manifest_complete===false&&p.bounded_scope_count===0&&
     Array.isArray(p.bounded_scopes)&&p.bounded_scopes.length===0&&
     p.parent_obligation_remains_open===true&&p.native_admission_unchanged===true&&
     p.owner_approval_granted===false&&p.worker_claim_consumed===false&&
     p.model_invoked===false&&p.github_write_performed===false&&
     p.independent_review_completed===false&&p.original_job_completed===false&&
     p.installation_authorized===false&&p.production_changed===false){
   proposals.push(Object.freeze({source_ref:d.source_ref,
    status:'FULL_SOURCE_MANIFEST_NOT_YET_VERIFIED',native_phase:d.native_phase,
    proposed_scope_count:0,next_governed_action:actionFor(d.native_phase)}));
   continue;
  }
  const complete=p.source_manifest_complete===true&&
   ['FULL_DRAFT_MANIFEST_READ_REVIEW_AUTHORITY_PENDING',
    'FULL_MANIFEST_READ_EXACT_ORIGINAL_ADMISSION_PENDING']
     .includes(p.status)&&
   p.read_only===true&&p.proposed_only===true&&
   p.parent_obligation_remains_open===true&&
   p.native_admission_unchanged===true&&
   p.worker_claim_consumed===false&&
   p.original_job_completed===false&&
   p.patch_coverage_verified===false&&
   p.independent_review_completed===false&&
   p.cross_scope_review_verified===false&&
   p.owner_approval_granted===false&&
   p.shift_id===graph.shift_id&&p.owner_id===graph.owner_id&&
   p.source_ref===d.source_ref&&
   p.original_work_id===d.original_work_id&&
   parents.length===1&&
   HASH.test(p.source_manifest_sha256||'')&&
   Number.isSafeInteger(p.manifest_file_count)&&
   p.manifest_file_count>=9&&p.manifest_file_count<=500&&
   Number.isSafeInteger(p.bounded_scope_count)&&
   p.bounded_scope_count>=2&&
   Array.isArray(p.bounded_scopes)&&
   p.bounded_scopes.length===p.bounded_scope_count&&
   p.bounded_scopes.reduce((n,g)=>n+g.file_count,0)===p.manifest_file_count&&
   p.bounded_scopes.every(g=>g.file_count>=1&&g.file_count<=8&&
    g.native_child_original_admitted===false&&
    g.child_execution_authorized===false);
  const recoveryPolicy=complete?evaluateRealityFinalLoopChildRecovery({
   parent:parents[0],sourcePlan:p,ownerId:graph.owner_id,
   shiftId:graph.shift_id
  }):null;
  // The native Final Loop controller must accept the full source scope
  // policy before any evidence-only staging. Unverified file inventory
  // must not be turned into even a proposed durable child plan.
  const canonical=complete&&recoveryPolicy?.decision==='SUSPEND'&&
   ['BIND_SIGNED_PARENT_ACCEPTANCE_AND_CHILD_AUTHORITY',
    'ADMIT_EXACT_PARENT_ORIGINAL_BEFORE_RECOVERY'].includes(
     recoveryPolicy.next_governed_action);
  proposals.push(Object.freeze({
   source_ref:d.source_ref,status:canonical?
    'COMPLETE_CHILD_SCOPE_SOURCE_PLAN_STILL_UNADMITTED':
    'CHILD_SOURCE_MANIFEST_OR_SIGNED_IDENTITY_MISMATCH',
   native_phase:d.native_phase,
   original_work_id:d.original_work_id,
   source_manifest_sha256:canonical?p.source_manifest_sha256:null,
   manifest_file_count:canonical?p.manifest_file_count:0,
   proposed_scope_count:canonical?p.bounded_scope_count:0,
   next_governed_action:actionFor(d.native_phase),
   // One canonical Final Loop controller owns these recovery decisions.
   // No source-plan wrapper can override its independent proof gates.
   engine_child_recovery:recoveryPolicy,
   // Local evidence-only proposal, never proof of factual acceptance.
   plan:canonical?p:null
  }));
 }
 if(proposals.some(x=>x.status==='CHILD_SOURCE_MANIFEST_OR_SIGNED_IDENTITY_MISMATCH'))
  return result('FINAL_LOOP_CHILD_SOURCE_MANIFEST_SCOPE_MISMATCH',{
   proposals:proposals.map(({plan,...summary})=>summary)
  });
 const eligible=proposals.filter(x=>
  x.status==='COMPLETE_CHILD_SCOPE_SOURCE_PLAN_STILL_UNADMITTED');
 const summaries=proposals.map(({plan,...summary})=>summary);
 if(eligible.length===0)
  return result('FINAL_LOOP_CHILD_SOURCE_NO_COMPLETE_MANIFEST',{
   owner_id:graph.owner_id,shift_id:graph.shift_id,
   proposals:summaries
  });
 // Two truthful installation targets: an isolated preview database, or an
 // explicitly selected SHARED benchmark for source-plan proposals only.
 // Neither mode grants an owner warrant, an LLM executor, or a provider effect.
 const stagingBase=env.REALITY_FINAL_LOOP_PR_SOURCE_PLAN_STAGING_ENABLED==='true'&&
  db?.strictSecrets===true&&
  db.project===env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF&&
  UUID.test(workerRunId||'')&&typeof call==='function';
 const isolated=stagingBase&&
  env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_DB_ISOLATED==='true'&&
  typeof env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF==='string'&&
  env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF.length>0&&
  db.project===env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF;
 // A shared benchmark is never presented as isolated. Require exact
 // project, owner and currently signed shift identity, from preview-only
 // configuration and the independently checked existing shift graph.
 // This path cannot enable child/model execution or parent publication.
 const sharedBenchmark=stagingBase&&
  env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_STAGING_ENABLED==='true'&&
  env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_DB_ISOLATED!=='true'&&
  env.REALITY_FINAL_LOOP_CHILD_EXECUTION_ENABLED!=='true'&&
  env.REALITY_FINAL_LOOP_PARENT_DELIVERY_ENABLED!=='true'&&
  typeof env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF==='string'&&
  env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF.length>0&&
  db.project===env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF&&
  UUID.test(env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID||'')&&
  UUID.test(env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID||'')&&
  graph.owner_id===env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID&&
  graph.shift_id===env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID;
 if(!isolated&&!sharedBenchmark)
  return result('FINAL_LOOP_SOURCE_PLANS_CONNECTED_ISOLATED_STAGING_NOT_ENABLED',{
   owner_id:graph.owner_id,shift_id:graph.shift_id,
   complete_manifest_count:eligible.length,
   proposals:summaries,
   next_governed_action:'CONFIGURE_EXACT_PREVIEW_ONLY_SOURCE_PLAN_STAGING_TARGET'
  });
 const receipts=[];
 for(const entry of proposals){
  if(!entry.plan){
   receipts.push(Object.freeze({
    source_ref:entry.source_ref,
    status:'NO_FULL_SOURCE_PLAN_FOR_STAGING',
    source_plan_staged:false
   }));
   continue;
  }
  let staged;
  try{
   staged=await call(db,'reality_stage_final_loop_pr_source_plan_v1',{
    p_shift_id:graph.shift_id,p_worker_run_id:workerRunId,p_plan:entry.plan
   },{fetchImpl,timeoutMs:6000});
  }catch{
   staged={status:'CANONICAL_SOURCE_PLAN_DB_RPC_UNAVAILABLE'};
  }
  const accepted=['FINAL_LOOP_SOURCE_PLAN_STAGED_PENDING_GOVERNED_ADMISSION',
   'FINAL_LOOP_SOURCE_PLAN_ALREADY_STAGED_NO_REPLAY'].includes(staged?.status)&&
   UUID.test(staged.plan_id||'')&&
   staged.owner_id===graph.owner_id&&
   staged.shift_id===graph.shift_id&&
   staged.source_ref===entry.source_ref&&
   (staged.parent_original_work_id??null)===(entry.original_work_id??null)&&
   staged.source_manifest_sha256===entry.source_manifest_sha256&&
   staged.source_plan_staged===true&&
   staged.child_original_admitted===false&&
   staged.original_job_completed===false&&
   staged.production_changed===false;
  receipts.push(Object.freeze({
   source_ref:entry.source_ref,
   status:accepted?staged.status:'FINAL_LOOP_SOURCE_PLAN_DB_RECEIPT_UNVERIFIED',
   plan_id:accepted?staged.plan_id:null,
   source_manifest_sha256:entry.source_manifest_sha256,
   source_plan_staged:accepted,
   child_original_admitted:false,
   original_job_completed:false
  }));
 }
 // Signed readback returns child status to the SAME canonical Final Loop
 // decision evaluator. Never infer a verified child from a local proposal.
 const parentRecoveryDecisions=[];
 for(const item of eligible){
  const staged=receipts.find(x=>x.source_ref===item.source_ref&&
   x.source_plan_staged===true&&UUID.test(x.plan_id||''));
  if(!staged){
   parentRecoveryDecisions.push({
    source_ref:item.source_ref,
    status:'CHILD_RECOVERY_DURABLE_PLAN_NOT_VERIFIED'
   });
   continue;
  }
  let canonical;
  try{
   canonical=await call(db,'reality_read_final_loop_child_recovery_v1',{
    p_shift_id:graph.shift_id,p_plan_id:staged.plan_id
   },{fetchImpl,timeoutMs:6000});
  }catch{
   canonical={status:'CHILD_RECOVERY_DB_READ_UNAVAILABLE'};
  }
  const trusted=canonical?.schema==='reality-final-loop-independent-child-readback-v1'&&
   canonical.status==='FINAL_LOOP_CANONICAL_CHILD_RECOVERY_PROOF_NOT_PARENT_SETTLEMENT'&&
   canonical.owner_id===graph.owner_id&&
   canonical.shift_id===graph.shift_id&&
   canonical.parent_original_work_id===item.original_work_id&&
   canonical.parent_source_ref===item.source_ref&&
   canonical.source_manifest_sha256===item.source_manifest_sha256&&
   canonical.source_head_sha===item.plan.live_head_sha&&
   canonical.independent_service_readback_verified===true&&
   canonical.parent_obligation_remains_open===true&&
   canonical.original_job_completed===false&&
   canonical.production_changed===false;
  const original=jobs.find(j=>j.source_ref===item.source_ref&&
   j.original_work_id===item.original_work_id);
  const decision=evaluateRealityFinalLoopChildRecovery({
   parent:original,sourcePlan:item.plan,
   independentChildren:trusted?canonical:null,
   ownerId:graph.owner_id,shiftId:graph.shift_id,
   acceptanceContractSha256:trusted?
    canonical.acceptance_contract_sha256:null
  });
  parentRecoveryDecisions.push(Object.freeze({
   source_ref:item.source_ref,
   original_work_id:item.original_work_id,
   independent_child_ledger_verified:trusted,
   decision:decision.decision,
   next_governed_action:decision.next_governed_action,
   reason:decision.reason,
   original_job_completed:false,
   parent_obligation_remains_open:true
  }));
 }
 return result(receipts.every(x=>x.source_plan_staged)?
   'FINAL_LOOP_PROPOSED_SOURCE_PLANS_DURABLY_STAGED_NOT_EXECUTABLE':
   'FINAL_LOOP_PROPOSED_SOURCE_PLAN_STAGE_PARTIALLY_BLOCKED',{
  owner_id:graph.owner_id,shift_id:graph.shift_id,
  complete_manifest_count:eligible.length,
  proposals:summaries,staging_receipts:receipts,
  parent_child_recovery_decisions:Object.freeze(parentRecoveryDecisions),
  staging_target:sharedBenchmark?'SHARED_BENCHMARK_PROPOSALS_ONLY':'ISOLATED_PREVIEW',
  next_governed_action:'INDEPENDENTLY_QUALIFY_PARENT_ACCEPTANCE_AUTHORITY_AND_CHILD_REVIEW'
 });
}


// A canonical wake selects exactly one signed source before any provider
// read. Reuse the source inspector and proposal stager, not the retired
// shift-wide worker or the downstream source-admission capability.
export async function stageClaimedChildSourcePlan({db,graph,claim,delivery,release,guard,runId,leaseId,
 env=process.env,call=shiftRpc,fetchImpl=fetch,inspect=inspectCurrentRileyPrReviewSourceReadiness}={}){
 const action='STAGE_EXACT_SIGNED_CHILD_SOURCE';
 const held=()=>result('EXACT_SIGNED_CHILD_SOURCE_STAGING_UNVERIFIED',{source_plan_staged:false});
 const q=claim?.exact_child_source_staging_scope;
 if(!q||env.VERCEL_ENV!=='preview'||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
  env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!==action||
  claim.status!=='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'||claim.execution_authorized!==false||claim.production_changed!==false||
  delivery?.kind!=='RESUME'||delivery.release_sha!==env.VERCEL_GIT_COMMIT_SHA||q.event_id!==delivery.event_id||
  q.event_id!==claim.event_id||q.worker_run_id!==runId||claim.worker_run_id!==runId||q.lease_id!==leaseId||
  [q.event_id,runId,leaseId,q.continuity_root_id,q.owner_id,q.shift_id].some(x=>!UUID.test(x||''))||
  q.owner_id!==delivery.owner_id||q.shift_id!==delivery.shift_id||
  release?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||release.worker_run_id!==runId||
  release.shift_id!==q.shift_id||release.release_sha!==delivery.release_sha||release.release_activated!==false||
  guard?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||guard.execution_authorized!==false||
  guard.owner_id!==q.owner_id||guard.shift_id!==q.shift_id||guard.continuity_root_id!==q.continuity_root_id||
  guard.continuity_head_sha256!==q.continuity_head_sha256||guard.revision!==q.continuity_revision||
  graph?.owner_id!==q.owner_id||graph.shift_id!==q.shift_id||graph.plan_fingerprint!==delivery.plan_fingerprint||
  graph.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||graph.installation_authorized!==false||graph.production_changed!==false||
  !WORK.test(q.original_work_id||'')||!HASH.test(q.source_proof_sha256||'')||!Array.isArray(graph.jobs))return held();
 const signalInput=inspectOperationalTriggerInput({scope:q,evidenceDigest:q.child_source_evidence_sha256,guard});
 if(!signalInput)return held();
 const jobs=graph.jobs.filter(j=>j.original_work_id===q.original_work_id&&j.source_ref===q.source_ref&&
  j.source_proof_sha256===q.source_proof_sha256&&j.independent_source_proof_verified===true&&
  j.original_kind==='REAL_PR_REVIEW_ORIGINAL'&&['BLOCKED','CLAIMED'].includes(j.phase));
 if(jobs.length!==1)return held();
 const exactGraph={...graph,jobs};
 const inspection=await inspect({graph:exactGraph,env,fetchImpl});
 const stage=await connectFinalLoopPrSourcePlanToSignedShift({db,graph:exactGraph,inspection,workerRunId:runId,env,fetchImpl,
  call:async(db,rpc,args,opts)=>rpc==='reality_stage_final_loop_pr_source_plan_v1'?
   call(db,'reality_stage_exact_signed_child_source_plan_v1',{
    p_event_id:q.event_id,p_worker_run_id:runId,p_lease_id:leaseId,p_plan:args.p_plan
   },opts):call(db,rpc,args,opts)});
 const receipt=stage.staging_receipts?.[0];
 if(stage.status!=='FINAL_LOOP_PROPOSED_SOURCE_PLANS_DURABLY_STAGED_NOT_EXECUTABLE'||
  stage.staging_receipts?.length!==1||receipt.source_plan_staged!==true||receipt.source_ref!==q.source_ref||
  !UUID.test(receipt.plan_id||'')||!HASH.test(receipt.source_manifest_sha256||''))return held();
 const observed=await call(db,'reality_read_final_loop_pr_source_plans_v1',{p_shift_id:q.shift_id},{fetchImpl,timeoutMs:6000});
 if(observed?.status!=='FINAL_LOOP_PROPOSED_SOURCE_PLANS_NOT_EXECUTABLE'||observed.owner_id!==q.owner_id||observed.shift_id!==q.shift_id||
  observed.plan_fingerprint!==graph.plan_fingerprint||observed.read_only!==true||observed.execution_authorized!==false||
  observed.original_job_completed!==false||!Array.isArray(observed.plans)||
  observed.plans.filter(r=>r.plan_id===receipt.plan_id&&r.source_ref===q.source_ref&&r.parent_original_work_id===q.original_work_id&&
   r.source_proof_sha256===q.source_proof_sha256&&r.source_manifest_sha256===receipt.source_manifest_sha256).length!==1)return held();
 return result('EXACT_SIGNED_CHILD_SOURCE_PLAN_STAGED_AND_REOBSERVED',{source_plan_staged:true,plan_id:receipt.plan_id,
  source_ref:q.source_ref,original_work_id:q.original_work_id,source_manifest_sha256:receipt.source_manifest_sha256,
  operational_signal_return:inspectOperationalTriggerReturn({input:signalInput,status:'EXACT_SIGNED_CHILD_SOURCE_PLAN_STAGED_AND_REOBSERVED',
   nextAction:'INDEPENDENTLY_QUALIFY_PARENT_ACCEPTANCE_AUTHORITY_AND_CHILD_REVIEW',providerWriteAttempted:false}),
  execution_authorized:false});
}

// The registered admission adapter is deliberately unusable without a fresh
// source-bound trigger, an independently claimed event and actual signed
// release wake. The DB transaction independently rechecks all bindings.
export async function advanceQualifiedLargeParentAdmission({
 db,graph,proposal,claim,release,workerRunId,env=process.env,
 call=shiftRpc,fetchImpl=fetch,githubToken,reobserve=reobserveQualifiedLargePrManifest
}={}){
 const key='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL';
 const out=(status,extra={})=>Object.freeze({status,...extra,execution_authorized:false,
  child_original_admitted:false,owner_approval_granted:false,original_job_completed:false,production_changed:false});
 if(env.VERCEL_ENV!=='preview'||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
  env.REALITY_FINAL_LOOP_PARENT_ADMISSION_ENABLED!=='true'||env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!==key||
  db?.strictSecrets!==true||db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF||
  db.project!==env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF||
  proposal?.status!=='FINAL_LOOP_GOVERNED_ADMISSION_SOURCE_BOUND_PROPOSAL'||
  proposal.required_registered_capability!==key||proposal.original_work_id!==null||
  proposal.dispatch_permitted!==false||proposal.execution_authorized_by_trigger!==false||
  graph?.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||graph.owner_id!==proposal.owner_id||
  graph.shift_id!==proposal.shift_id||graph.plan_fingerprint!==proposal.plan_fingerprint||
  graph.installation_authorized!==false||graph.production_changed!==false||
  !UUID.test(workerRunId||'')||!UUID.test(proposal.source_plan_id||'')||
  claim?.status!=='EXACT_SOURCE_ADMISSION_EVENT_CLAIMED'||claim.capability_key!==key||
  claim.worker_run_id!==workerRunId||claim.owner_id!==proposal.owner_id||claim.shift_id!==proposal.shift_id||
  claim.source_plan_id!==proposal.source_plan_id||claim.source_ref!==proposal.source_ref||
  claim.source_proof_sha256!==proposal.source_proof_sha256||claim.source_plan_digest_sha256!==proposal.source_plan_digest_sha256||
  claim.source_manifest_sha256!==proposal.source_manifest_sha256||claim.original_work_id!==null||
  claim.plan_fingerprint!==proposal.plan_fingerprint||
  claim.continuity_root_id!==proposal.continuity_root_id||claim.continuity_head_sha256!==proposal.continuity_head_sha256||
  claim.continuity_revision!==proposal.continuity_revision||claim.execution_authorized!==false||
  !UUID.test(claim.release_claim_id||'')||claim.event_id!==proposal.source_plan_id||
  claim.source_head_sha!==proposal.source_head_sha||
  release?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||release.worker_run_id!==workerRunId||
  release.shift_id!==proposal.shift_id||release.release_claim_id!==claim.release_claim_id||
  release.release_sha!==env.VERCEL_GIT_COMMIT_SHA||claim.release_sha!==release.release_sha||
  release.original_job_completed!==false||release.release_activated!==false)
  return out('LARGE_PARENT_EXACT_SIGNED_ADMISSION_EVENT_REQUIRED',{original_admitted:false});
 const jobs=graph.jobs.filter(j=>j.source_ref===proposal.source_ref&&j.original_work_id===null&&
  j.phase==='NOT_ADMITTED'&&j.original_kind==='REAL_PR_REVIEW_ORIGINAL'&&
  j.independent_source_proof_verified===true&&j.source_proof_sha256===proposal.source_proof_sha256);
 if(jobs.length!==1)return out('LARGE_PARENT_SOURCE_GRAPH_CHANGED',{original_admitted:false});
 const fresh=await reobserve({job:jobs[0],ownerId:graph.owner_id,shiftId:graph.shift_id,fetchImpl,githubToken});
 if(fresh?.status!=='FULL_MANIFEST_READ_EXACT_ORIGINAL_ADMISSION_PENDING'||
  fresh.source_manifest_complete!==true||fresh.source_manifest_sha256!==proposal.source_manifest_sha256||
  fresh.live_head_sha!==proposal.source_head_sha||fresh.source_ref!==proposal.source_ref||
  fresh.owner_id!==proposal.owner_id||fresh.shift_id!==proposal.shift_id||
  fresh.frozen_source_proof_sha256!==proposal.source_proof_sha256||fresh.original_work_id!==null||
  fresh.native_phase!=='NOT_ADMITTED'||fresh.read_only!==true||fresh.model_invoked!==false||
  fresh.github_write_performed!==false||fresh.owner_approval_granted!==false)
  return out('LARGE_PARENT_CURRENT_MANIFEST_REQUALIFICATION_REQUIRED',{original_admitted:false});
 let receipt;
 try{receipt=await call(db,'reality_admit_qualified_large_pr_parent_v1',{
  p_plan_id:proposal.source_plan_id,p_worker_run_id:workerRunId,p_fresh_plan:fresh
 },{fetchImpl,timeoutMs:6000});}
 catch{return out('LARGE_PARENT_ADMISSION_WRITE_OUTCOME_UNKNOWN_READBACK_REQUIRED',{original_admitted:null,automatic_retry_permitted:false});}
 if(receipt?.status==='LARGE_PARENT_NATIVE_ORIGINAL_BOUND_PENDING_ACCEPTANCE'&&
  receipt.owner_id===graph.owner_id&&receipt.shift_id===graph.shift_id&&
  receipt.plan_id===proposal.source_plan_id&&receipt.source_ref===proposal.source_ref&&
  receipt.source_manifest_sha256===proposal.source_manifest_sha256&&WORK.test(receipt.original_work_id||'')&&
  receipt.original_admitted===true&&receipt.execution_authorized===false&&receipt.child_original_admitted===false&&
  receipt.owner_approval_granted===false&&receipt.original_job_completed===false&&receipt.production_changed===false)
  return out(receipt.status,{original_admitted:true,original_work_id:receipt.original_work_id,
   source_plan_id:proposal.source_plan_id,next_action:'REOBSERVE_CANONICAL_ADMISSION_AND_QUALIFY_EXISTING_PARENT_GOAL'});
 return out('LARGE_PARENT_ADMISSION_REQUIRES_CANONICAL_READBACK',{original_admitted:false,automatic_retry_permitted:false});
}


// Reconcile one possibly committed admission by reading the existing plan
// and original graph independently. No retry, successor warrant or effect.
export function verifyQualifiedSourceAdmissionReadback({proposal,admission,graph,staged}={}){
 const safe=(status,extra={})=>Object.freeze({status,...extra,read_only:true,
  execution_authorized:false,original_job_completed:false,production_changed:false,automatic_retry_permitted:false});
 if(proposal?.status!=='FINAL_LOOP_GOVERNED_ADMISSION_SOURCE_BOUND_PROPOSAL'||
  !UUID.test(proposal.source_plan_id||'')||
  ![true,null].includes(admission?.original_admitted)||
  graph?.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||graph.owner_id!==proposal.owner_id||
  graph.shift_id!==proposal.shift_id||graph.plan_fingerprint!==proposal.plan_fingerprint||
  graph.installation_authorized!==false||graph.production_changed!==false||!Array.isArray(graph.jobs)||
  staged?.status!=='FINAL_LOOP_PROPOSED_SOURCE_PLANS_NOT_EXECUTABLE'||staged.owner_id!==graph.owner_id||
  staged.shift_id!==graph.shift_id||staged.plan_fingerprint!==graph.plan_fingerprint||
  staged.read_only!==true||staged.execution_authorized!==false||staged.original_job_completed!==false||
  !Array.isArray(staged.plans))return safe('SOURCE_ADMISSION_CANONICAL_READBACK_REQUIRED');
 const plans=staged.plans.filter(p=>p.plan_id===proposal.source_plan_id&&p.source_ref===proposal.source_ref);
 if(plans.length!==1)return safe('SOURCE_ADMISSION_CANONICAL_READBACK_REQUIRED');
 const p=plans[0];
 if(!WORK.test(p.parent_original_work_id||'')||p.parent_source_phase!=='BLOCKED'||
  p.source_manifest_sha256!==proposal.source_manifest_sha256||p.source_head_sha!==proposal.source_head_sha||
  p.source_plan_digest_sha256!==proposal.source_plan_digest_sha256||
  (admission.original_admitted===true&&admission.original_work_id!==p.parent_original_work_id))
  return safe('SOURCE_ADMISSION_CANONICAL_READBACK_REQUIRED');
 const matches=graph.jobs.filter(j=>j.source_ref===proposal.source_ref&&j.original_work_id===p.parent_original_work_id&&
  j.source_proof_sha256===proposal.source_proof_sha256&&j.original_kind==='REAL_PR_REVIEW_ORIGINAL'&&
  j.phase==='BLOCKED'&&j.independent_source_proof_verified===true);
 if(matches.length!==1)return safe('SOURCE_ADMISSION_CANONICAL_READBACK_REQUIRED');
 return safe('SOURCE_ADMISSION_ORIGINAL_INDEPENDENTLY_REOBSERVED',{
  original_work_id:p.parent_original_work_id,source_plan_id:p.plan_id,source_ref:p.source_ref,
  owner_id:graph.owner_id,shift_id:graph.shift_id,plan_fingerprint:graph.plan_fingerprint,
  original_admitted:true,next_governed_action:'QUALIFY_EXISTING_PARENT_GOAL_UNDER_CURRENT_AUTHORITY'});
}

// Shared existing Qualifier return. The worker supplies authenticated reads;
// neither this adapter nor the Categorizer grants a successor execution.
export async function reconcileExistingOperationalQualification({db,workerRunId,call=shiftRpc,fetchImpl=fetch}={}){
 if(!UUID.test(workerRunId||'')||typeof call!=='function')throw Error('QUALIFIER_SIGNED_RUN_REQUIRED');
 const args={p_worker_run_id:workerRunId},opts={timeoutMs:12000,fetchImpl};
 const intake=await call(db,'reality_reconcile_continuous_qualification_inbox_v1',args,opts);
 if(intake?.status!=='CONTINUOUS_QUALIFICATION_INBOX_DURABLY_RECONCILED'||intake.worker_run_id!==workerRunId||
  intake.new_shift_started!==false||intake.new_original_job_admitted!==false||intake.owner_approval_granted!==false||
  intake.execution_authorized!==false||intake.installation_authorized!==false||intake.production_changed!==false)
  throw Error('CONTINUOUS_QUALIFIER_AUTHORITY_READBACK_INVALID');
 const routes=await call(db,'reality_reconcile_continuity_qualification_routes_v1',args,opts);
 if(routes?.status!=='CONTINUITY_QUALIFICATION_ROUTES_RECONCILED'||routes.worker_run_id!==workerRunId||
  routes.model_execution_authorized!==false||routes.owner_approval_granted!==false||routes.new_original_admitted!==false||
  routes.new_shift_started!==false||routes.installation_authorized!==false||routes.production_changed!==false)
  throw Error('CONTINUITY_QUALIFICATION_ROUTE_AUTHORITY_INVALID');
 return {intake,routes};
}

// Connect admitted original to the EXISTING Categorizer; exact original and
// source binding are preserved. Missing proof is not an executable action.
export async function returnAdmittedOriginalToExistingQualifier({
 db,workerRunId,readback,claim,release,operatingLane,readCurrentContinuity,readGraph,
 registeredActionKeys=[],env=process.env,call=shiftRpc,fetchImpl=fetch
}={}){
 if(readback?.status!=='SOURCE_ADMISSION_ORIGINAL_INDEPENDENTLY_REOBSERVED'||
  readback.original_admitted!==true||readback.execution_authorized!==false||!WORK.test(readback.original_work_id||'')||
  !UUID.test(readback.source_plan_id||'')||typeof readGraph!=='function'||typeof readCurrentContinuity!=='function'||
  claim?.status!=='EXACT_SOURCE_ADMISSION_EVENT_CLAIMED'||claim.capability_key!=='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL'||
  claim.event_id!==readback.source_plan_id||claim.source_plan_id!==readback.source_plan_id||claim.worker_run_id!==workerRunId||
  claim.owner_id!==readback.owner_id||claim.shift_id!==readback.shift_id||claim.source_ref!==readback.source_ref||
  claim.plan_fingerprint!==readback.plan_fingerprint||claim.execution_authorized!==false||
  release?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||release.worker_run_id!==workerRunId||
  release.shift_id!==claim.shift_id||release.release_claim_id!==claim.release_claim_id||
  release.release_sha!==claim.release_sha||release.release_activated!==false||release.original_job_completed!==false)
  return null;
 await reconcileExistingOperationalQualification({db,workerRunId,call,fetchImpl});
 const continuity=await readCurrentContinuity(),graph=await readGraph();
 if(graph?.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||graph.installation_authorized!==false||graph.production_changed!==false||
  continuity?.owner_id!==graph.owner_id||continuity.shift_id!==graph.shift_id||
  graph.owner_id!==claim.owner_id||graph.shift_id!==claim.shift_id||graph.plan_fingerprint!==claim.plan_fingerprint||
  continuity.shared_continuity_guard?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
  continuity.shared_continuity_guard.continuity_root_id!==claim.continuity_root_id||
  continuity.shared_continuity_guard.execution_authorized!==false||
  !Array.isArray(graph.jobs)||graph.jobs.filter(j=>j.original_work_id===readback.original_work_id&&j.source_ref===readback.source_ref&&
   j.phase==='BLOCKED'&&j.independent_source_proof_verified===true).length!==1)return null;
 const [staged,preflight]=await Promise.all([
  call(db,'reality_read_final_loop_pr_source_plans_v1',{p_shift_id:graph.shift_id},{fetchImpl,timeoutMs:6000}),
  call(db,'reality_read_final_loop_child_approval_preflight_v1',{p_shift_id:graph.shift_id},{fetchImpl,timeoutMs:6000})
 ]);
 const classified=classifySignedFinalLoopStagedPlanActions({graph,staged,preflight,continuity});
 const exact=classified.routes?.filter(r=>r.plan_id===readback.source_plan_id&&r.parent_original_work_id===readback.original_work_id&&r.source_ref===readback.source_ref);
 if(classified.status!=='FINAL_LOOP_STAGED_PLANS_VERIFIED_AND_NEXT_HANDLERS_CLASSIFIED'||exact?.length!==1)return null;
 const chosen=exact[0];
 if(chosen.source_manifest_sha256!==claim.source_manifest_sha256||chosen.source_head_sha!==claim.source_head_sha||
  !graph.jobs.some(j=>j.original_work_id===readback.original_work_id&&j.source_ref===readback.source_ref&&
   j.source_proof_sha256===claim.source_proof_sha256&&HASH.test(j.source_proof_sha256||'')))return null;
 const observedPacket=packetId=>Object.freeze({status:'SOURCE_ADMISSION_EXISTING_OWNER_PACKET_INDEPENDENTLY_REOBSERVED',
  original_work_id:readback.original_work_id,packet_id:packetId,next_governed_action:'AWAIT_EXISTING_EXACT_OWNER_APPROVAL',
  next_registered_handler:null,owner_approval_granted:false,execution_authorized:false,original_job_completed:false,production_changed:false});
 // Reuse a packet already recorded by native reconciliation; never create
 // another on retry. A signed source admission may only propose its own.
 if(chosen.next_governed_action==='AWAIT_EXISTING_EXACT_OWNER_APPROVAL'&&UUID.test(chosen.existing_exact_owner_packet_id||''))
  return observedPacket(chosen.existing_exact_owner_packet_id);
 const stagedPacketCapability=selectStagedRegisteredCapabilities({
  routes:{...classified,routes:[chosen]},operatingLane,graph,registeredActionKeys
 }).find(c=>c.key==='PREPARE_FINAL_LOOP_CHILD_OWNER_PACKET');
 if(stagedPacketCapability){
  const fresh=await readCurrentContinuity();
  const before=continuity.shared_continuity_guard,g=fresh?.shared_continuity_guard;
  if(g?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||g.owner_id!==graph.owner_id||
   g.shift_id!==graph.shift_id||g.continuity_root_id!==before.continuity_root_id||
   g.continuity_head_sha256!==before.continuity_head_sha256||g.revision!==before.revision||g.execution_authorized!==false)
   return Object.freeze({status:'SOURCE_ADMISSION_OWNER_PACKET_SCOPE_DRIFT_NO_REPLAY',
    original_work_id:readback.original_work_id,execution_authorized:false,original_job_completed:false,production_changed:false});
  const packet=await requestFinalLoopChildApprovalFromAcceptedOriginal({db,graph,workerRunId,selectedRoutes:stagedPacketCapability.routes,env,call,fetchImpl});
  const receipt=packet.approvals?.filter(a=>a.plan_id===chosen.plan_id&&a.source_ref===chosen.source_ref&&
   a.status==='FINAL_LOOP_CHILD_EXACT_OWNER_APPROVAL_REQUIRED'&&a.exact_packet_independently_read_back===true&&
   UUID.test(a.packet_id||'')&&a.owner_approval_granted===false);
  if(receipt?.length===1){
   const observed=await call(db,'reality_read_final_loop_child_approval_preflight_v1',{p_shift_id:graph.shift_id},{fetchImpl,timeoutMs:6000});
   const next=classifySignedFinalLoopStagedPlanActions({graph,staged,preflight:observed,continuity});
   const matches=next.routes?.filter(x=>x.plan_id===chosen.plan_id&&x.parent_original_work_id===readback.original_work_id&&x.source_ref===readback.source_ref&&
    x.next_governed_action==='AWAIT_EXISTING_EXACT_OWNER_APPROVAL'&&x.existing_exact_owner_packet_id===receipt[0].packet_id);
   if(next.status==='FINAL_LOOP_STAGED_PLANS_VERIFIED_AND_NEXT_HANDLERS_CLASSIFIED'&&matches?.length===1)
    return observedPacket(receipt[0].packet_id);
  }
  return Object.freeze({status:'SOURCE_ADMISSION_OWNER_PACKET_READBACK_REQUIRED_NO_REPLAY',original_work_id:readback.original_work_id,
   execution_authorized:false,original_job_completed:false,production_changed:false});
 }
 return Object.freeze({status:'SOURCE_ADMISSION_RETURNED_TO_EXISTING_QUALIFIER',original_work_id:readback.original_work_id,
  next_governed_action:exact[0].next_governed_action,next_registered_handler:exact[0].next_registered_handler,
  execution_authorized:false,original_job_completed:false,production_changed:false});
}
