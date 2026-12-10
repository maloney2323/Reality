import {exactMaintenanceTargetArtifact} from '../supabase/functions/_shared/reality-exact-maintenance-target-artifact-v1.mjs';
export const MAINTENANCE_TARGET_REVIEW_RELEASE='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW';
const hash=/^sha256:[a-f0-9]{64}$/;
const work=/^work:[a-f0-9]{32}$/;
export function selectExactMaintenanceTargetReviewDirection({artifactReadback:r,graph,guard,ownerId,shiftId}={}){
 if(r?.status!=='OWNER_VERIFIED_MAINTENANCE_ARTIFACTS_READ_ONLY'||r.owner_id!==ownerId||
  r.installation_authorized!==false||r.production_changed!==false||!Array.isArray(r.items)||r.count!==r.items.length||
  guard?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||guard.owner_id!==ownerId||
  guard.shift_id!==shiftId||graph?.owner_id!==ownerId||graph.shift_id!==shiftId||
  !Array.isArray(guard.handoffs)||!Array.isArray(graph.jobs))return null;
 const candidates=[];
 for(const a of r.items){
  if(a?.shift_id!==shiftId||a.install_target_verified!==false||
   [a.installation_authorized,a.owner_approval_ready,a.repair_installed,a.original_job_completed].some(v=>v!==false))continue;
  const artifact=exactMaintenanceTargetArtifact({owner_id:ownerId,shift_id:shiftId,maintenance_id:a.maintenance_id,
   source_ref:a.source_ref,candidate_commit_sha:a.candidate_commit_sha,candidate_source_blob_sha:a.candidate_source_blob_sha,
   case_ci_receipt_sha256:a.case_ci_receipt_sha256,artifact_receipt_sha256:a.review_receipt_sha256,github_artifact_digest:a.github_artifact_digest});
  if(!artifact)continue;
  const matches=guard.handoffs.filter(h=>h?.source_ref===artifact.source_ref&&work.test(h.original_work_id||'')&&
   h.continuity_identity_verified===true&&h.qualifier_digest_verified===true&&hash.test(h.qualifier_receipt_sha256||'')&&
   h.independent_internal_ci_verified===true&&h.internal_maintenance_verifier_receipt_sha256===artifact.case_ci_receipt_sha256&&
   h.independent_original_outcome_verified===false&&h.original_job_completed===false&&h.execution_authorized===false);
  if(matches.length!==1||graph.jobs.filter(j=>j.original_work_id===matches[0].original_work_id&&j.source_ref===a.source_ref&&
   j.independent_source_proof_verified===true).length!==1)continue;
  candidates.push(Object.freeze({...matches[0],next_qualified_action:MAINTENANCE_TARGET_REVIEW_RELEASE,
   maintenance_target_review_only:true,exact_target_review_artifact:artifact,installation_authorized:false}));
 }
 return candidates.length===1?candidates[0]:null;
}
export function exactMaintenanceTargetReviewerDirection(s){
 const a=exactMaintenanceTargetArtifact(s?.exact_target_review_artifact);
 return a&&s.maintenance_target_review_only===true&&s.installation_authorized===false&&s.diagnostic_only!==true&&
  a.owner_id===s.owner_id&&a.shift_id===s.shift_id&&a.source_ref===s.source_ref?a:null;
}
