-- Disposable PostgreSQL fixture: real release prepare, approval and claim
-- functions. Stub only the upstream independent qualification witness.
BEGIN;
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role;END IF;
END $$;
-- Match Supabase service_role in this disposable CI database only.
ALTER ROLE service_role BYPASSRLS;
CREATE SCHEMA reality_internal;
CREATE SCHEMA cron;
CREATE SCHEMA auth;
CREATE TABLE cron.job(jobid bigint);
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
CREATE TABLE reality_internal.governed_employee_shifts_v1(shift_id uuid PRIMARY KEY,owner_id uuid,authorized_at timestamptz,closed_at timestamptz,plan_fingerprint text,planned_end_at timestamptz);
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$SELECT nullif(current_setting('fixture.owner',true),'')::uuid$$;
CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT jsonb_build_object('role','authenticated')$$;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT ON reality_internal.governed_employee_shifts_v1 TO service_role;
GRANT USAGE ON SCHEMA auth TO authenticated;
\ir ../sql/reality-governed-canonical-benchmark-release-authority-v1.sql
ALTER TABLE reality_internal.governed_worker_release_approvals_v1 ADD COLUMN provider_alias_observed_at timestamptz,ADD COLUMN provider_alias_observed_deployment_id text;
CREATE OR REPLACE FUNCTION reality_internal.canonical_worker_release_scope_current_v1(p_owner_id uuid,p_shift_id uuid,p_scheduled_alias text,p_scope jsonb)
 RETURNS boolean LANGUAGE sql AS $$SELECT $4->>'owner_id'=$1::text AND $4->>'shift_id'=$2::text AND $4->>'scheduled_alias'=$3 AND $4->>'fresh'='true'$$;
INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES('22222222-2222-4222-8222-222222222222','11111111-1111-4111-8111-111111111111',clock_timestamp(),NULL,'fixture-plan','infinity');
CREATE FUNCTION public.fixture_prepare(p_sha text,p_fresh boolean DEFAULT true) RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.reality_prepare_governed_signed_worker_release_v1(
 '11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222','reality-fixture.vercel.app',p_sha,'feature/fixture','VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM',repeat('a',40),'feature/fixture',100,'sha256:'||repeat('b',64),'sha256:'||repeat('c',64),
 jsonb_build_object('owner_id','11111111-1111-4111-8111-111111111111','shift_id','22222222-2222-4222-8222-222222222222','scheduled_alias','reality-fixture.vercel.app','release_sha',p_sha,'release_ref','feature/fixture','capability_key','VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM','provider_release_proof_sha256','sha256:'||repeat('b',64),'independent_isolation_proof_sha256','sha256:'||repeat('c',64),'plan_fingerprint','fixture-plan','fresh',p_fresh))
$$;
SET LOCAL ROLE service_role;
CREATE TEMP TABLE old_packet AS SELECT public.fixture_prepare(repeat('d',40)) v;
UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=clock_timestamp()-interval '1 second';
DO $$ BEGIN
 IF public.fixture_prepare(repeat('d',40))->>'status'<>'SIGNED_RELEASE_STALE_OR_DIFFERENT_PACKET_NO_REPLAY' THEN RAISE EXCEPTION 'FROZEN_EXPIRY_DEFECT_NOT_REPRODUCED'; END IF;
END $$;
RESET ROLE;
\ir ../sql/reality-governed-release-expired-unapproved-reconciliation-v1.sql
SET LOCAL ROLE service_role;
DO $$ BEGIN
 BEGIN
  PERFORM public.fixture_prepare(repeat('d',40),false);
  RAISE EXCEPTION 'STALE_SCOPE_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM<>'SIGNED_RELEASE_CANONICAL_RUNTIME_SCOPE_UNVERIFIED' THEN RAISE; END IF;
 END;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE state='PREPARED' AND expires_at<clock_timestamp()) THEN RAISE EXCEPTION 'STALE_SCOPE_MUTATED_PACKET'; END IF;
END $$;
CREATE TEMP TABLE new_packet AS SELECT public.fixture_prepare(repeat('d',40)) v;
DO $$ DECLARE old_v jsonb;new_v jsonb;again jsonb;
BEGIN
 SELECT v INTO old_v FROM old_packet; SELECT v INTO new_v FROM new_packet;
 again:=public.fixture_prepare(repeat('d',40));
 IF new_v->>'status'<>'SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED' OR new_v->>'request_id'=old_v->>'request_id'
 OR new_v->>'proposal_fingerprint'=old_v->>'proposal_fingerprint' OR new_v IS DISTINCT FROM again
 OR new_v->>'owner_approval_granted'<>'false' OR new_v->>'release_changed'<>'false' THEN RAISE EXCEPTION 'FRESH_PACKET_NOT_DISTINCT_OR_NOT_IDEMPOTENT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=(old_v->>'request_id')::uuid AND proposal_fingerprint=old_v->>'proposal_fingerprint' AND state='EXPIRED_UNAPPROVED' AND approval_receipt_sha256 IS NULL AND claim_id IS NULL) THEN RAISE EXCEPTION 'EXPIRED_PACKET_HISTORY_LOST'; END IF;
END $$;
GRANT SELECT ON old_packet,new_packet TO authenticated;
RESET ROLE;
SET LOCAL fixture.owner='11111111-1111-4111-8111-111111111111';
SET LOCAL ROLE authenticated;
DO $$ DECLARE o jsonb;n jsonb;r jsonb;
BEGIN
 SELECT v INTO o FROM old_packet; SELECT v INTO n FROM new_packet;
 r:=public.reality_owner_approve_governed_signed_worker_release_v1((o->>'request_id')::uuid,o->>'proposal_fingerprint');
 IF r->>'status'<>'SIGNED_RELEASE_EXACT_OWNER_PACKET_NOT_APPROVABLE' THEN RAISE EXCEPTION 'EXPIRED_PACKET_REPLAYED'; END IF;
 r:=public.reality_owner_approve_governed_signed_worker_release_v1((n->>'request_id')::uuid,o->>'proposal_fingerprint');
 IF r->>'status'<>'SIGNED_RELEASE_EXACT_OWNER_PACKET_NOT_APPROVABLE' THEN RAISE EXCEPTION 'OLD_FINGERPRINT_REPLAYED'; END IF;
 r:=public.reality_owner_approve_governed_signed_worker_release_v1((n->>'request_id')::uuid,n->>'proposal_fingerprint');
 IF r->>'status'<>'EXACT_PREVIEW_RELEASE_OWNER_APPROVED' THEN RAISE EXCEPTION 'FRESH_OWNER_APPROVAL_FAILED'; END IF;
END $$;
RESET ROLE;
SET LOCAL ROLE service_role;
UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=clock_timestamp()-interval '1 second' WHERE state='APPROVED_ONCE';
DO $$ BEGIN
 IF public.fixture_prepare(repeat('d',40))->>'status'<>'SIGNED_RELEASE_STALE_OR_DIFFERENT_PACKET_NO_REPLAY' THEN RAISE EXCEPTION 'EXPIRED_APPROVED_PACKET_REOPENED'; END IF;
 IF (SELECT count(*) FROM reality_internal.governed_worker_release_approvals_v1)<>2 THEN RAISE EXCEPTION 'DUPLICATE_ACTIVE_AUTHORITY'; END IF;
END $$;
RESET ROLE;
SELECT 'EXPIRED_UNAPPROVED_RELEASE_RECONCILIATION_VERIFIED';
ROLLBACK;
