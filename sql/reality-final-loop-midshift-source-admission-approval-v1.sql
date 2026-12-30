-- Candidate: extend the existing authenticated release approval, not the
-- completion warrant. No new table, scheduler, execution path or broad grant.
BEGIN;
CREATE OR REPLACE FUNCTION public.reality_owner_approve_governed_signed_worker_release_v1(
 p_request_id uuid,p_proposal_fingerprint text,p_authority_intent text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
 SET search_path='' AS $fn$
DECLARE rec record; receipt text; now_at timestamptz :=
 pg_catalog.clock_timestamp();
BEGIN
 IF auth.jwt()->>'role' IS DISTINCT FROM 'authenticated'
    OR auth.uid() IS NULL
    OR p_proposal_fingerprint !~ '^sha256:[a-f0-9]{64}$' THEN
  RAISE EXCEPTION 'SIGNED_RELEASE_AUTHENTICATED_OWNER_REQUIRED';
 END IF;
 SELECT * INTO rec
 FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND owner_id=auth.uid()
   AND proposal_fingerprint=p_proposal_fingerprint
   AND state='PREPARED' AND expires_at>now_at
   AND CASE WHEN runtime_scope ? 'additional_source_authority' OR runtime_scope ? 'additional_source_authority_minutes'
    THEN capability_key='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL'
      AND coalesce((runtime_scope->>'additional_source_authority'='EXACT_SOURCE_ADMISSION_ONLY' AND runtime_scope->>'additional_source_authority_minutes'='480'),false)
      AND p_authority_intent='APPROVE_EXACT_SOURCE_ADMISSION_RELEASE'
    ELSE p_authority_intent='APPROVE_EXACT_RELEASE' END
   AND EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1 s
    WHERE s.shift_id=governed_worker_release_approvals_v1.shift_id AND s.owner_id=auth.uid()
      AND s.plan_fingerprint=governed_worker_release_approvals_v1.runtime_scope->>'plan_fingerprint'
      AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL AND s.planned_start_at<=now_at AND s.planned_end_at>now_at)
   FOR UPDATE;
 IF NOT FOUND THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','SIGNED_RELEASE_EXACT_OWNER_PACKET_NOT_APPROVABLE',
   'owner_approval_granted',false);
 END IF;
 receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.concat_ws('|','APPROVED',p_request_id::text,
   rec.proposal_fingerprint,rec.owner_id::text,now_at::text),'UTF8')),'hex');
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET state='APPROVED_ONCE',approved_at=now_at,
  approval_receipt_sha256=receipt
 WHERE request_id=rec.request_id AND state='PREPARED';
 RETURN pg_catalog.jsonb_build_object(
  'status','EXACT_PREVIEW_RELEASE_OWNER_APPROVED',
  'owner_id',rec.owner_id,'shift_id',rec.shift_id,
  'release_sha',rec.release_sha,'release_ref',rec.release_ref,
  'scheduled_alias',rec.scheduled_alias,
  'capability_key',rec.capability_key,'receipt_sha256',receipt,
  'approved_at',now_at,'runtime_scope',rec.runtime_scope,'target_environment','CANONICAL_BENCHMARK_PREVIEW',
  'production_change_permitted',false,'release_changed',false);
END $fn$;
CREATE OR REPLACE FUNCTION public.reality_owner_approve_governed_signed_worker_release_v1(
 p_request_id uuid,p_proposal_fingerprint text
) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $fn$
 SELECT public.reality_owner_approve_governed_signed_worker_release_v1(p_request_id,p_proposal_fingerprint,'APPROVE_EXACT_RELEASE')
$fn$;
REVOKE ALL ON FUNCTION public.reality_owner_approve_governed_signed_worker_release_v1(uuid,text,text),public.reality_owner_approve_governed_signed_worker_release_v1(uuid,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.reality_owner_approve_governed_signed_worker_release_v1(uuid,text,text),public.reality_owner_approve_governed_signed_worker_release_v1(uuid,text) TO authenticated;
COMMIT;
