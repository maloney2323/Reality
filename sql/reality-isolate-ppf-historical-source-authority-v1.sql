-- Definition only. Install only on the intended isolated database.
-- Administrative staging is a later separate action; this migration grants nothing.
CREATE TABLE IF NOT EXISTS reality_internal.isolate_ppf_historical_source_scope_v1(
 scope_fingerprint text PRIMARY KEY CHECK(scope_fingerprint ~ '^sha256:[a-f0-9]{64}$'),
 review_fingerprint text NOT NULL CHECK(review_fingerprint ~ '^sha256:[a-f0-9]{64}$'),
 owner_id uuid NOT NULL,
 qualification_deployment_id text NOT NULL CHECK(qualification_deployment_id ~ '^dpl_[A-Za-z0-9_-]{8,75}$'),
 qualification_revision text NOT NULL CHECK(qualification_revision ~ '^[a-f0-9]{40}$'),
 source_kind text NOT NULL CHECK(source_kind IN ('ledger','acceptance')),
 verifier_target uuid,
 verifier_receipt text CHECK(verifier_receipt ~ '^sha256:[a-f0-9]{64}$'),
 verifier_allowance uuid,
 verifier_source_ref text CHECK(verifier_source_ref LIKE 'provider:github-actions:%'),
 expires_at timestamptz NOT NULL,
 CHECK((source_kind='acceptance' AND verifier_target IS NOT NULL AND verifier_receipt IS NOT NULL
  AND verifier_allowance IS NOT NULL AND verifier_source_ref IS NOT NULL)
  OR (source_kind='ledger' AND verifier_target IS NULL AND verifier_receipt IS NULL
  AND verifier_allowance IS NULL AND verifier_source_ref IS NULL)),
 revoked_at timestamptz,
 UNIQUE(review_fingerprint, source_kind)
);
CREATE TABLE IF NOT EXISTS reality_internal.isolate_ppf_historical_source_choice_v1(
 scope_fingerprint text PRIMARY KEY REFERENCES reality_internal.isolate_ppf_historical_source_scope_v1,
 grant_id uuid NOT NULL UNIQUE DEFAULT gen_random_uuid(),
 approved_at timestamptz NOT NULL,
 expires_at timestamptz NOT NULL CHECK(expires_at>approved_at AND expires_at<=approved_at+interval '30 minutes'),
 revoked_at timestamptz
);
ALTER TABLE reality_internal.isolate_ppf_historical_source_scope_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE reality_internal.isolate_ppf_historical_source_choice_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_ppf_historical_source_scope_v1,
 reality_internal.isolate_ppf_historical_source_choice_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_isolate_ppf_historical_source_grant_v1(
 p_owner uuid,p_review text,p_scope text,p_deployment text,p_revision text,p_kind text,p_action text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fn$
DECLARE
 w reality_internal.isolate_ppf_historical_source_scope_v1%ROWTYPE;
 c reality_internal.isolate_ppf_historical_source_choice_v1%ROWTYPE;
 now_at timestamptz;
 state text;
BEGIN
 IF p_action IS NULL OR p_action NOT IN ('inspect','approve','read','revoke') THEN RETURN NULL;END IF;
 SELECT * INTO w FROM reality_internal.isolate_ppf_historical_source_scope_v1
 WHERE scope_fingerprint=p_scope AND review_fingerprint=p_review AND owner_id=p_owner
   AND qualification_deployment_id=p_deployment AND qualification_revision=p_revision
   AND source_kind=p_kind FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL;END IF;
 now_at:=clock_timestamp();
 SELECT * INTO c FROM reality_internal.isolate_ppf_historical_source_choice_v1 WHERE scope_fingerprint=p_scope;
 IF p_action='revoke' AND c.grant_id IS NOT NULL AND c.revoked_at IS NULL THEN
  UPDATE reality_internal.isolate_ppf_historical_source_choice_v1 SET revoked_at=now_at WHERE scope_fingerprint=p_scope
   RETURNING * INTO STRICT c;
 END IF;
 IF p_action='approve' AND c.grant_id IS NULL AND w.revoked_at IS NULL AND w.expires_at>now_at THEN
  INSERT INTO reality_internal.isolate_ppf_historical_source_choice_v1(scope_fingerprint,approved_at,expires_at)
  VALUES(p_scope,now_at,least(w.expires_at,now_at+interval '30 minutes')) RETURNING * INTO STRICT c;
 END IF;
 state:=CASE WHEN w.revoked_at IS NOT NULL OR c.revoked_at IS NOT NULL THEN 'REVOKED'
   WHEN w.expires_at<=now_at OR c.expires_at<=now_at THEN 'EXPIRED'
   WHEN c.grant_id IS NOT NULL THEN 'CURRENT' ELSE 'AVAILABLE' END;
 RETURN jsonb_build_object('owner_id',w.owner_id,'review_fingerprint',w.review_fingerprint,
  'scope_fingerprint',w.scope_fingerprint,'qualification_deployment_id',w.qualification_deployment_id,
  'qualification_revision',w.qualification_revision,'source_kind',w.source_kind,
  'status',state,'grant_id',CASE WHEN state='CURRENT' THEN c.grant_id ELSE NULL END,
  'expires_at',CASE WHEN state='CURRENT' THEN c.expires_at ELSE w.expires_at END,
  'read_only',true,'performed_source_read',false,'execution_authorized',false,
  'installation_authorized',false,'original_reopened',false,'production_changed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_isolate_ppf_historical_source_grant_v1(uuid,text,text,text,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_ppf_historical_source_grant_v1(uuid,text,text,text,text,text,text)
 TO service_role;

-- The legacy verifier RPC still checks its own independent allowance, scope
-- revision, exact target and durable idempotency. This wrapper adds a second
-- current-historical-grant guard in the same transaction as native read/write.
CREATE OR REPLACE FUNCTION public.reality_isolate_ppf_historical_outcome_v1(
 p_owner uuid,p_review text,p_scope text,p_deployment text,p_revision text,p_grant uuid,
 p_capability text,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fn$
DECLARE g jsonb; w reality_internal.isolate_ppf_historical_source_scope_v1%ROWTYPE; r jsonb;
BEGIN
 IF p_phase IS NULL OR p_phase NOT IN ('target','allowance','replay','record') THEN RETURN NULL;END IF;
 g:=public.reality_isolate_ppf_historical_source_grant_v1(
  p_owner,p_review,p_scope,p_deployment,p_revision,'acceptance','read');
 IF g->>'status' IS DISTINCT FROM 'CURRENT' OR g->>'grant_id' IS DISTINCT FROM p_grant::text THEN RETURN NULL;END IF;
 SELECT * INTO w FROM reality_internal.isolate_ppf_historical_source_scope_v1 WHERE scope_fingerprint=p_scope;
 IF NOT FOUND OR p_target IS DISTINCT FROM w.verifier_target OR p_receipt IS DISTINCT FROM w.verifier_receipt
 THEN RETURN NULL;END IF;
 IF p_phase='record' AND (p_payload#>>'{proof,source_ref}' IS DISTINCT FROM w.verifier_source_ref
  OR p_payload#>>'{allowance,source_grant_id}' IS DISTINCT FROM w.verifier_allowance::text)
 THEN RETURN NULL;END IF;
 IF p_phase='replay' AND (p_payload->>'source_ref' IS DISTINCT FROM w.verifier_source_ref
  OR p_payload->>'source_grant_id' IS DISTINCT FROM w.verifier_allowance::text)
 THEN RETURN NULL;END IF;
 r:=public.reality_isolate_external_outcome_verifier_v1(p_capability,p_owner,p_target,p_receipt,p_phase,p_payload);
 IF p_phase='allowance' AND (r->>'source_ref' IS DISTINCT FROM w.verifier_source_ref
  OR r->>'source_grant_id' IS DISTINCT FROM w.verifier_allowance::text)
 THEN RETURN NULL;END IF;
 RETURN r;
END $fn$;
REVOKE ALL ON FUNCTION public.reality_isolate_ppf_historical_outcome_v1(uuid,text,text,text,text,uuid,text,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_ppf_historical_outcome_v1(uuid,text,text,text,text,uuid,text,uuid,text,text,jsonb)
 TO service_role;
),
 verifier_allowance uuid,
 verifier_source_ref text CHECK(verifier_source_ref LIKE 'provider:github-actions:%'),
 CHECK((source_kind='acceptance' AND verifier_target IS NOT NULL AND verifier_receipt IS NOT NULL
  AND verifier_allowance IS NOT NULL AND verifier_source_ref IS NOT NULL)
  OR (source_kind='ledger' AND verifier_target IS NULL AND verifier_receipt IS NULL
  AND verifier_allowance IS NULL AND verifier_source_ref IS NULL)),
 expires_at timestamptz NOT NULL,
 revoked_at timestamptz,
 UNIQUE(review_fingerprint, source_kind)
);
CREATE TABLE IF NOT EXISTS reality_internal.isolate_ppf_historical_source_choice_v1(
 scope_fingerprint text PRIMARY KEY REFERENCES reality_internal.isolate_ppf_historical_source_scope_v1,
 grant_id uuid NOT NULL UNIQUE DEFAULT gen_random_uuid(),
 approved_at timestamptz NOT NULL,
 expires_at timestamptz NOT NULL CHECK(expires_at>approved_at AND expires_at<=approved_at+interval '30 minutes'),
 revoked_at timestamptz
);
ALTER TABLE reality_internal.isolate_ppf_historical_source_scope_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE reality_internal.isolate_ppf_historical_source_choice_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_ppf_historical_source_scope_v1,
 reality_internal.isolate_ppf_historical_source_choice_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_isolate_ppf_historical_source_grant_v1(
 p_owner uuid,p_review text,p_scope text,p_deployment text,p_revision text,p_kind text,p_action text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fn$
DECLARE
 w reality_internal.isolate_ppf_historical_source_scope_v1%ROWTYPE;
 c reality_internal.isolate_ppf_historical_source_choice_v1%ROWTYPE;
 now_at timestamptz;
 state text;
BEGIN
 IF p_action IS NULL OR p_action NOT IN ('inspect','approve','read','revoke') THEN RETURN NULL;END IF;
 SELECT * INTO w FROM reality_internal.isolate_ppf_historical_source_scope_v1
 WHERE scope_fingerprint=p_scope AND review_fingerprint=p_review AND owner_id=p_owner
   AND qualification_deployment_id=p_deployment AND qualification_revision=p_revision
   AND source_kind=p_kind FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL;END IF;
 now_at:=clock_timestamp();
 SELECT * INTO c FROM reality_internal.isolate_ppf_historical_source_choice_v1 WHERE scope_fingerprint=p_scope;
 IF p_action='revoke' AND c.grant_id IS NOT NULL AND c.revoked_at IS NULL THEN
  UPDATE reality_internal.isolate_ppf_historical_source_choice_v1 SET revoked_at=now_at WHERE scope_fingerprint=p_scope
   RETURNING * INTO STRICT c;
 END IF;
 IF p_action='approve' AND c.grant_id IS NULL AND w.revoked_at IS NULL AND w.expires_at>now_at THEN
  INSERT INTO reality_internal.isolate_ppf_historical_source_choice_v1(scope_fingerprint,approved_at,expires_at)
  VALUES(p_scope,now_at,least(w.expires_at,now_at+interval '30 minutes')) RETURNING * INTO STRICT c;
 END IF;
 state:=CASE WHEN w.revoked_at IS NOT NULL OR c.revoked_at IS NOT NULL THEN 'REVOKED'
   WHEN w.expires_at<=now_at OR c.expires_at<=now_at THEN 'EXPIRED'
   WHEN c.grant_id IS NOT NULL THEN 'CURRENT' ELSE 'AVAILABLE' END;
 RETURN jsonb_build_object('owner_id',w.owner_id,'review_fingerprint',w.review_fingerprint,
  'scope_fingerprint',w.scope_fingerprint,'qualification_deployment_id',w.qualification_deployment_id,
  'qualification_revision',w.qualification_revision,'source_kind',w.source_kind,
  'status',state,'grant_id',CASE WHEN state='CURRENT' THEN c.grant_id ELSE NULL END,
  'expires_at',CASE WHEN state='CURRENT' THEN c.expires_at ELSE w.expires_at END,
  'read_only',true,'performed_source_read',false,'execution_authorized',false,
  'installation_authorized',false,'original_reopened',false,'production_changed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_isolate_ppf_historical_source_grant_v1(uuid,text,text,text,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_ppf_historical_source_grant_v1(uuid,text,text,text,text,text,text)
 TO service_role;

-- The legacy verifier RPC still checks its own independent allowance, scope
-- revision, exact target and durable idempotency. This wrapper adds a second
-- current-historical-grant guard in the same transaction as native read/write.
CREATE OR REPLACE FUNCTION public.reality_isolate_ppf_historical_outcome_v1(
 p_owner uuid,p_review text,p_scope text,p_deployment text,p_revision text,p_grant uuid,
 p_capability text,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fn$
DECLARE g jsonb;
BEGIN
 IF p_phase IS NULL OR p_phase NOT IN ('target','allowance','replay','record') THEN RETURN NULL;END IF;
 g:=public.reality_isolate_ppf_historical_source_grant_v1(
  p_owner,p_review,p_scope,p_deployment,p_revision,'acceptance','read');
 IF g->>'status' IS DISTINCT FROM 'CURRENT' OR g->>'grant_id' IS DISTINCT FROM p_grant::text THEN RETURN NULL;END IF;
 RETURN public.reality_isolate_external_outcome_verifier_v1(
  p_capability,p_owner,p_target,p_receipt,p_phase,p_payload);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_isolate_ppf_historical_outcome_v1(uuid,text,text,text,text,uuid,text,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_ppf_historical_outcome_v1(uuid,text,text,text,text,uuid,text,uuid,text,text,jsonb)
 TO service_role;
