-- Do not apply until authenticated Chat and exact queue transport have
-- independently qualified. This RPC is not a general write or provider grant.
BEGIN;
ALTER TABLE reality_internal.isolate_ppf_release_source_review_v1
 ADD COLUMN IF NOT EXISTS chat_attestation_sha256 text CHECK (chat_attestation_sha256 ~ '^sha256:[a-f0-9]{64}$');
CREATE OR REPLACE FUNCTION public.reality_isolate_ppf_release_handoff_v1(
 p_capability text,p_owner uuid,p_fingerprint text,p_action text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $ppf$
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 PERFORM 1 FROM reality_internal.isolate_ppf_release_source_review_v1
 WHERE review_id='PPF-RELEASE-01'
 AND chat_attestation_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_action='inspect' THEN
  IF (public.reality_read_isolate_ppf_release_source_review_v1(p_owner,'PPF-RELEASE-01')->>'scope_fingerprint')
     IS DISTINCT FROM p_fingerprint THEN RETURN NULL; END IF;
  RETURN jsonb_build_object('status','EXACT_RELEASE_CONSENT_READINESS','review_id','PPF-RELEASE-01',
   'scope_fingerprint',p_fingerprint,'owner_approval_ready',
    EXISTS(SELECT 1 FROM reality_internal.isolate_ppf_release_source_review_v1
    WHERE review_id='PPF-RELEASE-01' AND verifier_capability_sha256 IS NOT NULL
      AND verifier_ready_until>clock_timestamp()+interval '31 minutes')
    AND NOT EXISTS(SELECT 1 FROM reality_internal.isolate_ppf_release_consent_v1
     WHERE scope_fingerprint=p_fingerprint),
    'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,
    'shift_started',false,'production_changed',false);
 END IF;
 RETURN reality_internal.admit_isolate_ppf_release_consent_v1(p_owner,p_fingerprint,p_action);
END;
$ppf$;
REVOKE ALL ON FUNCTION public.reality_isolate_ppf_release_handoff_v1(text,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_ppf_release_handoff_v1(text,uuid,text,text) TO service_role;
COMMIT;
