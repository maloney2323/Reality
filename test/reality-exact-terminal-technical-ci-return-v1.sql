
BEGIN;
DO $roles$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role;END IF;
END $roles$;
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.final_loop_resume_events_v1(
 event_id uuid,owner_id uuid,shift_id uuid,original_work_id text,source_ref text,continuity_head_sha256 text,continuity_revision bigint,
 governed_wake_worker_run_id uuid,signal_kind text,signal_next_action text,state text,source_receipt_sha256 text,previous_receipt_sha256 text);
CREATE TABLE reality_internal.final_loop_transition_receipts_v1(
 receipt_id uuid,owner_id uuid,shift_id uuid,original_work_id text,source_ref text,worker_run_id uuid,
 continuity_head_sha256 text,expected_revision bigint,decision text,reason_code text,continuity_root_id uuid);
CREATE TABLE public.universe_events(
 event_id uuid,continuity_root_id uuid,event_kind text,entity_type text,epistemic_status text,worldline_id uuid,parent_event_id uuid,
 lineage_hash text,content_hash text,provenance jsonb,payload jsonb,evidence_refs jsonb);
-- Container fixture for the existing canonicalizer, not a deployment proof
-- for the production Spine. The read RPC under test is used without changes.
CREATE FUNCTION public.reality_continuity_canonical_json_v1(jsonb) RETURNS text LANGUAGE sql IMMUTABLE AS $$ SELECT $1::text $$;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON public.universe_events TO service_role;
\ir ../sql/reality-exact-terminal-technical-ci-return-v1.sql
SET ROLE service_role;
DO $case$
DECLARE own uuid:=gen_random_uuid(); sid uuid:=gen_random_uuid(); root uuid:=gen_random_uuid(); world uuid:=gen_random_uuid();
 ev uuid:=gen_random_uuid(); run uuid:=gen_random_uuid(); result_event uuid:=gen_random_uuid(); checkpoint uuid:=gen_random_uuid();
 parent uuid:=gen_random_uuid(); old text:=repeat('a',64); head text:=repeat('b',64); review text:='sha256:'||repeat('d',64);
 prev text:='sha256:'||repeat('e',64); original text:='work:'||repeat('f',32); src text:='https://example.com/pull/4';
 payload jsonb; proof text; stored jsonb;
BEGIN
 INSERT INTO reality_internal.final_loop_resume_events_v1
 VALUES(ev,own,sid,original,src,'sha256:'||old,3,run,'VERIFIED_REVIEW_TECHNICAL_EVIDENCE','READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY',
  'SHADOW_OBSERVED',review,prev);
 INSERT INTO reality_internal.final_loop_transition_receipts_v1
 VALUES(checkpoint,own,sid,original,src,run,'sha256:'||old,3,'REFRESH','BLOCKER_ATTESTATION_PENDING',root);
 INSERT INTO public.universe_events(event_id,continuity_root_id,worldline_id,lineage_hash) VALUES(parent,root,world,old);
 payload:=jsonb_build_object('schema','reality-final-loop-terminal-technical-observation-v1',
  'owner_id',own,'shift_id',sid,'original_work_id',original,'source_ref',src,'review_receipt_sha256',review,
  'investigation_receipt_sha256',prev,'prior_revision',3,'prior_head_sha256','sha256:'||old,
  'next_action','INDEPENDENTLY_QUALIFY_BUSINESS_ORIGINAL_AND_CASE_SPECIFIC_RED')||
  '{"technical_evidence_only":true,"previous_attempt_budget_preserved":true,"new_attempt_authorized":false,
    "provider_outcome_verified":false,"original_business_red_verified":false,"original_job_completed":false,
    "execution_authorized":false,"installation_authorized":false,"replay_authorized":false,"production_changed":false}'::jsonb;
 proof:='sha256:'||encode(sha256(convert_to(payload::text,'UTF8')),'hex');
 INSERT INTO public.universe_events
 VALUES(result_event,root,'OBSERVATION','reality_final_loop_terminal_technical_observation_v1','OBSERVED',world,parent,head,
  substring(proof from 8),jsonb_build_object('source','SIGNED_TERMINAL_TECHNICAL_CI_READBACK','principal_id',own,'worker_run_id',run),
  payload,jsonb_build_array(proof,review));
 stored:=public.reality_read_exact_terminal_technical_ci_return_v1(ev,run,result_event,checkpoint,proof);
 IF stored->>'status' IS DISTINCT FROM 'EXACT_TERMINAL_TECHNICAL_CI_RETURN_INDEPENDENTLY_READ'
  OR stored->>'continuity_head_sha256' IS DISTINCT FROM 'sha256:'||head
  OR stored->'original_business_red_verified' IS DISTINCT FROM 'false'::jsonb
  OR stored->'original_job_completed' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'exact technical return missing: %',stored;END IF;
 IF public.reality_read_exact_terminal_technical_ci_return_v1(ev,run,parent,checkpoint,proof) IS NOT NULL
  OR public.reality_read_exact_terminal_technical_ci_return_v1(ev,gen_random_uuid(),result_event,checkpoint,proof) IS NOT NULL
  OR public.reality_read_exact_terminal_technical_ci_return_v1(ev,run,result_event,gen_random_uuid(),proof) IS NOT NULL
  OR public.reality_read_exact_terminal_technical_ci_return_v1(ev,run,result_event,checkpoint,prev) IS NOT NULL
 THEN RAISE EXCEPTION 'inexact terminal evidence returned';END IF;
 UPDATE public.universe_events u SET payload=u.payload||'{"original_business_red_verified":true}' WHERE event_id=result_event;
 IF public.reality_read_exact_terminal_technical_ci_return_v1(ev,run,result_event,checkpoint,proof) IS NOT NULL
 THEN RAISE EXCEPTION 'promoted or mutated technical evidence returned';END IF;
END $case$;
RESET ROLE;
SET ROLE authenticated;
DO $acl$ BEGIN
 PERFORM public.reality_read_exact_terminal_technical_ci_return_v1(NULL,NULL,NULL,NULL,NULL);
 RAISE EXCEPTION 'user-facing role can read canonical technical proof';
EXCEPTION WHEN insufficient_privilege THEN NULL;
END $acl$;
RESET ROLE;
ROLLBACK;
