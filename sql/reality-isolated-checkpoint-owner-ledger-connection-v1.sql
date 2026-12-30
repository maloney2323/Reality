-- Isolated project only. Do not append to the canonical migration stack.
-- No new tables, triggers, engines, or approval endpoints. Extends the
-- existing release Ledger and the existing owner/worker RPC names.
-- The native database identity must be independently verified before use.
ALTER TABLE reality_internal.governed_worker_release_approvals_v1
 ADD COLUMN IF NOT EXISTS runtime_scope jsonb;

-- Read the PostgreSQL identity that was verified through the isolated and
-- canonical provider endpoints. This is not writable by the caller and
-- does not depend on a session setting or an authority-bearing input.
CREATE OR REPLACE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1()
RETURNS boolean LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $fn$
 SELECT pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  (pg_catalog.pg_control_system()).system_identifier::text,'UTF8')),'hex')
  = 'fa3e88b6e23b69a111adcc3229278e1533accae0021123a3c5453126ddf1c6db'
$fn$;
REVOKE ALL ON FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() TO service_role;

-- Derive a NEW review assignment from the immutable exported investigation.
-- The existing release Ledger stores it separately from the historical
-- receipt; the assigned function is the existing independent verifier role,
-- not an invented claim that this function performed the historical triage.
CREATE OR REPLACE FUNCTION reality_internal.read_isolated_checkpoint_reviewer_assignment_v1(p_scope jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $fn$
DECLARE archived text; h jsonb; a jsonb;
BEGIN
 IF current_user<>'service_role' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR p_scope->>'authority_lane' IS DISTINCT FROM 'ISOLATED_HISTORICAL_CHECKPOINT'
  OR p_scope->>'runtime_database_project_ref' IS DISTINCT FROM 'txqgqqievsttobujcsli'
 THEN RETURN NULL; END IF;
 SELECT u.payload->>'original_verified_export' INTO STRICT archived
 FROM public.universe_events u WHERE u.event_id::text=p_scope->>'archived_evidence_event_id'
  AND u.provenance->>'source_project_ref'='hvkfreoagbrphwghjajw'
  AND u.payload->>'isolated_owner_id'=p_scope->>'owner_id'
  AND u.payload->>'isolated_shift_id'=p_scope->>'shift_id';
 IF archived IS NULL OR pg_catalog.octet_length(archived)>16384
  OR 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(archived,'UTF8')),'hex')
     IS DISTINCT FROM p_scope->>'verified_export_sha256'
 THEN RETURN NULL; END IF;
 h:=archived::jsonb->'proof';
 IF archived::jsonb->>'source_project_ref' IS DISTINCT FROM 'hvkfreoagbrphwghjajw'
  OR NOT coalesce(h @> pg_catalog.jsonb_build_object(
    'status','EXACT_PINNED_BUILDER_TRIAGE_EVIDENCE_READ_ONLY',
    'shift_id',p_scope->>'shift_id','original_work_id',p_scope->>'original_work_id',
    'source_ref',p_scope->>'source_ref','investigation_receipt_sha256',p_scope->>'investigation_receipt_sha256',
    'continuity_head_sha256',p_scope->>'continuity_head_sha256','continuity_revision',p_scope->'continuity_revision',
    'receipt_rechecked_in_ledger',true,'read_only',true,'execution_authorized',false,
    'review_authorized_by_reader',false,'replay_authorized',false,'installation_authorized',false,
    'original_job_completed',false,'production_changed',false),false)
  OR coalesce(h->>'incident_id','') !~ '^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
  OR coalesce(h->>'triage_worker_run_id','') !~ '^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
  OR coalesce(h->>'triage_event_id','') !~ '^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
  OR coalesce(h->>'continuity_root_id','') !~ '^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
  OR h->>'triage_event_id'=p_scope->>'event_id'
 THEN RETURN NULL; END IF;
 a:=pg_catalog.jsonb_build_object(
  'schema','reality-isolated-checkpoint-independent-reviewer-assignment-v1',
  'owner_id',p_scope->>'owner_id','shift_id',p_scope->>'shift_id',
  'original_work_id',p_scope->>'original_work_id','source_ref',p_scope->>'source_ref',
  'historical_incident_id',h->>'incident_id','investigation_receipt_sha256',h->>'investigation_receipt_sha256',
  'verified_export_sha256',p_scope->>'verified_export_sha256','archived_evidence_event_id',p_scope->>'archived_evidence_event_id',
  'triage_event_id',h->>'triage_event_id','triage_worker_run_id',h->>'triage_worker_run_id',
  'continuity_root_id',h->>'continuity_root_id','continuity_head_sha256',h->>'continuity_head_sha256',
  'continuity_revision',h->'continuity_revision','review_event_id',p_scope->>'event_id',
  'release_sha',p_scope->>'release_sha','reviewer_function_id','quality_security_reliability',
  'required_capability','INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',
  'independent_review_recorded',false,'execution_authorized',false,'replay_authorized',false,
  'installation_authorized',false,'production_changed',false);
 RETURN a||pg_catalog.jsonb_build_object('assignment_receipt_sha256',
  'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(a::text,'UTF8')),'hex'));
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_text_representation THEN RETURN NULL;
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.read_isolated_checkpoint_reviewer_assignment_v1(jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_isolated_checkpoint_reviewer_assignment_v1(jsonb) TO service_role;

-- Isolated checkpoint specialization of the existing preparation RPC.
-- Deployment of this contract is isolated-only; the administrator-owned
-- native identity must match the independently checked controller scope.
CREATE OR REPLACE FUNCTION public.reality_prepare_governed_signed_worker_release_v1(
 p_owner_id uuid,p_shift_id uuid,p_scheduled_alias text,p_release_sha text,p_release_ref text,
 p_capability_key text,p_previous_release_sha text,p_previous_release_ref text,
 p_independent_ci_run_id bigint,p_provider_release_proof_sha256 text,
 p_independent_isolation_proof_sha256 text,p_runtime_scope jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE
 s jsonb:=p_runtime_scope;
 archived text;
 h jsonb;
 assignment jsonb;
 fp text;
 rec reality_internal.governed_worker_release_approvals_v1%ROWTYPE;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SIGNED_RELEASE_PREPARE_SERVICE_ONLY';END IF;
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR NOT coalesce(s @> pg_catalog.jsonb_build_object(
   'authority_lane','ISOLATED_HISTORICAL_CHECKPOINT','runtime_database_project_ref','txqgqqievsttobujcsli',
   'owner_id',p_owner_id,'shift_id',p_shift_id,'release_sha',p_release_sha,'release_ref',p_release_ref,
   'capability_key',p_capability_key,'scheduled_alias',p_scheduled_alias,
   'independent_ci_run_id',p_independent_ci_run_id,'provider_release_proof_sha256',p_provider_release_proof_sha256,
   'independent_isolation_proof_sha256',p_independent_isolation_proof_sha256,
   'execution_wake_claimed',false,'replay_authorized',false,'installation_authorized',false,
   'production_changed',false),false)
  OR p_owner_id IS NULL OR p_shift_id IS NULL
  OR p_capability_key IS DISTINCT FROM 'REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  OR p_release_ref IS DISTINCT FROM 'reality/isolated-openai-governance-gateway-20261108'
  OR coalesce(s->>'event_id','') !~ '^[a-f0-9-]{36}$'
  OR coalesce(s->>'nonce','') !~ '^[a-f0-9-]{36}$'
  OR s->>'event_id'=p_shift_id::text
  OR coalesce(s->>'archived_evidence_event_id','') !~ '^[a-f0-9-]{36}$'
  OR coalesce(s->>'verified_export_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(s->>'eligibility_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(s->>'plan_fingerprint','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(s->>'target_deployment_id','') !~ '^dpl_[A-Za-z0-9]+$'
 THEN RETURN pg_catalog.jsonb_build_object('status','ISOLATED_CHECKPOINT_PREPARATION_SCOPE_UNVERIFIED','execution_authorized',false);
 END IF;
 SELECT u.payload->>'original_verified_export' INTO STRICT archived
 FROM public.universe_events u WHERE u.event_id::text=s->>'archived_evidence_event_id'
 AND u.provenance->>'source_project_ref'='hvkfreoagbrphwghjajw'
 AND u.payload->>'isolated_owner_id'=p_owner_id::text
 AND u.payload->>'isolated_shift_id'=p_shift_id::text;
 IF archived IS NULL OR pg_catalog.octet_length(archived)>16384 OR
  'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(archived,'UTF8')),'hex')
     IS DISTINCT FROM s->>'verified_export_sha256'
 THEN RETURN pg_catalog.jsonb_build_object('status','ISOLATED_CHECKPOINT_ARCHIVE_UNVERIFIED','execution_authorized',false);
 END IF;
 h:=archived::jsonb;
 IF h->>'source_project_ref' IS DISTINCT FROM 'hvkfreoagbrphwghjajw'
  OR NOT coalesce(h->'proof' @> pg_catalog.jsonb_build_object(
    'status','EXACT_PINNED_BUILDER_TRIAGE_EVIDENCE_READ_ONLY',
    'shift_id',p_shift_id,'original_work_id',s->>'original_work_id',
    'source_ref',s->>'source_ref','investigation_receipt_sha256',s->>'investigation_receipt_sha256',
    'continuity_head_sha256',s->>'continuity_head_sha256','continuity_revision',s->'continuity_revision',
    'receipt_rechecked_in_ledger',true,'read_only',true,'execution_authorized',false,
    'review_authorized_by_reader',false,'replay_authorized',false,'installation_authorized',false,
    'original_job_completed',false,'production_changed',false),false)
 THEN RETURN pg_catalog.jsonb_build_object('status','ISOLATED_CHECKPOINT_ARCHIVE_LINEAGE_UNVERIFIED','execution_authorized',false);
 END IF;
 -- No caller-provided assignment can replace the Ledger-derived assignment.
 assignment:=reality_internal.read_isolated_checkpoint_reviewer_assignment_v1(s);
 IF s ?| ARRAY['source_check_scope','independent_review_receipt','isolated_review_lease_closure','worker_run_id','lease_id']
  OR s->'source_check_only' IS DISTINCT FROM 'true'::jsonb
  OR coalesce(s->>'source_baseline_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(s->>'target_current_source_head_sha','') !~ '^[a-f0-9]{40}$'
  OR coalesce(s->>'qualifier_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(s->>'source_proof_sha256','') !~ '^sha256:[a-f0-9]{64}$'
 THEN RETURN pg_catalog.jsonb_build_object('status','ISOLATED_SOURCE_BASELINE_REQUIRED','execution_authorized',false);END IF;
 IF assignment IS NULL OR s ? 'reviewer_assignment'
 THEN RETURN pg_catalog.jsonb_build_object('status','ISOLATED_CHECKPOINT_REVIEWER_ASSIGNMENT_UNVERIFIED','execution_authorized',false);
 END IF;
 s:=s||pg_catalog.jsonb_build_object('reviewer_assignment',assignment);
 -- The full scope (including the original evidence digest) is covered by the
 -- fingerprint the owner must approve. This row does not authorize a shift.
 fp:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.jsonb_build_array('ISOLATED_HISTORICAL_CHECKPOINT_V1',s,p_previous_release_sha,p_previous_release_ref)::text,'UTF8')),'hex');
 INSERT INTO reality_internal.governed_worker_release_approvals_v1(
  owner_id,shift_id,scheduled_alias,release_sha,release_ref,capability_key,
  previous_release_sha,previous_release_ref,independent_ci_run_id,provider_release_proof_sha256,
  independent_isolation_proof_sha256,proposal_fingerprint,runtime_scope,expires_at
 ) VALUES(p_owner_id,p_shift_id,p_scheduled_alias,p_release_sha,p_release_ref,p_capability_key,
  p_previous_release_sha,p_previous_release_ref,p_independent_ci_run_id,p_provider_release_proof_sha256,
  p_independent_isolation_proof_sha256,fp,s,pg_catalog.clock_timestamp()+interval '30 minutes')
 ON CONFLICT DO NOTHING;
 SELECT * INTO STRICT rec FROM reality_internal.governed_worker_release_approvals_v1
  WHERE owner_id=p_owner_id AND shift_id=p_shift_id AND release_sha=p_release_sha
   AND capability_key=p_capability_key AND scheduled_alias=p_scheduled_alias
   AND proposal_fingerprint=fp AND runtime_scope=s AND state='PREPARED'
   AND expires_at>pg_catalog.clock_timestamp();
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED',
  'request_id',rec.request_id,'proposal_fingerprint',rec.proposal_fingerprint,
  'owner_id',rec.owner_id,'shift_id',rec.shift_id,'release_sha',rec.release_sha,
  'release_ref',rec.release_ref,'scheduled_alias',rec.scheduled_alias,'capability_key',rec.capability_key,
  'runtime_scope',s,'owner_approval_granted',false,'execution_authorized',false,
  'release_changed',false,'original_job_completed',false,'production_changed',false);
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_text_representation THEN
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_RELEASE_STALE_OR_DIFFERENT_PACKET_NO_REPLAY','execution_authorized',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_prepare_governed_signed_worker_release_v1(
 uuid,uuid,text,text,text,text,text,text,bigint,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_prepare_governed_signed_worker_release_v1(
 uuid,uuid,text,text,text,text,text,text,bigint,text,text,jsonb) TO service_role;

-- Authenticated owner must explicitly approve the pinned packet.
-- No user-controlled ID can approve another owner's request.
CREATE OR REPLACE FUNCTION public.reality_owner_approve_governed_signed_worker_release_v1(
 p_request_id uuid,p_proposal_fingerprint text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
 SET search_path='' AS $fn$
DECLARE rec record; receipt text; now_at timestamptz :=
 pg_catalog.clock_timestamp();
BEGIN
 IF pg_catalog.current_setting('request.jwt.claim.role',true)<>'authenticated'
    OR auth.uid() IS NULL
    OR p_proposal_fingerprint !~ '^sha256:[a-f0-9]{64}$' THEN
  RAISE EXCEPTION 'SIGNED_RELEASE_AUTHENTICATED_OWNER_REQUIRED';
 END IF;
 SELECT * INTO rec
 FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND owner_id=auth.uid()
   AND proposal_fingerprint=p_proposal_fingerprint
   AND state='PREPARED' AND expires_at>now_at FOR UPDATE;
 IF NOT FOUND THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','SIGNED_RELEASE_EXACT_OWNER_PACKET_NOT_APPROVABLE',
   'owner_approval_granted',false);
 END IF;
 IF rec.runtime_scope->>'authority_lane'='ISOLATED_HISTORICAL_CHECKPOINT' AND
   (reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
    OR pg_catalog.current_setting('request.jwt.claim.role',true) IS DISTINCT FROM 'authenticated'
    OR rec.runtime_scope->>'runtime_database_project_ref' IS DISTINCT FROM 'txqgqqievsttobujcsli')
 THEN RETURN pg_catalog.jsonb_build_object('status','ISOLATED_CHECKPOINT_APPROVAL_SCOPE_UNVERIFIED','owner_approval_granted',false);
 END IF;
 receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.concat_ws('|','APPROVED',p_request_id::text,
   rec.proposal_fingerprint,rec.owner_id::text,now_at::text),'UTF8')),'hex');
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET state='APPROVED_ONCE',approved_at=now_at,
  approval_receipt_sha256=receipt
 WHERE request_id=rec.request_id AND state='PREPARED';
 -- Only a fresh, exact approval may publish the initial diagnostic
 -- evidence wake. The existing resume trigger owns transport.
 IF rec.runtime_scope->>'authority_lane'='ISOLATED_HISTORICAL_CHECKPOINT'
  AND pg_catalog.current_setting('reality.runtime.isolated_checkpoint_wake_enabled',true)='true'
 THEN
  INSERT INTO reality_internal.final_loop_resume_conditions_v1(
   shift_id,owner_id,original_work_id,source_ref,condition_kind,subscribed_receipt_sha256,
   continuity_head_sha256,continuity_revision,next_qualified_action,unresolved_proof_gates,proposed_transition)
  VALUES(rec.shift_id,rec.owner_id,rec.runtime_scope->>'original_work_id',rec.runtime_scope->>'source_ref',
   'VERIFIED_INVESTIGATION_REVIEW',receipt,rec.runtime_scope->>'continuity_head_sha256',
   (rec.runtime_scope->>'continuity_revision')::bigint,'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',
   '[]'::jsonb,'RECOVER')
  ON CONFLICT DO NOTHING;
  IF NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 c
   WHERE c.shift_id=rec.shift_id AND c.owner_id=rec.owner_id AND c.original_work_id=rec.runtime_scope->>'original_work_id'
    AND c.source_ref=rec.runtime_scope->>'source_ref' AND c.condition_kind='VERIFIED_INVESTIGATION_REVIEW'
    AND c.subscribed_receipt_sha256=receipt AND c.continuity_head_sha256=rec.runtime_scope->>'continuity_head_sha256'
    AND c.continuity_revision=(rec.runtime_scope->>'continuity_revision')::bigint)
  THEN RAISE EXCEPTION 'ISOLATED_CHECKPOINT_RESUME_CONDITION_CONFLICT';END IF;
  INSERT INTO reality_internal.final_loop_resume_events_v1(
   event_id,shift_id,owner_id,original_work_id,source_ref,signal_kind,source_receipt_sha256,
   previous_receipt_sha256,event_causality_sha256,continuity_head_sha256,continuity_revision,signal_next_action)
  VALUES((rec.runtime_scope->>'event_id')::uuid,rec.shift_id,rec.owner_id,rec.runtime_scope->>'original_work_id',
   rec.runtime_scope->>'source_ref','VERIFIED_INVESTIGATION_REVIEW',rec.runtime_scope->>'investigation_receipt_sha256',receipt,
   'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    pg_catalog.concat_ws('|',rec.shift_id,rec.runtime_scope->>'original_work_id',
     rec.runtime_scope->>'continuity_head_sha256',rec.runtime_scope->>'continuity_revision',
     receipt,rec.runtime_scope->>'investigation_receipt_sha256'),'UTF8')),'hex'),
   rec.runtime_scope->>'continuity_head_sha256',(rec.runtime_scope->>'continuity_revision')::bigint,
   'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY');
 END IF;
 RETURN pg_catalog.jsonb_build_object(
  'status','EXACT_PREVIEW_RELEASE_OWNER_APPROVED',
  'owner_id',rec.owner_id,'shift_id',rec.shift_id,
  'release_sha',rec.release_sha,'release_ref',rec.release_ref,
  'scheduled_alias',rec.scheduled_alias,
  'capability_key',rec.capability_key,'receipt_sha256',receipt,
  'approved_at',now_at,'target_environment','ISOLATED_PREVIEW',
  'production_change_permitted',false,'release_changed',false);
END $fn$;

-- Optional service-only approval read for the independent dispatcher.
CREATE OR REPLACE FUNCTION public.reality_read_governed_signed_worker_release_approval_v1(
 p_owner_id uuid,p_shift_id uuid,p_release_sha text,
 p_scheduled_alias text,p_capability_key text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER
 SET search_path='' AS $fn$
DECLARE a record;
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'SIGNED_RELEASE_APPROVAL_READ_SERVICE_ONLY';
 END IF;
 SELECT * INTO a FROM
  reality_internal.governed_worker_release_approvals_v1
 WHERE owner_id=p_owner_id AND shift_id=p_shift_id
   AND release_sha=p_release_sha AND scheduled_alias=p_scheduled_alias
   AND capability_key=p_capability_key
   AND p_capability_key<>'INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
   AND state='APPROVED_ONCE'
   AND expires_at>pg_catalog.clock_timestamp();
 IF NOT FOUND THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','SIGNED_RELEASE_EXACT_OWNER_APPROVAL_NOT_FOUND',
   'owner_approval_granted',false);
 END IF;
 IF a.runtime_scope->>'authority_lane'='ISOLATED_HISTORICAL_CHECKPOINT' THEN
  IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
    OR a.runtime_scope->>'runtime_database_project_ref' IS DISTINCT FROM 'txqgqqievsttobujcsli'
  THEN RETURN pg_catalog.jsonb_build_object('status','SIGNED_RELEASE_EXACT_OWNER_APPROVAL_NOT_FOUND','owner_approval_granted',false);
  END IF;
  RETURN pg_catalog.jsonb_build_object('status','EXACT_PREVIEW_RELEASE_OWNER_APPROVED',
    'authority_origin','EXACT_ISOLATED_OWNER_CHAT_APPROVAL','target_environment','ISOLATED_PREVIEW',
    'owner_id',a.owner_id,'shift_id',a.shift_id,'release_sha',a.release_sha,'release_ref',a.release_ref,
    'scheduled_alias',a.scheduled_alias,'capability_key',a.capability_key,
    'request_id',a.request_id,'receipt_sha256',a.approval_receipt_sha256,
    'approved_at',a.approved_at,'expires_at',a.expires_at,'runtime_scope',a.runtime_scope,
    'production_change_permitted',false);
 END IF;
 RETURN pg_catalog.jsonb_build_object(
  'status','EXACT_PREVIEW_RELEASE_OWNER_APPROVED',
  'owner_id',a.owner_id,'shift_id',a.shift_id,
  'release_sha',a.release_sha,'release_ref',a.release_ref,
  'scheduled_alias',a.scheduled_alias,
  'capability_key',a.capability_key,
  'receipt_sha256',a.approval_receipt_sha256,
  'approved_at',a.approved_at,
  'target_environment','ISOLATED_PREVIEW',
  'production_change_permitted',false);
END $fn$;

-- Atomic one-use owner-approved claim. No provider mutation here.
CREATE OR REPLACE FUNCTION public.reality_claim_governed_signed_worker_release_v1(
 p_owner_id uuid,p_shift_id uuid,p_release_sha text,p_release_ref text,
 p_capability_key text,p_scheduled_alias text,
 p_previous_release_sha text,p_previous_release_ref text,
 p_independent_ci_run_id bigint
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER
 SET search_path='' AS $fn$
DECLARE r record; claim uuid:=pg_catalog.gen_random_uuid();
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'SIGNED_RELEASE_CLAIM_SERVICE_ONLY';
 END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 a
 SET state='CLAIMED_ONCE',claim_id=claim,
  claimed_at=pg_catalog.clock_timestamp()
 WHERE a.owner_id=p_owner_id AND a.shift_id=p_shift_id
   AND a.release_sha=p_release_sha AND a.release_ref=p_release_ref
   AND a.capability_key=p_capability_key
   AND p_capability_key<>'INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
   AND a.scheduled_alias=p_scheduled_alias
   AND a.previous_release_sha=p_previous_release_sha
   AND a.previous_release_ref=p_previous_release_ref
   AND a.independent_ci_run_id=p_independent_ci_run_id
   AND a.state='APPROVED_ONCE'
   AND a.expires_at>pg_catalog.clock_timestamp()
   AND a.approval_receipt_sha256 IS NOT NULL
   AND a.runtime_scope->>'authority_lane' IS DISTINCT FROM 'ISOLATED_HISTORICAL_CHECKPOINT'
 RETURNING * INTO r;
 IF NOT FOUND THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','SIGNED_RELEASE_EXACT_ONE_USE_AUTHORITY_MISSING',
   'one_use_service_claim',false,'owner_approved_exact_release',false,
   'production_change_permitted',false);
 END IF;
 RETURN pg_catalog.jsonb_build_object(
  'status','EXACT_SIGNED_CAPABILITY_DELIVERY_CLAIMED',
  'owner_id',r.owner_id,'shift_id',r.shift_id,
  'release_sha',r.release_sha,'release_ref',r.release_ref,
  'capability_key',r.capability_key,'scheduled_alias',r.scheduled_alias,
  'previous_release_sha',r.previous_release_sha,
  'previous_release_ref',r.previous_release_ref,
  'independent_ci_run_id',r.independent_ci_run_id,
  'target_environment','ISOLATED_PREVIEW',
  'one_use_service_claim',true,'owner_approved_exact_release',true,
  'claim_id',r.claim_id,
  'approval_receipt_sha256',r.approval_receipt_sha256,
  'production_change_permitted',false,'original_job_completed',false);
END $fn$;

-- Same native wake-claim RPC name, with the already-read exact approval
-- identity as an additional argument. The existing canonical signature and
-- its capability branches are not replaced by this isolated overload.
CREATE OR REPLACE FUNCTION public.reality_claim_canonical_governed_wake_v1(
 p_owner_id uuid,p_shift_id uuid,p_plan_fingerprint text,p_event_id uuid,
 p_nonce uuid,p_kind text,p_release_sha text,p_worker_run_id uuid,p_lease_id uuid,
 p_exact_isolated_approval_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE a reality_internal.governed_worker_release_approvals_v1%ROWTYPE;
 s jsonb;
 new_claim uuid:=pg_catalog.gen_random_uuid();
 now_at timestamptz:=pg_catalog.clock_timestamp();
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CANONICAL_WAKE_SERVICE_ONLY';END IF;
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR p_kind IS DISTINCT FROM 'DIAGNOSTIC' OR p_event_id IS NULL OR p_event_id=p_shift_id OR p_nonce IS NULL
  OR coalesce(p_exact_isolated_approval_sha256,'') !~ '^sha256:[a-f0-9]{64}$'
 THEN RETURN pg_catalog.jsonb_build_object('status','ISOLATED_EXACT_WAKE_SCOPE_UNVERIFIED','execution_authorized',false);
 END IF;
 SELECT * INTO STRICT a FROM reality_internal.governed_worker_release_approvals_v1
  WHERE owner_id=p_owner_id AND shift_id=p_shift_id AND release_sha=p_release_sha
   AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND state='APPROVED_ONCE' AND approved_at IS NOT NULL AND expires_at>now_at
   AND approval_receipt_sha256=p_exact_isolated_approval_sha256
   AND runtime_scope @> pg_catalog.jsonb_build_object(
    'authority_lane','ISOLATED_HISTORICAL_CHECKPOINT','runtime_database_project_ref','txqgqqievsttobujcsli',
    'owner_id',p_owner_id,'shift_id',p_shift_id,'event_id',p_event_id,'nonce',p_nonce,
    'plan_fingerprint',p_plan_fingerprint,'execution_wake_claimed',false,
    'installation_authorized',false,'replay_authorized',false,'production_changed',false)
  FOR UPDATE;
 s:=a.runtime_scope;
 IF s->'reviewer_assignment' IS NULL
  OR s->'reviewer_assignment' IS DISTINCT FROM reality_internal.read_isolated_checkpoint_reviewer_assignment_v1(s)
  OR s->'reviewer_assignment'->>'triage_worker_run_id'=p_worker_run_id::text
 THEN RETURN pg_catalog.jsonb_build_object('status','ISOLATED_CHECKPOINT_REVIEWER_ASSIGNMENT_UNVERIFIED','execution_authorized',false);
 END IF;
 -- A gated signed wake is native Ledger evidence, not a caller's assertion.
 -- Do not consume the approval if it has no independently witnessed wake.
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
  JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker_run_id
  WHERE l.claim_id=p_lease_id AND l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at>now_at AND r.status='STARTED'
   AND r.finished_at IS NULL AND r.started_at>=l.claimed_at AND r.started_at<=now_at)
 THEN RETURN pg_catalog.jsonb_build_object('status','ISOLATED_EXACT_WAKE_LEASE_UNVERIFIED','execution_authorized',false);
 END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 e
 SET governed_wake_worker_run_id=p_worker_run_id,release_continuation_claim_id=new_claim
 WHERE e.event_id=p_event_id AND e.owner_id=p_owner_id AND e.shift_id=p_shift_id
  AND e.original_work_id=s->>'original_work_id' AND e.source_ref=s->>'source_ref'
  AND e.continuity_head_sha256=s->>'continuity_head_sha256' AND e.continuity_revision::text=s->>'continuity_revision'
  AND e.signal_kind='VERIFIED_INVESTIGATION_REVIEW'
  AND e.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
  AND e.state='SHADOW_PENDING' AND e.governed_wake_nonce=p_nonce AND e.governed_wake_request_id IS NOT NULL
  AND e.governed_wake_queued_at>now_at-interval '5 minutes' AND e.governed_wake_queued_at<=now_at
  AND e.governed_wake_worker_run_id IS NULL AND e.release_continuation_claim_id IS NULL
  AND e.source_receipt_sha256=s->>'investigation_receipt_sha256'
  AND e.previous_receipt_sha256=p_exact_isolated_approval_sha256;
 IF NOT FOUND THEN
  RETURN pg_catalog.jsonb_build_object('status','ISOLATED_EXACT_WAKE_MISSING_STALE_OR_CONSUMED','execution_authorized',false);
 END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET
  state='CLAIMED_ONCE',claim_id=new_claim,claimed_at=now_at,
  runtime_scope=s||pg_catalog.jsonb_build_object('execution_wake_claimed',true,'worker_run_id',p_worker_run_id,'lease_id',p_lease_id)
 WHERE request_id=a.request_id AND state='APPROVED_ONCE';
 IF NOT FOUND THEN RAISE EXCEPTION 'ISOLATED_EXACT_WAKE_APPROVAL_CHANGED';END IF;
 RETURN pg_catalog.jsonb_build_object('status','ISOLATED_EXACT_WAKE_DURABLY_CLAIMED',
  'owner_id',p_owner_id,'shift_id',p_shift_id,'event_id',p_event_id,'worker_run_id',p_worker_run_id,
  'lease_id',p_lease_id,'claim_id',new_claim,'approval_receipt_sha256',p_exact_isolated_approval_sha256,
  'reviewer_assignment_receipt_sha256',s->'reviewer_assignment'->>'assignment_receipt_sha256',
  'release_sha',p_release_sha,'execution_authorized',false,'installation_authorized',false,
  'production_changed',false,'original_job_completed',false);
EXCEPTION WHEN no_data_found OR too_many_rows THEN
 RETURN pg_catalog.jsonb_build_object('status','ISOLATED_EXACT_WAKE_MISSING_STALE_OR_CONSUMED','execution_authorized',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_claim_canonical_governed_wake_v1(
 uuid,uuid,text,uuid,uuid,text,text,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_canonical_governed_wake_v1(
 uuid,uuid,text,uuid,uuid,text,text,uuid,uuid,text) TO service_role;


-- The local claim binds the archived incident to the isolated owner without
-- inventing a live incident row or copying its execution warrant. The existing
-- independent verifier reobserves the original Git object before this Ledger
-- accepts a receipt. Null observation is an independent receipt readback.
CREATE OR REPLACE FUNCTION public.reality_record_isolated_checkpoint_review_v1(
 p_claim_id uuid,p_worker_run_id uuid,p_event_id uuid,p_observation jsonb DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE a reality_internal.governed_worker_release_approvals_v1%ROWTYPE;
 s jsonb; assignment jsonb; archived text; h jsonb; result jsonb; expected text; now_at timestamptz:=pg_catalog.clock_timestamp();
BEGIN
 IF current_user<>'service_role' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'ISOLATED_REVIEW_SERVICE_SCOPE_REQUIRED';END IF;
 SELECT x.* INTO STRICT a FROM reality_internal.governed_worker_release_approvals_v1 x
 JOIN reality_internal.final_loop_resume_events_v1 e ON e.event_id=p_event_id
  AND e.owner_id=x.owner_id AND e.shift_id=x.shift_id AND e.release_continuation_claim_id=x.claim_id
  AND e.governed_wake_worker_run_id=p_worker_run_id
  AND e.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND e.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
  AND e.original_work_id=x.runtime_scope->>'original_work_id' AND e.source_ref=x.runtime_scope->>'source_ref'
  AND e.source_receipt_sha256=x.runtime_scope->>'investigation_receipt_sha256' AND e.previous_receipt_sha256=x.approval_receipt_sha256
  AND e.continuity_head_sha256=x.runtime_scope->>'continuity_head_sha256'
  AND e.continuity_revision::text=x.runtime_scope->>'continuity_revision'
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id::text=x.runtime_scope->>'lease_id'
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL AND l.lease_expires_at>now_at
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker_run_id AND r.status='STARTED'
  AND r.finished_at IS NULL AND r.started_at>=l.claimed_at
 WHERE x.claim_id=p_claim_id AND x.state='CLAIMED_ONCE' AND x.expires_at>now_at
  AND x.runtime_scope @> pg_catalog.jsonb_build_object('authority_lane','ISOLATED_HISTORICAL_CHECKPOINT',
   'execution_wake_claimed',true,'worker_run_id',p_worker_run_id,'event_id',p_event_id,'production_changed',false)
 FOR UPDATE OF x,e;
 s:=a.runtime_scope;assignment:=reality_internal.read_isolated_checkpoint_reviewer_assignment_v1(s);
 IF assignment IS NULL OR assignment IS DISTINCT FROM s->'reviewer_assignment'
  OR assignment->>'triage_worker_run_id'=p_worker_run_id::text
 THEN RETURN pg_catalog.jsonb_build_object('status','ISOLATED_REVIEW_SCOPE_UNVERIFIED','execution_authorized',false);END IF;
 SELECT u.payload->>'original_verified_export' INTO STRICT archived FROM public.universe_events u
 WHERE u.event_id::text=s->>'archived_evidence_event_id';
 IF 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(archived,'UTF8')),'hex')
  IS DISTINCT FROM s->>'verified_export_sha256' THEN RETURN pg_catalog.jsonb_build_object('status','ISOLATED_REVIEW_ARCHIVE_UNVERIFIED','execution_authorized',false);END IF;
 h:=archived::jsonb->'proof';
 IF coalesce(h->>'owner_id','') !~ '^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
  OR coalesce(h->>'pinned_release_sha','') !~ '^[a-f0-9]{40}$'
  OR coalesce(h->>'source_tree_sha','') !~ '^[a-f0-9]{40}$'
  OR coalesce(h->>'worker_source_blob_sha','') !~ '^[a-f0-9]{40}$'
  OR NOT coalesce((h->>'source_bytes')~'^[0-9]{4,6}$' AND (h->>'source_bytes')::integer BETWEEN 1000 AND 393216,false)
 THEN RETURN pg_catalog.jsonb_build_object('status','ISOLATED_REVIEW_ARCHIVE_UNVERIFIED','execution_authorized',false);END IF;
 result:=s->'independent_review_receipt';
 IF result IS NOT NULL THEN
  IF p_observation IS NOT NULL OR result->>'independent_review_receipt_sha256' IS DISTINCT FROM
   'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((result-'independent_review_receipt_sha256')::text,'UTF8')),'hex')
   OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.event_id=p_event_id
    AND e.state='SHADOW_OBSERVED' AND e.governed_wake_worker_run_id=p_worker_run_id)
  THEN RETURN pg_catalog.jsonb_build_object('status','ISOLATED_REVIEW_ALREADY_RECORDED_NO_REPLAY','execution_authorized',false);END IF;
  RETURN result||pg_catalog.jsonb_build_object('receipt_independently_reread',true);
 END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.event_id=p_event_id
  AND e.state='SHADOW_PENDING' AND e.governed_wake_worker_run_id=p_worker_run_id)
 THEN RETURN pg_catalog.jsonb_build_object('status','ISOLATED_REVIEW_EVENT_UNVERIFIED','execution_authorized',false);END IF;
 IF p_observation IS NULL THEN
  RETURN pg_catalog.jsonb_build_object('status','ISOLATED_INDEPENDENT_REVIEW_SCOPE_VERIFIED','claim_id',p_claim_id,
   'owner_id',a.owner_id,'shift_id',a.shift_id,'event_id',p_event_id,'worker_run_id',p_worker_run_id,
   'reviewer_assignment',assignment,'historical_proof',h,'execution_authorized',false);
 END IF;
 expected:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.concat_ws('|','PINNED_BUILDER_TRIAGE_SOURCE_V1',p_event_id::text,p_worker_run_id::text,
   h->>'investigation_receipt_sha256',h->>'pinned_release_sha',h->>'source_tree_sha',h->>'worker_source_blob_sha',h->>'source_bytes'),'UTF8')),'hex');
 IF NOT coalesce(p_observation @> pg_catalog.jsonb_build_object(
  'status','PINNED_BUILDER_TRIAGE_SOURCE_INDEPENDENTLY_REOBSERVED','owner_id',h->>'owner_id','shift_id',a.shift_id,
  'incident_id',h->>'incident_id','original_work_id',h->>'original_work_id','review_event_id',p_event_id,
  'review_worker_run_id',p_worker_run_id,'investigation_receipt_sha256',h->>'investigation_receipt_sha256',
  'pinned_release_sha',h->>'pinned_release_sha','source_tree_sha',h->>'source_tree_sha','worker_source_blob_sha',h->>'worker_source_blob_sha',
  'provider_proof_sha256',expected,'historical_source_verified',true,'current_execution_target_qualified',false,
  'independent_review_receipt_recorded',false,'execution_authorized',false,'replay_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false),false)
 THEN RETURN pg_catalog.jsonb_build_object('status','ISOLATED_REVIEW_OBSERVATION_UNVERIFIED','execution_authorized',false);END IF;
 result:=pg_catalog.jsonb_build_object('schema','reality-isolated-pinned-builder-review-receipt-v1',
  'status','PINNED_HISTORICAL_SOURCE_REOBSERVED','owner_id',a.owner_id,'historical_owner_id',h->>'owner_id',
  'shift_id',a.shift_id,'original_work_id',h->>'original_work_id','source_ref',h->>'source_ref','incident_id',h->>'incident_id',
  'claim_id',p_claim_id,'review_event_id',p_event_id,'review_worker_run_id',p_worker_run_id,'triage_event_id',h->>'triage_event_id',
  'investigation_receipt_sha256',h->>'investigation_receipt_sha256','reviewer_assignment_receipt_sha256',assignment->>'assignment_receipt_sha256',
  'verified_export_sha256',s->>'verified_export_sha256','continuity_root_id',h->>'continuity_root_id',
  'continuity_head_sha256',h->>'continuity_head_sha256','continuity_revision',h->'continuity_revision',
  'pinned_release_sha',h->>'pinned_release_sha','provider_proof_sha256',expected,'completed_at',now_at,
  'historical_source_verified',true,'independent_review_receipt_recorded',true,'current_execution_target_qualified',false,
  'read_only',true,'execution_authorized',false,'replay_authorized',false,'installation_authorized',false,
  'original_job_completed',false,'production_changed',false);
 result:=result||pg_catalog.jsonb_build_object('independent_review_receipt_sha256',
  'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(result::text,'UTF8')),'hex'));
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=s||pg_catalog.jsonb_build_object('independent_review_receipt',result)
 WHERE request_id=a.request_id AND runtime_scope=s AND state='CLAIMED_ONCE';
 IF NOT FOUND THEN RAISE EXCEPTION 'ISOLATED_REVIEW_RECEIPT_CAS_FAILED';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=now_at
 WHERE event_id=p_event_id AND state='SHADOW_PENDING' AND governed_wake_worker_run_id=p_worker_run_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'ISOLATED_REVIEW_EVENT_CAS_FAILED';END IF;
 RETURN result||pg_catalog.jsonb_build_object('receipt_independently_reread',false);
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_text_representation THEN
 RETURN pg_catalog.jsonb_build_object('status','ISOLATED_REVIEW_SCOPE_UNVERIFIED','execution_authorized',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_record_isolated_checkpoint_review_v1(uuid,uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_isolated_checkpoint_review_v1(uuid,uuid,uuid,jsonb) TO service_role;

-- The existing completion boundary records the next obligation only after
-- canonical review closeout. A historical worker pin is not a qualified PR
-- head; keep the original open until a fresh independent qualifier proves it.
ALTER TABLE reality_internal.final_loop_resume_events_v1
 ADD COLUMN IF NOT EXISTS current_source_verification_receipt jsonb;

CREATE OR REPLACE FUNCTION reality_internal.on_final_loop_isolated_review_completion_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fn$
DECLARE a record; v jsonb; digest text; qualifier text; qualified_scope jsonb; qualification_input jsonb; qualification_status text;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RETURN NEW;END IF;
 -- A verified current-source result is an input to qualification only.
 -- Keep the original review and source evidence immutable and require the
 -- signed verifier's actual completion before exposing the next obligation.
 IF NEW.worker_stage='CURRENT_SOURCE_VERIFICATION_RESPONSE_PUBLICATION' THEN
  SELECT e.*,x.runtime_scope->'source_check_scope' AS bound_scope INTO STRICT a
  FROM reality_internal.final_loop_resume_events_v1 e
  JOIN reality_internal.governed_worker_release_approvals_v1 x
   ON x.claim_id=e.release_continuation_claim_id AND x.owner_id=e.owner_id AND x.shift_id=e.shift_id
   AND x.state='CLAIMED_ONCE' AND x.expires_at>NEW.finished_at
   AND x.runtime_scope->>'authority_lane'='ISOLATED_HISTORICAL_CHECKPOINT'
   AND x.runtime_scope->'source_check_scope'->>'worker_run_id'=NEW.run_id::text
   AND x.runtime_scope->'source_check_scope'->>'event_id'=e.event_id::text
   AND x.runtime_scope->'independent_review_receipt'->>'independent_review_receipt_sha256'=e.previous_receipt_sha256
   AND x.release_sha=e.current_source_verification_receipt->>'release_sha'
  JOIN reality_internal.governed_preview_shift_worker_leases_v1 l
   ON l.claim_id::text=x.runtime_scope->'source_check_scope'->>'worker_lease_id'
   AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
   AND NEW.started_at>=l.claimed_at AND NEW.finished_at<=l.lease_expires_at
  WHERE e.governed_wake_worker_run_id=NEW.run_id AND e.state='SHADOW_OBSERVED'
   AND e.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
   AND e.signal_next_action='VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW'
   AND e.observed_at BETWEEN NEW.started_at AND NEW.finished_at
  FOR UPDATE OF e,x;
  v:=a.current_source_verification_receipt;
  digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((v-'receipt_sha256')::text,'UTF8')),'hex');
  IF NOT coalesce(v @> ((a.bound_scope-ARRAY['lease_expires_at','worker_started_at'])||
    pg_catalog.jsonb_build_object('receipt_sha256',digest,'owner_id',a.owner_id,'shift_id',a.shift_id,
     'status','EXACT_CURRENT_SOURCE_EVIDENCE_RECORDED_ORIGINAL_OPEN','original_work_id',a.original_work_id,
     'source_ref',a.source_ref,'historical_review_receipt_sha256',a.previous_receipt_sha256,
     'qualifier_receipt_sha256',a.source_receipt_sha256,'continuity_head_sha256',a.continuity_head_sha256,
     'continuity_revision',a.continuity_revision,'worker_run_id',NEW.run_id,'current_execution_target_qualified',false,
     'execution_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false)),false)
   OR v->>'next_qualified_action' IS DISTINCT FROM (CASE WHEN v->>'observed_source_head_sha'=v->>'target_current_source_head_sha'
    THEN 'QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC'
    ELSE 'REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY' END)
  THEN RETURN NEW;END IF;
  INSERT INTO reality_internal.final_loop_resume_conditions_v1(
   shift_id,owner_id,original_work_id,source_ref,condition_kind,subscribed_receipt_sha256,
   continuity_head_sha256,continuity_revision,next_qualified_action,unresolved_proof_gates,proposed_transition)
  VALUES(a.shift_id,a.owner_id,a.original_work_id,a.source_ref,'QUALIFIER_PROOF_CHANGED',digest,
   a.continuity_head_sha256,a.continuity_revision,v->>'next_qualified_action',
   CASE WHEN v->'source_head_matches_qualified_target'='true'::jsonb THEN '["DISTINCT_FROZEN_TEST_QUALIFICATION_REQUIRED"]'::jsonb
    ELSE '["CURRENT_SOURCE_REQUALIFICATION_REQUIRED"]'::jsonb END,'RECOVER')
  ON CONFLICT DO NOTHING;
  IF NOT FOUND OR v->'source_head_matches_qualified_target' IS DISTINCT FROM 'true'::jsonb THEN RETURN NEW;END IF;
  -- The receipt supplies evidence only. The existing qualifier independently
  -- owns proof and standing maintenance scope; this path cannot create either.
  qualification_status:='EXISTING_FROZEN_PREPARATION_SCOPE_UNAVAILABLE';
  BEGIN
   IF pg_catalog.to_regprocedure('reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text)') IS NOT NULL THEN
    EXECUTE 'SELECT reality_internal.read_qualified_diagnostic_test_scope_v1($1,$2,$3)'
     INTO qualified_scope USING a.shift_id,a.original_work_id,a.previous_receipt_sha256;
   END IF;
  EXCEPTION WHEN OTHERS THEN qualified_scope:=NULL;
  END;
  IF coalesce(qualified_scope @> pg_catalog.jsonb_build_object(
   'schema','reality-qualified-diagnostic-test-scope-v1','status','EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED',
   'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.original_work_id,'source_ref',a.source_ref,
   'source_head_sha',v->>'observed_source_head_sha',
   'review_receipt_sha256',a.previous_receipt_sha256,
   'continuity_head_sha256',a.continuity_head_sha256,'continuity_revision',a.continuity_revision,
   'read_only',true,'test_preparation_authorized',true,'ci_provider_dispatch_authorized',false,
   'external_publication_authorized',false,'execution_authorized',false,'installation_authorized',false,
   'business_execution_authorized',false,'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
   AND coalesce(qualified_scope->>'grant_receipt_sha256','')~'^sha256:[a-f0-9]{64}$'
  THEN qualification_status:='EXISTING_FROZEN_PREPARATION_SCOPE_MATCHED_READ_ONLY';
  ELSIF qualified_scope IS NOT NULL THEN qualification_status:='EXISTING_FROZEN_PREPARATION_SCOPE_MISMATCH';END IF;
  qualification_input:=pg_catalog.jsonb_build_object('status',qualification_status,
   'source_event_id',a.event_id,'source_worker_run_id',NEW.run_id,'source_receipt_sha256',digest,
   'original_work_id',a.original_work_id,'review_receipt_sha256',a.previous_receipt_sha256,
   'qualified_scope_sha256',CASE WHEN qualification_status='EXISTING_FROZEN_PREPARATION_SCOPE_MATCHED_READ_ONLY'
    THEN 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(qualified_scope::text,'UTF8')),'hex') END,
   'frozen_test_claim_created',false,'execution_authorized',false,'installation_authorized',false);
  UPDATE reality_internal.governed_worker_release_approvals_v1
   SET runtime_scope=runtime_scope||pg_catalog.jsonb_build_object('source_frozen_qualification_readback',qualification_input)
  WHERE claim_id=a.release_continuation_claim_id AND NOT (runtime_scope ? 'source_frozen_qualification_readback');
  RETURN NEW;
 END IF;
 SELECT x.* INTO STRICT a FROM reality_internal.governed_worker_release_approvals_v1 x
 JOIN reality_internal.final_loop_resume_events_v1 e ON e.release_continuation_claim_id=x.claim_id
  AND e.event_id::text=x.runtime_scope->>'event_id' AND e.governed_wake_worker_run_id=NEW.run_id
  AND e.state='SHADOW_OBSERVED' AND e.owner_id=x.owner_id AND e.shift_id=x.shift_id
  AND e.source_receipt_sha256=x.runtime_scope->>'investigation_receipt_sha256'
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id::text=x.runtime_scope->>'lease_id'
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
  AND NEW.started_at>=l.claimed_at AND NEW.finished_at<=l.lease_expires_at
 WHERE x.state='CLAIMED_ONCE' AND x.runtime_scope @> pg_catalog.jsonb_build_object(
  'authority_lane','ISOLATED_HISTORICAL_CHECKPOINT','worker_run_id',NEW.run_id,'execution_wake_claimed',true,'production_changed',false)
 FOR UPDATE OF x;
 v:=a.runtime_scope->'independent_review_receipt';
 digest:=v->>'independent_review_receipt_sha256';
 IF v IS NULL OR digest IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to((v-'independent_review_receipt_sha256')::text,'UTF8')),'hex')
  OR NOT coalesce(v @> pg_catalog.jsonb_build_object('status','PINNED_HISTORICAL_SOURCE_REOBSERVED',
   'owner_id',a.owner_id,'shift_id',a.shift_id,'claim_id',a.claim_id,'review_worker_run_id',NEW.run_id,
   'review_event_id',a.runtime_scope->>'event_id','investigation_receipt_sha256',a.runtime_scope->>'investigation_receipt_sha256',
   'reviewer_assignment_receipt_sha256',a.runtime_scope->'reviewer_assignment'->>'assignment_receipt_sha256',
   'independent_review_receipt_recorded',true,'historical_source_verified',true,'current_execution_target_qualified',false,
   'execution_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false),false)
  OR (v->>'completed_at')::timestamptz NOT BETWEEN NEW.started_at AND NEW.finished_at
 THEN RETURN NEW;END IF;
 INSERT INTO reality_internal.final_loop_resume_conditions_v1(
  shift_id,owner_id,original_work_id,source_ref,condition_kind,subscribed_receipt_sha256,
  continuity_head_sha256,continuity_revision,next_qualified_action,unresolved_proof_gates,proposed_transition)
 VALUES(a.shift_id,a.owner_id,v->>'original_work_id',v->>'source_ref','QUALIFIER_DIAGNOSTIC_DEMAND',digest,
  v->>'continuity_head_sha256',(v->>'continuity_revision')::bigint,
  'VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW','["INDEPENDENT_CURRENT_SOURCE_READ_REQUIRED"]'::jsonb,'RECOVER')
 ON CONFLICT DO NOTHING;
 IF NOT FOUND THEN RETURN NEW;END IF;
 qualifier:=a.runtime_scope->>'qualifier_receipt_sha256';
 IF a.runtime_scope->'source_check_only' IS DISTINCT FROM 'true'::jsonb
  OR coalesce(qualifier,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(a.runtime_scope->>'target_current_source_head_sha','') !~ '^[a-f0-9]{40}$'
  OR a.expires_at<=pg_catalog.clock_timestamp() THEN RETURN NEW;END IF;
 -- Insert on the existing resume bus. The active review lease defers
 -- transport until its release callback, and the approval remains consumed.
 INSERT INTO reality_internal.final_loop_resume_events_v1(event_id,owner_id,shift_id,original_work_id,source_ref,
  signal_kind,signal_next_action,source_receipt_sha256,previous_receipt_sha256,event_causality_sha256,
  continuity_head_sha256,continuity_revision,release_continuation_claim_id)
 VALUES(pg_catalog.gen_random_uuid(),a.owner_id,a.shift_id,v->>'original_work_id',v->>'source_ref',
  'QUALIFIER_DIAGNOSTIC_DEMAND','VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW',qualifier,digest,
  'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.concat_ws('|',a.shift_id,
   v->>'original_work_id',v->>'continuity_head_sha256',v->>'continuity_revision',digest,qualifier),'UTF8')),'hex'),
  v->>'continuity_head_sha256',(v->>'continuity_revision')::bigint,a.claim_id);
 RETURN NEW;
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_text_representation THEN RETURN NEW;
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.on_final_loop_isolated_review_completion_v1() FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS final_loop_completed_investigation_wake_v1 ON reality_internal.signed_worker_actual_runs_v1;
CREATE TRIGGER final_loop_completed_investigation_wake_v1 AFTER UPDATE OF status ON reality_internal.signed_worker_actual_runs_v1
 FOR EACH ROW WHEN (OLD.status='STARTED' AND NEW.status='COMPLETED' AND
  (NEW.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION' OR
   (OLD.worker_stage='EXACT_SIGNED_CURRENT_SOURCE_VERIFICATION' AND NEW.worker_stage='CURRENT_SOURCE_VERIFICATION_RESPONSE_PUBLICATION')))
 EXECUTE FUNCTION reality_internal.on_final_loop_isolated_review_completion_v1();

-- Do not accept a successful worker reply in lieu of the completion trigger's
-- durable, independently read next-action obligation.
CREATE OR REPLACE FUNCTION public.reality_read_isolated_checkpoint_review_continuation_v1(
 p_claim_id uuid,p_worker_run_id uuid,p_event_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $fn$
 SELECT pg_catalog.jsonb_build_object('status','ISOLATED_REVIEW_CURRENT_SOURCE_OBLIGATION_RECORDED',
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',c.original_work_id,'review_event_id',p_event_id,
  'review_worker_run_id',p_worker_run_id,'independent_review_receipt_sha256',c.subscribed_receipt_sha256,
  'next_qualified_action',c.next_qualified_action,'current_execution_target_qualified',false,
  'execution_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false)
 FROM reality_internal.governed_worker_release_approvals_v1 a
 JOIN reality_internal.final_loop_resume_events_v1 e ON e.event_id=p_event_id AND e.release_continuation_claim_id=a.claim_id
  AND e.governed_wake_worker_run_id=p_worker_run_id AND e.state='SHADOW_OBSERVED' AND e.owner_id=a.owner_id AND e.shift_id=a.shift_id
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker_run_id AND r.status='COMPLETED'
  AND r.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION'
 JOIN reality_internal.final_loop_resume_conditions_v1 c ON c.shift_id=a.shift_id AND c.owner_id=a.owner_id
  AND c.original_work_id=e.original_work_id AND c.source_ref=e.source_ref AND c.condition_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
  AND c.continuity_head_sha256=e.continuity_head_sha256 AND c.continuity_revision=e.continuity_revision
  AND c.subscribed_receipt_sha256=a.runtime_scope->'independent_review_receipt'->>'independent_review_receipt_sha256'
  AND c.next_qualified_action='VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW'
 JOIN reality_internal.final_loop_resume_events_v1 next ON next.release_continuation_claim_id=a.claim_id
  AND next.owner_id=c.owner_id AND next.shift_id=c.shift_id AND next.original_work_id=c.original_work_id
  AND next.source_ref=c.source_ref AND next.previous_receipt_sha256=c.subscribed_receipt_sha256
  AND next.signal_kind=c.condition_kind AND next.signal_next_action=c.next_qualified_action
  AND next.source_receipt_sha256=a.runtime_scope->>'qualifier_receipt_sha256'
 WHERE current_user='service_role' AND reality_internal.isolated_checkpoint_database_identity_v1() IS TRUE
  AND a.claim_id=p_claim_id AND a.state='CLAIMED_ONCE'
  AND a.runtime_scope @> pg_catalog.jsonb_build_object('authority_lane','ISOLATED_HISTORICAL_CHECKPOINT','worker_run_id',p_worker_run_id,
   'event_id',p_event_id,'execution_wake_claimed',true,'production_changed',false)
  AND c.subscribed_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   ((a.runtime_scope->'independent_review_receipt')-'independent_review_receipt_sha256')::text,'UTF8')),'hex')
$fn$;
REVOKE ALL ON FUNCTION public.reality_read_isolated_checkpoint_review_continuation_v1(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_isolated_checkpoint_review_continuation_v1(uuid,uuid,uuid) TO service_role;

-- Isolated implementation of the existing notifier, invoked by the existing
-- final_loop_governed_resume_v1 trigger. No separate queue or trigger.
-- The lease table keeps only the current worker lease. Persist the exact
-- closure on the existing release Ledger before the next claim replaces it.
CREATE OR REPLACE FUNCTION reality_internal.record_isolated_checkpoint_review_lease_release_v1()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fn$
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR OLD.worker_key<>'preview-governed-employee-shift-worker'
  OR OLD.claim_id IS DISTINCT FROM NEW.claim_id OR OLD.claimed_at IS DISTINCT FROM NEW.claimed_at
  OR OLD.released_at IS NOT NULL OR NEW.released_at IS NULL OR NEW.released_at<OLD.claimed_at
 THEN RETURN NEW;END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 x
 SET runtime_scope=x.runtime_scope||pg_catalog.jsonb_build_object(
  'isolated_review_lease_closure',pg_catalog.jsonb_build_object(
   'lease_id',OLD.claim_id,'review_worker_run_id',r.run_id,'review_receipt_sha256',e.previous_receipt_sha256,
   'claimed_at',OLD.claimed_at,'lease_deadline',OLD.lease_expires_at,'released_at',NEW.released_at))
 FROM reality_internal.final_loop_resume_events_v1 e,reality_internal.signed_worker_actual_runs_v1 r
 WHERE x.state='CLAIMED_ONCE' AND x.approved_at IS NOT NULL AND x.expires_at>NEW.released_at
  AND x.runtime_scope @> pg_catalog.jsonb_build_object('authority_lane','ISOLATED_HISTORICAL_CHECKPOINT',
   'runtime_database_project_ref','txqgqqievsttobujcsli','execution_wake_claimed',true,
   'source_check_only',true,'lease_id',OLD.claim_id,'worker_run_id',r.run_id)
  AND NOT (x.runtime_scope ? 'isolated_review_lease_closure')
  AND r.status='COMPLETED' AND r.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION'
  AND r.started_at>=OLD.claimed_at AND r.finished_at BETWEEN r.started_at AND OLD.lease_expires_at
  AND r.finished_at<=NEW.released_at
  AND e.release_continuation_claim_id=x.claim_id AND e.owner_id=x.owner_id AND e.shift_id=x.shift_id
  AND e.state='SHADOW_PENDING' AND e.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
  AND e.signal_next_action='VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW'
  AND e.previous_receipt_sha256=x.runtime_scope->'independent_review_receipt'->>'independent_review_receipt_sha256'
  AND e.source_receipt_sha256=x.runtime_scope->>'qualifier_receipt_sha256';
 RETURN NEW;
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.record_isolated_checkpoint_review_lease_release_v1()
 FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS isolated_checkpoint_review_lease_closure_v1 ON reality_internal.governed_preview_shift_worker_leases_v1;
CREATE TRIGGER isolated_checkpoint_review_lease_closure_v1 BEFORE UPDATE OF released_at
 ON reality_internal.governed_preview_shift_worker_leases_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.record_isolated_checkpoint_review_lease_release_v1();

CREATE OR REPLACE FUNCTION reality_internal.notify_final_loop_governed_trigger_v1(p_shift_id uuid DEFAULT NULL)
RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fn$
DECLARE a record; target text; pinned_sha text; token text; bypass text;
 req bigint; now_at timestamptz:=pg_catalog.clock_timestamp();
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR pg_catalog.current_setting('reality.runtime.isolated_checkpoint_wake_enabled',true) IS DISTINCT FROM 'true'
 THEN RETURN NULL;END IF;
 -- An isolated branch must have its own Vault values. Never fall back to a
 -- shared benchmark host or infer a host from caller-supplied headers.
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_isolated_worker_url_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_final_loop_isolated_worker_token_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_final_loop_isolated_worker_bypass_v1')
 INTO target,token,bypass FROM vault.decrypted_secrets
 WHERE name IN ('reality_final_loop_isolated_worker_url_v1','reality_final_loop_isolated_worker_token_v1',
  'reality_final_loop_isolated_worker_bypass_v1');
 pinned_sha:=pg_catalog.current_setting('reality.runtime.isolated_checkpoint_release_sha',true);
 IF coalesce(token,'') !~ '^[a-f0-9]{64}$' OR pg_catalog.length(coalesce(bypass,''))<10
  OR coalesce(pinned_sha,'') !~ '^[a-f0-9]{40}$'
  OR target IS NULL OR target LIKE 'https://reality-signed-worker-maloney2323-5310s-projects.vercel.app/%'
 THEN RETURN NULL;END IF;
 SELECT x.owner_id,x.shift_id,x.release_sha,x.runtime_scope,e.event_id,
  e.signal_kind,CASE WHEN e.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' THEN pg_catalog.gen_random_uuid() ELSE (x.runtime_scope->>'nonce')::uuid END AS wake_nonce
 INTO a FROM reality_internal.governed_worker_release_approvals_v1 x
 JOIN reality_internal.final_loop_resume_events_v1 e
  ON e.shift_id=x.shift_id AND e.owner_id=x.owner_id AND
  (e.event_id::text=x.runtime_scope->>'event_id' OR e.release_continuation_claim_id=x.claim_id)
 JOIN reality_internal.final_loop_resume_conditions_v1 c
  ON c.shift_id=e.shift_id AND c.owner_id=e.owner_id AND c.original_work_id=e.original_work_id
  AND c.source_ref=e.source_ref AND c.condition_kind=e.signal_kind
  AND c.subscribed_receipt_sha256=e.previous_receipt_sha256
  AND c.continuity_head_sha256=e.continuity_head_sha256 AND c.continuity_revision=e.continuity_revision
 WHERE (p_shift_id IS NULL OR e.shift_id=p_shift_id)
  AND x.approved_at IS NOT NULL AND x.expires_at>now_at
  AND ((x.state='APPROVED_ONCE' AND e.event_id::text=x.runtime_scope->>'event_id'
  AND x.runtime_scope @> '{"authority_lane":"ISOLATED_HISTORICAL_CHECKPOINT","runtime_database_project_ref":"txqgqqievsttobujcsli","execution_wake_claimed":false}'::jsonb

  AND e.previous_receipt_sha256=x.approval_receipt_sha256
  AND e.source_receipt_sha256=x.runtime_scope->>'investigation_receipt_sha256'
  AND e.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND e.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY')
  OR (x.state='CLAIMED_ONCE' AND e.release_continuation_claim_id=x.claim_id
   AND x.runtime_scope @> '{"authority_lane":"ISOLATED_HISTORICAL_CHECKPOINT","runtime_database_project_ref":"txqgqqievsttobujcsli","execution_wake_claimed":true,"source_check_only":true}'::jsonb
   AND NOT (x.runtime_scope ? 'source_check_scope')
   AND e.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND e.signal_next_action='VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW'
   AND c.next_qualified_action=e.signal_next_action
   AND e.previous_receipt_sha256=x.runtime_scope->'independent_review_receipt'->>'independent_review_receipt_sha256'
   AND e.source_receipt_sha256=x.runtime_scope->>'qualifier_receipt_sha256'
   AND x.runtime_scope->'isolated_review_lease_closure' @> pg_catalog.jsonb_build_object(
    'lease_id',x.runtime_scope->>'lease_id','review_worker_run_id',x.runtime_scope->>'worker_run_id',
    'review_receipt_sha256',e.previous_receipt_sha256)
   AND EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 prior
    WHERE prior.claim_id::text=x.runtime_scope->>'lease_id' AND prior.released_at IS NOT NULL)))
  AND x.release_sha=pinned_sha AND target='https://'||x.scheduled_alias||'/api/reality/governed-employee-shift-worker'
  AND e.original_work_id=x.runtime_scope->>'original_work_id'
  AND e.source_ref=x.runtime_scope->>'source_ref'
  AND e.continuity_head_sha256=x.runtime_scope->>'continuity_head_sha256'
  AND e.continuity_revision::text=x.runtime_scope->>'continuity_revision'

  AND e.state='SHADOW_PENDING' AND e.governed_wake_requested_at IS NOT NULL
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
   WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL AND l.lease_expires_at>now_at)
  AND e.governed_wake_request_id IS NULL AND e.governed_wake_worker_run_id IS NULL
 ORDER BY e.created_at LIMIT 1 FOR UPDATE OF e,x SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL;END IF;
 req:=net.http_post(url:=target,body:='{}'::jsonb,headers:=pg_catalog.jsonb_build_object(
  'Authorization','Bearer '||token,'x-vercel-protection-bypass',bypass,'Content-Type','application/json',
  'x-reality-governed-owner-id',a.owner_id,'x-reality-governed-shift-id',a.shift_id,
  'x-reality-governed-plan-fingerprint',a.runtime_scope->>'plan_fingerprint',
  'x-reality-governed-event-id',a.event_id,'x-reality-governed-wake-nonce',a.wake_nonce,
  'x-reality-governed-source-check',CASE WHEN a.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' THEN '1' ELSE '0' END,
  'x-reality-governed-wake-kind','DIAGNOSTIC','x-reality-governed-release-sha',a.release_sha),
  timeout_milliseconds:=45000);
 IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'ISOLATED_CHECKPOINT_WAKE_TRANSPORT_NOT_QUEUED';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1
 SET governed_wake_request_id=req,governed_wake_queued_at=now_at,
  governed_wake_nonce=a.wake_nonce WHERE event_id=a.event_id;
 RETURN req;
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.notify_final_loop_governed_trigger_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Preserve the isolated branch's existing incident check; add this already
-- registered Final Loop kind only for a diagnostics-only verifier receipt.
DO $readback_kind$
DECLARE existing_check text;
BEGIN
 IF pg_catalog.to_regclass('reality_internal.owner_shift_continuity_incidents_v1') IS NULL THEN RETURN;END IF;
 SELECT pg_catalog.pg_get_expr(conbin,conrelid) INTO existing_check FROM pg_catalog.pg_constraint
 WHERE conrelid='reality_internal.owner_shift_continuity_incidents_v1'::regclass
  AND conname='owner_shift_continuity_incidents_v1_kind_check' AND contype='c';
 IF existing_check IS NULL OR pg_catalog.strpos(existing_check,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED')>0 THEN RETURN;END IF;
 ALTER TABLE reality_internal.owner_shift_continuity_incidents_v1 DROP CONSTRAINT owner_shift_continuity_incidents_v1_kind_check;
 EXECUTE pg_catalog.format(
  $ddl$ALTER TABLE reality_internal.owner_shift_continuity_incidents_v1 ADD CONSTRAINT
   owner_shift_continuity_incidents_v1_kind_check CHECK ((%s) OR
    (kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED' AND
     coalesce(source_evidence->>'event_type','')='INDEPENDENT_OPERATIONAL_READBACK_FAILURE_CONFIRMED' AND
     coalesce(source_evidence->>'diagnostic_only','')='true'))$ddl$,existing_check);
END $readback_kind$;

-- Existing blocker observer, extended for authenticated signed-worker
-- evidence-readback verification. This does not create another worker, grant
-- a retry/repair, or take the separate settlement authority of the owner.
CREATE OR REPLACE FUNCTION public.reality_observe_signed_shift_no_progress_v1(
 p_shift_id uuid,p_worker_run_id uuid,p_worker_lease_id uuid,p_verified_readback jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE a record; v record; row_i record; item jsonb; key text; digest text; x jsonb:=p_verified_readback;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SIGNED_NO_PROGRESS_SERVICE_SCOPE_REQUIRED';END IF;
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR coalesce(x->>'source_id','') !~ '^[a-z][a-z0-9_]{2,48}$'
  OR coalesce(x->>'classification','') NOT IN ('READ_TIMEOUT','READ_UNAVAILABLE','READ_CONTRACT_UNVERIFIED')
  OR coalesce(x->>'idempotency_key','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(x->>'observation_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(x->>'verifier_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR x->>'verifier_receipt_sha256'=x->>'observation_receipt_sha256'
  OR coalesce(x->>'verifier_event_id','') !~ '^[a-f0-9-]{36}$'
  OR x->>'execution_authorized' IS DISTINCT FROM 'false'
 THEN RETURN pg_catalog.jsonb_build_object('status','OPERATIONAL_READBACK_INCIDENT_SCOPE_UNVERIFIED','execution_authorized',false);
 END IF;
 SELECT q.owner_id,q.shift_id,q.runtime_scope,q.approval_receipt_sha256 INTO STRICT a
 FROM reality_internal.governed_worker_release_approvals_v1 q
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker_run_id
  AND r.status='STARTED' AND r.finished_at IS NULL
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_worker_lease_id
  AND l.worker_key='preview-governed-employee-shift-worker'
  AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp() AND r.started_at>=l.claimed_at
 WHERE q.shift_id=p_shift_id AND q.state='CLAIMED_ONCE' AND q.expires_at>pg_catalog.clock_timestamp()
  AND q.runtime_scope @> pg_catalog.jsonb_build_object('authority_lane','ISOLATED_HISTORICAL_CHECKPOINT',
   'runtime_database_project_ref','txqgqqievsttobujcsli','worker_run_id',p_worker_run_id,'lease_id',p_worker_lease_id,
   'execution_wake_claimed',true,'replay_authorized',false,'production_changed',false);
 SELECT u.event_id,u.payload,u.provenance INTO STRICT v FROM public.universe_events u
 WHERE u.event_id::text=x->>'verifier_event_id'
 AND u.provenance->>'source'='reality_existing_signed_independent_readback_verifier'
 AND u.payload @> pg_catalog.jsonb_build_object(
  'event_type','INDEPENDENT_OPERATIONAL_READBACK_FAILURE_CONFIRMED','owner_id',a.owner_id,'shift_id',p_shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'runtime_database_project_ref','txqgqqievsttobujcsli',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'worker_run_id',p_worker_run_id,'lease_id',p_worker_lease_id,'approval_receipt_sha256',a.approval_receipt_sha256,
  'source_id',x->>'source_id','classification',x->>'classification','independent_readback_verified',true,
  'observation_receipt_sha256',x->>'observation_receipt_sha256','execution_authorized',false,'production_changed',false);
 IF 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(v.payload::text,'UTF8')),'hex')
  IS DISTINCT FROM x->>'verifier_receipt_sha256'
 THEN RETURN pg_catalog.jsonb_build_object('status','OPERATIONAL_READBACK_VERIFIER_RECEIPT_UNVERIFIED','execution_authorized',false);
 END IF;
 -- Recompute the semantic deduplication key in the durable boundary, not
 -- from the submitted idempotency key or a hash of each transient attempt.
 key:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.concat_ws('|','verified-operational-readback-failure-v1',a.owner_id,a.shift_id,
    a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref','txqgqqievsttobujcsli',
    a.runtime_scope->>'continuity_head_sha256',a.runtime_scope->>'continuity_revision',x->>'source_id'),
  'UTF8')),'hex');
 IF key IS DISTINCT FROM x->>'idempotency_key' THEN
  RETURN pg_catalog.jsonb_build_object('status','READBACK_FAILURE_DUPLICATE_KEY_UNVERIFIED','execution_authorized',false);
 END IF;
 item:=v.payload||pg_catalog.jsonb_build_object('idempotency_key',key,
  'verifier_event_id',v.event_id,'verifier_receipt_sha256',x->>'verifier_receipt_sha256',
  'root_cause_verified',false,'diagnostic_only',true,'replay_authorized',false,'installation_authorized',false);
 digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(item::text,'UTF8')),'hex');
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(
  owner_id,shift_id,kind,evidence_key,error_summary,evidence_sha256,source_evidence)
 VALUES(a.owner_id,a.shift_id,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED',pg_catalog.substring(key,8),
  'The existing verifier confirmed that a scoped evidence read is unavailable. Investigate the failed read without replay or repair authority.',digest,item)
 ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING;
 SELECT i.incident_id,i.phase,i.evidence_sha256,i.source_evidence INTO STRICT row_i
 FROM reality_internal.owner_shift_continuity_incidents_v1 i WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id
  AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED' AND i.evidence_key=pg_catalog.substring(key,8)
  AND i.source_evidence->>'idempotency_key'=key;
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_OPERATIONAL_READBACK_INCIDENT_RECORDED',
  'event_id',row_i.incident_id,'phase',row_i.phase,'source_evidence_sha256',row_i.evidence_sha256,
  'idempotency_key',key,'execution_authorized',false,'production_changed',false);
EXCEPTION WHEN no_data_found OR too_many_rows THEN
 RETURN pg_catalog.jsonb_build_object('status','OPERATIONAL_READBACK_INCIDENT_SCOPE_UNVERIFIED','execution_authorized',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_observe_signed_shift_no_progress_v1(uuid,uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_observe_signed_shift_no_progress_v1(uuid,uuid,uuid,jsonb) TO service_role;

-- Read the exact typed observation independently before qualifying a wake.
CREATE OR REPLACE FUNCTION public.reality_read_signed_infrastructure_blocker_v1(
 p_owner_id uuid,p_shift_id uuid,p_incident_id uuid,p_exact_readback_key text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE i record;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SIGNED_INFRASTRUCTURE_SERVICE_ONLY';END IF;
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR coalesce(p_exact_readback_key,'') !~ '^sha256:[a-f0-9]{64}$'
 THEN RETURN pg_catalog.jsonb_build_object('status','OPERATIONAL_READBACK_INCIDENT_SCOPE_UNVERIFIED','execution_authorized',false);END IF;
 SELECT phase,source_evidence,evidence_sha256 INTO STRICT i
 FROM reality_internal.owner_shift_continuity_incidents_v1 WHERE incident_id=p_incident_id
  AND owner_id=p_owner_id AND shift_id=p_shift_id AND kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
  AND evidence_key=pg_catalog.substring(p_exact_readback_key,8)
  AND source_evidence @> pg_catalog.jsonb_build_object(
   'event_type','INDEPENDENT_OPERATIONAL_READBACK_FAILURE_CONFIRMED','idempotency_key',p_exact_readback_key,
   'diagnostic_only',true,'execution_authorized',false,'production_changed',false)
  AND evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(source_evidence::text,'UTF8')),'hex');
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_OPERATIONAL_READBACK_INCIDENT_READBACK',
  'event_id',p_incident_id,'phase',i.phase,'source_evidence_sha256',i.evidence_sha256,
  'idempotency_key',p_exact_readback_key,'independent_verified',true,
  'source_id',i.source_evidence->>'source_id','classification',i.source_evidence->>'classification',
  'owner_id',p_owner_id,'shift_id',p_shift_id,'original_work_id',i.source_evidence->>'original_work_id',
  'source_ref',i.source_evidence->>'source_ref','project_ref',i.source_evidence->>'runtime_database_project_ref',
  'continuity_head_sha256',i.source_evidence->>'continuity_head_sha256',
  'continuity_revision',i.source_evidence->'continuity_revision',
  'execution_authorized',false,'production_changed',false);
EXCEPTION WHEN no_data_found OR too_many_rows THEN
 RETURN pg_catalog.jsonb_build_object('status','OPERATIONAL_READBACK_INCIDENT_SCOPE_UNVERIFIED','execution_authorized',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_read_signed_infrastructure_blocker_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_signed_infrastructure_blocker_v1(uuid,uuid,uuid,text) TO service_role;

-- Only a completed review may open a read-only check of the approved
-- baseline. Lock the event, release and lease on claim and on receipt write.
-- There is no second use of the review approval and no live shift row.
CREATE OR REPLACE FUNCTION public.reality_claim_isolated_current_source_v1(
 p_owner_id uuid,p_shift_id uuid,p_event_id uuid,p_nonce uuid,p_plan_fingerprint text,
 p_release_sha text,p_deployment_id text,p_worker_run_id uuid,p_lease_id uuid,p_baseline_sha256 text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE a record; scope jsonb; run_receipt jsonb; start_time timestamptz; at_time timestamptz;
 lease reality_internal.governed_preview_shift_worker_leases_v1%ROWTYPE;
BEGIN
 IF current_user<>'service_role' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'ISOLATED_SOURCE_SERVICE_REQUIRED';END IF;
 -- Lock the singleton before the release Ledger, in the same order as closeout.
 SELECT * INTO STRICT lease FROM reality_internal.governed_preview_shift_worker_leases_v1
 WHERE worker_key='preview-governed-employee-shift-worker' FOR UPDATE;
 at_time:=pg_catalog.clock_timestamp();
 SELECT x.runtime_scope s,x.claim_id,x.approval_receipt_sha256,e.previous_receipt_sha256,e.source_receipt_sha256 INTO STRICT a
 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_worker_release_approvals_v1 x ON x.claim_id=e.release_continuation_claim_id
  AND x.owner_id=e.owner_id AND x.shift_id=e.shift_id AND x.state='CLAIMED_ONCE'
  AND x.release_sha=p_release_sha AND x.expires_at>at_time AND x.approved_at IS NOT NULL
  AND x.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND x.runtime_scope @> pg_catalog.jsonb_build_object('authority_lane','ISOLATED_HISTORICAL_CHECKPOINT',
   'runtime_database_project_ref','txqgqqievsttobujcsli','execution_wake_claimed',true,
   'target_deployment_id',p_deployment_id,'plan_fingerprint',p_plan_fingerprint,'source_baseline_sha256',p_baseline_sha256,
   'source_check_only',true,'original_work_id',e.original_work_id,'source_ref',e.source_ref,
   'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
   'qualifier_receipt_sha256',e.source_receipt_sha256,'replay_authorized',false,'installation_authorized',false,'production_changed',false)
 JOIN reality_internal.final_loop_resume_events_v1 old ON old.event_id::text=x.runtime_scope->>'event_id'
  AND old.state='SHADOW_OBSERVED' AND old.release_continuation_claim_id=x.claim_id
  AND old.owner_id=e.owner_id AND old.shift_id=e.shift_id AND old.original_work_id=e.original_work_id
  AND old.source_ref=e.source_ref AND old.source_receipt_sha256=x.runtime_scope->>'investigation_receipt_sha256'
  AND old.previous_receipt_sha256=x.approval_receipt_sha256 AND old.governed_wake_worker_run_id::text=x.runtime_scope->>'worker_run_id'
 JOIN reality_internal.signed_worker_actual_runs_v1 review ON review.run_id=old.governed_wake_worker_run_id
  AND review.status='COMPLETED' AND review.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION'
 JOIN reality_internal.final_loop_resume_conditions_v1 c ON c.owner_id=e.owner_id AND c.shift_id=e.shift_id
  AND c.original_work_id=e.original_work_id AND c.source_ref=e.source_ref AND c.condition_kind=e.signal_kind
  AND c.next_qualified_action=e.signal_next_action AND c.subscribed_receipt_sha256=e.previous_receipt_sha256
  AND c.continuity_head_sha256=e.continuity_head_sha256 AND c.continuity_revision=e.continuity_revision
 WHERE e.event_id=p_event_id AND e.owner_id=p_owner_id AND e.shift_id=p_shift_id AND e.state='SHADOW_PENDING'
  AND e.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND e.signal_next_action='VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW'
  AND e.governed_wake_nonce=p_nonce AND e.governed_wake_request_id IS NOT NULL AND e.governed_wake_worker_run_id IS NULL
  AND e.governed_wake_queued_at BETWEEN at_time-interval '5 minutes' AND at_time
  AND e.current_source_verification_receipt IS NULL AND NOT (x.runtime_scope ? 'source_check_scope')
  AND e.previous_receipt_sha256=x.runtime_scope->'independent_review_receipt'->>'independent_review_receipt_sha256'
  AND e.previous_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   ((x.runtime_scope->'independent_review_receipt')-'independent_review_receipt_sha256')::text,'UTF8')),'hex')
  AND e.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   pg_catalog.concat_ws('|',e.shift_id,e.original_work_id,e.continuity_head_sha256,e.continuity_revision,
    e.previous_receipt_sha256,e.source_receipt_sha256),'UTF8')),'hex')
  AND x.runtime_scope->'reviewer_assignment'=reality_internal.read_isolated_checkpoint_reviewer_assignment_v1(x.runtime_scope)
  AND p_lease_id::text<>x.runtime_scope->>'lease_id'
  AND x.runtime_scope->'isolated_review_lease_closure' @> pg_catalog.jsonb_build_object(
   'lease_id',x.runtime_scope->>'lease_id','review_worker_run_id',review.run_id,
   'review_receipt_sha256',e.previous_receipt_sha256)
  AND review.started_at>=(x.runtime_scope->'isolated_review_lease_closure'->>'claimed_at')::timestamptz
  AND review.finished_at BETWEEN review.started_at AND (x.runtime_scope->'isolated_review_lease_closure'->>'lease_deadline')::timestamptz
  AND review.finished_at<=(x.runtime_scope->'isolated_review_lease_closure'->>'released_at')::timestamptz
  AND p_worker_run_id<>review.run_id
  AND p_worker_run_id::text<>x.runtime_scope->'reviewer_assignment'->>'triage_worker_run_id'
 FOR UPDATE OF e,x;
 IF lease.claim_id=p_lease_id AND lease.released_at IS NULL THEN
  SELECT r.started_at INTO STRICT start_time FROM reality_internal.signed_worker_actual_runs_v1 r
  WHERE r.run_id=p_worker_run_id AND r.status='STARTED'
   AND r.worker_stage='EXACT_SIGNED_CURRENT_SOURCE_VERIFICATION' AND r.finished_at IS NULL
   AND r.started_at BETWEEN lease.claimed_at AND at_time FOR UPDATE;
  IF lease.lease_expires_at<=at_time
   OR lease.claimed_at<(a.s->'isolated_review_lease_closure'->>'released_at')::timestamptz
  THEN RETURN NULL;END IF;
 ELSIF lease.claim_id::text=(a.s->>'lease_id') AND lease.released_at IS NOT NULL
  AND lease.released_at=(a.s->'isolated_review_lease_closure'->>'released_at')::timestamptz
  AND lease.lease_expires_at<=at_time THEN
  -- Transfer only the queued, exact diagnostic handoff from this released
  -- review. Ordinary callers retain their original single-flight and cooldown.
  IF EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 WHERE run_id=p_worker_run_id)
  THEN RETURN NULL;END IF;
  UPDATE reality_internal.governed_preview_shift_worker_leases_v1
   SET claim_id=p_lease_id,claimed_at=at_time,lease_expires_at=at_time+interval '6 minutes',
    next_wake_at=greatest(lease.next_wake_at,at_time),released_at=NULL
   WHERE worker_key=lease.worker_key AND claim_id=lease.claim_id RETURNING * INTO STRICT lease;
  run_receipt:=public.reality_record_signed_worker_actual_run_v1(p_worker_run_id,'STARTED','EXACT_SIGNED_CURRENT_SOURCE_VERIFICATION');
  IF run_receipt->>'status' IS DISTINCT FROM 'SIGNED_WORKER_RUN_STARTED'
   OR run_receipt->>'run_id' IS DISTINCT FROM p_worker_run_id::text
  THEN RAISE EXCEPTION 'ISOLATED_SOURCE_START_RECEIPT_UNVERIFIED';END IF;
  start_time:=(run_receipt->>'started_at')::timestamptz;
 ELSE RETURN NULL;END IF;
 scope:=pg_catalog.jsonb_build_object('event_id',p_event_id,'owner_id',p_owner_id,'shift_id',p_shift_id,
  'original_work_id',a.s->>'original_work_id','source_ref',a.s->>'source_ref',
  'continuity_root_id',a.s->'reviewer_assignment'->>'continuity_root_id','continuity_head_sha256',a.s->>'continuity_head_sha256',
  'continuity_revision',a.s->'continuity_revision','historical_review_receipt_sha256',a.previous_receipt_sha256,
  'historical_review_worker_run_id',a.s->>'worker_run_id','qualifier_receipt_sha256',a.source_receipt_sha256,
  'target_current_source_head_sha',a.s->>'target_current_source_head_sha','worker_run_id',p_worker_run_id,
  'worker_lease_id',p_lease_id,'lease_expires_at',lease.lease_expires_at,'worker_started_at',start_time,
  'source_check_only',true,'investigation_authorized',false,'execution_authorized',false,'replay_authorized',false);
 UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=p_worker_run_id
 WHERE event_id=p_event_id AND governed_wake_worker_run_id IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'ISOLATED_SOURCE_CLAIM_CONFLICT';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=a.s||pg_catalog.jsonb_build_object('source_check_scope',scope)
 WHERE claim_id=a.claim_id AND runtime_scope=a.s;
 IF NOT FOUND THEN RAISE EXCEPTION 'ISOLATED_SOURCE_RELEASE_CHANGED';END IF;
 RETURN pg_catalog.jsonb_build_object('status','ISOLATED_CURRENT_SOURCE_CLAIMED','event_id',p_event_id,'owner_id',p_owner_id,
  'shift_id',p_shift_id,'worker_run_id',p_worker_run_id,'source_check_scope',scope,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false,'original_job_completed',false,
  'release_witness',pg_catalog.jsonb_build_object('status','ISOLATED_CURRENT_SOURCE_RELEASE_WITNESSED',
   'release_sha',p_release_sha,'shift_id',p_shift_id,'worker_run_id',p_worker_run_id,'lease_id',p_lease_id,
   'event_id',p_event_id,'approval_receipt_sha256',a.approval_receipt_sha256,'source_baseline_sha256',p_baseline_sha256,
   'production_changed',false,'original_job_completed',false));
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $fn$;
REVOKE ALL ON FUNCTION public.reality_claim_isolated_current_source_v1(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_isolated_current_source_v1(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,text) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_settle_isolated_current_source_verification_v1(
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid,p_release_sha text,p_observation jsonb DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE ev record; scope jsonb; verdict jsonb; digest text; first_at timestamptz; second_at timestamptz; completed_source_run boolean; next_action text; proof_gates jsonb; qualification_input jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SOURCE_VERIFICATION_SERVICE_ONLY';END IF;
 SELECT e.* INTO ev FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease_id AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp()
 WHERE e.event_id=p_event_id AND e.governed_wake_worker_run_id=p_worker_run_id FOR UPDATE OF e,l;
 IF NOT FOUND THEN RETURN NULL;END IF;
 SELECT a.runtime_scope->'source_check_scope',r.status='COMPLETED',a.runtime_scope->'source_frozen_qualification_readback'
 INTO STRICT scope,completed_source_run,qualification_input
 FROM reality_internal.governed_worker_release_approvals_v1 a
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker_run_id AND (
    (r.status='STARTED' AND r.finished_at IS NULL)
    OR (p_observation IS NULL AND r.status='COMPLETED'
      AND r.worker_stage='CURRENT_SOURCE_VERIFICATION_RESPONSE_PUBLICATION'
      AND r.finished_at BETWEEN ev.observed_at AND pg_catalog.clock_timestamp()))
 WHERE reality_internal.isolated_checkpoint_database_identity_v1() IS TRUE AND a.claim_id=ev.release_continuation_claim_id
  AND a.owner_id=ev.owner_id AND a.shift_id=ev.shift_id AND a.release_sha=p_release_sha
  AND a.state='CLAIMED_ONCE' AND a.expires_at>pg_catalog.clock_timestamp()
  AND a.runtime_scope->>'authority_lane'='ISOLATED_HISTORICAL_CHECKPOINT'
  AND a.runtime_scope->'source_check_scope' @> pg_catalog.jsonb_build_object(
   'worker_run_id',p_worker_run_id,'worker_lease_id',p_lease_id,'event_id',p_event_id,'source_check_only',true,
   'owner_id',ev.owner_id,'shift_id',ev.shift_id,'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,
   'qualifier_receipt_sha256',ev.source_receipt_sha256,'historical_review_receipt_sha256',ev.previous_receipt_sha256,
   'target_current_source_head_sha',a.runtime_scope->>'target_current_source_head_sha',
   'continuity_head_sha256',ev.continuity_head_sha256,'continuity_revision',ev.continuity_revision)
 FOR UPDATE OF a,r;
 IF scope IS NULL THEN RETURN NULL;END IF;
 IF p_observation IS NULL THEN
  verdict:=ev.current_source_verification_receipt;
  IF ev.state<>'SHADOW_OBSERVED' OR verdict IS NULL OR verdict->>'receipt_sha256' IS DISTINCT FROM
    'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((verdict-'receipt_sha256')::text,'UTF8')),'hex')
  THEN RETURN NULL;END IF;
  -- A completion attestation does not establish that the next obligation
  -- was committed. Independently read the receipt-keyed Final Loop return.
  IF completed_source_run THEN
   next_action:=CASE WHEN verdict->>'observed_source_head_sha'=scope->>'target_current_source_head_sha'
    THEN 'QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC'
    ELSE 'REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY' END;
   proof_gates:=CASE WHEN verdict->'source_head_matches_qualified_target'='true'::jsonb
    THEN '["DISTINCT_FROZEN_TEST_QUALIFICATION_REQUIRED"]'::jsonb ELSE '["CURRENT_SOURCE_REQUALIFICATION_REQUIRED"]'::jsonb END;
   IF verdict->>'next_qualified_action' IS DISTINCT FROM next_action OR
    (SELECT count(*) FROM reality_internal.final_loop_resume_conditions_v1 c
     WHERE c.owner_id=ev.owner_id AND c.shift_id=ev.shift_id AND c.original_work_id=ev.original_work_id
      AND c.source_ref=ev.source_ref AND c.continuity_head_sha256=ev.continuity_head_sha256
      AND c.continuity_revision=ev.continuity_revision AND c.condition_kind='QUALIFIER_PROOF_CHANGED'
      AND c.subscribed_receipt_sha256=verdict->>'receipt_sha256' AND c.next_qualified_action=next_action
      AND c.unresolved_proof_gates=proof_gates AND c.proposed_transition='RECOVER')<>1
   THEN RETURN NULL; END IF;
   IF verdict->'source_head_matches_qualified_target'='true'::jsonb AND NOT coalesce(
    qualification_input @> pg_catalog.jsonb_build_object('source_event_id',p_event_id,
     'source_worker_run_id',p_worker_run_id,'source_receipt_sha256',verdict->>'receipt_sha256',
     'original_work_id',ev.original_work_id,'review_receipt_sha256',ev.previous_receipt_sha256,
     'frozen_test_claim_created',false,'execution_authorized',false,'installation_authorized',false),false)
   THEN RETURN NULL;END IF;
   RETURN verdict||pg_catalog.jsonb_build_object('receipt_independently_reread',true,
    'qualification_obligation_independently_reread',true,'execution_authorized',false,
    'frozen_preparation_qualification',qualification_input);
  END IF;
  RETURN verdict||pg_catalog.jsonb_build_object('receipt_independently_reread',true);
 END IF;
 IF ev.state<>'SHADOW_PENDING' OR ev.current_source_verification_receipt IS NOT NULL OR NOT coalesce(
  p_observation @> ((scope-ARRAY['target_current_source_head_sha','lease_expires_at','worker_started_at','source_check_only','event_id','worker_lease_id','historical_review_worker_run_id'])||
   pg_catalog.jsonb_build_object('wake_event_id',p_event_id,'release_sha',p_release_sha,
    'expected_source_head_sha',scope->>'target_current_source_head_sha','independent_source_observation_completed',true,
    'current_execution_target_qualified',false,'canonical_source_receipt_recorded',false,
    'read_only',true,'original_job_completed',false,'installation_authorized',false,'production_changed',false)),false)
  OR coalesce(p_observation->>'observed_source_head_sha','')!~'^[a-f0-9]{40}$'
  OR coalesce(p_observation->>'provider_proof_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR p_observation->>'status' IS DISTINCT FROM (CASE WHEN p_observation->>'observed_source_head_sha'=scope->>'target_current_source_head_sha'
   THEN 'SIGNED_CURRENT_SOURCE_MATCHED_RECEIPT_REQUIRED' ELSE 'SIGNED_CURRENT_SOURCE_CHANGED_RECEIPT_REQUIRED' END)
 THEN RETURN NULL;END IF;
 first_at:=(p_observation->>'first_checked_at')::timestamptz;
 second_at:=(p_observation->>'second_checked_at')::timestamptz;
 IF first_at IS NULL OR second_at IS NULL OR first_at<(scope->>'worker_started_at')::timestamptz
  OR first_at>second_at OR second_at>pg_catalog.clock_timestamp()
  OR pg_catalog.clock_timestamp()>=(scope->>'lease_expires_at')::timestamptz THEN RETURN NULL;END IF;
 verdict:=(scope-ARRAY['lease_expires_at','worker_started_at'])||pg_catalog.jsonb_build_object(
  'status','EXACT_CURRENT_SOURCE_EVIDENCE_RECORDED_ORIGINAL_OPEN','release_sha',p_release_sha,
  'observed_source_head_sha',p_observation->>'observed_source_head_sha','provider_proof_sha256',p_observation->>'provider_proof_sha256',
  'first_checked_at',first_at,'second_checked_at',second_at,
  'source_head_matches_qualified_target',p_observation->>'observed_source_head_sha'=scope->>'target_current_source_head_sha',
  'next_qualified_action',CASE WHEN p_observation->>'observed_source_head_sha'=scope->>'target_current_source_head_sha'
   THEN 'QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC'
   ELSE 'REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY' END,
  'canonical_source_receipt_recorded',true,'current_execution_target_qualified',false,'read_only',true,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);
 digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(verdict::text,'UTF8')),'hex');
 verdict:=verdict||pg_catalog.jsonb_build_object('receipt_sha256',digest);
 UPDATE reality_internal.final_loop_resume_events_v1 SET current_source_verification_receipt=verdict,
  state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event_id AND governed_wake_worker_run_id=p_worker_run_id AND state='SHADOW_PENDING'
  AND current_source_verification_receipt IS NULL;
 IF NOT FOUND THEN RETURN NULL;END IF;
 RETURN verdict||pg_catalog.jsonb_build_object('receipt_independently_reread',false);
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL;
END $fn$;
REVOKE ALL ON FUNCTION public.reality_settle_isolated_current_source_verification_v1(uuid,uuid,uuid,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_settle_isolated_current_source_verification_v1(uuid,uuid,uuid,text,jsonb) TO service_role;
