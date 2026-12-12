
-- Independently read the terminal technical receipt through the same signed
-- workline. The native writer deliberately records an OBSERVED technical
-- event: it is not a business RED, a learning disposition, or settlement.
CREATE OR REPLACE FUNCTION public.reality_read_exact_terminal_technical_ci_return_v1(
 p_wake_event uuid,p_worker_run uuid,p_canonical_event uuid,p_checkpoint_receipt uuid,p_observation_sha256 text
) RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $read$
 SELECT pg_catalog.jsonb_build_object(
  'status','EXACT_TERMINAL_TECHNICAL_CI_RETURN_INDEPENDENTLY_READ',
  'wake_event_id',e.event_id,'worker_run_id',p_worker_run,'canonical_event_id',u.event_id,
  'checkpoint_receipt_id',r.receipt_id,'observation_receipt_sha256',p_observation_sha256,
  'owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,'source_ref',e.source_ref,
  'continuity_root_id',u.continuity_root_id,'continuity_head_sha256','sha256:'||u.lineage_hash,
  'continuity_revision',e.continuity_revision+1,'technical_evidence_only',true,
  'original_business_red_verified',false,'original_job_completed',false,'previous_attempt_budget_preserved',true,
  'new_attempt_authorized',false,'execution_authorized',false,'installation_authorized',false,'replay_authorized',false,
  'production_changed',false,'next_action','INDEPENDENTLY_QUALIFY_BUSINESS_ORIGINAL_AND_CASE_SPECIFIC_RED')
 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.final_loop_transition_receipts_v1 r
  ON r.receipt_id=p_checkpoint_receipt AND r.owner_id=e.owner_id AND r.shift_id=e.shift_id
  AND r.original_work_id=e.original_work_id AND r.source_ref=e.source_ref
  AND r.worker_run_id=p_worker_run AND r.continuity_head_sha256=e.continuity_head_sha256
  AND r.expected_revision=e.continuity_revision AND r.decision='REFRESH' AND r.reason_code='BLOCKER_ATTESTATION_PENDING'
 JOIN public.universe_events u ON u.event_id=p_canonical_event AND u.continuity_root_id=r.continuity_root_id
  AND u.event_kind='OBSERVATION' AND u.entity_type='reality_final_loop_terminal_technical_observation_v1'
  AND u.epistemic_status='OBSERVED'
 JOIN public.universe_events parent ON parent.event_id=u.parent_event_id AND parent.continuity_root_id=u.continuity_root_id
  AND parent.worldline_id=u.worldline_id AND 'sha256:'||parent.lineage_hash=e.continuity_head_sha256
 WHERE current_user='service_role' AND e.event_id=p_wake_event AND e.governed_wake_worker_run_id=p_worker_run
  AND e.signal_kind='VERIFIED_REVIEW_TECHNICAL_EVIDENCE'
  AND e.signal_next_action='READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY' AND e.state='SHADOW_OBSERVED'
  AND u.provenance @> pg_catalog.jsonb_build_object('source','SIGNED_TERMINAL_TECHNICAL_CI_READBACK',
   'principal_id',e.owner_id,'worker_run_id',p_worker_run)
  AND u.payload @> pg_catalog.jsonb_build_object('schema','reality-final-loop-terminal-technical-observation-v1',
   'owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,'source_ref',e.source_ref,
   'review_receipt_sha256',e.source_receipt_sha256,'investigation_receipt_sha256',e.previous_receipt_sha256,
   'prior_revision',e.continuity_revision,'prior_head_sha256',e.continuity_head_sha256,
   'technical_evidence_only',true,'previous_attempt_budget_preserved',true,'new_attempt_authorized',false,
   'provider_outcome_verified',false,'original_business_red_verified',false,'original_job_completed',false,
   'execution_authorized',false,'installation_authorized',false,'replay_authorized',false,'production_changed',false,
   'next_action','INDEPENDENTLY_QUALIFY_BUSINESS_ORIGINAL_AND_CASE_SPECIFIC_RED')
  AND u.evidence_refs @> pg_catalog.jsonb_build_array(p_observation_sha256)
  AND p_observation_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(u.payload::text,'UTF8')),'hex')
  AND u.content_hash=pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(u.payload),'UTF8')),'hex')
$read$;
REVOKE ALL ON FUNCTION public.reality_read_exact_terminal_technical_ci_return_v1(uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_terminal_technical_ci_return_v1(uuid,uuid,uuid,uuid,text) TO service_role;
