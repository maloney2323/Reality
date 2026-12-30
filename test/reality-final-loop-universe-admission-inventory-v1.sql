-- Disposable PostgreSQL fixture, actual projection under service role.
DO $$BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role; END IF;
END$$;
CREATE SCHEMA reality_internal;
CREATE FUNCTION public.fid(n int) RETURNS uuid LANGUAGE sql IMMUTABLE AS $$SELECT (lpad(n::text,8,'0')||'-1111-4111-8111-111111111111')::uuid$$;
CREATE FUNCTION public.reality_continuity_canonical_json_v1(jsonb) RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT $1::text$$;
CREATE TABLE reality_internal.governed_employee_shifts_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,authorized_at timestamptz,closed_at timestamptz,planned_start_at timestamptz,planned_end_at timestamptz,status text);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,mode text,state text,source_scope jsonb);
CREATE TABLE reality_internal.owner_continuous_qualification_inbox_v1(owner_id uuid,intake_family text,intake_key text,employee text,source_ref text,evidence_fingerprint text,terminal_observation boolean,last_seen_at timestamptz);
CREATE TABLE reality_internal.owner_continuity_qualification_routes_v1(owner_id uuid,intake_family text,intake_key text,source_ref text,continuity_ref text,original_work_id text,source_epoch_fingerprint text,last_checked_at timestamptz,route_state text,governed_next_action text);
CREATE TABLE reality_internal.owner_qualified_employee_evidence_jobs_v1(job_id uuid,owner_id uuid,source_ref text,phase text,verified_at timestamptz,execution_worker_run_id uuid,review_worker_run_id uuid,execution_completed_at timestamptz,reviewed_source_sha256 text,first_source_proof_sha256 text,deliverable_receipt_sha256 text,discovery_evidence_sha256 text,independent_receipt_sha256 text,original_customer_job_completed boolean,installation_authorized boolean,production_changed boolean);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid,status text,finished_at timestamptz,started_at timestamptz);
CREATE TABLE reality_internal.governed_employee_original_claims_v1(owner_id uuid,shift_id uuid,original_work_id text,source_ref text);
CREATE TABLE reality_internal.governed_original_independent_final_receipts_v1(owner_id uuid,original_work_id text,source_ref text,outcome text,final_evidence_sha256 text);
CREATE TABLE reality_internal.governed_employee_shift_steps_v1(shift_id uuid,step_index smallint,source_ref text);
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(worker_run_id uuid,owner_id uuid,shift_id uuid,operating_lane text,release_claim_id uuid,running_release_sha text,release_receipt_sha256 text,worker_lease_id uuid);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(claim_id uuid,worker_key text,released_at timestamptz,lease_expires_at timestamptz,claimed_at timestamptz);
CREATE TABLE public.universe_events(event_kind text,epistemic_status text,continuity_root_id uuid,worldline_id uuid,payload jsonb,provenance jsonb,lineage_hash text,content_hash text,evidence_refs jsonb);
\ir ../sql/reality-final-loop-universe-admission-inventory-v1.sql
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
GRANT SELECT ON public.universe_events TO service_role;
SET ROLE service_role;
DO $$
DECLARE r jsonb; t timestamptz:=clock_timestamp(); owner_a uuid:=public.fid(1); shift_a uuid:=public.fid(2); run_a uuid:=public.fid(3); lease_a uuid:=public.fid(4);
BEGIN
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(shift_a,owner_a,'plan',t,NULL,t-interval '1 minute','infinity','RUNNING');
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES(shift_a,owner_a,'plan','UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS','ACTIVE','[]');
 INSERT INTO reality_internal.owner_continuous_qualification_inbox_v1 VALUES
 (owner_a,'EMPLOYEE_DISCOVERY','one','Riley','source:one',repeat('a',64),false,t),
 (owner_a,'EMPLOYEE_DISCOVERY','two','Taylor','source:two',repeat('b',64),false,t),
 (public.fid(9),'EMPLOYEE_DISCOVERY','private','Taylor','source:other',repeat('a',64),false,t);
 INSERT INTO reality_internal.owner_continuity_qualification_routes_v1 VALUES
 (owner_a,'EMPLOYEE_DISCOVERY','one','source:one','route:one',NULL,repeat('a',64),t,'WAIT','WAIT'),
 (owner_a,'EMPLOYEE_DISCOVERY','two','source:two','route:two',NULL,repeat('c',64),t,'WAIT','WAIT');
 r:=public.reality_read_owner_universe_admission_inventory_v1(owner_a);
 IF r->>'route_count' IS DISTINCT FROM '2' OR r->>'unlinked_nonterminal_count' IS DISTINCT FROM '2'
 OR r->>'bounded_shift_window_observed' IS DISTINCT FROM 'false'
 OR r->>'execution_authorized' IS DISTINCT FROM 'false'
 OR r->>'original_job_admitted' IS DISTINCT FROM 'false'
 OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r->'items') i WHERE i->>'intake_key'='two' AND i->>'next_admission_gate'='SOURCE_EPOCH_REQUALIFICATION_REQUIRED')
 THEN RAISE EXCEPTION 'INVENTORY_OWNER_OR_EPOCH_FENCE_FAILED'; END IF;
 IF public.reality_read_signed_universe_admission_inventory_v1(run_a) IS NOT NULL THEN RAISE EXCEPTION 'UNSIGNED_WORKER_READ_ACCEPTED';END IF;
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(lease_a,'preview-governed-employee-shift-worker',NULL,t+interval '2 minutes',t-interval '1 second');
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(run_a,'STARTED',NULL,t);
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(run_a,owner_a,shift_a,'NORMAL_SIGNED_SHIFT',public.fid(5),repeat('a',40),'sha256:'||repeat('a',64),lease_a);
 r:=public.reality_read_signed_universe_admission_inventory_v1(run_a);
 IF r->>'worker_run_id' IS DISTINCT FROM run_a::text OR r->>'owner_id' IS DISTINCT FROM owner_a::text OR r->>'warrant_granted' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'SIGNED_WORKER_INVENTORY_BINDING_FAILED';END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=t WHERE claim_id=lease_a;
 IF public.reality_read_signed_universe_admission_inventory_v1(run_a) IS NOT NULL THEN RAISE EXCEPTION 'RELEASED_WORKER_READ_ACCEPTED';END IF;
END$$;
RESET ROLE;
SET ROLE authenticated;
DO $$BEGIN
 BEGIN
  PERFORM public.reality_read_owner_universe_admission_inventory_v1(public.fid(1));
  RAISE EXCEPTION 'AUTHENTICATED_DIRECT_READ_ACCEPTED';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END$$;
RESET ROLE;
