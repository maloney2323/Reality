-- Direct-original reviews have their own receipt format. Explicit review pins
-- select only that path. Never fall back to a builder baseline on a failed match.
\if :{?review_receipt_sha256}
\ir reality-isolated-direct-review-source-export-v1.sql
\else
-- Read only on the source benchmark. Supply the verified triage incident ID
-- as a psql variable. Publish only the bounded evidence and digest through
-- trusted preview configuration, never a live database key or warrant.
WITH original AS (
 SELECT i.owner_id,i.shift_id,i.incident_id,i.investigation_receipt_sha256,
  p.parent_original_work_id,p.source_ref,p.source_head_sha,p.source_proof_sha256,
  p.source_manifest_sha256,p.plan_id,r.reconciliation_receipt_sha256,
  r.reconciliation_snapshot,r.reconciliation_checked_at
 FROM reality_internal.owner_shift_continuity_incidents_v1 i
 JOIN reality_internal.owner_internal_maintenance_jobs_v1 m
  ON m.owner_id=i.owner_id AND m.claimed_shift_id=i.shift_id
  AND m.incident_id::text=i.source_evidence->>'maintenance_id' AND m.original_job_completed=false
 JOIN reality_internal.final_loop_pr_source_plans_v1 p
  ON p.owner_id=i.owner_id AND p.shift_id=i.shift_id AND p.source_ref=m.source_ref
 JOIN reality_internal.owner_continuity_qualification_routes_v1 r
  ON r.owner_id=p.owner_id AND r.source_ref=p.source_ref AND r.intake_family='SIGNED_SHIFT_SOURCE'
  AND r.reconciliation_snapshot @> jsonb_build_object(
   'schema','reality-governed-qualifier-cross-layer-proof-v1','plan_id',p.plan_id,
   'owner_id',p.owner_id,'shift_id',p.shift_id,'original_candidate_work_id',p.parent_original_work_id,
   'source_ref',p.source_ref,'source_head_sha',p.source_head_sha,'source_proof_bound',true)
  AND r.reconciliation_receipt_sha256='sha256:'||encode(sha256(convert_to(r.reconciliation_snapshot::text,'UTF8')),'hex')
  AND r.reconciliation_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
 WHERE i.incident_id=:'incident_id'::uuid AND i.kind='SIGNED_MAINTENANCE_BUILDER_FAILED'
  AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  AND i.investigation_receipt_sha256~'^sha256:[a-f0-9]{64}$'
), evidence AS (
 SELECT DISTINCT jsonb_build_object('schema','reality-isolated-source-baseline-v1',
  'owner_id',o.owner_id,'shift_id',o.shift_id,'incident_id',o.incident_id,
  'investigation_receipt_sha256',o.investigation_receipt_sha256,'original_work_id',o.parent_original_work_id,
  'source_ref',o.source_ref,'source_head_sha',o.source_head_sha,'source_proof_sha256',o.source_proof_sha256,
  'source_manifest_sha256',o.source_manifest_sha256,'qualifier_receipt_sha256',o.reconciliation_receipt_sha256,
  'continuity_root_id',i.source_evidence->>'continuity_root_id',
  'continuity_head_sha256',i.source_evidence->>'continuity_head_sha256',
  'continuity_revision',(i.source_evidence->>'continuity_revision')::bigint,
  'execution_authorized',false,'installation_authorized',false,'replay_authorized',false)::text AS baseline
 FROM original o JOIN reality_internal.owner_shift_continuity_incidents_v1 i
 ON i.owner_id=o.owner_id AND i.shift_id=o.shift_id AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
 AND i.evidence_sha256='sha256:'||encode(sha256(convert_to(i.source_evidence::text,'UTF8')),'hex')
 AND i.source_evidence->>'qualifier_receipt_sha256'=o.reconciliation_receipt_sha256
 AND i.source_evidence @> jsonb_build_object('original_work_id',o.parent_original_work_id,
  'source_ref',o.source_ref,'source_proof_sha256',o.source_proof_sha256,'source_head_sha',o.source_head_sha,
  'next_qualified_action','REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY')
)
SELECT baseline,'sha256:'||encode(sha256(convert_to(baseline,'UTF8')),'hex') baseline_sha256
FROM evidence WHERE (SELECT count(*) FROM evidence)=1;
\endif
