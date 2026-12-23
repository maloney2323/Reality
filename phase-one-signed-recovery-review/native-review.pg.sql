\set ON_ERROR_STOP on
CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE SCHEMA reality_internal;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
CREATE TABLE reality_internal.isolate_work_archive_identity_receipt_v1(
 owner_id uuid,inventory_sha256 text,deployment_id text,approval_sha256 text,receipt_sha256 text,signed_response jsonb);
CREATE TABLE reality_internal.isolate_work_exact_archive_holds_v1(
 owner_id uuid,inventory_sha256 text,deployment_id text,approval_sha256 text,manifest_sha256 text,
 revalidation_scope_draft jsonb,recorded_at timestamptz);
CREATE TABLE reality_internal.isolate_work_backlog_batch_consent_v1(
 owner_id uuid,inventory_sha256 text,deployment_id text,approval_receipt_sha256 text,manifest_sha256 text,revoked_at timestamptz);
CREATE TABLE reality_internal.isolate_work_backlog_baseline_v1(
 owner_id uuid,source_inventory_sha256 text,manifest_sha256 text,finding_count int,opaque_members jsonb,captured_at timestamptz);
\i /tmp/scope-gate-core.sql
DO $test$
DECLARE own uuid:=gen_random_uuid(); foreign_own uuid:=gen_random_uuid(); t timestamptz:=clock_timestamp();
 orig jsonb:='[["a","1","src","NEEDS_CURRENT_VALIDATION","t"],["b","2","src","NEEDS_CURRENT_VALIDATION","t"],["c","3","src","SETTLED_NO_REPLAY","t"]]';
 revised jsonb; r jsonb;
BEGIN
 IF reality_internal.read_exact_signed_work_recovery_review_v1(own,'old','old-manifest')->>'status' IS DISTINCT FROM 'NO_SIGNED_RECOVERY'
 THEN RAISE EXCEPTION 'baseline behavior broken'; END IF;
 INSERT INTO reality_internal.isolate_work_backlog_baseline_v1 VALUES
 (own,'old','old-manifest',3,orig,t-interval '2 minutes');
 INSERT INTO reality_internal.isolate_work_exact_archive_holds_v1 VALUES
 (own,'old','dpl_original','old-approval','old-manifest','{"identity_receipt_sha256":"receipt","member_hashes":["a"]}',t-interval '1 minute');
 INSERT INTO reality_internal.isolate_work_archive_identity_receipt_v1 VALUES
 (own,'old','dpl_original','old-approval','receipt','{"payload":{"changed_ids":["a"]}}');
 INSERT INTO reality_internal.isolate_work_backlog_batch_consent_v1 VALUES
 (own,'old','dpl_original','old-approval','old-manifest',NULL);
 IF reality_internal.read_exact_signed_work_recovery_review_v1(own,'new','new-manifest') IS NOT NULL
  OR reality_internal.read_exact_signed_work_recovery_review_v1(own,'old','old-manifest') IS NOT NULL
 THEN RAISE EXCEPTION 'missing or stale candidate could reach approval'; END IF;
 revised:=jsonb_set(orig,'{0,1}','"9"');
 INSERT INTO reality_internal.isolate_work_backlog_baseline_v1 VALUES(own,'new','new-manifest',3,revised,t);
 r:=reality_internal.read_exact_signed_work_recovery_review_v1(own,'new','new-manifest');
 IF r->>'status' IS DISTINCT FROM 'EXACT_SIGNED_RECOVERY_REVIEW'
 OR r->>'identity_receipt_sha256' IS DISTINCT FROM 'receipt' OR r->'changed_count' IS DISTINCT FROM '1'::jsonb
 OR r->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 OR reality_internal.read_exact_signed_work_recovery_review_v1(foreign_own,'new','new-manifest')->>'status' IS DISTINCT FROM 'NO_SIGNED_RECOVERY'
 THEN RAISE EXCEPTION 'exact signed case did not bind'; END IF;
 UPDATE reality_internal.isolate_work_backlog_baseline_v1 SET opaque_members=jsonb_set(revised,'{2,1}','"4"') WHERE source_inventory_sha256='new';
 IF reality_internal.read_exact_signed_work_recovery_review_v1(own,'new','new-manifest') IS NOT NULL
 THEN RAISE EXCEPTION 'unsigned additional change slipped in'; END IF;
 UPDATE reality_internal.isolate_work_backlog_baseline_v1 SET opaque_members=revised WHERE source_inventory_sha256='new';
 UPDATE reality_internal.isolate_work_backlog_batch_consent_v1 SET revoked_at=t WHERE owner_id=own;
 IF reality_internal.read_exact_signed_work_recovery_review_v1(own,'new','new-manifest') IS NOT NULL
 THEN RAISE EXCEPTION 'revoked lineage could open a review'; END IF;
 IF has_function_privilege('service_role','reality_internal.read_exact_signed_work_recovery_review_v1(uuid,text,text)','execute')
 THEN RAISE EXCEPTION 'private verifier granted directly'; END IF;
END $test$;
