-- Exact release proof uses the existing observation, allowance and verifier
-- receipt. This draft has no publisher, frontend or service grants.
BEGIN;
CREATE FUNCTION reality_internal.read_isolate_ppf_release_verifier_source_v1(
 p_owner uuid,p_event uuid,p_receipt text,p_scope_fingerprint text
) RETURNS text LANGUAGE plpgsql SET search_path='' AS $ppf$
DECLARE
 target reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 proposal reality_internal.isolate_ppf_release_source_review_v1%ROWTYPE;
 approved reality_internal.isolate_ppf_release_consent_v1%ROWTYPE;
 review jsonb;
BEGIN
 SELECT * INTO target FROM reality_internal.external_business_observation_outbox_v1
  WHERE event_id=p_event AND owner_id=p_owner AND evidence_receipt_sha256=p_receipt
    AND source_provider='reality-release' AND provider_revision_sha256=p_scope_fingerprint;
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- The publisher must have bound the same reviewed revision and this
 -- specific observation. A canceled source cannot be authorized by consent.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1
  WHERE event_id=p_event AND owner_id=p_owner AND source_system='reality-release'
   AND source_ref=target.source_ref AND evidence_receipt_sha256=p_receipt
   AND scope_revision=p_scope_fingerprint AND revoked_at IS NULL AND expires_at>clock_timestamp()
  FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO proposal FROM reality_internal.isolate_ppf_release_source_review_v1
  WHERE review_id='PPF-RELEASE-01' FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 review:=public.reality_read_isolate_ppf_release_source_review_v1(p_owner,proposal.review_id);
 IF (review->>'scope_fingerprint') IS DISTINCT FROM p_scope_fingerprint
   OR target.source_ref IS DISTINCT FROM
      'provider:reality-release:ppf-release-01:'||proposal.deployment_id
   OR target.observation IS DISTINCT FROM
      format('GitHub Actions job %s in run %s attempt %s passed for revision %s.',
       proposal.job_id,proposal.run_id,proposal.run_attempt,proposal.revision)
 THEN RETURN NULL; END IF;
 SELECT * INTO approved FROM reality_internal.isolate_ppf_release_consent_v1
  WHERE owner_id=p_owner AND review_id=proposal.review_id AND scope_fingerprint=p_scope_fingerprint
    AND revoked_at IS NULL AND expires_at>clock_timestamp()
  FOR SHARE;
 IF NOT FOUND OR target.known_at<approved.approved_at OR target.known_at>clock_timestamp()
 THEN RETURN NULL; END IF;
 RETURN concat('provider:github-actions:',review->>'repository',':',proposal.run_id,':',
  proposal.run_attempt,':',proposal.job_id,':',proposal.revision);
END;
$ppf$;
REVOKE ALL ON FUNCTION reality_internal.read_isolate_ppf_release_verifier_source_v1(uuid,uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_external_outcome_verification_target_v1(p_owner uuid, p_event uuid, p_receipt text)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$
 SELECT pg_catalog.jsonb_build_object('status','EXACT_EXTERNAL_VERIFICATION_TARGET_CURRENT',
  'owner_id',a.owner_id,'target_observation_id',a.event_id,'target_receipt_sha256',a.evidence_receipt_sha256,
  'target_claim_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    pg_catalog.to_json(a.observation)::text,'UTF8')),'hex'),
  'target_source_system',a.source_provider,'target_source_ref',a.source_ref,
  'target_known_at',a.known_at,'read_only',true,'execution_authorized',false)
 FROM reality_internal.external_business_observation_outbox_v1 a
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
   a.event_id,a.owner_id,a.evidence_receipt_sha256) w ON true
 WHERE a.owner_id=p_owner AND a.event_id=p_event AND a.evidence_receipt_sha256=p_receipt
  AND a.known_at<=pg_catalog.clock_timestamp()
  AND pg_catalog.length(pg_catalog.btrim(a.observation)) BETWEEN 1 AND 500
  AND pg_catalog.length(a.observation)<=500
  AND w.expires_at>pg_catalog.clock_timestamp()
  AND CASE WHEN pg_catalog.starts_with(a.source_ref,'provider:reality-release:ppf-release-01:') THEN
   reality_internal.read_isolate_ppf_release_verifier_source_v1(
     a.owner_id,a.event_id,a.evidence_receipt_sha256,w.scope_revision) IS NOT NULL
  ELSE EXISTS (
   SELECT 1 FROM reality_internal.owner_routine_delegations_v1 g WHERE g.owner_id=a.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
    AND g.enabled AND g.expires_at>pg_catalog.clock_timestamp() FOR SHARE OF g NOWAIT
  ) END
$function$;

CREATE OR REPLACE FUNCTION reality_internal.read_exact_external_outcome_allowance_v1(p_owner uuid, p_event uuid, p_receipt text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE target jsonb; matched jsonb; exact_ref text;
BEGIN
 target:=reality_internal.read_external_outcome_verification_target_v1(p_owner,p_event,p_receipt);
 IF target IS NULL THEN RETURN NULL; END IF;
 IF starts_with(target->>'target_source_ref','provider:reality-release:ppf-release-01:') THEN
  SELECT reality_internal.read_isolate_ppf_release_verifier_source_v1(p_owner,p_event,p_receipt,s.scope_revision)
   INTO exact_ref FROM reality_internal.read_external_observation_source_scope_v1(p_event,p_owner,p_receipt) s;
  IF exact_ref IS NULL THEN RETURN NULL; END IF;
 END IF;
 -- Ambiguous active allowances do not let the verifier choose a source.
 SELECT CASE WHEN count(*)=1 THEN (jsonb_agg(a.item)->0) END INTO matched
 FROM (SELECT jsonb_build_object('owner_id',g.owner_id,'target_observation_id',g.target_observation_id,
   'target_receipt_sha256',g.target_receipt_sha256,'source_grant_id',g.source_grant_id,
   'source_system',g.source_system,'source_ref',g.source_ref,'target_claim_sha256',g.target_claim_sha256,
   'expires_at',g.expires_at,'status','CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE',
   'read_only',true,'source_read_authorized',true,'execution_authorized',false) AS item
  FROM reality_internal.external_outcome_source_allowance_v1 g
  WHERE g.owner_id=p_owner AND g.target_observation_id=p_event AND g.target_receipt_sha256=p_receipt
   AND g.target_claim_sha256=target->>'target_claim_sha256' AND g.source_system<>target->>'target_source_system'
   AND g.source_ref<>target->>'target_source_ref' AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
   AND (exact_ref IS NULL OR (g.source_system='github-actions' AND g.source_ref=exact_ref))
  LIMIT 2 FOR SHARE OF g NOWAIT) a;
 RETURN matched;
END $function$;

CREATE OR REPLACE FUNCTION reality_internal.record_independent_external_outcome_v1(p_owner uuid, p_event uuid, p_proof jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
 a reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 o jsonb; v jsonb; saved jsonb; checked timestamptz; claim_sha text;
BEGIN
 IF p_owner IS NULL OR p_event IS NULL OR jsonb_typeof(p_proof) IS DISTINCT FROM 'object'
  OR p_proof->>'schema' IS DISTINCT FROM 'reality-independent-outcome-source-readback-v1'
  OR p_proof->>'owner_id' IS DISTINCT FROM p_owner::text
  OR p_proof->>'target_observation_id' IS DISTINCT FROM p_event::text
  OR p_proof->'read_only' IS DISTINCT FROM 'true'::jsonb
  OR p_proof->'source_read_authorized' IS DISTINCT FROM 'true'::jsonb
  OR p_proof->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
  OR coalesce(p_proof->>'outcome_check','') NOT IN ('MATCH','CONTRADICTS')
  OR coalesce(p_proof->>'source_system','') !~ '^[a-z][a-z0-9-]{1,63}$'
  OR coalesce(p_proof->>'source_ref','') NOT LIKE ('provider:'||(p_proof->>'source_system')||':%')
  OR length(p_proof->>'source_ref') NOT BETWEEN 12 AND 1024
  OR coalesce(p_proof->>'source_receipt_sha256','') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
 THEN RETURN NULL; END IF;
 BEGIN checked:=(p_proof->>'verified_at')::timestamptz;
 EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
 SELECT * INTO a FROM reality_internal.external_business_observation_outbox_v1
 WHERE event_id=p_event AND owner_id=p_owner;
 IF NOT FOUND OR length(btrim(a.observation)) NOT BETWEEN 1 AND 500 OR length(a.observation)>500
  OR a.source_provider=p_proof->>'source_system' OR a.source_ref=p_proof->>'source_ref'
  OR a.evidence_receipt_sha256=p_proof->>'source_receipt_sha256'
  OR a.evidence_receipt_sha256 IS DISTINCT FROM p_proof->>'target_receipt_sha256'
  OR checked<a.known_at OR checked>pg_catalog.clock_timestamp()
 THEN RETURN NULL; END IF;
 claim_sha:='sha256:'||encode(sha256(convert_to(to_json(a.observation)::text,'UTF8')),'hex');
 IF claim_sha IS DISTINCT FROM p_proof->>'target_claim_sha256' THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(
  a.event_id,a.owner_id,a.evidence_receipt_sha256);
 IF NOT FOUND OR w.expires_at<=pg_catalog.clock_timestamp() THEN RETURN NULL; END IF;
 IF pg_catalog.starts_with(a.source_ref,'provider:reality-release:ppf-release-01:') THEN
  IF (p_proof->>'source_system') IS DISTINCT FROM 'github-actions'
   OR reality_internal.read_isolate_ppf_release_verifier_source_v1(
     p_owner,p_event,a.evidence_receipt_sha256,w.scope_revision) IS DISTINCT FROM (p_proof->>'source_ref')
   OR reality_internal.read_exact_external_outcome_allowance_v1(
     p_owner,p_event,a.evidence_receipt_sha256) IS NULL
  THEN RETURN NULL; END IF;
 ELSE
  PERFORM 1 FROM reality_internal.owner_routine_delegations_v1
  WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
   AND activated_at=w.grant_activated_at AND expires_at>pg_catalog.clock_timestamp() FOR SHARE;
  IF NOT FOUND THEN RETURN NULL; END IF;
 END IF;

 o:=jsonb_build_object('owner_id',p_owner,'source_ref',a.source_ref,'observation_id',p_event,
  'receipt_sha256',a.evidence_receipt_sha256,'claim',a.observation,
  'known_at',a.known_at,'effective_at',CASE WHEN a.effective_at<=a.known_at THEN a.effective_at END,
  'source_read_authorized',true);
 v:=jsonb_build_object('owner_id',p_owner,'source_ref',p_proof->>'source_ref','standing','CURRENT_VERIFIED',
  'receipt_sha256','sha256:'||encode(sha256(convert_to(jsonb_build_array(p_event,a.evidence_receipt_sha256,
    claim_sha,p_proof->>'source_system',p_proof->>'source_ref',p_proof->>'source_receipt_sha256',
    p_proof->>'outcome_check',checked)::text,'UTF8')),'hex'),
  'source_system',p_proof->>'source_system','source_receipt_sha256',p_proof->>'source_receipt_sha256',
  'target_observation_id',p_event,'target_receipt_sha256',a.evidence_receipt_sha256,
  'disposition',CASE WHEN p_proof->>'outcome_check'='MATCH' THEN 'CONFIRMED' ELSE 'DISPROVEN' END,
  'read_only',true,'target_claim_sha256',claim_sha,'verified_at',checked,
  'execution_authorized',false,'source_read_authorized',true,'schema','reality-independent-external-outcome-readback-v1');
 INSERT INTO reality_internal.external_universe_verified_readback_v1(target_event_id,external_observation,verifier_readback)
 VALUES(p_event,o,v||jsonb_build_object('verification_id',pg_catalog.gen_random_uuid())||
  CASE WHEN starts_with(a.source_ref,'provider:reality-release:ppf-release-01:')
   THEN jsonb_build_object('known_at',pg_catalog.clock_timestamp()) ELSE '{}'::jsonb END)
 ON CONFLICT DO NOTHING;
 SELECT verifier_readback INTO saved FROM reality_internal.external_universe_verified_readback_v1
 WHERE target_event_id=p_event AND external_observation=o;
 -- Retry can recover the same receipt, never overwrite or revive it.
 IF (saved-'verification_id'-'known_at') IS DISTINCT FROM v THEN RETURN NULL; END IF;
 RETURN saved;
END $function$;


-- Private evidence handoff for the existing Learning Chain projector. The
-- original read/receipt is not an authorization for broader evidence reuse.
-- The exact rehearsal scope must still be current when this read takes place,
-- and the result must have been recorded by the requested knowledge cutoff.
CREATE OR REPLACE FUNCTION reality_internal.read_isolate_ppf_release_verified_experience_v1(
 p_owner uuid,p_event uuid,p_target_receipt text,p_scope_fingerprint text,p_as_of timestamptz
) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $experience$
DECLARE
 exact_ref text; allowance jsonb;
 observation jsonb; verification jsonb; learned_at timestamptz;
BEGIN
 IF p_owner IS NULL OR p_event IS NULL OR p_as_of IS NULL OR
    NOT pg_catalog.isfinite(p_as_of) OR p_as_of>pg_catalog.clock_timestamp() THEN RETURN NULL; END IF;
 exact_ref:=reality_internal.read_isolate_ppf_release_verifier_source_v1(
  p_owner,p_event,p_target_receipt,p_scope_fingerprint);
 IF exact_ref IS NULL THEN RETURN NULL; END IF;
 allowance:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_event,p_target_receipt);
 IF allowance IS NULL OR allowance->>'source_ref' IS DISTINCT FROM exact_ref THEN RETURN NULL; END IF;
 SELECT r.external_observation,r.verifier_readback INTO observation,verification
 FROM reality_internal.external_universe_verified_readback_v1 r
 WHERE r.target_event_id=p_event;
 IF NOT FOUND OR verification->>'known_at' IS NULL THEN RETURN NULL; END IF;
 learned_at:=(verification->>'known_at')::timestamptz;
 IF learned_at>p_as_of OR observation->>'owner_id' IS DISTINCT FROM p_owner::text
  OR observation->>'observation_id' IS DISTINCT FROM p_event::text
  OR observation->>'receipt_sha256' IS DISTINCT FROM p_target_receipt
  OR verification->>'owner_id' IS DISTINCT FROM p_owner::text
  OR verification->>'target_observation_id' IS DISTINCT FROM p_event::text
  OR verification->>'target_receipt_sha256' IS DISTINCT FROM p_target_receipt
  OR verification->>'target_claim_sha256' IS DISTINCT FROM (allowance->>'target_claim_sha256')
  OR verification->>'source_ref' IS DISTINCT FROM exact_ref
  OR verification->>'standing' IS DISTINCT FROM 'CURRENT_VERIFIED'
 THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('observation',observation,'verification',verification);
END;
$experience$;
REVOKE ALL ON FUNCTION reality_internal.read_isolate_ppf_release_verified_experience_v1(uuid,uuid,text,text,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;

COMMIT;
