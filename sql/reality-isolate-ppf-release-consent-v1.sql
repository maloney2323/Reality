-- Draft: install only alongside an independently qualified exact-read transport.
-- This records what the owner approved. It does not admit an observation,
-- create an outcome allowance, call a provider, or change standing delegation.
BEGIN;

CREATE TABLE reality_internal.isolate_ppf_release_consent_v1 (
  scope_fingerprint text PRIMARY KEY CHECK (scope_fingerprint ~ '^sha256:[a-f0-9]{64}$'),
  owner_id uuid NOT NULL REFERENCES auth.users(id),
  review_id text NOT NULL REFERENCES reality_internal.isolate_ppf_release_source_review_v1(review_id),
  approved_at timestamptz NOT NULL,
  expires_at timestamptz NOT NULL CHECK (expires_at > approved_at),
  revoked_at timestamptz CHECK (revoked_at >= approved_at)
);
ALTER TABLE reality_internal.isolate_ppf_release_consent_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_ppf_release_consent_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION reality_internal.isolate_ppf_release_consent_v1(
  p_owner uuid,p_review text,p_fingerprint text,p_action text
) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $consent$
DECLARE
  scope jsonb;
  choice reality_internal.isolate_ppf_release_consent_v1%ROWTYPE;
  checked_at timestamptz;
BEGIN
  IF p_action IS NULL OR p_action NOT IN ('approve','revoke','read') OR p_owner IS NULL
     OR p_review IS DISTINCT FROM 'PPF-RELEASE-01'
     OR p_fingerprint IS NULL OR p_fingerprint !~ '^sha256:[a-f0-9]{64}$' THEN
    RETURN NULL;
  END IF;
  -- Lock the reviewed proposal while recomputing its owner and immutable source pins.
  PERFORM 1 FROM reality_internal.isolate_ppf_release_source_review_v1
   WHERE review_id=p_review FOR UPDATE;
  scope := public.reality_read_isolate_ppf_release_source_review_v1(p_owner,p_review);
  IF (scope->>'scope_fingerprint') IS DISTINCT FROM p_fingerprint THEN RETURN NULL; END IF;

  -- One record per exact reviewed scope. A delayed retry cannot renew approval.
  checked_at := clock_timestamp();
  IF p_action='approve' THEN
    INSERT INTO reality_internal.isolate_ppf_release_consent_v1
      (scope_fingerprint,owner_id,review_id,approved_at,expires_at)
    VALUES (p_fingerprint,p_owner,p_review,checked_at,checked_at+interval '30 minutes')
    ON CONFLICT (scope_fingerprint) DO NOTHING;
  ELSIF p_action='revoke' THEN
    UPDATE reality_internal.isolate_ppf_release_consent_v1
      SET revoked_at=greatest(approved_at,checked_at)
      WHERE scope_fingerprint=p_fingerprint AND owner_id=p_owner AND review_id=p_review
        AND revoked_at IS NULL;
  END IF;

  SELECT * INTO choice FROM reality_internal.isolate_ppf_release_consent_v1
   WHERE scope_fingerprint=p_fingerprint AND owner_id=p_owner AND review_id=p_review;
  IF NOT FOUND THEN RETURN NULL; END IF;

  RETURN jsonb_build_object(
    'status',CASE WHEN choice.revoked_at IS NOT NULL THEN 'REVOKED'
                  WHEN choice.expires_at<=clock_timestamp() THEN 'EXPIRED'
                  ELSE 'EXACT_SCOPE_CONSENT_RECORDED' END,
    'review_id',choice.review_id,'scope_fingerprint',choice.scope_fingerprint,
    'approved_at',choice.approved_at,'expires_at',choice.expires_at,'revoked_at',choice.revoked_at,
    'source_read_authorized',false,'observation_admitted',false,
    'model_inquiry_authorized',false,'shift_started',false,'execution_authorized',false,
    'installation_authorized',false,'production_changed',false);
END;
$consent$;
-- No public or service-facing writer until the existing authenticated Chat
-- route and source-specific consumer are wired and tested as one path.
REVOKE ALL ON FUNCTION reality_internal.isolate_ppf_release_consent_v1(uuid,text,text,text)
  FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
