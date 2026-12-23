-- Include after the existing shared standing/cognition suite, before rollback.
-- Minimal pre-existing Ledger row types for the migration definitions below.
-- This fixture does not exercise original-job admission or installation.
CREATE TABLE public.universe_events(event_id uuid PRIMARY KEY, payload jsonb);
CREATE TABLE reality_internal.goal_publication_epochs(user_id uuid, conversation_id uuid);
\ir ../supabase/migrations/20261101_genuine_capability_queue_v1.sql
\ir ../supabase/migrations/20261101_genuine_exact_owner_preview_approval_v1.sql
\ir ../supabase/migrations/20261101_genuine_approval_service_privileges_v1.sql
-- Existing approval projection field from 20261101_genuine_installer_reservation_v1.sql.
-- Do not install or invoke the installer RPCs in this scope.
ALTER TABLE reality_internal.genuine_preview_install_approvals_v1 ADD COLUMN install_branch text;
\ir ../supabase/migrations/20261102_genuine_signed_model_correction_candidate_supersession_v1.sql
\ir ../sql/reality-ppf-isolate-owner-feed-relations-v1.sql
-- Replace the synthetic feed only within this disposable fixture.
DROP FUNCTION public.reality_read_owner_capability_gap_feed_v1(uuid);
\ir ../sql/reality-ppf-isolate-owner-evidence-feed.sql
DO $acl$ BEGIN
 IF has_function_privilege('anon','public.reality_read_owner_capability_gap_feed_v1(uuid)','EXECUTE')
 OR has_function_privilege('authenticated','public.reality_read_owner_capability_gap_feed_v1(uuid)','EXECUTE')
 OR NOT has_function_privilege('service_role','public.reality_read_owner_capability_gap_feed_v1(uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'actual owner feed ACL mismatch'; END IF;
END $acl$;
INSERT INTO reality_internal.capability_discovery_audit_sightings_v1(owner_id,fingerprint,kind,evidence_url)
VALUES ('55000111-0000-4000-8000-000000000001',repeat('f',64),'REPEATED_CI_FAILURE',
 'https://github.com/maloney2323/Reality/actions/runs/88');
SET LOCAL ROLE service_role;
DO $actual$
DECLARE
 owner uuid:='55000111-0000-4000-8000-000000000001';
 claim uuid; fp text; item jsonb; r jsonb; spec jsonb; scope jsonb;
BEGIN
 r:=public.reality_read_owner_capability_gap_feed_v1(owner);
 IF r->>'status' IS DISTINCT FROM 'OWNER_GAP_INTAKE_RECONCILED'
 OR r#>>'{counts,provider_failures_to_investigate}' IS DISTINCT FROM '1'
 THEN RAISE EXCEPTION 'actual feed omitted exact recorded evidence'; END IF;
 item:=r->'items'->0;
 IF item->>'executable_job' IS DISTINCT FROM 'false'
 OR item->>'verified_missing_capability' IS DISTINCT FROM 'false'
 OR item->>'installation_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'actual feed elevated evidence into authority'; END IF;
 r:=public.reality_read_owner_capability_gap_feed_v1('55000111-0000-4000-8000-000000000002');
 IF r->'items' IS DISTINCT FROM '[]'::jsonb THEN RAISE EXCEPTION 'actual feed crossed owners'; END IF;
 PERFORM public.reality_set_owner_routine_delegation_v1(owner,true);
 fp:=encode(sha256(convert_to(item::text,'UTF8')),'hex');
 -- Only bootstrap an already-admitted triage row; no deployed producer is proved.
 INSERT INTO reality_internal.owner_capability_employee_schedule_v1(
  owner_id,capability_key,evidence_fingerprint,source_title,source_url,priority,capability_kind)
 VALUES(owner,item->>'key',fp,item->>'title',item->>'source_url',3,item->>'kind')
 RETURNING claim_id INTO claim;
 scope:=jsonb_build_object('owner_id',owner,'claim_id',claim,'evidence_fingerprint',fp);
 spec:=jsonb_build_object('p_owner_id',owner,'p_claim_id',claim,'p_evidence_fingerprint',fp,
  'p_function_id','fixture_investigator','p_employee','Investigator',
  'p_reviewer_function_id','fixture_reader','p_reviewer','Reviewer',
  'p_rationale','Recorded source merits independent investigation.',
  'p_scope','Use only the exact recorded owner source observation.',
  'p_test_requirement','Look for independent evidence of the cause of failure.',
  'p_limitations','A CI event cannot prove a capability gap.',
  'p_estimate_low',30,'p_estimate_high',60,'p_model_response_id','resp_hosted_feed_fixture');
 r:=public.reality_exact_standing_schedule_intent_v1('stage',scope||jsonb_build_object('proposal',spec));
 IF r->>'status' IS DISTINCT FROM 'EXACT_STANDING_SCHEDULE_INTENT_STAGED'
 THEN RAISE EXCEPTION 'writer could not stage real feed basis: %',r; END IF;
 r:=public.reality_exact_standing_schedule_intent_v1('commit',scope||jsonb_build_object('intent_id',r->>'intent_id'));
 IF r->>'status' IS DISTINCT FROM 'EXACT_STANDING_SCHEDULE_COMMITTED'
 THEN RAISE EXCEPTION 'writer could not commit real feed basis: %',r; END IF;
 r:=public.reality_prepare_exact_standing_capability_inquiry_v1(owner,claim,fp);
 IF r->>'status' IS DISTINCT FROM 'EXACT_STANDING_INQUIRY_DELIVERY_READY'
 THEN RAISE EXCEPTION 'exact notice not found: %',r; END IF;
 r:=public.reality_exact_standing_capability_inquiry_v1('claim',
  r||jsonb_build_object('worker_lease_id','55000111-0000-4000-8000-000000000003'));
 IF r->>'status' IS DISTINCT FROM 'OWNER_SCHEDULED_CAPABILITY_INQUIRY_LEASED'
 OR r->'source_observation' IS DISTINCT FROM item
 THEN RAISE EXCEPTION 'broker did not read the exact production feed evidence: %',r; END IF;
END $actual$;
RESET ROLE;
