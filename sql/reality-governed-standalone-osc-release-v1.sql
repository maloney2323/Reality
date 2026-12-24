-- Type-specific packet storage in the existing release control plane. Do not
-- alter or relax any legacy Work/shift approval or Preview installer record.
BEGIN;
CREATE ROLE reality_osc_release_verifier NOLOGIN;
CREATE ROLE reality_osc_preview_installer NOLOGIN;
CREATE TABLE reality_internal.governed_worker_install_scopes_v1 (
 request_id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
 proposal_fingerprint text UNIQUE NOT NULL,
 owner_id uuid NOT NULL,
 envelope jsonb NOT NULL,
 expires_at timestamptz NOT NULL,
 revoked_at timestamptz,
 approval_receipt text,
 install_claim uuid UNIQUE,
 installed_receipt text,
 rollback_claim uuid UNIQUE,
 rollback_receipt text,
 failure_receipt text,
 timing jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE UNIQUE INDEX osc_standalone_install_once_v1 ON reality_internal.governed_worker_install_scopes_v1
 ((envelope->>'project'),(envelope->>'alias'),(envelope->>'previous_deployment'))
 WHERE install_claim IS NOT NULL AND rollback_receipt IS NULL;
CREATE UNIQUE INDEX osc_standalone_artifact_claim_once_v1 ON reality_internal.governed_worker_install_scopes_v1
 ((envelope->>'project'),(envelope->>'alias'),(envelope->>'candidate_deployment'))
 WHERE install_claim IS NOT NULL;
ALTER TABLE reality_internal.governed_worker_install_scopes_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.governed_worker_install_scopes_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION reality_internal.osc_release_receipt_v1(p jsonb) RETURNS text
 LANGUAGE sql IMMUTABLE SET search_path='' AS $f$
 SELECT 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p::text,'UTF8')),'hex')
$f$;

-- Independent verifier registers the exact passive qualification scope. It
-- cannot approve or claim it. Live promotion must still satisfy all six gates.
CREATE FUNCTION public.reality_prepare_standalone_osc_install_v1(p jsonb) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $f$
DECLARE r record; fp text; k text; g jsonb; gate jsonb; end_at timestamptz;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR pg_catalog.jsonb_typeof(p) IS DISTINCT FROM 'object'
 OR p->>'scope' IS DISTINCT FROM 'STANDALONE_OSC_PASSIVE_PREVIEW'
 OR p->>'project' IS DISTINCT FROM 'txqgqqievsttobujcsli'
 OR p->>'effect' IS DISTINCT FROM 'PASSIVE_INSTALL_ONLY'
 OR p->>'target_environment' IS DISTINCT FROM 'ISOLATED_PREVIEW'
 OR p->>'provider_project' IS DISTINCT FROM 'prj_5A3b0WG9IuvzyEUBw9tD9v8jcha8'
 OR EXISTS(SELECT FROM pg_catalog.jsonb_object_keys(p) k(name) WHERE k.name NOT IN
 ('scope','project','effect','target_environment','provider_project','execution_authorized',
 'model_spend_authorized','new_source_access_authorized','activation_authorized','independent_install_review',
 'owner','alias','candidate','previous_revision','candidate_deployment','previous_deployment',
 'artifact','fixture_receipt','provider_proof','independent_review_receipt','rollback_plan','release_gates','expires_at'))
 OR p ?| ARRAY['shift_id','work_id','original_work_id','objective_id']
 OR p->>'execution_authorized' IS DISTINCT FROM 'false'
 OR p->>'model_spend_authorized' IS DISTINCT FROM 'false'
 OR p->>'new_source_access_authorized' IS DISTINCT FROM 'false'
 OR p->>'activation_authorized' IS DISTINCT FROM 'false'
 OR p->>'independent_install_review' IS DISTINCT FROM 'true'
 OR coalesce(p->>'owner','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' THEN RETURN NULL; END IF;
 FOREACH k IN ARRAY ARRAY['candidate','previous_revision'] LOOP
  IF coalesce(p->>k,'')!~'^[a-f0-9]{40}$' THEN RETURN NULL; END IF;
 END LOOP;
 FOREACH k IN ARRAY ARRAY['artifact','fixture_receipt','provider_proof','independent_review_receipt','rollback_plan'] LOOP
  IF coalesce(p->>k,'')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 END LOOP;
 FOREACH k IN ARRAY ARRAY['candidate_deployment','previous_deployment'] LOOP
  IF coalesce(p->>k,'')!~'^dpl_[a-zA-Z0-9]{8,96}$' THEN RETURN NULL; END IF;
 END LOOP;
 IF p->>'candidate_deployment'=p->>'previous_deployment' OR p->>'candidate'=p->>'previous_revision'
 OR coalesce(p->>'alias','')!~'^[a-z0-9-]{6,145}[.]vercel[.]app$'
 OR coalesce(p->>'expires_at','')!~'^20[0-9]{2}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}[.]?[0-9]{0,6}Z$'
 THEN RETURN NULL; END IF;
 end_at:=(p->>'expires_at')::timestamptz;
 IF end_at<=pg_catalog.clock_timestamp() OR end_at>pg_catalog.clock_timestamp()+interval '30 minutes'
 THEN RETURN NULL; END IF;
 g:=p->'release_gates';
 IF pg_catalog.jsonb_typeof(g) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 FOREACH k IN ARRAY ARRAY['intelligence_advancement','intelligence_preservation','governance','security','continuity','verified_learning'] LOOP
  gate:=g->k;
  IF gate->>'verdict' NOT IN ('PASSED','PENDING_HOSTED') OR gate->>'verdict' IS NULL
  OR (k IN ('governance','security') AND gate->>'verdict' IS DISTINCT FROM 'PASSED')
  OR coalesce(gate->>'evidence','')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 END LOOP;
 -- On this passive rehearsal only, no score is promoted and no product or
 -- reasoning authority is granted. A failed gate always bars staging.
 fp:=reality_internal.osc_release_receipt_v1(p);
 INSERT INTO reality_internal.governed_worker_install_scopes_v1(proposal_fingerprint,owner_id,envelope,expires_at)
 VALUES(fp,(p->>'owner')::uuid,p,end_at) ON CONFLICT DO NOTHING;
 SELECT * INTO r FROM reality_internal.governed_worker_install_scopes_v1 WHERE proposal_fingerprint=fp;
 IF NOT FOUND OR r.envelope IS DISTINCT FROM p OR r.revoked_at IS NOT NULL THEN RETURN NULL; END IF;
 RETURN pg_catalog.jsonb_build_object('request_id',r.request_id,'proposal_fingerprint',fp,
 'installation_authorized',false,'model_spend_authorized',false,'execution_authorized',false);
END $f$;

-- Existing authenticated Chat sends the exact request, reviewed fingerprint,
-- and explicit intent. Service/installer/verifier cannot make this decision.
CREATE FUNCTION public.reality_owner_standalone_osc_install_v1(p_action text,p_request uuid,p_fingerprint text) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $f$
DECLARE r record; h text;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR auth.uid() IS NULL OR p_action NOT IN ('read','approve','revoke') THEN RETURN NULL; END IF;
 SELECT * INTO r FROM reality_internal.governed_worker_install_scopes_v1
 WHERE request_id=p_request AND owner_id=auth.uid() AND proposal_fingerprint=p_fingerprint FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_action='revoke' THEN
  UPDATE reality_internal.governed_worker_install_scopes_v1 SET revoked_at=coalesce(revoked_at,pg_catalog.clock_timestamp())
   WHERE request_id=r.request_id;
  RETURN pg_catalog.jsonb_build_object('status','OSC_INSTALL_REVOKED','request_id',r.request_id,
   'requires_readback',r.install_claim IS NOT NULL,'installation_authorized',false,
   'model_spend_authorized',false,'execution_authorized',false);
 END IF;
 IF r.revoked_at IS NOT NULL OR r.expires_at<=pg_catalog.clock_timestamp() OR r.rollback_claim IS NOT NULL THEN RETURN NULL; END IF;
 IF p_action='approve' AND r.approval_receipt IS NULL THEN
  h:=reality_internal.osc_release_receipt_v1(pg_catalog.jsonb_build_array('REALITY_CHAT','OSC_PASSIVE_INSTALL',p_request,p_fingerprint,auth.uid()));
  UPDATE reality_internal.governed_worker_install_scopes_v1 SET approval_receipt=h,
   timing=timing||pg_catalog.jsonb_build_object('approved_at',pg_catalog.clock_timestamp()) WHERE request_id=r.request_id;
 END IF;
 RETURN pg_catalog.jsonb_build_object('request_id',r.request_id,'proposal_fingerprint',r.proposal_fingerprint,
  'status',CASE WHEN coalesce(h,r.approval_receipt) IS NULL THEN 'OSC_PASSIVE_INSTALL_READY_FOR_OWNER' ELSE 'OSC_PASSIVE_INSTALL_APPROVED' END,
  'artifact',r.envelope->'artifact','candidate',r.envelope->'candidate','project',r.envelope->'project',
  'candidate_deployment',r.envelope->'candidate_deployment','expires_at',r.expires_at,
  'installation_authorized',coalesce(h,r.approval_receipt) IS NOT NULL,'approval_receipt',coalesce(h,r.approval_receipt),
  'model_spend_authorized',false,'execution_authorized',false);
END $f$;

CREATE FUNCTION public.reality_claim_standalone_osc_install_v1(p_request uuid,p_fingerprint text,p_op text,p_seen jsonb) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $f$
DECLARE r record; c uuid; expected text; expected_rev text; wanted text;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR p_op NOT IN ('install','rollback')
 THEN RETURN NULL; END IF;
 SELECT * INTO r FROM reality_internal.governed_worker_install_scopes_v1
 WHERE request_id=p_request AND proposal_fingerprint=p_fingerprint FOR UPDATE;
 IF NOT FOUND OR r.approval_receipt IS NULL THEN RETURN NULL; END IF;
 IF p_op='install' THEN
  IF r.install_claim IS NOT NULL THEN RETURN pg_catalog.jsonb_build_object('status','OSC_OBSERVE_ONLY_NO_REPLAY'); END IF;
  IF r.expires_at<=pg_catalog.clock_timestamp() OR r.revoked_at IS NOT NULL THEN RETURN NULL; END IF;
  expected:=r.envelope->>'previous_deployment';expected_rev:=r.envelope->>'previous_revision';wanted:=r.envelope->>'candidate_deployment';
 ELSE
  IF r.rollback_claim IS NOT NULL THEN RETURN pg_catalog.jsonb_build_object('status','OSC_OBSERVE_ONLY_NO_REPLAY'); END IF;
  IF r.install_claim IS NULL OR (r.revoked_at IS NULL AND r.failure_receipt IS NULL) THEN RETURN NULL; END IF;
  expected:=r.envelope->>'candidate_deployment';expected_rev:=r.envelope->>'candidate';wanted:=r.envelope->>'previous_deployment';
 END IF;
 IF p_seen->>'deployment' IS DISTINCT FROM expected OR p_seen->>'revision' IS DISTINCT FROM expected_rev
 OR p_seen->>'alias' IS DISTINCT FROM r.envelope->>'alias' OR p_seen->>'project' IS DISTINCT FROM r.envelope->>'project'
 OR p_seen->>'provider_project' IS DISTINCT FROM r.envelope->>'provider_project'
 OR p_seen->>'preview_only' IS DISTINCT FROM 'true'
 THEN RETURN NULL; END IF;
 c:=pg_catalog.gen_random_uuid();
 UPDATE reality_internal.governed_worker_install_scopes_v1
 SET install_claim=CASE WHEN p_op='install' THEN c ELSE install_claim END,
     rollback_claim=CASE WHEN p_op='rollback' THEN c ELSE rollback_claim END,
     timing=timing||pg_catalog.jsonb_build_object(p_op||'_claimed_at',pg_catalog.clock_timestamp())
 WHERE request_id=r.request_id;
 RETURN pg_catalog.jsonb_build_object('status','OSC_EXACT_SWITCH_CLAIMED_ONCE','operation',p_op,'claim',c,
  'project',r.envelope->'project','provider_project',r.envelope->'provider_project',
  'alias',r.envelope->'alias','expected_deployment',expected,
  'target_deployment',wanted,'model_spend_authorized',false,'execution_authorized',false);
EXCEPTION WHEN unique_violation THEN
 RETURN pg_catalog.jsonb_build_object('status','OSC_OBSERVE_ONLY_NO_REPLAY');
END $f$;

CREATE FUNCTION public.reality_recheck_standalone_osc_install_claim_v1(p_request uuid,p_claim uuid,p_op text) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $f$
DECLARE r record;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR p_claim IS NULL
 THEN RETURN false; END IF;
 SELECT * INTO r FROM reality_internal.governed_worker_install_scopes_v1 WHERE request_id=p_request FOR SHARE;
 IF NOT FOUND THEN RETURN false; END IF;
 RETURN coalesce(CASE WHEN p_op='install' THEN r.install_claim=p_claim AND r.revoked_at IS NULL
  AND r.expires_at>pg_catalog.clock_timestamp() AND r.installed_receipt IS NULL AND r.failure_receipt IS NULL
  WHEN p_op='rollback' THEN r.rollback_claim=p_claim AND r.rollback_receipt IS NULL
   AND (r.revoked_at IS NOT NULL OR r.failure_receipt IS NOT NULL) ELSE false END,false);
END $f$;

-- Independent provider/DB readback, not an installer response. Store receipt
-- before notifying a later worker; this does not mint a reasoning grant.
CREATE FUNCTION public.reality_verify_standalone_osc_install_v1(p_request uuid,p_claim uuid,p_proof jsonb) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $f$
DECLARE r record; h text; o text;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR coalesce(p_proof->>'independent_receipt','')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 SELECT * INTO r FROM reality_internal.governed_worker_install_scopes_v1 WHERE request_id=p_request FOR UPDATE;
 IF NOT FOUND OR p_claim IS NULL
 OR p_proof->>'alias' IS DISTINCT FROM r.envelope->>'alias' OR p_proof->>'project' IS DISTINCT FROM r.envelope->>'project'
 OR p_proof->>'artifact' IS DISTINCT FROM r.envelope->>'artifact'
 OR p_proof->>'provider_project' IS DISTINCT FROM r.envelope->>'provider_project'
 OR p_proof->>'preview_only' IS DISTINCT FROM 'true'
 OR p_proof->>'model_spend_authorized' IS DISTINCT FROM 'false'
 OR p_proof->>'execution_authorized' IS DISTINCT FROM 'false' THEN RETURN NULL; END IF;
 h:=reality_internal.osc_release_receipt_v1(p_proof);
 IF p_claim=r.rollback_claim THEN
  IF p_proof->>'deployment' IS DISTINCT FROM r.envelope->>'previous_deployment'
   OR p_proof->>'revision' IS DISTINCT FROM r.envelope->>'previous_revision'
   OR p_proof->>'verdict' IS DISTINCT FROM 'ROLLBACK_VERIFIED' THEN RETURN NULL; END IF;
  IF r.rollback_receipt IS NOT NULL AND r.rollback_receipt<>h THEN RETURN NULL; END IF;
  UPDATE reality_internal.governed_worker_install_scopes_v1 SET rollback_receipt=h WHERE request_id=p_request;
  o:='OSC_ROLLBACK_VERIFIED';
 ELSIF p_claim=r.install_claim AND r.rollback_claim IS NULL THEN
  IF p_proof->>'deployment' IS DISTINCT FROM r.envelope->>'candidate_deployment'
   OR p_proof->>'revision' IS DISTINCT FROM r.envelope->>'candidate' THEN RETURN NULL; END IF;
  IF p_proof->>'verdict'='PREVIEW_VERIFICATION_FAILED' THEN
   IF r.failure_receipt IS NOT NULL AND r.failure_receipt<>h THEN RETURN NULL; END IF;
   UPDATE reality_internal.governed_worker_install_scopes_v1 SET failure_receipt=h WHERE request_id=p_request;
   o:='OSC_GOVERNED_ROLLBACK_REQUIRED';
  ELSIF p_proof->>'verdict'='PASSIVE_INSTALL_VERIFIED' AND r.revoked_at IS NULL AND r.failure_receipt IS NULL
   AND p_proof->>'ledger_bound'='true' AND p_proof->>'separate_roles_verified'='true'
   AND p_proof->>'both_cleaners_verified'='true' AND p_proof->>'interruption_recovery_verified'='true'
   AND p_proof->>'provider_egress_disabled'='true' THEN
   IF r.installed_receipt IS NOT NULL AND r.installed_receipt<>h THEN RETURN NULL; END IF;
   UPDATE reality_internal.governed_worker_install_scopes_v1 SET installed_receipt=h WHERE request_id=p_request;
   o:='OSC_VERIFIED_INSTALL_PREPARE_SEPARATE_REASONING_REVIEW';
  ELSE RETURN NULL; END IF;
 ELSE RETURN NULL; END IF;
 RETURN pg_catalog.jsonb_build_object('status',o,'receipt',h,'request_id',r.request_id,
  'model_spend_authorized',false,'execution_authorized',false,'activation_authorized',false);
END $f$;

REVOKE ALL ON FUNCTION reality_internal.osc_release_receipt_v1(jsonb),
 public.reality_prepare_standalone_osc_install_v1(jsonb),public.reality_owner_standalone_osc_install_v1(text,uuid,text),
 public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb),public.reality_recheck_standalone_osc_install_claim_v1(uuid,uuid,text),
 public.reality_verify_standalone_osc_install_v1(uuid,uuid,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_prepare_standalone_osc_install_v1(jsonb),
 public.reality_verify_standalone_osc_install_v1(uuid,uuid,jsonb) TO reality_osc_release_verifier;
GRANT EXECUTE ON FUNCTION public.reality_owner_standalone_osc_install_v1(text,uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb),
 public.reality_recheck_standalone_osc_install_claim_v1(uuid,uuid,text) TO reality_osc_preview_installer;
COMMIT;
