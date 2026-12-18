-- Draft handoff from exact Chat consent to the existing Ledger and verifier queue.
-- Do not install until the independently controlled verifier manifest has
-- qualified the same deterministic target and the authenticated Chat route is bound.
BEGIN;
ALTER TABLE reality_internal.isolate_ppf_release_source_review_v1
 ADD COLUMN verifier_capability_sha256 text CHECK (verifier_capability_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 ADD COLUMN verifier_ready_until timestamptz,
 ADD CHECK ((verifier_capability_sha256 IS NULL)=(verifier_ready_until IS NULL));

CREATE FUNCTION reality_internal.admit_isolate_ppf_release_consent_v1(
 p_owner uuid,p_fingerprint text,p_action text
) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $admit$
DECLARE
 proposal reality_internal.isolate_ppf_release_source_review_v1%ROWTYPE;
 review jsonb; consent jsonb;
 admitted_event uuid; grant_id uuid; receipt text; wake text;
 preview_ref text; check_ref text; claim text;
 admitted timestamptz; until_at timestamptz;
BEGIN
 IF p_owner IS NULL OR p_action IS NULL OR p_action NOT IN ('approve','read','revoke')
  OR coalesce(p_fingerprint,'') !~ '^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 SELECT * INTO proposal FROM reality_internal.isolate_ppf_release_source_review_v1
  WHERE review_id='PPF-RELEASE-01' FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 review:=public.reality_read_isolate_ppf_release_source_review_v1(p_owner,proposal.review_id);
 IF (review->>'scope_fingerprint') IS DISTINCT FROM p_fingerprint THEN RETURN NULL; END IF;
 IF p_action='revoke' THEN
  RETURN reality_internal.isolate_ppf_release_consent_v1(p_owner,proposal.review_id,p_fingerprint,'revoke');
 END IF;
 IF proposal.verifier_capability_sha256 IS NULL OR proposal.verifier_ready_until<=clock_timestamp()
 THEN RETURN NULL; END IF;

 -- Deterministic identifiers let the verifier bind the target without
 -- fabricating an observation, grant or owner approval.
 admitted_event:=substr(encode(sha256(convert_to('ppf-release-target-v1|'||p_fingerprint,'UTF8')),'hex'),1,32)::uuid;
 grant_id:=substr(encode(sha256(convert_to('ppf-release-verifier-grant-v1|'||p_fingerprint,'UTF8')),'hex'),1,32)::uuid;
 receipt:='sha256:'||encode(sha256(convert_to('ppf-release-target-receipt-v1|'||p_fingerprint,'UTF8')),'hex');
 wake:='sha256:'||encode(sha256(convert_to('ppf-release-verifier-notice-v1|'||p_fingerprint,'UTF8')),'hex');
 preview_ref:='provider:reality-release:ppf-release-01:'||proposal.deployment_id;
 check_ref:=concat('provider:github-actions:',review->>'repository',':',proposal.run_id,':',
  proposal.run_attempt,':',proposal.job_id,':',proposal.revision);
 claim:=format('GitHub Actions job %s in run %s attempt %s passed for revision %s.',
  proposal.job_id,proposal.run_id,proposal.run_attempt,proposal.revision);

 consent:=reality_internal.isolate_ppf_release_consent_v1(p_owner,proposal.review_id,p_fingerprint,'read');
 IF consent IS NULL AND p_action='approve' THEN
  IF proposal.verifier_ready_until<=clock_timestamp()+interval '31 minutes' THEN RETURN NULL; END IF;
  consent:=reality_internal.isolate_ppf_release_consent_v1(p_owner,proposal.review_id,p_fingerprint,'approve');
 END IF;
 IF (consent->>'status') IS DISTINCT FROM 'EXACT_SCOPE_CONSENT_RECORDED' THEN RETURN consent; END IF;
 admitted:=(consent->>'approved_at')::timestamptz;
 until_at:=(consent->>'expires_at')::timestamptz;
 IF proposal.verifier_ready_until<until_at OR until_at<=clock_timestamp() THEN RETURN NULL; END IF;

 -- "read" recovers a committed handoff, but never opens a new one.
 IF NOT EXISTS (SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 x WHERE x.event_id=admitted_event) THEN
  IF p_action IS DISTINCT FROM 'approve' THEN RETURN NULL; END IF;
  INSERT INTO reality_internal.external_business_observation_outbox_v1
   (event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,
    evidence_receipt_sha256,effective_at,known_at,observation,private_provider_event_id)
  VALUES (admitted_event,wake,'reality-release',p_owner,preview_ref,p_fingerprint,receipt,
    NULL,clock_timestamp(),claim,proposal.deployment_id);
  INSERT INTO reality_internal.external_observation_source_scope_v1
   (event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,
    grant_activated_at,expires_at)
  VALUES(admitted_event,p_owner,'reality-release',preview_ref,receipt,grant_id,p_fingerprint,admitted,until_at);
  INSERT INTO reality_internal.external_outcome_source_allowance_v1
   (source_grant_id,owner_id,target_observation_id,target_receipt_sha256,target_claim_sha256,
    source_system,source_ref,expires_at)
  VALUES (grant_id,p_owner,admitted_event,receipt,
    'sha256:'||encode(sha256(convert_to(to_json(claim)::text,'UTF8')),'hex'),
    'github-actions',check_ref,until_at);
  INSERT INTO reality_internal.isolate_external_outcome_verifier_v1
   (capability_sha256,source_grant_id,expires_at)
  VALUES(proposal.verifier_capability_sha256,grant_id,until_at);
 END IF;
 -- Do not recreate revoked or missing bindings. A retry can only recover
 -- the exact original notice after checking all four immutable Ledger links.
 IF NOT EXISTS (
  SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 x
  JOIN reality_internal.external_observation_source_scope_v1 s ON s.event_id=x.event_id
  JOIN reality_internal.external_outcome_source_allowance_v1 a ON a.target_observation_id=x.event_id
  JOIN reality_internal.isolate_external_outcome_verifier_v1 v ON v.source_grant_id=a.source_grant_id
  WHERE x.event_id=admitted_event AND x.owner_id=p_owner AND x.source_provider='reality-release'
    AND x.source_ref=preview_ref AND x.evidence_receipt_sha256=receipt
    AND x.intake_wake_sha256=wake AND x.provider_revision_sha256=p_fingerprint AND x.observation=claim
    AND x.known_at>=admitted AND x.known_at<until_at AND x.effective_at IS NULL
    AND s.owner_id=p_owner AND s.source_system='reality-release' AND s.source_ref=preview_ref
    AND s.scope_id=grant_id AND s.scope_revision=p_fingerprint AND s.evidence_receipt_sha256=receipt
    AND s.grant_activated_at=admitted AND s.expires_at=until_at AND s.revoked_at IS NULL
    AND a.source_grant_id=grant_id AND a.owner_id=p_owner AND a.source_system='github-actions'
    AND a.source_ref=check_ref AND a.target_receipt_sha256=receipt
    AND a.target_claim_sha256='sha256:'||encode(sha256(convert_to(to_json(claim)::text,'UTF8')),'hex')
    AND a.expires_at=until_at AND a.revoked_at IS NULL
    AND v.capability_sha256=proposal.verifier_capability_sha256 AND v.expires_at=until_at AND v.revoked_at IS NULL
 ) THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('status','EXACT_RELEASE_VERIFIER_HANDOFF_SAVED','review_id',proposal.review_id,
  'scope_fingerprint',p_fingerprint,'idempotency_key',wake,'expires_at',until_at,
  'notice',jsonb_build_object('owner_id',p_owner,'target_observation_id',admitted_event,'target_receipt_sha256',receipt),
  'model_inquiry_authorized',false,'execution_authorized',false,
  'installation_authorized',false,'shift_started',false,'production_changed',false);
END;
$admit$;
REVOKE ALL ON FUNCTION reality_internal.admit_isolate_ppf_release_consent_v1(uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
