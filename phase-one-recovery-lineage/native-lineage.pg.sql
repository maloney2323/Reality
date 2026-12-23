\set ON_ERROR_STOP on
CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE SCHEMA reality_internal;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
CREATE TABLE reality_internal.isolate_work_backlog_baseline_v1(
 owner_id uuid,source_inventory_sha256 text,manifest_sha256 text,finding_count int,opaque_members jsonb,captured_at timestamptz);
CREATE TABLE reality_internal.isolate_work_exact_archive_holds_v1(
 owner_id uuid,inventory_sha256 text,deployment_id text,approval_sha256 text,manifest_sha256 text,recorded_at timestamptz);
CREATE TABLE reality_internal.isolate_work_backlog_batch_consent_v1(
 owner_id uuid,inventory_sha256 text,deployment_id text,approval_receipt_sha256 text,manifest_sha256 text);
\ir resolve-parent.sql
DO $test$
DECLARE own uuid:=gen_random_uuid(); other uuid:=gen_random_uuid(); t timestamptz:=clock_timestamp();
 mark text:='sha256:'||repeat('1',64); i0 text:='sha256:'||repeat('2',64); i1 text:='sha256:'||repeat('3',64);
 m0 text:='sha256:'||repeat('4',64); m1 text:='sha256:'||repeat('5',64);
 original jsonb; changed jsonb; r jsonb;
BEGIN
 original:=jsonb_build_array(
  jsonb_build_array('candidate-a',mark,'internal','NEEDS_CURRENT_VALIDATION','2026-01-15T15:00:00Z'),
  jsonb_build_array('candidate-b',mark,'internal','HISTORICAL_REVALIDATION_REQUIRED','2026-04-14T15:00:00Z'),
  jsonb_build_array('completed-c',mark,'internal','SETTLED_NO_REPLAY','2026-04-14T15:00:00Z'),
  jsonb_build_array('obsolete-d',mark,'internal','SOURCE_NO_LONGER_CURRENT','2026-04-13T15:00:00Z'));
 changed:=jsonb_set(original,'{0,1}',to_jsonb('sha256:'||repeat('9',64)));
 INSERT INTO reality_internal.isolate_work_backlog_baseline_v1 VALUES(own,i0,m0,4,original,t-interval '1 minute'),(own,i1,m1,4,changed,t);
 INSERT INTO reality_internal.isolate_work_exact_archive_holds_v1 VALUES(own,i0,'dpl_Prior',mark,m0,t-interval '30 seconds');
 IF reality_internal.resolve_work_recovery_parent_v1(own,i1,m1,t) IS NOT NULL
 THEN RAISE EXCEPTION 'Unapproved prior hold treated as lineage'; END IF;
 INSERT INTO reality_internal.isolate_work_backlog_batch_consent_v1 VALUES(own,i0,'dpl_Prior',mark,m0);
 r:=reality_internal.resolve_work_recovery_parent_v1(own,i1,m1,t);
 IF r->>'status' IS DISTINCT FROM 'EXACT_RECOVERY_PARENT' OR r->'changed_revision_count' IS DISTINCT FROM '1'::jsonb
 OR r->>'parent_approval_sha256' IS DISTINCT FROM mark OR r->'prior_member_pins' IS DISTINCT FROM original
 OR r->'execution_authorized' IS DISTINCT FROM 'false'::jsonb OR r->'materiality_assessed' IS DISTINCT FROM 'false'::jsonb
 OR reality_internal.resolve_work_recovery_parent_v1(other,i1,m1,t) IS NOT NULL
 OR reality_internal.resolve_work_recovery_parent_v1(own,i1,m1,t-interval '1 second') IS NOT NULL
 OR has_function_privilege('authenticated','reality_internal.resolve_work_recovery_parent_v1(uuid,text,text,timestamptz)','execute')
 THEN RAISE EXCEPTION 'Exact lineage, semantics or scope check failed'; END IF;
 UPDATE reality_internal.isolate_work_backlog_baseline_v1 SET opaque_members=jsonb_set(changed,'{2,3}',to_jsonb('NEEDS_CURRENT_VALIDATION'::text)) WHERE source_inventory_sha256=i1;
 IF reality_internal.resolve_work_recovery_parent_v1(own,i1,m1,t)->>'status' IS DISTINCT FROM 'RECOVERY_PARENT_SCOPE_CONFLICT' THEN RAISE EXCEPTION 'Settled original reopened'; END IF;
 UPDATE reality_internal.isolate_work_backlog_baseline_v1 SET opaque_members=jsonb_set(changed,'{0,0}',to_jsonb('substituted identity'::text)) WHERE source_inventory_sha256=i1;
 IF reality_internal.resolve_work_recovery_parent_v1(own,i1,m1,t) IS NOT NULL THEN RAISE EXCEPTION 'Unrelated finding replaced an original'; END IF;
END $test$;
