\set ON_ERROR_STOP on
DO $role$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role NOLOGIN; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon NOLOGIN; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated NOLOGIN; END IF;
END $role$;
CREATE SCHEMA reality_internal;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
CREATE TABLE reality_internal.governed_employee_shifts_v1(shift_id uuid primary key,owner_id uuid,plan_fingerprint text,status text,authorized_at timestamptz,closed_at timestamptz,planned_start_at timestamptz,planned_end_at timestamptz);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(shift_id uuid primary key,owner_id uuid,plan_fingerprint text,state text,mode text,source_scope jsonb);
CREATE TABLE reality_internal.governed_employee_shift_steps_v1(shift_id uuid,step_index int,state text,source_status text,source_ref text,proof jsonb,proof_sha256 text,primary key(shift_id,step_index));
CREATE TABLE reality_internal.riley_pr_review_originals_v1(shift_id uuid,owner_id uuid,original_work_id text unique,source_ref text,source_proof_sha256 text,
 claim_id uuid default gen_random_uuid(),phase text default 'CLAIMED',attempts int default 0,preflight_recovery_count int default 0,source_head_sha text,model_response_id text,review_body text,review_digest text,provider_comment_id bigint,provider_comment_url text,settlement_receipt_id uuid,independent_provider_digest text,updated_at timestamptz default clock_timestamp(),primary key(shift_id,source_ref));
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
CREATE FUNCTION public.reality_claim_authorized_riley_pr_review_v1() RETURNS jsonb LANGUAGE sql AS $$ select '{}'::jsonb from reality_internal.governed_employee_shifts_v1 s limit 1 $$;
\ir ../supabase/migrations/20261119185000_pr_review_exact_original_warrant_v1.sql
INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','sha256:'||repeat('c',64),'RUNNING',now(),null,now()-interval '1 minute',now()+interval '7 hours');
INSERT INTO reality_internal.governed_employee_completion_warrants_v1
 SELECT shift_id,owner_id,plan_fingerprint,'ACTIVE','UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS',
 (SELECT jsonb_agg(jsonb_build_object('source_ref','https://github.com/maloney2323/Reality/pull/'||(100+i),'step_index',i)) FROM generate_series(2,5) i)
 FROM reality_internal.governed_employee_shifts_v1;
INSERT INTO reality_internal.governed_employee_shift_steps_v1
 SELECT shift_id,1,'SOURCE_CHECKED','READBACK_VERIFIED',null,'{}',null FROM reality_internal.governed_employee_shifts_v1;
INSERT INTO reality_internal.governed_employee_shift_steps_v1
 SELECT shift_id,i,'SOURCE_CHECKED','OPEN_PULL_REQUEST',source,proof,'sha256:'||encode(sha256(convert_to(proof::text,'UTF8')),'hex')
 FROM reality_internal.governed_employee_shifts_v1 CROSS JOIN generate_series(2,5) i
 CROSS JOIN LATERAL (SELECT 'https://github.com/maloney2323/Reality/pull/'||(100+i) source) x
 CROSS JOIN LATERAL(SELECT jsonb_build_object('kind','GITHUB_SOURCE_READBACK','source_url',source,'provider_status','OPEN_PULL_REQUEST','read_only',true,'production_changed',false,'provider_evidence',jsonb_build_object('kind','PULL_REQUEST_CHANGESET_OBSERVED','draft',false,'review_coverage','BOUNDED_CHANGED_FILES_READ','changed_file_count',1,'files',jsonb_build_array(jsonb_build_object('path','src/a.js')))) proof) p;
INSERT INTO reality_internal.riley_pr_review_originals_v1(shift_id,owner_id,original_work_id,source_ref,source_proof_sha256,phase,settlement_receipt_id)
 SELECT s.shift_id,s.owner_id,'work:'||left(encode(sha256(convert_to('reality:riley:pr-review-original-v1:'||s.owner_id::text||':'||s.shift_id::text||':'||t.source_ref||':'||t.proof_sha256,'UTF8')),'hex'),32),t.source_ref,t.proof_sha256,'SETTLED',gen_random_uuid()
 FROM reality_internal.governed_employee_shifts_v1 s JOIN reality_internal.governed_employee_shift_steps_v1 t USING(shift_id) WHERE t.step_index=2;
SET ROLE service_role;
DO $$ DECLARE r jsonb; BEGIN
 r:=public.reality_claim_authorized_riley_pr_review_v1();
 IF r->>'status' IS DISTINCT FROM 'EXACT_PR_REVIEW_ORIGINAL_INDEPENDENTLY_SETTLED' THEN RAISE EXCEPTION 'HISTORICAL_STARVATION_NOT_REPRODUCED'; END IF;
END $$;
RESET ROLE;
\ir ../sql/reality-final-loop-native-pr-admission-continuation-v1.sql
UPDATE reality_internal.governed_employee_shift_steps_v1 SET state='BLOCKED_PROVIDER' WHERE step_index=4;
SET ROLE service_role;
DO $$ DECLARE r jsonb; BEGIN
 r:=public.reality_claim_authorized_riley_pr_review_v1();
 IF r->>'status' IS DISTINCT FROM 'EXACT_OWNER_AUTHORIZED_PR_REVIEW_CLAIMED' OR r->>'source_ref' IS DISTINCT FROM 'https://github.com/maloney2323/Reality/pull/103' THEN RAISE EXCEPTION 'NEXT_INDEPENDENT_SOURCE_NOT_ADMITTED: %',r; END IF;
 IF (SELECT count(*) FROM reality_internal.riley_pr_review_originals_v1 WHERE phase='SETTLED')<>1 THEN RAISE EXCEPTION 'TERMINAL_HISTORY_CHANGED'; END IF;
END $$;
RESET ROLE;
UPDATE reality_internal.riley_pr_review_originals_v1 SET phase='PREPARED',model_response_id='resp_fixture',review_body='fixture' WHERE source_ref LIKE '%/103';
SET ROLE service_role;
DO $$ DECLARE r jsonb; BEGIN
 r:=public.reality_claim_authorized_riley_pr_review_v1();
 IF r->>'phase' IS DISTINCT FROM 'PREPARED' OR r->>'source_ref' IS DISTINCT FROM 'https://github.com/maloney2323/Reality/pull/103' OR (SELECT attempts FROM reality_internal.riley_pr_review_originals_v1 WHERE source_ref LIKE '%/103')<>1 THEN RAISE EXCEPTION 'PREPARED_ORIGINAL_NOT_PRESERVED'; END IF;
END $$;
RESET ROLE;
UPDATE reality_internal.riley_pr_review_originals_v1 SET phase='BLOCKED',attempts=6,preflight_recovery_count=1 WHERE source_ref LIKE '%/103';
SET ROLE service_role;
DO $$ DECLARE r jsonb; BEGIN
 r:=public.reality_claim_authorized_riley_pr_review_v1();
 IF r->>'status' IS DISTINCT FROM 'EXACT_OWNER_AUTHORIZED_PR_REVIEW_CLAIMED' OR r->>'source_ref' IS DISTINCT FROM 'https://github.com/maloney2323/Reality/pull/105' THEN RAISE EXCEPTION 'TERMINAL_BLOCKER_STARVED_SIBLING: %',r; END IF;
END $$;
RESET ROLE;
UPDATE reality_internal.governed_employee_completion_warrants_v1 SET mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS';
SET ROLE service_role;
DO $$ DECLARE r jsonb; BEGIN
 r:=public.reality_claim_authorized_riley_pr_review_v1();
 IF r->>'status' IS DISTINCT FROM 'NO_SOURCE_CHECKED_OWNER_AUTHORIZED_PR_REVIEW' THEN RAISE EXCEPTION 'MAINTENANCE_WARRANT_BYPASSED'; END IF;
 IF (SELECT count(*) FROM reality_internal.riley_pr_review_originals_v1)<>3 THEN RAISE EXCEPTION 'DUPLICATE_ORIGINAL'; END IF;
END $$;
RESET ROLE;
