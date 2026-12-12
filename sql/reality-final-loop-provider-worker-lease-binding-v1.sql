-- Preserve the actual separately generated singleton lease ID alongside
-- the existing independently recorded signed run. Legacy receipt hashes and
-- historical rows stay unchanged; no historical lease identity is invented.
BEGIN;
ALTER TABLE reality_internal.governed_signed_worker_release_wakes_v1
 ADD COLUMN IF NOT EXISTS worker_lease_id uuid;
CREATE UNIQUE INDEX IF NOT EXISTS signed_worker_release_exact_lease_v1
 ON reality_internal.governed_signed_worker_release_wakes_v1(worker_lease_id)
 WHERE worker_lease_id IS NOT NULL;
CREATE OR REPLACE FUNCTION public.reality_record_signed_worker_release_wake_v1(p_worker_run_id uuid, p_owner_id uuid, p_shift_id uuid, p_release_sha text, p_release_ref text, p_registered_capabilities text[], p_wake_claim_id uuid, p_capability_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE found_shift boolean; found_run boolean; hash text; inserted int; a record;
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'SIGNED_RELEASE_WAKE_SERVICE_ONLY';
 END IF;
 IF p_release_sha !~ '^[a-f0-9]{40}$' OR
   p_release_ref !~ '^[A-Za-z0-9][A-Za-z0-9/_-]{3,145}$' OR
   p_registered_capabilities IS NULL OR
   pg_catalog.array_length(p_registered_capabilities,1) IS NULL OR
   pg_catalog.array_length(p_registered_capabilities,1)>32 OR
   EXISTS(SELECT 1 FROM pg_catalog.unnest(p_registered_capabilities) k
    WHERE k !~ '^[A-Z][A-Z0-9_]{3,110}$') OR
   (SELECT pg_catalog.count(DISTINCT k)
     FROM pg_catalog.unnest(p_registered_capabilities) k)
       <>pg_catalog.array_length(p_registered_capabilities,1)
 THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','SIGNED_RELEASE_WAKE_RUNTIME_IDENTITY_UNVERIFIED',
   'release_activated',false);
 END IF;
 SELECT EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1 s
   WHERE s.shift_id=p_shift_id AND s.owner_id=p_owner_id
    AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL)
 INTO found_shift;
 SELECT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 r
   WHERE r.run_id=p_worker_run_id AND r.status='STARTED'
    AND r.finished_at IS NULL
    AND r.started_at>pg_catalog.clock_timestamp()-interval '12 minutes')
 INTO found_run;
 -- A canonical receipt is bound to the actual previously consumed release
 -- authority and the active single-flight worker lease, not merely a SHA.
 SELECT r.claim_id,r.claimed_at INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=p_worker_run_id
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_wake_claim_id
 JOIN reality_internal.governed_employee_shift_worker_pulses_v1 pulse ON pulse.owner_id=p_owner_id AND pulse.shift_id=p_shift_id
 WHERE r.owner_id=p_owner_id AND r.shift_id=p_shift_id AND r.release_sha=p_release_sha AND r.release_ref=p_release_ref
  AND r.capability_key=p_capability_key AND p_capability_key=ANY(p_registered_capabilities)
  AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL AND r.claimed_at<=run.started_at
  AND r.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
  AND r.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp() AND run.started_at>=l.claimed_at
  AND run.status='STARTED' AND run.finished_at IS NULL
  AND pulse.last_worker_status='WAKE_RECEIVED' AND pulse.last_worker_seen_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 FOR UPDATE OF l,run;
 IF NOT FOUND THEN
  RETURN pg_catalog.jsonb_build_object('status','SIGNED_RELEASE_WAKE_CANONICAL_CLAIM_OR_LEASE_UNVERIFIED','release_activated',false);END IF;
 -- Hold the exact lease generation and run row through publication. Recheck
 -- against wall clock after lock acquisition, which may have waited behind
 -- a concurrent release or expiry observer. No stale worker can attest a
 -- release wake using a previously observed but now expired lease.
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
  JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=p_worker_run_id
  WHERE l.claim_id=p_wake_claim_id AND l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
   AND run.status='STARTED' AND run.finished_at IS NULL AND run.started_at>=l.claimed_at) THEN
  RETURN pg_catalog.jsonb_build_object('status','SIGNED_RELEASE_WAKE_CANONICAL_CLAIM_OR_LEASE_UNVERIFIED','release_activated',false);
 END IF;
 IF NOT found_shift OR NOT found_run THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','SIGNED_RELEASE_WAKE_SHIFT_OR_PROCESS_UNVERIFIED',
   'release_activated',false);
 END IF;
 hash:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.concat_ws('|',p_worker_run_id::text,p_owner_id::text,
   p_shift_id::text,p_release_sha,p_release_ref,a.claim_id::text,
   pg_catalog.array_to_string(p_registered_capabilities,',')),
  'UTF8')),'hex');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1(
  worker_run_id,owner_id,shift_id,running_release_sha,
  running_release_ref,operating_lane,registered_capabilities,
  release_receipt_sha256,release_claim_id,worker_lease_id
 ) VALUES(p_worker_run_id,p_owner_id,p_shift_id,p_release_sha,
  p_release_ref,'NORMAL_SIGNED_SHIFT',p_registered_capabilities,hash,a.claim_id,p_wake_claim_id)
 ON CONFLICT (worker_run_id) DO NOTHING;
 GET DIAGNOSTICS inserted=ROW_COUNT;
 IF inserted<>1 THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','SIGNED_RELEASE_WAKE_ALREADY_RECORDED_NO_REPLAY',
   'release_activated',false);
 END IF;
 RETURN pg_catalog.jsonb_build_object(
  'status','SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',
  'worker_run_id',p_worker_run_id,'owner_id',p_owner_id,
  'shift_id',p_shift_id,'release_sha',p_release_sha,
  'release_ref',p_release_ref,'operating_lane','NORMAL_SIGNED_SHIFT',
  'release_receipt_sha256',hash,'release_claim_id',a.claim_id,'worker_lease_id',p_wake_claim_id,'release_activated',false,
  'original_job_completed',false,'production_changed',false);
END $function$
;
REVOKE ALL ON FUNCTION public.reality_record_signed_worker_release_wake_v1(uuid,uuid,uuid,text,text,text[],uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_signed_worker_release_wake_v1(uuid,uuid,uuid,text,text,text[],uuid,text) TO service_role;
COMMIT;
