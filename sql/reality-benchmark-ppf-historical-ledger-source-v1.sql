-- Definition only. Apply only to the designated Benchmark, not the isolate.
-- Exact pins are installed separately after independent source/scope review.
CREATE TABLE IF NOT EXISTS reality_internal.ppf_historical_ledger_pin_v1(
 scope_fingerprint text PRIMARY KEY CHECK(scope_fingerprint ~ '^sha256:[a-f0-9]{64}$'),
 owner_id uuid NOT NULL,
 shift_id uuid NOT NULL,
 original_work_id text NOT NULL CHECK(original_work_id ~ '^work:[a-f0-9]{32}$'),
 source_review_attempt_id uuid NOT NULL,
 source_ref text NOT NULL,
 source_proof_sha256 text NOT NULL CHECK(source_proof_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 obligation_recorded_at timestamptz NOT NULL,
 source_review_recorded_at timestamptz NOT NULL,
 outcome_cutoff_at timestamptz NOT NULL,
 qualification_deployment_id text NOT NULL CHECK(qualification_deployment_id ~ '^dpl_[A-Za-z0-9_-]{8,75}$'),
 qualification_revision text NOT NULL CHECK(qualification_revision ~ '^[a-f0-9]{40}$'),
 expires_at timestamptz NOT NULL,
 revoked_at timestamptz,
 CHECK(obligation_recorded_at<=source_review_recorded_at AND source_review_recorded_at<outcome_cutoff_at)
);
ALTER TABLE reality_internal.ppf_historical_ledger_pin_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.ppf_historical_ledger_pin_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_read_exact_ppf_historical_ledger_v1(
 p_owner uuid,p_scope text,p_deployment text,p_revision text
) RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' SET timezone='UTC' AS $fn$
 WITH exact AS(
  SELECT jsonb_build_object('owner_id',b.owner_id,'original_work_id',o.original_work_id,
   'source_review_attempt_id',r.attempt_id,'source_ref',r.source_ref,
   'source_proof_sha256',r.source_proof_sha256,'obligation_recorded_at',o.requested_at,
   'source_review_recorded_at',r.created_at) AS evidence
  FROM reality_internal.ppf_historical_ledger_pin_v1 b
  JOIN reality_internal.riley_unattended_repair_originals_v1 o ON o.owner_id=b.owner_id
    AND o.shift_id=b.shift_id AND o.original_work_id=b.original_work_id
  JOIN reality_internal.governed_original_install_reviews_v1 r ON r.owner_id=b.owner_id
    AND r.shift_id=b.shift_id AND r.original_work_id=o.original_work_id AND r.attempt_id=b.source_review_attempt_id
  WHERE b.owner_id=p_owner AND b.scope_fingerprint=p_scope
    AND b.qualification_deployment_id=p_deployment AND b.qualification_revision=p_revision
    AND b.revoked_at IS NULL AND b.expires_at>statement_timestamp()
    AND o.issue_url=b.source_ref AND r.source_ref=b.source_ref
    AND o.shift_source_proof_sha256=b.source_proof_sha256 AND r.source_proof_sha256=b.source_proof_sha256
    AND o.requested_at=b.obligation_recorded_at AND r.created_at=b.source_review_recorded_at
    AND o.requested_at<=r.created_at AND r.created_at<b.outcome_cutoff_at
 )
 SELECT CASE WHEN count(*)=1 THEN jsonb_build_object('status','EXACT_HISTORICAL_PPF_LEDGER_READ',
    'scope_fingerprint',p_scope,'qualification_deployment_id',p_deployment,
    'qualification_revision',p_revision,'evidence',(jsonb_agg(evidence)->0),
    'evidence_receipt_sha256','sha256:'||encode(sha256(convert_to(jsonb_build_array(
      'ppf-historical-ledger-source-v1',p_scope,p_deployment,p_revision,jsonb_agg(evidence)->0)::text,'UTF8')),'hex'),
    'read_only',true,'original_reopened',false,'settlement_verified',false,'production_changed',false)
 ELSE NULL END FROM exact;
$fn$;
REVOKE ALL ON FUNCTION public.reality_read_exact_ppf_historical_ledger_v1(uuid,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_ppf_historical_ledger_v1(uuid,text,text,text) TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.protect_ppf_historical_ledger_pin_v1()
 RETURNS trigger LANGUAGE plpgsql SET search_path='' AS $immutable$
BEGIN
 IF (to_jsonb(NEW)-'revoked_at') IS DISTINCT FROM (to_jsonb(OLD)-'revoked_at')
  OR (OLD.revoked_at IS NOT NULL AND NEW.revoked_at IS DISTINCT FROM OLD.revoked_at) THEN
  RAISE EXCEPTION 'PPF_HISTORICAL_SCOPE_IMMUTABLE';
 END IF;
 RETURN NEW;
END $immutable$;
REVOKE ALL ON FUNCTION reality_internal.protect_ppf_historical_ledger_pin_v1() FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS protect_ppf_historical_ledger_pin_v1 ON reality_internal.ppf_historical_ledger_pin_v1;
CREATE TRIGGER protect_ppf_historical_ledger_pin_v1 BEFORE UPDATE ON reality_internal.ppf_historical_ledger_pin_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.protect_ppf_historical_ledger_pin_v1();
