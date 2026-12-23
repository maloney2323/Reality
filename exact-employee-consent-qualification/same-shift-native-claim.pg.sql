\set ON_ERROR_STOP on
CREATE SCHEMA reality_internal;
CREATE ROLE anon;
CREATE ROLE authenticated;
CREATE ROLE service_role;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
CREATE TABLE reality_internal.governed_employee_shifts_v1 (
 shift_id uuid PRIMARY KEY,owner_id uuid,plan_fingerprint text,status text,planned_start_at timestamptz,
 planned_end_at timestamptz,authorized_at timestamptz,closed_at timestamptz);
CREATE TABLE reality_internal.governed_employee_shift_steps_v1 (
 shift_id uuid,step_index int,source_ref text,proof_sha256 text,state text,source_status text,proof jsonb);
CREATE TABLE public.universe_events (
 event_id uuid PRIMARY KEY,entity_type text,epistemic_status text,payload jsonb,provenance jsonb);
CREATE TABLE reality_internal.genuine_capability_queue_v1 (
 trigger_id uuid PRIMARY KEY,original_work_id text,original_work_event_id uuid,owner_id uuid,conversation_id uuid,
 goal_transition_event_id uuid,gap_event_id uuid,phase text,claim_id uuid,source_ref text);
CREATE TABLE reality_internal.goal_publication_epochs(user_id uuid,conversation_id uuid,last_transition_event_id uuid);
CREATE TABLE reality_internal.genuine_independent_final_receipts_v1(owner_id uuid,original_work_id text);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1 (
 shift_id uuid PRIMARY KEY,owner_id uuid,plan_fingerprint text,state text,source_scope jsonb,settled_at timestamptz);
CREATE TABLE reality_internal.governed_employee_original_claims_v1 (
 shift_id uuid,owner_id uuid,original_work_id text PRIMARY KEY,trigger_id uuid,source_event_id uuid,
 source_ref text,source_proof_sha256 text,claim_id uuid,claim_expires_at timestamptz,phase text DEFAULT 'CLAIMED');
\ir installed-shift-claim-and-wake.sql
\ir ../sql/reality-isolate-exact-current-shift-claim-fence-v1.sql
REVOKE ALL ON FUNCTION public.reality_claim_exact_shift_original_v1(uuid,text,uuid), public.reality_read_shift_capability_wake_v1(uuid,text,uuid)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_exact_shift_original_v1(uuid,text,uuid),public.reality_read_shift_capability_wake_v1(uuid,text,uuid) TO service_role;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,UPDATE,INSERT ON ALL TABLES IN SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT ON public.universe_events TO service_role;

BEGIN;
SET LOCAL ROLE service_role;
DO $proof$
DECLARE owner uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); s2 uuid:=gen_random_uuid(); t uuid:=gen_random_uuid();
 work text:='work:'||repeat('8',32); source text:='https://github.com/maloney2323/Reality/issues/188';
 original uuid:=gen_random_uuid(); gap uuid:=gen_random_uuid(); goal uuid:=gen_random_uuid(); convo uuid:=gen_random_uuid();
 now_at timestamptz:=clock_timestamp(); proof jsonb; f text; app jsonb; second jsonb;
BEGIN
 IF public.reality_claim_exact_shift_original_v1(s,work,t)->>'status' IS DISTINCT FROM 'EXACT_SHIFT_JOB_CLAIM_DENIED' THEN
  RAISE EXCEPTION 'An observation cannot create a shift'; END IF;
 f:='sha256:'||repeat('4',64);
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES
 (s,owner,f,'AWAITING_EXACT_ORIGINAL_WORK',now_at-interval '1 minute',now_at+interval '1 minute',NULL,NULL),
 (s2,owner,f,'AWAITING_EXACT_ORIGINAL_WORK',now_at-interval '1 minute',now_at+interval '15 minutes',now_at,NULL);
 proof:=jsonb_build_object('kind','GITHUB_SOURCE_READBACK','source_url',source,'provider_status','OPEN_ISSUE',
  'provider_checked',true,'read_only',true,'production_changed',false);
 INSERT INTO reality_internal.governed_employee_shift_steps_v1 VALUES
 (s,2,source,'sha256:'||encode(sha256(convert_to(proof::text,'UTF8')),'hex'),'SOURCE_CHECKED','OPEN_ISSUE',proof),
 (s2,2,source,'sha256:'||encode(sha256(convert_to(proof::text,'UTF8')),'hex'),'SOURCE_CHECKED','OPEN_ISSUE',proof);
 INSERT INTO reality_internal.genuine_capability_queue_v1 VALUES
 (t,work,original,owner,convo,goal,gap,'PENDING_FROZEN_REPRODUCTION',NULL,source);
 INSERT INTO reality_internal.goal_publication_epochs VALUES(owner,convo,goal);
 INSERT INTO public.universe_events VALUES
 (original,'reality_original_source_backed_repair_work','VERIFIED',
  jsonb_build_object('owner_id',owner,'owner_authorized_investigation',true,'owner_authorized_installation',false,
   'issue_number','188','original_job_completed',false,'production_changed',false,'original_work_id',work),
  jsonb_build_object('principal_id',owner,'conversation_id',convo)),
 (gap,'gap','VERIFIED','{}','{}');
 IF public.reality_claim_exact_shift_original_v1(s,work,t)->>'status' IS DISTINCT FROM 'EXACT_SHIFT_JOB_CLAIM_DENIED' THEN
  RAISE EXCEPTION 'Unsigned shift admitted the original'; END IF;
 UPDATE reality_internal.governed_employee_shifts_v1 SET authorized_at=now_at WHERE shift_id=s;
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES
  (s,owner,f,'REVOKED',jsonb_build_array(jsonb_build_object('step_index',2,'source_ref',source)),NULL);
 IF public.reality_claim_exact_shift_original_v1(s,work,t)->>'status' IS DISTINCT FROM 'EXACT_SHIFT_JOB_CLAIM_DENIED' THEN
  RAISE EXCEPTION 'Revoked completion warrant admitted the original'; END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE' WHERE shift_id=s;
 UPDATE reality_internal.genuine_capability_queue_v1 SET source_ref=source||'1' WHERE trigger_id=t;
 IF public.reality_claim_exact_shift_original_v1(s,work,t)->>'status' IS DISTINCT FROM 'EXACT_SHIFT_JOB_CLAIM_DENIED' THEN
  RAISE EXCEPTION 'An unrelated observation admitted the original'; END IF;
 UPDATE reality_internal.genuine_capability_queue_v1 SET source_ref=source WHERE trigger_id=t;
 app:=public.reality_claim_exact_shift_original_v1(s,work,t);
 IF app->>'status' IS DISTINCT FROM 'EXACT_EXISTING_SHIFT_ORIGINAL_CLAIMED'
 OR app->>'shift_id' IS DISTINCT FROM s::text OR app->>'original_work_id' IS DISTINCT FROM work
 OR (app->>'claim_expires_at')::timestamptz IS DISTINCT FROM now_at+interval '1 minute'
 OR app->'original_execution_completed' IS DISTINCT FROM 'false'::jsonb
 OR app->'owner_installation_authorized' IS DISTINCT FROM 'false'::jsonb THEN
  RAISE EXCEPTION 'Current authorized claim was not confined: %',app; END IF;
 second:=public.reality_claim_exact_shift_original_v1(s,work,t);
 IF second->>'status' IS DISTINCT FROM 'ORIGINAL_ALREADY_CLAIMED_NO_AUTOMATIC_REPLAY'
 OR public.reality_claim_exact_shift_original_v1(s2,work,t)->>'status' IS DISTINCT FROM 'EXACT_SHIFT_JOB_CLAIM_DENIED'
 OR (SELECT count(*) FROM reality_internal.governed_employee_original_claims_v1)<>1 THEN
  RAISE EXCEPTION 'Duplicate or foreign shift rebound the claim'; END IF;
 UPDATE reality_internal.governed_employee_shifts_v1 SET planned_end_at=clock_timestamp()-interval '1 second' WHERE shift_id=s;
 IF public.reality_claim_exact_shift_original_v1(s,work,t)->>'status' IS DISTINCT FROM 'EXACT_SHIFT_JOB_CLAIM_DENIED' THEN
  RAISE EXCEPTION 'Expired shift replayed the original'; END IF;
 RAISE NOTICE 'PASS native same-shift original claim: signed existing authority, scope, bounded lease, revoke and no replay';
END $proof$;
ROLLBACK;
