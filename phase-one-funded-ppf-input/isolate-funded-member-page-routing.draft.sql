-- PASSIVE PATCH: only align funded claim member routing with the installed
-- collective PPF packet. No new authority, work publication, or model call.
BEGIN;
DO $patch$
DECLARE f regprocedure:='public.reality_claim_funded_work_member_continuation_v1(uuid,text,text,text,text,uuid,text)'::regprocedure;
 original text; patched text;
 before_clause constant text:=$old$
 -- Native archive order is the same order used to construct checked
 -- collective evidence pages. No model text becomes a read locator.
 SELECT 'evidence_'||(((q.ord-1)/16)+1)::text INTO page_id
 FROM reality_internal.isolate_work_exact_archive_receipt_v1 ar
 CROSS JOIN LATERAL jsonb_array_elements(ar.archived_members) WITH ORDINALITY q(x,ord)
 WHERE (ar.owner_id,ar.inventory_sha256,ar.deployment_id,ar.approval_receipt_sha256)=(p_owner,p_inventory,p_deployment,p_approval)
 AND q.x->>'disposition' IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
 AND ('sha256:'||encode(sha256(convert_to(q.x->>'source_identity','UTF8')),'hex'))=m->>'member_sha256';
$old$;
 after_clause constant text:=$new$
 -- Match buildCollectiveWorkInquiryPacket: filter to unresolved members
 -- first, then map rank to a balanced eight-page slice. Historical rows
 -- retain their archival ordinal but neither consume a slot nor wake.
 WITH unresolved AS (
  SELECT q.x,row_number() OVER (ORDER BY q.ord) n,count(*) OVER () total
  FROM reality_internal.isolate_work_exact_archive_receipt_v1 ar
  CROSS JOIN LATERAL jsonb_array_elements(ar.archived_members) WITH ORDINALITY q(x,ord)
  WHERE (ar.owner_id,ar.inventory_sha256,ar.deployment_id,ar.approval_receipt_sha256)=(p_owner,p_inventory,p_deployment,p_approval)
  AND q.x->>'disposition' IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
 ), exact_member AS (
  SELECT u.n,u.total FROM unresolved u
  WHERE ('sha256:'||encode(sha256(convert_to(u.x->>'source_identity','UTF8')),'hex'))=m->>'member_sha256'
 )
 SELECT CASE WHEN count(*)=1 AND max(total) BETWEEN 1 AND 128
   THEN 'evidence_'||((8*max(n)+max(total)-1)/max(total))::text END
 INTO page_id FROM exact_member;
$new$;
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR EXISTS(SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1
  WHERE revoked_at IS NULL AND expires_at>clock_timestamp()) THEN
  RAISE EXCEPTION 'ISOLATE_MEMBER_ROUTING_PASSIVE_INSTALL_REQUIRED';
 END IF;
 original:=pg_get_functiondef(f);
 IF encode(sha256(convert_to(original,'UTF8')),'hex') IS DISTINCT FROM
  '96bf2f918956775ca41f96bcc41ae05b48627fac1efa1bda9af376bd7a0ad44c'
 OR (length(original)-length(replace(original,before_clause,'')))/length(before_clause)<>1 THEN
  RAISE EXCEPTION 'FUNDED_CLAIM_SOURCE_DRIFT';
 END IF;
 patched:=replace(original,before_clause,after_clause);
 EXECUTE patched;
END $patch$;
COMMIT;
