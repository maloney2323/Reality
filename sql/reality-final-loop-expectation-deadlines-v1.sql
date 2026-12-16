-- Draft qualification only. A due time is an observation checkpoint, not a
-- receipt of failure, permission to retry, or an extension of an active shift.
BEGIN;
ALTER TABLE reality_internal.owner_business_original_effect_approvals_v1
 ADD COLUMN IF NOT EXISTS ppf_deadline_observation jsonb;
CREATE INDEX IF NOT EXISTS ppf_expectation_deadline_owner_shift_v1
 ON reality_internal.owner_business_original_effect_approvals_v1(owner_id,shift_id,packet_id)
 WHERE provider_reservation_binding ? 'ppf_deadline';

CREATE OR REPLACE FUNCTION reality_internal.protect_ppf_deadline_observation_v1()
 RETURNS trigger LANGUAGE plpgsql SET search_path TO '' AS $fn$
BEGIN
 IF OLD.ppf_deadline_observation IS NOT NULL AND
    NEW.ppf_deadline_observation IS DISTINCT FROM OLD.ppf_deadline_observation
 THEN RAISE EXCEPTION 'PPF_DEADLINE_OBSERVATION_IMMUTABLE'; END IF;
 RETURN NEW;
END $fn$;
DROP TRIGGER IF EXISTS protect_ppf_deadline_observation_v1
 ON reality_internal.owner_business_original_effect_approvals_v1;
CREATE TRIGGER protect_ppf_deadline_observation_v1 BEFORE UPDATE
 ON reality_internal.owner_business_original_effect_approvals_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.protect_ppf_deadline_observation_v1();

CREATE OR REPLACE FUNCTION reality_internal.project_ppf_expectation_deadline_v1(
 b jsonb,a jsonb,o jsonb
) RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path TO '' AS $fn$
DECLARE d jsonb:=b->'ppf_deadline'; expected jsonb:=b->'ppf_effect_expectation';
 due timestamptz; readback jsonb; chronology jsonb; state text;
BEGIN
 IF d->>'kind' IS DISTINCT FROM 'SIGNED_ATTEMPT_LEASE_CHECKPOINT' OR
  d->>'due_at' IS NULL OR (a->>'reservation_receipt_sha256'=
   'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(b::text,'UTF8')),'hex')) IS DISTINCT FROM TRUE
 THEN RETURN NULL; END IF;
 due:=(d->>'due_at')::timestamptz;
 IF NOT pg_catalog.isfinite(due) THEN RETURN NULL; END IF;
 -- Use the independent verifier, not the worker or its stored expected state.
 BEGIN
  readback:=reality_internal.read_provider_neutral_original_settlement_v1(
   (b->>'owner_id')::uuid,(b->>'shift_id')::uuid,b->>'source_ref');
 EXCEPTION WHEN OTHERS THEN
  state:='INDEPENDENT_VERIFIER_UNAVAILABLE';
 END;
 IF readback->>'status'='INDEPENDENT_PROVIDER_ORIGINAL_SETTLEMENT_READ_BACK'
  AND readback->>'independent_original_outcome_verified'='true'
  AND readback#>>'{receipt,original_work_id}'=b->>'original_work_id'
  AND readback#>'{receipt,provider_scope}'=a
 THEN state:='INDEPENDENT_OUTCOME_VERIFIED'; chronology:=readback->'chronology';
 ELSIF state IS NULL THEN
  state:=CASE WHEN due<=pg_catalog.statement_timestamp()
   THEN 'CHECKPOINT_DUE_OUTCOME_UNVERIFIED' ELSE 'CHECKPOINT_NOT_DUE' END;
 END IF;
 IF o IS NOT NULL AND (o->>'reservation_receipt_sha256' IS DISTINCT FROM a->>'reservation_receipt_sha256' OR
  o->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
    pg_catalog.convert_to((o-'receipt_sha256')::text,'UTF8')),'hex')) THEN o:=NULL; END IF;
 RETURN pg_catalog.jsonb_build_object(
  'packet_id',b->>'packet_id','original_work_id',b->>'original_work_id','source_ref',b->>'source_ref',
  'continuity_root_id',b->>'continuity_root_id','continuity_revision',b->'continuity_revision',
  'continuity_head_sha256',b->>'continuity_head_sha256','due_at',due,
  'checkpoint_kind','SIGNED_ATTEMPT_LEASE_CHECKPOINT',
  -- No confirmed business deadline is in this reservation contract.
  -- Do not infer it from the lease, shift, or a recommendation.
  'expected_business_completion_at',NULL,'business_deadline_status','BUSINESS_DEADLINE_UNESTABLISHED',
  'actual_event_at',chronology->'actual_event_at','provider_observed_at',chronology->'provider_observed_at',
  'independent_verification_recorded_at',chronology->'independent_verification_recorded_at',
  'understanding_asserted_at',chronology->'understanding_asserted_at',
  'checkpoint_due',due<=pg_catalog.statement_timestamp(),
  'expected_state',expected->>'expected_state','status',state,
  'receipt_sha256',o->>'receipt_sha256','recorded_observation_status',o->>'status',
  'checkpoint_observed_at',o->'observed_at',
  'non_occurrence_verified',false,'execution_authorized',false,'retry_authorized',false);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.project_ppf_expectation_deadline_v1(jsonb,jsonb,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_record_due_ppf_expectations_v1(
 p_owner_id uuid,p_shift_id uuid,p_worker_run_id uuid,p_lease_id uuid
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $fn$
DECLARE a record; basis jsonb; witness jsonb; g jsonb; n int:=0; stale int:=0;
BEGIN
 -- Only a wake with a real active lease and the canonical claimed event can
 -- record evidence. This cannot create a new wake, release, grant or effect.
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
  JOIN reality_internal.signed_worker_actual_runs_v1 r
   ON r.run_id=p_worker_run_id AND r.status='STARTED' AND r.finished_at IS NULL AND r.started_at>=l.claimed_at
   WHERE l.claim_id=p_lease_id AND l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
   AND (EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
    WHERE e.governed_wake_worker_run_id=r.run_id AND e.owner_id=p_owner_id AND e.shift_id=p_shift_id)
    OR EXISTS(SELECT 1 FROM reality_internal.governed_employee_completion_warrants_v1 w
    WHERE w.governed_start_worker_run_id=r.run_id AND w.owner_id=p_owner_id AND w.shift_id=p_shift_id)))
 THEN RETURN pg_catalog.jsonb_build_object('status','PPF_DEADLINE_SIGNED_WAKE_SCOPE_UNVERIFIED','execution_authorized',false); END IF;
 FOR a IN SELECT p.* FROM reality_internal.owner_business_original_effect_approvals_v1 p
  WHERE p.owner_id=p_owner_id AND p.shift_id=p_shift_id AND p.ppf_deadline_observation IS NULL
   AND p.provider_reservation_binding ? 'ppf_deadline'
   AND (p.provider_reservation_binding#>>'{ppf_deadline,due_at}')::timestamptz<=pg_catalog.statement_timestamp()
  ORDER BY p.reserved_at,p.packet_id LIMIT 16 FOR UPDATE SKIP LOCKED
 LOOP
  witness:=reality_internal.project_ppf_expectation_deadline_v1(a.provider_reservation_binding,a.provider_attempt_scope,NULL);
  IF witness IS NULL OR witness->>'checkpoint_due'<>'true' THEN CONTINUE; END IF;
  -- If no outcome has been independently reconciled, don't publish a
  -- current observation for an expectation whose revision was superseded.
  IF witness->>'status'<>'INDEPENDENT_OUTCOME_VERIFIED' THEN
   g:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
   IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
    OR g->>'owner_id' IS DISTINCT FROM p_owner_id::text
    OR g->>'shift_id' IS DISTINCT FROM p_shift_id::text
    OR g->>'continuity_root_id' IS DISTINCT FROM witness->>'continuity_root_id'
    OR g->>'continuity_head_sha256' IS DISTINCT FROM witness->>'continuity_head_sha256'
    OR g->>'revision' IS DISTINCT FROM witness->>'continuity_revision'
    OR g->>'execution_authorized' IS DISTINCT FROM 'false'
    OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(
     CASE WHEN pg_catalog.jsonb_typeof(g->'obligations')='array' THEN g->'obligations' ELSE '[]'::jsonb END) x
     WHERE x->>'original_work_id'=a.original_work_id AND x->>'source_ref'=a.source_ref
       AND x->>'continuity_identity_verified'='true')
   THEN stale:=stale+1; CONTINUE; END IF;
  END IF;
  basis:=pg_catalog.jsonb_build_object(
   'schema','reality-ppf-deadline-observation-v1','status',witness->>'status',
   'packet_id',a.packet_id,'owner_id',p_owner_id,'shift_id',p_shift_id,
   'reservation_receipt_sha256',a.provider_attempt_scope->>'reservation_receipt_sha256',
   'due_at',witness->'due_at','observed_at',pg_catalog.statement_timestamp(),
   'continuity_revision',witness->'continuity_revision','continuity_head_sha256',witness->>'continuity_head_sha256',
   'observation_only',true,'execution_authorized',false);
  UPDATE reality_internal.owner_business_original_effect_approvals_v1
   SET ppf_deadline_observation=basis||pg_catalog.jsonb_build_object('receipt_sha256',
    'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(basis::text,'UTF8')),'hex'))
   WHERE packet_id=a.packet_id AND ppf_deadline_observation IS NULL;
  IF FOUND THEN n:=n+1; END IF;
 END LOOP;
 RETURN pg_catalog.jsonb_build_object('status','PPF_DEADLINE_READBACK_OBSERVED','new_observations',n,'unverified_or_superseded_expectations',stale,
  'execution_authorized',false,'original_job_completed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_record_due_ppf_expectations_v1(uuid,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_due_ppf_expectations_v1(uuid,uuid,uuid,uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_read_owner_ppf_expectation_deadlines_v1(p_owner_id uuid,p_shift_id uuid)
 RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO '' AS $fn$
 SELECT pg_catalog.jsonb_build_object('status','PPF_EXPECTATION_DEADLINES_READ_ONLY',
  'owner_id',p_owner_id,'shift_id',p_shift_id,'read_only',true,'execution_authorized',false,
  'coverage_complete',pg_catalog.count(*)<=16 AND pg_catalog.count(*) FILTER (WHERE e.witness IS NULL)=0,
  'expectations',coalesce(pg_catalog.jsonb_agg(e.witness ORDER BY e.reserved_at DESC,e.packet_id)
   FILTER(WHERE e.n<=16 AND e.witness IS NOT NULL),'[]'::jsonb))
 FROM (
  SELECT p.packet_id,p.reserved_at,pg_catalog.row_number() OVER(ORDER BY p.reserved_at DESC,p.packet_id) AS n,
   reality_internal.project_ppf_expectation_deadline_v1(p.provider_reservation_binding,
    p.provider_attempt_scope,p.ppf_deadline_observation) AS witness
  FROM reality_internal.owner_business_original_effect_approvals_v1 p
  WHERE p.owner_id=p_owner_id AND p.shift_id=p_shift_id AND p.provider_reservation_binding ? 'ppf_deadline'
  ORDER BY p.reserved_at DESC,p.packet_id LIMIT 17
 ) e
$fn$;
REVOKE ALL ON FUNCTION public.reality_read_owner_ppf_expectation_deadlines_v1(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_owner_ppf_expectation_deadlines_v1(uuid,uuid) TO service_role;
COMMIT;
