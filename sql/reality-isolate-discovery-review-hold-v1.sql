-- Passive isolate only. Records an existing exact GitHub advisory review's
-- UNCERTAIN disposition, never as a finding, an approved action, or learning.
BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'EXACT_ISOLATE_REQUIRED'; END IF;
END $guard$;

ALTER TABLE reality_internal.external_universe_inquiry_v1
 ADD COLUMN github_review_hold jsonb;

CREATE FUNCTION reality_internal.record_isolate_github_review_hold_v1(p_event uuid)
RETURNS boolean LANGUAGE plpgsql SET search_path='' AS $hold$
DECLARE
 x record; j record; a jsonb; primary_reply jsonb; review_reply jsonb;
 primary_request text; review_request text; primary_at timestamptz; review_at timestamptz;
 disposition text;
BEGIN
 -- A recorded outcome is not replaced. The exact consent/start and capture
 -- are required even for historical readback; expiry does not grant action.
 SELECT u.*,o.evidence_receipt_sha256,o.source_ref,t.trial_id,t.approved_at,t.expires_at
 INTO x FROM reality_internal.external_universe_inquiry_v1 u
 JOIN reality_internal.external_business_observation_outbox_v1 o ON o.event_id=u.event_id
 JOIN reality_internal.isolate_github_evidence_capture_intents_v1 i ON i.event_id=u.event_id
  AND i.owner_id=o.owner_id AND i.scope_id=u.source_scope_id AND i.scope_revision=u.source_scope_revision
  AND i.delegation_activated_at=u.grant_activated_at
 JOIN reality_internal.isolate_github_trial_owner_reviews_v1 r ON r.trial_id=i.trial_id
  AND r.owner_id=i.owner_id AND r.startup_capture_id=i.capture_id
  AND r.approval_receipt_sha256=i.scope_revision AND r.approved_at=i.delegation_activated_at
 JOIN reality_internal.isolate_ppf_openai_trial_v1 t ON t.trial_id=r.trial_id
  AND t.owner_id=r.owner_id AND t.deployment_id=r.deployment_id AND t.approved_at=r.approved_at
 WHERE u.event_id=p_event AND u.receipt IS NULL AND u.github_review_hold IS NULL
  AND o.source_provider='github-work' AND o.source_ref='provider:github-work:maloney2323/Reality'
  AND o.published_at IS NOT NULL AND i.repository_id='1388852445'
  AND r.advisory_review_scope='REVIEW_EXACT_CAPTURE_V1' AND r.startup_requested_at IS NOT NULL
  AND r.revoked_at IS NULL AND t.revoked_at IS NULL AND i.revoked_at IS NULL
  AND r.approved_session_sha256 IS NOT NULL
  -- The existing GitHub broker does not offer an additional source read.
  -- Do not close a case as a bounded abstention if a fresh option existed.
  AND u.offered_event_id IS NULL AND u.offer_fresh_read IS FALSE AND u.fresh_read_id IS NULL
  AND u.selected_read_sha256 IS NULL AND u.fresh_read_observation IS NULL
 FOR UPDATE OF u;
 IF NOT FOUND OR jsonb_typeof(x.provider_handoff) IS DISTINCT FROM 'object' THEN RETURN false; END IF;
 FOR j IN
 SELECT h.key,h.value,(h.value->>'recorded_at')::timestamptz AS saved
 FROM jsonb_each(x.provider_handoff) h
 JOIN reality_internal.isolate_ppf_openai_trial_calls_v1 c ON c.trial_id=x.trial_id
  AND c.request_sha256=h.key AND c.attempt_id::text=h.value->>'attempt_id' AND c.lane='universe'
 WHERE h.value->>'claim_id'=x.claim_id::text AND h.value->>'state'='COMPLETED'
 ORDER BY saved,h.key
 LOOP
  IF j.saved IS NULL OR j.saved<x.approved_at OR j.saved>least(x.expires_at,x.claim_until)
  OR j.value#>>'{response,model}' IS DISTINCT FROM 'gpt-5.4-2026-03-05' THEN CONTINUE; END IF;
  a:=(j.value#>>'{response,output,0,content,0,text}')::jsonb;
  IF jsonb_typeof(a) IS DISTINCT FROM 'object' THEN CONTINUE; END IF;
  IF coalesce(a#>>'{materiality,significance}','') IN
    ('NO_SUPPORTED_OPERATIONAL_IMPLICATION','SUPPORTED_OPERATIONAL_IMPLICATION')
   AND jsonb_typeof(a#>'{materiality,findings}')='array' AND jsonb_typeof(a->'reason')='string'
   AND length(a->>'reason') BETWEEN 1 AND 600 AND jsonb_typeof(a->'evidence_ids')='array'
   AND a->'evidence_ids' ? 'evidence_1'
   AND jsonb_array_length(a->'evidence_ids') BETWEEN 1 AND 8
   AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(a->'evidence_ids') z(id)
                  WHERE z.id !~ '^evidence_[1-8]$')
  THEN
   IF primary_reply IS NOT NULL THEN RETURN false; END IF;
   primary_reply:=a; primary_request:=j.key; primary_at:=j.saved;
  ELSIF (a-ARRAY['checks','evidence_ids','finding_index','objection','status'])='{}'::jsonb
    AND a->>'status'='UNCERTAIN' AND a->'checks'='null'::jsonb AND a->'finding_index'='null'::jsonb
    AND a->>'objection'='' AND a->'evidence_ids'='[]'::jsonb
  THEN
   IF review_reply IS NOT NULL THEN RETURN false; END IF;
   review_reply:=a; review_request:=j.key; review_at:=j.saved;
  END IF;
 END LOOP;
 IF primary_reply IS NULL OR review_reply IS NULL OR primary_at>=review_at THEN RETURN false; END IF;
 disposition:=CASE WHEN primary_reply#>>'{materiality,significance}'='NO_SUPPORTED_OPERATIONAL_IMPLICATION'
  AND primary_reply#>'{materiality,findings}'='[]'::jsonb
  AND primary_reply#>>'{check_basis,mode}'='defer'
  AND primary_reply#>>'{check_basis,value}'='NO_MATERIAL_CHANGE'
  THEN 'NO_SUPPORTED_FINDING' ELSE 'DRAFT_WITHHELD' END;
 UPDATE reality_internal.external_universe_inquiry_v1
 SET github_review_hold=jsonb_build_object(
  'disposition',disposition,'review_status','UNCERTAIN',
  'source_ref',x.source_ref,'evidence_receipt_sha256',x.evidence_receipt_sha256,
  'evidence_ids',primary_reply->'evidence_ids','primary_reason_private',primary_reply->>'reason',
  'primary_request_sha256',primary_request,'review_request_sha256',review_request,
  'reviewed_at',review_at,'recorded_at',clock_timestamp(),'additional_evidence','NO_AUTHORIZED_READ_OPTION',
  'execution_authorized',false,'independently_verified',false,'learning_recorded',false)
 WHERE event_id=p_event AND receipt IS NULL AND github_review_hold IS NULL;
 RETURN FOUND;
EXCEPTION WHEN invalid_text_representation OR invalid_datetime_format OR datetime_field_overflow OR invalid_parameter_value
 THEN RETURN false;
END $hold$;
REVOKE ALL ON FUNCTION reality_internal.record_isolate_github_review_hold_v1(uuid)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION reality_internal.record_isolate_github_review_hold_trigger_v1()
RETURNS trigger LANGUAGE plpgsql SET search_path='' AS $hook$
BEGIN
 PERFORM reality_internal.record_isolate_github_review_hold_v1(NEW.event_id);
 RETURN NULL;
END $hook$;
REVOKE ALL ON FUNCTION reality_internal.record_isolate_github_review_hold_trigger_v1()
 FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER preserve_isolate_github_review_hold_v1
 AFTER UPDATE OF provider_handoff ON reality_internal.external_universe_inquiry_v1
 FOR EACH ROW WHEN(NEW.receipt IS NULL AND NEW.github_review_hold IS NULL AND OLD.provider_handoff IS DISTINCT FROM NEW.provider_handoff)
 EXECUTE FUNCTION reality_internal.record_isolate_github_review_hold_trigger_v1();

-- Only a bounded status and captured source reference; no unaccepted model
-- prose or private provider/claim IDs. This is historical bookkeeping, not
-- a current source grant. A withdrawal hides it even if it was saved.
CREATE FUNCTION public.reality_read_owner_github_discovery_holds_v1(p_owner_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $read$
 SELECT jsonb_build_object('owner_id',p_owner_id,'holds',
  coalesce(jsonb_agg(h ORDER BY h->>'reviewed_at' DESC),'[]'::jsonb))
 FROM (
  SELECT u.github_review_hold - ARRAY['primary_reason_private','primary_request_sha256','review_request_sha256',
   'evidence_ids','recorded_at'] AS h
  FROM reality_internal.external_universe_inquiry_v1 u
  JOIN reality_internal.external_business_observation_outbox_v1 o ON o.event_id=u.event_id
  JOIN reality_internal.isolate_github_evidence_capture_intents_v1 i ON i.event_id=u.event_id AND i.owner_id=o.owner_id
   AND i.scope_id=u.source_scope_id AND i.scope_revision=u.source_scope_revision AND i.delegation_activated_at=u.grant_activated_at
  JOIN reality_internal.isolate_github_trial_owner_reviews_v1 r ON r.trial_id=i.trial_id
   AND r.owner_id=i.owner_id AND r.startup_capture_id=i.capture_id AND r.approval_receipt_sha256=i.scope_revision
  JOIN reality_internal.isolate_ppf_openai_trial_v1 t ON t.trial_id=r.trial_id AND t.owner_id=r.owner_id
   AND t.deployment_id=r.deployment_id AND t.approved_at=r.approved_at
  WHERE o.owner_id=p_owner_id AND i.revoked_at IS NULL AND r.revoked_at IS NULL AND t.revoked_at IS NULL
   AND r.approved_at IS NOT NULL AND r.approved_session_sha256 IS NOT NULL AND r.startup_requested_at IS NOT NULL
   AND u.receipt IS NULL AND u.github_review_hold IS NOT NULL
  ORDER BY u.github_review_hold->>'reviewed_at' DESC LIMIT 5
 ) exact;
$read$;
REVOKE ALL ON FUNCTION public.reality_read_owner_github_discovery_holds_v1(uuid)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_owner_github_discovery_holds_v1(uuid) TO service_role;
COMMIT;
