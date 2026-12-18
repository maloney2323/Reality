-- Standalone disposable CI proof of existing commit-triage admission and evidence.
BEGIN;
CREATE SCHEMA reality_internal;
DO $roles$BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role; END IF;
END$roles$;
ALTER ROLE service_role BYPASSRLS;
CREATE TABLE reality_internal.governed_employee_shifts_v1(
 shift_id uuid PRIMARY KEY,owner_id uuid,plan_fingerprint text,status text,authorized_at timestamptz,
 closed_at timestamptz,planned_start_at timestamptz,planned_end_at timestamptz
);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(
 shift_id uuid,owner_id uuid,plan_fingerprint text,state text,source_scope jsonb
);
CREATE TABLE reality_internal.governed_employee_shift_steps_v1(
 shift_id uuid,source_ref text,step_index integer,state text,source_status text,proof_sha256 text,proof jsonb
);
CREATE TABLE reality_internal.riley_unattended_repair_originals_v1(owner_id uuid,issue_url text);
CREATE TABLE reality_internal.genuine_capability_queue_v1(owner_id uuid,original_work_event_id uuid);
CREATE TABLE public.universe_events(event_id uuid PRIMARY KEY,payload jsonb);
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
GRANT SELECT ON public.universe_events TO service_role;
\ir ../supabase/migrations/20261113_trusted_shift_commit_reference_triage_v1.sql
\ir ../supabase/migrations/20261211210200_preserve_exact_frozen_commit_triage_authority.sql
INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(
 '00000000-0000-4000-8000-000000000003','00000000-0000-4000-8000-000000000002',
 'fixture-plan','RUNNING',clock_timestamp(),NULL,clock_timestamp()-interval '1 minute','infinity');
INSERT INTO reality_internal.governed_employee_completion_warrants_v1
 SELECT shift_id,owner_id,plan_fingerprint,'ACTIVE',
 '[{"source_ref":"https://github.com/maloney2323/Reality/issues/19999","step_index":2}]'::jsonb
 FROM reality_internal.governed_employee_shifts_v1;
INSERT INTO reality_internal.governed_employee_shift_steps_v1
 SELECT shift_id,'https://github.com/maloney2323/Reality/issues/19999',2,'SOURCE_CHECKED','OPEN_ISSUE',NULL,
 jsonb_build_object('kind','GITHUB_SOURCE_READBACK','source_url','https://github.com/maloney2323/Reality/issues/19999',
  'provider_status','OPEN_ISSUE','provider_checked',true,'read_only',true,'production_changed',false,
  'source_title','Review needed: commit aaaaaaa lacks issue reference',
  'provider_evidence',jsonb_build_object('body_excerpt','Please associate this commit https://github.com/maloney2323/Reality/commit/'||repeat('a',40)))
 FROM reality_internal.governed_employee_shifts_v1;
UPDATE reality_internal.governed_employee_shift_steps_v1
 SET proof_sha256='sha256:'||encode(sha256(convert_to(proof::text,'UTF8')),'hex');
DO $permissions$ DECLARE r text;
BEGIN
 FOREACH r IN ARRAY ARRAY['anon','authenticated'] LOOP
  IF has_function_privilege(r,'public.reality_admit_verified_shift_commit_triage_v1(text,text,text,text,text)','EXECUTE')
   OR has_function_privilege(r,'public.reality_record_verified_shift_commit_triage_v1(text,text,text,text)','EXECUTE')
  THEN RAISE EXCEPTION 'browser role may claim or settle commit triage'; END IF;
 END LOOP;
END $permissions$;
SET LOCAL ROLE service_role;
DO $proof$ DECLARE
 source_ref text:='https://github.com/maloney2323/Reality/issues/19999'; shift_id uuid:='00000000-0000-4000-8000-000000000003';
 sha text:=repeat('a',40); body text:='sha256:'||repeat('b',64); content text:='sha256:'||repeat('c',64);
 source_proof text; out jsonb; work_id text;
BEGIN
 SELECT t.proof_sha256 INTO source_proof FROM reality_internal.governed_employee_shift_steps_v1 t;
 out:=public.reality_admit_verified_shift_commit_triage_v1(source_ref,'sha256:'||repeat('f',64),sha,body,content);
 IF out->>'status' IS DISTINCT FROM 'NO_CURRENT_FROZEN_COMMIT_TRIAGE_SOURCE_TO_ADMIT' THEN
  RAISE EXCEPTION 'unverified static receipt opened work'; END IF;
 out:=public.reality_admit_verified_shift_commit_triage_v1(source_ref||'1',source_proof,sha,body,content);
 IF out->>'original_job_admitted' IS DISTINCT FROM 'false' THEN
  RAISE EXCEPTION 'foreign issue borrowed warrant'; END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED';
 out:=public.reality_admit_verified_shift_commit_triage_v1(source_ref,source_proof,sha,body,content);
 IF out->>'original_job_admitted' IS DISTINCT FROM 'false' THEN
  RAISE EXCEPTION 'revoked warrant admitted commit triage'; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.riley_commit_reference_triage_originals_v1)
 THEN RAISE EXCEPTION 'unqualified context wrote an original'; END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE';
 out:=public.reality_admit_verified_shift_commit_triage_v1(source_ref,source_proof,sha,body,content);
 work_id:=out->>'original_work_id';
 IF coalesce(work_id,'')!~'^work:[a-f0-9]{32}$' OR out->>'shift_id' IS DISTINCT FROM shift_id::text
  OR out->>'original_job_completed' IS DISTINCT FROM 'false' OR out->>'installation_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'verified commit triage did not preserve exact uncompleted original'; END IF;
 out:=public.reality_admit_verified_shift_commit_triage_v1(source_ref,source_proof,sha,body,content);
 IF out->>'original_work_id' IS DISTINCT FROM work_id OR (SELECT count(*) FROM reality_internal.riley_commit_reference_triage_originals_v1)<>1
 THEN RAISE EXCEPTION 'duplicate delivery wrote another original'; END IF;
 BEGIN
  PERFORM public.reality_record_verified_shift_commit_triage_v1(work_id,sha,NULL,content);
  RAISE EXCEPTION 'missing independent receipt was accepted';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'COMMIT_TRIAGE_EXACT_CURRENT_EVIDENCE_REQUIRED' THEN RAISE; END IF; END;
 out:=public.reality_record_verified_shift_commit_triage_v1(work_id,sha,body,content);
 IF out->>'status' IS DISTINCT FROM 'EXACT_SHIFT_COMMIT_TRIAGE_PROVIDER_EVIDENCE_RECORDED'
  OR out->>'original_job_completed' IS DISTINCT FROM 'false' OR out->>'installation_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'evidence proof became execution or settlement'; END IF;
END $proof$;
ROLLBACK;
