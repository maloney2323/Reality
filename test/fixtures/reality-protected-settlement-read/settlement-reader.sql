BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'ISOLATE_REQUIRED'; END IF;
END $guard$;
-- Source configuration is controlled separately from the verifier. A locator
-- never confers a grant, and may designate only a previously observed receipt.
CREATE TABLE reality_internal.isolate_exact_settlement_evidence_locator_v1(
 source_grant_id uuid PRIMARY KEY REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id),
 target_claim_sha256 text NOT NULL CHECK(target_claim_sha256~'^sha256:[0-9a-f]{64}$'),
 source_ref text NOT NULL,
 original_work_id text NOT NULL CHECK(original_work_id~'^work:[0-9a-f]{32}$'),
 installed_commit_sha text NOT NULL CHECK(installed_commit_sha~'^[0-9a-f]{40}$'),
 settlement_receipt_id uuid NOT NULL,
 expires_at timestamptz NOT NULL, revoked_at timestamptz
);
ALTER TABLE reality_internal.isolate_exact_settlement_evidence_locator_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_exact_settlement_evidence_locator_v1 FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION public.reality_read_exact_work_settlement_evidence_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $read$
DECLARE a jsonb; e reality_internal.isolate_exact_settlement_evidence_locator_v1%ROWTYPE;
 f reality_internal.governed_original_independent_final_receipts_v1%ROWTYPE;
BEGIN
 -- Delegates all caller, consent, revision and revocation checks to the
 -- installed scoped Ledger endpoint, never the privileged legacy RPC.
 a:=public.reality_exact_work_verifier_ledger_v1(p_capability,p_owner,p_target,p_receipt,'allowance','{}');
 IF a->>'source_system' IS DISTINCT FROM 'reality-independent-work-review'
 OR coalesce(a->>'source_grant_id','')!~'^[0-9a-f-]{36}$'
 OR a->>'target_receipt_sha256' IS DISTINCT FROM p_receipt THEN RETURN NULL; END IF;
 SELECT * INTO e FROM reality_internal.isolate_exact_settlement_evidence_locator_v1 s
 WHERE s.source_grant_id::text=a->>'source_grant_id'
 AND s.target_claim_sha256=a->>'target_claim_sha256' AND s.source_ref=a->>'source_ref'
 AND s.revoked_at IS NULL AND s.expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO f FROM reality_internal.governed_original_independent_final_receipts_v1 r
 WHERE (r.owner_id,r.original_work_id,r.installed_commit_sha,r.receipt_id)=
  (p_owner,e.original_work_id,e.installed_commit_sha,e.settlement_receipt_id)
  AND r.production_changed=false AND r.recorded_at<=clock_timestamp()
 FOR SHARE;
 IF NOT FOUND THEN
  RETURN jsonb_build_object('status','SOURCE_INCONCLUSIVE','read_only',true,'execution_authorized',false);
 END IF;
 RETURN jsonb_build_object('status','EXACT_INDEPENDENT_SETTLEMENT_EVIDENCE_READ',
  'source_grant_id',e.source_grant_id,'target_receipt_sha256',p_receipt,
  'target_claim_sha256',e.target_claim_sha256,'original_work_id',f.original_work_id,
  'installed_commit_sha',f.installed_commit_sha,'receipt_id',f.receipt_id,
  'receipt_digest',f.final_evidence_sha256,'observed_outcome',f.outcome,
  'recorded_at',f.recorded_at,'read_only',true,'execution_authorized',false);
END $read$;
REVOKE ALL ON FUNCTION public.reality_read_exact_work_settlement_evidence_v1(text,uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_work_settlement_evidence_v1(text,uuid,uuid,text) TO authenticated;
COMMIT;
