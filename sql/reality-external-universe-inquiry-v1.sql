-- Bind persisted provider evidence to the existing standalone inquiry. No
-- grant, credential, calendar change, shift, or job is issued by this binding.
CREATE TABLE IF NOT EXISTS reality_internal.external_universe_inquiry_v1 (
 event_id uuid PRIMARY KEY REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 claim_id uuid NOT NULL,
 claim_until timestamptz NOT NULL,
 snapshot_sha256 text,
 receipt jsonb
);
ALTER TABLE reality_internal.external_universe_inquiry_v1
 ADD COLUMN IF NOT EXISTS offered_event_id uuid REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 ADD COLUMN IF NOT EXISTS selected_read_sha256 text,
 ADD COLUMN IF NOT EXISTS offer_fresh_read boolean NOT NULL DEFAULT false,
 ADD COLUMN IF NOT EXISTS fresh_read_id uuid,
 ADD COLUMN IF NOT EXISTS fresh_read_observation jsonb,
 ADD COLUMN IF NOT EXISTS source_scope_id uuid,
 ADD COLUMN IF NOT EXISTS source_scope_revision text,
 ADD COLUMN IF NOT EXISTS grant_activated_at timestamptz;
REVOKE ALL ON TABLE reality_internal.external_universe_inquiry_v1 FROM PUBLIC,anon,authenticated,service_role;

-- Only the independently controlled verifier may populate this private
-- projection. There is no write phase on the Universe or Calendar RPC.
CREATE TABLE IF NOT EXISTS reality_internal.external_universe_verified_readback_v1(
 target_event_id uuid PRIMARY KEY REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 verifier_readback jsonb NOT NULL CHECK(jsonb_typeof(verifier_readback)='object'),
 external_observation jsonb NOT NULL CHECK(jsonb_typeof(external_observation)='object')
);
-- Provider verification time is not the time Universe could first know it.
-- Backfilled receipts become available now, never in a historical replay.
ALTER TABLE reality_internal.external_universe_verified_readback_v1
 ADD COLUMN IF NOT EXISTS recorded_at timestamptz NOT NULL DEFAULT clock_timestamp();
ALTER TABLE reality_internal.external_universe_verified_readback_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.external_universe_verified_readback_v1 FROM PUBLIC,anon,authenticated,service_role;


-- Durable source binding for already authorized, non-Calendar observations.
-- Only a trusted intake transaction may populate this relation. It is not
-- an approval endpoint, credentials store, or fallback for Calendar.
CREATE TABLE IF NOT EXISTS reality_internal.external_observation_source_scope_v1(
 event_id uuid PRIMARY KEY REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 owner_id uuid NOT NULL,
 source_system text NOT NULL CHECK(source_system ~ '^[a-z][a-z0-9-]{1,63}$' AND source_system<>'google-calendar'),
 source_ref text NOT NULL CHECK(length(source_ref) BETWEEN 12 AND 1024),
 evidence_receipt_sha256 text NOT NULL CHECK(evidence_receipt_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 scope_id uuid NOT NULL,
 scope_revision text NOT NULL CHECK(scope_revision ~ '^sha256:[0-9a-f]{64}$'),
 grant_activated_at timestamptz NOT NULL,
 expires_at timestamptz NOT NULL,
 revoked_at timestamptz
);
ALTER TABLE reality_internal.external_observation_source_scope_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.external_observation_source_scope_v1 FROM PUBLIC,anon,authenticated,service_role;

-- Resolve exact evidence admission at the same boundary for inquiry,
-- verifier read/write, and learning. Lock the live source basis before
-- taking the owner grant lock; Calendar page delivery uses that order.
CREATE OR REPLACE FUNCTION reality_internal.read_external_observation_source_scope_v1(
 p_event uuid,p_owner uuid,p_receipt text
) RETURNS TABLE(scope_id uuid,scope_revision text,grant_activated_at timestamptz,
 expires_at timestamptz,calendar_connection_id uuid)
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $src$
DECLARE a reality_internal.external_business_observation_outbox_v1%rowtype;
BEGIN
 SELECT * INTO a FROM reality_internal.external_business_observation_outbox_v1 e
 WHERE e.event_id=p_event AND e.owner_id=p_owner AND e.evidence_receipt_sha256=p_receipt;
 IF NOT FOUND THEN RETURN; END IF;
 IF a.source_provider='google-calendar' THEN
  RETURN QUERY SELECT w.channel_id,w.channel_revision,w.grant_activated_at,w.expires_at,w.connection_id
  FROM reality_internal.calendar_evidence_wake_v1 q
  JOIN reality_internal.calendar_evidence_watch_v1 w ON w.channel_id=q.channel_id
  WHERE q.wake_sha256=a.intake_wake_sha256 AND w.owner_id=a.owner_id
   AND q.envelope->>'channel_revision'=w.channel_revision AND w.revoked_at IS NULL
   AND w.expires_at>pg_catalog.clock_timestamp() FOR SHARE OF w NOWAIT;
 ELSE
  RETURN QUERY SELECT b.scope_id,b.scope_revision,b.grant_activated_at,b.expires_at,NULL::uuid
  FROM reality_internal.external_observation_source_scope_v1 b
  WHERE b.event_id=a.event_id AND b.owner_id=a.owner_id AND b.source_system=a.source_provider
   AND b.source_ref=a.source_ref AND b.evidence_receipt_sha256=a.evidence_receipt_sha256
   AND pg_catalog.starts_with(a.source_ref,'provider:'||b.source_system||':')
   AND pg_catalog.length(a.source_ref)>pg_catalog.length('provider:'||b.source_system||':')
   AND b.revoked_at IS NULL AND b.expires_at>pg_catalog.clock_timestamp() FOR SHARE OF b NOWAIT;
 END IF;
END $src$;
REVOKE ALL ON FUNCTION reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- Exact target read for the independently controlled verifier. This is
-- evidence about the observation, not authorization to query another source.
CREATE OR REPLACE FUNCTION reality_internal.read_external_outcome_verification_target_v1(
 p_owner uuid,p_event uuid,p_receipt text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $target$
 SELECT pg_catalog.jsonb_build_object('status','EXACT_EXTERNAL_VERIFICATION_TARGET_CURRENT',
  'owner_id',a.owner_id,'target_observation_id',a.event_id,'target_receipt_sha256',a.evidence_receipt_sha256,
  'target_claim_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    pg_catalog.to_json(a.observation)::text,'UTF8')),'hex'),
  'target_source_system',a.source_provider,'target_source_ref',a.source_ref,
  'target_known_at',a.known_at,'read_only',true,'execution_authorized',false)
 FROM reality_internal.external_business_observation_outbox_v1 a
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
   a.event_id,a.owner_id,a.evidence_receipt_sha256) w ON true
 JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=a.owner_id
  AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
 WHERE a.owner_id=p_owner AND a.event_id=p_event AND a.evidence_receipt_sha256=p_receipt
  AND a.known_at<=pg_catalog.clock_timestamp()
  AND pg_catalog.length(pg_catalog.btrim(a.observation)) BETWEEN 1 AND 500
  AND pg_catalog.length(a.observation)<=500 AND g.enabled AND g.expires_at>pg_catalog.clock_timestamp()
  AND w.expires_at>pg_catalog.clock_timestamp()
 FOR SHARE OF g NOWAIT
$target$;
REVOKE ALL ON FUNCTION reality_internal.read_external_outcome_verification_target_v1(uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- Private Independent Verifier return. Caller must be the trusted verifier
-- reading a separately authorized source, not Calendar, Universe, or a model.
CREATE OR REPLACE FUNCTION reality_internal.record_independent_external_outcome_v1(
 p_owner uuid,p_event uuid,p_proof jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $verify$
DECLARE
 a reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 o jsonb; v jsonb; saved jsonb; checked timestamptz; actual timestamptz; claim_sha text;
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
 BEGIN
  checked:=(p_proof->>'verified_at')::timestamptz;
  IF p_proof?'actual_event_at' THEN
   IF p_proof->>'source_system' IS DISTINCT FROM 'github-actions'
    OR coalesce(p_proof->>'actual_event_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$' THEN RETURN NULL; END IF;
   actual:=(p_proof->>'actual_event_at')::timestamptz;
   IF actual>checked THEN RETURN NULL; END IF;
  END IF;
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
 PERFORM 1 FROM reality_internal.owner_routine_delegations_v1
 WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
  AND activated_at=w.grant_activated_at AND expires_at>pg_catalog.clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;

 o:=jsonb_build_object('owner_id',p_owner,'source_ref',a.source_ref,'observation_id',p_event,
  'receipt_sha256',a.evidence_receipt_sha256,'claim',a.observation,
  'known_at',a.known_at,'effective_at',CASE WHEN a.effective_at<=a.known_at THEN a.effective_at END,
  'source_read_authorized',true);
 v:=jsonb_build_object('owner_id',p_owner,'source_ref',p_proof->>'source_ref','standing','CURRENT_VERIFIED',
  'receipt_sha256','sha256:'||encode(sha256(convert_to((jsonb_build_array(p_event,a.evidence_receipt_sha256,
    claim_sha,p_proof->>'source_system',p_proof->>'source_ref',p_proof->>'source_receipt_sha256',
    p_proof->>'outcome_check',checked)||
    CASE WHEN actual IS NULL THEN '[]'::jsonb ELSE jsonb_build_array(actual) END)::text,'UTF8')),'hex'),
  'source_system',p_proof->>'source_system','source_receipt_sha256',p_proof->>'source_receipt_sha256',
  'target_observation_id',p_event,'target_receipt_sha256',a.evidence_receipt_sha256,
  'disposition',CASE WHEN p_proof->>'outcome_check'='MATCH' THEN 'CONFIRMED' ELSE 'DISPROVEN' END,
  'read_only',true,'target_claim_sha256',claim_sha,'verified_at',checked,
  'execution_authorized',false,'source_read_authorized',true,'schema','reality-independent-external-outcome-readback-v1')||
   CASE WHEN actual IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('actual_event_at',actual) END;
 INSERT INTO reality_internal.external_universe_verified_readback_v1(target_event_id,external_observation,verifier_readback)
 VALUES(p_event,o,v||jsonb_build_object('verification_id',pg_catalog.gen_random_uuid())) ON CONFLICT DO NOTHING;
 SELECT verifier_readback INTO saved FROM reality_internal.external_universe_verified_readback_v1
 WHERE target_event_id=p_event AND external_observation=o;
 -- Retry can recover the same receipt, never overwrite or revive it.
 IF (saved-'verification_id') IS DISTINCT FROM v THEN RETURN NULL; END IF;
 RETURN saved;
END $verify$;
REVOKE ALL ON FUNCTION reality_internal.record_independent_external_outcome_v1(uuid,uuid,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

-- Independently scoped source consent for the existing verifier. This table
-- has no delivery or approval RPC; a trusted owner approval path provisions
-- it before runtime. Evidence readers cannot manufacture a grant.
CREATE TABLE IF NOT EXISTS reality_internal.external_outcome_source_allowance_v1(
 source_grant_id uuid PRIMARY KEY,
 owner_id uuid NOT NULL,
 target_observation_id uuid NOT NULL REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 target_receipt_sha256 text NOT NULL CHECK(target_receipt_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 target_claim_sha256 text NOT NULL CHECK(target_claim_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 source_system text NOT NULL CHECK(source_system ~ '^[a-z][a-z0-9-]{1,63}$'),
 source_ref text NOT NULL CHECK(length(source_ref) BETWEEN 12 AND 1024
   AND starts_with(source_ref,'provider:'||source_system||':')),
 expires_at timestamptz NOT NULL,
 revoked_at timestamptz
);
ALTER TABLE reality_internal.external_outcome_source_allowance_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.external_outcome_source_allowance_v1 FROM PUBLIC,anon,authenticated,service_role;

-- One-time, separately provisioned authorization to challenge a particular durable verdict.
ALTER TABLE reality_internal.external_outcome_source_allowance_v1
 ADD COLUMN IF NOT EXISTS revalidation_of_receipt_sha256 text
  CHECK(revalidation_of_receipt_sha256 ~ '^sha256:[0-9a-f]{64}$');

CREATE TABLE IF NOT EXISTS reality_internal.external_outcome_verdict_correction_v1(
 correction_id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
 owner_id uuid NOT NULL,
 target_event_id uuid NOT NULL REFERENCES reality_internal.external_universe_verified_readback_v1(target_event_id),
 source_grant_id uuid NOT NULL UNIQUE REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id),
 prior_verifier_receipt_sha256 text NOT NULL,
 receipt_sha256 text NOT NULL UNIQUE,
 proof jsonb NOT NULL,
 known_at timestamptz NOT NULL,
 UNIQUE(target_event_id,prior_verifier_receipt_sha256)
);
ALTER TABLE reality_internal.external_outcome_verdict_correction_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.external_outcome_verdict_correction_v1 FROM PUBLIC,anon,authenticated,service_role;


-- An admitted non-Calendar observation can challenge earlier knowledge.
-- This inbox is not a verifier verdict, reasoner lease, or authority to read.
CREATE TABLE IF NOT EXISTS reality_internal.external_verifier_recheck_candidate_v1(
  trigger_event_id uuid NOT NULL REFERENCES reality_internal.external_observation_source_scope_v1(event_id),
  previous_event_id uuid NOT NULL REFERENCES reality_internal.external_universe_verified_readback_v1(target_event_id),
  owner_id uuid NOT NULL,
  source_scope_id uuid NOT NULL,
  source_scope_revision text NOT NULL,
  grant_activated_at timestamptz NOT NULL,
  new_evidence_receipt_sha256 text NOT NULL,
  verdict_receipt_sha256 text NOT NULL,
  known_at timestamptz NOT NULL,
  PRIMARY KEY(trigger_event_id,verdict_receipt_sha256),
  CHECK(trigger_event_id<>previous_event_id)
);
ALTER TABLE reality_internal.external_verifier_recheck_candidate_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.external_verifier_recheck_candidate_v1 FROM PUBLIC,anon,authenticated,service_role;
CREATE INDEX IF NOT EXISTS external_verifier_prior_scope_v1
 ON reality_internal.external_observation_source_scope_v1
  (owner_id,scope_id,scope_revision,grant_activated_at,source_system,source_ref,event_id)
 WHERE revoked_at IS NULL;

CREATE OR REPLACE FUNCTION reality_internal.stage_external_verifier_recheck_candidates_v1()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $recheck$
DECLARE
  a reality_internal.external_business_observation_outbox_v1%rowtype;
  seen timestamptz:=clock_timestamp();
BEGIN
  IF NEW.revoked_at IS NOT NULL OR NEW.expires_at<=seen THEN RETURN NEW; END IF;
  SELECT * INTO a FROM reality_internal.external_business_observation_outbox_v1 q
    WHERE q.event_id=NEW.event_id AND q.owner_id=NEW.owner_id AND q.source_provider=NEW.source_system
      AND q.source_ref=NEW.source_ref AND q.evidence_receipt_sha256=NEW.evidence_receipt_sha256
      AND q.known_at<=seen AND q.known_at>=NEW.grant_activated_at
      AND starts_with(q.source_ref,'provider:'||q.source_provider||':')
      AND length(q.source_ref)>length('provider:'||q.source_provider||':')
      AND length(q.observation)<=500 AND length(btrim(q.observation)) BETWEEN 1 AND 500;
  IF NOT FOUND OR NOT EXISTS(
    SELECT 1 FROM reality_internal.owner_routine_delegations_v1 g
      WHERE g.owner_id=NEW.owner_id AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
        AND g.activated_at=NEW.grant_activated_at AND g.enabled AND g.expires_at>seen
  ) THEN RETURN NEW; END IF;
  INSERT INTO reality_internal.external_verifier_recheck_candidate_v1(
    trigger_event_id,previous_event_id,owner_id,source_scope_id,source_scope_revision,
    grant_activated_at,new_evidence_receipt_sha256,verdict_receipt_sha256,known_at)
  SELECT NEW.event_id,p.target_event_id,NEW.owner_id,NEW.scope_id,NEW.scope_revision,
    NEW.grant_activated_at,NEW.evidence_receipt_sha256,p.verifier_readback->>'receipt_sha256',seen
  FROM reality_internal.external_observation_source_scope_v1 b
  JOIN reality_internal.external_universe_verified_readback_v1 p ON p.target_event_id=b.event_id
  JOIN reality_internal.external_business_observation_outbox_v1 old_event
    ON old_event.event_id=b.event_id AND old_event.owner_id=b.owner_id
    AND old_event.source_provider=b.source_system AND old_event.source_ref=b.source_ref
    AND old_event.evidence_receipt_sha256=b.evidence_receipt_sha256
  WHERE b.owner_id=NEW.owner_id AND b.scope_id=NEW.scope_id AND b.scope_revision=NEW.scope_revision
    AND b.grant_activated_at=NEW.grant_activated_at AND b.source_system=NEW.source_system AND b.source_ref=NEW.source_ref
    AND b.event_id<>NEW.event_id AND b.revoked_at IS NULL AND b.expires_at>seen
    AND old_event.known_at<a.known_at AND p.recorded_at<a.known_at
    AND old_event.observation<>a.observation AND old_event.evidence_receipt_sha256<>a.evidence_receipt_sha256
    AND p.verifier_readback->>'standing'='CURRENT_VERIFIED'
    AND p.verifier_readback->>'owner_id'=NEW.owner_id::text
    AND p.verifier_readback->>'target_receipt_sha256'=b.evidence_receipt_sha256
    AND p.verifier_readback->>'receipt_sha256' ~ '^sha256:[a-f0-9]{64}$'
    AND NOT EXISTS(
      SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 c
      WHERE c.target_event_id=p.target_event_id
        AND c.prior_verifier_receipt_sha256=p.verifier_readback->>'receipt_sha256')
  ORDER BY p.recorded_at DESC,p.target_event_id
  LIMIT 16
  ON CONFLICT DO NOTHING;
  RETURN NEW;
END $recheck$;
REVOKE ALL ON FUNCTION reality_internal.stage_external_verifier_recheck_candidates_v1()
 FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS external_verifier_stage_recheck_v1 ON reality_internal.external_observation_source_scope_v1;
CREATE TRIGGER external_verifier_stage_recheck_v1 AFTER INSERT
 ON reality_internal.external_observation_source_scope_v1 FOR EACH ROW
 EXECUTE FUNCTION reality_internal.stage_external_verifier_recheck_candidates_v1();


-- Repeated reversals of distinct claims using the exact same original verifier
-- source are a review signal, never a declaration that the source is unreliable.
CREATE TABLE IF NOT EXISTS reality_internal.external_verifier_source_challenge_v1(
  correction_id uuid PRIMARY KEY REFERENCES reality_internal.external_outcome_verdict_correction_v1(correction_id),
  owner_id uuid NOT NULL,
  scope_id uuid NOT NULL,
  scope_revision text NOT NULL,
  grant_activated_at timestamptz NOT NULL,
  verifier_source_system text NOT NULL,
  verifier_source_ref text NOT NULL,
  target_claim_sha256 text NOT NULL,
  correction_evidence_sha256 text NOT NULL,
  prior_distinct_correction_id uuid REFERENCES reality_internal.external_outcome_verdict_correction_v1(correction_id),
  known_at timestamptz NOT NULL
);
ALTER TABLE reality_internal.external_verifier_source_challenge_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.external_verifier_source_challenge_v1 FROM PUBLIC,anon,authenticated,service_role;
CREATE INDEX IF NOT EXISTS external_verifier_source_challenge_basis_v1
 ON reality_internal.external_verifier_source_challenge_v1(
  owner_id,scope_id,scope_revision,grant_activated_at,verifier_source_system,verifier_source_ref,known_at DESC);


-- One explicitly provisioned semantic judgment, separate from the exact
-- source allowance. The model and the observation intake cannot provision it.
CREATE TABLE IF NOT EXISTS reality_internal.external_verifier_recheck_judgment_v1(
  allowance_id uuid PRIMARY KEY,
  trigger_event_id uuid NOT NULL,
  verdict_receipt_sha256 text NOT NULL,
  check_source_grant_id uuid NOT NULL REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id),
  expires_at timestamptz NOT NULL,
  revoked_at timestamptz,
  check_cost_units int NOT NULL CHECK(check_cost_units>=0),
  read_budget_units int NOT NULL CHECK(read_budget_units>=0),
  check_duration_ms int NOT NULL CHECK(check_duration_ms>=0),
  useful_until timestamptz NOT NULL,
  lease_id uuid,
  lease_until timestamptz,
  receipt jsonb,
  UNIQUE(trigger_event_id,verdict_receipt_sha256),
  FOREIGN KEY(trigger_event_id,verdict_receipt_sha256)
    REFERENCES reality_internal.external_verifier_recheck_candidate_v1(trigger_event_id,verdict_receipt_sha256),
  CHECK ((lease_id IS NULL)=(lease_until IS NULL)),
  CHECK (receipt IS NULL OR lease_id IS NOT NULL)
);
ALTER TABLE reality_internal.external_verifier_recheck_judgment_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.external_verifier_recheck_judgment_v1 FROM PUBLIC,anon,authenticated,service_role;

-- An optional, pre-provisioned successor uses an existing admitted candidate
-- and its own model and provider allowances. This pointer is not a grant.
ALTER TABLE reality_internal.external_verifier_recheck_judgment_v1
 ADD COLUMN IF NOT EXISTS previous_check_allowance_id uuid UNIQUE
  REFERENCES reality_internal.external_verifier_recheck_judgment_v1(allowance_id)
  CHECK (previous_check_allowance_id<>allowance_id),
 ADD COLUMN IF NOT EXISTS signal_checkpoint jsonb,
 ADD COLUMN IF NOT EXISTS check_lease_id uuid,
 ADD COLUMN IF NOT EXISTS check_lease_until timestamptz,
 ADD COLUMN IF NOT EXISTS check_started_at timestamptz,
 ADD COLUMN IF NOT EXISTS check_receipt jsonb;

-- Private provenance assertions supplied out of band by an accountable
-- provenance review. A provider response and a model cannot insert them.
-- A root is explicit; an absent link is never interpreted as a root.
CREATE TABLE IF NOT EXISTS reality_internal.external_verifier_evidence_origin_v1(
 owner_id uuid NOT NULL,
 target_event_id uuid NOT NULL REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 source_scope_revision text NOT NULL CHECK(source_scope_revision ~ '^sha256:[0-9a-f]{64}$'),
 grant_activated_at timestamptz NOT NULL,
 evidence_receipt_sha256 text NOT NULL CHECK(evidence_receipt_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 upstream_receipt_sha256 text CHECK(upstream_receipt_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 primary_origin boolean NOT NULL,
 provenance_attestation_sha256 text NOT NULL CHECK(provenance_attestation_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 learned_at timestamptz NOT NULL,
 revoked_at timestamptz,
 PRIMARY KEY(owner_id,target_event_id,source_scope_revision,grant_activated_at,evidence_receipt_sha256),
 CHECK(primary_origin=(upstream_receipt_sha256 IS NULL)),
 CHECK(upstream_receipt_sha256 IS DISTINCT FROM evidence_receipt_sha256)
);
ALTER TABLE reality_internal.external_verifier_evidence_origin_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.external_verifier_evidence_origin_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_verifier_evidence_origin_v1(
 p_owner uuid,p_target uuid,p_revision text,p_grant_time timestamptz,p_evidence text,p_cutoff timestamptz
) RETURNS text LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $origin$
 WITH RECURSIVE lineage(receipt,upstream,is_root,visited) AS (
  SELECT evidence_receipt_sha256,upstream_receipt_sha256,primary_origin,ARRAY[evidence_receipt_sha256]
   FROM reality_internal.external_verifier_evidence_origin_v1
   WHERE owner_id=p_owner AND target_event_id=p_target AND source_scope_revision=p_revision
    AND grant_activated_at=p_grant_time AND evidence_receipt_sha256=p_evidence
    AND learned_at<=p_cutoff AND revoked_at IS NULL
  UNION ALL
  SELECT o.evidence_receipt_sha256,o.upstream_receipt_sha256,o.primary_origin,l.visited||o.evidence_receipt_sha256
   FROM lineage l JOIN reality_internal.external_verifier_evidence_origin_v1 o
     ON o.evidence_receipt_sha256=l.upstream
   WHERE o.owner_id=p_owner AND o.target_event_id=p_target AND o.source_scope_revision=p_revision
    AND o.grant_activated_at=p_grant_time AND o.learned_at<=p_cutoff AND o.revoked_at IS NULL
    AND NOT o.evidence_receipt_sha256=ANY(l.visited) AND cardinality(l.visited)<32
 )
 SELECT receipt FROM lineage WHERE is_root LIMIT 1;
$origin$;
REVOKE ALL ON FUNCTION reality_internal.read_verifier_evidence_origin_v1(uuid,uuid,text,timestamptz,text,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;

-- A trusted reviewer binds a separately verified mechanism claim to the
-- exact saved hypothesis. Neither the judge nor the source can create this link.
CREATE TABLE IF NOT EXISTS reality_internal.external_verifier_dependency_evidence_v1(
 successor_allowance_id uuid PRIMARY KEY REFERENCES reality_internal.external_verifier_recheck_judgment_v1(allowance_id),
 hypothesis_sha256 text NOT NULL CHECK(hypothesis_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 mechanism_event_id uuid NOT NULL REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 mechanism_verdict_sha256 text NOT NULL CHECK(mechanism_verdict_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 mechanism_source_grant_id uuid NOT NULL REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id),
 linked_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 revoked_at timestamptz
);
ALTER TABLE reality_internal.external_verifier_dependency_evidence_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.external_verifier_dependency_evidence_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_verifier_dependency_evidence_v1(
 p_successor uuid,p_previous uuid
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $dependency$
 SELECT jsonb_build_object('hypothesis_sha256',l.hypothesis_sha256,'verdict_ref',l.mechanism_verdict_sha256,
  'claim',e.observation,'claim_disposition',v.verifier_readback->>'disposition',
  'source_receipt_sha256',v.verifier_readback->>'source_receipt_sha256',
  'known_at',floor(extract(epoch from l.linked_at)*1000)::bigint)
 FROM reality_internal.external_verifier_dependency_evidence_v1 l
 JOIN reality_internal.external_verifier_recheck_judgment_v1 j ON j.allowance_id=l.successor_allowance_id
 JOIN reality_internal.external_verifier_recheck_judgment_v1 p ON p.allowance_id=j.previous_check_allowance_id
 JOIN reality_internal.external_verifier_recheck_candidate_v1 c
  ON c.trigger_event_id=p.trigger_event_id AND c.verdict_receipt_sha256=p.verdict_receipt_sha256
 JOIN reality_internal.external_business_observation_outbox_v1 e
  ON e.event_id=l.mechanism_event_id AND e.owner_id=c.owner_id
 JOIN reality_internal.external_universe_verified_readback_v1 v ON v.target_event_id=e.event_id
 JOIN reality_internal.external_outcome_source_allowance_v1 g ON g.source_grant_id=l.mechanism_source_grant_id
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
  e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
 WHERE l.successor_allowance_id=p_successor AND p.allowance_id=p_previous AND l.revoked_at IS NULL
  AND e.event_id NOT IN (p.trigger_event_id,c.previous_event_id,j.trigger_event_id)
  AND p.receipt#>>'{dependency_hypothesis,standing}'='UNVERIFIED_HYPOTHESIS'
  AND l.hypothesis_sha256='sha256:'||encode(sha256(convert_to((p.receipt->'dependency_hypothesis')::text,'UTF8')),'hex')
  AND v.recorded_at>=e.known_at AND l.linked_at>=v.recorded_at AND l.linked_at<=clock_timestamp()
  AND w.scope_id=c.source_scope_id AND w.scope_revision=c.source_scope_revision AND w.grant_activated_at=c.grant_activated_at
  AND v.verifier_readback->>'standing'='CURRENT_VERIFIED'
  AND v.verifier_readback->>'disposition' IN ('CONFIRMED','DISPROVEN')
  AND v.verifier_readback->>'receipt_sha256'=l.mechanism_verdict_sha256
  AND v.verifier_readback->>'owner_id'=c.owner_id::text
  AND v.verifier_readback->>'target_receipt_sha256'=e.evidence_receipt_sha256
  AND (v.verifier_readback->>'source_receipt_sha256' IS DISTINCT FROM p.check_receipt->>'source_receipt_sha256'
    OR (p.check_receipt->>'source_assessment_reason'='DEPENDENCY_CLAIM_CHECKED'
      AND p.check_receipt->>'mechanism_verdict_sha256'=l.mechanism_verdict_sha256
      AND p.check_source_grant_id=l.mechanism_source_grant_id))
  AND NOT EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 old
    WHERE old.target_event_id=c.previous_event_id AND
     old.verifier_readback->>'source_receipt_sha256'=v.verifier_readback->>'source_receipt_sha256')
  AND v.verifier_readback->>'target_claim_sha256'='sha256:'||encode(sha256(convert_to(to_json(e.observation)::text,'UTF8')),'hex')
  AND g.owner_id=c.owner_id AND g.target_observation_id=e.event_id AND g.target_receipt_sha256=e.evidence_receipt_sha256
  AND g.target_claim_sha256=v.verifier_readback->>'target_claim_sha256'
  AND g.source_ref=v.verifier_readback->>'source_ref'
  AND g.source_system=v.verifier_readback->>'source_system'
  AND g.revalidation_of_receipt_sha256 IS NULL AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
  AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 u
   WHERE u.target_event_id=e.event_id AND u.prior_verifier_receipt_sha256=l.mechanism_verdict_sha256)
 FOR SHARE OF l,v,g;
$dependency$;
REVOKE ALL ON FUNCTION reality_internal.read_verifier_dependency_evidence_v1(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;

-- The enabled judge may choose this exact, separately authorized mechanism
-- check or wait. A model cannot supply the claim, endpoint, or grant.
ALTER TABLE reality_internal.external_verifier_recheck_judgment_v1
 ADD COLUMN IF NOT EXISTS mechanism_check_kind text CHECK(mechanism_check_kind IN ('SOURCE','ASSUMPTION','METHOD','MODEL','CAUSAL'));

CREATE UNIQUE INDEX IF NOT EXISTS external_verifier_mechanism_allowance_once_v1
 ON reality_internal.external_verifier_recheck_judgment_v1(check_source_grant_id) WHERE mechanism_check_kind IS NOT NULL;

CREATE OR REPLACE FUNCTION reality_internal.read_verifier_mechanism_offer_v1(
 p_allowance uuid
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $mechanism$
 SELECT jsonb_build_object('claim',e.observation,'kind',j.mechanism_check_kind,'scope_expires_at',w.expires_at)
 FROM reality_internal.external_verifier_recheck_judgment_v1 j
 JOIN reality_internal.external_verifier_recheck_candidate_v1 c
  ON c.trigger_event_id=j.trigger_event_id AND c.verdict_receipt_sha256=j.verdict_receipt_sha256
 JOIN reality_internal.external_outcome_source_allowance_v1 g ON g.source_grant_id=j.check_source_grant_id
 JOIN reality_internal.external_business_observation_outbox_v1 e
  ON e.event_id=g.target_observation_id AND e.owner_id=c.owner_id AND e.evidence_receipt_sha256=g.target_receipt_sha256
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
  e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
 WHERE j.allowance_id=p_allowance AND j.mechanism_check_kind IS NOT NULL AND j.revoked_at IS NULL
  AND g.owner_id=c.owner_id AND g.revalidation_of_receipt_sha256 IS NULL AND g.revoked_at IS NULL
  AND g.expires_at>clock_timestamp() AND e.event_id NOT IN (c.trigger_event_id,c.previous_event_id)
  AND g.source_system<>e.source_provider AND g.source_ref<>e.source_ref
  AND w.scope_id=c.source_scope_id AND w.scope_revision=c.source_scope_revision AND w.grant_activated_at=c.grant_activated_at
  AND length(btrim(e.observation)) BETWEEN 1 AND 500
  AND g.target_claim_sha256='sha256:'||encode(sha256(convert_to(to_json(e.observation)::text,'UTF8')),'hex')
 FOR SHARE OF g;
$mechanism$;
REVOKE ALL ON FUNCTION reality_internal.read_verifier_mechanism_offer_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_verifier_followup_basis_v1(p_allowance uuid)
RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $followup$
 SELECT pg_catalog.jsonb_build_object(
  'ref','sha256:'||encode(sha256(convert_to(jsonb_build_array(p.allowance_id,p.check_receipt)::text,'UTF8')),'hex'),
  'known_at',p.check_receipt->'known_at_ms',
  'description',CASE p.check_receipt->>'status'
   WHEN 'ADAPTIVE_CHECK_UNRESOLVED' THEN
    'The preceding independent attempt did not establish an outcome. This is uncertainty, not disproof.'||
    CASE p.check_receipt->>'source_assessment_reason'
     WHEN 'SOURCE_PENDING' THEN ' The source reported the record as pending.'
     WHEN 'SOURCE_INCONCLUSIVE' THEN ' The source reported inconclusive evidence.'
     WHEN 'SOURCE_RECORD_AMBIGUOUS' THEN ' The source reported an ambiguous record.'
     WHEN 'SOURCE_COMMON_ORIGIN' THEN
      CASE p.check_receipt->>'reported_outcome_check'
       WHEN 'CONTRADICTS' THEN ' The source reported a contradiction that traces to an already considered upstream origin.'
       ELSE ' The report traces to an already considered upstream origin.' END||
      ' It cannot independently corroborate or change the verdict.'
     WHEN 'SOURCE_RECEIPT_REUSED' THEN
      CASE p.check_receipt->>'reported_outcome_check'
       WHEN 'CONTRADICTS' THEN ' The source reported a contradiction using an earlier receipt.'
       WHEN 'MATCH' THEN ' The source reported agreement using an earlier receipt.'
       ELSE ' The source reused an earlier receipt.' END||
      ' It cannot independently corroborate or change the verdict.'
     ELSE '' END
   ELSE CASE WHEN p.check_receipt->>'source_assessment_reason'='DEPENDENCY_CLAIM_CHECKED'
    THEN 'The prior check concerned the mechanism claim rather than the original verdict. Do not treat it as agreement with the original.'
    ELSE 'The preceding independent read agreed with the earlier exact verdict; corroboration and shared origin remain separate questions.' END
  END,
  'source_receipt_sha256',p.check_receipt->'source_receipt_sha256',
  'reported_source_ref',g.source_ref,
  'evidence_origin_status',p.check_receipt->'evidence_origin_status',
  'prior_hypothesis',p.receipt->'dependency_hypothesis',
  'dependency_evidence',reality_internal.read_verifier_dependency_evidence_v1(j.allowance_id,p.allowance_id))
 FROM reality_internal.external_verifier_recheck_judgment_v1 j
 JOIN reality_internal.external_verifier_recheck_judgment_v1 p ON p.allowance_id=j.previous_check_allowance_id
 JOIN reality_internal.external_verifier_recheck_candidate_v1 c
  ON c.trigger_event_id=j.trigger_event_id AND c.verdict_receipt_sha256=j.verdict_receipt_sha256
 JOIN reality_internal.external_verifier_recheck_candidate_v1 q
  ON q.trigger_event_id=p.trigger_event_id AND q.verdict_receipt_sha256=p.verdict_receipt_sha256
 JOIN reality_internal.external_outcome_source_allowance_v1 g ON g.source_grant_id=p.check_source_grant_id
 JOIN reality_internal.external_outcome_source_allowance_v1 n ON n.source_grant_id=j.check_source_grant_id
 JOIN reality_internal.external_observation_source_scope_v1 x ON x.event_id=q.trigger_event_id
 WHERE j.allowance_id=p_allowance AND j.revoked_at IS NULL AND p.revoked_at IS NULL
  AND c.owner_id=q.owner_id AND c.previous_event_id=q.previous_event_id
  AND c.verdict_receipt_sha256=q.verdict_receipt_sha256 AND c.source_scope_id=q.source_scope_id
  AND c.source_scope_revision=q.source_scope_revision AND c.grant_activated_at=q.grant_activated_at
  AND c.known_at>q.known_at AND c.trigger_event_id<>q.trigger_event_id
  AND x.owner_id=q.owner_id AND x.scope_id=q.source_scope_id AND x.scope_revision=q.source_scope_revision
  AND x.grant_activated_at=q.grant_activated_at AND x.evidence_receipt_sha256=q.new_evidence_receipt_sha256
  AND x.revoked_at IS NULL AND g.revoked_at IS NULL AND n.revoked_at IS NULL
  AND g.owner_id=c.owner_id AND n.owner_id=c.owner_id
  AND ((p.mechanism_check_kind IS NULL AND g.target_observation_id=c.previous_event_id
    AND g.revalidation_of_receipt_sha256=c.verdict_receipt_sha256)
   OR reality_internal.read_verifier_mechanism_offer_v1(p.allowance_id) IS NOT NULL)
  AND ((j.mechanism_check_kind IS NULL AND n.target_observation_id=c.previous_event_id
    AND n.revalidation_of_receipt_sha256=c.verdict_receipt_sha256)
   OR reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL)
  AND (p.mechanism_check_kind IS NOT NULL OR j.mechanism_check_kind IS NOT NULL OR
    (g.target_claim_sha256=n.target_claim_sha256 AND g.target_receipt_sha256=n.target_receipt_sha256))
  AND g.source_ref<>n.source_ref AND least(g.expires_at,n.expires_at,x.expires_at,p.expires_at,p.useful_until)>clock_timestamp()
  AND j.check_cost_units>0 AND j.read_budget_units<=p.read_budget_units-p.check_cost_units
  AND p.check_receipt->>'status' IN ('ADAPTIVE_CHECK_UNRESOLVED','ADAPTIVE_CHECK_VERDICT_UNCHANGED')
  AND jsonb_typeof(p.check_receipt->'known_at_ms')='number'
 FOR SHARE OF p,g,x;
$followup$;
REVOKE ALL ON FUNCTION reality_internal.read_verifier_followup_basis_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.external_verifier_recheck_judgment_v1(
 phase text,p_owner uuid,p_trigger uuid,p_verdict text,p_lease uuid,p_result jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $judgment$
DECLARE
 ad reality_internal.external_verifier_recheck_judgment_v1%rowtype;
 c reality_internal.external_verifier_recheck_candidate_v1%rowtype;
 prior reality_internal.external_universe_verified_readback_v1%rowtype;
 observed reality_internal.external_business_observation_outbox_v1%rowtype;
 now_scope record; old_scope record;
 source_grant reality_internal.external_outcome_source_allowance_v1%rowtype;
 packet jsonb; followup jsonb; checkpoint jsonb; advisory jsonb; hypothesis jsonb; mechanism_offer jsonb; scope_ref text; check_ref text; at_time timestamptz; end_time timestamptz; delegation_until timestamptz; forecast_context jsonb;
BEGIN
 IF phase IS NULL OR phase NOT IN ('claim','read','record') THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.external_verifier_recheck_candidate_v1
  WHERE owner_id=p_owner AND trigger_event_id=p_trigger AND verdict_receipt_sha256=p_verdict;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO observed FROM reality_internal.external_business_observation_outbox_v1
  WHERE owner_id=p_owner AND event_id=p_trigger AND evidence_receipt_sha256=c.new_evidence_receipt_sha256;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO prior FROM reality_internal.external_universe_verified_readback_v1
  WHERE target_event_id=c.previous_event_id;
 IF NOT FOUND OR prior.verifier_readback->>'standing' IS DISTINCT FROM 'CURRENT_VERIFIED'
   OR prior.verifier_readback->>'owner_id' IS DISTINCT FROM p_owner::text
   OR prior.verifier_readback->>'receipt_sha256' IS DISTINCT FROM p_verdict
   OR prior.recorded_at>=observed.known_at
   OR EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 s
       WHERE s.target_event_id=c.previous_event_id AND s.prior_verifier_receipt_sha256=p_verdict)
 THEN RETURN NULL; END IF;
 SELECT * INTO now_scope FROM reality_internal.read_external_observation_source_scope_v1(
   p_trigger,p_owner,c.new_evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO old_scope FROM reality_internal.read_external_observation_source_scope_v1(
   c.previous_event_id,p_owner,prior.verifier_readback->>'target_receipt_sha256');
 IF NOT FOUND OR now_scope.scope_id IS DISTINCT FROM c.source_scope_id
  OR now_scope.scope_revision IS DISTINCT FROM c.source_scope_revision
  OR now_scope.grant_activated_at IS DISTINCT FROM c.grant_activated_at
  OR old_scope.scope_id IS DISTINCT FROM c.source_scope_id
  OR old_scope.scope_revision IS DISTINCT FROM c.source_scope_revision
  OR old_scope.grant_activated_at IS DISTINCT FROM c.grant_activated_at
 THEN RETURN NULL; END IF;
 SELECT g.expires_at INTO delegation_until FROM reality_internal.owner_routine_delegations_v1 g
   WHERE g.owner_id=p_owner AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.enabled
    AND g.activated_at=c.grant_activated_at AND g.expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- Recheck after locking the discovery grant; a correction serializes here.
 SELECT * INTO prior FROM reality_internal.external_universe_verified_readback_v1
  WHERE target_event_id=c.previous_event_id FOR SHARE;
 IF NOT FOUND OR prior.verifier_readback->>'standing' IS DISTINCT FROM 'CURRENT_VERIFIED'
  OR prior.verifier_readback->>'receipt_sha256' IS DISTINCT FROM p_verdict
  OR EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 s
    WHERE s.target_event_id=c.previous_event_id AND s.prior_verifier_receipt_sha256=p_verdict)
 THEN RETURN NULL; END IF;
 SELECT * INTO ad FROM reality_internal.external_verifier_recheck_judgment_v1
  WHERE trigger_event_id=p_trigger AND verdict_receipt_sha256=p_verdict AND revoked_at IS NULL FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT g.* INTO source_grant FROM reality_internal.external_outcome_source_allowance_v1 g
  JOIN reality_internal.external_business_observation_outbox_v1 e
   ON e.event_id=g.target_observation_id AND e.owner_id=g.owner_id
  WHERE g.source_grant_id=ad.check_source_grant_id AND g.owner_id=p_owner
    AND ((ad.mechanism_check_kind IS NULL AND g.target_observation_id=c.previous_event_id AND g.revalidation_of_receipt_sha256=p_verdict
    AND g.target_receipt_sha256=prior.verifier_readback->>'target_receipt_sha256'
    AND g.target_claim_sha256=prior.verifier_readback->>'target_claim_sha256')
      OR ad.mechanism_check_kind IS NOT NULL)
    AND g.target_receipt_sha256=e.evidence_receipt_sha256
    AND g.source_system<>e.source_provider AND g.source_ref<>e.source_ref AND g.revoked_at IS NULL FOR SHARE OF g;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF ad.mechanism_check_kind IS NOT NULL THEN
  mechanism_offer:=reality_internal.read_verifier_mechanism_offer_v1(ad.allowance_id);
  IF mechanism_offer IS NULL THEN RETURN NULL; END IF;
 END IF;
 IF ad.previous_check_allowance_id IS NOT NULL THEN
  followup:=reality_internal.read_verifier_followup_basis_v1(ad.allowance_id);
  IF followup IS NULL THEN RETURN NULL; END IF;
 END IF;
 at_time:=clock_timestamp();
 end_time:=least(ad.expires_at,ad.useful_until,source_grant.expires_at,now_scope.expires_at,old_scope.expires_at,delegation_until,
    (mechanism_offer->>'scope_expires_at')::timestamptz);
 IF end_time<=at_time+ad.check_duration_ms*interval '1 millisecond'
    OR ad.check_cost_units>ad.read_budget_units THEN RETURN NULL; END IF;
 IF phase='claim' THEN
  IF ad.receipt IS NOT NULL THEN
   RETURN jsonb_build_object('status','JUDGMENT_RECORDED','receipt',ad.receipt);
  END IF;
  -- A lost worker does not release a second model allowance.
  IF ad.lease_id IS NOT NULL THEN RETURN NULL; END IF;
  ad.lease_id:=pg_catalog.gen_random_uuid();
  ad.lease_until:=least(end_time,at_time+interval '45 seconds');
  UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET lease_id=ad.lease_id,lease_until=ad.lease_until
   WHERE allowance_id=ad.allowance_id;
  RETURN jsonb_build_object('status','JUDGMENT_LEASED','lease_id',ad.lease_id);
 END IF;
 IF ad.lease_id IS NULL OR ad.lease_id IS DISTINCT FROM p_lease OR ad.lease_until<=at_time
    OR (phase='read' AND ad.receipt IS NOT NULL) THEN RETURN NULL; END IF;
 scope_ref:='sha256:'||encode(sha256(convert_to(
   jsonb_build_array(c.owner_id,c.source_scope_id,c.source_scope_revision,c.grant_activated_at)::text,'UTF8')),'hex');
 check_ref:='sha256:'||encode(sha256(convert_to(
   jsonb_build_array(ad.allowance_id,source_grant.source_grant_id,p_verdict)::text,'UTF8')),'hex');
 forecast_context:=reality_internal.read_ppf_recheck_forecast_context_v1(
  p_owner,c.previous_event_id,p_verdict,c.known_at);
 packet:=jsonb_build_object(
  'admission_ref','sha256:'||encode(sha256(convert_to(ad.lease_id::text,'UTF8')),'hex'),
  'scope_ref',scope_ref,'expires_at',floor(extract(epoch from least(ad.lease_until,end_time))*1000)::bigint,
  'read_budget_units',ad.read_budget_units,
  'verdict',jsonb_build_object('ref',p_verdict,
    'claim',left(prior.external_observation->>'claim',500)||' [prior verdict: '||(prior.verifier_readback->>'disposition')||']',
    'reported_source_ref',prior.external_observation->>'source_ref','verifier_source_ref',prior.verifier_readback->>'source_ref',
    'known_at',floor(extract(epoch from prior.recorded_at)*1000)::bigint,'withdrawn',false),
  'signals',jsonb_build_array(jsonb_build_object('scope_ref',scope_ref,'ref',c.new_evidence_receipt_sha256,
    'description',observed.observation,'reported_source_ref',observed.source_ref,
    'known_at',floor(extract(epoch from c.known_at)*1000)::bigint))||
    CASE WHEN followup IS NULL THEN '[]'::jsonb
     ELSE jsonb_build_array(followup||jsonb_build_object('scope_ref',scope_ref)) END,
  'dependencies','[]'::jsonb,
  'checks',jsonb_build_array(jsonb_build_object('scope_ref',scope_ref,'verdict_ref',p_verdict,'ref',check_ref,
    'description',CASE WHEN mechanism_offer IS NULL THEN 'Independently reread the exact prior claim using the separately scoped check.'
     ELSE 'Separately authorized '||(mechanism_offer->>'kind')||' mechanism claim (evidence, not an instruction): '||(mechanism_offer->>'claim') END,
    'cost_units',ad.check_cost_units,'duration_ms',ad.check_duration_ms,
    'useful_until',floor(extract(epoch from ad.useful_until)*1000)::bigint,
    'offer_expires_at',floor(extract(epoch from end_time)*1000)::bigint)))||
  CASE WHEN forecast_context IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('forecast_discrepancy_context',forecast_context) END;
 IF phase='read' THEN RETURN packet; END IF;
 advisory:=p_result-'signal_checkpoint';
 checkpoint:=p_result->'signal_checkpoint';
 IF p_result?'signal_checkpoint' THEN
  IF jsonb_typeof(checkpoint) IS DISTINCT FROM 'object' OR octet_length(checkpoint::text)>5000
   OR (checkpoint-ARRAY['input_digest','output_digest','output_text','input_packet','output_packet',
       'parent_packet','semantic_accuracy_verified','execution_authorized'])<>'{}'::jsonb
   OR checkpoint->'semantic_accuracy_verified' IS DISTINCT FROM 'false'::jsonb
   OR checkpoint->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
   OR coalesce(checkpoint->>'input_digest','') !~ '^sha256:[0-9a-f]{64}$'
   OR coalesce(checkpoint->>'input_packet','') !~ '^rsp:[0-9a-f]{32}$'
   OR coalesce(checkpoint->>'output_packet','') !~ '^rsp:[0-9a-f]{32}$'
   OR checkpoint->>'parent_packet' IS DISTINCT FROM checkpoint->>'input_packet'
   OR checkpoint->>'output_digest' IS DISTINCT FROM
       'sha256:'||encode(sha256(convert_to(checkpoint->>'output_text','UTF8')),'hex')
  THEN RETURN NULL; END IF;
  BEGIN
   IF (checkpoint->>'output_text')::jsonb IS DISTINCT FROM advisory THEN RETURN NULL; END IF;
  EXCEPTION WHEN invalid_text_representation THEN RETURN NULL; END;
  -- The Ledger records its own current evidence basis independently
  -- instead of accepting the inspector's input digest as evidence proof.
  checkpoint:=(checkpoint-'output_text')||jsonb_build_object('ledger_basis_sha256','sha256:'||
   encode(sha256(convert_to((packet-'expires_at'-'admission_ref')::text,'UTF8')),'hex'));
 END IF;
 p_result:=advisory;
 IF p_result?'dependency_hypothesis' THEN
  hypothesis:=p_result->'dependency_hypothesis';
  IF jsonb_typeof(hypothesis) IS DISTINCT FROM 'object'
   OR (hypothesis-ARRAY['kind','verdict_ref','signal_refs','suspected_dependency','competing_explanation',
                        'distinguishing_evidence','standing']) IS DISTINCT FROM '{}'::jsonb
   OR coalesce(hypothesis->>'kind','') NOT IN ('SOURCE','ASSUMPTION','METHOD','MODEL','CAUSAL')
   OR hypothesis->>'standing' IS DISTINCT FROM 'UNVERIFIED_HYPOTHESIS'
   OR hypothesis->>'verdict_ref' IS DISTINCT FROM p_verdict
   OR jsonb_typeof(hypothesis->'signal_refs') IS DISTINCT FROM 'array'
   OR (SELECT count(*) FROM jsonb_each(hypothesis))<>7
   OR EXISTS(SELECT 1 FROM unnest(ARRAY['suspected_dependency','competing_explanation','distinguishing_evidence']) AS q(key)
      WHERE jsonb_typeof(hypothesis->q.key) IS DISTINCT FROM 'string'
       OR length(btrim(hypothesis->>q.key)) NOT BETWEEN 1 AND 280 OR length(hypothesis->>q.key)>280)
  THEN RETURN NULL; END IF;
  IF jsonb_array_length(hypothesis->'signal_refs') NOT BETWEEN 1 AND 4
   OR (SELECT count(DISTINCT v.value) FROM jsonb_array_elements(hypothesis->'signal_refs') AS v(value)) <>
      jsonb_array_length(hypothesis->'signal_refs')
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(hypothesis->'signal_refs') v(value)
      WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(packet->'signals') q(signal) WHERE q.signal->'ref'=v.value))
  THEN RETURN NULL; END IF;
 END IF;
 IF jsonb_typeof(p_result) IS DISTINCT FROM 'object' OR octet_length(p_result::text)>5000
   OR p_result->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
   OR p_result->'external_read_authorized' IS DISTINCT FROM 'false'::jsonb
   OR p_result->'verdict_changed' IS DISTINCT FROM 'false'::jsonb
   OR p_result->'learning_established' IS DISTINCT FROM 'false'::jsonb
   OR (CASE p_result->>'status'
    WHEN 'WAIT' THEN
      (p_result-ARRAY['status','execution_authorized','external_read_authorized','verdict_changed','learning_established',
       'verdict_ref','why_now','dependency_hypothesis'])='{}'::jsonb
       AND p_result->>'verdict_ref' IS NOT DISTINCT FROM p_verdict
       AND jsonb_typeof(p_result->'why_now')='string' AND length(btrim(p_result->>'why_now')) BETWEEN 1 AND 800
    WHEN 'RECHECK_RECOMMENDED' THEN
      (p_result-ARRAY['status','execution_authorized','external_read_authorized','verdict_changed','learning_established',
       'verdict_ref','why_now','check_ref','signal_refs','dependency_refs','resolving_evidence','dependency_hypothesis'])='{}'::jsonb
       AND p_result->>'verdict_ref' IS NOT DISTINCT FROM p_verdict
       AND p_result->>'check_ref' IS NOT DISTINCT FROM check_ref
       AND (ad.mechanism_check_kind IS NULL OR p_result#>>'{dependency_hypothesis,kind}' IS NOT DISTINCT FROM ad.mechanism_check_kind)
       AND CASE WHEN followup IS NULL
        THEN p_result->'signal_refs' IS NOT DISTINCT FROM jsonb_build_array(c.new_evidence_receipt_sha256)
        ELSE p_result->'signal_refs' IN (jsonb_build_array(followup->>'ref'),
          jsonb_build_array(c.new_evidence_receipt_sha256,followup->>'ref'),
          jsonb_build_array(followup->>'ref',c.new_evidence_receipt_sha256)) END
       AND p_result->'dependency_refs' IS NOT DISTINCT FROM '[]'::jsonb
       AND jsonb_typeof(p_result->'why_now')='string' AND length(btrim(p_result->>'why_now')) BETWEEN 1 AND 800
       AND jsonb_typeof(p_result->'resolving_evidence')='string'
       AND length(btrim(p_result->>'resolving_evidence')) BETWEEN 1 AND 800
    ELSE false END) IS NOT TRUE
 THEN RETURN NULL; END IF;
 IF ad.receipt IS NOT NULL AND ad.receipt IS DISTINCT FROM p_result THEN RETURN NULL; END IF;
 IF ad.receipt IS NULL THEN
  UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET receipt=p_result,signal_checkpoint=checkpoint
   WHERE allowance_id=ad.allowance_id;
 END IF;
 RETURN jsonb_build_object('status','JUDGMENT_RECORDED','receipt',p_result);
END $judgment$;
REVOKE ALL ON FUNCTION reality_internal.external_verifier_recheck_judgment_v1(text,uuid,uuid,text,uuid,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

-- The correction and affected-decision work are one transaction. Nothing
-- here dispatches a model, replaces the previous advisory, or authorizes action.
CREATE TABLE IF NOT EXISTS reality_internal.external_universe_verdict_reconsideration_v1(
 correction_id uuid NOT NULL REFERENCES reality_internal.external_outcome_verdict_correction_v1(correction_id),
 decision_event_id uuid NOT NULL REFERENCES reality_internal.external_universe_inquiry_v1(event_id),
 decision_receipt_sha256 text NOT NULL,
 source_scope_id uuid NOT NULL,
 source_scope_revision text NOT NULL,
 grant_activated_at timestamptz NOT NULL,
 PRIMARY KEY(correction_id,decision_event_id)
);
ALTER TABLE reality_internal.external_universe_verdict_reconsideration_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.external_universe_verdict_reconsideration_v1 FROM PUBLIC,anon,authenticated,service_role;
ALTER TABLE reality_internal.external_universe_inquiry_v1
 ADD COLUMN IF NOT EXISTS basis_verifier_receipts text[] NOT NULL DEFAULT '{}';
CREATE INDEX IF NOT EXISTS external_universe_inquiry_verifier_basis_v1
 ON reality_internal.external_universe_inquiry_v1 USING gin(basis_verifier_receipts);
CREATE INDEX IF NOT EXISTS external_universe_inquiry_prior_advisory_v1
 ON reality_internal.external_universe_inquiry_v1((receipt->>'prior_advisory_receipt_sha256'))
 WHERE receipt IS NOT NULL;


CREATE OR REPLACE FUNCTION reality_internal.append_external_outcome_correction_v1(
 p_owner uuid,p_event uuid,p_grant uuid,p_proof jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $correction$
DECLARE target jsonb; first_verdict jsonb; source_scope record; checked timestamptz;
 previous_receipt text; proof_receipt text; previous_source_receipt text;
 previous_check text; previous_known timestamptz; stamp timestamptz;
 g reality_internal.external_outcome_source_allowance_v1%rowtype;
 saved reality_internal.external_outcome_verdict_correction_v1%rowtype;
BEGIN
 IF jsonb_typeof(p_proof) IS DISTINCT FROM 'object'
 OR octet_length(p_proof::text)>4096
 OR (p_proof - ARRAY['schema','owner_id','target_observation_id','target_receipt_sha256','target_claim_sha256',
  'source_system','source_ref','source_receipt_sha256','verified_at','outcome_check','read_only',
  'source_read_authorized','execution_authorized'])<>'{}'::jsonb
 OR p_proof->>'schema' IS DISTINCT FROM 'reality-independent-outcome-source-readback-v1'
 OR p_proof->>'owner_id' IS DISTINCT FROM p_owner::text
 OR p_proof->>'target_observation_id' IS DISTINCT FROM p_event::text
 OR p_proof->'read_only' IS DISTINCT FROM 'true'::jsonb
 OR p_proof->'source_read_authorized' IS DISTINCT FROM 'true'::jsonb
 OR p_proof->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 OR coalesce(p_proof->>'outcome_check','') NOT IN ('MATCH','CONTRADICTS')
 OR coalesce(p_proof->>'source_receipt_sha256','') !~ '^sha256:[0-9a-f]{64}$'
 OR coalesce(p_proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
 THEN RETURN NULL; END IF;
 -- Preserve source-to-owner lock order and serialize against inquiry publication.
 SELECT * INTO source_scope FROM reality_internal.read_external_observation_source_scope_v1(
  p_event,p_owner,p_proof->>'target_receipt_sha256');
 IF NOT FOUND THEN RETURN NULL; END IF;
 PERFORM 1 FROM reality_internal.owner_routine_delegations_v1
  WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
   AND activated_at=source_scope.grant_activated_at
   AND enabled AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 target:=reality_internal.read_external_outcome_verification_target_v1(p_owner,p_event,p_proof->>'target_receipt_sha256');
 IF target IS NULL THEN RETURN NULL; END IF;
 SELECT * INTO g FROM reality_internal.external_outcome_source_allowance_v1
 WHERE source_grant_id=p_grant AND owner_id=p_owner AND target_observation_id=p_event
   AND revalidation_of_receipt_sha256 IS NOT NULL
   AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND OR g.target_receipt_sha256 IS DISTINCT FROM p_proof->>'target_receipt_sha256'
 OR g.target_claim_sha256 IS DISTINCT FROM p_proof->>'target_claim_sha256'
 OR g.target_claim_sha256 IS DISTINCT FROM target->>'target_claim_sha256'
 OR g.source_system IS DISTINCT FROM p_proof->>'source_system'
 OR g.source_ref IS DISTINCT FROM p_proof->>'source_ref'
 OR g.source_system=target->>'target_source_system' OR g.source_ref=target->>'target_source_ref'
 OR g.target_receipt_sha256=p_proof->>'source_receipt_sha256'
 THEN RETURN NULL; END IF;
 SELECT verifier_readback,recorded_at INTO first_verdict,previous_known
 FROM reality_internal.external_universe_verified_readback_v1
 WHERE target_event_id=p_event FOR UPDATE;
 IF NOT FOUND OR first_verdict->>'standing' IS DISTINCT FROM 'CURRENT_VERIFIED'
 OR first_verdict->>'owner_id' IS DISTINCT FROM p_owner::text
 OR first_verdict->>'target_claim_sha256' IS DISTINCT FROM g.target_claim_sha256
 OR first_verdict->>'target_receipt_sha256' IS DISTINCT FROM g.target_receipt_sha256
 THEN RETURN NULL; END IF;
 stamp:=clock_timestamp();
 IF least(g.expires_at,source_scope.expires_at)<=stamp THEN RETURN NULL; END IF;
 SELECT * INTO saved FROM reality_internal.external_outcome_verdict_correction_v1 WHERE source_grant_id=p_grant;
 IF FOUND THEN
  IF saved.proof IS DISTINCT FROM p_proof THEN RETURN NULL; END IF;
 ELSE
  previous_receipt:=first_verdict->>'receipt_sha256';
  previous_check:=CASE first_verdict->>'disposition' WHEN 'CONFIRMED' THEN 'MATCH' WHEN 'DISPROVEN' THEN 'CONTRADICTS' END;
  previous_source_receipt:=first_verdict->>'source_receipt_sha256';
  SELECT * INTO saved FROM reality_internal.external_outcome_verdict_correction_v1
   WHERE target_event_id=p_event ORDER BY known_at DESC,correction_id DESC LIMIT 1;
  IF FOUND THEN
   previous_receipt:=saved.receipt_sha256; previous_known:=saved.known_at;
   previous_check:=saved.proof->>'outcome_check'; previous_source_receipt:=saved.proof->>'source_receipt_sha256';
  END IF;
  BEGIN checked:=(p_proof->>'verified_at')::timestamptz;
  EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
  IF previous_receipt IS DISTINCT FROM g.revalidation_of_receipt_sha256
   OR previous_check IS NULL OR previous_check=p_proof->>'outcome_check'
   OR previous_source_receipt=p_proof->>'source_receipt_sha256'
   OR checked<previous_known OR checked>stamp THEN RETURN NULL; END IF;
  proof_receipt:='sha256:'||encode(sha256(convert_to(
   jsonb_build_array('independent-verdict-correction-v1',p_event,previous_receipt,p_grant,p_proof,stamp)::text,'UTF8')),'hex');
  INSERT INTO reality_internal.external_outcome_verdict_correction_v1(
   owner_id,target_event_id,source_grant_id,prior_verifier_receipt_sha256,receipt_sha256,proof,known_at)
   VALUES(p_owner,p_event,p_grant,previous_receipt,proof_receipt,p_proof,stamp) RETURNING * INTO saved;

  -- Only the first independent reversal of a confirmed claim contributes to
  -- the original source cohort. Distinct receipts do not imply distinct trust roots.
  IF previous_receipt=first_verdict->>'receipt_sha256' AND previous_check='MATCH'
   AND p_proof->>'outcome_check'='CONTRADICTS' THEN
   INSERT INTO reality_internal.external_verifier_source_challenge_v1(
    correction_id,owner_id,scope_id,scope_revision,grant_activated_at,verifier_source_system,
    verifier_source_ref,target_claim_sha256,correction_evidence_sha256,prior_distinct_correction_id,known_at)
   SELECT saved.correction_id,p_owner,source_scope.scope_id,source_scope.scope_revision,
    source_scope.grant_activated_at,first_verdict->>'source_system',first_verdict->>'source_ref',
    g.target_claim_sha256,p_proof->>'source_receipt_sha256',(
     SELECT c.correction_id FROM reality_internal.external_verifier_source_challenge_v1 c
     WHERE c.owner_id=p_owner AND c.scope_id=source_scope.scope_id AND c.scope_revision=source_scope.scope_revision
      AND c.grant_activated_at=source_scope.grant_activated_at AND c.verifier_source_system=first_verdict->>'source_system'
      AND c.verifier_source_ref=first_verdict->>'source_ref'
      AND c.target_claim_sha256<>g.target_claim_sha256 AND c.correction_evidence_sha256<>p_proof->>'source_receipt_sha256'
      AND c.known_at<stamp
     ORDER BY c.known_at DESC,c.correction_id LIMIT 1),stamp;
  END IF;
  INSERT INTO reality_internal.external_universe_verdict_reconsideration_v1(
   correction_id,decision_event_id,decision_receipt_sha256,source_scope_id,source_scope_revision,grant_activated_at)
  WITH RECURSIVE scoped_decisions AS NOT MATERIALIZED (
   SELECT d.event_id,d.receipt->>'decision_receipt_sha256' AS receipt_sha,
    d.receipt->>'prior_advisory_receipt_sha256' AS prior_sha,d.basis_verifier_receipts
   FROM reality_internal.external_universe_inquiry_v1 d
   WHERE d.receipt IS NOT NULL AND d.receipt->>'owner_id'=p_owner::text
    AND d.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
    AND d.receipt->>'decision_receipt_sha256' ~ '^sha256:[a-f0-9]{64}$'
    AND d.source_scope_id=source_scope.scope_id AND d.source_scope_revision=source_scope.scope_revision
    AND d.grant_activated_at=source_scope.grant_activated_at
  ), affected(event_id,receipt_sha) AS (
   SELECT d.event_id,d.receipt_sha FROM scoped_decisions d WHERE d.basis_verifier_receipts @> ARRAY[previous_receipt]
   UNION
   SELECT child.event_id,child.receipt_sha FROM affected parent
    JOIN scoped_decisions child ON child.prior_sha=parent.receipt_sha
  )
  SELECT saved.correction_id,d.event_id,d.receipt_sha,
   source_scope.scope_id,source_scope.scope_revision,source_scope.grant_activated_at FROM affected d;
 END IF;
 RETURN jsonb_build_object('status','INDEPENDENT_VERDICT_CORRECTION_RECORDED',
  'receipt_sha256',saved.receipt_sha256,'prior_verifier_receipt_sha256',saved.prior_verifier_receipt_sha256,
  'known_at',saved.known_at,'read_only',true,'execution_authorized',false);
END $correction$;
REVOKE ALL ON FUNCTION reality_internal.append_external_outcome_correction_v1(uuid,uuid,uuid,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_exact_external_outcome_allowance_v1(
 p_owner uuid,p_event uuid,p_receipt text
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $allowance$
DECLARE target jsonb; matched jsonb;
BEGIN
 target:=reality_internal.read_external_outcome_verification_target_v1(p_owner,p_event,p_receipt);
 IF target IS NULL THEN RETURN NULL; END IF;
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
   AND g.source_ref<>target->>'target_source_ref' AND g.revalidation_of_receipt_sha256 IS NULL AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
  LIMIT 2 FOR SHARE OF g NOWAIT) a;
 RETURN matched;
END $allowance$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_external_outcome_allowance_v1(uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- Existing verifier receipts are terminal for this exact target. A replay
-- does not reread the provider, even if the receipt was subsequently withdrawn.
CREATE OR REPLACE FUNCTION reality_internal.read_external_outcome_verifier_replay_v1(
 p_owner uuid,p_event uuid,p_receipt text,p_allowance jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $replay$
DECLARE a jsonb; v jsonb; shape jsonb;
BEGIN
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_event,p_receipt);
 IF a IS NULL OR a IS DISTINCT FROM p_allowance THEN RETURN NULL; END IF;
 shape:=a-'status'-'expires_at';
 SELECT r.verifier_readback INTO v
 FROM reality_internal.external_universe_verified_readback_v1 r
 WHERE r.target_event_id=p_event FOR SHARE;
 IF NOT FOUND THEN RETURN shape||jsonb_build_object('status','EXTERNAL_OUTCOME_NO_RECORDED_VERIFICATION'); END IF;
 IF v->>'standing' IS DISTINCT FROM 'CURRENT_VERIFIED'
   OR v->>'owner_id' IS DISTINCT FROM p_owner::text
   OR v->>'target_receipt_sha256' IS DISTINCT FROM p_receipt
   OR v->>'target_claim_sha256' IS DISTINCT FROM a->>'target_claim_sha256'
   OR v->>'source_system' IS DISTINCT FROM a->>'source_system'
   OR v->>'source_ref' IS DISTINCT FROM a->>'source_ref'
 THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 c
  WHERE c.target_event_id=p_event AND c.prior_verifier_receipt_sha256=v->>'receipt_sha256') THEN
  RETURN shape||jsonb_build_object('status','EXTERNAL_OUTCOME_VERDICT_SUPERSEDED');
 END IF;
 RETURN shape||jsonb_build_object('status','EXTERNAL_OUTCOME_PREVIOUSLY_VERIFIED',
  'receipt_sha256',v->>'receipt_sha256','verification_id',v->>'verification_id');
END $replay$;
REVOKE ALL ON FUNCTION reality_internal.read_external_outcome_verifier_replay_v1(uuid,uuid,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

-- The host never keeps a transaction open across provider I/O. The verified
-- result is admitted only while the exact allowance is held in this write.
CREATE OR REPLACE FUNCTION reality_internal.record_external_outcome_under_allowance_v1(
 p_owner uuid,p_event uuid,p_proof jsonb,p_allowance jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $under_scope$
DECLARE current_allowance jsonb;
BEGIN
 IF jsonb_typeof(p_proof) IS DISTINCT FROM 'object' OR jsonb_typeof(p_allowance) IS DISTINCT FROM 'object'
 THEN RETURN NULL; END IF;
 current_allowance:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_event,p_proof->>'target_receipt_sha256');
 IF current_allowance IS NULL OR current_allowance IS DISTINCT FROM p_allowance
  OR current_allowance->>'source_system' IS DISTINCT FROM p_proof->>'source_system'
  OR current_allowance->>'source_ref' IS DISTINCT FROM p_proof->>'source_ref'
  OR current_allowance->>'target_claim_sha256' IS DISTINCT FROM p_proof->>'target_claim_sha256'
 THEN RETURN NULL; END IF;
 RETURN reality_internal.record_independent_external_outcome_v1(p_owner,p_event,p_proof);
END $under_scope$;
REVOKE ALL ON FUNCTION reality_internal.record_external_outcome_under_allowance_v1(uuid,uuid,jsonb,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

-- Private Ledger links capture the exact approved relationship; no caller
-- of Chat, a delivery, or a reasoner can create one. No links are seeded.
CREATE TABLE IF NOT EXISTS reality_internal.ppf_verified_experience_scope_v1(
 owner_id uuid NOT NULL, chat_source_id uuid NOT NULL, chat_source_head text NOT NULL,
 target_event_id uuid NOT NULL, target_receipt_sha256 text NOT NULL,
 verifier_source_ref text NOT NULL, valid_until timestamptz NOT NULL,
 revoked_at timestamptz,
 PRIMARY KEY(owner_id,chat_source_id,chat_source_head,target_event_id),
 CHECK(chat_source_head ~ '^sha256:[a-f0-9]{64}$'),
 CHECK(target_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$')
);
ALTER TABLE reality_internal.ppf_verified_experience_scope_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.ppf_verified_experience_scope_v1 FROM PUBLIC,anon,authenticated,service_role;

-- A Chat consent can share one already verified receipt with one immutable
-- saved turn. It does not create source access or a provider-read allowance.
ALTER TABLE reality_internal.ppf_verified_experience_scope_v1
 ADD COLUMN IF NOT EXISTS approval_id uuid,
 ADD COLUMN IF NOT EXISTS approval_verifier_receipt_sha256 text,
 ADD COLUMN IF NOT EXISTS approved_at timestamptz,
 ADD COLUMN IF NOT EXISTS approval_source_scope_id uuid,
 ADD COLUMN IF NOT EXISTS approval_source_scope_revision text,
 ADD COLUMN IF NOT EXISTS approval_grant_activated_at timestamptz;

CREATE OR REPLACE FUNCTION public.reality_set_saved_chat_verified_experience_scope_v1(
 p_owner uuid,p_conversation uuid,p_request uuid,p_source uuid,p_head text,
 p_target uuid,p_target_receipt text,p_verifier_receipt text,p_approval uuid,p_action text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $link$
DECLARE w record; g record; v record; l reality_internal.ppf_verified_experience_scope_v1%rowtype;
 stamp timestamptz; link_source text; finish text;
BEGIN
 IF coalesce(p_action,'') NOT IN ('approve','revoke')
  OR p_owner IS NULL OR p_conversation IS NULL OR p_request IS NULL OR p_source IS NULL
  OR p_target IS NULL OR p_approval IS NULL
  OR coalesce(p_head,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_target_receipt,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_verifier_receipt,'') !~ '^sha256:[a-f0-9]{64}$'
 THEN RETURN NULL; END IF;
 PERFORM 1 FROM public.reality_chat_messages m
 WHERE m.id=p_source AND m.user_id=p_owner AND m.conversation_id=p_conversation
   AND m.request_id=p_request AND m.role='user' FOR UPDATE;
 IF NOT FOUND OR p_head IS DISTINCT FROM
    reality_internal.ppf_saved_request_deadline_head_v1(p_owner,p_source) THEN RETURN NULL; END IF;
 IF p_action='approve' THEN
  SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(p_target,p_owner,p_target_receipt);
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT x.expires_at,x.activated_at INTO g FROM reality_internal.owner_routine_delegations_v1 x
   WHERE x.owner_id=p_owner AND x.enabled AND x.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
    AND x.activated_at=w.grant_activated_at AND x.expires_at>clock_timestamp() FOR UPDATE;
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT r.verifier_readback INTO v FROM reality_internal.external_universe_verified_readback_v1 r
    WHERE r.target_event_id=p_target AND r.external_observation->>'owner_id'=p_owner::text
     AND r.external_observation->>'receipt_sha256'=p_target_receipt
     AND r.verifier_readback->>'owner_id'=p_owner::text
     AND r.verifier_readback->>'target_receipt_sha256'=p_target_receipt
     AND r.verifier_readback->>'receipt_sha256'=p_verifier_receipt
     AND r.verifier_readback->>'standing'='CURRENT_VERIFIED'
     AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 c
      WHERE c.target_event_id=r.target_event_id) FOR SHARE OF r;
  IF NOT FOUND THEN RETURN NULL; END IF;
  stamp:=clock_timestamp();
  link_source:=v.verifier_readback->>'source_ref';
  IF link_source IS NULL OR least(g.expires_at,w.expires_at)<=stamp THEN RETURN NULL; END IF;
  INSERT INTO reality_internal.ppf_verified_experience_scope_v1(
   owner_id,chat_source_id,chat_source_head,target_event_id,target_receipt_sha256,verifier_source_ref,
   valid_until,approval_id,approval_verifier_receipt_sha256,approved_at,approval_source_scope_id,approval_source_scope_revision,approval_grant_activated_at)
  VALUES(p_owner,p_source,p_head,p_target,p_target_receipt,link_source,least(g.expires_at,w.expires_at),
   p_approval,p_verifier_receipt,stamp,w.scope_id,w.scope_revision,g.activated_at)
  ON CONFLICT (owner_id,chat_source_id,chat_source_head,target_event_id) DO NOTHING;
 END IF;
 SELECT * INTO l FROM reality_internal.ppf_verified_experience_scope_v1 z
 WHERE z.owner_id=p_owner AND z.chat_source_id=p_source AND z.chat_source_head=p_head
  AND z.target_event_id=p_target AND z.target_receipt_sha256=p_target_receipt
  AND z.approval_id=p_approval AND z.approval_verifier_receipt_sha256=p_verifier_receipt FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_action='revoke' THEN
  UPDATE reality_internal.ppf_verified_experience_scope_v1 z SET revoked_at=coalesce(z.revoked_at,clock_timestamp())
   WHERE z.owner_id=p_owner AND z.chat_source_id=p_source AND z.chat_source_head=p_head
    AND z.target_event_id=p_target AND z.approval_id=p_approval;
  finish:='EXACT_CHAT_VERIFIED_EXPERIENCE_REVOKED';
 ELSE
  IF l.revoked_at IS NOT NULL OR l.valid_until<=clock_timestamp()
    OR l.verifier_source_ref IS DISTINCT FROM link_source
    OR l.approval_source_scope_id IS DISTINCT FROM w.scope_id
    OR l.approval_source_scope_revision IS DISTINCT FROM w.scope_revision
    OR l.approval_grant_activated_at IS DISTINCT FROM g.activated_at THEN RETURN NULL; END IF;
  finish:='EXACT_CHAT_VERIFIED_EXPERIENCE_APPROVED';
 END IF;
 RETURN jsonb_build_object('status',finish,'owner_id',p_owner,'chat_source_id',p_source,
  'chat_source_head',p_head,'target_event_id',p_target,'target_receipt_sha256',p_target_receipt,
  'approval_id',p_approval,'provider_read_authorized',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false);
END $link$;
REVOKE ALL ON FUNCTION public.reality_set_saved_chat_verified_experience_scope_v1(uuid,uuid,uuid,uuid,text,uuid,text,text,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_set_saved_chat_verified_experience_scope_v1(uuid,uuid,uuid,uuid,text,uuid,text,text,uuid,text)
 TO service_role;

-- Owner-only picker for an exact saved Reality Chat turn. This does not
-- admit evidence to the model. The separate owner action records that link.
CREATE OR REPLACE FUNCTION public.reality_read_saved_chat_verified_experience_choices_v1(
 p_owner uuid,p_conversation uuid,p_request uuid,p_source uuid
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $choices$
DECLARE head text; choices jsonb;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.reality_chat_messages m
   WHERE m.id=p_source AND m.user_id=p_owner AND m.conversation_id=p_conversation
    AND m.request_id=p_request AND m.role='user') THEN RETURN NULL; END IF;
 head:=reality_internal.ppf_saved_request_deadline_head_v1(p_owner,p_source);
 IF head IS NULL THEN RETURN NULL; END IF;
 SELECT coalesce(jsonb_agg(c.item ORDER BY c.recorded_at DESC,c.event_id),'[]'::jsonb) INTO choices
 FROM (
  SELECT v.recorded_at,e.event_id,jsonb_build_object(
   'target_event_id',e.event_id,'target_receipt_sha256',e.evidence_receipt_sha256,
   'verifier_receipt_sha256',v.verifier_readback->>'receipt_sha256',
   'source_system',e.source_provider,'observation_preview',left(e.observation,160),
   'disposition',v.verifier_readback->>'disposition','recorded_at',v.recorded_at,
   'approval_id',l.approval_id) AS item
  FROM reality_internal.external_business_observation_outbox_v1 e
  JOIN reality_internal.external_universe_verified_readback_v1 v ON v.target_event_id=e.event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
   e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=p_owner AND g.enabled
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
    AND least(g.expires_at,w.expires_at)>clock_timestamp()
  LEFT JOIN reality_internal.ppf_verified_experience_scope_v1 l ON l.owner_id=p_owner
   AND l.chat_source_id=p_source AND l.chat_source_head=head AND l.target_event_id=e.event_id
  WHERE e.owner_id=p_owner AND v.external_observation->>'owner_id'=p_owner::text
   AND v.verifier_readback->>'owner_id'=p_owner::text
   AND v.verifier_readback->>'target_receipt_sha256'=e.evidence_receipt_sha256
   AND v.verifier_readback->>'standing'='CURRENT_VERIFIED'
   AND v.verifier_readback->>'disposition' IN ('CONFIRMED','DISPROVEN')
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 c WHERE c.target_event_id=v.target_event_id)
   AND (l.target_event_id IS NULL OR (l.approval_id IS NOT NULL AND l.revoked_at IS NULL
    AND l.valid_until>clock_timestamp() AND l.approval_source_scope_id=w.scope_id
    AND l.approval_source_scope_revision=w.scope_revision AND l.approval_grant_activated_at=g.activated_at
    AND l.approval_verifier_receipt_sha256=v.verifier_readback->>'receipt_sha256'))
  ORDER BY v.recorded_at DESC,e.event_id LIMIT 5
 ) c;
 RETURN jsonb_build_object('status','EXACT_CHAT_VERIFIED_EXPERIENCE_CHOICES',
  'owner_id',p_owner,'chat_source_id',p_source,'source_head_sha256',head,'choices',choices,
  'provider_read_authorized',false,'execution_authorized',false);
END $choices$;
REVOKE ALL ON FUNCTION public.reality_read_saved_chat_verified_experience_choices_v1(uuid,uuid,uuid,uuid)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_saved_chat_verified_experience_choices_v1(uuid,uuid,uuid,uuid)
 TO service_role;

-- One projection for all entries. A business adapter supplies its already
-- established channel and revision; Chat and deadlines need an exact scope
-- link. Both enforce live source consent as well as historical visibility.
-- The existing experience route can attach a verified forecast comparison.
-- This helper does not create a lesson, a causal verdict or an allowance.
-- Exact independently checked causal premises remain separate from the
-- outcome and do not establish the forecast's explanation or applicability.
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_checked_causal_premises_v1(
 p_owner uuid,p_event uuid,p_receipt text,p_as_of timestamptz
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $premises$
 SELECT coalesce(jsonb_agg(items.result ORDER BY items.linked_at DESC,items.key),'[]'::jsonb)
 FROM (
  SELECT DISTINCT ON (l.mechanism_verdict_sha256)
    l.mechanism_verdict_sha256 AS key,l.linked_at,
    proof.item||jsonb_build_object('scope','EXACT_CHECKED_PREMISE_ONLY',
     'evidence_origin_relationship',CASE
      WHEN provenance.mechanism_root IS NULL OR provenance.outcome_root IS NULL THEN 'ORIGIN_RELATION_UNKNOWN'
      WHEN provenance.mechanism_root=provenance.outcome_root THEN 'COMMON_RECORDED_ORIGIN'
      ELSE 'DISTINCT_RECORDED_ROOTS' END,
     'origin_independence_established',false) AS result
  FROM reality_internal.external_verifier_dependency_evidence_v1 l
  JOIN reality_internal.external_verifier_recheck_judgment_v1 successor ON successor.allowance_id=l.successor_allowance_id
  JOIN reality_internal.external_verifier_recheck_judgment_v1 parent ON parent.allowance_id=successor.previous_check_allowance_id
  JOIN reality_internal.external_verifier_recheck_candidate_v1 candidate
   ON candidate.trigger_event_id=parent.trigger_event_id AND candidate.verdict_receipt_sha256=parent.verdict_receipt_sha256
  JOIN reality_internal.external_universe_verified_readback_v1 original ON original.target_event_id=candidate.previous_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    p_event,p_owner,original.verifier_readback->>'target_receipt_sha256') original_scope ON true
  JOIN reality_internal.owner_routine_delegations_v1 delegation ON delegation.owner_id=candidate.owner_id
   AND delegation.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND delegation.activated_at=candidate.grant_activated_at
   AND delegation.enabled AND delegation.expires_at>clock_timestamp()
  CROSS JOIN LATERAL reality_internal.read_verifier_dependency_evidence_v1(successor.allowance_id,parent.allowance_id) proof(item)
  CROSS JOIN LATERAL (SELECT
   reality_internal.read_verifier_evidence_origin_v1(p_owner,p_event,candidate.source_scope_revision,
    candidate.grant_activated_at,original.verifier_readback->>'source_receipt_sha256',least(p_as_of,clock_timestamp())) AS outcome_root,
   reality_internal.read_verifier_evidence_origin_v1(p_owner,l.mechanism_event_id,candidate.source_scope_revision,
    candidate.grant_activated_at,proof.item->>'source_receipt_sha256',least(p_as_of,clock_timestamp())) AS mechanism_root
  ) provenance
  WHERE candidate.owner_id=p_owner AND candidate.previous_event_id=p_event AND candidate.verdict_receipt_sha256=p_receipt
   AND original.verifier_readback->>'receipt_sha256'=p_receipt AND original.verifier_readback->>'standing'='CURRENT_VERIFIED'
   AND original.verifier_readback->>'owner_id'=p_owner::text
   AND original_scope.scope_id=candidate.source_scope_id AND original_scope.scope_revision=candidate.source_scope_revision
   AND original_scope.grant_activated_at=candidate.grant_activated_at
   AND parent.receipt#>>'{dependency_hypothesis,kind}'='CAUSAL'
   AND parent.revoked_at IS NULL AND successor.revoked_at IS NULL AND candidate.known_at<=p_as_of AND l.linked_at<=p_as_of
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 correction
    WHERE correction.target_event_id=p_event AND correction.prior_verifier_receipt_sha256=p_receipt)
   AND proof.item IS NOT NULL
  ORDER BY l.mechanism_verdict_sha256,l.linked_at DESC
 ) items;
$premises$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_checked_causal_premises_v1(uuid,uuid,text,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;

-- Only exact equality with a premise sealed in the original forecast
-- links a mechanism check to that premise. It does not assert equivalence
-- of different wording, applicability at another time, or a full cause.
CREATE OR REPLACE FUNCTION reality_internal.link_ppf_checked_forecast_assumptions_v1(
 original_assumptions jsonb, checks jsonb
) RETURNS jsonb LANGUAGE sql IMMUTABLE SECURITY INVOKER SET search_path TO '' AS $assumption_match$
 SELECT coalesce(jsonb_agg(
  (premise-'original_forecast_assumption_match')||
  CASE WHEN jsonb_typeof(premise->'claim')='string'
    AND (CASE WHEN jsonb_typeof(original_assumptions)='array' THEN original_assumptions ELSE '[]'::jsonb END)
       @> jsonb_build_array(premise->'claim')
   THEN '{"original_forecast_assumption_match":"EXACT_STATEMENT_ONLY"}'::jsonb ELSE '{}'::jsonb END
  ORDER BY ord),'[]'::jsonb)
 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(checks)='array' THEN checks ELSE '[]'::jsonb END)
  WITH ORDINALITY AS items(premise,ord);
$assumption_match$;
REVOKE ALL ON FUNCTION reality_internal.link_ppf_checked_forecast_assumptions_v1(jsonb,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_ppf_forecast_experience_v1(
 p_owner uuid,p_event uuid,p_receipt text,p_as_of timestamptz
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $forecast_experience$
DECLARE match jsonb; premises jsonb;
BEGIN
 match:=reality_internal.read_ppf_recheck_forecast_context_v1(p_owner,p_event,p_receipt,p_as_of);
 IF match IS NULL THEN RETURN NULL; END IF;
 premises:=reality_internal.link_ppf_checked_forecast_assumptions_v1(match->'causal_assumptions',
  reality_internal.read_ppf_checked_causal_premises_v1(p_owner,p_event,p_receipt,p_as_of));
 -- Keep recorded evidence-basis hashes stable when no new causal premise
 -- was available. A premise that was added and then revoked does change
 -- the current basis, so a pending decision cannot reuse it.
 RETURN (match-ARRAY['decision_value_hypothesis','decision_before','causal_assumptions'])
   ||jsonb_build_object('current_applicability_verified',false,'learning_established',false)
   ||CASE WHEN premises='[]'::jsonb THEN '{}'::jsonb
     ELSE jsonb_build_object('independently_checked_causal_premises',premises,'causal_conclusion_established',false) END;
END $forecast_experience$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_forecast_experience_v1(uuid,uuid,text,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(
 p_owner uuid,p_known_before timestamptz,p_channel uuid,p_revision text,
 p_chat_source uuid,p_chat_head text,p_provider text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $scope$
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at))
    ||coalesce((SELECT jsonb_build_object('forecastComparison',m.comparison)
        FROM reality_internal.read_ppf_forecast_experience_v1(e.owner_id,e.event_id,
         v.verifier_readback->>'receipt_sha256',p_known_before) m(comparison)
        WHERE m.comparison IS NOT NULL),'{}'::jsonb) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
    AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 c
     WHERE c.target_event_id=v.target_event_id AND c.known_at<=p_known_before)
    AND (v.verifier_readback->>'verified_at')::timestamptz<=p_known_before
    AND w.expires_at>clock_timestamp() AND g.enabled AND g.expires_at>clock_timestamp()
    AND ((p_channel IS NOT NULL AND p_chat_source IS NULL
      AND w.scope_id=p_channel AND w.scope_revision=p_revision
      AND e.source_provider=coalesce(p_provider,'google-calendar'))
     OR (p_channel IS NULL AND p_chat_source IS NOT NULL AND EXISTS(
      SELECT 1 FROM reality_internal.ppf_verified_experience_scope_v1 link
      WHERE link.owner_id=p_owner AND link.chat_source_id=p_chat_source
       AND link.chat_source_head=p_chat_head AND link.target_event_id=e.event_id
       AND link.target_receipt_sha256=e.evidence_receipt_sha256
       AND link.verifier_source_ref=v.verifier_readback->>'source_ref'
       AND link.revoked_at IS NULL AND link.valid_until>clock_timestamp()
       AND link.approved_at<=p_known_before
       AND link.approval_verifier_receipt_sha256=v.verifier_readback->>'receipt_sha256'
       AND link.approval_source_scope_id=w.scope_id
       AND link.approval_source_scope_revision=w.scope_revision
       AND link.approval_grant_activated_at=g.activated_at
      FOR SHARE OF link NOWAIT)))
    AND v.external_observation->>'owner_id'=p_owner::text
    AND v.external_observation->>'source_ref'=e.source_ref
    AND v.external_observation->>'observation_id'=e.event_id::text
    AND v.external_observation->>'receipt_sha256'=e.evidence_receipt_sha256
    AND v.verifier_readback->>'owner_id'=p_owner::text
    AND v.verifier_readback->>'target_observation_id'=e.event_id::text
    AND v.verifier_readback->>'target_receipt_sha256'=e.evidence_receipt_sha256
    AND v.external_observation->>'claim'=e.observation
    AND v.verifier_readback->>'target_claim_sha256'=
      'sha256:'||encode(sha256(convert_to(to_json(e.observation)::text,'UTF8')),'hex')
    AND v.verifier_readback->>'standing'='CURRENT_VERIFIED'
  ORDER BY e.known_at DESC,e.event_id LIMIT 2 FOR SHARE OF v,g NOWAIT
 ) x
$scope$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_verified_experiences_v1(uuid,timestamptz,uuid,text,uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(
 p_owner uuid,p_known_before timestamptz,p_channel uuid,p_revision text,p_chat_source uuid,p_chat_head text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $compat$
 SELECT reality_internal.read_ppf_verified_experiences_v1(
  p_owner,p_known_before,p_channel,p_revision,p_chat_source,p_chat_head,NULL::text)
$compat$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_verified_experiences_v1(uuid,timestamptz,uuid,text,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- An exact scope can opt in to forecast consideration. The existing
-- read allowance remains the only source of evidence authority.
ALTER TABLE reality_internal.external_observation_source_scope_v1
 ADD COLUMN IF NOT EXISTS forecast_consideration_enabled boolean NOT NULL DEFAULT false;

-- The existing reconsideration index follows the exact verifier receipts
-- that actually entered the sealed evidence basis, including a checked premise.
-- A proposed explanation or a model-supplied citation cannot create an edge.
CREATE OR REPLACE FUNCTION reality_internal.ppf_inquiry_basis_verifier_receipts_v1(p_experiences jsonb,p_previous jsonb)
RETURNS text[] LANGUAGE sql IMMUTABLE SECURITY INVOKER SET search_path TO '' AS $basis_verifiers$
 SELECT ARRAY(SELECT j.receipt FROM (
   SELECT r.item#>>'{verification,receipt_sha256}' AS receipt FROM jsonb_array_elements(p_experiences) r(item)
   UNION
   SELECT check_evidence.item->>'verdict_ref'
   FROM jsonb_array_elements(p_experiences) r(item)
   CROSS JOIN LATERAL jsonb_array_elements(coalesce(
     r.item#>'{forecastComparison,independently_checked_causal_premises}','[]'::jsonb)) check_evidence(item)
   WHERE check_evidence.item->>'scope'='EXACT_CHECKED_PREMISE_ONLY'
   UNION SELECT p_previous->>'correction_verifier_receipt_sha256'
 ) j WHERE j.receipt ~ '^sha256:[a-f0-9]{64}$' ORDER BY j.receipt);
$basis_verifiers$;
REVOKE ALL ON FUNCTION reality_internal.ppf_inquiry_basis_verifier_receipts_v1(jsonb,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 offer jsonb; proposed_forecast jsonb; saved_forecast jsonb; decision_before timestamptz;
 forecast_from timestamptz; forecast_by timestamptz;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
 corrected_prior jsonb;
 fresh boolean; exact_scope jsonb; exact_observation jsonb; experiences jsonb;
BEGIN
 IF coalesce(p_phase,'') NOT IN ('claim','read','record','fresh_reserve','fresh_current','fresh_access','fresh_commit') OR jsonb_typeof(p) IS DISTINCT FROM 'object'
  OR p->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' THEN RETURN NULL; END IF;
 id:=(p->>'event_id')::uuid;
 SELECT * INTO anchor FROM reality_internal.external_business_observation_outbox_v1 WHERE event_id=id;
 IF NOT FOUND OR p->>'owner_id' IS DISTINCT FROM anchor.owner_id::text
  OR p->>'source_ref' IS DISTINCT FROM anchor.source_ref
  OR p->>'evidence_receipt_sha256' IS DISTINCT FROM anchor.evidence_receipt_sha256
   THEN RETURN NULL; END IF;
 -- The same private source boundary validates all admitted adapters.
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(
  anchor.event_id,anchor.owner_id,anchor.evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;

 SELECT g.max_daily_inquiries-(CASE WHEN g.daily_date=current_date THEN g.daily_reserved ELSE 0 END)
 INTO remaining FROM reality_internal.owner_routine_delegations_v1 g
 WHERE g.owner_id=anchor.owner_id AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.enabled
  AND g.activated_at=w.grant_activated_at AND g.expires_at>pg_catalog.clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 at_time:=pg_catalog.clock_timestamp();
 IF w.expires_at<=at_time THEN RETURN NULL; END IF;
 common:=jsonb_build_object('event_id',id,'kind','EXTERNAL_BUSINESS_OBSERVATION',
  'source_ref',anchor.source_ref,'owner_id',anchor.owner_id,'evidence_receipt_sha256',anchor.evidence_receipt_sha256,
  'read_only',true,'execution_authorized',false,'installation_authorized',false,'external_actions_authorized',false,
  'production_changed',false);
 SELECT * INTO review FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=id FOR UPDATE;
 IF review.receipt IS NOT NULL THEN
  IF p_phase='claim' AND review.source_scope_id=w.scope_id
    AND review.source_scope_revision=w.scope_revision AND review.grant_activated_at=w.grant_activated_at
  THEN RETURN review.receipt; END IF;
  RETURN NULL;
 END IF;
 -- An older delivery remains history, not a basis for new current advice.
 IF EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 e
   JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
     e.event_id,e.owner_id,e.evidence_receipt_sha256) current_scope ON true
   WHERE e.owner_id=anchor.owner_id AND e.source_ref=anchor.source_ref AND e.source_provider=anchor.source_provider
    AND e.known_at>anchor.known_at AND current_scope.scope_id=w.scope_id
    AND current_scope.scope_revision=w.scope_revision AND current_scope.grant_activated_at=w.grant_activated_at)
 THEN RETURN common||jsonb_build_object('status','UNIVERSE_EXTERNAL_OBSERVATION_SUPERSEDED'); END IF;

 IF p_phase='claim' THEN
  IF review.claim_until>at_time THEN RETURN common||jsonb_build_object('status','UNIVERSE_EXTERNAL_INQUIRY_BUSY'); END IF;
  -- The current and immediately preceding versions are available up front.
  -- At most one older version on this exact watch may be offered separately.
  fresh:=coalesce(remaining>=2 AND anchor.source_provider='google-calendar' AND w.calendar_connection_id IS NOT NULL AND p->'fresh_calendar_available'='true'::jsonb AND anchor.private_provider_event_id IS NOT NULL,false);
  IF remaining>=2 AND NOT fresh THEN
   SELECT e.event_id INTO potentially_useful
   FROM reality_internal.external_business_observation_outbox_v1 e
   JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(e.event_id,e.owner_id,e.evidence_receipt_sha256) e_wake ON true
   WHERE e.owner_id=anchor.owner_id AND e.source_ref=anchor.source_ref
    AND e.source_provider=anchor.source_provider AND e.known_at<anchor.known_at
    AND e_wake.scope_id=w.scope_id AND e_wake.scope_revision=w.scope_revision
     AND e_wake.grant_activated_at=w.grant_activated_at
   ORDER BY e.known_at DESC,e.event_id OFFSET 1 LIMIT 1;
  END IF;
  reserve_count:=CASE WHEN potentially_useful IS NULL AND NOT fresh THEN 1 ELSE 2 END;
  UPDATE reality_internal.owner_routine_delegations_v1
  SET daily_reserved=CASE WHEN daily_date=current_date THEN daily_reserved+reserve_count ELSE reserve_count END,
   daily_date=current_date,last_reserved_at=at_time,updated_at=at_time
  WHERE owner_id=anchor.owner_id AND expires_at>at_time
   AND (CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)+reserve_count<=max_daily_inquiries;
  IF NOT FOUND THEN RETURN NULL; END IF;
  claimed:=pg_catalog.gen_random_uuid();
  INSERT INTO reality_internal.external_universe_inquiry_v1(
   event_id,claim_id,claim_until,offered_event_id,offer_fresh_read,source_scope_id,source_scope_revision,grant_activated_at)
  VALUES(id,claimed,at_time+interval '2 minutes',potentially_useful,fresh,w.scope_id,w.scope_revision,w.grant_activated_at)
  ON CONFLICT (event_id) DO UPDATE SET claim_id=excluded.claim_id,claim_until=excluded.claim_until,
   offered_event_id=excluded.offered_event_id,offer_fresh_read=excluded.offer_fresh_read,
   source_scope_id=excluded.source_scope_id,source_scope_revision=excluded.source_scope_revision,
   grant_activated_at=excluded.grant_activated_at,
   snapshot_sha256=NULL,selected_read_sha256=NULL,fresh_read_id=NULL,fresh_read_observation=NULL;
  RETURN common||jsonb_build_object('status','UNIVERSE_EVIDENCE_WAKE_LEASED','claim_id',claimed,
   'scope','EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1','model_inquiry_authorized',true,
   'follow_up_model_reserved',fresh OR potentially_useful IS NOT NULL);
 END IF;

 IF review.claim_id IS NULL OR p->>'claim_id' IS DISTINCT FROM review.claim_id::text OR review.claim_until<=at_time
   OR review.source_scope_id IS DISTINCT FROM w.scope_id OR review.source_scope_revision IS DISTINCT FROM w.scope_revision
   OR review.grant_activated_at IS DISTINCT FROM w.grant_activated_at
  THEN RETURN NULL; END IF;
 requested_option:=(p ? 'evidence_option_id' OR p ? 'evidence_option_sha256');
 -- Bind to the same source history. Other calendars and sources need their
 -- own scoped read receipts; they are never inferred from this delivery.
 SELECT jsonb_agg(jsonb_build_object('owner_id',o.owner_id,'source_ref',o.source_ref,
  'source_read_authorized',true,'observation_receipt_sha256',o.evidence_receipt_sha256,
  'evidence_basis_sha256',o.provider_revision_sha256,'observation',o.observation,
  'known_at',to_char(o.known_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'effective_at',to_char(o.effective_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'))
  ORDER BY o.known_at DESC,o.event_id) INTO snapshot
 FROM (SELECT e.* FROM reality_internal.external_business_observation_outbox_v1 e
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(e.event_id,e.owner_id,e.evidence_receipt_sha256) e_wake ON true
  WHERE e.owner_id=anchor.owner_id AND e.source_ref=anchor.source_ref AND e.source_provider=anchor.source_provider
   AND (e.event_id=id OR e.known_at<anchor.known_at)
   AND e_wake.scope_id=w.scope_id AND e_wake.scope_revision=w.scope_revision
     AND e_wake.grant_activated_at=w.grant_activated_at
   AND e.event_id IS DISTINCT FROM review.offered_event_id
  ORDER BY e.known_at DESC,e.event_id LIMIT CASE WHEN review.offer_fresh_read OR review.offered_event_id IS NOT NULL THEN 2 ELSE 4 END) o;
 IF review.offer_fresh_read THEN
  IF anchor.source_provider<>'google-calendar' OR w.calendar_connection_id IS NULL OR anchor.private_provider_event_id IS NULL THEN RETURN NULL; END IF;
  follow_up_sha:='sha256:'||encode(sha256(convert_to(jsonb_build_array('calendar-exact-read-v1',review.claim_id,
   anchor.evidence_receipt_sha256,w.scope_revision,anchor.private_provider_event_id)::text,'UTF8')),'hex');
  listed_option:=jsonb_build_object('id','read_1','owner_id',anchor.owner_id,'source_ref',anchor.source_ref,
   'read_only',true,'exact_read_authorized',true,'basis_sha256',follow_up_sha,'max_cost_units',1,
   'description','Read the current provider record again. Use only if it could change the understanding.');
  follow_up:=review.fresh_read_observation;
 ELSIF review.offered_event_id IS NOT NULL THEN
  SELECT jsonb_build_object('owner_id',e.owner_id,'source_ref',e.source_ref,'source_read_authorized',true,
   'observation_receipt_sha256',e.evidence_receipt_sha256,'evidence_basis_sha256',e.provider_revision_sha256,
   'observation',e.observation,'known_at',to_char(e.known_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
   'effective_at',to_char(e.effective_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'))
  INTO follow_up
  FROM reality_internal.external_business_observation_outbox_v1 e
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(e.event_id,e.owner_id,e.evidence_receipt_sha256) e_wake ON true
  WHERE e.event_id=review.offered_event_id AND e.owner_id=anchor.owner_id AND e.source_ref=anchor.source_ref
    AND e.source_provider=anchor.source_provider AND e.known_at<anchor.known_at
    AND e_wake.scope_id=w.scope_id AND e_wake.scope_revision=w.scope_revision
     AND e_wake.grant_activated_at=w.grant_activated_at;
  IF follow_up IS NULL THEN RETURN NULL; END IF;
  follow_up_sha:='sha256:'||encode(sha256(convert_to(jsonb_build_array(review.claim_id,
   anchor.evidence_receipt_sha256,follow_up)::text,'UTF8')),'hex');
  listed_option:=jsonb_build_object('id','read_1','owner_id',anchor.owner_id,'source_ref',anchor.source_ref,
   'read_only',true,'exact_read_authorized',true,'basis_sha256',follow_up_sha,'max_cost_units',1,
   'description','Earlier stored version of the same source, known at '||(follow_up->>'known_at'));
 END IF;
 IF requested_option AND (follow_up_sha IS NULL OR p->>'evidence_option_id' IS DISTINCT FROM 'read_1'
   OR p->>'evidence_option_sha256' IS DISTINCT FROM follow_up_sha)
 THEN RETURN NULL; END IF;
 -- An earlier model advisory can be reconsidered, not promoted to evidence.
 -- Same live watch revision, exact source and owner, and recorded before the
 -- current observation was known. Untimestamped legacy advisories stay out.
 SELECT jsonb_build_object('owner_id',e.owner_id,'source_ref',e.source_ref,
  'read_only',true,'execution_authorized',false,'independently_verified',false,
  'anchor_receipt_sha256',e.evidence_receipt_sha256,
  'decision_receipt_sha256',h.receipt->>'decision_receipt_sha256',
  'known_at',h.receipt->>'recorded_at','findings',h.receipt->'decision'->'findings')
 INTO prior
 FROM reality_internal.external_business_observation_outbox_v1 e
 JOIN reality_internal.external_universe_inquiry_v1 h ON h.event_id=e.event_id
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(e.event_id,e.owner_id,e.evidence_receipt_sha256) old_wake ON true
 WHERE e.owner_id=anchor.owner_id AND e.source_ref=anchor.source_ref AND e.source_provider=anchor.source_provider
   AND old_wake.scope_id=w.scope_id AND old_wake.scope_revision=w.scope_revision
     AND old_wake.grant_activated_at=w.grant_activated_at
   AND e.known_at<anchor.known_at
   AND (h.receipt->>'recorded_at')::timestamptz<anchor.known_at
   AND h.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
   AND h.receipt->>'decision_receipt_sha256' ~ '^sha256:[a-f0-9]{64}$'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_universe_verdict_reconsideration_v1 pending
     WHERE pending.decision_event_id=h.event_id)
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- A newer correction advisory is not the original inquiry and not a new observation.
 -- Reuse it under the same live evidence scope only, after it actually existed.
 SELECT jsonb_build_object('owner_id',e.owner_id,'source_ref',e.source_ref,
  'read_only',true,'execution_authorized',false,'independently_verified',false,
  'anchor_receipt_sha256',e.evidence_receipt_sha256,
  'decision_receipt_sha256',pnd.receipt->>'decision_receipt_sha256',
  'known_at',pnd.receipt->>'recorded_at','findings',pnd.receipt#>'{decision,findings}',
  'correction_verifier_receipt_sha256',c.receipt_sha256)
 INTO corrected_prior
 FROM reality_internal.external_universe_verdict_reconsideration_v1 pnd
 JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=pnd.decision_event_id
 JOIN reality_internal.external_outcome_verdict_correction_v1 c ON c.correction_id=pnd.correction_id
 JOIN reality_internal.external_outcome_source_allowance_v1 a ON a.source_grant_id=c.source_grant_id
 JOIN reality_internal.external_universe_verified_readback_v1 root ON root.target_event_id=c.target_event_id
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
  e.event_id,e.owner_id,e.evidence_receipt_sha256) previous_scope ON true
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
  c.target_event_id,c.owner_id,c.proof->>'target_receipt_sha256') target_scope ON true
 WHERE e.owner_id=anchor.owner_id AND c.owner_id=anchor.owner_id
   AND e.source_ref=anchor.source_ref AND e.source_provider=anchor.source_provider
   AND pnd.source_scope_id=w.scope_id AND previous_scope.scope_id=w.scope_id AND target_scope.scope_id=w.scope_id
   AND pnd.source_scope_revision=w.scope_revision AND previous_scope.scope_revision=w.scope_revision
   AND target_scope.scope_revision=w.scope_revision
   AND pnd.grant_activated_at=w.grant_activated_at AND previous_scope.grant_activated_at=w.grant_activated_at
   AND target_scope.grant_activated_at=w.grant_activated_at
   AND e.known_at<anchor.known_at AND (pnd.receipt->>'recorded_at')::timestamptz<anchor.known_at
   AND pnd.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
   AND a.revoked_at IS NULL AND least(a.expires_at,previous_scope.expires_at,target_scope.expires_at)>clock_timestamp()
   AND root.verifier_readback->>'standing'='CURRENT_VERIFIED'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 c2
     WHERE c2.target_event_id=c.target_event_id AND c2.prior_verifier_receipt_sha256=c.receipt_sha256)
   AND CASE WHEN jsonb_typeof(pnd.receipt#>'{decision,findings}')='array'
        THEN jsonb_array_length(pnd.receipt#>'{decision,findings}') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (pnd.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1 FOR SHARE OF a,root;
 IF corrected_prior IS NOT NULL AND (prior IS NULL OR
   (corrected_prior->>'known_at')::timestamptz>(prior->>'known_at')::timestamptz)
 THEN prior:=corrected_prior; END IF;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 offer:=reality_internal.read_ppf_inquiry_forecast_offer_v1(anchor.owner_id,id,anchor.evidence_receipt_sha256);
 fingerprint:='sha256:'||encode(sha256(convert_to(
  (jsonb_build_array(snapshot,prior,listed_option,experiences)||
    CASE WHEN offer IS NULL THEN '[]'::jsonb ELSE jsonb_build_array(offer) END)::text,'UTF8')),'hex');

 IF p_phase IN ('fresh_reserve','fresh_current','fresh_access','fresh_commit') THEN
  IF NOT review.offer_fresh_read OR NOT requested_option OR review.snapshot_sha256 IS DISTINCT FROM fingerprint
   OR review.fresh_read_observation IS NOT NULL THEN RETURN NULL; END IF;
  exact_scope:=(common-'kind')||jsonb_build_object('claim_id',review.claim_id,'evidence_option_id','read_1',
   'evidence_option_sha256',follow_up_sha,'connection_id',w.calendar_connection_id,'channel_id',w.scope_id,
   'channel_revision',w.scope_revision);
  IF p_phase='fresh_reserve' THEN
   IF review.fresh_read_id IS NOT NULL OR review.selected_read_sha256 IS NOT NULL THEN RETURN NULL; END IF;
   claimed:=pg_catalog.gen_random_uuid();
   UPDATE reality_internal.external_universe_inquiry_v1 SET fresh_read_id=claimed,selected_read_sha256=follow_up_sha
   WHERE event_id=id;
   RETURN exact_scope||jsonb_build_object('status','CALENDAR_EXACT_READ_RESERVED','read_id',claimed);
  END IF;
  IF review.fresh_read_id IS NULL OR review.selected_read_sha256 IS DISTINCT FROM follow_up_sha
   OR p->>'read_id' IS DISTINCT FROM review.fresh_read_id::text OR p->>'channel_id' IS DISTINCT FROM w.scope_id::text
   OR p->>'connection_id' IS DISTINCT FROM w.calendar_connection_id::text
   OR p->>'channel_revision' IS DISTINCT FROM w.scope_revision THEN RETURN NULL; END IF;
  exact_scope:=exact_scope||jsonb_build_object('read_id',review.fresh_read_id);
  IF p_phase='fresh_current' THEN
   RETURN exact_scope||jsonb_build_object('status','CALENDAR_EXACT_READ_CURRENT');
  ELSIF p_phase='fresh_access' THEN
   RETURN exact_scope||jsonb_build_object('status','CALENDAR_EXACT_PRIVATE_LOCATOR','provider_event_id',anchor.private_provider_event_id);
  END IF;
  exact_observation:=p->'observation';
  IF jsonb_typeof(exact_observation) IS DISTINCT FROM 'object'
   OR exact_observation->>'owner_id' IS DISTINCT FROM anchor.owner_id::text
   OR exact_observation->>'source_ref' IS DISTINCT FROM anchor.source_ref
   OR coalesce(exact_observation->>'provider_revision_sha256','') !~ '^sha256:[0-9a-f]{64}$'
   OR coalesce(length(exact_observation->>'observation'),0) NOT BETWEEN 1 AND 1600
   OR coalesce(exact_observation->>'known_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T'
   OR (exact_observation->>'known_at')::timestamptz<anchor.known_at
   OR (exact_observation->>'known_at')::timestamptz>at_time+interval '5 seconds' THEN RETURN NULL; END IF;
  receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('fresh-calendar-observation-v1',review.fresh_read_id,exact_observation)::text,'UTF8')),'hex');
  follow_up:=jsonb_build_object('owner_id',anchor.owner_id,'source_ref',anchor.source_ref,'source_read_authorized',true,
   'observation_receipt_sha256',receipt,'evidence_basis_sha256',exact_observation->>'provider_revision_sha256',
   'observation',exact_observation->>'observation','known_at',exact_observation->>'known_at','effective_at',exact_observation->>'effective_at');
  UPDATE reality_internal.external_universe_inquiry_v1 SET fresh_read_observation=follow_up WHERE event_id=id;
  RETURN exact_scope||jsonb_build_object('status','CALENDAR_EXACT_READ_RECORDED','observation_receipt_sha256',receipt,
   'provider_revision_sha256',exact_observation->>'provider_revision_sha256');
 END IF;

 IF p_phase='read' THEN
  IF review.snapshot_sha256 IS NOT NULL AND review.snapshot_sha256<>fingerprint THEN RETURN NULL; END IF;
  IF requested_option AND (review.snapshot_sha256 IS DISTINCT FROM fingerprint OR
      (review.selected_read_sha256 IS NOT NULL AND review.selected_read_sha256<>follow_up_sha))
  THEN RETURN NULL; END IF;
  IF requested_option AND review.offer_fresh_read AND follow_up IS NULL THEN
   RETURN common||jsonb_build_object('status','UNIVERSE_FRESH_READ_REQUIRED','claim_id',review.claim_id);
  END IF;
  UPDATE reality_internal.external_universe_inquiry_v1 SET snapshot_sha256=fingerprint,
   selected_read_sha256=CASE WHEN requested_option THEN follow_up_sha ELSE selected_read_sha256 END WHERE event_id=id;
  RETURN common||jsonb_build_object('status','UNIVERSE_EVIDENCE_WAKE_CURRENT','claim_id',review.claim_id,
   'model_inquiry_authorized',true,'observations',snapshot,'prior_findings',prior,'external_experiences',experiences,
   'authorized_read_options',CASE WHEN listed_option IS NULL THEN '[]'::jsonb ELSE jsonb_build_array(listed_option) END)
   ||CASE WHEN offer IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('forecast_offer',offer) END
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 -- Historical evidence stays readable as-of, but don't publish new advice
 -- relying on a verdict superseded while this claim was in flight.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(experiences) r(item)
  JOIN reality_internal.external_outcome_verdict_correction_v1 c
   ON c.prior_verifier_receipt_sha256=r.item#>>'{verification,receipt_sha256}'
  WHERE c.owner_id=anchor.owner_id) THEN RETURN NULL; END IF;
 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to((jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)||
    CASE WHEN p?'forecast_proposal' THEN jsonb_build_array(p->'forecast_proposal') ELSE '[]'::jsonb END)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'advisory_signal',CASE WHEN jsonb_typeof(p->'advisory_signal')='object'
    AND p#>>'{advisory_signal,output_sha256}'=p->>'decision_sha256'
    AND p#>>'{advisory_signal,intake_packet}' ~ '^rsp:[0-9a-f]{32},'sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 -- The proposal is separate from the advisory and cannot change its authority.
 IF p?'forecast_proposal' THEN
  proposed_forecast:=p->'forecast_proposal';
  IF offer IS NULL OR jsonb_typeof(proposed_forecast) IS DISTINCT FROM 'object'
   OR octet_length(proposed_forecast::text)>4096
   OR (proposed_forecast-ARRAY['offer_ref','success_probability','expected_from','expected_by','decision_before',
      'decision_value','rationale','causal_assumptions','reconsider_when'])<>'{}'::jsonb
   OR proposed_forecast->>'offer_ref' IS DISTINCT FROM offer->>'offer_ref'
   OR jsonb_typeof(proposed_forecast->'success_probability') IS DISTINCT FROM 'number'
   OR jsonb_typeof(proposed_forecast->'decision_value') IS DISTINCT FROM 'string'
   OR length(btrim(proposed_forecast->>'decision_value')) NOT BETWEEN 1 AND 280
   OR NOT (coalesce(decision->'evidence_ids','[]'::jsonb)?'evidence_1')
   OR EXISTS(SELECT 1 FROM unnest(ARRAY['expected_from','expected_by','decision_before']) AS k
      WHERE coalesce(proposed_forecast->>k,'') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$')
  THEN RETURN NULL; END IF;
  BEGIN
   decision_before:=(proposed_forecast->>'decision_before')::timestamptz;
   forecast_from:=(proposed_forecast->>'expected_from')::timestamptz;
   forecast_by:=(proposed_forecast->>'expected_by')::timestamptz;
  EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
  IF decision_before<=clock_timestamp() OR decision_before>forecast_from OR forecast_by>(offer->>'available_until')::timestamptz
  THEN RETURN NULL; END IF;
  saved_forecast:=reality_internal.record_ppf_exact_forecast_v1(review.claim_id,NULL,anchor.owner_id,id,
   anchor.evidence_receipt_sha256,forecast_from,forecast_by,(proposed_forecast->>'success_probability')::numeric,
   (proposed_forecast-ARRAY['offer_ref','success_probability','expected_from','expected_by'])||
   jsonb_build_object('advisory_receipt_sha256',receipt,'snapshot_sha256',fingerprint));
  IF saved_forecast IS NULL THEN RETURN NULL; END IF;
  common:=common||jsonb_build_object('forecast_id',saved_forecast->'forecast_id');
 END IF;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common,
  basis_verifier_receipts=reality_internal.ppf_inquiry_basis_verifier_receipts_v1(experiences,prior)
 WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;


-- One independent correction, one affected decision, one bounded new inquiry.
-- A delivery carries an identity only. It cannot request a source read or authorize work.
ALTER TABLE reality_internal.external_universe_verdict_reconsideration_v1
 ADD COLUMN IF NOT EXISTS wake_id uuid NOT NULL DEFAULT pg_catalog.gen_random_uuid(),
 ADD COLUMN IF NOT EXISTS claim_id uuid,
 ADD COLUMN IF NOT EXISTS claim_until timestamptz,
 ADD COLUMN IF NOT EXISTS receipt jsonb;
CREATE UNIQUE INDEX IF NOT EXISTS external_universe_verdict_wake_id_v1
 ON reality_internal.external_universe_verdict_reconsideration_v1(wake_id);

CREATE OR REPLACE FUNCTION reality_internal.external_universe_verdict_wake_v1(
 p_owner uuid,p_channel uuid,p_revision text,p_phase text,p jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $wake$
DECLARE pending reality_internal.external_universe_verdict_reconsideration_v1%rowtype;
 c reality_internal.external_outcome_verdict_correction_v1%rowtype;
 original reality_internal.external_business_observation_outbox_v1%rowtype;
 previous reality_internal.external_universe_inquiry_v1%rowtype;
 w record; target record; delegated record; allowed record; stamp timestamptz;
 base jsonb; observed jsonb; advisory jsonb; answer jsonb; raw text; claim uuid;
BEGIN
 IF coalesce(p_phase,'') NOT IN ('claim','read','record') OR jsonb_typeof(p) IS DISTINCT FROM 'object'
  OR p->>'kind' IS DISTINCT FROM 'VERIFIED_VERDICT_CORRECTION' OR p->>'owner_id' IS DISTINCT FROM p_owner::text
  OR coalesce(p->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 SELECT * INTO pending FROM reality_internal.external_universe_verdict_reconsideration_v1 WHERE wake_id=(p->>'event_id')::uuid;
 IF NOT FOUND OR pending.source_scope_id IS DISTINCT FROM p_channel
  OR pending.source_scope_revision IS DISTINCT FROM p_revision
  OR (p ? 'affected_event_id' AND p->>'affected_event_id' IS DISTINCT FROM pending.decision_event_id::text)
 THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.external_outcome_verdict_correction_v1 WHERE correction_id=pending.correction_id;
 IF NOT FOUND OR c.owner_id IS DISTINCT FROM p_owner OR c.receipt_sha256 IS DISTINCT FROM p->>'evidence_receipt_sha256' THEN RETURN NULL; END IF;
 SELECT * INTO original FROM reality_internal.external_business_observation_outbox_v1 WHERE event_id=pending.decision_event_id;
 IF NOT FOUND OR original.owner_id IS DISTINCT FROM p_owner OR original.source_ref IS DISTINCT FROM p->>'source_ref' THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(
   original.event_id,p_owner,original.evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO target FROM reality_internal.read_external_observation_source_scope_v1(
   c.target_event_id,p_owner,c.proof->>'target_receipt_sha256');
 IF NOT FOUND OR w.scope_id IS DISTINCT FROM p_channel OR target.scope_id IS DISTINCT FROM p_channel
  OR w.scope_revision IS DISTINCT FROM p_revision OR target.scope_revision IS DISTINCT FROM p_revision
  OR w.grant_activated_at IS DISTINCT FROM pending.grant_activated_at
  OR target.grant_activated_at IS DISTINCT FROM pending.grant_activated_at THEN RETURN NULL; END IF;
 SELECT * INTO delegated FROM reality_internal.owner_routine_delegations_v1
 WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
  AND activated_at=pending.grant_activated_at AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO allowed FROM reality_internal.external_outcome_source_allowance_v1
 WHERE source_grant_id=c.source_grant_id AND owner_id=p_owner AND revoked_at IS NULL FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 superseding
    WHERE superseding.target_event_id=c.target_event_id AND superseding.prior_verifier_receipt_sha256=c.receipt_sha256)
  OR NOT EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 root
    WHERE root.target_event_id=c.target_event_id AND root.verifier_readback->>'standing'='CURRENT_VERIFIED')
 THEN RETURN NULL; END IF;
 SELECT * INTO previous FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=original.event_id;
 IF NOT FOUND OR previous.receipt->>'decision_receipt_sha256' IS DISTINCT FROM pending.decision_receipt_sha256
  OR previous.receipt->>'owner_id' IS DISTINCT FROM p_owner::text
  OR previous.receipt->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED' THEN RETURN NULL; END IF;
 SELECT * INTO pending FROM reality_internal.external_universe_verdict_reconsideration_v1
 WHERE correction_id=c.correction_id AND decision_event_id=original.event_id FOR UPDATE;
 stamp:=clock_timestamp();
 IF least(w.expires_at,target.expires_at,delegated.expires_at,allowed.expires_at)<=stamp THEN RETURN NULL; END IF;
 base:=jsonb_build_object('event_id',pending.wake_id,'owner_id',p_owner,'kind','VERIFIED_VERDICT_CORRECTION',
  'source_ref',original.source_ref,'evidence_receipt_sha256',c.receipt_sha256,
  'read_only',true,'installation_authorized',false,'execution_authorized',false,
  'external_actions_authorized',false,'production_changed',false);
 IF p_phase='claim' THEN
  IF pending.receipt IS NOT NULL THEN RETURN pending.receipt; END IF;
  IF pending.claim_until>stamp THEN RETURN base||jsonb_build_object('status','UNIVERSE_EXTERNAL_INQUIRY_BUSY'); END IF;
  -- An interrupted model attempt is not safe to repeat without new authority.
  IF pending.claim_id IS NOT NULL THEN RETURN NULL; END IF;
  UPDATE reality_internal.owner_routine_delegations_v1 SET
   daily_reserved=(CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)+1,
   daily_date=current_date,last_reserved_at=stamp,updated_at=stamp
  WHERE owner_id=p_owner AND enabled AND activated_at=delegated.activated_at AND expires_at>stamp
   AND (CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)<max_daily_inquiries;
  IF NOT FOUND THEN RETURN NULL; END IF;
  claim:=pg_catalog.gen_random_uuid();
  UPDATE reality_internal.external_universe_verdict_reconsideration_v1 SET claim_id=claim,claim_until=stamp+interval '2 minutes'
   WHERE wake_id=pending.wake_id;
  RETURN base||jsonb_build_object('status','UNIVERSE_EVIDENCE_WAKE_LEASED','claim_id',claim,
   'scope','EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1','model_inquiry_authorized',true,'follow_up_model_reserved',false);
 END IF;
 IF pending.receipt IS NOT NULL OR pending.claim_id IS NULL OR pending.claim_until<=stamp
  OR p->>'claim_id' IS DISTINCT FROM pending.claim_id::text THEN RETURN NULL; END IF;
 IF p_phase='read' THEN
  SELECT jsonb_build_object('owner_id',p_owner,'source_ref',original.source_ref,
    'observation_receipt_sha256',c.receipt_sha256,'evidence_basis_sha256',c.proof->>'target_claim_sha256',
    'source_read_authorized',true,'known_at',c.known_at,
    'verdict_correction',jsonb_build_object('kind','INDEPENDENT_VERDICT_CORRECTION',
     'correction_receipt_sha256',c.receipt_sha256,'superseded_receipt_sha256',c.prior_verifier_receipt_sha256,
     'affected_decision_receipt_sha256',pending.decision_receipt_sha256,'known_at',c.known_at,
     'verified_at',c.proof->>'verified_at','exact_claim',o.observation,
     'disposition',CASE c.proof->>'outcome_check' WHEN 'MATCH' THEN 'CONFIRMED' ELSE 'DISPROVEN' END))
  INTO observed FROM reality_internal.external_business_observation_outbox_v1 o WHERE event_id=c.target_event_id;
  advisory:=jsonb_build_object('owner_id',p_owner,'source_ref',original.source_ref,'read_only',true,
    'execution_authorized',false,'independently_verified',false,'anchor_receipt_sha256',original.evidence_receipt_sha256,
    'decision_receipt_sha256',pending.decision_receipt_sha256,'known_at',previous.receipt->>'recorded_at',
    'findings',previous.receipt#>'{decision,findings}');
  RETURN base||jsonb_build_object('status','UNIVERSE_EVIDENCE_WAKE_CURRENT','claim_id',pending.claim_id,
   'model_inquiry_authorized',true,'observations',jsonb_build_array(observed),'prior_findings',advisory);
 END IF;
 raw:=p->>'decision_text';
 IF p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM pending.decision_receipt_sha256
  OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$' OR coalesce(octet_length(raw),0) NOT BETWEEN 2 AND 10000
  OR 'sha256:'||encode(sha256(convert_to(raw,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 BEGIN answer:=raw::jsonb; EXCEPTION WHEN invalid_text_representation THEN RETURN NULL; END;
 IF jsonb_typeof(answer) IS DISTINCT FROM 'object' OR coalesce(answer->>'mode','') NOT IN ('suggest','defer')
  OR jsonb_typeof(answer->'evidence_ids') IS DISTINCT FROM 'array'
  OR NOT (answer->'evidence_ids' @> '["evidence_1"]') THEN RETURN NULL; END IF;
 base:=base||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',pending.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'prior_advisory_receipt_sha256',pending.decision_receipt_sha256,'decision',answer,
  'recorded_at',to_char(stamp AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'decision_receipt_sha256','sha256:'||encode(sha256(convert_to(jsonb_build_array(pending.wake_id,
    c.receipt_sha256,pending.decision_receipt_sha256,p->>'basis_sha256',p->>'decision_sha256')::text,'UTF8')),'hex'));
 UPDATE reality_internal.external_universe_verdict_reconsideration_v1 SET receipt=base WHERE wake_id=pending.wake_id;
 RETURN base;
END $wake$;
REVOKE ALL ON FUNCTION reality_internal.external_universe_verdict_wake_v1(uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

-- Exact installation binding for a hosted isolate. An administrator may
-- provision this independently of owner consent, but it cannot create or
-- extend a provider watch or an evidence-only delegation. No OAuth values
-- are stored here or returned by this RPC.
CREATE TABLE IF NOT EXISTS reality_internal.isolate_external_universe_delivery_v1(
 singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),
 capability_sha256 text NOT NULL CHECK(capability_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 owner_id uuid NOT NULL,
 channel_id uuid NOT NULL REFERENCES reality_internal.calendar_evidence_watch_v1(channel_id),
 channel_revision text NOT NULL CHECK(channel_revision ~ '^sha256:[0-9a-f]{64}$'),
 expires_at timestamptz NOT NULL
);
ALTER TABLE reality_internal.isolate_external_universe_delivery_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_external_universe_delivery_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_isolate_external_universe_delivery_v1(
 p_capability text,p_owner uuid,p_channel uuid,p_path text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $fn$
DECLARE scope reality_internal.isolate_external_universe_delivery_v1%rowtype;
 requested_event uuid;
BEGIN
 IF p_owner IS NULL OR p_channel IS NULL OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR pg_catalog.jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO scope FROM reality_internal.isolate_external_universe_delivery_v1
 WHERE singleton AND owner_id=p_owner AND channel_id=p_channel AND expires_at>pg_catalog.clock_timestamp()
  AND capability_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- Use the same lock order as delivery and inquiry; never validate one
 -- revision and then hand off to a replaced or revoked watch.
 PERFORM 1 FROM reality_internal.calendar_evidence_watch_v1 w
 WHERE w.channel_id=scope.channel_id AND w.owner_id=scope.owner_id
  AND w.channel_revision=scope.channel_revision AND w.revoked_at IS NULL FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_path='calendar' AND p_phase IN ('read','enqueue','lease','access','commit','dispatch','ack','cursor_expired') THEN
  RETURN reality_internal.calendar_evidence_delivery_v1(p_phase,p_channel,p_payload);
 END IF;
 IF p_path='universe' AND p_phase IN ('claim','read','record','fresh_reserve','fresh_current','fresh_access','fresh_commit')
  AND p_payload->>'owner_id'=p_owner::text
  AND coalesce(p_payload->>'event_id','') ~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' THEN
  IF p_payload->>'kind'='VERIFIED_VERDICT_CORRECTION' THEN
   RETURN reality_internal.external_universe_verdict_wake_v1(p_owner,p_channel,scope.channel_revision,p_phase,p_payload);
  END IF;
  requested_event:=(p_payload->>'event_id')::uuid;
  IF EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 o
    JOIN reality_internal.calendar_evidence_wake_v1 w ON w.wake_sha256=o.intake_wake_sha256
    WHERE o.event_id=requested_event AND o.owner_id=p_owner AND w.channel_id=scope.channel_id
     AND w.envelope->>'channel_revision'=scope.channel_revision) THEN
   RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload);
  END IF;
 END IF;
 RETURN NULL;
END $fn$;
REVOKE ALL ON FUNCTION public.reality_isolate_external_universe_delivery_v1(text,uuid,uuid,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_external_universe_delivery_v1(text,uuid,uuid,text,text,jsonb) TO service_role;


-- The independently hosted verifier has a separate, exact transport
-- attestation. No business ingress, deadline, model or Chat credential may
-- select this binding. It neither creates nor extends the source allowance.
CREATE TABLE IF NOT EXISTS reality_internal.isolate_external_outcome_verifier_v1(
 capability_sha256 text PRIMARY KEY CHECK(capability_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 source_grant_id uuid NOT NULL REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id),
 expires_at timestamptz NOT NULL,
 revoked_at timestamptz
);
ALTER TABLE reality_internal.isolate_external_outcome_verifier_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_external_outcome_verifier_v1 FROM PUBLIC,anon,authenticated,service_role;

-- This adapter is reachable only through the prebound independent verifier.
-- A normal check cannot turn itself into a correction or publish a wake.
ALTER TABLE reality_internal.external_universe_verdict_reconsideration_v1
 ADD COLUMN IF NOT EXISTS published_at timestamptz;
CREATE OR REPLACE FUNCTION reality_internal.isolate_verifier_correction_v1(
 p_grant uuid,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $host_correction$
DECLARE grant_scope reality_internal.external_outcome_source_allowance_v1%rowtype;
 watch record; target jsonb; allowance jsonb; attempted jsonb; result jsonb; c reality_internal.external_outcome_verdict_correction_v1%rowtype;
BEGIN
 IF p_phase='record' THEN
  SELECT * INTO watch FROM reality_internal.read_external_observation_source_scope_v1(p_target,p_owner,p_receipt);
  IF NOT FOUND THEN RETURN NULL; END IF;
  PERFORM 1 FROM reality_internal.owner_routine_delegations_v1 WHERE owner_id=p_owner
   AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND activated_at=watch.grant_activated_at
   AND enabled AND expires_at>clock_timestamp() FOR UPDATE;
  IF NOT FOUND THEN RETURN NULL; END IF;
 END IF;
 target:=reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 IF target IS NULL THEN RETURN NULL; END IF;
 SELECT * INTO grant_scope FROM reality_internal.external_outcome_source_allowance_v1
 WHERE source_grant_id=p_grant AND owner_id=p_owner AND target_observation_id=p_target AND target_receipt_sha256=p_receipt
  AND revalidation_of_receipt_sha256 IS NOT NULL AND revoked_at IS NULL AND expires_at>clock_timestamp()
  AND target_claim_sha256=target->>'target_claim_sha256' AND source_system<>target->>'target_source_system'
  AND source_ref<>target->>'target_source_ref' FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 allowance:=jsonb_build_object('owner_id',p_owner,'target_observation_id',p_target,'target_receipt_sha256',p_receipt,
  'source_grant_id',p_grant,'source_system',grant_scope.source_system,'source_ref',grant_scope.source_ref,
  'target_claim_sha256',grant_scope.target_claim_sha256,'expires_at',grant_scope.expires_at,
  'status','CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE','read_only',true,
  'source_read_authorized',true,'execution_authorized',false);
 IF p_phase='target' AND p_payload='{}' THEN RETURN target; END IF;
 IF p_phase='allowance' AND p_payload='{}' THEN RETURN allowance; END IF;
 IF p_phase='record' AND p_payload->'allowance'=allowance THEN
  attempted:=reality_internal.append_external_outcome_correction_v1(p_owner,p_target,p_grant,p_payload->'proof');
  IF attempted IS NULL THEN RETURN NULL; END IF;
 END IF;
 SELECT * INTO c FROM reality_internal.external_outcome_verdict_correction_v1 WHERE source_grant_id=p_grant;
 IF p_phase='replay' AND p_payload=allowance THEN
  result:=allowance-'status'-'expires_at';
  IF NOT FOUND THEN RETURN result||jsonb_build_object('status','EXTERNAL_OUTCOME_NO_RECORDED_VERIFICATION'); END IF;
  RETURN result||jsonb_build_object('status','EXTERNAL_OUTCOME_PREVIOUSLY_VERIFIED',
   'verification_id',c.correction_id,'receipt_sha256',c.receipt_sha256);
 END IF;
 IF c.correction_id IS NULL THEN RETURN NULL; END IF;
 IF p_phase='dispatch' AND p_payload->>'receipt_sha256'=c.receipt_sha256 THEN
  SELECT coalesce(jsonb_agg(x.event),'[]'::jsonb) INTO result FROM (
   SELECT jsonb_build_object('event_id',pending.wake_id,'owner_id',p_owner,'kind','VERIFIED_VERDICT_CORRECTION',
    'source_ref',d.source_ref,'evidence_receipt_sha256',c.receipt_sha256,'affected_event_id',d.event_id) AS event
   FROM reality_internal.external_universe_verdict_reconsideration_v1 pending
   JOIN reality_internal.external_business_observation_outbox_v1 d
    ON d.event_id=pending.decision_event_id AND d.owner_id=p_owner
   WHERE pending.correction_id=c.correction_id AND pending.published_at IS NULL AND pending.receipt IS NULL
    AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 successor
     WHERE successor.target_event_id=c.target_event_id AND successor.prior_verifier_receipt_sha256=c.receipt_sha256)
   ORDER BY pending.wake_id LIMIT 16
  ) x;
  RETURN jsonb_build_object('status','CORRECTION_WAKES_READY','receipt_sha256',c.receipt_sha256,
   'wakes',result,'execution_authorized',false);
 END IF;
 IF p_phase='ack' AND p_payload->>'receipt_sha256'=c.receipt_sha256 THEN
  UPDATE reality_internal.external_universe_verdict_reconsideration_v1
  SET published_at=coalesce(published_at,clock_timestamp())
  WHERE correction_id=c.correction_id AND wake_id::text=p_payload->>'wake_id';
  IF FOUND THEN RETURN jsonb_build_object('status','CORRECTION_WAKE_PUBLISHED','execution_authorized',false); END IF;
 END IF;
 IF p_phase='record' AND attempted IS NOT NULL THEN
  RETURN (c.proof-'outcome_check')||jsonb_build_object('schema','reality-independent-external-outcome-readback-v1',
   'standing','CURRENT_VERIFIED','verification_id',c.correction_id,'receipt_sha256',c.receipt_sha256,
   'disposition',CASE c.proof->>'outcome_check' WHEN 'MATCH' THEN 'CONFIRMED' ELSE 'DISPROVEN' END);
 END IF;
 RETURN NULL;
END $host_correction$;
REVOKE ALL ON FUNCTION reality_internal.isolate_verifier_correction_v1(uuid,uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;


-- An advisory can use only its already approved exact source grant. Reserve
-- one actual provider attempt independently of the model lease. Do not
-- silently retry a provider read after losing an in-flight acknowledgment.
CREATE UNIQUE INDEX IF NOT EXISTS external_verifier_recheck_source_once_v1
 ON reality_internal.external_verifier_recheck_judgment_v1(check_source_grant_id);
CREATE OR REPLACE FUNCTION reality_internal.isolate_adaptive_verifier_check_v1(
 p_grant uuid,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $adaptive$
DECLARE
 c reality_internal.external_verifier_recheck_candidate_v1%rowtype;
 j reality_internal.external_verifier_recheck_judgment_v1%rowtype;
 g reality_internal.external_outcome_source_allowance_v1%rowtype;
 before_row reality_internal.external_universe_verified_readback_v1%rowtype;
 new_scope record; old_scope record; grant_until timestamptz; expires timestamptz;
 stamp timestamptz; out jsonb; proof jsonb; expected_check text; prior_check text;
 evidence_origin text; common_origin boolean; mechanism_offer jsonb; mechanism boolean; original_receipt text; a jsonb;
BEGIN
 IF p_phase NOT IN ('adaptive_admit','adaptive_target','adaptive_allowance','adaptive_replay','adaptive_record','adaptive_unresolved','adaptive_followup')
  OR (p_payload-ARRAY['trigger_event_id','verdict_receipt_sha256','check_lease_id','operation'])<>'{}'::jsonb
  OR coalesce(p_payload->>'trigger_event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  OR coalesce(p_payload->>'verdict_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.external_verifier_recheck_candidate_v1
  WHERE owner_id=p_owner AND trigger_event_id=(p_payload->>'trigger_event_id')::uuid
   AND verdict_receipt_sha256=p_payload->>'verdict_receipt_sha256';
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO new_scope FROM reality_internal.read_external_observation_source_scope_v1(
   c.trigger_event_id,p_owner,c.new_evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO before_row FROM reality_internal.external_universe_verified_readback_v1 WHERE target_event_id=c.previous_event_id;
 IF NOT FOUND THEN RETURN NULL; END IF;
 original_receipt:=before_row.verifier_readback->>'target_receipt_sha256';
 SELECT * INTO old_scope FROM reality_internal.read_external_observation_source_scope_v1(c.previous_event_id,p_owner,original_receipt);
 IF NOT FOUND OR new_scope.scope_id IS DISTINCT FROM c.source_scope_id
  OR new_scope.scope_revision IS DISTINCT FROM c.source_scope_revision
  OR new_scope.grant_activated_at IS DISTINCT FROM c.grant_activated_at
  OR old_scope.scope_id IS DISTINCT FROM c.source_scope_id
  OR old_scope.scope_revision IS DISTINCT FROM c.source_scope_revision
  OR old_scope.grant_activated_at IS DISTINCT FROM c.grant_activated_at THEN RETURN NULL; END IF;
 SELECT expires_at INTO grant_until FROM reality_internal.owner_routine_delegations_v1
  WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
   AND activated_at=c.grant_activated_at AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO j FROM reality_internal.external_verifier_recheck_judgment_v1
  WHERE trigger_event_id=c.trigger_event_id AND verdict_receipt_sha256=c.verdict_receipt_sha256
   AND check_source_grant_id=p_grant AND revoked_at IS NULL AND receipt->>'status'='RECHECK_RECOMMENDED'
   AND receipt->'execution_authorized'='false'::jsonb AND receipt->'external_read_authorized'='false'::jsonb
   FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO g FROM reality_internal.external_outcome_source_allowance_v1
  WHERE source_grant_id=p_grant AND owner_id=p_owner AND target_observation_id=p_target
   AND target_receipt_sha256=p_receipt
   AND revoked_at IS NULL FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 mechanism:=j.mechanism_check_kind IS NOT NULL;
 IF mechanism THEN
  mechanism_offer:=reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id);
  IF mechanism_offer IS NULL OR j.receipt#>>'{dependency_hypothesis,kind}' IS DISTINCT FROM j.mechanism_check_kind
  THEN RETURN NULL; END IF;
 ELSIF p_target<>c.previous_event_id OR p_receipt IS DISTINCT FROM original_receipt
  OR g.revalidation_of_receipt_sha256 IS DISTINCT FROM c.verdict_receipt_sha256 THEN RETURN NULL; END IF;
 expected_check:='sha256:'||encode(sha256(convert_to(
  jsonb_build_array(j.allowance_id,g.source_grant_id,c.verdict_receipt_sha256)::text,'UTF8')),'hex');
 IF j.receipt->>'check_ref' IS DISTINCT FROM expected_check THEN RETURN NULL; END IF;
 stamp:=clock_timestamp();
 expires:=least(j.expires_at,j.useful_until,g.expires_at,old_scope.expires_at,new_scope.expires_at,grant_until,(mechanism_offer->>'scope_expires_at')::timestamptz);
 IF expires<=stamp THEN RETURN NULL; END IF;
 IF j.previous_check_allowance_id IS NOT NULL AND
    reality_internal.read_verifier_followup_basis_v1(j.allowance_id) IS NULL THEN RETURN NULL; END IF;
 IF p_phase='adaptive_followup' THEN
  IF p_payload?'check_lease_id' OR p_payload?'operation' OR
     coalesce(j.check_receipt->>'status','') NOT IN ('ADAPTIVE_CHECK_UNRESOLVED','ADAPTIVE_CHECK_VERDICT_UNCHANGED')
  THEN RETURN NULL; END IF;
  RETURN (SELECT jsonb_build_object('status','VERIFIER_FOLLOWUP_READY','execution_authorized',false,'notice',
   jsonb_build_object('kind','VERIFIER_RECHECK_CANDIDATE','owner_id',p_owner,'event_id',k.trigger_event_id,
    'source_ref',b.source_ref,'evidence_receipt_sha256',k.new_evidence_receipt_sha256,
    'verdict_receipt_sha256',k.verdict_receipt_sha256))
   FROM reality_internal.external_verifier_recheck_judgment_v1 n
   JOIN reality_internal.external_verifier_recheck_candidate_v1 k
    ON k.trigger_event_id=n.trigger_event_id AND k.verdict_receipt_sha256=n.verdict_receipt_sha256
   JOIN reality_internal.external_observation_source_scope_v1 b ON b.event_id=k.trigger_event_id
   JOIN reality_internal.external_outcome_source_allowance_v1 g2 ON g2.source_grant_id=n.check_source_grant_id
   JOIN reality_internal.external_universe_verified_readback_v1 v ON v.target_event_id=c.previous_event_id
   WHERE n.previous_check_allowance_id=j.allowance_id AND n.lease_id IS NULL
     AND b.revoked_at IS NULL AND b.owner_id=p_owner AND b.scope_id=k.source_scope_id
     AND b.scope_revision=k.source_scope_revision AND b.grant_activated_at=k.grant_activated_at
     AND b.evidence_receipt_sha256=k.new_evidence_receipt_sha256
     AND (b.release_delivery_capability_sha256 IS NOT NULL OR b.business_delivery_capability_sha256 IS NOT NULL)
     AND v.verifier_readback->>'standing'='CURRENT_VERIFIED' AND v.verifier_readback->>'receipt_sha256'=k.verdict_receipt_sha256
     AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 r
       WHERE r.target_event_id=c.previous_event_id AND r.prior_verifier_receipt_sha256=k.verdict_receipt_sha256)
     AND least(n.expires_at,n.useful_until,b.expires_at,g2.expires_at,grant_until)
       >clock_timestamp()+n.check_duration_ms*interval '1 millisecond'
     AND reality_internal.read_verifier_followup_basis_v1(n.allowance_id) IS NOT NULL);
 END IF;
 IF p_phase='adaptive_admit' AND j.check_receipt IS NOT NULL THEN
  RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RECOVERED','result',j.check_receipt);
 END IF;
 SELECT * INTO before_row FROM reality_internal.external_universe_verified_readback_v1
  WHERE target_event_id=c.previous_event_id;
 IF NOT FOUND OR before_row.verifier_readback->>'standing' IS DISTINCT FROM 'CURRENT_VERIFIED'
  OR before_row.verifier_readback->>'receipt_sha256' IS DISTINCT FROM c.verdict_receipt_sha256
  OR (NOT mechanism AND before_row.verifier_readback->>'target_claim_sha256' IS DISTINCT FROM g.target_claim_sha256)
  OR EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 r
    WHERE r.target_event_id=c.previous_event_id AND r.prior_verifier_receipt_sha256=c.verdict_receipt_sha256)
 THEN RETURN NULL; END IF;
 IF p_phase='adaptive_admit' THEN
  IF (mechanism AND EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 v
      WHERE v.target_event_id=p_target)) OR j.check_lease_id IS NOT NULL OR j.check_cost_units>j.read_budget_units
   OR expires<=stamp+j.check_duration_ms*interval '1 millisecond' THEN RETURN NULL; END IF;
  j.check_lease_id:=pg_catalog.gen_random_uuid();
  UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET
   check_lease_id=j.check_lease_id,check_started_at=stamp,check_lease_until=least(expires,stamp+interval '45 seconds')
   WHERE allowance_id=j.allowance_id;
  RETURN jsonb_build_object('status','ADAPTIVE_CHECK_LEASED','check_lease_id',j.check_lease_id);
 END IF;
 IF j.check_lease_id IS NULL OR p_payload->>'check_lease_id' IS DISTINCT FROM j.check_lease_id::text
  OR j.check_lease_until<=stamp OR j.check_receipt IS NOT NULL THEN RETURN NULL; END IF;
 IF p_phase='adaptive_unresolved' THEN
  IF coalesce(p_payload#>>'{operation,status}','') NOT IN ('EXTERNAL_OUTCOME_NOT_ESTABLISHED','EXTERNAL_OUTCOME_READ_BASIS_CHANGED')
    OR ((p_payload->'operation')?'reason' AND
      (p_payload#>>'{operation,status}' IS DISTINCT FROM 'EXTERNAL_OUTCOME_NOT_ESTABLISHED' OR
       coalesce(p_payload#>>'{operation,reason}','') NOT IN ('SOURCE_PENDING','SOURCE_INCONCLUSIVE','SOURCE_RECORD_AMBIGUOUS')))
  THEN RETURN NULL; END IF;
  out:=jsonb_strip_nulls(jsonb_build_object('status','ADAPTIVE_CHECK_UNRESOLVED','execution_authorized',false,
    'source_assessment_reason',p_payload#>>'{operation,reason}',
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint));
 ELSIF mechanism THEN
  -- Existing independent readback, but with the mechanism as its own
  -- exact target. Never call the original-claim correction routine here.
  a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
  IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM p_grant::text THEN RETURN NULL; END IF;
  IF p_phase='adaptive_target' THEN
   RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
  ELSIF p_phase='adaptive_allowance' THEN RETURN a;
  ELSIF p_phase='adaptive_replay' THEN RETURN NULL; -- a separate older verdict cannot serve as the new check
  ELSIF p_phase='adaptive_record' THEN
   proof:=p_payload#>'{operation,proof}';
   IF a IS DISTINCT FROM p_payload#>'{operation,allowance}' OR octet_length(proof::text)>4096
    OR proof->>'source_receipt_sha256'=before_row.verifier_readback->>'source_receipt_sha256'
    OR EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 v WHERE v.target_event_id=p_target)
   THEN RETURN NULL; END IF;
   BEGIN
    IF coalesce(proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
     OR (proof->>'verified_at')::timestamptz<j.check_started_at
     OR (proof->>'verified_at')::timestamptz>stamp
    THEN RETURN NULL; END IF;
   EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
   out:=reality_internal.record_external_outcome_under_allowance_v1(p_owner,p_target,proof,a);
   IF out IS NULL THEN RETURN NULL; END IF;
   INSERT INTO reality_internal.external_verifier_dependency_evidence_v1(
    successor_allowance_id,hypothesis_sha256,mechanism_event_id,mechanism_verdict_sha256,mechanism_source_grant_id)
   SELECT n.allowance_id,'sha256:'||encode(sha256(convert_to((j.receipt->'dependency_hypothesis')::text,'UTF8')),'hex'),
    p_target,out->>'receipt_sha256',p_grant
   FROM reality_internal.external_verifier_recheck_judgment_v1 n
   WHERE n.previous_check_allowance_id=j.allowance_id AND n.revoked_at IS NULL
   ON CONFLICT DO NOTHING;
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_VERDICT_UNCHANGED','source_assessment_reason','DEPENDENCY_CLAIM_CHECKED',
    'source_receipt_sha256',proof->>'source_receipt_sha256','mechanism_verdict_sha256',out->>'receipt_sha256',
    'source_ref',g.source_ref,'verified_at',proof->>'verified_at','execution_authorized',false,
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RESULT_RECORDED','result',out);
  END IF;
  RETURN NULL;
 ELSIF p_phase='adaptive_record' THEN
  proof:=p_payload#>'{operation,proof}';
  IF jsonb_typeof(proof) IS DISTINCT FROM 'object' OR
    reality_internal.isolate_verifier_correction_v1(p_grant,p_owner,p_target,p_receipt,'allowance','{}')
       IS DISTINCT FROM p_payload#>'{operation,allowance}' THEN RETURN NULL; END IF;
  BEGIN
   IF coalesce(proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
    OR (proof->>'verified_at')::timestamptz<j.check_started_at
    OR (proof->>'verified_at')::timestamptz>stamp THEN RETURN NULL; END IF;
  EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
  prior_check:=CASE before_row.verifier_readback->>'disposition' WHEN 'CONFIRMED' THEN 'MATCH' WHEN 'DISPROVEN' THEN 'CONTRADICTS' END;
  IF prior_check IS NULL THEN RETURN NULL; END IF;
  -- Validate the scoped proof before interpreting agreement, contradiction, or reuse.
   IF coalesce(proof->>'outcome_check','') NOT IN ('MATCH','CONTRADICTS')
    OR proof->>'schema' IS DISTINCT FROM 'reality-independent-outcome-source-readback-v1'
    OR proof->>'owner_id' IS DISTINCT FROM p_owner::text OR proof->>'target_observation_id' IS DISTINCT FROM p_target::text
    OR proof->>'target_receipt_sha256' IS DISTINCT FROM p_receipt OR proof->>'target_claim_sha256' IS DISTINCT FROM g.target_claim_sha256
    OR proof->>'source_system' IS DISTINCT FROM g.source_system OR proof->>'source_ref' IS DISTINCT FROM g.source_ref
    OR proof->'read_only' IS DISTINCT FROM 'true'::jsonb OR proof->'source_read_authorized' IS DISTINCT FROM 'true'::jsonb
    OR proof->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
    OR octet_length(proof::text)>4096
    OR coalesce(proof->>'source_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$'
    OR proof->>'source_receipt_sha256'=p_receipt
    OR proof->>'source_receipt_sha256'=before_row.verifier_readback->>'source_receipt_sha256'
    OR coalesce(proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
   THEN RETURN NULL; END IF;
  IF EXISTS(
   WITH RECURSIVE earlier(allowance_id,previous_id,result) AS (
    SELECT prior.allowance_id,prior.previous_check_allowance_id,prior.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 prior
     WHERE prior.allowance_id=j.previous_check_allowance_id
    UNION
    SELECT prior.allowance_id,prior.previous_check_allowance_id,prior.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 prior JOIN earlier e ON prior.allowance_id=e.previous_id
   )
   SELECT 1 FROM earlier WHERE result->>'source_receipt_sha256'=proof->>'source_receipt_sha256'
  ) THEN
   -- Preserve what was reported, including a contradiction, but do not
   -- count the same source receipt as new independent evidence.
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_UNRESOLVED','execution_authorized',false,
    'source_assessment_reason','SOURCE_RECEIPT_REUSED','reported_outcome_check',proof->>'outcome_check',
    'source_ref',g.source_ref,'source_receipt_sha256',proof->>'source_receipt_sha256','verified_at',proof->>'verified_at',
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RESULT_RECORDED','result',out);
  END IF;
  evidence_origin:=reality_internal.read_verifier_evidence_origin_v1(
   p_owner,p_target,c.source_scope_revision,c.grant_activated_at,proof->>'source_receipt_sha256',stamp);
  IF evidence_origin IS NOT NULL THEN
   WITH RECURSIVE earlier(allowance_id,previous_id,result) AS (
    SELECT x.allowance_id,x.previous_check_allowance_id,x.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 x WHERE x.allowance_id=j.previous_check_allowance_id
    UNION
    SELECT x.allowance_id,x.previous_check_allowance_id,x.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 x JOIN earlier e ON x.allowance_id=e.previous_id
   ), considered(receipt) AS (
    SELECT p_receipt UNION SELECT before_row.verifier_readback->>'source_receipt_sha256'
    UNION SELECT result->>'source_receipt_sha256' FROM earlier
   )
   SELECT EXISTS(SELECT 1 FROM considered WHERE receipt IS NOT NULL AND
    reality_internal.read_verifier_evidence_origin_v1(
     p_owner,p_target,c.source_scope_revision,c.grant_activated_at,receipt,stamp)=evidence_origin)
   INTO common_origin;
  END IF;
  IF common_origin IS TRUE THEN
   -- A different receipt and a different provider do not constitute another
   -- source when the independently recorded ancestry converges.
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_UNRESOLVED','execution_authorized',false,
    'source_assessment_reason','SOURCE_COMMON_ORIGIN','evidence_origin_status','COMMON_RECORDED_ORIGIN',
    'origin_receipt_sha256',evidence_origin,'reported_outcome_check',proof->>'outcome_check',
    'source_ref',g.source_ref,'source_receipt_sha256',proof->>'source_receipt_sha256','verified_at',proof->>'verified_at',
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RESULT_RECORDED','result',out);
  END IF;
  IF proof->>'outcome_check'=prior_check THEN
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_VERDICT_UNCHANGED',
    'evidence_origin_status','INDEPENDENCE_NOT_ESTABLISHED',
    'source_receipt_sha256',proof->>'source_receipt_sha256','verified_at',proof->>'verified_at','execution_authorized',false,
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_SAME_VERDICT','result',out);
  END IF;
  out:=reality_internal.isolate_verifier_correction_v1(p_grant,p_owner,p_target,p_receipt,'record',p_payload->'operation');
  IF out IS NULL THEN RETURN NULL; END IF;
  UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=jsonb_build_object(
   'status','EXTERNAL_OUTCOME_VERIFICATION_RECORDED','receipt_sha256',out->>'receipt_sha256',
   'verification_id',out->>'verification_id','execution_authorized',false) WHERE allowance_id=j.allowance_id;
  RETURN out;
 ELSE
  RETURN reality_internal.isolate_verifier_correction_v1(
   p_grant,p_owner,p_target,p_receipt,substring(p_phase from 10),p_payload->'operation');
 END IF;
 UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
 RETURN out;
END $adaptive$;
REVOKE ALL ON FUNCTION reality_internal.isolate_adaptive_verifier_check_v1(uuid,uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record','dispatch','ack',
    'forecast_recheck_ready','adaptive_admit','adaptive_target','adaptive_allowance','adaptive_replay','adaptive_record','adaptive_unresolved','adaptive_followup')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF starts_with(p_phase,'adaptive_') THEN
  RETURN reality_internal.isolate_adaptive_verifier_check_v1(
   binding.source_grant_id,p_owner,p_target,p_receipt,p_phase,p_payload);
 END IF;
 IF p_phase NOT IN ('dispatch','ack') AND EXISTS(
   SELECT 1 FROM reality_internal.external_verifier_recheck_judgment_v1 j WHERE j.check_source_grant_id=binding.source_grant_id
 ) THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.external_outcome_source_allowance_v1 g
  WHERE g.source_grant_id=binding.source_grant_id AND g.revalidation_of_receipt_sha256 IS NOT NULL)
 THEN RETURN reality_internal.isolate_verifier_correction_v1(
  binding.source_grant_id,p_owner,p_target,p_receipt,p_phase,p_payload); END IF;
 IF p_phase IN ('dispatch','ack') THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
 ELSIF p_phase='forecast_recheck_ready' AND a->>'source_system'='github-actions'
  AND p_payload=jsonb_build_object('receipt_sha256',p_payload->>'receipt_sha256')
  AND coalesce(p_payload->>'receipt_sha256','')~'^sha256:[a-f0-9]{64}$' THEN
  RETURN reality_internal.read_ppf_forecast_recheck_delivery_v1(p_owner,p_target,p_payload->>'receipt_sha256');
 ELSIF p_phase='replay' AND p_payload=a THEN
  RETURN reality_internal.read_external_outcome_verifier_replay_v1(p_owner,p_target,p_receipt,a);
 ELSIF p_phase='record' AND p_payload->'allowance'=a
  AND p_payload->'proof'->>'target_receipt_sha256'=p_receipt THEN
  RETURN reality_internal.record_external_outcome_under_allowance_v1(p_owner,p_target,p_payload->'proof',a);
 END IF;
 RETURN NULL;
END $host$;
REVOKE ALL ON FUNCTION public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb)
 TO service_role;

-- Permit a hosted consumer to read/reason over one already persisted Reality
-- release observation. No INSERT/UPDATE grant is added for any caller.
ALTER TABLE reality_internal.external_observation_source_scope_v1
 ADD COLUMN IF NOT EXISTS release_delivery_capability_sha256 text CHECK(
  release_delivery_capability_sha256 IS NULL OR
  (source_system='reality-release' AND release_delivery_capability_sha256 ~ '^sha256:[0-9a-f]{64}$'));

CREATE UNIQUE INDEX IF NOT EXISTS external_observation_release_delivery_capability_v1
 ON reality_internal.external_observation_source_scope_v1(release_delivery_capability_sha256)
 WHERE release_delivery_capability_sha256 IS NOT NULL;

-- Exact, opted-in delivery for already admitted non-release business observations.
-- Calendar retains its separate watch and credential. No public enrollment.
ALTER TABLE reality_internal.external_observation_source_scope_v1
 ADD COLUMN IF NOT EXISTS business_delivery_capability_sha256 text CHECK(
  business_delivery_capability_sha256 IS NULL OR
  (source_system NOT IN ('reality-release','google-calendar')
   AND business_delivery_capability_sha256 ~ '^sha256:[0-9a-f]{64}$'));
CREATE UNIQUE INDEX IF NOT EXISTS external_observation_business_delivery_capability_v1
 ON reality_internal.external_observation_source_scope_v1(business_delivery_capability_sha256)
 WHERE business_delivery_capability_sha256 IS NOT NULL;

-- Historical RPC name retained for in-service release configurations.
CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid; correction boolean; bound record; recheck boolean; ready jsonb;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record','recheck_ready','recheck_claim','recheck_read','recheck_record','recheck_check_ready','standing_recover')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR coalesce(p_payload->>'kind','') NOT IN ('EXTERNAL_BUSINESS_OBSERVATION','VERIFIED_VERDICT_CORRECTION','VERIFIER_RECHECK_CANDIDATE')
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 correction:=p_payload->>'kind'='VERIFIED_VERDICT_CORRECTION';
 recheck:=p_payload->>'kind'='VERIFIER_RECHECK_CANDIDATE';
 IF (p_phase='recheck_ready' AND p_payload->>'kind'<>'EXTERNAL_BUSINESS_OBSERVATION')
  OR ((p_phase IN ('recheck_claim','recheck_read','recheck_record','recheck_check_ready')) IS DISTINCT FROM recheck)
  OR (recheck AND (coalesce(p_payload->>'verdict_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$'
   OR (p_payload - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256','verdict_receipt_sha256',
     'lease_id','result'])<>'{}'::jsonb
   OR (p_phase='recheck_claim' AND (p_payload?'lease_id' OR p_payload?'result'))
   OR (p_phase IN ('recheck_read','recheck_record') AND coalesce(p_payload->>'lease_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$')
   OR (p_phase='recheck_read' AND p_payload?'result')))
 THEN RETURN NULL; END IF;
 IF correction AND coalesce(p_payload->>'affected_event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(CASE WHEN correction THEN p_payload->>'affected_event_id' ELSE p_payload->>'event_id' END)::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 SELECT s.scope_id,s.owner_id,s.grant_activated_at INTO bound FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event
  AND starts_with(s.source_ref,'provider:'||s.source_system||':')
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND (correction OR s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256')
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND (CASE WHEN s.source_system='reality-release' THEN s.release_delivery_capability_sha256
            ELSE s.business_delivery_capability_sha256 END)
       ='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_phase IN ('standing_recover') THEN
  IF p_payload->>'kind'<>'EXTERNAL_BUSINESS_OBSERVATION'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 e
    WHERE e.event_id=sought_event AND e.owner_id=bound.owner_id
     AND e.source_provider NOT IN ('reality-release','google-calendar')
     AND e.source_ref=p_payload->>'source_ref'
     AND e.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256')
   OR (p_payload - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256',
      'claim_id','intent_id','evidence_fingerprint'])<>'{}'::jsonb
   OR (p_phase='standing_recover' AND
    (p_payload ?| ARRAY['claim_id','intent_id','evidence_fingerprint']))
  THEN RETURN NULL; END IF;
  RETURN reality_internal.exact_standing_business_parent_v1(p_phase,bound.owner_id,sought_event,
   p_payload->>'evidence_receipt_sha256',p_scope_revision,p_payload);
 END IF;
 IF p_phase='recheck_ready' THEN
  SELECT coalesce(jsonb_agg(x.verdict_receipt_sha256 ORDER BY x.verdict_receipt_sha256),'[]'::jsonb)
  INTO ready FROM (
    SELECT c.verdict_receipt_sha256 FROM reality_internal.external_verifier_recheck_candidate_v1 c
    JOIN reality_internal.external_verifier_recheck_judgment_v1 j
     ON j.trigger_event_id=c.trigger_event_id AND j.verdict_receipt_sha256=c.verdict_receipt_sha256
    JOIN reality_internal.external_outcome_source_allowance_v1 a ON a.source_grant_id=j.check_source_grant_id
    JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=c.owner_id AND g.enabled
      AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.activated_at=bound.grant_activated_at
    WHERE c.trigger_event_id=sought_event AND c.owner_id=bound.owner_id AND c.source_scope_id=bound.scope_id
     AND c.source_scope_revision=p_scope_revision AND c.grant_activated_at=bound.grant_activated_at
     AND c.new_evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
     AND j.lease_id IS NULL AND j.revoked_at IS NULL AND j.previous_check_allowance_id IS NULL
     AND j.check_cost_units<=j.read_budget_units
     AND a.owner_id=bound.owner_id AND ((j.mechanism_check_kind IS NULL AND a.target_observation_id=c.previous_event_id
     AND a.revalidation_of_receipt_sha256=c.verdict_receipt_sha256)
      OR reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL) AND a.revoked_at IS NULL
     AND least(j.expires_at,j.useful_until,a.expires_at,g.expires_at)
       >clock_timestamp()+j.check_duration_ms*interval '1 millisecond'
    ORDER BY c.verdict_receipt_sha256 LIMIT 16
  ) x;
  RETURN jsonb_build_object('status','VERIFIER_RECHECK_DELIVERIES_READY','verdict_receipts',ready,'execution_authorized',false);
 END IF;
 IF p_phase='recheck_check_ready' THEN
  RETURN (SELECT jsonb_build_object('status','VERIFIER_ADAPTIVE_CHECK_READY','execution_authorized',false,'notice',
    jsonb_build_object('kind','VERIFIER_ADAPTIVE_EXACT_CHECK','owner_id',c.owner_id,
     'trigger_event_id',c.trigger_event_id,'target_observation_id',g.target_observation_id,
     'target_receipt_sha256',g.target_receipt_sha256,'verdict_receipt_sha256',c.verdict_receipt_sha256))
   FROM reality_internal.external_verifier_recheck_candidate_v1 c
   JOIN reality_internal.external_verifier_recheck_judgment_v1 j
    ON j.trigger_event_id=c.trigger_event_id AND j.verdict_receipt_sha256=c.verdict_receipt_sha256
   JOIN reality_internal.external_outcome_source_allowance_v1 g ON g.source_grant_id=j.check_source_grant_id
   WHERE c.trigger_event_id=sought_event AND c.owner_id=bound.owner_id AND c.source_scope_id=bound.scope_id
    AND c.source_scope_revision=p_scope_revision AND c.grant_activated_at=bound.grant_activated_at
    AND c.verdict_receipt_sha256=p_payload->>'verdict_receipt_sha256'
    AND c.new_evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
    AND j.check_lease_id IS NULL AND j.receipt->>'status'='RECHECK_RECOMMENDED'
    AND (j.previous_check_allowance_id IS NULL OR reality_internal.read_verifier_followup_basis_v1(j.allowance_id) IS NOT NULL)
    AND j.revoked_at IS NULL AND g.revoked_at IS NULL AND g.owner_id=c.owner_id
    AND ((j.mechanism_check_kind IS NULL AND g.target_observation_id=c.previous_event_id
      AND g.revalidation_of_receipt_sha256=c.verdict_receipt_sha256) OR
     (j.receipt#>>'{dependency_hypothesis,kind}'=j.mechanism_check_kind
      AND reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL))
    AND EXISTS(SELECT 1 FROM reality_internal.owner_routine_delegations_v1 own
      WHERE own.owner_id=c.owner_id AND own.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND own.enabled
       AND own.activated_at=c.grant_activated_at AND own.expires_at>clock_timestamp())
    AND least(j.expires_at,j.useful_until,g.expires_at)>clock_timestamp());
 END IF;
 IF recheck THEN
  RETURN reality_internal.external_verifier_recheck_judgment_v1(
   substring(p_phase from 9),bound.owner_id,sought_event,p_payload->>'verdict_receipt_sha256',
   (p_payload->>'lease_id')::uuid,p_payload->'result');
 END IF;
 IF correction THEN RETURN reality_internal.external_universe_verdict_wake_v1(
  bound.owner_id,bound.scope_id,p_scope_revision,p_phase,p_payload); END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;

-- Append-only expectations and their exact independent outcome comparison.
-- Only the existing private Ledger can use this seam; no public endpoint,
-- no new source permission, and no model eligibility or execution decision.
CREATE TABLE IF NOT EXISTS reality_internal.ppf_exact_forecast_v1(
 forecast_id uuid PRIMARY KEY,
 owner_id uuid NOT NULL,
 target_event_id uuid NOT NULL REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 target_receipt_sha256 text NOT NULL,
 target_claim_sha256 text NOT NULL,
 source_grant_id uuid NOT NULL REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id),
 scope_revision text NOT NULL,
 grant_activated_at timestamptz NOT NULL,
 previous_forecast_id uuid UNIQUE REFERENCES reality_internal.ppf_exact_forecast_v1(forecast_id),
 issued_at timestamptz NOT NULL,
 evidence_known_as_of timestamptz NOT NULL CHECK(evidence_known_as_of<=issued_at),
 expected_from timestamptz NOT NULL CHECK(expected_from>issued_at),
 expected_by timestamptz NOT NULL CHECK(expected_by>=expected_from),
 success_probability numeric NOT NULL CHECK(success_probability BETWEEN 0 AND 1),
 basis jsonb NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS ppf_exact_forecast_initial_v1 ON reality_internal.ppf_exact_forecast_v1(source_grant_id)
 WHERE previous_forecast_id IS NULL;
ALTER TABLE reality_internal.ppf_exact_forecast_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.ppf_exact_forecast_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE TABLE IF NOT EXISTS reality_internal.ppf_exact_forecast_evaluation_v1(
 forecast_id uuid PRIMARY KEY REFERENCES reality_internal.ppf_exact_forecast_v1(forecast_id),
 outcome_receipt_sha256 text NOT NULL,
 evaluation jsonb NOT NULL
);
ALTER TABLE reality_internal.ppf_exact_forecast_evaluation_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.ppf_exact_forecast_evaluation_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.record_ppf_exact_forecast_v1(
 p_id uuid,p_previous uuid,p_owner uuid,p_event uuid,p_receipt text,
 p_from timestamptz,p_by timestamptz,p_probability numeric,p_basis jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $forecast$
DECLARE a jsonb; w record; stamp timestamptz; saved reality_internal.ppf_exact_forecast_v1%rowtype; grant_id uuid;
BEGIN
 IF p_id IS NULL OR p_owner IS NULL OR p_event IS NULL OR p_id IS NOT DISTINCT FROM p_previous
  OR p_from IS NULL OR p_by IS NULL OR NOT isfinite(p_from) OR NOT isfinite(p_by) OR p_by<p_from
  OR p_probability IS NULL OR p_probability NOT BETWEEN 0 AND 1
  OR jsonb_typeof(p_basis) IS DISTINCT FROM 'object' OR octet_length(p_basis::text)>4096
  OR (p_basis-ARRAY['rationale','causal_assumptions','reconsider_when','decision_before','decision_value',
     'advisory_receipt_sha256','snapshot_sha256'])<>'{}'::jsonb
  OR jsonb_typeof(p_basis->'rationale') IS DISTINCT FROM 'string'
  OR jsonb_typeof(p_basis->'causal_assumptions') IS DISTINCT FROM 'array'
  OR jsonb_typeof(p_basis->'reconsider_when') IS DISTINCT FROM 'array'
 THEN RETURN NULL; END IF;
 IF length(btrim(p_basis->>'rationale')) NOT BETWEEN 1 AND 800
  OR jsonb_array_length(p_basis->'causal_assumptions')>8 OR jsonb_array_length(p_basis->'reconsider_when')>8
  OR EXISTS(SELECT 1 FROM jsonb_array_elements((p_basis->'causal_assumptions')||(p_basis->'reconsider_when')) item
   WHERE jsonb_typeof(item)<>'string' OR length(btrim(item#>>'{}')) NOT BETWEEN 1 AND 280)
 THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(p_event,p_owner,p_receipt);
 IF NOT FOUND THEN RETURN NULL; END IF;
 PERFORM 1 FROM reality_internal.owner_routine_delegations_v1
 WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
  AND activated_at=w.grant_activated_at AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_event,p_receipt);
 IF a IS NULL OR a->>'source_system' IS DISTINCT FROM 'github-actions' THEN RETURN NULL; END IF;
 grant_id:=(a->>'source_grant_id')::uuid;
 SELECT * INTO saved FROM reality_internal.ppf_exact_forecast_v1 WHERE forecast_id=p_id;
 IF FOUND THEN
  IF saved.owner_id=p_owner AND saved.target_event_id=p_event AND saved.target_receipt_sha256=p_receipt
   AND saved.source_grant_id=grant_id AND saved.scope_revision=w.scope_revision AND saved.grant_activated_at=w.grant_activated_at
   AND saved.previous_forecast_id IS NOT DISTINCT FROM p_previous AND saved.expected_from=p_from AND saved.expected_by=p_by
   AND saved.success_probability=p_probability AND saved.basis=p_basis
  THEN RETURN to_jsonb(saved); END IF;
  RETURN NULL;
 END IF;
 stamp:=clock_timestamp();
 IF p_from<=stamp OR EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 WHERE target_event_id=p_event)
  OR (p_previous IS NOT NULL AND NOT EXISTS(SELECT 1 FROM reality_internal.ppf_exact_forecast_v1 v
    WHERE v.forecast_id=p_previous AND v.owner_id=p_owner AND v.target_event_id=p_event
    AND v.target_receipt_sha256=p_receipt AND v.target_claim_sha256=a->>'target_claim_sha256'
    AND v.source_grant_id=grant_id AND v.scope_revision=w.scope_revision
    AND v.grant_activated_at=w.grant_activated_at AND v.issued_at<stamp))
 THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.ppf_exact_forecast_v1(forecast_id,owner_id,target_event_id,target_receipt_sha256,target_claim_sha256,
  source_grant_id,scope_revision,grant_activated_at,previous_forecast_id,issued_at,evidence_known_as_of,expected_from,
  expected_by,success_probability,basis)
 VALUES(p_id,p_owner,p_event,p_receipt,a->>'target_claim_sha256',grant_id,w.scope_revision,w.grant_activated_at,
  p_previous,stamp,stamp,p_from,p_by,p_probability,p_basis)
 ON CONFLICT DO NOTHING RETURNING * INTO saved;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN to_jsonb(saved);
END $forecast$;
REVOKE ALL ON FUNCTION reality_internal.record_ppf_exact_forecast_v1(
 uuid,uuid,uuid,uuid,text,timestamptz,timestamptz,numeric,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.evaluate_ppf_exact_forecast_from_verifier_v1()
 RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $score$
DECLARE v jsonb:=NEW.verifier_readback; at_event timestamptz; at_verify timestamptz; a jsonb; w record; success boolean;
BEGIN
 IF v->>'source_system' IS DISTINCT FROM 'github-actions' OR v->>'standing' IS DISTINCT FROM 'CURRENT_VERIFIED'
  OR coalesce(v->>'disposition','') NOT IN ('CONFIRMED','DISPROVEN') OR NOT (v?'actual_event_at') OR
  NOT EXISTS(SELECT 1 FROM reality_internal.ppf_exact_forecast_v1 WHERE target_event_id=NEW.target_event_id)
 THEN RETURN NEW; END IF;
 at_event:=(v->>'actual_event_at')::timestamptz;
 at_verify:=(v->>'verified_at')::timestamptz;
 IF at_event IS NULL OR at_event>at_verify OR at_verify>NEW.recorded_at THEN RETURN NEW; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(
  (v->>'owner_id')::uuid,NEW.target_event_id,v->>'target_receipt_sha256');
 IF a IS NULL OR a->>'source_ref' IS DISTINCT FROM v->>'source_ref'
  OR a->>'target_claim_sha256' IS DISTINCT FROM v->>'target_claim_sha256'
 THEN RETURN NEW; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(
  NEW.target_event_id,(v->>'owner_id')::uuid,v->>'target_receipt_sha256');
 IF NOT FOUND THEN RETURN NEW; END IF;
 success:=v->>'disposition'='CONFIRMED';
 INSERT INTO reality_internal.ppf_exact_forecast_evaluation_v1(forecast_id,outcome_receipt_sha256,evaluation)
 SELECT f.forecast_id,v->>'receipt_sha256',jsonb_build_object(
  'status',CASE WHEN f.issued_at<at_event THEN 'SCORED' ELSE 'ISSUED_AFTER_OR_AT_EVENT' END,
  'issued_at',f.issued_at,'actual_event_at',at_event,'verified_at',at_verify,'outcome_known_at',NEW.recorded_at,
  'actual_success',success,'completion_timing',CASE WHEN f.issued_at>=at_event THEN NULL
    WHEN at_event<f.expected_from THEN 'EARLY' WHEN at_event>f.expected_by THEN 'LATE' ELSE 'IN_WINDOW' END,
  'brier_loss',CASE WHEN f.issued_at<at_event THEN (f.success_probability-(success::int))*(f.success_probability-(success::int)) END,
  'causal_assumptions_verified',false,'non_occurrence_verified',false,'learning_established',false,'execution_authorized',false)
 FROM reality_internal.ppf_exact_forecast_v1 f WHERE f.target_event_id=NEW.target_event_id
  AND f.owner_id=(v->>'owner_id')::uuid AND f.target_receipt_sha256=v->>'target_receipt_sha256'
  AND f.target_claim_sha256=v->>'target_claim_sha256' AND f.source_grant_id=(a->>'source_grant_id')::uuid
  AND f.scope_revision=w.scope_revision AND f.grant_activated_at=w.grant_activated_at
 ON CONFLICT DO NOTHING;
 RETURN NEW;
END $score$;
REVOKE ALL ON FUNCTION reality_internal.evaluate_ppf_exact_forecast_from_verifier_v1() FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS ppf_exact_forecast_after_verified_outcome_v1 ON reality_internal.external_universe_verified_readback_v1;
CREATE TRIGGER ppf_exact_forecast_after_verified_outcome_v1
 AFTER INSERT ON reality_internal.external_universe_verified_readback_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.evaluate_ppf_exact_forecast_from_verifier_v1();

-- Current consumers may not reuse a score after the associated evidence
-- was revoked, withdrawn or corrected. Historical rows are not rewritten.
CREATE OR REPLACE FUNCTION reality_internal.read_current_ppf_forecast_evaluation_v1(
 p_owner uuid,p_forecast uuid
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $current_forecast$
 SELECT jsonb_build_object('forecast_id',f.forecast_id,'status',
  CASE WHEN q.evaluation IS NOT NULL THEN q.evaluation->>'status'
       WHEN v.target_event_id IS NOT NULL THEN 'OUTCOME_TIMING_NOT_ESTABLISHED'
       ELSE 'AWAITING_INDEPENDENT_OUTCOME' END,
  'evaluation',q.evaluation,'outcome_receipt_sha256',q.outcome_receipt_sha256,
  'execution_authorized',false,'learning_established',false)
 FROM reality_internal.ppf_exact_forecast_v1 f
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
  f.target_event_id,f.owner_id,f.target_receipt_sha256) w ON true
 JOIN LATERAL (SELECT reality_internal.read_exact_external_outcome_allowance_v1(
  f.owner_id,f.target_event_id,f.target_receipt_sha256) AS value) a ON true
 LEFT JOIN reality_internal.external_universe_verified_readback_v1 v ON v.target_event_id=f.target_event_id
 LEFT JOIN reality_internal.ppf_exact_forecast_evaluation_v1 q ON q.forecast_id=f.forecast_id
 WHERE f.owner_id=p_owner AND f.forecast_id=p_forecast
  AND w.scope_revision=f.scope_revision AND w.grant_activated_at=f.grant_activated_at
  AND a.value->>'source_grant_id'=f.source_grant_id::text AND a.value->>'target_claim_sha256'=f.target_claim_sha256
  AND (v.target_event_id IS NULL OR (v.verifier_readback->>'standing'='CURRENT_VERIFIED'
    AND v.verifier_readback->>'source_ref'=a.value->>'source_ref'
    AND (q.forecast_id IS NULL OR q.outcome_receipt_sha256=v.verifier_readback->>'receipt_sha256')
    AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 u
      WHERE u.owner_id=f.owner_id AND u.target_event_id=f.target_event_id
      AND u.prior_verifier_receipt_sha256=v.verifier_readback->>'receipt_sha256')));
$current_forecast$;
REVOKE ALL ON FUNCTION reality_internal.read_current_ppf_forecast_evaluation_v1(uuid,uuid)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_ppf_inquiry_forecast_offer_v1(
 p_owner uuid,p_event uuid,p_receipt text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $ppf_offer$
 SELECT jsonb_build_object('offer_ref','sha256:'||encode(sha256(convert_to(jsonb_build_array(
    e.event_id,e.evidence_receipt_sha256,s.scope_revision,s.grant_activated_at,a.value->>'source_grant_id',
    least(s.expires_at,(a.value->>'expires_at')::timestamptz),d.expires_at)::text,'UTF8')),'hex'),
   'evidence_id','evidence_1','outcome_claim',e.observation,
   'available_until',to_char(least(s.expires_at,(a.value->>'expires_at')::timestamptz,d.expires_at) AT TIME ZONE 'UTC',
    'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'execution_authorized',false)
 FROM reality_internal.external_business_observation_outbox_v1 e
 JOIN reality_internal.external_observation_source_scope_v1 s ON s.event_id=e.event_id
 JOIN reality_internal.owner_routine_delegations_v1 d ON d.owner_id=e.owner_id
  AND d.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND d.activated_at=s.grant_activated_at
 JOIN LATERAL (SELECT reality_internal.read_exact_external_outcome_allowance_v1(
  e.owner_id,e.event_id,e.evidence_receipt_sha256) AS value) a ON true
 WHERE e.owner_id=p_owner AND e.event_id=p_event AND e.evidence_receipt_sha256=p_receipt
  AND s.forecast_consideration_enabled AND s.revoked_at IS NULL AND d.enabled
  AND a.value->>'source_system'='github-actions' AND d.expires_at>clock_timestamp()
  AND NOT EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 v WHERE v.target_event_id=e.event_id)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.ppf_exact_forecast_v1 v WHERE v.target_event_id=e.event_id);
$ppf_offer$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_inquiry_forecast_offer_v1(uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;


-- Read only the latest score eligible as of this existing signed candidate.
-- It is context for prioritizing an authorized check, not a new wake,
-- an independently established cause, or a transferable lesson.
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_recheck_forecast_context_v1(
 p_owner uuid,p_target uuid,p_verdict text,p_as_of timestamptz
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $forecast_review$
 SELECT jsonb_build_object('verification_ref',q.outcome_receipt_sha256,'expected_from',f.expected_from,
  'expected_by',f.expected_by,'success_probability',f.success_probability,
  'actual_event_at',q.evaluation->'actual_event_at','actual_success',q.evaluation->'actual_success',
  'outcome_known_at',q.evaluation->'outcome_known_at','timing',q.evaluation->>'completion_timing',
  'decision_value_hypothesis',f.basis->>'decision_value','decision_before',f.basis->'decision_before',
  'causal_assumptions',f.basis->'causal_assumptions','causal_assumptions_verified',false,'execution_authorized',false)
 FROM reality_internal.ppf_exact_forecast_v1 f
 JOIN reality_internal.ppf_exact_forecast_evaluation_v1 q ON q.forecast_id=f.forecast_id
 WHERE f.owner_id=p_owner AND f.target_event_id=p_target AND q.outcome_receipt_sha256=p_verdict
  AND q.evaluation->>'status'='SCORED' AND (q.evaluation->>'outcome_known_at')::timestamptz<=p_as_of
  AND reality_internal.read_current_ppf_forecast_evaluation_v1(p_owner,f.forecast_id)->>'status'='SCORED'
 ORDER BY f.issued_at DESC,f.forecast_id LIMIT 1;
$forecast_review$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_recheck_forecast_context_v1(uuid,uuid,text,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;

-- A scored forecast can wake an already admitted investigation even if its
-- earlier observation-delivery notification was lost. Existing judgment and
-- follow-up source permissions remain separate. Neither the score nor a
-- repeat delivery creates an investigation allowance, reads a provider, or
-- establishes a cause or a lesson.
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_forecast_recheck_delivery_v1(
 p_owner uuid,p_target uuid,p_verdict text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $forecast_delivery$
 SELECT CASE WHEN count(*)=1 THEN (jsonb_agg(batch.offer)->0) END
 FROM (
 SELECT jsonb_build_object('status','VERIFIER_FOLLOWUP_READY','execution_authorized',false,'notice',
  jsonb_build_object('kind','VERIFIER_RECHECK_CANDIDATE','owner_id',p_owner,'event_id',c.trigger_event_id,
   'source_ref',src.source_ref,'evidence_receipt_sha256',c.new_evidence_receipt_sha256,
   'verdict_receipt_sha256',c.verdict_receipt_sha256)) AS offer
 FROM reality_internal.external_verifier_recheck_candidate_v1 c
 JOIN reality_internal.external_verifier_recheck_judgment_v1 j
  ON j.trigger_event_id=c.trigger_event_id AND j.verdict_receipt_sha256=c.verdict_receipt_sha256
 JOIN reality_internal.external_observation_source_scope_v1 src ON src.event_id=c.trigger_event_id
  AND src.owner_id=c.owner_id AND src.scope_id=c.source_scope_id AND src.scope_revision=c.source_scope_revision
  AND src.grant_activated_at=c.grant_activated_at AND src.evidence_receipt_sha256=c.new_evidence_receipt_sha256
 JOIN reality_internal.external_outcome_source_allowance_v1 check_grant
  ON check_grant.source_grant_id=j.check_source_grant_id AND check_grant.owner_id=c.owner_id
 JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=c.owner_id
  AND g.enabled AND g.activated_at=c.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
 WHERE c.owner_id=p_owner AND c.previous_event_id=p_target AND c.verdict_receipt_sha256=p_verdict
  AND c.known_at<=clock_timestamp() AND src.revoked_at IS NULL
  AND (src.release_delivery_capability_sha256 IS NOT NULL OR src.business_delivery_capability_sha256 IS NOT NULL)
  AND j.lease_id IS NULL AND j.revoked_at IS NULL AND j.previous_check_allowance_id IS NULL
  AND j.check_cost_units<=j.read_budget_units AND check_grant.revoked_at IS NULL
  AND least(j.expires_at,j.useful_until,src.expires_at,check_grant.expires_at,g.expires_at)
   >clock_timestamp()+j.check_duration_ms*interval '1 millisecond'
  AND ((j.mechanism_check_kind IS NULL AND check_grant.target_observation_id=c.previous_event_id
   AND check_grant.revalidation_of_receipt_sha256=c.verdict_receipt_sha256)
   OR reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL)
  AND reality_internal.read_ppf_recheck_forecast_context_v1(p_owner,p_target,p_verdict,clock_timestamp()) IS NOT NULL
 LIMIT 2 FOR SHARE OF c,j,src,check_grant,g NOWAIT
 ) batch;
$forecast_delivery$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_forecast_recheck_delivery_v1(uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;

ALTER TABLE reality_internal.external_observation_source_scope_v1
 ADD COLUMN IF NOT EXISTS standing_capability_claim_id uuid,
 ADD COLUMN IF NOT EXISTS standing_capability_evidence_fingerprint text;
DO $standing_pair$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_constraint
  WHERE conrelid='reality_internal.external_observation_source_scope_v1'::regclass
   AND conname='external_observation_standing_exact_pair_v1') THEN
  ALTER TABLE reality_internal.external_observation_source_scope_v1
   ADD CONSTRAINT external_observation_standing_exact_pair_v1 CHECK (
    (standing_capability_claim_id IS NULL AND standing_capability_evidence_fingerprint IS NULL)
    OR (standing_capability_claim_id IS NOT NULL AND standing_capability_evidence_fingerprint IS NOT NULL
     AND standing_capability_evidence_fingerprint ~ '^[a-f0-9]{64}$'));
 END IF;
END $standing_pair$;

    AND p#>>'{advisory_signal,output_packet}' ~ '^rsp:[0-9a-f]{32},'sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 -- The proposal is separate from the advisory and cannot change its authority.
 IF p?'forecast_proposal' THEN
  proposed_forecast:=p->'forecast_proposal';
  IF offer IS NULL OR jsonb_typeof(proposed_forecast) IS DISTINCT FROM 'object'
   OR octet_length(proposed_forecast::text)>4096
   OR (proposed_forecast-ARRAY['offer_ref','success_probability','expected_from','expected_by','decision_before',
      'decision_value','rationale','causal_assumptions','reconsider_when'])<>'{}'::jsonb
   OR proposed_forecast->>'offer_ref' IS DISTINCT FROM offer->>'offer_ref'
   OR jsonb_typeof(proposed_forecast->'success_probability') IS DISTINCT FROM 'number'
   OR jsonb_typeof(proposed_forecast->'decision_value') IS DISTINCT FROM 'string'
   OR length(btrim(proposed_forecast->>'decision_value')) NOT BETWEEN 1 AND 280
   OR NOT (coalesce(decision->'evidence_ids','[]'::jsonb)?'evidence_1')
   OR EXISTS(SELECT 1 FROM unnest(ARRAY['expected_from','expected_by','decision_before']) AS k
      WHERE coalesce(proposed_forecast->>k,'') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$')
  THEN RETURN NULL; END IF;
  BEGIN
   decision_before:=(proposed_forecast->>'decision_before')::timestamptz;
   forecast_from:=(proposed_forecast->>'expected_from')::timestamptz;
   forecast_by:=(proposed_forecast->>'expected_by')::timestamptz;
  EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
  IF decision_before<=clock_timestamp() OR decision_before>forecast_from OR forecast_by>(offer->>'available_until')::timestamptz
  THEN RETURN NULL; END IF;
  saved_forecast:=reality_internal.record_ppf_exact_forecast_v1(review.claim_id,NULL,anchor.owner_id,id,
   anchor.evidence_receipt_sha256,forecast_from,forecast_by,(proposed_forecast->>'success_probability')::numeric,
   (proposed_forecast-ARRAY['offer_ref','success_probability','expected_from','expected_by'])||
   jsonb_build_object('advisory_receipt_sha256',receipt,'snapshot_sha256',fingerprint));
  IF saved_forecast IS NULL THEN RETURN NULL; END IF;
  common:=common||jsonb_build_object('forecast_id',saved_forecast->'forecast_id');
 END IF;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common,
  basis_verifier_receipts=reality_internal.ppf_inquiry_basis_verifier_receipts_v1(experiences,prior)
 WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;


-- One independent correction, one affected decision, one bounded new inquiry.
-- A delivery carries an identity only. It cannot request a source read or authorize work.
ALTER TABLE reality_internal.external_universe_verdict_reconsideration_v1
 ADD COLUMN IF NOT EXISTS wake_id uuid NOT NULL DEFAULT pg_catalog.gen_random_uuid(),
 ADD COLUMN IF NOT EXISTS claim_id uuid,
 ADD COLUMN IF NOT EXISTS claim_until timestamptz,
 ADD COLUMN IF NOT EXISTS receipt jsonb;
CREATE UNIQUE INDEX IF NOT EXISTS external_universe_verdict_wake_id_v1
 ON reality_internal.external_universe_verdict_reconsideration_v1(wake_id);

CREATE OR REPLACE FUNCTION reality_internal.external_universe_verdict_wake_v1(
 p_owner uuid,p_channel uuid,p_revision text,p_phase text,p jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $wake$
DECLARE pending reality_internal.external_universe_verdict_reconsideration_v1%rowtype;
 c reality_internal.external_outcome_verdict_correction_v1%rowtype;
 original reality_internal.external_business_observation_outbox_v1%rowtype;
 previous reality_internal.external_universe_inquiry_v1%rowtype;
 w record; target record; delegated record; allowed record; stamp timestamptz;
 base jsonb; observed jsonb; advisory jsonb; answer jsonb; raw text; claim uuid;
BEGIN
 IF coalesce(p_phase,'') NOT IN ('claim','read','record') OR jsonb_typeof(p) IS DISTINCT FROM 'object'
  OR p->>'kind' IS DISTINCT FROM 'VERIFIED_VERDICT_CORRECTION' OR p->>'owner_id' IS DISTINCT FROM p_owner::text
  OR coalesce(p->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 SELECT * INTO pending FROM reality_internal.external_universe_verdict_reconsideration_v1 WHERE wake_id=(p->>'event_id')::uuid;
 IF NOT FOUND OR pending.source_scope_id IS DISTINCT FROM p_channel
  OR pending.source_scope_revision IS DISTINCT FROM p_revision
  OR (p ? 'affected_event_id' AND p->>'affected_event_id' IS DISTINCT FROM pending.decision_event_id::text)
 THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.external_outcome_verdict_correction_v1 WHERE correction_id=pending.correction_id;
 IF NOT FOUND OR c.owner_id IS DISTINCT FROM p_owner OR c.receipt_sha256 IS DISTINCT FROM p->>'evidence_receipt_sha256' THEN RETURN NULL; END IF;
 SELECT * INTO original FROM reality_internal.external_business_observation_outbox_v1 WHERE event_id=pending.decision_event_id;
 IF NOT FOUND OR original.owner_id IS DISTINCT FROM p_owner OR original.source_ref IS DISTINCT FROM p->>'source_ref' THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(
   original.event_id,p_owner,original.evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO target FROM reality_internal.read_external_observation_source_scope_v1(
   c.target_event_id,p_owner,c.proof->>'target_receipt_sha256');
 IF NOT FOUND OR w.scope_id IS DISTINCT FROM p_channel OR target.scope_id IS DISTINCT FROM p_channel
  OR w.scope_revision IS DISTINCT FROM p_revision OR target.scope_revision IS DISTINCT FROM p_revision
  OR w.grant_activated_at IS DISTINCT FROM pending.grant_activated_at
  OR target.grant_activated_at IS DISTINCT FROM pending.grant_activated_at THEN RETURN NULL; END IF;
 SELECT * INTO delegated FROM reality_internal.owner_routine_delegations_v1
 WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
  AND activated_at=pending.grant_activated_at AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO allowed FROM reality_internal.external_outcome_source_allowance_v1
 WHERE source_grant_id=c.source_grant_id AND owner_id=p_owner AND revoked_at IS NULL FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 superseding
    WHERE superseding.target_event_id=c.target_event_id AND superseding.prior_verifier_receipt_sha256=c.receipt_sha256)
  OR NOT EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 root
    WHERE root.target_event_id=c.target_event_id AND root.verifier_readback->>'standing'='CURRENT_VERIFIED')
 THEN RETURN NULL; END IF;
 SELECT * INTO previous FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=original.event_id;
 IF NOT FOUND OR previous.receipt->>'decision_receipt_sha256' IS DISTINCT FROM pending.decision_receipt_sha256
  OR previous.receipt->>'owner_id' IS DISTINCT FROM p_owner::text
  OR previous.receipt->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED' THEN RETURN NULL; END IF;
 SELECT * INTO pending FROM reality_internal.external_universe_verdict_reconsideration_v1
 WHERE correction_id=c.correction_id AND decision_event_id=original.event_id FOR UPDATE;
 stamp:=clock_timestamp();
 IF least(w.expires_at,target.expires_at,delegated.expires_at,allowed.expires_at)<=stamp THEN RETURN NULL; END IF;
 base:=jsonb_build_object('event_id',pending.wake_id,'owner_id',p_owner,'kind','VERIFIED_VERDICT_CORRECTION',
  'source_ref',original.source_ref,'evidence_receipt_sha256',c.receipt_sha256,
  'read_only',true,'installation_authorized',false,'execution_authorized',false,
  'external_actions_authorized',false,'production_changed',false);
 IF p_phase='claim' THEN
  IF pending.receipt IS NOT NULL THEN RETURN pending.receipt; END IF;
  IF pending.claim_until>stamp THEN RETURN base||jsonb_build_object('status','UNIVERSE_EXTERNAL_INQUIRY_BUSY'); END IF;
  -- An interrupted model attempt is not safe to repeat without new authority.
  IF pending.claim_id IS NOT NULL THEN RETURN NULL; END IF;
  UPDATE reality_internal.owner_routine_delegations_v1 SET
   daily_reserved=(CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)+1,
   daily_date=current_date,last_reserved_at=stamp,updated_at=stamp
  WHERE owner_id=p_owner AND enabled AND activated_at=delegated.activated_at AND expires_at>stamp
   AND (CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)<max_daily_inquiries;
  IF NOT FOUND THEN RETURN NULL; END IF;
  claim:=pg_catalog.gen_random_uuid();
  UPDATE reality_internal.external_universe_verdict_reconsideration_v1 SET claim_id=claim,claim_until=stamp+interval '2 minutes'
   WHERE wake_id=pending.wake_id;
  RETURN base||jsonb_build_object('status','UNIVERSE_EVIDENCE_WAKE_LEASED','claim_id',claim,
   'scope','EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1','model_inquiry_authorized',true,'follow_up_model_reserved',false);
 END IF;
 IF pending.receipt IS NOT NULL OR pending.claim_id IS NULL OR pending.claim_until<=stamp
  OR p->>'claim_id' IS DISTINCT FROM pending.claim_id::text THEN RETURN NULL; END IF;
 IF p_phase='read' THEN
  SELECT jsonb_build_object('owner_id',p_owner,'source_ref',original.source_ref,
    'observation_receipt_sha256',c.receipt_sha256,'evidence_basis_sha256',c.proof->>'target_claim_sha256',
    'source_read_authorized',true,'known_at',c.known_at,
    'verdict_correction',jsonb_build_object('kind','INDEPENDENT_VERDICT_CORRECTION',
     'correction_receipt_sha256',c.receipt_sha256,'superseded_receipt_sha256',c.prior_verifier_receipt_sha256,
     'affected_decision_receipt_sha256',pending.decision_receipt_sha256,'known_at',c.known_at,
     'verified_at',c.proof->>'verified_at','exact_claim',o.observation,
     'disposition',CASE c.proof->>'outcome_check' WHEN 'MATCH' THEN 'CONFIRMED' ELSE 'DISPROVEN' END))
  INTO observed FROM reality_internal.external_business_observation_outbox_v1 o WHERE event_id=c.target_event_id;
  advisory:=jsonb_build_object('owner_id',p_owner,'source_ref',original.source_ref,'read_only',true,
    'execution_authorized',false,'independently_verified',false,'anchor_receipt_sha256',original.evidence_receipt_sha256,
    'decision_receipt_sha256',pending.decision_receipt_sha256,'known_at',previous.receipt->>'recorded_at',
    'findings',previous.receipt#>'{decision,findings}');
  RETURN base||jsonb_build_object('status','UNIVERSE_EVIDENCE_WAKE_CURRENT','claim_id',pending.claim_id,
   'model_inquiry_authorized',true,'observations',jsonb_build_array(observed),'prior_findings',advisory);
 END IF;
 raw:=p->>'decision_text';
 IF p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM pending.decision_receipt_sha256
  OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$' OR coalesce(octet_length(raw),0) NOT BETWEEN 2 AND 10000
  OR 'sha256:'||encode(sha256(convert_to(raw,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 BEGIN answer:=raw::jsonb; EXCEPTION WHEN invalid_text_representation THEN RETURN NULL; END;
 IF jsonb_typeof(answer) IS DISTINCT FROM 'object' OR coalesce(answer->>'mode','') NOT IN ('suggest','defer')
  OR jsonb_typeof(answer->'evidence_ids') IS DISTINCT FROM 'array'
  OR NOT (answer->'evidence_ids' @> '["evidence_1"]') THEN RETURN NULL; END IF;
 base:=base||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',pending.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'prior_advisory_receipt_sha256',pending.decision_receipt_sha256,'decision',answer,
  'recorded_at',to_char(stamp AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'decision_receipt_sha256','sha256:'||encode(sha256(convert_to(jsonb_build_array(pending.wake_id,
    c.receipt_sha256,pending.decision_receipt_sha256,p->>'basis_sha256',p->>'decision_sha256')::text,'UTF8')),'hex'));
 UPDATE reality_internal.external_universe_verdict_reconsideration_v1 SET receipt=base WHERE wake_id=pending.wake_id;
 RETURN base;
END $wake$;
REVOKE ALL ON FUNCTION reality_internal.external_universe_verdict_wake_v1(uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

-- Exact installation binding for a hosted isolate. An administrator may
-- provision this independently of owner consent, but it cannot create or
-- extend a provider watch or an evidence-only delegation. No OAuth values
-- are stored here or returned by this RPC.
CREATE TABLE IF NOT EXISTS reality_internal.isolate_external_universe_delivery_v1(
 singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),
 capability_sha256 text NOT NULL CHECK(capability_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 owner_id uuid NOT NULL,
 channel_id uuid NOT NULL REFERENCES reality_internal.calendar_evidence_watch_v1(channel_id),
 channel_revision text NOT NULL CHECK(channel_revision ~ '^sha256:[0-9a-f]{64}$'),
 expires_at timestamptz NOT NULL
);
ALTER TABLE reality_internal.isolate_external_universe_delivery_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_external_universe_delivery_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_isolate_external_universe_delivery_v1(
 p_capability text,p_owner uuid,p_channel uuid,p_path text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $fn$
DECLARE scope reality_internal.isolate_external_universe_delivery_v1%rowtype;
 requested_event uuid;
BEGIN
 IF p_owner IS NULL OR p_channel IS NULL OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR pg_catalog.jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO scope FROM reality_internal.isolate_external_universe_delivery_v1
 WHERE singleton AND owner_id=p_owner AND channel_id=p_channel AND expires_at>pg_catalog.clock_timestamp()
  AND capability_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- Use the same lock order as delivery and inquiry; never validate one
 -- revision and then hand off to a replaced or revoked watch.
 PERFORM 1 FROM reality_internal.calendar_evidence_watch_v1 w
 WHERE w.channel_id=scope.channel_id AND w.owner_id=scope.owner_id
  AND w.channel_revision=scope.channel_revision AND w.revoked_at IS NULL FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_path='calendar' AND p_phase IN ('read','enqueue','lease','access','commit','dispatch','ack','cursor_expired') THEN
  RETURN reality_internal.calendar_evidence_delivery_v1(p_phase,p_channel,p_payload);
 END IF;
 IF p_path='universe' AND p_phase IN ('claim','read','record','fresh_reserve','fresh_current','fresh_access','fresh_commit')
  AND p_payload->>'owner_id'=p_owner::text
  AND coalesce(p_payload->>'event_id','') ~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' THEN
  IF p_payload->>'kind'='VERIFIED_VERDICT_CORRECTION' THEN
   RETURN reality_internal.external_universe_verdict_wake_v1(p_owner,p_channel,scope.channel_revision,p_phase,p_payload);
  END IF;
  requested_event:=(p_payload->>'event_id')::uuid;
  IF EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 o
    JOIN reality_internal.calendar_evidence_wake_v1 w ON w.wake_sha256=o.intake_wake_sha256
    WHERE o.event_id=requested_event AND o.owner_id=p_owner AND w.channel_id=scope.channel_id
     AND w.envelope->>'channel_revision'=scope.channel_revision) THEN
   RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload);
  END IF;
 END IF;
 RETURN NULL;
END $fn$;
REVOKE ALL ON FUNCTION public.reality_isolate_external_universe_delivery_v1(text,uuid,uuid,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_external_universe_delivery_v1(text,uuid,uuid,text,text,jsonb) TO service_role;


-- The independently hosted verifier has a separate, exact transport
-- attestation. No business ingress, deadline, model or Chat credential may
-- select this binding. It neither creates nor extends the source allowance.
CREATE TABLE IF NOT EXISTS reality_internal.isolate_external_outcome_verifier_v1(
 capability_sha256 text PRIMARY KEY CHECK(capability_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 source_grant_id uuid NOT NULL REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id),
 expires_at timestamptz NOT NULL,
 revoked_at timestamptz
);
ALTER TABLE reality_internal.isolate_external_outcome_verifier_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_external_outcome_verifier_v1 FROM PUBLIC,anon,authenticated,service_role;

-- This adapter is reachable only through the prebound independent verifier.
-- A normal check cannot turn itself into a correction or publish a wake.
ALTER TABLE reality_internal.external_universe_verdict_reconsideration_v1
 ADD COLUMN IF NOT EXISTS published_at timestamptz;
CREATE OR REPLACE FUNCTION reality_internal.isolate_verifier_correction_v1(
 p_grant uuid,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $host_correction$
DECLARE grant_scope reality_internal.external_outcome_source_allowance_v1%rowtype;
 watch record; target jsonb; allowance jsonb; attempted jsonb; result jsonb; c reality_internal.external_outcome_verdict_correction_v1%rowtype;
BEGIN
 IF p_phase='record' THEN
  SELECT * INTO watch FROM reality_internal.read_external_observation_source_scope_v1(p_target,p_owner,p_receipt);
  IF NOT FOUND THEN RETURN NULL; END IF;
  PERFORM 1 FROM reality_internal.owner_routine_delegations_v1 WHERE owner_id=p_owner
   AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND activated_at=watch.grant_activated_at
   AND enabled AND expires_at>clock_timestamp() FOR UPDATE;
  IF NOT FOUND THEN RETURN NULL; END IF;
 END IF;
 target:=reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 IF target IS NULL THEN RETURN NULL; END IF;
 SELECT * INTO grant_scope FROM reality_internal.external_outcome_source_allowance_v1
 WHERE source_grant_id=p_grant AND owner_id=p_owner AND target_observation_id=p_target AND target_receipt_sha256=p_receipt
  AND revalidation_of_receipt_sha256 IS NOT NULL AND revoked_at IS NULL AND expires_at>clock_timestamp()
  AND target_claim_sha256=target->>'target_claim_sha256' AND source_system<>target->>'target_source_system'
  AND source_ref<>target->>'target_source_ref' FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 allowance:=jsonb_build_object('owner_id',p_owner,'target_observation_id',p_target,'target_receipt_sha256',p_receipt,
  'source_grant_id',p_grant,'source_system',grant_scope.source_system,'source_ref',grant_scope.source_ref,
  'target_claim_sha256',grant_scope.target_claim_sha256,'expires_at',grant_scope.expires_at,
  'status','CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE','read_only',true,
  'source_read_authorized',true,'execution_authorized',false);
 IF p_phase='target' AND p_payload='{}' THEN RETURN target; END IF;
 IF p_phase='allowance' AND p_payload='{}' THEN RETURN allowance; END IF;
 IF p_phase='record' AND p_payload->'allowance'=allowance THEN
  attempted:=reality_internal.append_external_outcome_correction_v1(p_owner,p_target,p_grant,p_payload->'proof');
  IF attempted IS NULL THEN RETURN NULL; END IF;
 END IF;
 SELECT * INTO c FROM reality_internal.external_outcome_verdict_correction_v1 WHERE source_grant_id=p_grant;
 IF p_phase='replay' AND p_payload=allowance THEN
  result:=allowance-'status'-'expires_at';
  IF NOT FOUND THEN RETURN result||jsonb_build_object('status','EXTERNAL_OUTCOME_NO_RECORDED_VERIFICATION'); END IF;
  RETURN result||jsonb_build_object('status','EXTERNAL_OUTCOME_PREVIOUSLY_VERIFIED',
   'verification_id',c.correction_id,'receipt_sha256',c.receipt_sha256);
 END IF;
 IF c.correction_id IS NULL THEN RETURN NULL; END IF;
 IF p_phase='dispatch' AND p_payload->>'receipt_sha256'=c.receipt_sha256 THEN
  SELECT coalesce(jsonb_agg(x.event),'[]'::jsonb) INTO result FROM (
   SELECT jsonb_build_object('event_id',pending.wake_id,'owner_id',p_owner,'kind','VERIFIED_VERDICT_CORRECTION',
    'source_ref',d.source_ref,'evidence_receipt_sha256',c.receipt_sha256,'affected_event_id',d.event_id) AS event
   FROM reality_internal.external_universe_verdict_reconsideration_v1 pending
   JOIN reality_internal.external_business_observation_outbox_v1 d
    ON d.event_id=pending.decision_event_id AND d.owner_id=p_owner
   WHERE pending.correction_id=c.correction_id AND pending.published_at IS NULL AND pending.receipt IS NULL
    AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 successor
     WHERE successor.target_event_id=c.target_event_id AND successor.prior_verifier_receipt_sha256=c.receipt_sha256)
   ORDER BY pending.wake_id LIMIT 16
  ) x;
  RETURN jsonb_build_object('status','CORRECTION_WAKES_READY','receipt_sha256',c.receipt_sha256,
   'wakes',result,'execution_authorized',false);
 END IF;
 IF p_phase='ack' AND p_payload->>'receipt_sha256'=c.receipt_sha256 THEN
  UPDATE reality_internal.external_universe_verdict_reconsideration_v1
  SET published_at=coalesce(published_at,clock_timestamp())
  WHERE correction_id=c.correction_id AND wake_id::text=p_payload->>'wake_id';
  IF FOUND THEN RETURN jsonb_build_object('status','CORRECTION_WAKE_PUBLISHED','execution_authorized',false); END IF;
 END IF;
 IF p_phase='record' AND attempted IS NOT NULL THEN
  RETURN (c.proof-'outcome_check')||jsonb_build_object('schema','reality-independent-external-outcome-readback-v1',
   'standing','CURRENT_VERIFIED','verification_id',c.correction_id,'receipt_sha256',c.receipt_sha256,
   'disposition',CASE c.proof->>'outcome_check' WHEN 'MATCH' THEN 'CONFIRMED' ELSE 'DISPROVEN' END);
 END IF;
 RETURN NULL;
END $host_correction$;
REVOKE ALL ON FUNCTION reality_internal.isolate_verifier_correction_v1(uuid,uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;


-- An advisory can use only its already approved exact source grant. Reserve
-- one actual provider attempt independently of the model lease. Do not
-- silently retry a provider read after losing an in-flight acknowledgment.
CREATE UNIQUE INDEX IF NOT EXISTS external_verifier_recheck_source_once_v1
 ON reality_internal.external_verifier_recheck_judgment_v1(check_source_grant_id);
CREATE OR REPLACE FUNCTION reality_internal.isolate_adaptive_verifier_check_v1(
 p_grant uuid,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $adaptive$
DECLARE
 c reality_internal.external_verifier_recheck_candidate_v1%rowtype;
 j reality_internal.external_verifier_recheck_judgment_v1%rowtype;
 g reality_internal.external_outcome_source_allowance_v1%rowtype;
 before_row reality_internal.external_universe_verified_readback_v1%rowtype;
 new_scope record; old_scope record; grant_until timestamptz; expires timestamptz;
 stamp timestamptz; out jsonb; proof jsonb; expected_check text; prior_check text;
 evidence_origin text; common_origin boolean; mechanism_offer jsonb; mechanism boolean; original_receipt text; a jsonb;
BEGIN
 IF p_phase NOT IN ('adaptive_admit','adaptive_target','adaptive_allowance','adaptive_replay','adaptive_record','adaptive_unresolved','adaptive_followup')
  OR (p_payload-ARRAY['trigger_event_id','verdict_receipt_sha256','check_lease_id','operation'])<>'{}'::jsonb
  OR coalesce(p_payload->>'trigger_event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  OR coalesce(p_payload->>'verdict_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.external_verifier_recheck_candidate_v1
  WHERE owner_id=p_owner AND trigger_event_id=(p_payload->>'trigger_event_id')::uuid
   AND verdict_receipt_sha256=p_payload->>'verdict_receipt_sha256';
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO new_scope FROM reality_internal.read_external_observation_source_scope_v1(
   c.trigger_event_id,p_owner,c.new_evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO before_row FROM reality_internal.external_universe_verified_readback_v1 WHERE target_event_id=c.previous_event_id;
 IF NOT FOUND THEN RETURN NULL; END IF;
 original_receipt:=before_row.verifier_readback->>'target_receipt_sha256';
 SELECT * INTO old_scope FROM reality_internal.read_external_observation_source_scope_v1(c.previous_event_id,p_owner,original_receipt);
 IF NOT FOUND OR new_scope.scope_id IS DISTINCT FROM c.source_scope_id
  OR new_scope.scope_revision IS DISTINCT FROM c.source_scope_revision
  OR new_scope.grant_activated_at IS DISTINCT FROM c.grant_activated_at
  OR old_scope.scope_id IS DISTINCT FROM c.source_scope_id
  OR old_scope.scope_revision IS DISTINCT FROM c.source_scope_revision
  OR old_scope.grant_activated_at IS DISTINCT FROM c.grant_activated_at THEN RETURN NULL; END IF;
 SELECT expires_at INTO grant_until FROM reality_internal.owner_routine_delegations_v1
  WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
   AND activated_at=c.grant_activated_at AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO j FROM reality_internal.external_verifier_recheck_judgment_v1
  WHERE trigger_event_id=c.trigger_event_id AND verdict_receipt_sha256=c.verdict_receipt_sha256
   AND check_source_grant_id=p_grant AND revoked_at IS NULL AND receipt->>'status'='RECHECK_RECOMMENDED'
   AND receipt->'execution_authorized'='false'::jsonb AND receipt->'external_read_authorized'='false'::jsonb
   FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO g FROM reality_internal.external_outcome_source_allowance_v1
  WHERE source_grant_id=p_grant AND owner_id=p_owner AND target_observation_id=p_target
   AND target_receipt_sha256=p_receipt
   AND revoked_at IS NULL FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 mechanism:=j.mechanism_check_kind IS NOT NULL;
 IF mechanism THEN
  mechanism_offer:=reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id);
  IF mechanism_offer IS NULL OR j.receipt#>>'{dependency_hypothesis,kind}' IS DISTINCT FROM j.mechanism_check_kind
  THEN RETURN NULL; END IF;
 ELSIF p_target<>c.previous_event_id OR p_receipt IS DISTINCT FROM original_receipt
  OR g.revalidation_of_receipt_sha256 IS DISTINCT FROM c.verdict_receipt_sha256 THEN RETURN NULL; END IF;
 expected_check:='sha256:'||encode(sha256(convert_to(
  jsonb_build_array(j.allowance_id,g.source_grant_id,c.verdict_receipt_sha256)::text,'UTF8')),'hex');
 IF j.receipt->>'check_ref' IS DISTINCT FROM expected_check THEN RETURN NULL; END IF;
 stamp:=clock_timestamp();
 expires:=least(j.expires_at,j.useful_until,g.expires_at,old_scope.expires_at,new_scope.expires_at,grant_until,(mechanism_offer->>'scope_expires_at')::timestamptz);
 IF expires<=stamp THEN RETURN NULL; END IF;
 IF j.previous_check_allowance_id IS NOT NULL AND
    reality_internal.read_verifier_followup_basis_v1(j.allowance_id) IS NULL THEN RETURN NULL; END IF;
 IF p_phase='adaptive_followup' THEN
  IF p_payload?'check_lease_id' OR p_payload?'operation' OR
     coalesce(j.check_receipt->>'status','') NOT IN ('ADAPTIVE_CHECK_UNRESOLVED','ADAPTIVE_CHECK_VERDICT_UNCHANGED')
  THEN RETURN NULL; END IF;
  RETURN (SELECT jsonb_build_object('status','VERIFIER_FOLLOWUP_READY','execution_authorized',false,'notice',
   jsonb_build_object('kind','VERIFIER_RECHECK_CANDIDATE','owner_id',p_owner,'event_id',k.trigger_event_id,
    'source_ref',b.source_ref,'evidence_receipt_sha256',k.new_evidence_receipt_sha256,
    'verdict_receipt_sha256',k.verdict_receipt_sha256))
   FROM reality_internal.external_verifier_recheck_judgment_v1 n
   JOIN reality_internal.external_verifier_recheck_candidate_v1 k
    ON k.trigger_event_id=n.trigger_event_id AND k.verdict_receipt_sha256=n.verdict_receipt_sha256
   JOIN reality_internal.external_observation_source_scope_v1 b ON b.event_id=k.trigger_event_id
   JOIN reality_internal.external_outcome_source_allowance_v1 g2 ON g2.source_grant_id=n.check_source_grant_id
   JOIN reality_internal.external_universe_verified_readback_v1 v ON v.target_event_id=c.previous_event_id
   WHERE n.previous_check_allowance_id=j.allowance_id AND n.lease_id IS NULL
     AND b.revoked_at IS NULL AND b.owner_id=p_owner AND b.scope_id=k.source_scope_id
     AND b.scope_revision=k.source_scope_revision AND b.grant_activated_at=k.grant_activated_at
     AND b.evidence_receipt_sha256=k.new_evidence_receipt_sha256
     AND (b.release_delivery_capability_sha256 IS NOT NULL OR b.business_delivery_capability_sha256 IS NOT NULL)
     AND v.verifier_readback->>'standing'='CURRENT_VERIFIED' AND v.verifier_readback->>'receipt_sha256'=k.verdict_receipt_sha256
     AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 r
       WHERE r.target_event_id=c.previous_event_id AND r.prior_verifier_receipt_sha256=k.verdict_receipt_sha256)
     AND least(n.expires_at,n.useful_until,b.expires_at,g2.expires_at,grant_until)
       >clock_timestamp()+n.check_duration_ms*interval '1 millisecond'
     AND reality_internal.read_verifier_followup_basis_v1(n.allowance_id) IS NOT NULL);
 END IF;
 IF p_phase='adaptive_admit' AND j.check_receipt IS NOT NULL THEN
  RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RECOVERED','result',j.check_receipt);
 END IF;
 SELECT * INTO before_row FROM reality_internal.external_universe_verified_readback_v1
  WHERE target_event_id=c.previous_event_id;
 IF NOT FOUND OR before_row.verifier_readback->>'standing' IS DISTINCT FROM 'CURRENT_VERIFIED'
  OR before_row.verifier_readback->>'receipt_sha256' IS DISTINCT FROM c.verdict_receipt_sha256
  OR (NOT mechanism AND before_row.verifier_readback->>'target_claim_sha256' IS DISTINCT FROM g.target_claim_sha256)
  OR EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 r
    WHERE r.target_event_id=c.previous_event_id AND r.prior_verifier_receipt_sha256=c.verdict_receipt_sha256)
 THEN RETURN NULL; END IF;
 IF p_phase='adaptive_admit' THEN
  IF (mechanism AND EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 v
      WHERE v.target_event_id=p_target)) OR j.check_lease_id IS NOT NULL OR j.check_cost_units>j.read_budget_units
   OR expires<=stamp+j.check_duration_ms*interval '1 millisecond' THEN RETURN NULL; END IF;
  j.check_lease_id:=pg_catalog.gen_random_uuid();
  UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET
   check_lease_id=j.check_lease_id,check_started_at=stamp,check_lease_until=least(expires,stamp+interval '45 seconds')
   WHERE allowance_id=j.allowance_id;
  RETURN jsonb_build_object('status','ADAPTIVE_CHECK_LEASED','check_lease_id',j.check_lease_id);
 END IF;
 IF j.check_lease_id IS NULL OR p_payload->>'check_lease_id' IS DISTINCT FROM j.check_lease_id::text
  OR j.check_lease_until<=stamp OR j.check_receipt IS NOT NULL THEN RETURN NULL; END IF;
 IF p_phase='adaptive_unresolved' THEN
  IF coalesce(p_payload#>>'{operation,status}','') NOT IN ('EXTERNAL_OUTCOME_NOT_ESTABLISHED','EXTERNAL_OUTCOME_READ_BASIS_CHANGED')
    OR ((p_payload->'operation')?'reason' AND
      (p_payload#>>'{operation,status}' IS DISTINCT FROM 'EXTERNAL_OUTCOME_NOT_ESTABLISHED' OR
       coalesce(p_payload#>>'{operation,reason}','') NOT IN ('SOURCE_PENDING','SOURCE_INCONCLUSIVE','SOURCE_RECORD_AMBIGUOUS')))
  THEN RETURN NULL; END IF;
  out:=jsonb_strip_nulls(jsonb_build_object('status','ADAPTIVE_CHECK_UNRESOLVED','execution_authorized',false,
    'source_assessment_reason',p_payload#>>'{operation,reason}',
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint));
 ELSIF mechanism THEN
  -- Existing independent readback, but with the mechanism as its own
  -- exact target. Never call the original-claim correction routine here.
  a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
  IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM p_grant::text THEN RETURN NULL; END IF;
  IF p_phase='adaptive_target' THEN
   RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
  ELSIF p_phase='adaptive_allowance' THEN RETURN a;
  ELSIF p_phase='adaptive_replay' THEN RETURN NULL; -- a separate older verdict cannot serve as the new check
  ELSIF p_phase='adaptive_record' THEN
   proof:=p_payload#>'{operation,proof}';
   IF a IS DISTINCT FROM p_payload#>'{operation,allowance}' OR octet_length(proof::text)>4096
    OR proof->>'source_receipt_sha256'=before_row.verifier_readback->>'source_receipt_sha256'
    OR EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 v WHERE v.target_event_id=p_target)
   THEN RETURN NULL; END IF;
   BEGIN
    IF coalesce(proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
     OR (proof->>'verified_at')::timestamptz<j.check_started_at
     OR (proof->>'verified_at')::timestamptz>stamp
    THEN RETURN NULL; END IF;
   EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
   out:=reality_internal.record_external_outcome_under_allowance_v1(p_owner,p_target,proof,a);
   IF out IS NULL THEN RETURN NULL; END IF;
   INSERT INTO reality_internal.external_verifier_dependency_evidence_v1(
    successor_allowance_id,hypothesis_sha256,mechanism_event_id,mechanism_verdict_sha256,mechanism_source_grant_id)
   SELECT n.allowance_id,'sha256:'||encode(sha256(convert_to((j.receipt->'dependency_hypothesis')::text,'UTF8')),'hex'),
    p_target,out->>'receipt_sha256',p_grant
   FROM reality_internal.external_verifier_recheck_judgment_v1 n
   WHERE n.previous_check_allowance_id=j.allowance_id AND n.revoked_at IS NULL
   ON CONFLICT DO NOTHING;
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_VERDICT_UNCHANGED','source_assessment_reason','DEPENDENCY_CLAIM_CHECKED',
    'source_receipt_sha256',proof->>'source_receipt_sha256','mechanism_verdict_sha256',out->>'receipt_sha256',
    'source_ref',g.source_ref,'verified_at',proof->>'verified_at','execution_authorized',false,
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RESULT_RECORDED','result',out);
  END IF;
  RETURN NULL;
 ELSIF p_phase='adaptive_record' THEN
  proof:=p_payload#>'{operation,proof}';
  IF jsonb_typeof(proof) IS DISTINCT FROM 'object' OR
    reality_internal.isolate_verifier_correction_v1(p_grant,p_owner,p_target,p_receipt,'allowance','{}')
       IS DISTINCT FROM p_payload#>'{operation,allowance}' THEN RETURN NULL; END IF;
  BEGIN
   IF coalesce(proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
    OR (proof->>'verified_at')::timestamptz<j.check_started_at
    OR (proof->>'verified_at')::timestamptz>stamp THEN RETURN NULL; END IF;
  EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
  prior_check:=CASE before_row.verifier_readback->>'disposition' WHEN 'CONFIRMED' THEN 'MATCH' WHEN 'DISPROVEN' THEN 'CONTRADICTS' END;
  IF prior_check IS NULL THEN RETURN NULL; END IF;
  -- Validate the scoped proof before interpreting agreement, contradiction, or reuse.
   IF coalesce(proof->>'outcome_check','') NOT IN ('MATCH','CONTRADICTS')
    OR proof->>'schema' IS DISTINCT FROM 'reality-independent-outcome-source-readback-v1'
    OR proof->>'owner_id' IS DISTINCT FROM p_owner::text OR proof->>'target_observation_id' IS DISTINCT FROM p_target::text
    OR proof->>'target_receipt_sha256' IS DISTINCT FROM p_receipt OR proof->>'target_claim_sha256' IS DISTINCT FROM g.target_claim_sha256
    OR proof->>'source_system' IS DISTINCT FROM g.source_system OR proof->>'source_ref' IS DISTINCT FROM g.source_ref
    OR proof->'read_only' IS DISTINCT FROM 'true'::jsonb OR proof->'source_read_authorized' IS DISTINCT FROM 'true'::jsonb
    OR proof->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
    OR octet_length(proof::text)>4096
    OR coalesce(proof->>'source_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$'
    OR proof->>'source_receipt_sha256'=p_receipt
    OR proof->>'source_receipt_sha256'=before_row.verifier_readback->>'source_receipt_sha256'
    OR coalesce(proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
   THEN RETURN NULL; END IF;
  IF EXISTS(
   WITH RECURSIVE earlier(allowance_id,previous_id,result) AS (
    SELECT prior.allowance_id,prior.previous_check_allowance_id,prior.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 prior
     WHERE prior.allowance_id=j.previous_check_allowance_id
    UNION
    SELECT prior.allowance_id,prior.previous_check_allowance_id,prior.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 prior JOIN earlier e ON prior.allowance_id=e.previous_id
   )
   SELECT 1 FROM earlier WHERE result->>'source_receipt_sha256'=proof->>'source_receipt_sha256'
  ) THEN
   -- Preserve what was reported, including a contradiction, but do not
   -- count the same source receipt as new independent evidence.
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_UNRESOLVED','execution_authorized',false,
    'source_assessment_reason','SOURCE_RECEIPT_REUSED','reported_outcome_check',proof->>'outcome_check',
    'source_ref',g.source_ref,'source_receipt_sha256',proof->>'source_receipt_sha256','verified_at',proof->>'verified_at',
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RESULT_RECORDED','result',out);
  END IF;
  evidence_origin:=reality_internal.read_verifier_evidence_origin_v1(
   p_owner,p_target,c.source_scope_revision,c.grant_activated_at,proof->>'source_receipt_sha256',stamp);
  IF evidence_origin IS NOT NULL THEN
   WITH RECURSIVE earlier(allowance_id,previous_id,result) AS (
    SELECT x.allowance_id,x.previous_check_allowance_id,x.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 x WHERE x.allowance_id=j.previous_check_allowance_id
    UNION
    SELECT x.allowance_id,x.previous_check_allowance_id,x.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 x JOIN earlier e ON x.allowance_id=e.previous_id
   ), considered(receipt) AS (
    SELECT p_receipt UNION SELECT before_row.verifier_readback->>'source_receipt_sha256'
    UNION SELECT result->>'source_receipt_sha256' FROM earlier
   )
   SELECT EXISTS(SELECT 1 FROM considered WHERE receipt IS NOT NULL AND
    reality_internal.read_verifier_evidence_origin_v1(
     p_owner,p_target,c.source_scope_revision,c.grant_activated_at,receipt,stamp)=evidence_origin)
   INTO common_origin;
  END IF;
  IF common_origin IS TRUE THEN
   -- A different receipt and a different provider do not constitute another
   -- source when the independently recorded ancestry converges.
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_UNRESOLVED','execution_authorized',false,
    'source_assessment_reason','SOURCE_COMMON_ORIGIN','evidence_origin_status','COMMON_RECORDED_ORIGIN',
    'origin_receipt_sha256',evidence_origin,'reported_outcome_check',proof->>'outcome_check',
    'source_ref',g.source_ref,'source_receipt_sha256',proof->>'source_receipt_sha256','verified_at',proof->>'verified_at',
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RESULT_RECORDED','result',out);
  END IF;
  IF proof->>'outcome_check'=prior_check THEN
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_VERDICT_UNCHANGED',
    'evidence_origin_status','INDEPENDENCE_NOT_ESTABLISHED',
    'source_receipt_sha256',proof->>'source_receipt_sha256','verified_at',proof->>'verified_at','execution_authorized',false,
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_SAME_VERDICT','result',out);
  END IF;
  out:=reality_internal.isolate_verifier_correction_v1(p_grant,p_owner,p_target,p_receipt,'record',p_payload->'operation');
  IF out IS NULL THEN RETURN NULL; END IF;
  UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=jsonb_build_object(
   'status','EXTERNAL_OUTCOME_VERIFICATION_RECORDED','receipt_sha256',out->>'receipt_sha256',
   'verification_id',out->>'verification_id','execution_authorized',false) WHERE allowance_id=j.allowance_id;
  RETURN out;
 ELSE
  RETURN reality_internal.isolate_verifier_correction_v1(
   p_grant,p_owner,p_target,p_receipt,substring(p_phase from 10),p_payload->'operation');
 END IF;
 UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
 RETURN out;
END $adaptive$;
REVOKE ALL ON FUNCTION reality_internal.isolate_adaptive_verifier_check_v1(uuid,uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record','dispatch','ack',
    'forecast_recheck_ready','adaptive_admit','adaptive_target','adaptive_allowance','adaptive_replay','adaptive_record','adaptive_unresolved','adaptive_followup')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF starts_with(p_phase,'adaptive_') THEN
  RETURN reality_internal.isolate_adaptive_verifier_check_v1(
   binding.source_grant_id,p_owner,p_target,p_receipt,p_phase,p_payload);
 END IF;
 IF p_phase NOT IN ('dispatch','ack') AND EXISTS(
   SELECT 1 FROM reality_internal.external_verifier_recheck_judgment_v1 j WHERE j.check_source_grant_id=binding.source_grant_id
 ) THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.external_outcome_source_allowance_v1 g
  WHERE g.source_grant_id=binding.source_grant_id AND g.revalidation_of_receipt_sha256 IS NOT NULL)
 THEN RETURN reality_internal.isolate_verifier_correction_v1(
  binding.source_grant_id,p_owner,p_target,p_receipt,p_phase,p_payload); END IF;
 IF p_phase IN ('dispatch','ack') THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
 ELSIF p_phase='forecast_recheck_ready' AND a->>'source_system'='github-actions'
  AND p_payload=jsonb_build_object('receipt_sha256',p_payload->>'receipt_sha256')
  AND coalesce(p_payload->>'receipt_sha256','')~'^sha256:[a-f0-9]{64}$' THEN
  RETURN reality_internal.read_ppf_forecast_recheck_delivery_v1(p_owner,p_target,p_payload->>'receipt_sha256');
 ELSIF p_phase='replay' AND p_payload=a THEN
  RETURN reality_internal.read_external_outcome_verifier_replay_v1(p_owner,p_target,p_receipt,a);
 ELSIF p_phase='record' AND p_payload->'allowance'=a
  AND p_payload->'proof'->>'target_receipt_sha256'=p_receipt THEN
  RETURN reality_internal.record_external_outcome_under_allowance_v1(p_owner,p_target,p_payload->'proof',a);
 END IF;
 RETURN NULL;
END $host$;
REVOKE ALL ON FUNCTION public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb)
 TO service_role;

-- Permit a hosted consumer to read/reason over one already persisted Reality
-- release observation. No INSERT/UPDATE grant is added for any caller.
ALTER TABLE reality_internal.external_observation_source_scope_v1
 ADD COLUMN IF NOT EXISTS release_delivery_capability_sha256 text CHECK(
  release_delivery_capability_sha256 IS NULL OR
  (source_system='reality-release' AND release_delivery_capability_sha256 ~ '^sha256:[0-9a-f]{64}$'));

CREATE UNIQUE INDEX IF NOT EXISTS external_observation_release_delivery_capability_v1
 ON reality_internal.external_observation_source_scope_v1(release_delivery_capability_sha256)
 WHERE release_delivery_capability_sha256 IS NOT NULL;

-- Exact, opted-in delivery for already admitted non-release business observations.
-- Calendar retains its separate watch and credential. No public enrollment.
ALTER TABLE reality_internal.external_observation_source_scope_v1
 ADD COLUMN IF NOT EXISTS business_delivery_capability_sha256 text CHECK(
  business_delivery_capability_sha256 IS NULL OR
  (source_system NOT IN ('reality-release','google-calendar')
   AND business_delivery_capability_sha256 ~ '^sha256:[0-9a-f]{64}$'));
CREATE UNIQUE INDEX IF NOT EXISTS external_observation_business_delivery_capability_v1
 ON reality_internal.external_observation_source_scope_v1(business_delivery_capability_sha256)
 WHERE business_delivery_capability_sha256 IS NOT NULL;

-- Historical RPC name retained for in-service release configurations.
CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid; correction boolean; bound record; recheck boolean; ready jsonb;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record','recheck_ready','recheck_claim','recheck_read','recheck_record','recheck_check_ready','standing_recover')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR coalesce(p_payload->>'kind','') NOT IN ('EXTERNAL_BUSINESS_OBSERVATION','VERIFIED_VERDICT_CORRECTION','VERIFIER_RECHECK_CANDIDATE')
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 correction:=p_payload->>'kind'='VERIFIED_VERDICT_CORRECTION';
 recheck:=p_payload->>'kind'='VERIFIER_RECHECK_CANDIDATE';
 IF (p_phase='recheck_ready' AND p_payload->>'kind'<>'EXTERNAL_BUSINESS_OBSERVATION')
  OR ((p_phase IN ('recheck_claim','recheck_read','recheck_record','recheck_check_ready')) IS DISTINCT FROM recheck)
  OR (recheck AND (coalesce(p_payload->>'verdict_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$'
   OR (p_payload - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256','verdict_receipt_sha256',
     'lease_id','result'])<>'{}'::jsonb
   OR (p_phase='recheck_claim' AND (p_payload?'lease_id' OR p_payload?'result'))
   OR (p_phase IN ('recheck_read','recheck_record') AND coalesce(p_payload->>'lease_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$')
   OR (p_phase='recheck_read' AND p_payload?'result')))
 THEN RETURN NULL; END IF;
 IF correction AND coalesce(p_payload->>'affected_event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(CASE WHEN correction THEN p_payload->>'affected_event_id' ELSE p_payload->>'event_id' END)::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 SELECT s.scope_id,s.owner_id,s.grant_activated_at INTO bound FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event
  AND starts_with(s.source_ref,'provider:'||s.source_system||':')
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND (correction OR s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256')
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND (CASE WHEN s.source_system='reality-release' THEN s.release_delivery_capability_sha256
            ELSE s.business_delivery_capability_sha256 END)
       ='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_phase IN ('standing_recover') THEN
  IF p_payload->>'kind'<>'EXTERNAL_BUSINESS_OBSERVATION'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 e
    WHERE e.event_id=sought_event AND e.owner_id=bound.owner_id
     AND e.source_provider NOT IN ('reality-release','google-calendar')
     AND e.source_ref=p_payload->>'source_ref'
     AND e.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256')
   OR (p_payload - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256',
      'claim_id','intent_id','evidence_fingerprint'])<>'{}'::jsonb
   OR (p_phase='standing_recover' AND
    (p_payload ?| ARRAY['claim_id','intent_id','evidence_fingerprint']))
  THEN RETURN NULL; END IF;
  RETURN reality_internal.exact_standing_business_parent_v1(p_phase,bound.owner_id,sought_event,
   p_payload->>'evidence_receipt_sha256',p_scope_revision,p_payload);
 END IF;
 IF p_phase='recheck_ready' THEN
  SELECT coalesce(jsonb_agg(x.verdict_receipt_sha256 ORDER BY x.verdict_receipt_sha256),'[]'::jsonb)
  INTO ready FROM (
    SELECT c.verdict_receipt_sha256 FROM reality_internal.external_verifier_recheck_candidate_v1 c
    JOIN reality_internal.external_verifier_recheck_judgment_v1 j
     ON j.trigger_event_id=c.trigger_event_id AND j.verdict_receipt_sha256=c.verdict_receipt_sha256
    JOIN reality_internal.external_outcome_source_allowance_v1 a ON a.source_grant_id=j.check_source_grant_id
    JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=c.owner_id AND g.enabled
      AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.activated_at=bound.grant_activated_at
    WHERE c.trigger_event_id=sought_event AND c.owner_id=bound.owner_id AND c.source_scope_id=bound.scope_id
     AND c.source_scope_revision=p_scope_revision AND c.grant_activated_at=bound.grant_activated_at
     AND c.new_evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
     AND j.lease_id IS NULL AND j.revoked_at IS NULL AND j.previous_check_allowance_id IS NULL
     AND j.check_cost_units<=j.read_budget_units
     AND a.owner_id=bound.owner_id AND ((j.mechanism_check_kind IS NULL AND a.target_observation_id=c.previous_event_id
     AND a.revalidation_of_receipt_sha256=c.verdict_receipt_sha256)
      OR reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL) AND a.revoked_at IS NULL
     AND least(j.expires_at,j.useful_until,a.expires_at,g.expires_at)
       >clock_timestamp()+j.check_duration_ms*interval '1 millisecond'
    ORDER BY c.verdict_receipt_sha256 LIMIT 16
  ) x;
  RETURN jsonb_build_object('status','VERIFIER_RECHECK_DELIVERIES_READY','verdict_receipts',ready,'execution_authorized',false);
 END IF;
 IF p_phase='recheck_check_ready' THEN
  RETURN (SELECT jsonb_build_object('status','VERIFIER_ADAPTIVE_CHECK_READY','execution_authorized',false,'notice',
    jsonb_build_object('kind','VERIFIER_ADAPTIVE_EXACT_CHECK','owner_id',c.owner_id,
     'trigger_event_id',c.trigger_event_id,'target_observation_id',g.target_observation_id,
     'target_receipt_sha256',g.target_receipt_sha256,'verdict_receipt_sha256',c.verdict_receipt_sha256))
   FROM reality_internal.external_verifier_recheck_candidate_v1 c
   JOIN reality_internal.external_verifier_recheck_judgment_v1 j
    ON j.trigger_event_id=c.trigger_event_id AND j.verdict_receipt_sha256=c.verdict_receipt_sha256
   JOIN reality_internal.external_outcome_source_allowance_v1 g ON g.source_grant_id=j.check_source_grant_id
   WHERE c.trigger_event_id=sought_event AND c.owner_id=bound.owner_id AND c.source_scope_id=bound.scope_id
    AND c.source_scope_revision=p_scope_revision AND c.grant_activated_at=bound.grant_activated_at
    AND c.verdict_receipt_sha256=p_payload->>'verdict_receipt_sha256'
    AND c.new_evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
    AND j.check_lease_id IS NULL AND j.receipt->>'status'='RECHECK_RECOMMENDED'
    AND (j.previous_check_allowance_id IS NULL OR reality_internal.read_verifier_followup_basis_v1(j.allowance_id) IS NOT NULL)
    AND j.revoked_at IS NULL AND g.revoked_at IS NULL AND g.owner_id=c.owner_id
    AND ((j.mechanism_check_kind IS NULL AND g.target_observation_id=c.previous_event_id
      AND g.revalidation_of_receipt_sha256=c.verdict_receipt_sha256) OR
     (j.receipt#>>'{dependency_hypothesis,kind}'=j.mechanism_check_kind
      AND reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL))
    AND EXISTS(SELECT 1 FROM reality_internal.owner_routine_delegations_v1 own
      WHERE own.owner_id=c.owner_id AND own.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND own.enabled
       AND own.activated_at=c.grant_activated_at AND own.expires_at>clock_timestamp())
    AND least(j.expires_at,j.useful_until,g.expires_at)>clock_timestamp());
 END IF;
 IF recheck THEN
  RETURN reality_internal.external_verifier_recheck_judgment_v1(
   substring(p_phase from 9),bound.owner_id,sought_event,p_payload->>'verdict_receipt_sha256',
   (p_payload->>'lease_id')::uuid,p_payload->'result');
 END IF;
 IF correction THEN RETURN reality_internal.external_universe_verdict_wake_v1(
  bound.owner_id,bound.scope_id,p_scope_revision,p_phase,p_payload); END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;

-- Append-only expectations and their exact independent outcome comparison.
-- Only the existing private Ledger can use this seam; no public endpoint,
-- no new source permission, and no model eligibility or execution decision.
CREATE TABLE IF NOT EXISTS reality_internal.ppf_exact_forecast_v1(
 forecast_id uuid PRIMARY KEY,
 owner_id uuid NOT NULL,
 target_event_id uuid NOT NULL REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 target_receipt_sha256 text NOT NULL,
 target_claim_sha256 text NOT NULL,
 source_grant_id uuid NOT NULL REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id),
 scope_revision text NOT NULL,
 grant_activated_at timestamptz NOT NULL,
 previous_forecast_id uuid UNIQUE REFERENCES reality_internal.ppf_exact_forecast_v1(forecast_id),
 issued_at timestamptz NOT NULL,
 evidence_known_as_of timestamptz NOT NULL CHECK(evidence_known_as_of<=issued_at),
 expected_from timestamptz NOT NULL CHECK(expected_from>issued_at),
 expected_by timestamptz NOT NULL CHECK(expected_by>=expected_from),
 success_probability numeric NOT NULL CHECK(success_probability BETWEEN 0 AND 1),
 basis jsonb NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS ppf_exact_forecast_initial_v1 ON reality_internal.ppf_exact_forecast_v1(source_grant_id)
 WHERE previous_forecast_id IS NULL;
ALTER TABLE reality_internal.ppf_exact_forecast_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.ppf_exact_forecast_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE TABLE IF NOT EXISTS reality_internal.ppf_exact_forecast_evaluation_v1(
 forecast_id uuid PRIMARY KEY REFERENCES reality_internal.ppf_exact_forecast_v1(forecast_id),
 outcome_receipt_sha256 text NOT NULL,
 evaluation jsonb NOT NULL
);
ALTER TABLE reality_internal.ppf_exact_forecast_evaluation_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.ppf_exact_forecast_evaluation_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.record_ppf_exact_forecast_v1(
 p_id uuid,p_previous uuid,p_owner uuid,p_event uuid,p_receipt text,
 p_from timestamptz,p_by timestamptz,p_probability numeric,p_basis jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $forecast$
DECLARE a jsonb; w record; stamp timestamptz; saved reality_internal.ppf_exact_forecast_v1%rowtype; grant_id uuid;
BEGIN
 IF p_id IS NULL OR p_owner IS NULL OR p_event IS NULL OR p_id IS NOT DISTINCT FROM p_previous
  OR p_from IS NULL OR p_by IS NULL OR NOT isfinite(p_from) OR NOT isfinite(p_by) OR p_by<p_from
  OR p_probability IS NULL OR p_probability NOT BETWEEN 0 AND 1
  OR jsonb_typeof(p_basis) IS DISTINCT FROM 'object' OR octet_length(p_basis::text)>4096
  OR (p_basis-ARRAY['rationale','causal_assumptions','reconsider_when','decision_before','decision_value',
     'advisory_receipt_sha256','snapshot_sha256'])<>'{}'::jsonb
  OR jsonb_typeof(p_basis->'rationale') IS DISTINCT FROM 'string'
  OR jsonb_typeof(p_basis->'causal_assumptions') IS DISTINCT FROM 'array'
  OR jsonb_typeof(p_basis->'reconsider_when') IS DISTINCT FROM 'array'
 THEN RETURN NULL; END IF;
 IF length(btrim(p_basis->>'rationale')) NOT BETWEEN 1 AND 800
  OR jsonb_array_length(p_basis->'causal_assumptions')>8 OR jsonb_array_length(p_basis->'reconsider_when')>8
  OR EXISTS(SELECT 1 FROM jsonb_array_elements((p_basis->'causal_assumptions')||(p_basis->'reconsider_when')) item
   WHERE jsonb_typeof(item)<>'string' OR length(btrim(item#>>'{}')) NOT BETWEEN 1 AND 280)
 THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(p_event,p_owner,p_receipt);
 IF NOT FOUND THEN RETURN NULL; END IF;
 PERFORM 1 FROM reality_internal.owner_routine_delegations_v1
 WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
  AND activated_at=w.grant_activated_at AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_event,p_receipt);
 IF a IS NULL OR a->>'source_system' IS DISTINCT FROM 'github-actions' THEN RETURN NULL; END IF;
 grant_id:=(a->>'source_grant_id')::uuid;
 SELECT * INTO saved FROM reality_internal.ppf_exact_forecast_v1 WHERE forecast_id=p_id;
 IF FOUND THEN
  IF saved.owner_id=p_owner AND saved.target_event_id=p_event AND saved.target_receipt_sha256=p_receipt
   AND saved.source_grant_id=grant_id AND saved.scope_revision=w.scope_revision AND saved.grant_activated_at=w.grant_activated_at
   AND saved.previous_forecast_id IS NOT DISTINCT FROM p_previous AND saved.expected_from=p_from AND saved.expected_by=p_by
   AND saved.success_probability=p_probability AND saved.basis=p_basis
  THEN RETURN to_jsonb(saved); END IF;
  RETURN NULL;
 END IF;
 stamp:=clock_timestamp();
 IF p_from<=stamp OR EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 WHERE target_event_id=p_event)
  OR (p_previous IS NOT NULL AND NOT EXISTS(SELECT 1 FROM reality_internal.ppf_exact_forecast_v1 v
    WHERE v.forecast_id=p_previous AND v.owner_id=p_owner AND v.target_event_id=p_event
    AND v.target_receipt_sha256=p_receipt AND v.target_claim_sha256=a->>'target_claim_sha256'
    AND v.source_grant_id=grant_id AND v.scope_revision=w.scope_revision
    AND v.grant_activated_at=w.grant_activated_at AND v.issued_at<stamp))
 THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.ppf_exact_forecast_v1(forecast_id,owner_id,target_event_id,target_receipt_sha256,target_claim_sha256,
  source_grant_id,scope_revision,grant_activated_at,previous_forecast_id,issued_at,evidence_known_as_of,expected_from,
  expected_by,success_probability,basis)
 VALUES(p_id,p_owner,p_event,p_receipt,a->>'target_claim_sha256',grant_id,w.scope_revision,w.grant_activated_at,
  p_previous,stamp,stamp,p_from,p_by,p_probability,p_basis)
 ON CONFLICT DO NOTHING RETURNING * INTO saved;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN to_jsonb(saved);
END $forecast$;
REVOKE ALL ON FUNCTION reality_internal.record_ppf_exact_forecast_v1(
 uuid,uuid,uuid,uuid,text,timestamptz,timestamptz,numeric,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.evaluate_ppf_exact_forecast_from_verifier_v1()
 RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $score$
DECLARE v jsonb:=NEW.verifier_readback; at_event timestamptz; at_verify timestamptz; a jsonb; w record; success boolean;
BEGIN
 IF v->>'source_system' IS DISTINCT FROM 'github-actions' OR v->>'standing' IS DISTINCT FROM 'CURRENT_VERIFIED'
  OR coalesce(v->>'disposition','') NOT IN ('CONFIRMED','DISPROVEN') OR NOT (v?'actual_event_at') OR
  NOT EXISTS(SELECT 1 FROM reality_internal.ppf_exact_forecast_v1 WHERE target_event_id=NEW.target_event_id)
 THEN RETURN NEW; END IF;
 at_event:=(v->>'actual_event_at')::timestamptz;
 at_verify:=(v->>'verified_at')::timestamptz;
 IF at_event IS NULL OR at_event>at_verify OR at_verify>NEW.recorded_at THEN RETURN NEW; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(
  (v->>'owner_id')::uuid,NEW.target_event_id,v->>'target_receipt_sha256');
 IF a IS NULL OR a->>'source_ref' IS DISTINCT FROM v->>'source_ref'
  OR a->>'target_claim_sha256' IS DISTINCT FROM v->>'target_claim_sha256'
 THEN RETURN NEW; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(
  NEW.target_event_id,(v->>'owner_id')::uuid,v->>'target_receipt_sha256');
 IF NOT FOUND THEN RETURN NEW; END IF;
 success:=v->>'disposition'='CONFIRMED';
 INSERT INTO reality_internal.ppf_exact_forecast_evaluation_v1(forecast_id,outcome_receipt_sha256,evaluation)
 SELECT f.forecast_id,v->>'receipt_sha256',jsonb_build_object(
  'status',CASE WHEN f.issued_at<at_event THEN 'SCORED' ELSE 'ISSUED_AFTER_OR_AT_EVENT' END,
  'issued_at',f.issued_at,'actual_event_at',at_event,'verified_at',at_verify,'outcome_known_at',NEW.recorded_at,
  'actual_success',success,'completion_timing',CASE WHEN f.issued_at>=at_event THEN NULL
    WHEN at_event<f.expected_from THEN 'EARLY' WHEN at_event>f.expected_by THEN 'LATE' ELSE 'IN_WINDOW' END,
  'brier_loss',CASE WHEN f.issued_at<at_event THEN (f.success_probability-(success::int))*(f.success_probability-(success::int)) END,
  'causal_assumptions_verified',false,'non_occurrence_verified',false,'learning_established',false,'execution_authorized',false)
 FROM reality_internal.ppf_exact_forecast_v1 f WHERE f.target_event_id=NEW.target_event_id
  AND f.owner_id=(v->>'owner_id')::uuid AND f.target_receipt_sha256=v->>'target_receipt_sha256'
  AND f.target_claim_sha256=v->>'target_claim_sha256' AND f.source_grant_id=(a->>'source_grant_id')::uuid
  AND f.scope_revision=w.scope_revision AND f.grant_activated_at=w.grant_activated_at
 ON CONFLICT DO NOTHING;
 RETURN NEW;
END $score$;
REVOKE ALL ON FUNCTION reality_internal.evaluate_ppf_exact_forecast_from_verifier_v1() FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS ppf_exact_forecast_after_verified_outcome_v1 ON reality_internal.external_universe_verified_readback_v1;
CREATE TRIGGER ppf_exact_forecast_after_verified_outcome_v1
 AFTER INSERT ON reality_internal.external_universe_verified_readback_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.evaluate_ppf_exact_forecast_from_verifier_v1();

-- Current consumers may not reuse a score after the associated evidence
-- was revoked, withdrawn or corrected. Historical rows are not rewritten.
CREATE OR REPLACE FUNCTION reality_internal.read_current_ppf_forecast_evaluation_v1(
 p_owner uuid,p_forecast uuid
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $current_forecast$
 SELECT jsonb_build_object('forecast_id',f.forecast_id,'status',
  CASE WHEN q.evaluation IS NOT NULL THEN q.evaluation->>'status'
       WHEN v.target_event_id IS NOT NULL THEN 'OUTCOME_TIMING_NOT_ESTABLISHED'
       ELSE 'AWAITING_INDEPENDENT_OUTCOME' END,
  'evaluation',q.evaluation,'outcome_receipt_sha256',q.outcome_receipt_sha256,
  'execution_authorized',false,'learning_established',false)
 FROM reality_internal.ppf_exact_forecast_v1 f
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
  f.target_event_id,f.owner_id,f.target_receipt_sha256) w ON true
 JOIN LATERAL (SELECT reality_internal.read_exact_external_outcome_allowance_v1(
  f.owner_id,f.target_event_id,f.target_receipt_sha256) AS value) a ON true
 LEFT JOIN reality_internal.external_universe_verified_readback_v1 v ON v.target_event_id=f.target_event_id
 LEFT JOIN reality_internal.ppf_exact_forecast_evaluation_v1 q ON q.forecast_id=f.forecast_id
 WHERE f.owner_id=p_owner AND f.forecast_id=p_forecast
  AND w.scope_revision=f.scope_revision AND w.grant_activated_at=f.grant_activated_at
  AND a.value->>'source_grant_id'=f.source_grant_id::text AND a.value->>'target_claim_sha256'=f.target_claim_sha256
  AND (v.target_event_id IS NULL OR (v.verifier_readback->>'standing'='CURRENT_VERIFIED'
    AND v.verifier_readback->>'source_ref'=a.value->>'source_ref'
    AND (q.forecast_id IS NULL OR q.outcome_receipt_sha256=v.verifier_readback->>'receipt_sha256')
    AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 u
      WHERE u.owner_id=f.owner_id AND u.target_event_id=f.target_event_id
      AND u.prior_verifier_receipt_sha256=v.verifier_readback->>'receipt_sha256')));
$current_forecast$;
REVOKE ALL ON FUNCTION reality_internal.read_current_ppf_forecast_evaluation_v1(uuid,uuid)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_ppf_inquiry_forecast_offer_v1(
 p_owner uuid,p_event uuid,p_receipt text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $ppf_offer$
 SELECT jsonb_build_object('offer_ref','sha256:'||encode(sha256(convert_to(jsonb_build_array(
    e.event_id,e.evidence_receipt_sha256,s.scope_revision,s.grant_activated_at,a.value->>'source_grant_id',
    least(s.expires_at,(a.value->>'expires_at')::timestamptz),d.expires_at)::text,'UTF8')),'hex'),
   'evidence_id','evidence_1','outcome_claim',e.observation,
   'available_until',to_char(least(s.expires_at,(a.value->>'expires_at')::timestamptz,d.expires_at) AT TIME ZONE 'UTC',
    'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'execution_authorized',false)
 FROM reality_internal.external_business_observation_outbox_v1 e
 JOIN reality_internal.external_observation_source_scope_v1 s ON s.event_id=e.event_id
 JOIN reality_internal.owner_routine_delegations_v1 d ON d.owner_id=e.owner_id
  AND d.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND d.activated_at=s.grant_activated_at
 JOIN LATERAL (SELECT reality_internal.read_exact_external_outcome_allowance_v1(
  e.owner_id,e.event_id,e.evidence_receipt_sha256) AS value) a ON true
 WHERE e.owner_id=p_owner AND e.event_id=p_event AND e.evidence_receipt_sha256=p_receipt
  AND s.forecast_consideration_enabled AND s.revoked_at IS NULL AND d.enabled
  AND a.value->>'source_system'='github-actions' AND d.expires_at>clock_timestamp()
  AND NOT EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 v WHERE v.target_event_id=e.event_id)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.ppf_exact_forecast_v1 v WHERE v.target_event_id=e.event_id);
$ppf_offer$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_inquiry_forecast_offer_v1(uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;


-- Read only the latest score eligible as of this existing signed candidate.
-- It is context for prioritizing an authorized check, not a new wake,
-- an independently established cause, or a transferable lesson.
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_recheck_forecast_context_v1(
 p_owner uuid,p_target uuid,p_verdict text,p_as_of timestamptz
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $forecast_review$
 SELECT jsonb_build_object('verification_ref',q.outcome_receipt_sha256,'expected_from',f.expected_from,
  'expected_by',f.expected_by,'success_probability',f.success_probability,
  'actual_event_at',q.evaluation->'actual_event_at','actual_success',q.evaluation->'actual_success',
  'outcome_known_at',q.evaluation->'outcome_known_at','timing',q.evaluation->>'completion_timing',
  'decision_value_hypothesis',f.basis->>'decision_value','decision_before',f.basis->'decision_before',
  'causal_assumptions',f.basis->'causal_assumptions','causal_assumptions_verified',false,'execution_authorized',false)
 FROM reality_internal.ppf_exact_forecast_v1 f
 JOIN reality_internal.ppf_exact_forecast_evaluation_v1 q ON q.forecast_id=f.forecast_id
 WHERE f.owner_id=p_owner AND f.target_event_id=p_target AND q.outcome_receipt_sha256=p_verdict
  AND q.evaluation->>'status'='SCORED' AND (q.evaluation->>'outcome_known_at')::timestamptz<=p_as_of
  AND reality_internal.read_current_ppf_forecast_evaluation_v1(p_owner,f.forecast_id)->>'status'='SCORED'
 ORDER BY f.issued_at DESC,f.forecast_id LIMIT 1;
$forecast_review$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_recheck_forecast_context_v1(uuid,uuid,text,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;

-- A scored forecast can wake an already admitted investigation even if its
-- earlier observation-delivery notification was lost. Existing judgment and
-- follow-up source permissions remain separate. Neither the score nor a
-- repeat delivery creates an investigation allowance, reads a provider, or
-- establishes a cause or a lesson.
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_forecast_recheck_delivery_v1(
 p_owner uuid,p_target uuid,p_verdict text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $forecast_delivery$
 SELECT CASE WHEN count(*)=1 THEN (jsonb_agg(batch.offer)->0) END
 FROM (
 SELECT jsonb_build_object('status','VERIFIER_FOLLOWUP_READY','execution_authorized',false,'notice',
  jsonb_build_object('kind','VERIFIER_RECHECK_CANDIDATE','owner_id',p_owner,'event_id',c.trigger_event_id,
   'source_ref',src.source_ref,'evidence_receipt_sha256',c.new_evidence_receipt_sha256,
   'verdict_receipt_sha256',c.verdict_receipt_sha256)) AS offer
 FROM reality_internal.external_verifier_recheck_candidate_v1 c
 JOIN reality_internal.external_verifier_recheck_judgment_v1 j
  ON j.trigger_event_id=c.trigger_event_id AND j.verdict_receipt_sha256=c.verdict_receipt_sha256
 JOIN reality_internal.external_observation_source_scope_v1 src ON src.event_id=c.trigger_event_id
  AND src.owner_id=c.owner_id AND src.scope_id=c.source_scope_id AND src.scope_revision=c.source_scope_revision
  AND src.grant_activated_at=c.grant_activated_at AND src.evidence_receipt_sha256=c.new_evidence_receipt_sha256
 JOIN reality_internal.external_outcome_source_allowance_v1 check_grant
  ON check_grant.source_grant_id=j.check_source_grant_id AND check_grant.owner_id=c.owner_id
 JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=c.owner_id
  AND g.enabled AND g.activated_at=c.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
 WHERE c.owner_id=p_owner AND c.previous_event_id=p_target AND c.verdict_receipt_sha256=p_verdict
  AND c.known_at<=clock_timestamp() AND src.revoked_at IS NULL
  AND (src.release_delivery_capability_sha256 IS NOT NULL OR src.business_delivery_capability_sha256 IS NOT NULL)
  AND j.lease_id IS NULL AND j.revoked_at IS NULL AND j.previous_check_allowance_id IS NULL
  AND j.check_cost_units<=j.read_budget_units AND check_grant.revoked_at IS NULL
  AND least(j.expires_at,j.useful_until,src.expires_at,check_grant.expires_at,g.expires_at)
   >clock_timestamp()+j.check_duration_ms*interval '1 millisecond'
  AND ((j.mechanism_check_kind IS NULL AND check_grant.target_observation_id=c.previous_event_id
   AND check_grant.revalidation_of_receipt_sha256=c.verdict_receipt_sha256)
   OR reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL)
  AND reality_internal.read_ppf_recheck_forecast_context_v1(p_owner,p_target,p_verdict,clock_timestamp()) IS NOT NULL
 LIMIT 2 FOR SHARE OF c,j,src,check_grant,g NOWAIT
 ) batch;
$forecast_delivery$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_forecast_recheck_delivery_v1(uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;

ALTER TABLE reality_internal.external_observation_source_scope_v1
 ADD COLUMN IF NOT EXISTS standing_capability_claim_id uuid,
 ADD COLUMN IF NOT EXISTS standing_capability_evidence_fingerprint text;
DO $standing_pair$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_constraint
  WHERE conrelid='reality_internal.external_observation_source_scope_v1'::regclass
   AND conname='external_observation_standing_exact_pair_v1') THEN
  ALTER TABLE reality_internal.external_observation_source_scope_v1
   ADD CONSTRAINT external_observation_standing_exact_pair_v1 CHECK (
    (standing_capability_claim_id IS NULL AND standing_capability_evidence_fingerprint IS NULL)
    OR (standing_capability_claim_id IS NOT NULL AND standing_capability_evidence_fingerprint IS NOT NULL
     AND standing_capability_evidence_fingerprint ~ '^[a-f0-9]{64}$'));
 END IF;
END $standing_pair$;

    AND p#>>'{advisory_signal,intake_transformation}' ~ '^tr:[0-9a-f]{32},'sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 -- The proposal is separate from the advisory and cannot change its authority.
 IF p?'forecast_proposal' THEN
  proposed_forecast:=p->'forecast_proposal';
  IF offer IS NULL OR jsonb_typeof(proposed_forecast) IS DISTINCT FROM 'object'
   OR octet_length(proposed_forecast::text)>4096
   OR (proposed_forecast-ARRAY['offer_ref','success_probability','expected_from','expected_by','decision_before',
      'decision_value','rationale','causal_assumptions','reconsider_when'])<>'{}'::jsonb
   OR proposed_forecast->>'offer_ref' IS DISTINCT FROM offer->>'offer_ref'
   OR jsonb_typeof(proposed_forecast->'success_probability') IS DISTINCT FROM 'number'
   OR jsonb_typeof(proposed_forecast->'decision_value') IS DISTINCT FROM 'string'
   OR length(btrim(proposed_forecast->>'decision_value')) NOT BETWEEN 1 AND 280
   OR NOT (coalesce(decision->'evidence_ids','[]'::jsonb)?'evidence_1')
   OR EXISTS(SELECT 1 FROM unnest(ARRAY['expected_from','expected_by','decision_before']) AS k
      WHERE coalesce(proposed_forecast->>k,'') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$')
  THEN RETURN NULL; END IF;
  BEGIN
   decision_before:=(proposed_forecast->>'decision_before')::timestamptz;
   forecast_from:=(proposed_forecast->>'expected_from')::timestamptz;
   forecast_by:=(proposed_forecast->>'expected_by')::timestamptz;
  EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
  IF decision_before<=clock_timestamp() OR decision_before>forecast_from OR forecast_by>(offer->>'available_until')::timestamptz
  THEN RETURN NULL; END IF;
  saved_forecast:=reality_internal.record_ppf_exact_forecast_v1(review.claim_id,NULL,anchor.owner_id,id,
   anchor.evidence_receipt_sha256,forecast_from,forecast_by,(proposed_forecast->>'success_probability')::numeric,
   (proposed_forecast-ARRAY['offer_ref','success_probability','expected_from','expected_by'])||
   jsonb_build_object('advisory_receipt_sha256',receipt,'snapshot_sha256',fingerprint));
  IF saved_forecast IS NULL THEN RETURN NULL; END IF;
  common:=common||jsonb_build_object('forecast_id',saved_forecast->'forecast_id');
 END IF;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common,
  basis_verifier_receipts=reality_internal.ppf_inquiry_basis_verifier_receipts_v1(experiences,prior)
 WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;


-- One independent correction, one affected decision, one bounded new inquiry.
-- A delivery carries an identity only. It cannot request a source read or authorize work.
ALTER TABLE reality_internal.external_universe_verdict_reconsideration_v1
 ADD COLUMN IF NOT EXISTS wake_id uuid NOT NULL DEFAULT pg_catalog.gen_random_uuid(),
 ADD COLUMN IF NOT EXISTS claim_id uuid,
 ADD COLUMN IF NOT EXISTS claim_until timestamptz,
 ADD COLUMN IF NOT EXISTS receipt jsonb;
CREATE UNIQUE INDEX IF NOT EXISTS external_universe_verdict_wake_id_v1
 ON reality_internal.external_universe_verdict_reconsideration_v1(wake_id);

CREATE OR REPLACE FUNCTION reality_internal.external_universe_verdict_wake_v1(
 p_owner uuid,p_channel uuid,p_revision text,p_phase text,p jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $wake$
DECLARE pending reality_internal.external_universe_verdict_reconsideration_v1%rowtype;
 c reality_internal.external_outcome_verdict_correction_v1%rowtype;
 original reality_internal.external_business_observation_outbox_v1%rowtype;
 previous reality_internal.external_universe_inquiry_v1%rowtype;
 w record; target record; delegated record; allowed record; stamp timestamptz;
 base jsonb; observed jsonb; advisory jsonb; answer jsonb; raw text; claim uuid;
BEGIN
 IF coalesce(p_phase,'') NOT IN ('claim','read','record') OR jsonb_typeof(p) IS DISTINCT FROM 'object'
  OR p->>'kind' IS DISTINCT FROM 'VERIFIED_VERDICT_CORRECTION' OR p->>'owner_id' IS DISTINCT FROM p_owner::text
  OR coalesce(p->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 SELECT * INTO pending FROM reality_internal.external_universe_verdict_reconsideration_v1 WHERE wake_id=(p->>'event_id')::uuid;
 IF NOT FOUND OR pending.source_scope_id IS DISTINCT FROM p_channel
  OR pending.source_scope_revision IS DISTINCT FROM p_revision
  OR (p ? 'affected_event_id' AND p->>'affected_event_id' IS DISTINCT FROM pending.decision_event_id::text)
 THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.external_outcome_verdict_correction_v1 WHERE correction_id=pending.correction_id;
 IF NOT FOUND OR c.owner_id IS DISTINCT FROM p_owner OR c.receipt_sha256 IS DISTINCT FROM p->>'evidence_receipt_sha256' THEN RETURN NULL; END IF;
 SELECT * INTO original FROM reality_internal.external_business_observation_outbox_v1 WHERE event_id=pending.decision_event_id;
 IF NOT FOUND OR original.owner_id IS DISTINCT FROM p_owner OR original.source_ref IS DISTINCT FROM p->>'source_ref' THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(
   original.event_id,p_owner,original.evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO target FROM reality_internal.read_external_observation_source_scope_v1(
   c.target_event_id,p_owner,c.proof->>'target_receipt_sha256');
 IF NOT FOUND OR w.scope_id IS DISTINCT FROM p_channel OR target.scope_id IS DISTINCT FROM p_channel
  OR w.scope_revision IS DISTINCT FROM p_revision OR target.scope_revision IS DISTINCT FROM p_revision
  OR w.grant_activated_at IS DISTINCT FROM pending.grant_activated_at
  OR target.grant_activated_at IS DISTINCT FROM pending.grant_activated_at THEN RETURN NULL; END IF;
 SELECT * INTO delegated FROM reality_internal.owner_routine_delegations_v1
 WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
  AND activated_at=pending.grant_activated_at AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO allowed FROM reality_internal.external_outcome_source_allowance_v1
 WHERE source_grant_id=c.source_grant_id AND owner_id=p_owner AND revoked_at IS NULL FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 superseding
    WHERE superseding.target_event_id=c.target_event_id AND superseding.prior_verifier_receipt_sha256=c.receipt_sha256)
  OR NOT EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 root
    WHERE root.target_event_id=c.target_event_id AND root.verifier_readback->>'standing'='CURRENT_VERIFIED')
 THEN RETURN NULL; END IF;
 SELECT * INTO previous FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=original.event_id;
 IF NOT FOUND OR previous.receipt->>'decision_receipt_sha256' IS DISTINCT FROM pending.decision_receipt_sha256
  OR previous.receipt->>'owner_id' IS DISTINCT FROM p_owner::text
  OR previous.receipt->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED' THEN RETURN NULL; END IF;
 SELECT * INTO pending FROM reality_internal.external_universe_verdict_reconsideration_v1
 WHERE correction_id=c.correction_id AND decision_event_id=original.event_id FOR UPDATE;
 stamp:=clock_timestamp();
 IF least(w.expires_at,target.expires_at,delegated.expires_at,allowed.expires_at)<=stamp THEN RETURN NULL; END IF;
 base:=jsonb_build_object('event_id',pending.wake_id,'owner_id',p_owner,'kind','VERIFIED_VERDICT_CORRECTION',
  'source_ref',original.source_ref,'evidence_receipt_sha256',c.receipt_sha256,
  'read_only',true,'installation_authorized',false,'execution_authorized',false,
  'external_actions_authorized',false,'production_changed',false);
 IF p_phase='claim' THEN
  IF pending.receipt IS NOT NULL THEN RETURN pending.receipt; END IF;
  IF pending.claim_until>stamp THEN RETURN base||jsonb_build_object('status','UNIVERSE_EXTERNAL_INQUIRY_BUSY'); END IF;
  -- An interrupted model attempt is not safe to repeat without new authority.
  IF pending.claim_id IS NOT NULL THEN RETURN NULL; END IF;
  UPDATE reality_internal.owner_routine_delegations_v1 SET
   daily_reserved=(CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)+1,
   daily_date=current_date,last_reserved_at=stamp,updated_at=stamp
  WHERE owner_id=p_owner AND enabled AND activated_at=delegated.activated_at AND expires_at>stamp
   AND (CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)<max_daily_inquiries;
  IF NOT FOUND THEN RETURN NULL; END IF;
  claim:=pg_catalog.gen_random_uuid();
  UPDATE reality_internal.external_universe_verdict_reconsideration_v1 SET claim_id=claim,claim_until=stamp+interval '2 minutes'
   WHERE wake_id=pending.wake_id;
  RETURN base||jsonb_build_object('status','UNIVERSE_EVIDENCE_WAKE_LEASED','claim_id',claim,
   'scope','EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1','model_inquiry_authorized',true,'follow_up_model_reserved',false);
 END IF;
 IF pending.receipt IS NOT NULL OR pending.claim_id IS NULL OR pending.claim_until<=stamp
  OR p->>'claim_id' IS DISTINCT FROM pending.claim_id::text THEN RETURN NULL; END IF;
 IF p_phase='read' THEN
  SELECT jsonb_build_object('owner_id',p_owner,'source_ref',original.source_ref,
    'observation_receipt_sha256',c.receipt_sha256,'evidence_basis_sha256',c.proof->>'target_claim_sha256',
    'source_read_authorized',true,'known_at',c.known_at,
    'verdict_correction',jsonb_build_object('kind','INDEPENDENT_VERDICT_CORRECTION',
     'correction_receipt_sha256',c.receipt_sha256,'superseded_receipt_sha256',c.prior_verifier_receipt_sha256,
     'affected_decision_receipt_sha256',pending.decision_receipt_sha256,'known_at',c.known_at,
     'verified_at',c.proof->>'verified_at','exact_claim',o.observation,
     'disposition',CASE c.proof->>'outcome_check' WHEN 'MATCH' THEN 'CONFIRMED' ELSE 'DISPROVEN' END))
  INTO observed FROM reality_internal.external_business_observation_outbox_v1 o WHERE event_id=c.target_event_id;
  advisory:=jsonb_build_object('owner_id',p_owner,'source_ref',original.source_ref,'read_only',true,
    'execution_authorized',false,'independently_verified',false,'anchor_receipt_sha256',original.evidence_receipt_sha256,
    'decision_receipt_sha256',pending.decision_receipt_sha256,'known_at',previous.receipt->>'recorded_at',
    'findings',previous.receipt#>'{decision,findings}');
  RETURN base||jsonb_build_object('status','UNIVERSE_EVIDENCE_WAKE_CURRENT','claim_id',pending.claim_id,
   'model_inquiry_authorized',true,'observations',jsonb_build_array(observed),'prior_findings',advisory);
 END IF;
 raw:=p->>'decision_text';
 IF p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM pending.decision_receipt_sha256
  OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$' OR coalesce(octet_length(raw),0) NOT BETWEEN 2 AND 10000
  OR 'sha256:'||encode(sha256(convert_to(raw,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 BEGIN answer:=raw::jsonb; EXCEPTION WHEN invalid_text_representation THEN RETURN NULL; END;
 IF jsonb_typeof(answer) IS DISTINCT FROM 'object' OR coalesce(answer->>'mode','') NOT IN ('suggest','defer')
  OR jsonb_typeof(answer->'evidence_ids') IS DISTINCT FROM 'array'
  OR NOT (answer->'evidence_ids' @> '["evidence_1"]') THEN RETURN NULL; END IF;
 base:=base||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',pending.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'prior_advisory_receipt_sha256',pending.decision_receipt_sha256,'decision',answer,
  'recorded_at',to_char(stamp AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'decision_receipt_sha256','sha256:'||encode(sha256(convert_to(jsonb_build_array(pending.wake_id,
    c.receipt_sha256,pending.decision_receipt_sha256,p->>'basis_sha256',p->>'decision_sha256')::text,'UTF8')),'hex'));
 UPDATE reality_internal.external_universe_verdict_reconsideration_v1 SET receipt=base WHERE wake_id=pending.wake_id;
 RETURN base;
END $wake$;
REVOKE ALL ON FUNCTION reality_internal.external_universe_verdict_wake_v1(uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

-- Exact installation binding for a hosted isolate. An administrator may
-- provision this independently of owner consent, but it cannot create or
-- extend a provider watch or an evidence-only delegation. No OAuth values
-- are stored here or returned by this RPC.
CREATE TABLE IF NOT EXISTS reality_internal.isolate_external_universe_delivery_v1(
 singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),
 capability_sha256 text NOT NULL CHECK(capability_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 owner_id uuid NOT NULL,
 channel_id uuid NOT NULL REFERENCES reality_internal.calendar_evidence_watch_v1(channel_id),
 channel_revision text NOT NULL CHECK(channel_revision ~ '^sha256:[0-9a-f]{64}$'),
 expires_at timestamptz NOT NULL
);
ALTER TABLE reality_internal.isolate_external_universe_delivery_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_external_universe_delivery_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_isolate_external_universe_delivery_v1(
 p_capability text,p_owner uuid,p_channel uuid,p_path text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $fn$
DECLARE scope reality_internal.isolate_external_universe_delivery_v1%rowtype;
 requested_event uuid;
BEGIN
 IF p_owner IS NULL OR p_channel IS NULL OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR pg_catalog.jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO scope FROM reality_internal.isolate_external_universe_delivery_v1
 WHERE singleton AND owner_id=p_owner AND channel_id=p_channel AND expires_at>pg_catalog.clock_timestamp()
  AND capability_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- Use the same lock order as delivery and inquiry; never validate one
 -- revision and then hand off to a replaced or revoked watch.
 PERFORM 1 FROM reality_internal.calendar_evidence_watch_v1 w
 WHERE w.channel_id=scope.channel_id AND w.owner_id=scope.owner_id
  AND w.channel_revision=scope.channel_revision AND w.revoked_at IS NULL FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_path='calendar' AND p_phase IN ('read','enqueue','lease','access','commit','dispatch','ack','cursor_expired') THEN
  RETURN reality_internal.calendar_evidence_delivery_v1(p_phase,p_channel,p_payload);
 END IF;
 IF p_path='universe' AND p_phase IN ('claim','read','record','fresh_reserve','fresh_current','fresh_access','fresh_commit')
  AND p_payload->>'owner_id'=p_owner::text
  AND coalesce(p_payload->>'event_id','') ~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' THEN
  IF p_payload->>'kind'='VERIFIED_VERDICT_CORRECTION' THEN
   RETURN reality_internal.external_universe_verdict_wake_v1(p_owner,p_channel,scope.channel_revision,p_phase,p_payload);
  END IF;
  requested_event:=(p_payload->>'event_id')::uuid;
  IF EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 o
    JOIN reality_internal.calendar_evidence_wake_v1 w ON w.wake_sha256=o.intake_wake_sha256
    WHERE o.event_id=requested_event AND o.owner_id=p_owner AND w.channel_id=scope.channel_id
     AND w.envelope->>'channel_revision'=scope.channel_revision) THEN
   RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload);
  END IF;
 END IF;
 RETURN NULL;
END $fn$;
REVOKE ALL ON FUNCTION public.reality_isolate_external_universe_delivery_v1(text,uuid,uuid,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_external_universe_delivery_v1(text,uuid,uuid,text,text,jsonb) TO service_role;


-- The independently hosted verifier has a separate, exact transport
-- attestation. No business ingress, deadline, model or Chat credential may
-- select this binding. It neither creates nor extends the source allowance.
CREATE TABLE IF NOT EXISTS reality_internal.isolate_external_outcome_verifier_v1(
 capability_sha256 text PRIMARY KEY CHECK(capability_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 source_grant_id uuid NOT NULL REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id),
 expires_at timestamptz NOT NULL,
 revoked_at timestamptz
);
ALTER TABLE reality_internal.isolate_external_outcome_verifier_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_external_outcome_verifier_v1 FROM PUBLIC,anon,authenticated,service_role;

-- This adapter is reachable only through the prebound independent verifier.
-- A normal check cannot turn itself into a correction or publish a wake.
ALTER TABLE reality_internal.external_universe_verdict_reconsideration_v1
 ADD COLUMN IF NOT EXISTS published_at timestamptz;
CREATE OR REPLACE FUNCTION reality_internal.isolate_verifier_correction_v1(
 p_grant uuid,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $host_correction$
DECLARE grant_scope reality_internal.external_outcome_source_allowance_v1%rowtype;
 watch record; target jsonb; allowance jsonb; attempted jsonb; result jsonb; c reality_internal.external_outcome_verdict_correction_v1%rowtype;
BEGIN
 IF p_phase='record' THEN
  SELECT * INTO watch FROM reality_internal.read_external_observation_source_scope_v1(p_target,p_owner,p_receipt);
  IF NOT FOUND THEN RETURN NULL; END IF;
  PERFORM 1 FROM reality_internal.owner_routine_delegations_v1 WHERE owner_id=p_owner
   AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND activated_at=watch.grant_activated_at
   AND enabled AND expires_at>clock_timestamp() FOR UPDATE;
  IF NOT FOUND THEN RETURN NULL; END IF;
 END IF;
 target:=reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 IF target IS NULL THEN RETURN NULL; END IF;
 SELECT * INTO grant_scope FROM reality_internal.external_outcome_source_allowance_v1
 WHERE source_grant_id=p_grant AND owner_id=p_owner AND target_observation_id=p_target AND target_receipt_sha256=p_receipt
  AND revalidation_of_receipt_sha256 IS NOT NULL AND revoked_at IS NULL AND expires_at>clock_timestamp()
  AND target_claim_sha256=target->>'target_claim_sha256' AND source_system<>target->>'target_source_system'
  AND source_ref<>target->>'target_source_ref' FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 allowance:=jsonb_build_object('owner_id',p_owner,'target_observation_id',p_target,'target_receipt_sha256',p_receipt,
  'source_grant_id',p_grant,'source_system',grant_scope.source_system,'source_ref',grant_scope.source_ref,
  'target_claim_sha256',grant_scope.target_claim_sha256,'expires_at',grant_scope.expires_at,
  'status','CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE','read_only',true,
  'source_read_authorized',true,'execution_authorized',false);
 IF p_phase='target' AND p_payload='{}' THEN RETURN target; END IF;
 IF p_phase='allowance' AND p_payload='{}' THEN RETURN allowance; END IF;
 IF p_phase='record' AND p_payload->'allowance'=allowance THEN
  attempted:=reality_internal.append_external_outcome_correction_v1(p_owner,p_target,p_grant,p_payload->'proof');
  IF attempted IS NULL THEN RETURN NULL; END IF;
 END IF;
 SELECT * INTO c FROM reality_internal.external_outcome_verdict_correction_v1 WHERE source_grant_id=p_grant;
 IF p_phase='replay' AND p_payload=allowance THEN
  result:=allowance-'status'-'expires_at';
  IF NOT FOUND THEN RETURN result||jsonb_build_object('status','EXTERNAL_OUTCOME_NO_RECORDED_VERIFICATION'); END IF;
  RETURN result||jsonb_build_object('status','EXTERNAL_OUTCOME_PREVIOUSLY_VERIFIED',
   'verification_id',c.correction_id,'receipt_sha256',c.receipt_sha256);
 END IF;
 IF c.correction_id IS NULL THEN RETURN NULL; END IF;
 IF p_phase='dispatch' AND p_payload->>'receipt_sha256'=c.receipt_sha256 THEN
  SELECT coalesce(jsonb_agg(x.event),'[]'::jsonb) INTO result FROM (
   SELECT jsonb_build_object('event_id',pending.wake_id,'owner_id',p_owner,'kind','VERIFIED_VERDICT_CORRECTION',
    'source_ref',d.source_ref,'evidence_receipt_sha256',c.receipt_sha256,'affected_event_id',d.event_id) AS event
   FROM reality_internal.external_universe_verdict_reconsideration_v1 pending
   JOIN reality_internal.external_business_observation_outbox_v1 d
    ON d.event_id=pending.decision_event_id AND d.owner_id=p_owner
   WHERE pending.correction_id=c.correction_id AND pending.published_at IS NULL AND pending.receipt IS NULL
    AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 successor
     WHERE successor.target_event_id=c.target_event_id AND successor.prior_verifier_receipt_sha256=c.receipt_sha256)
   ORDER BY pending.wake_id LIMIT 16
  ) x;
  RETURN jsonb_build_object('status','CORRECTION_WAKES_READY','receipt_sha256',c.receipt_sha256,
   'wakes',result,'execution_authorized',false);
 END IF;
 IF p_phase='ack' AND p_payload->>'receipt_sha256'=c.receipt_sha256 THEN
  UPDATE reality_internal.external_universe_verdict_reconsideration_v1
  SET published_at=coalesce(published_at,clock_timestamp())
  WHERE correction_id=c.correction_id AND wake_id::text=p_payload->>'wake_id';
  IF FOUND THEN RETURN jsonb_build_object('status','CORRECTION_WAKE_PUBLISHED','execution_authorized',false); END IF;
 END IF;
 IF p_phase='record' AND attempted IS NOT NULL THEN
  RETURN (c.proof-'outcome_check')||jsonb_build_object('schema','reality-independent-external-outcome-readback-v1',
   'standing','CURRENT_VERIFIED','verification_id',c.correction_id,'receipt_sha256',c.receipt_sha256,
   'disposition',CASE c.proof->>'outcome_check' WHEN 'MATCH' THEN 'CONFIRMED' ELSE 'DISPROVEN' END);
 END IF;
 RETURN NULL;
END $host_correction$;
REVOKE ALL ON FUNCTION reality_internal.isolate_verifier_correction_v1(uuid,uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;


-- An advisory can use only its already approved exact source grant. Reserve
-- one actual provider attempt independently of the model lease. Do not
-- silently retry a provider read after losing an in-flight acknowledgment.
CREATE UNIQUE INDEX IF NOT EXISTS external_verifier_recheck_source_once_v1
 ON reality_internal.external_verifier_recheck_judgment_v1(check_source_grant_id);
CREATE OR REPLACE FUNCTION reality_internal.isolate_adaptive_verifier_check_v1(
 p_grant uuid,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $adaptive$
DECLARE
 c reality_internal.external_verifier_recheck_candidate_v1%rowtype;
 j reality_internal.external_verifier_recheck_judgment_v1%rowtype;
 g reality_internal.external_outcome_source_allowance_v1%rowtype;
 before_row reality_internal.external_universe_verified_readback_v1%rowtype;
 new_scope record; old_scope record; grant_until timestamptz; expires timestamptz;
 stamp timestamptz; out jsonb; proof jsonb; expected_check text; prior_check text;
 evidence_origin text; common_origin boolean; mechanism_offer jsonb; mechanism boolean; original_receipt text; a jsonb;
BEGIN
 IF p_phase NOT IN ('adaptive_admit','adaptive_target','adaptive_allowance','adaptive_replay','adaptive_record','adaptive_unresolved','adaptive_followup')
  OR (p_payload-ARRAY['trigger_event_id','verdict_receipt_sha256','check_lease_id','operation'])<>'{}'::jsonb
  OR coalesce(p_payload->>'trigger_event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  OR coalesce(p_payload->>'verdict_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.external_verifier_recheck_candidate_v1
  WHERE owner_id=p_owner AND trigger_event_id=(p_payload->>'trigger_event_id')::uuid
   AND verdict_receipt_sha256=p_payload->>'verdict_receipt_sha256';
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO new_scope FROM reality_internal.read_external_observation_source_scope_v1(
   c.trigger_event_id,p_owner,c.new_evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO before_row FROM reality_internal.external_universe_verified_readback_v1 WHERE target_event_id=c.previous_event_id;
 IF NOT FOUND THEN RETURN NULL; END IF;
 original_receipt:=before_row.verifier_readback->>'target_receipt_sha256';
 SELECT * INTO old_scope FROM reality_internal.read_external_observation_source_scope_v1(c.previous_event_id,p_owner,original_receipt);
 IF NOT FOUND OR new_scope.scope_id IS DISTINCT FROM c.source_scope_id
  OR new_scope.scope_revision IS DISTINCT FROM c.source_scope_revision
  OR new_scope.grant_activated_at IS DISTINCT FROM c.grant_activated_at
  OR old_scope.scope_id IS DISTINCT FROM c.source_scope_id
  OR old_scope.scope_revision IS DISTINCT FROM c.source_scope_revision
  OR old_scope.grant_activated_at IS DISTINCT FROM c.grant_activated_at THEN RETURN NULL; END IF;
 SELECT expires_at INTO grant_until FROM reality_internal.owner_routine_delegations_v1
  WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
   AND activated_at=c.grant_activated_at AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO j FROM reality_internal.external_verifier_recheck_judgment_v1
  WHERE trigger_event_id=c.trigger_event_id AND verdict_receipt_sha256=c.verdict_receipt_sha256
   AND check_source_grant_id=p_grant AND revoked_at IS NULL AND receipt->>'status'='RECHECK_RECOMMENDED'
   AND receipt->'execution_authorized'='false'::jsonb AND receipt->'external_read_authorized'='false'::jsonb
   FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO g FROM reality_internal.external_outcome_source_allowance_v1
  WHERE source_grant_id=p_grant AND owner_id=p_owner AND target_observation_id=p_target
   AND target_receipt_sha256=p_receipt
   AND revoked_at IS NULL FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 mechanism:=j.mechanism_check_kind IS NOT NULL;
 IF mechanism THEN
  mechanism_offer:=reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id);
  IF mechanism_offer IS NULL OR j.receipt#>>'{dependency_hypothesis,kind}' IS DISTINCT FROM j.mechanism_check_kind
  THEN RETURN NULL; END IF;
 ELSIF p_target<>c.previous_event_id OR p_receipt IS DISTINCT FROM original_receipt
  OR g.revalidation_of_receipt_sha256 IS DISTINCT FROM c.verdict_receipt_sha256 THEN RETURN NULL; END IF;
 expected_check:='sha256:'||encode(sha256(convert_to(
  jsonb_build_array(j.allowance_id,g.source_grant_id,c.verdict_receipt_sha256)::text,'UTF8')),'hex');
 IF j.receipt->>'check_ref' IS DISTINCT FROM expected_check THEN RETURN NULL; END IF;
 stamp:=clock_timestamp();
 expires:=least(j.expires_at,j.useful_until,g.expires_at,old_scope.expires_at,new_scope.expires_at,grant_until,(mechanism_offer->>'scope_expires_at')::timestamptz);
 IF expires<=stamp THEN RETURN NULL; END IF;
 IF j.previous_check_allowance_id IS NOT NULL AND
    reality_internal.read_verifier_followup_basis_v1(j.allowance_id) IS NULL THEN RETURN NULL; END IF;
 IF p_phase='adaptive_followup' THEN
  IF p_payload?'check_lease_id' OR p_payload?'operation' OR
     coalesce(j.check_receipt->>'status','') NOT IN ('ADAPTIVE_CHECK_UNRESOLVED','ADAPTIVE_CHECK_VERDICT_UNCHANGED')
  THEN RETURN NULL; END IF;
  RETURN (SELECT jsonb_build_object('status','VERIFIER_FOLLOWUP_READY','execution_authorized',false,'notice',
   jsonb_build_object('kind','VERIFIER_RECHECK_CANDIDATE','owner_id',p_owner,'event_id',k.trigger_event_id,
    'source_ref',b.source_ref,'evidence_receipt_sha256',k.new_evidence_receipt_sha256,
    'verdict_receipt_sha256',k.verdict_receipt_sha256))
   FROM reality_internal.external_verifier_recheck_judgment_v1 n
   JOIN reality_internal.external_verifier_recheck_candidate_v1 k
    ON k.trigger_event_id=n.trigger_event_id AND k.verdict_receipt_sha256=n.verdict_receipt_sha256
   JOIN reality_internal.external_observation_source_scope_v1 b ON b.event_id=k.trigger_event_id
   JOIN reality_internal.external_outcome_source_allowance_v1 g2 ON g2.source_grant_id=n.check_source_grant_id
   JOIN reality_internal.external_universe_verified_readback_v1 v ON v.target_event_id=c.previous_event_id
   WHERE n.previous_check_allowance_id=j.allowance_id AND n.lease_id IS NULL
     AND b.revoked_at IS NULL AND b.owner_id=p_owner AND b.scope_id=k.source_scope_id
     AND b.scope_revision=k.source_scope_revision AND b.grant_activated_at=k.grant_activated_at
     AND b.evidence_receipt_sha256=k.new_evidence_receipt_sha256
     AND (b.release_delivery_capability_sha256 IS NOT NULL OR b.business_delivery_capability_sha256 IS NOT NULL)
     AND v.verifier_readback->>'standing'='CURRENT_VERIFIED' AND v.verifier_readback->>'receipt_sha256'=k.verdict_receipt_sha256
     AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 r
       WHERE r.target_event_id=c.previous_event_id AND r.prior_verifier_receipt_sha256=k.verdict_receipt_sha256)
     AND least(n.expires_at,n.useful_until,b.expires_at,g2.expires_at,grant_until)
       >clock_timestamp()+n.check_duration_ms*interval '1 millisecond'
     AND reality_internal.read_verifier_followup_basis_v1(n.allowance_id) IS NOT NULL);
 END IF;
 IF p_phase='adaptive_admit' AND j.check_receipt IS NOT NULL THEN
  RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RECOVERED','result',j.check_receipt);
 END IF;
 SELECT * INTO before_row FROM reality_internal.external_universe_verified_readback_v1
  WHERE target_event_id=c.previous_event_id;
 IF NOT FOUND OR before_row.verifier_readback->>'standing' IS DISTINCT FROM 'CURRENT_VERIFIED'
  OR before_row.verifier_readback->>'receipt_sha256' IS DISTINCT FROM c.verdict_receipt_sha256
  OR (NOT mechanism AND before_row.verifier_readback->>'target_claim_sha256' IS DISTINCT FROM g.target_claim_sha256)
  OR EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 r
    WHERE r.target_event_id=c.previous_event_id AND r.prior_verifier_receipt_sha256=c.verdict_receipt_sha256)
 THEN RETURN NULL; END IF;
 IF p_phase='adaptive_admit' THEN
  IF (mechanism AND EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 v
      WHERE v.target_event_id=p_target)) OR j.check_lease_id IS NOT NULL OR j.check_cost_units>j.read_budget_units
   OR expires<=stamp+j.check_duration_ms*interval '1 millisecond' THEN RETURN NULL; END IF;
  j.check_lease_id:=pg_catalog.gen_random_uuid();
  UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET
   check_lease_id=j.check_lease_id,check_started_at=stamp,check_lease_until=least(expires,stamp+interval '45 seconds')
   WHERE allowance_id=j.allowance_id;
  RETURN jsonb_build_object('status','ADAPTIVE_CHECK_LEASED','check_lease_id',j.check_lease_id);
 END IF;
 IF j.check_lease_id IS NULL OR p_payload->>'check_lease_id' IS DISTINCT FROM j.check_lease_id::text
  OR j.check_lease_until<=stamp OR j.check_receipt IS NOT NULL THEN RETURN NULL; END IF;
 IF p_phase='adaptive_unresolved' THEN
  IF coalesce(p_payload#>>'{operation,status}','') NOT IN ('EXTERNAL_OUTCOME_NOT_ESTABLISHED','EXTERNAL_OUTCOME_READ_BASIS_CHANGED')
    OR ((p_payload->'operation')?'reason' AND
      (p_payload#>>'{operation,status}' IS DISTINCT FROM 'EXTERNAL_OUTCOME_NOT_ESTABLISHED' OR
       coalesce(p_payload#>>'{operation,reason}','') NOT IN ('SOURCE_PENDING','SOURCE_INCONCLUSIVE','SOURCE_RECORD_AMBIGUOUS')))
  THEN RETURN NULL; END IF;
  out:=jsonb_strip_nulls(jsonb_build_object('status','ADAPTIVE_CHECK_UNRESOLVED','execution_authorized',false,
    'source_assessment_reason',p_payload#>>'{operation,reason}',
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint));
 ELSIF mechanism THEN
  -- Existing independent readback, but with the mechanism as its own
  -- exact target. Never call the original-claim correction routine here.
  a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
  IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM p_grant::text THEN RETURN NULL; END IF;
  IF p_phase='adaptive_target' THEN
   RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
  ELSIF p_phase='adaptive_allowance' THEN RETURN a;
  ELSIF p_phase='adaptive_replay' THEN RETURN NULL; -- a separate older verdict cannot serve as the new check
  ELSIF p_phase='adaptive_record' THEN
   proof:=p_payload#>'{operation,proof}';
   IF a IS DISTINCT FROM p_payload#>'{operation,allowance}' OR octet_length(proof::text)>4096
    OR proof->>'source_receipt_sha256'=before_row.verifier_readback->>'source_receipt_sha256'
    OR EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 v WHERE v.target_event_id=p_target)
   THEN RETURN NULL; END IF;
   BEGIN
    IF coalesce(proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
     OR (proof->>'verified_at')::timestamptz<j.check_started_at
     OR (proof->>'verified_at')::timestamptz>stamp
    THEN RETURN NULL; END IF;
   EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
   out:=reality_internal.record_external_outcome_under_allowance_v1(p_owner,p_target,proof,a);
   IF out IS NULL THEN RETURN NULL; END IF;
   INSERT INTO reality_internal.external_verifier_dependency_evidence_v1(
    successor_allowance_id,hypothesis_sha256,mechanism_event_id,mechanism_verdict_sha256,mechanism_source_grant_id)
   SELECT n.allowance_id,'sha256:'||encode(sha256(convert_to((j.receipt->'dependency_hypothesis')::text,'UTF8')),'hex'),
    p_target,out->>'receipt_sha256',p_grant
   FROM reality_internal.external_verifier_recheck_judgment_v1 n
   WHERE n.previous_check_allowance_id=j.allowance_id AND n.revoked_at IS NULL
   ON CONFLICT DO NOTHING;
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_VERDICT_UNCHANGED','source_assessment_reason','DEPENDENCY_CLAIM_CHECKED',
    'source_receipt_sha256',proof->>'source_receipt_sha256','mechanism_verdict_sha256',out->>'receipt_sha256',
    'source_ref',g.source_ref,'verified_at',proof->>'verified_at','execution_authorized',false,
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RESULT_RECORDED','result',out);
  END IF;
  RETURN NULL;
 ELSIF p_phase='adaptive_record' THEN
  proof:=p_payload#>'{operation,proof}';
  IF jsonb_typeof(proof) IS DISTINCT FROM 'object' OR
    reality_internal.isolate_verifier_correction_v1(p_grant,p_owner,p_target,p_receipt,'allowance','{}')
       IS DISTINCT FROM p_payload#>'{operation,allowance}' THEN RETURN NULL; END IF;
  BEGIN
   IF coalesce(proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
    OR (proof->>'verified_at')::timestamptz<j.check_started_at
    OR (proof->>'verified_at')::timestamptz>stamp THEN RETURN NULL; END IF;
  EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
  prior_check:=CASE before_row.verifier_readback->>'disposition' WHEN 'CONFIRMED' THEN 'MATCH' WHEN 'DISPROVEN' THEN 'CONTRADICTS' END;
  IF prior_check IS NULL THEN RETURN NULL; END IF;
  -- Validate the scoped proof before interpreting agreement, contradiction, or reuse.
   IF coalesce(proof->>'outcome_check','') NOT IN ('MATCH','CONTRADICTS')
    OR proof->>'schema' IS DISTINCT FROM 'reality-independent-outcome-source-readback-v1'
    OR proof->>'owner_id' IS DISTINCT FROM p_owner::text OR proof->>'target_observation_id' IS DISTINCT FROM p_target::text
    OR proof->>'target_receipt_sha256' IS DISTINCT FROM p_receipt OR proof->>'target_claim_sha256' IS DISTINCT FROM g.target_claim_sha256
    OR proof->>'source_system' IS DISTINCT FROM g.source_system OR proof->>'source_ref' IS DISTINCT FROM g.source_ref
    OR proof->'read_only' IS DISTINCT FROM 'true'::jsonb OR proof->'source_read_authorized' IS DISTINCT FROM 'true'::jsonb
    OR proof->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
    OR octet_length(proof::text)>4096
    OR coalesce(proof->>'source_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$'
    OR proof->>'source_receipt_sha256'=p_receipt
    OR proof->>'source_receipt_sha256'=before_row.verifier_readback->>'source_receipt_sha256'
    OR coalesce(proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
   THEN RETURN NULL; END IF;
  IF EXISTS(
   WITH RECURSIVE earlier(allowance_id,previous_id,result) AS (
    SELECT prior.allowance_id,prior.previous_check_allowance_id,prior.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 prior
     WHERE prior.allowance_id=j.previous_check_allowance_id
    UNION
    SELECT prior.allowance_id,prior.previous_check_allowance_id,prior.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 prior JOIN earlier e ON prior.allowance_id=e.previous_id
   )
   SELECT 1 FROM earlier WHERE result->>'source_receipt_sha256'=proof->>'source_receipt_sha256'
  ) THEN
   -- Preserve what was reported, including a contradiction, but do not
   -- count the same source receipt as new independent evidence.
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_UNRESOLVED','execution_authorized',false,
    'source_assessment_reason','SOURCE_RECEIPT_REUSED','reported_outcome_check',proof->>'outcome_check',
    'source_ref',g.source_ref,'source_receipt_sha256',proof->>'source_receipt_sha256','verified_at',proof->>'verified_at',
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RESULT_RECORDED','result',out);
  END IF;
  evidence_origin:=reality_internal.read_verifier_evidence_origin_v1(
   p_owner,p_target,c.source_scope_revision,c.grant_activated_at,proof->>'source_receipt_sha256',stamp);
  IF evidence_origin IS NOT NULL THEN
   WITH RECURSIVE earlier(allowance_id,previous_id,result) AS (
    SELECT x.allowance_id,x.previous_check_allowance_id,x.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 x WHERE x.allowance_id=j.previous_check_allowance_id
    UNION
    SELECT x.allowance_id,x.previous_check_allowance_id,x.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 x JOIN earlier e ON x.allowance_id=e.previous_id
   ), considered(receipt) AS (
    SELECT p_receipt UNION SELECT before_row.verifier_readback->>'source_receipt_sha256'
    UNION SELECT result->>'source_receipt_sha256' FROM earlier
   )
   SELECT EXISTS(SELECT 1 FROM considered WHERE receipt IS NOT NULL AND
    reality_internal.read_verifier_evidence_origin_v1(
     p_owner,p_target,c.source_scope_revision,c.grant_activated_at,receipt,stamp)=evidence_origin)
   INTO common_origin;
  END IF;
  IF common_origin IS TRUE THEN
   -- A different receipt and a different provider do not constitute another
   -- source when the independently recorded ancestry converges.
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_UNRESOLVED','execution_authorized',false,
    'source_assessment_reason','SOURCE_COMMON_ORIGIN','evidence_origin_status','COMMON_RECORDED_ORIGIN',
    'origin_receipt_sha256',evidence_origin,'reported_outcome_check',proof->>'outcome_check',
    'source_ref',g.source_ref,'source_receipt_sha256',proof->>'source_receipt_sha256','verified_at',proof->>'verified_at',
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RESULT_RECORDED','result',out);
  END IF;
  IF proof->>'outcome_check'=prior_check THEN
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_VERDICT_UNCHANGED',
    'evidence_origin_status','INDEPENDENCE_NOT_ESTABLISHED',
    'source_receipt_sha256',proof->>'source_receipt_sha256','verified_at',proof->>'verified_at','execution_authorized',false,
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_SAME_VERDICT','result',out);
  END IF;
  out:=reality_internal.isolate_verifier_correction_v1(p_grant,p_owner,p_target,p_receipt,'record',p_payload->'operation');
  IF out IS NULL THEN RETURN NULL; END IF;
  UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=jsonb_build_object(
   'status','EXTERNAL_OUTCOME_VERIFICATION_RECORDED','receipt_sha256',out->>'receipt_sha256',
   'verification_id',out->>'verification_id','execution_authorized',false) WHERE allowance_id=j.allowance_id;
  RETURN out;
 ELSE
  RETURN reality_internal.isolate_verifier_correction_v1(
   p_grant,p_owner,p_target,p_receipt,substring(p_phase from 10),p_payload->'operation');
 END IF;
 UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
 RETURN out;
END $adaptive$;
REVOKE ALL ON FUNCTION reality_internal.isolate_adaptive_verifier_check_v1(uuid,uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record','dispatch','ack',
    'forecast_recheck_ready','adaptive_admit','adaptive_target','adaptive_allowance','adaptive_replay','adaptive_record','adaptive_unresolved','adaptive_followup')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF starts_with(p_phase,'adaptive_') THEN
  RETURN reality_internal.isolate_adaptive_verifier_check_v1(
   binding.source_grant_id,p_owner,p_target,p_receipt,p_phase,p_payload);
 END IF;
 IF p_phase NOT IN ('dispatch','ack') AND EXISTS(
   SELECT 1 FROM reality_internal.external_verifier_recheck_judgment_v1 j WHERE j.check_source_grant_id=binding.source_grant_id
 ) THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.external_outcome_source_allowance_v1 g
  WHERE g.source_grant_id=binding.source_grant_id AND g.revalidation_of_receipt_sha256 IS NOT NULL)
 THEN RETURN reality_internal.isolate_verifier_correction_v1(
  binding.source_grant_id,p_owner,p_target,p_receipt,p_phase,p_payload); END IF;
 IF p_phase IN ('dispatch','ack') THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
 ELSIF p_phase='forecast_recheck_ready' AND a->>'source_system'='github-actions'
  AND p_payload=jsonb_build_object('receipt_sha256',p_payload->>'receipt_sha256')
  AND coalesce(p_payload->>'receipt_sha256','')~'^sha256:[a-f0-9]{64}$' THEN
  RETURN reality_internal.read_ppf_forecast_recheck_delivery_v1(p_owner,p_target,p_payload->>'receipt_sha256');
 ELSIF p_phase='replay' AND p_payload=a THEN
  RETURN reality_internal.read_external_outcome_verifier_replay_v1(p_owner,p_target,p_receipt,a);
 ELSIF p_phase='record' AND p_payload->'allowance'=a
  AND p_payload->'proof'->>'target_receipt_sha256'=p_receipt THEN
  RETURN reality_internal.record_external_outcome_under_allowance_v1(p_owner,p_target,p_payload->'proof',a);
 END IF;
 RETURN NULL;
END $host$;
REVOKE ALL ON FUNCTION public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb)
 TO service_role;

-- Permit a hosted consumer to read/reason over one already persisted Reality
-- release observation. No INSERT/UPDATE grant is added for any caller.
ALTER TABLE reality_internal.external_observation_source_scope_v1
 ADD COLUMN IF NOT EXISTS release_delivery_capability_sha256 text CHECK(
  release_delivery_capability_sha256 IS NULL OR
  (source_system='reality-release' AND release_delivery_capability_sha256 ~ '^sha256:[0-9a-f]{64}$'));

CREATE UNIQUE INDEX IF NOT EXISTS external_observation_release_delivery_capability_v1
 ON reality_internal.external_observation_source_scope_v1(release_delivery_capability_sha256)
 WHERE release_delivery_capability_sha256 IS NOT NULL;

-- Exact, opted-in delivery for already admitted non-release business observations.
-- Calendar retains its separate watch and credential. No public enrollment.
ALTER TABLE reality_internal.external_observation_source_scope_v1
 ADD COLUMN IF NOT EXISTS business_delivery_capability_sha256 text CHECK(
  business_delivery_capability_sha256 IS NULL OR
  (source_system NOT IN ('reality-release','google-calendar')
   AND business_delivery_capability_sha256 ~ '^sha256:[0-9a-f]{64}$'));
CREATE UNIQUE INDEX IF NOT EXISTS external_observation_business_delivery_capability_v1
 ON reality_internal.external_observation_source_scope_v1(business_delivery_capability_sha256)
 WHERE business_delivery_capability_sha256 IS NOT NULL;

-- Historical RPC name retained for in-service release configurations.
CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid; correction boolean; bound record; recheck boolean; ready jsonb;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record','recheck_ready','recheck_claim','recheck_read','recheck_record','recheck_check_ready','standing_recover')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR coalesce(p_payload->>'kind','') NOT IN ('EXTERNAL_BUSINESS_OBSERVATION','VERIFIED_VERDICT_CORRECTION','VERIFIER_RECHECK_CANDIDATE')
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 correction:=p_payload->>'kind'='VERIFIED_VERDICT_CORRECTION';
 recheck:=p_payload->>'kind'='VERIFIER_RECHECK_CANDIDATE';
 IF (p_phase='recheck_ready' AND p_payload->>'kind'<>'EXTERNAL_BUSINESS_OBSERVATION')
  OR ((p_phase IN ('recheck_claim','recheck_read','recheck_record','recheck_check_ready')) IS DISTINCT FROM recheck)
  OR (recheck AND (coalesce(p_payload->>'verdict_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$'
   OR (p_payload - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256','verdict_receipt_sha256',
     'lease_id','result'])<>'{}'::jsonb
   OR (p_phase='recheck_claim' AND (p_payload?'lease_id' OR p_payload?'result'))
   OR (p_phase IN ('recheck_read','recheck_record') AND coalesce(p_payload->>'lease_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$')
   OR (p_phase='recheck_read' AND p_payload?'result')))
 THEN RETURN NULL; END IF;
 IF correction AND coalesce(p_payload->>'affected_event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(CASE WHEN correction THEN p_payload->>'affected_event_id' ELSE p_payload->>'event_id' END)::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 SELECT s.scope_id,s.owner_id,s.grant_activated_at INTO bound FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event
  AND starts_with(s.source_ref,'provider:'||s.source_system||':')
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND (correction OR s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256')
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND (CASE WHEN s.source_system='reality-release' THEN s.release_delivery_capability_sha256
            ELSE s.business_delivery_capability_sha256 END)
       ='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_phase IN ('standing_recover') THEN
  IF p_payload->>'kind'<>'EXTERNAL_BUSINESS_OBSERVATION'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 e
    WHERE e.event_id=sought_event AND e.owner_id=bound.owner_id
     AND e.source_provider NOT IN ('reality-release','google-calendar')
     AND e.source_ref=p_payload->>'source_ref'
     AND e.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256')
   OR (p_payload - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256',
      'claim_id','intent_id','evidence_fingerprint'])<>'{}'::jsonb
   OR (p_phase='standing_recover' AND
    (p_payload ?| ARRAY['claim_id','intent_id','evidence_fingerprint']))
  THEN RETURN NULL; END IF;
  RETURN reality_internal.exact_standing_business_parent_v1(p_phase,bound.owner_id,sought_event,
   p_payload->>'evidence_receipt_sha256',p_scope_revision,p_payload);
 END IF;
 IF p_phase='recheck_ready' THEN
  SELECT coalesce(jsonb_agg(x.verdict_receipt_sha256 ORDER BY x.verdict_receipt_sha256),'[]'::jsonb)
  INTO ready FROM (
    SELECT c.verdict_receipt_sha256 FROM reality_internal.external_verifier_recheck_candidate_v1 c
    JOIN reality_internal.external_verifier_recheck_judgment_v1 j
     ON j.trigger_event_id=c.trigger_event_id AND j.verdict_receipt_sha256=c.verdict_receipt_sha256
    JOIN reality_internal.external_outcome_source_allowance_v1 a ON a.source_grant_id=j.check_source_grant_id
    JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=c.owner_id AND g.enabled
      AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.activated_at=bound.grant_activated_at
    WHERE c.trigger_event_id=sought_event AND c.owner_id=bound.owner_id AND c.source_scope_id=bound.scope_id
     AND c.source_scope_revision=p_scope_revision AND c.grant_activated_at=bound.grant_activated_at
     AND c.new_evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
     AND j.lease_id IS NULL AND j.revoked_at IS NULL AND j.previous_check_allowance_id IS NULL
     AND j.check_cost_units<=j.read_budget_units
     AND a.owner_id=bound.owner_id AND ((j.mechanism_check_kind IS NULL AND a.target_observation_id=c.previous_event_id
     AND a.revalidation_of_receipt_sha256=c.verdict_receipt_sha256)
      OR reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL) AND a.revoked_at IS NULL
     AND least(j.expires_at,j.useful_until,a.expires_at,g.expires_at)
       >clock_timestamp()+j.check_duration_ms*interval '1 millisecond'
    ORDER BY c.verdict_receipt_sha256 LIMIT 16
  ) x;
  RETURN jsonb_build_object('status','VERIFIER_RECHECK_DELIVERIES_READY','verdict_receipts',ready,'execution_authorized',false);
 END IF;
 IF p_phase='recheck_check_ready' THEN
  RETURN (SELECT jsonb_build_object('status','VERIFIER_ADAPTIVE_CHECK_READY','execution_authorized',false,'notice',
    jsonb_build_object('kind','VERIFIER_ADAPTIVE_EXACT_CHECK','owner_id',c.owner_id,
     'trigger_event_id',c.trigger_event_id,'target_observation_id',g.target_observation_id,
     'target_receipt_sha256',g.target_receipt_sha256,'verdict_receipt_sha256',c.verdict_receipt_sha256))
   FROM reality_internal.external_verifier_recheck_candidate_v1 c
   JOIN reality_internal.external_verifier_recheck_judgment_v1 j
    ON j.trigger_event_id=c.trigger_event_id AND j.verdict_receipt_sha256=c.verdict_receipt_sha256
   JOIN reality_internal.external_outcome_source_allowance_v1 g ON g.source_grant_id=j.check_source_grant_id
   WHERE c.trigger_event_id=sought_event AND c.owner_id=bound.owner_id AND c.source_scope_id=bound.scope_id
    AND c.source_scope_revision=p_scope_revision AND c.grant_activated_at=bound.grant_activated_at
    AND c.verdict_receipt_sha256=p_payload->>'verdict_receipt_sha256'
    AND c.new_evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
    AND j.check_lease_id IS NULL AND j.receipt->>'status'='RECHECK_RECOMMENDED'
    AND (j.previous_check_allowance_id IS NULL OR reality_internal.read_verifier_followup_basis_v1(j.allowance_id) IS NOT NULL)
    AND j.revoked_at IS NULL AND g.revoked_at IS NULL AND g.owner_id=c.owner_id
    AND ((j.mechanism_check_kind IS NULL AND g.target_observation_id=c.previous_event_id
      AND g.revalidation_of_receipt_sha256=c.verdict_receipt_sha256) OR
     (j.receipt#>>'{dependency_hypothesis,kind}'=j.mechanism_check_kind
      AND reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL))
    AND EXISTS(SELECT 1 FROM reality_internal.owner_routine_delegations_v1 own
      WHERE own.owner_id=c.owner_id AND own.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND own.enabled
       AND own.activated_at=c.grant_activated_at AND own.expires_at>clock_timestamp())
    AND least(j.expires_at,j.useful_until,g.expires_at)>clock_timestamp());
 END IF;
 IF recheck THEN
  RETURN reality_internal.external_verifier_recheck_judgment_v1(
   substring(p_phase from 9),bound.owner_id,sought_event,p_payload->>'verdict_receipt_sha256',
   (p_payload->>'lease_id')::uuid,p_payload->'result');
 END IF;
 IF correction THEN RETURN reality_internal.external_universe_verdict_wake_v1(
  bound.owner_id,bound.scope_id,p_scope_revision,p_phase,p_payload); END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;

-- Append-only expectations and their exact independent outcome comparison.
-- Only the existing private Ledger can use this seam; no public endpoint,
-- no new source permission, and no model eligibility or execution decision.
CREATE TABLE IF NOT EXISTS reality_internal.ppf_exact_forecast_v1(
 forecast_id uuid PRIMARY KEY,
 owner_id uuid NOT NULL,
 target_event_id uuid NOT NULL REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 target_receipt_sha256 text NOT NULL,
 target_claim_sha256 text NOT NULL,
 source_grant_id uuid NOT NULL REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id),
 scope_revision text NOT NULL,
 grant_activated_at timestamptz NOT NULL,
 previous_forecast_id uuid UNIQUE REFERENCES reality_internal.ppf_exact_forecast_v1(forecast_id),
 issued_at timestamptz NOT NULL,
 evidence_known_as_of timestamptz NOT NULL CHECK(evidence_known_as_of<=issued_at),
 expected_from timestamptz NOT NULL CHECK(expected_from>issued_at),
 expected_by timestamptz NOT NULL CHECK(expected_by>=expected_from),
 success_probability numeric NOT NULL CHECK(success_probability BETWEEN 0 AND 1),
 basis jsonb NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS ppf_exact_forecast_initial_v1 ON reality_internal.ppf_exact_forecast_v1(source_grant_id)
 WHERE previous_forecast_id IS NULL;
ALTER TABLE reality_internal.ppf_exact_forecast_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.ppf_exact_forecast_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE TABLE IF NOT EXISTS reality_internal.ppf_exact_forecast_evaluation_v1(
 forecast_id uuid PRIMARY KEY REFERENCES reality_internal.ppf_exact_forecast_v1(forecast_id),
 outcome_receipt_sha256 text NOT NULL,
 evaluation jsonb NOT NULL
);
ALTER TABLE reality_internal.ppf_exact_forecast_evaluation_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.ppf_exact_forecast_evaluation_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.record_ppf_exact_forecast_v1(
 p_id uuid,p_previous uuid,p_owner uuid,p_event uuid,p_receipt text,
 p_from timestamptz,p_by timestamptz,p_probability numeric,p_basis jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $forecast$
DECLARE a jsonb; w record; stamp timestamptz; saved reality_internal.ppf_exact_forecast_v1%rowtype; grant_id uuid;
BEGIN
 IF p_id IS NULL OR p_owner IS NULL OR p_event IS NULL OR p_id IS NOT DISTINCT FROM p_previous
  OR p_from IS NULL OR p_by IS NULL OR NOT isfinite(p_from) OR NOT isfinite(p_by) OR p_by<p_from
  OR p_probability IS NULL OR p_probability NOT BETWEEN 0 AND 1
  OR jsonb_typeof(p_basis) IS DISTINCT FROM 'object' OR octet_length(p_basis::text)>4096
  OR (p_basis-ARRAY['rationale','causal_assumptions','reconsider_when','decision_before','decision_value',
     'advisory_receipt_sha256','snapshot_sha256'])<>'{}'::jsonb
  OR jsonb_typeof(p_basis->'rationale') IS DISTINCT FROM 'string'
  OR jsonb_typeof(p_basis->'causal_assumptions') IS DISTINCT FROM 'array'
  OR jsonb_typeof(p_basis->'reconsider_when') IS DISTINCT FROM 'array'
 THEN RETURN NULL; END IF;
 IF length(btrim(p_basis->>'rationale')) NOT BETWEEN 1 AND 800
  OR jsonb_array_length(p_basis->'causal_assumptions')>8 OR jsonb_array_length(p_basis->'reconsider_when')>8
  OR EXISTS(SELECT 1 FROM jsonb_array_elements((p_basis->'causal_assumptions')||(p_basis->'reconsider_when')) item
   WHERE jsonb_typeof(item)<>'string' OR length(btrim(item#>>'{}')) NOT BETWEEN 1 AND 280)
 THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(p_event,p_owner,p_receipt);
 IF NOT FOUND THEN RETURN NULL; END IF;
 PERFORM 1 FROM reality_internal.owner_routine_delegations_v1
 WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
  AND activated_at=w.grant_activated_at AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_event,p_receipt);
 IF a IS NULL OR a->>'source_system' IS DISTINCT FROM 'github-actions' THEN RETURN NULL; END IF;
 grant_id:=(a->>'source_grant_id')::uuid;
 SELECT * INTO saved FROM reality_internal.ppf_exact_forecast_v1 WHERE forecast_id=p_id;
 IF FOUND THEN
  IF saved.owner_id=p_owner AND saved.target_event_id=p_event AND saved.target_receipt_sha256=p_receipt
   AND saved.source_grant_id=grant_id AND saved.scope_revision=w.scope_revision AND saved.grant_activated_at=w.grant_activated_at
   AND saved.previous_forecast_id IS NOT DISTINCT FROM p_previous AND saved.expected_from=p_from AND saved.expected_by=p_by
   AND saved.success_probability=p_probability AND saved.basis=p_basis
  THEN RETURN to_jsonb(saved); END IF;
  RETURN NULL;
 END IF;
 stamp:=clock_timestamp();
 IF p_from<=stamp OR EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 WHERE target_event_id=p_event)
  OR (p_previous IS NOT NULL AND NOT EXISTS(SELECT 1 FROM reality_internal.ppf_exact_forecast_v1 v
    WHERE v.forecast_id=p_previous AND v.owner_id=p_owner AND v.target_event_id=p_event
    AND v.target_receipt_sha256=p_receipt AND v.target_claim_sha256=a->>'target_claim_sha256'
    AND v.source_grant_id=grant_id AND v.scope_revision=w.scope_revision
    AND v.grant_activated_at=w.grant_activated_at AND v.issued_at<stamp))
 THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.ppf_exact_forecast_v1(forecast_id,owner_id,target_event_id,target_receipt_sha256,target_claim_sha256,
  source_grant_id,scope_revision,grant_activated_at,previous_forecast_id,issued_at,evidence_known_as_of,expected_from,
  expected_by,success_probability,basis)
 VALUES(p_id,p_owner,p_event,p_receipt,a->>'target_claim_sha256',grant_id,w.scope_revision,w.grant_activated_at,
  p_previous,stamp,stamp,p_from,p_by,p_probability,p_basis)
 ON CONFLICT DO NOTHING RETURNING * INTO saved;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN to_jsonb(saved);
END $forecast$;
REVOKE ALL ON FUNCTION reality_internal.record_ppf_exact_forecast_v1(
 uuid,uuid,uuid,uuid,text,timestamptz,timestamptz,numeric,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.evaluate_ppf_exact_forecast_from_verifier_v1()
 RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $score$
DECLARE v jsonb:=NEW.verifier_readback; at_event timestamptz; at_verify timestamptz; a jsonb; w record; success boolean;
BEGIN
 IF v->>'source_system' IS DISTINCT FROM 'github-actions' OR v->>'standing' IS DISTINCT FROM 'CURRENT_VERIFIED'
  OR coalesce(v->>'disposition','') NOT IN ('CONFIRMED','DISPROVEN') OR NOT (v?'actual_event_at') OR
  NOT EXISTS(SELECT 1 FROM reality_internal.ppf_exact_forecast_v1 WHERE target_event_id=NEW.target_event_id)
 THEN RETURN NEW; END IF;
 at_event:=(v->>'actual_event_at')::timestamptz;
 at_verify:=(v->>'verified_at')::timestamptz;
 IF at_event IS NULL OR at_event>at_verify OR at_verify>NEW.recorded_at THEN RETURN NEW; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(
  (v->>'owner_id')::uuid,NEW.target_event_id,v->>'target_receipt_sha256');
 IF a IS NULL OR a->>'source_ref' IS DISTINCT FROM v->>'source_ref'
  OR a->>'target_claim_sha256' IS DISTINCT FROM v->>'target_claim_sha256'
 THEN RETURN NEW; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(
  NEW.target_event_id,(v->>'owner_id')::uuid,v->>'target_receipt_sha256');
 IF NOT FOUND THEN RETURN NEW; END IF;
 success:=v->>'disposition'='CONFIRMED';
 INSERT INTO reality_internal.ppf_exact_forecast_evaluation_v1(forecast_id,outcome_receipt_sha256,evaluation)
 SELECT f.forecast_id,v->>'receipt_sha256',jsonb_build_object(
  'status',CASE WHEN f.issued_at<at_event THEN 'SCORED' ELSE 'ISSUED_AFTER_OR_AT_EVENT' END,
  'issued_at',f.issued_at,'actual_event_at',at_event,'verified_at',at_verify,'outcome_known_at',NEW.recorded_at,
  'actual_success',success,'completion_timing',CASE WHEN f.issued_at>=at_event THEN NULL
    WHEN at_event<f.expected_from THEN 'EARLY' WHEN at_event>f.expected_by THEN 'LATE' ELSE 'IN_WINDOW' END,
  'brier_loss',CASE WHEN f.issued_at<at_event THEN (f.success_probability-(success::int))*(f.success_probability-(success::int)) END,
  'causal_assumptions_verified',false,'non_occurrence_verified',false,'learning_established',false,'execution_authorized',false)
 FROM reality_internal.ppf_exact_forecast_v1 f WHERE f.target_event_id=NEW.target_event_id
  AND f.owner_id=(v->>'owner_id')::uuid AND f.target_receipt_sha256=v->>'target_receipt_sha256'
  AND f.target_claim_sha256=v->>'target_claim_sha256' AND f.source_grant_id=(a->>'source_grant_id')::uuid
  AND f.scope_revision=w.scope_revision AND f.grant_activated_at=w.grant_activated_at
 ON CONFLICT DO NOTHING;
 RETURN NEW;
END $score$;
REVOKE ALL ON FUNCTION reality_internal.evaluate_ppf_exact_forecast_from_verifier_v1() FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS ppf_exact_forecast_after_verified_outcome_v1 ON reality_internal.external_universe_verified_readback_v1;
CREATE TRIGGER ppf_exact_forecast_after_verified_outcome_v1
 AFTER INSERT ON reality_internal.external_universe_verified_readback_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.evaluate_ppf_exact_forecast_from_verifier_v1();

-- Current consumers may not reuse a score after the associated evidence
-- was revoked, withdrawn or corrected. Historical rows are not rewritten.
CREATE OR REPLACE FUNCTION reality_internal.read_current_ppf_forecast_evaluation_v1(
 p_owner uuid,p_forecast uuid
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $current_forecast$
 SELECT jsonb_build_object('forecast_id',f.forecast_id,'status',
  CASE WHEN q.evaluation IS NOT NULL THEN q.evaluation->>'status'
       WHEN v.target_event_id IS NOT NULL THEN 'OUTCOME_TIMING_NOT_ESTABLISHED'
       ELSE 'AWAITING_INDEPENDENT_OUTCOME' END,
  'evaluation',q.evaluation,'outcome_receipt_sha256',q.outcome_receipt_sha256,
  'execution_authorized',false,'learning_established',false)
 FROM reality_internal.ppf_exact_forecast_v1 f
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
  f.target_event_id,f.owner_id,f.target_receipt_sha256) w ON true
 JOIN LATERAL (SELECT reality_internal.read_exact_external_outcome_allowance_v1(
  f.owner_id,f.target_event_id,f.target_receipt_sha256) AS value) a ON true
 LEFT JOIN reality_internal.external_universe_verified_readback_v1 v ON v.target_event_id=f.target_event_id
 LEFT JOIN reality_internal.ppf_exact_forecast_evaluation_v1 q ON q.forecast_id=f.forecast_id
 WHERE f.owner_id=p_owner AND f.forecast_id=p_forecast
  AND w.scope_revision=f.scope_revision AND w.grant_activated_at=f.grant_activated_at
  AND a.value->>'source_grant_id'=f.source_grant_id::text AND a.value->>'target_claim_sha256'=f.target_claim_sha256
  AND (v.target_event_id IS NULL OR (v.verifier_readback->>'standing'='CURRENT_VERIFIED'
    AND v.verifier_readback->>'source_ref'=a.value->>'source_ref'
    AND (q.forecast_id IS NULL OR q.outcome_receipt_sha256=v.verifier_readback->>'receipt_sha256')
    AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 u
      WHERE u.owner_id=f.owner_id AND u.target_event_id=f.target_event_id
      AND u.prior_verifier_receipt_sha256=v.verifier_readback->>'receipt_sha256')));
$current_forecast$;
REVOKE ALL ON FUNCTION reality_internal.read_current_ppf_forecast_evaluation_v1(uuid,uuid)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_ppf_inquiry_forecast_offer_v1(
 p_owner uuid,p_event uuid,p_receipt text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $ppf_offer$
 SELECT jsonb_build_object('offer_ref','sha256:'||encode(sha256(convert_to(jsonb_build_array(
    e.event_id,e.evidence_receipt_sha256,s.scope_revision,s.grant_activated_at,a.value->>'source_grant_id',
    least(s.expires_at,(a.value->>'expires_at')::timestamptz),d.expires_at)::text,'UTF8')),'hex'),
   'evidence_id','evidence_1','outcome_claim',e.observation,
   'available_until',to_char(least(s.expires_at,(a.value->>'expires_at')::timestamptz,d.expires_at) AT TIME ZONE 'UTC',
    'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'execution_authorized',false)
 FROM reality_internal.external_business_observation_outbox_v1 e
 JOIN reality_internal.external_observation_source_scope_v1 s ON s.event_id=e.event_id
 JOIN reality_internal.owner_routine_delegations_v1 d ON d.owner_id=e.owner_id
  AND d.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND d.activated_at=s.grant_activated_at
 JOIN LATERAL (SELECT reality_internal.read_exact_external_outcome_allowance_v1(
  e.owner_id,e.event_id,e.evidence_receipt_sha256) AS value) a ON true
 WHERE e.owner_id=p_owner AND e.event_id=p_event AND e.evidence_receipt_sha256=p_receipt
  AND s.forecast_consideration_enabled AND s.revoked_at IS NULL AND d.enabled
  AND a.value->>'source_system'='github-actions' AND d.expires_at>clock_timestamp()
  AND NOT EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 v WHERE v.target_event_id=e.event_id)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.ppf_exact_forecast_v1 v WHERE v.target_event_id=e.event_id);
$ppf_offer$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_inquiry_forecast_offer_v1(uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;


-- Read only the latest score eligible as of this existing signed candidate.
-- It is context for prioritizing an authorized check, not a new wake,
-- an independently established cause, or a transferable lesson.
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_recheck_forecast_context_v1(
 p_owner uuid,p_target uuid,p_verdict text,p_as_of timestamptz
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $forecast_review$
 SELECT jsonb_build_object('verification_ref',q.outcome_receipt_sha256,'expected_from',f.expected_from,
  'expected_by',f.expected_by,'success_probability',f.success_probability,
  'actual_event_at',q.evaluation->'actual_event_at','actual_success',q.evaluation->'actual_success',
  'outcome_known_at',q.evaluation->'outcome_known_at','timing',q.evaluation->>'completion_timing',
  'decision_value_hypothesis',f.basis->>'decision_value','decision_before',f.basis->'decision_before',
  'causal_assumptions',f.basis->'causal_assumptions','causal_assumptions_verified',false,'execution_authorized',false)
 FROM reality_internal.ppf_exact_forecast_v1 f
 JOIN reality_internal.ppf_exact_forecast_evaluation_v1 q ON q.forecast_id=f.forecast_id
 WHERE f.owner_id=p_owner AND f.target_event_id=p_target AND q.outcome_receipt_sha256=p_verdict
  AND q.evaluation->>'status'='SCORED' AND (q.evaluation->>'outcome_known_at')::timestamptz<=p_as_of
  AND reality_internal.read_current_ppf_forecast_evaluation_v1(p_owner,f.forecast_id)->>'status'='SCORED'
 ORDER BY f.issued_at DESC,f.forecast_id LIMIT 1;
$forecast_review$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_recheck_forecast_context_v1(uuid,uuid,text,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;

-- A scored forecast can wake an already admitted investigation even if its
-- earlier observation-delivery notification was lost. Existing judgment and
-- follow-up source permissions remain separate. Neither the score nor a
-- repeat delivery creates an investigation allowance, reads a provider, or
-- establishes a cause or a lesson.
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_forecast_recheck_delivery_v1(
 p_owner uuid,p_target uuid,p_verdict text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $forecast_delivery$
 SELECT CASE WHEN count(*)=1 THEN (jsonb_agg(batch.offer)->0) END
 FROM (
 SELECT jsonb_build_object('status','VERIFIER_FOLLOWUP_READY','execution_authorized',false,'notice',
  jsonb_build_object('kind','VERIFIER_RECHECK_CANDIDATE','owner_id',p_owner,'event_id',c.trigger_event_id,
   'source_ref',src.source_ref,'evidence_receipt_sha256',c.new_evidence_receipt_sha256,
   'verdict_receipt_sha256',c.verdict_receipt_sha256)) AS offer
 FROM reality_internal.external_verifier_recheck_candidate_v1 c
 JOIN reality_internal.external_verifier_recheck_judgment_v1 j
  ON j.trigger_event_id=c.trigger_event_id AND j.verdict_receipt_sha256=c.verdict_receipt_sha256
 JOIN reality_internal.external_observation_source_scope_v1 src ON src.event_id=c.trigger_event_id
  AND src.owner_id=c.owner_id AND src.scope_id=c.source_scope_id AND src.scope_revision=c.source_scope_revision
  AND src.grant_activated_at=c.grant_activated_at AND src.evidence_receipt_sha256=c.new_evidence_receipt_sha256
 JOIN reality_internal.external_outcome_source_allowance_v1 check_grant
  ON check_grant.source_grant_id=j.check_source_grant_id AND check_grant.owner_id=c.owner_id
 JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=c.owner_id
  AND g.enabled AND g.activated_at=c.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
 WHERE c.owner_id=p_owner AND c.previous_event_id=p_target AND c.verdict_receipt_sha256=p_verdict
  AND c.known_at<=clock_timestamp() AND src.revoked_at IS NULL
  AND (src.release_delivery_capability_sha256 IS NOT NULL OR src.business_delivery_capability_sha256 IS NOT NULL)
  AND j.lease_id IS NULL AND j.revoked_at IS NULL AND j.previous_check_allowance_id IS NULL
  AND j.check_cost_units<=j.read_budget_units AND check_grant.revoked_at IS NULL
  AND least(j.expires_at,j.useful_until,src.expires_at,check_grant.expires_at,g.expires_at)
   >clock_timestamp()+j.check_duration_ms*interval '1 millisecond'
  AND ((j.mechanism_check_kind IS NULL AND check_grant.target_observation_id=c.previous_event_id
   AND check_grant.revalidation_of_receipt_sha256=c.verdict_receipt_sha256)
   OR reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL)
  AND reality_internal.read_ppf_recheck_forecast_context_v1(p_owner,p_target,p_verdict,clock_timestamp()) IS NOT NULL
 LIMIT 2 FOR SHARE OF c,j,src,check_grant,g NOWAIT
 ) batch;
$forecast_delivery$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_forecast_recheck_delivery_v1(uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;

ALTER TABLE reality_internal.external_observation_source_scope_v1
 ADD COLUMN IF NOT EXISTS standing_capability_claim_id uuid,
 ADD COLUMN IF NOT EXISTS standing_capability_evidence_fingerprint text;
DO $standing_pair$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_constraint
  WHERE conrelid='reality_internal.external_observation_source_scope_v1'::regclass
   AND conname='external_observation_standing_exact_pair_v1') THEN
  ALTER TABLE reality_internal.external_observation_source_scope_v1
   ADD CONSTRAINT external_observation_standing_exact_pair_v1 CHECK (
    (standing_capability_claim_id IS NULL AND standing_capability_evidence_fingerprint IS NULL)
    OR (standing_capability_claim_id IS NOT NULL AND standing_capability_evidence_fingerprint IS NOT NULL
     AND standing_capability_evidence_fingerprint ~ '^[a-f0-9]{64}$'));
 END IF;
END $standing_pair$;

    AND p#>>'{advisory_signal,output_transformation}' ~ '^tr:[0-9a-f]{32},'sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 -- The proposal is separate from the advisory and cannot change its authority.
 IF p?'forecast_proposal' THEN
  proposed_forecast:=p->'forecast_proposal';
  IF offer IS NULL OR jsonb_typeof(proposed_forecast) IS DISTINCT FROM 'object'
   OR octet_length(proposed_forecast::text)>4096
   OR (proposed_forecast-ARRAY['offer_ref','success_probability','expected_from','expected_by','decision_before',
      'decision_value','rationale','causal_assumptions','reconsider_when'])<>'{}'::jsonb
   OR proposed_forecast->>'offer_ref' IS DISTINCT FROM offer->>'offer_ref'
   OR jsonb_typeof(proposed_forecast->'success_probability') IS DISTINCT FROM 'number'
   OR jsonb_typeof(proposed_forecast->'decision_value') IS DISTINCT FROM 'string'
   OR length(btrim(proposed_forecast->>'decision_value')) NOT BETWEEN 1 AND 280
   OR NOT (coalesce(decision->'evidence_ids','[]'::jsonb)?'evidence_1')
   OR EXISTS(SELECT 1 FROM unnest(ARRAY['expected_from','expected_by','decision_before']) AS k
      WHERE coalesce(proposed_forecast->>k,'') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$')
  THEN RETURN NULL; END IF;
  BEGIN
   decision_before:=(proposed_forecast->>'decision_before')::timestamptz;
   forecast_from:=(proposed_forecast->>'expected_from')::timestamptz;
   forecast_by:=(proposed_forecast->>'expected_by')::timestamptz;
  EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
  IF decision_before<=clock_timestamp() OR decision_before>forecast_from OR forecast_by>(offer->>'available_until')::timestamptz
  THEN RETURN NULL; END IF;
  saved_forecast:=reality_internal.record_ppf_exact_forecast_v1(review.claim_id,NULL,anchor.owner_id,id,
   anchor.evidence_receipt_sha256,forecast_from,forecast_by,(proposed_forecast->>'success_probability')::numeric,
   (proposed_forecast-ARRAY['offer_ref','success_probability','expected_from','expected_by'])||
   jsonb_build_object('advisory_receipt_sha256',receipt,'snapshot_sha256',fingerprint));
  IF saved_forecast IS NULL THEN RETURN NULL; END IF;
  common:=common||jsonb_build_object('forecast_id',saved_forecast->'forecast_id');
 END IF;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common,
  basis_verifier_receipts=reality_internal.ppf_inquiry_basis_verifier_receipts_v1(experiences,prior)
 WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;


-- One independent correction, one affected decision, one bounded new inquiry.
-- A delivery carries an identity only. It cannot request a source read or authorize work.
ALTER TABLE reality_internal.external_universe_verdict_reconsideration_v1
 ADD COLUMN IF NOT EXISTS wake_id uuid NOT NULL DEFAULT pg_catalog.gen_random_uuid(),
 ADD COLUMN IF NOT EXISTS claim_id uuid,
 ADD COLUMN IF NOT EXISTS claim_until timestamptz,
 ADD COLUMN IF NOT EXISTS receipt jsonb;
CREATE UNIQUE INDEX IF NOT EXISTS external_universe_verdict_wake_id_v1
 ON reality_internal.external_universe_verdict_reconsideration_v1(wake_id);

CREATE OR REPLACE FUNCTION reality_internal.external_universe_verdict_wake_v1(
 p_owner uuid,p_channel uuid,p_revision text,p_phase text,p jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $wake$
DECLARE pending reality_internal.external_universe_verdict_reconsideration_v1%rowtype;
 c reality_internal.external_outcome_verdict_correction_v1%rowtype;
 original reality_internal.external_business_observation_outbox_v1%rowtype;
 previous reality_internal.external_universe_inquiry_v1%rowtype;
 w record; target record; delegated record; allowed record; stamp timestamptz;
 base jsonb; observed jsonb; advisory jsonb; answer jsonb; raw text; claim uuid;
BEGIN
 IF coalesce(p_phase,'') NOT IN ('claim','read','record') OR jsonb_typeof(p) IS DISTINCT FROM 'object'
  OR p->>'kind' IS DISTINCT FROM 'VERIFIED_VERDICT_CORRECTION' OR p->>'owner_id' IS DISTINCT FROM p_owner::text
  OR coalesce(p->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 SELECT * INTO pending FROM reality_internal.external_universe_verdict_reconsideration_v1 WHERE wake_id=(p->>'event_id')::uuid;
 IF NOT FOUND OR pending.source_scope_id IS DISTINCT FROM p_channel
  OR pending.source_scope_revision IS DISTINCT FROM p_revision
  OR (p ? 'affected_event_id' AND p->>'affected_event_id' IS DISTINCT FROM pending.decision_event_id::text)
 THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.external_outcome_verdict_correction_v1 WHERE correction_id=pending.correction_id;
 IF NOT FOUND OR c.owner_id IS DISTINCT FROM p_owner OR c.receipt_sha256 IS DISTINCT FROM p->>'evidence_receipt_sha256' THEN RETURN NULL; END IF;
 SELECT * INTO original FROM reality_internal.external_business_observation_outbox_v1 WHERE event_id=pending.decision_event_id;
 IF NOT FOUND OR original.owner_id IS DISTINCT FROM p_owner OR original.source_ref IS DISTINCT FROM p->>'source_ref' THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(
   original.event_id,p_owner,original.evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO target FROM reality_internal.read_external_observation_source_scope_v1(
   c.target_event_id,p_owner,c.proof->>'target_receipt_sha256');
 IF NOT FOUND OR w.scope_id IS DISTINCT FROM p_channel OR target.scope_id IS DISTINCT FROM p_channel
  OR w.scope_revision IS DISTINCT FROM p_revision OR target.scope_revision IS DISTINCT FROM p_revision
  OR w.grant_activated_at IS DISTINCT FROM pending.grant_activated_at
  OR target.grant_activated_at IS DISTINCT FROM pending.grant_activated_at THEN RETURN NULL; END IF;
 SELECT * INTO delegated FROM reality_internal.owner_routine_delegations_v1
 WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
  AND activated_at=pending.grant_activated_at AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO allowed FROM reality_internal.external_outcome_source_allowance_v1
 WHERE source_grant_id=c.source_grant_id AND owner_id=p_owner AND revoked_at IS NULL FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 superseding
    WHERE superseding.target_event_id=c.target_event_id AND superseding.prior_verifier_receipt_sha256=c.receipt_sha256)
  OR NOT EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 root
    WHERE root.target_event_id=c.target_event_id AND root.verifier_readback->>'standing'='CURRENT_VERIFIED')
 THEN RETURN NULL; END IF;
 SELECT * INTO previous FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=original.event_id;
 IF NOT FOUND OR previous.receipt->>'decision_receipt_sha256' IS DISTINCT FROM pending.decision_receipt_sha256
  OR previous.receipt->>'owner_id' IS DISTINCT FROM p_owner::text
  OR previous.receipt->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED' THEN RETURN NULL; END IF;
 SELECT * INTO pending FROM reality_internal.external_universe_verdict_reconsideration_v1
 WHERE correction_id=c.correction_id AND decision_event_id=original.event_id FOR UPDATE;
 stamp:=clock_timestamp();
 IF least(w.expires_at,target.expires_at,delegated.expires_at,allowed.expires_at)<=stamp THEN RETURN NULL; END IF;
 base:=jsonb_build_object('event_id',pending.wake_id,'owner_id',p_owner,'kind','VERIFIED_VERDICT_CORRECTION',
  'source_ref',original.source_ref,'evidence_receipt_sha256',c.receipt_sha256,
  'read_only',true,'installation_authorized',false,'execution_authorized',false,
  'external_actions_authorized',false,'production_changed',false);
 IF p_phase='claim' THEN
  IF pending.receipt IS NOT NULL THEN RETURN pending.receipt; END IF;
  IF pending.claim_until>stamp THEN RETURN base||jsonb_build_object('status','UNIVERSE_EXTERNAL_INQUIRY_BUSY'); END IF;
  -- An interrupted model attempt is not safe to repeat without new authority.
  IF pending.claim_id IS NOT NULL THEN RETURN NULL; END IF;
  UPDATE reality_internal.owner_routine_delegations_v1 SET
   daily_reserved=(CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)+1,
   daily_date=current_date,last_reserved_at=stamp,updated_at=stamp
  WHERE owner_id=p_owner AND enabled AND activated_at=delegated.activated_at AND expires_at>stamp
   AND (CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)<max_daily_inquiries;
  IF NOT FOUND THEN RETURN NULL; END IF;
  claim:=pg_catalog.gen_random_uuid();
  UPDATE reality_internal.external_universe_verdict_reconsideration_v1 SET claim_id=claim,claim_until=stamp+interval '2 minutes'
   WHERE wake_id=pending.wake_id;
  RETURN base||jsonb_build_object('status','UNIVERSE_EVIDENCE_WAKE_LEASED','claim_id',claim,
   'scope','EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1','model_inquiry_authorized',true,'follow_up_model_reserved',false);
 END IF;
 IF pending.receipt IS NOT NULL OR pending.claim_id IS NULL OR pending.claim_until<=stamp
  OR p->>'claim_id' IS DISTINCT FROM pending.claim_id::text THEN RETURN NULL; END IF;
 IF p_phase='read' THEN
  SELECT jsonb_build_object('owner_id',p_owner,'source_ref',original.source_ref,
    'observation_receipt_sha256',c.receipt_sha256,'evidence_basis_sha256',c.proof->>'target_claim_sha256',
    'source_read_authorized',true,'known_at',c.known_at,
    'verdict_correction',jsonb_build_object('kind','INDEPENDENT_VERDICT_CORRECTION',
     'correction_receipt_sha256',c.receipt_sha256,'superseded_receipt_sha256',c.prior_verifier_receipt_sha256,
     'affected_decision_receipt_sha256',pending.decision_receipt_sha256,'known_at',c.known_at,
     'verified_at',c.proof->>'verified_at','exact_claim',o.observation,
     'disposition',CASE c.proof->>'outcome_check' WHEN 'MATCH' THEN 'CONFIRMED' ELSE 'DISPROVEN' END))
  INTO observed FROM reality_internal.external_business_observation_outbox_v1 o WHERE event_id=c.target_event_id;
  advisory:=jsonb_build_object('owner_id',p_owner,'source_ref',original.source_ref,'read_only',true,
    'execution_authorized',false,'independently_verified',false,'anchor_receipt_sha256',original.evidence_receipt_sha256,
    'decision_receipt_sha256',pending.decision_receipt_sha256,'known_at',previous.receipt->>'recorded_at',
    'findings',previous.receipt#>'{decision,findings}');
  RETURN base||jsonb_build_object('status','UNIVERSE_EVIDENCE_WAKE_CURRENT','claim_id',pending.claim_id,
   'model_inquiry_authorized',true,'observations',jsonb_build_array(observed),'prior_findings',advisory);
 END IF;
 raw:=p->>'decision_text';
 IF p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM pending.decision_receipt_sha256
  OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$' OR coalesce(octet_length(raw),0) NOT BETWEEN 2 AND 10000
  OR 'sha256:'||encode(sha256(convert_to(raw,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 BEGIN answer:=raw::jsonb; EXCEPTION WHEN invalid_text_representation THEN RETURN NULL; END;
 IF jsonb_typeof(answer) IS DISTINCT FROM 'object' OR coalesce(answer->>'mode','') NOT IN ('suggest','defer')
  OR jsonb_typeof(answer->'evidence_ids') IS DISTINCT FROM 'array'
  OR NOT (answer->'evidence_ids' @> '["evidence_1"]') THEN RETURN NULL; END IF;
 base:=base||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',pending.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'prior_advisory_receipt_sha256',pending.decision_receipt_sha256,'decision',answer,
  'recorded_at',to_char(stamp AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'decision_receipt_sha256','sha256:'||encode(sha256(convert_to(jsonb_build_array(pending.wake_id,
    c.receipt_sha256,pending.decision_receipt_sha256,p->>'basis_sha256',p->>'decision_sha256')::text,'UTF8')),'hex'));
 UPDATE reality_internal.external_universe_verdict_reconsideration_v1 SET receipt=base WHERE wake_id=pending.wake_id;
 RETURN base;
END $wake$;
REVOKE ALL ON FUNCTION reality_internal.external_universe_verdict_wake_v1(uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

-- Exact installation binding for a hosted isolate. An administrator may
-- provision this independently of owner consent, but it cannot create or
-- extend a provider watch or an evidence-only delegation. No OAuth values
-- are stored here or returned by this RPC.
CREATE TABLE IF NOT EXISTS reality_internal.isolate_external_universe_delivery_v1(
 singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),
 capability_sha256 text NOT NULL CHECK(capability_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 owner_id uuid NOT NULL,
 channel_id uuid NOT NULL REFERENCES reality_internal.calendar_evidence_watch_v1(channel_id),
 channel_revision text NOT NULL CHECK(channel_revision ~ '^sha256:[0-9a-f]{64}$'),
 expires_at timestamptz NOT NULL
);
ALTER TABLE reality_internal.isolate_external_universe_delivery_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_external_universe_delivery_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_isolate_external_universe_delivery_v1(
 p_capability text,p_owner uuid,p_channel uuid,p_path text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $fn$
DECLARE scope reality_internal.isolate_external_universe_delivery_v1%rowtype;
 requested_event uuid;
BEGIN
 IF p_owner IS NULL OR p_channel IS NULL OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR pg_catalog.jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO scope FROM reality_internal.isolate_external_universe_delivery_v1
 WHERE singleton AND owner_id=p_owner AND channel_id=p_channel AND expires_at>pg_catalog.clock_timestamp()
  AND capability_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- Use the same lock order as delivery and inquiry; never validate one
 -- revision and then hand off to a replaced or revoked watch.
 PERFORM 1 FROM reality_internal.calendar_evidence_watch_v1 w
 WHERE w.channel_id=scope.channel_id AND w.owner_id=scope.owner_id
  AND w.channel_revision=scope.channel_revision AND w.revoked_at IS NULL FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_path='calendar' AND p_phase IN ('read','enqueue','lease','access','commit','dispatch','ack','cursor_expired') THEN
  RETURN reality_internal.calendar_evidence_delivery_v1(p_phase,p_channel,p_payload);
 END IF;
 IF p_path='universe' AND p_phase IN ('claim','read','record','fresh_reserve','fresh_current','fresh_access','fresh_commit')
  AND p_payload->>'owner_id'=p_owner::text
  AND coalesce(p_payload->>'event_id','') ~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' THEN
  IF p_payload->>'kind'='VERIFIED_VERDICT_CORRECTION' THEN
   RETURN reality_internal.external_universe_verdict_wake_v1(p_owner,p_channel,scope.channel_revision,p_phase,p_payload);
  END IF;
  requested_event:=(p_payload->>'event_id')::uuid;
  IF EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 o
    JOIN reality_internal.calendar_evidence_wake_v1 w ON w.wake_sha256=o.intake_wake_sha256
    WHERE o.event_id=requested_event AND o.owner_id=p_owner AND w.channel_id=scope.channel_id
     AND w.envelope->>'channel_revision'=scope.channel_revision) THEN
   RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload);
  END IF;
 END IF;
 RETURN NULL;
END $fn$;
REVOKE ALL ON FUNCTION public.reality_isolate_external_universe_delivery_v1(text,uuid,uuid,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_external_universe_delivery_v1(text,uuid,uuid,text,text,jsonb) TO service_role;


-- The independently hosted verifier has a separate, exact transport
-- attestation. No business ingress, deadline, model or Chat credential may
-- select this binding. It neither creates nor extends the source allowance.
CREATE TABLE IF NOT EXISTS reality_internal.isolate_external_outcome_verifier_v1(
 capability_sha256 text PRIMARY KEY CHECK(capability_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 source_grant_id uuid NOT NULL REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id),
 expires_at timestamptz NOT NULL,
 revoked_at timestamptz
);
ALTER TABLE reality_internal.isolate_external_outcome_verifier_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_external_outcome_verifier_v1 FROM PUBLIC,anon,authenticated,service_role;

-- This adapter is reachable only through the prebound independent verifier.
-- A normal check cannot turn itself into a correction or publish a wake.
ALTER TABLE reality_internal.external_universe_verdict_reconsideration_v1
 ADD COLUMN IF NOT EXISTS published_at timestamptz;
CREATE OR REPLACE FUNCTION reality_internal.isolate_verifier_correction_v1(
 p_grant uuid,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $host_correction$
DECLARE grant_scope reality_internal.external_outcome_source_allowance_v1%rowtype;
 watch record; target jsonb; allowance jsonb; attempted jsonb; result jsonb; c reality_internal.external_outcome_verdict_correction_v1%rowtype;
BEGIN
 IF p_phase='record' THEN
  SELECT * INTO watch FROM reality_internal.read_external_observation_source_scope_v1(p_target,p_owner,p_receipt);
  IF NOT FOUND THEN RETURN NULL; END IF;
  PERFORM 1 FROM reality_internal.owner_routine_delegations_v1 WHERE owner_id=p_owner
   AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND activated_at=watch.grant_activated_at
   AND enabled AND expires_at>clock_timestamp() FOR UPDATE;
  IF NOT FOUND THEN RETURN NULL; END IF;
 END IF;
 target:=reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 IF target IS NULL THEN RETURN NULL; END IF;
 SELECT * INTO grant_scope FROM reality_internal.external_outcome_source_allowance_v1
 WHERE source_grant_id=p_grant AND owner_id=p_owner AND target_observation_id=p_target AND target_receipt_sha256=p_receipt
  AND revalidation_of_receipt_sha256 IS NOT NULL AND revoked_at IS NULL AND expires_at>clock_timestamp()
  AND target_claim_sha256=target->>'target_claim_sha256' AND source_system<>target->>'target_source_system'
  AND source_ref<>target->>'target_source_ref' FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 allowance:=jsonb_build_object('owner_id',p_owner,'target_observation_id',p_target,'target_receipt_sha256',p_receipt,
  'source_grant_id',p_grant,'source_system',grant_scope.source_system,'source_ref',grant_scope.source_ref,
  'target_claim_sha256',grant_scope.target_claim_sha256,'expires_at',grant_scope.expires_at,
  'status','CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE','read_only',true,
  'source_read_authorized',true,'execution_authorized',false);
 IF p_phase='target' AND p_payload='{}' THEN RETURN target; END IF;
 IF p_phase='allowance' AND p_payload='{}' THEN RETURN allowance; END IF;
 IF p_phase='record' AND p_payload->'allowance'=allowance THEN
  attempted:=reality_internal.append_external_outcome_correction_v1(p_owner,p_target,p_grant,p_payload->'proof');
  IF attempted IS NULL THEN RETURN NULL; END IF;
 END IF;
 SELECT * INTO c FROM reality_internal.external_outcome_verdict_correction_v1 WHERE source_grant_id=p_grant;
 IF p_phase='replay' AND p_payload=allowance THEN
  result:=allowance-'status'-'expires_at';
  IF NOT FOUND THEN RETURN result||jsonb_build_object('status','EXTERNAL_OUTCOME_NO_RECORDED_VERIFICATION'); END IF;
  RETURN result||jsonb_build_object('status','EXTERNAL_OUTCOME_PREVIOUSLY_VERIFIED',
   'verification_id',c.correction_id,'receipt_sha256',c.receipt_sha256);
 END IF;
 IF c.correction_id IS NULL THEN RETURN NULL; END IF;
 IF p_phase='dispatch' AND p_payload->>'receipt_sha256'=c.receipt_sha256 THEN
  SELECT coalesce(jsonb_agg(x.event),'[]'::jsonb) INTO result FROM (
   SELECT jsonb_build_object('event_id',pending.wake_id,'owner_id',p_owner,'kind','VERIFIED_VERDICT_CORRECTION',
    'source_ref',d.source_ref,'evidence_receipt_sha256',c.receipt_sha256,'affected_event_id',d.event_id) AS event
   FROM reality_internal.external_universe_verdict_reconsideration_v1 pending
   JOIN reality_internal.external_business_observation_outbox_v1 d
    ON d.event_id=pending.decision_event_id AND d.owner_id=p_owner
   WHERE pending.correction_id=c.correction_id AND pending.published_at IS NULL AND pending.receipt IS NULL
    AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 successor
     WHERE successor.target_event_id=c.target_event_id AND successor.prior_verifier_receipt_sha256=c.receipt_sha256)
   ORDER BY pending.wake_id LIMIT 16
  ) x;
  RETURN jsonb_build_object('status','CORRECTION_WAKES_READY','receipt_sha256',c.receipt_sha256,
   'wakes',result,'execution_authorized',false);
 END IF;
 IF p_phase='ack' AND p_payload->>'receipt_sha256'=c.receipt_sha256 THEN
  UPDATE reality_internal.external_universe_verdict_reconsideration_v1
  SET published_at=coalesce(published_at,clock_timestamp())
  WHERE correction_id=c.correction_id AND wake_id::text=p_payload->>'wake_id';
  IF FOUND THEN RETURN jsonb_build_object('status','CORRECTION_WAKE_PUBLISHED','execution_authorized',false); END IF;
 END IF;
 IF p_phase='record' AND attempted IS NOT NULL THEN
  RETURN (c.proof-'outcome_check')||jsonb_build_object('schema','reality-independent-external-outcome-readback-v1',
   'standing','CURRENT_VERIFIED','verification_id',c.correction_id,'receipt_sha256',c.receipt_sha256,
   'disposition',CASE c.proof->>'outcome_check' WHEN 'MATCH' THEN 'CONFIRMED' ELSE 'DISPROVEN' END);
 END IF;
 RETURN NULL;
END $host_correction$;
REVOKE ALL ON FUNCTION reality_internal.isolate_verifier_correction_v1(uuid,uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;


-- An advisory can use only its already approved exact source grant. Reserve
-- one actual provider attempt independently of the model lease. Do not
-- silently retry a provider read after losing an in-flight acknowledgment.
CREATE UNIQUE INDEX IF NOT EXISTS external_verifier_recheck_source_once_v1
 ON reality_internal.external_verifier_recheck_judgment_v1(check_source_grant_id);
CREATE OR REPLACE FUNCTION reality_internal.isolate_adaptive_verifier_check_v1(
 p_grant uuid,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $adaptive$
DECLARE
 c reality_internal.external_verifier_recheck_candidate_v1%rowtype;
 j reality_internal.external_verifier_recheck_judgment_v1%rowtype;
 g reality_internal.external_outcome_source_allowance_v1%rowtype;
 before_row reality_internal.external_universe_verified_readback_v1%rowtype;
 new_scope record; old_scope record; grant_until timestamptz; expires timestamptz;
 stamp timestamptz; out jsonb; proof jsonb; expected_check text; prior_check text;
 evidence_origin text; common_origin boolean; mechanism_offer jsonb; mechanism boolean; original_receipt text; a jsonb;
BEGIN
 IF p_phase NOT IN ('adaptive_admit','adaptive_target','adaptive_allowance','adaptive_replay','adaptive_record','adaptive_unresolved','adaptive_followup')
  OR (p_payload-ARRAY['trigger_event_id','verdict_receipt_sha256','check_lease_id','operation'])<>'{}'::jsonb
  OR coalesce(p_payload->>'trigger_event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  OR coalesce(p_payload->>'verdict_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.external_verifier_recheck_candidate_v1
  WHERE owner_id=p_owner AND trigger_event_id=(p_payload->>'trigger_event_id')::uuid
   AND verdict_receipt_sha256=p_payload->>'verdict_receipt_sha256';
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO new_scope FROM reality_internal.read_external_observation_source_scope_v1(
   c.trigger_event_id,p_owner,c.new_evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO before_row FROM reality_internal.external_universe_verified_readback_v1 WHERE target_event_id=c.previous_event_id;
 IF NOT FOUND THEN RETURN NULL; END IF;
 original_receipt:=before_row.verifier_readback->>'target_receipt_sha256';
 SELECT * INTO old_scope FROM reality_internal.read_external_observation_source_scope_v1(c.previous_event_id,p_owner,original_receipt);
 IF NOT FOUND OR new_scope.scope_id IS DISTINCT FROM c.source_scope_id
  OR new_scope.scope_revision IS DISTINCT FROM c.source_scope_revision
  OR new_scope.grant_activated_at IS DISTINCT FROM c.grant_activated_at
  OR old_scope.scope_id IS DISTINCT FROM c.source_scope_id
  OR old_scope.scope_revision IS DISTINCT FROM c.source_scope_revision
  OR old_scope.grant_activated_at IS DISTINCT FROM c.grant_activated_at THEN RETURN NULL; END IF;
 SELECT expires_at INTO grant_until FROM reality_internal.owner_routine_delegations_v1
  WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
   AND activated_at=c.grant_activated_at AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO j FROM reality_internal.external_verifier_recheck_judgment_v1
  WHERE trigger_event_id=c.trigger_event_id AND verdict_receipt_sha256=c.verdict_receipt_sha256
   AND check_source_grant_id=p_grant AND revoked_at IS NULL AND receipt->>'status'='RECHECK_RECOMMENDED'
   AND receipt->'execution_authorized'='false'::jsonb AND receipt->'external_read_authorized'='false'::jsonb
   FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO g FROM reality_internal.external_outcome_source_allowance_v1
  WHERE source_grant_id=p_grant AND owner_id=p_owner AND target_observation_id=p_target
   AND target_receipt_sha256=p_receipt
   AND revoked_at IS NULL FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 mechanism:=j.mechanism_check_kind IS NOT NULL;
 IF mechanism THEN
  mechanism_offer:=reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id);
  IF mechanism_offer IS NULL OR j.receipt#>>'{dependency_hypothesis,kind}' IS DISTINCT FROM j.mechanism_check_kind
  THEN RETURN NULL; END IF;
 ELSIF p_target<>c.previous_event_id OR p_receipt IS DISTINCT FROM original_receipt
  OR g.revalidation_of_receipt_sha256 IS DISTINCT FROM c.verdict_receipt_sha256 THEN RETURN NULL; END IF;
 expected_check:='sha256:'||encode(sha256(convert_to(
  jsonb_build_array(j.allowance_id,g.source_grant_id,c.verdict_receipt_sha256)::text,'UTF8')),'hex');
 IF j.receipt->>'check_ref' IS DISTINCT FROM expected_check THEN RETURN NULL; END IF;
 stamp:=clock_timestamp();
 expires:=least(j.expires_at,j.useful_until,g.expires_at,old_scope.expires_at,new_scope.expires_at,grant_until,(mechanism_offer->>'scope_expires_at')::timestamptz);
 IF expires<=stamp THEN RETURN NULL; END IF;
 IF j.previous_check_allowance_id IS NOT NULL AND
    reality_internal.read_verifier_followup_basis_v1(j.allowance_id) IS NULL THEN RETURN NULL; END IF;
 IF p_phase='adaptive_followup' THEN
  IF p_payload?'check_lease_id' OR p_payload?'operation' OR
     coalesce(j.check_receipt->>'status','') NOT IN ('ADAPTIVE_CHECK_UNRESOLVED','ADAPTIVE_CHECK_VERDICT_UNCHANGED')
  THEN RETURN NULL; END IF;
  RETURN (SELECT jsonb_build_object('status','VERIFIER_FOLLOWUP_READY','execution_authorized',false,'notice',
   jsonb_build_object('kind','VERIFIER_RECHECK_CANDIDATE','owner_id',p_owner,'event_id',k.trigger_event_id,
    'source_ref',b.source_ref,'evidence_receipt_sha256',k.new_evidence_receipt_sha256,
    'verdict_receipt_sha256',k.verdict_receipt_sha256))
   FROM reality_internal.external_verifier_recheck_judgment_v1 n
   JOIN reality_internal.external_verifier_recheck_candidate_v1 k
    ON k.trigger_event_id=n.trigger_event_id AND k.verdict_receipt_sha256=n.verdict_receipt_sha256
   JOIN reality_internal.external_observation_source_scope_v1 b ON b.event_id=k.trigger_event_id
   JOIN reality_internal.external_outcome_source_allowance_v1 g2 ON g2.source_grant_id=n.check_source_grant_id
   JOIN reality_internal.external_universe_verified_readback_v1 v ON v.target_event_id=c.previous_event_id
   WHERE n.previous_check_allowance_id=j.allowance_id AND n.lease_id IS NULL
     AND b.revoked_at IS NULL AND b.owner_id=p_owner AND b.scope_id=k.source_scope_id
     AND b.scope_revision=k.source_scope_revision AND b.grant_activated_at=k.grant_activated_at
     AND b.evidence_receipt_sha256=k.new_evidence_receipt_sha256
     AND (b.release_delivery_capability_sha256 IS NOT NULL OR b.business_delivery_capability_sha256 IS NOT NULL)
     AND v.verifier_readback->>'standing'='CURRENT_VERIFIED' AND v.verifier_readback->>'receipt_sha256'=k.verdict_receipt_sha256
     AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 r
       WHERE r.target_event_id=c.previous_event_id AND r.prior_verifier_receipt_sha256=k.verdict_receipt_sha256)
     AND least(n.expires_at,n.useful_until,b.expires_at,g2.expires_at,grant_until)
       >clock_timestamp()+n.check_duration_ms*interval '1 millisecond'
     AND reality_internal.read_verifier_followup_basis_v1(n.allowance_id) IS NOT NULL);
 END IF;
 IF p_phase='adaptive_admit' AND j.check_receipt IS NOT NULL THEN
  RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RECOVERED','result',j.check_receipt);
 END IF;
 SELECT * INTO before_row FROM reality_internal.external_universe_verified_readback_v1
  WHERE target_event_id=c.previous_event_id;
 IF NOT FOUND OR before_row.verifier_readback->>'standing' IS DISTINCT FROM 'CURRENT_VERIFIED'
  OR before_row.verifier_readback->>'receipt_sha256' IS DISTINCT FROM c.verdict_receipt_sha256
  OR (NOT mechanism AND before_row.verifier_readback->>'target_claim_sha256' IS DISTINCT FROM g.target_claim_sha256)
  OR EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 r
    WHERE r.target_event_id=c.previous_event_id AND r.prior_verifier_receipt_sha256=c.verdict_receipt_sha256)
 THEN RETURN NULL; END IF;
 IF p_phase='adaptive_admit' THEN
  IF (mechanism AND EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 v
      WHERE v.target_event_id=p_target)) OR j.check_lease_id IS NOT NULL OR j.check_cost_units>j.read_budget_units
   OR expires<=stamp+j.check_duration_ms*interval '1 millisecond' THEN RETURN NULL; END IF;
  j.check_lease_id:=pg_catalog.gen_random_uuid();
  UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET
   check_lease_id=j.check_lease_id,check_started_at=stamp,check_lease_until=least(expires,stamp+interval '45 seconds')
   WHERE allowance_id=j.allowance_id;
  RETURN jsonb_build_object('status','ADAPTIVE_CHECK_LEASED','check_lease_id',j.check_lease_id);
 END IF;
 IF j.check_lease_id IS NULL OR p_payload->>'check_lease_id' IS DISTINCT FROM j.check_lease_id::text
  OR j.check_lease_until<=stamp OR j.check_receipt IS NOT NULL THEN RETURN NULL; END IF;
 IF p_phase='adaptive_unresolved' THEN
  IF coalesce(p_payload#>>'{operation,status}','') NOT IN ('EXTERNAL_OUTCOME_NOT_ESTABLISHED','EXTERNAL_OUTCOME_READ_BASIS_CHANGED')
    OR ((p_payload->'operation')?'reason' AND
      (p_payload#>>'{operation,status}' IS DISTINCT FROM 'EXTERNAL_OUTCOME_NOT_ESTABLISHED' OR
       coalesce(p_payload#>>'{operation,reason}','') NOT IN ('SOURCE_PENDING','SOURCE_INCONCLUSIVE','SOURCE_RECORD_AMBIGUOUS')))
  THEN RETURN NULL; END IF;
  out:=jsonb_strip_nulls(jsonb_build_object('status','ADAPTIVE_CHECK_UNRESOLVED','execution_authorized',false,
    'source_assessment_reason',p_payload#>>'{operation,reason}',
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint));
 ELSIF mechanism THEN
  -- Existing independent readback, but with the mechanism as its own
  -- exact target. Never call the original-claim correction routine here.
  a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
  IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM p_grant::text THEN RETURN NULL; END IF;
  IF p_phase='adaptive_target' THEN
   RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
  ELSIF p_phase='adaptive_allowance' THEN RETURN a;
  ELSIF p_phase='adaptive_replay' THEN RETURN NULL; -- a separate older verdict cannot serve as the new check
  ELSIF p_phase='adaptive_record' THEN
   proof:=p_payload#>'{operation,proof}';
   IF a IS DISTINCT FROM p_payload#>'{operation,allowance}' OR octet_length(proof::text)>4096
    OR proof->>'source_receipt_sha256'=before_row.verifier_readback->>'source_receipt_sha256'
    OR EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 v WHERE v.target_event_id=p_target)
   THEN RETURN NULL; END IF;
   BEGIN
    IF coalesce(proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
     OR (proof->>'verified_at')::timestamptz<j.check_started_at
     OR (proof->>'verified_at')::timestamptz>stamp
    THEN RETURN NULL; END IF;
   EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
   out:=reality_internal.record_external_outcome_under_allowance_v1(p_owner,p_target,proof,a);
   IF out IS NULL THEN RETURN NULL; END IF;
   INSERT INTO reality_internal.external_verifier_dependency_evidence_v1(
    successor_allowance_id,hypothesis_sha256,mechanism_event_id,mechanism_verdict_sha256,mechanism_source_grant_id)
   SELECT n.allowance_id,'sha256:'||encode(sha256(convert_to((j.receipt->'dependency_hypothesis')::text,'UTF8')),'hex'),
    p_target,out->>'receipt_sha256',p_grant
   FROM reality_internal.external_verifier_recheck_judgment_v1 n
   WHERE n.previous_check_allowance_id=j.allowance_id AND n.revoked_at IS NULL
   ON CONFLICT DO NOTHING;
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_VERDICT_UNCHANGED','source_assessment_reason','DEPENDENCY_CLAIM_CHECKED',
    'source_receipt_sha256',proof->>'source_receipt_sha256','mechanism_verdict_sha256',out->>'receipt_sha256',
    'source_ref',g.source_ref,'verified_at',proof->>'verified_at','execution_authorized',false,
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RESULT_RECORDED','result',out);
  END IF;
  RETURN NULL;
 ELSIF p_phase='adaptive_record' THEN
  proof:=p_payload#>'{operation,proof}';
  IF jsonb_typeof(proof) IS DISTINCT FROM 'object' OR
    reality_internal.isolate_verifier_correction_v1(p_grant,p_owner,p_target,p_receipt,'allowance','{}')
       IS DISTINCT FROM p_payload#>'{operation,allowance}' THEN RETURN NULL; END IF;
  BEGIN
   IF coalesce(proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
    OR (proof->>'verified_at')::timestamptz<j.check_started_at
    OR (proof->>'verified_at')::timestamptz>stamp THEN RETURN NULL; END IF;
  EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
  prior_check:=CASE before_row.verifier_readback->>'disposition' WHEN 'CONFIRMED' THEN 'MATCH' WHEN 'DISPROVEN' THEN 'CONTRADICTS' END;
  IF prior_check IS NULL THEN RETURN NULL; END IF;
  -- Validate the scoped proof before interpreting agreement, contradiction, or reuse.
   IF coalesce(proof->>'outcome_check','') NOT IN ('MATCH','CONTRADICTS')
    OR proof->>'schema' IS DISTINCT FROM 'reality-independent-outcome-source-readback-v1'
    OR proof->>'owner_id' IS DISTINCT FROM p_owner::text OR proof->>'target_observation_id' IS DISTINCT FROM p_target::text
    OR proof->>'target_receipt_sha256' IS DISTINCT FROM p_receipt OR proof->>'target_claim_sha256' IS DISTINCT FROM g.target_claim_sha256
    OR proof->>'source_system' IS DISTINCT FROM g.source_system OR proof->>'source_ref' IS DISTINCT FROM g.source_ref
    OR proof->'read_only' IS DISTINCT FROM 'true'::jsonb OR proof->'source_read_authorized' IS DISTINCT FROM 'true'::jsonb
    OR proof->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
    OR octet_length(proof::text)>4096
    OR coalesce(proof->>'source_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$'
    OR proof->>'source_receipt_sha256'=p_receipt
    OR proof->>'source_receipt_sha256'=before_row.verifier_readback->>'source_receipt_sha256'
    OR coalesce(proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
   THEN RETURN NULL; END IF;
  IF EXISTS(
   WITH RECURSIVE earlier(allowance_id,previous_id,result) AS (
    SELECT prior.allowance_id,prior.previous_check_allowance_id,prior.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 prior
     WHERE prior.allowance_id=j.previous_check_allowance_id
    UNION
    SELECT prior.allowance_id,prior.previous_check_allowance_id,prior.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 prior JOIN earlier e ON prior.allowance_id=e.previous_id
   )
   SELECT 1 FROM earlier WHERE result->>'source_receipt_sha256'=proof->>'source_receipt_sha256'
  ) THEN
   -- Preserve what was reported, including a contradiction, but do not
   -- count the same source receipt as new independent evidence.
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_UNRESOLVED','execution_authorized',false,
    'source_assessment_reason','SOURCE_RECEIPT_REUSED','reported_outcome_check',proof->>'outcome_check',
    'source_ref',g.source_ref,'source_receipt_sha256',proof->>'source_receipt_sha256','verified_at',proof->>'verified_at',
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RESULT_RECORDED','result',out);
  END IF;
  evidence_origin:=reality_internal.read_verifier_evidence_origin_v1(
   p_owner,p_target,c.source_scope_revision,c.grant_activated_at,proof->>'source_receipt_sha256',stamp);
  IF evidence_origin IS NOT NULL THEN
   WITH RECURSIVE earlier(allowance_id,previous_id,result) AS (
    SELECT x.allowance_id,x.previous_check_allowance_id,x.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 x WHERE x.allowance_id=j.previous_check_allowance_id
    UNION
    SELECT x.allowance_id,x.previous_check_allowance_id,x.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 x JOIN earlier e ON x.allowance_id=e.previous_id
   ), considered(receipt) AS (
    SELECT p_receipt UNION SELECT before_row.verifier_readback->>'source_receipt_sha256'
    UNION SELECT result->>'source_receipt_sha256' FROM earlier
   )
   SELECT EXISTS(SELECT 1 FROM considered WHERE receipt IS NOT NULL AND
    reality_internal.read_verifier_evidence_origin_v1(
     p_owner,p_target,c.source_scope_revision,c.grant_activated_at,receipt,stamp)=evidence_origin)
   INTO common_origin;
  END IF;
  IF common_origin IS TRUE THEN
   -- A different receipt and a different provider do not constitute another
   -- source when the independently recorded ancestry converges.
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_UNRESOLVED','execution_authorized',false,
    'source_assessment_reason','SOURCE_COMMON_ORIGIN','evidence_origin_status','COMMON_RECORDED_ORIGIN',
    'origin_receipt_sha256',evidence_origin,'reported_outcome_check',proof->>'outcome_check',
    'source_ref',g.source_ref,'source_receipt_sha256',proof->>'source_receipt_sha256','verified_at',proof->>'verified_at',
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RESULT_RECORDED','result',out);
  END IF;
  IF proof->>'outcome_check'=prior_check THEN
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_VERDICT_UNCHANGED',
    'evidence_origin_status','INDEPENDENCE_NOT_ESTABLISHED',
    'source_receipt_sha256',proof->>'source_receipt_sha256','verified_at',proof->>'verified_at','execution_authorized',false,
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_SAME_VERDICT','result',out);
  END IF;
  out:=reality_internal.isolate_verifier_correction_v1(p_grant,p_owner,p_target,p_receipt,'record',p_payload->'operation');
  IF out IS NULL THEN RETURN NULL; END IF;
  UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=jsonb_build_object(
   'status','EXTERNAL_OUTCOME_VERIFICATION_RECORDED','receipt_sha256',out->>'receipt_sha256',
   'verification_id',out->>'verification_id','execution_authorized',false) WHERE allowance_id=j.allowance_id;
  RETURN out;
 ELSE
  RETURN reality_internal.isolate_verifier_correction_v1(
   p_grant,p_owner,p_target,p_receipt,substring(p_phase from 10),p_payload->'operation');
 END IF;
 UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
 RETURN out;
END $adaptive$;
REVOKE ALL ON FUNCTION reality_internal.isolate_adaptive_verifier_check_v1(uuid,uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record','dispatch','ack',
    'forecast_recheck_ready','adaptive_admit','adaptive_target','adaptive_allowance','adaptive_replay','adaptive_record','adaptive_unresolved','adaptive_followup')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF starts_with(p_phase,'adaptive_') THEN
  RETURN reality_internal.isolate_adaptive_verifier_check_v1(
   binding.source_grant_id,p_owner,p_target,p_receipt,p_phase,p_payload);
 END IF;
 IF p_phase NOT IN ('dispatch','ack') AND EXISTS(
   SELECT 1 FROM reality_internal.external_verifier_recheck_judgment_v1 j WHERE j.check_source_grant_id=binding.source_grant_id
 ) THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.external_outcome_source_allowance_v1 g
  WHERE g.source_grant_id=binding.source_grant_id AND g.revalidation_of_receipt_sha256 IS NOT NULL)
 THEN RETURN reality_internal.isolate_verifier_correction_v1(
  binding.source_grant_id,p_owner,p_target,p_receipt,p_phase,p_payload); END IF;
 IF p_phase IN ('dispatch','ack') THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
 ELSIF p_phase='forecast_recheck_ready' AND a->>'source_system'='github-actions'
  AND p_payload=jsonb_build_object('receipt_sha256',p_payload->>'receipt_sha256')
  AND coalesce(p_payload->>'receipt_sha256','')~'^sha256:[a-f0-9]{64}$' THEN
  RETURN reality_internal.read_ppf_forecast_recheck_delivery_v1(p_owner,p_target,p_payload->>'receipt_sha256');
 ELSIF p_phase='replay' AND p_payload=a THEN
  RETURN reality_internal.read_external_outcome_verifier_replay_v1(p_owner,p_target,p_receipt,a);
 ELSIF p_phase='record' AND p_payload->'allowance'=a
  AND p_payload->'proof'->>'target_receipt_sha256'=p_receipt THEN
  RETURN reality_internal.record_external_outcome_under_allowance_v1(p_owner,p_target,p_payload->'proof',a);
 END IF;
 RETURN NULL;
END $host$;
REVOKE ALL ON FUNCTION public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb)
 TO service_role;

-- Permit a hosted consumer to read/reason over one already persisted Reality
-- release observation. No INSERT/UPDATE grant is added for any caller.
ALTER TABLE reality_internal.external_observation_source_scope_v1
 ADD COLUMN IF NOT EXISTS release_delivery_capability_sha256 text CHECK(
  release_delivery_capability_sha256 IS NULL OR
  (source_system='reality-release' AND release_delivery_capability_sha256 ~ '^sha256:[0-9a-f]{64}$'));

CREATE UNIQUE INDEX IF NOT EXISTS external_observation_release_delivery_capability_v1
 ON reality_internal.external_observation_source_scope_v1(release_delivery_capability_sha256)
 WHERE release_delivery_capability_sha256 IS NOT NULL;

-- Exact, opted-in delivery for already admitted non-release business observations.
-- Calendar retains its separate watch and credential. No public enrollment.
ALTER TABLE reality_internal.external_observation_source_scope_v1
 ADD COLUMN IF NOT EXISTS business_delivery_capability_sha256 text CHECK(
  business_delivery_capability_sha256 IS NULL OR
  (source_system NOT IN ('reality-release','google-calendar')
   AND business_delivery_capability_sha256 ~ '^sha256:[0-9a-f]{64}$'));
CREATE UNIQUE INDEX IF NOT EXISTS external_observation_business_delivery_capability_v1
 ON reality_internal.external_observation_source_scope_v1(business_delivery_capability_sha256)
 WHERE business_delivery_capability_sha256 IS NOT NULL;

-- Historical RPC name retained for in-service release configurations.
CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid; correction boolean; bound record; recheck boolean; ready jsonb;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record','recheck_ready','recheck_claim','recheck_read','recheck_record','recheck_check_ready','standing_recover')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR coalesce(p_payload->>'kind','') NOT IN ('EXTERNAL_BUSINESS_OBSERVATION','VERIFIED_VERDICT_CORRECTION','VERIFIER_RECHECK_CANDIDATE')
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 correction:=p_payload->>'kind'='VERIFIED_VERDICT_CORRECTION';
 recheck:=p_payload->>'kind'='VERIFIER_RECHECK_CANDIDATE';
 IF (p_phase='recheck_ready' AND p_payload->>'kind'<>'EXTERNAL_BUSINESS_OBSERVATION')
  OR ((p_phase IN ('recheck_claim','recheck_read','recheck_record','recheck_check_ready')) IS DISTINCT FROM recheck)
  OR (recheck AND (coalesce(p_payload->>'verdict_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$'
   OR (p_payload - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256','verdict_receipt_sha256',
     'lease_id','result'])<>'{}'::jsonb
   OR (p_phase='recheck_claim' AND (p_payload?'lease_id' OR p_payload?'result'))
   OR (p_phase IN ('recheck_read','recheck_record') AND coalesce(p_payload->>'lease_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$')
   OR (p_phase='recheck_read' AND p_payload?'result')))
 THEN RETURN NULL; END IF;
 IF correction AND coalesce(p_payload->>'affected_event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(CASE WHEN correction THEN p_payload->>'affected_event_id' ELSE p_payload->>'event_id' END)::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 SELECT s.scope_id,s.owner_id,s.grant_activated_at INTO bound FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event
  AND starts_with(s.source_ref,'provider:'||s.source_system||':')
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND (correction OR s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256')
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND (CASE WHEN s.source_system='reality-release' THEN s.release_delivery_capability_sha256
            ELSE s.business_delivery_capability_sha256 END)
       ='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_phase IN ('standing_recover') THEN
  IF p_payload->>'kind'<>'EXTERNAL_BUSINESS_OBSERVATION'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 e
    WHERE e.event_id=sought_event AND e.owner_id=bound.owner_id
     AND e.source_provider NOT IN ('reality-release','google-calendar')
     AND e.source_ref=p_payload->>'source_ref'
     AND e.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256')
   OR (p_payload - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256',
      'claim_id','intent_id','evidence_fingerprint'])<>'{}'::jsonb
   OR (p_phase='standing_recover' AND
    (p_payload ?| ARRAY['claim_id','intent_id','evidence_fingerprint']))
  THEN RETURN NULL; END IF;
  RETURN reality_internal.exact_standing_business_parent_v1(p_phase,bound.owner_id,sought_event,
   p_payload->>'evidence_receipt_sha256',p_scope_revision,p_payload);
 END IF;
 IF p_phase='recheck_ready' THEN
  SELECT coalesce(jsonb_agg(x.verdict_receipt_sha256 ORDER BY x.verdict_receipt_sha256),'[]'::jsonb)
  INTO ready FROM (
    SELECT c.verdict_receipt_sha256 FROM reality_internal.external_verifier_recheck_candidate_v1 c
    JOIN reality_internal.external_verifier_recheck_judgment_v1 j
     ON j.trigger_event_id=c.trigger_event_id AND j.verdict_receipt_sha256=c.verdict_receipt_sha256
    JOIN reality_internal.external_outcome_source_allowance_v1 a ON a.source_grant_id=j.check_source_grant_id
    JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=c.owner_id AND g.enabled
      AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.activated_at=bound.grant_activated_at
    WHERE c.trigger_event_id=sought_event AND c.owner_id=bound.owner_id AND c.source_scope_id=bound.scope_id
     AND c.source_scope_revision=p_scope_revision AND c.grant_activated_at=bound.grant_activated_at
     AND c.new_evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
     AND j.lease_id IS NULL AND j.revoked_at IS NULL AND j.previous_check_allowance_id IS NULL
     AND j.check_cost_units<=j.read_budget_units
     AND a.owner_id=bound.owner_id AND ((j.mechanism_check_kind IS NULL AND a.target_observation_id=c.previous_event_id
     AND a.revalidation_of_receipt_sha256=c.verdict_receipt_sha256)
      OR reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL) AND a.revoked_at IS NULL
     AND least(j.expires_at,j.useful_until,a.expires_at,g.expires_at)
       >clock_timestamp()+j.check_duration_ms*interval '1 millisecond'
    ORDER BY c.verdict_receipt_sha256 LIMIT 16
  ) x;
  RETURN jsonb_build_object('status','VERIFIER_RECHECK_DELIVERIES_READY','verdict_receipts',ready,'execution_authorized',false);
 END IF;
 IF p_phase='recheck_check_ready' THEN
  RETURN (SELECT jsonb_build_object('status','VERIFIER_ADAPTIVE_CHECK_READY','execution_authorized',false,'notice',
    jsonb_build_object('kind','VERIFIER_ADAPTIVE_EXACT_CHECK','owner_id',c.owner_id,
     'trigger_event_id',c.trigger_event_id,'target_observation_id',g.target_observation_id,
     'target_receipt_sha256',g.target_receipt_sha256,'verdict_receipt_sha256',c.verdict_receipt_sha256))
   FROM reality_internal.external_verifier_recheck_candidate_v1 c
   JOIN reality_internal.external_verifier_recheck_judgment_v1 j
    ON j.trigger_event_id=c.trigger_event_id AND j.verdict_receipt_sha256=c.verdict_receipt_sha256
   JOIN reality_internal.external_outcome_source_allowance_v1 g ON g.source_grant_id=j.check_source_grant_id
   WHERE c.trigger_event_id=sought_event AND c.owner_id=bound.owner_id AND c.source_scope_id=bound.scope_id
    AND c.source_scope_revision=p_scope_revision AND c.grant_activated_at=bound.grant_activated_at
    AND c.verdict_receipt_sha256=p_payload->>'verdict_receipt_sha256'
    AND c.new_evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
    AND j.check_lease_id IS NULL AND j.receipt->>'status'='RECHECK_RECOMMENDED'
    AND (j.previous_check_allowance_id IS NULL OR reality_internal.read_verifier_followup_basis_v1(j.allowance_id) IS NOT NULL)
    AND j.revoked_at IS NULL AND g.revoked_at IS NULL AND g.owner_id=c.owner_id
    AND ((j.mechanism_check_kind IS NULL AND g.target_observation_id=c.previous_event_id
      AND g.revalidation_of_receipt_sha256=c.verdict_receipt_sha256) OR
     (j.receipt#>>'{dependency_hypothesis,kind}'=j.mechanism_check_kind
      AND reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL))
    AND EXISTS(SELECT 1 FROM reality_internal.owner_routine_delegations_v1 own
      WHERE own.owner_id=c.owner_id AND own.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND own.enabled
       AND own.activated_at=c.grant_activated_at AND own.expires_at>clock_timestamp())
    AND least(j.expires_at,j.useful_until,g.expires_at)>clock_timestamp());
 END IF;
 IF recheck THEN
  RETURN reality_internal.external_verifier_recheck_judgment_v1(
   substring(p_phase from 9),bound.owner_id,sought_event,p_payload->>'verdict_receipt_sha256',
   (p_payload->>'lease_id')::uuid,p_payload->'result');
 END IF;
 IF correction THEN RETURN reality_internal.external_universe_verdict_wake_v1(
  bound.owner_id,bound.scope_id,p_scope_revision,p_phase,p_payload); END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;

-- Append-only expectations and their exact independent outcome comparison.
-- Only the existing private Ledger can use this seam; no public endpoint,
-- no new source permission, and no model eligibility or execution decision.
CREATE TABLE IF NOT EXISTS reality_internal.ppf_exact_forecast_v1(
 forecast_id uuid PRIMARY KEY,
 owner_id uuid NOT NULL,
 target_event_id uuid NOT NULL REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 target_receipt_sha256 text NOT NULL,
 target_claim_sha256 text NOT NULL,
 source_grant_id uuid NOT NULL REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id),
 scope_revision text NOT NULL,
 grant_activated_at timestamptz NOT NULL,
 previous_forecast_id uuid UNIQUE REFERENCES reality_internal.ppf_exact_forecast_v1(forecast_id),
 issued_at timestamptz NOT NULL,
 evidence_known_as_of timestamptz NOT NULL CHECK(evidence_known_as_of<=issued_at),
 expected_from timestamptz NOT NULL CHECK(expected_from>issued_at),
 expected_by timestamptz NOT NULL CHECK(expected_by>=expected_from),
 success_probability numeric NOT NULL CHECK(success_probability BETWEEN 0 AND 1),
 basis jsonb NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS ppf_exact_forecast_initial_v1 ON reality_internal.ppf_exact_forecast_v1(source_grant_id)
 WHERE previous_forecast_id IS NULL;
ALTER TABLE reality_internal.ppf_exact_forecast_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.ppf_exact_forecast_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE TABLE IF NOT EXISTS reality_internal.ppf_exact_forecast_evaluation_v1(
 forecast_id uuid PRIMARY KEY REFERENCES reality_internal.ppf_exact_forecast_v1(forecast_id),
 outcome_receipt_sha256 text NOT NULL,
 evaluation jsonb NOT NULL
);
ALTER TABLE reality_internal.ppf_exact_forecast_evaluation_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.ppf_exact_forecast_evaluation_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.record_ppf_exact_forecast_v1(
 p_id uuid,p_previous uuid,p_owner uuid,p_event uuid,p_receipt text,
 p_from timestamptz,p_by timestamptz,p_probability numeric,p_basis jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $forecast$
DECLARE a jsonb; w record; stamp timestamptz; saved reality_internal.ppf_exact_forecast_v1%rowtype; grant_id uuid;
BEGIN
 IF p_id IS NULL OR p_owner IS NULL OR p_event IS NULL OR p_id IS NOT DISTINCT FROM p_previous
  OR p_from IS NULL OR p_by IS NULL OR NOT isfinite(p_from) OR NOT isfinite(p_by) OR p_by<p_from
  OR p_probability IS NULL OR p_probability NOT BETWEEN 0 AND 1
  OR jsonb_typeof(p_basis) IS DISTINCT FROM 'object' OR octet_length(p_basis::text)>4096
  OR (p_basis-ARRAY['rationale','causal_assumptions','reconsider_when','decision_before','decision_value',
     'advisory_receipt_sha256','snapshot_sha256'])<>'{}'::jsonb
  OR jsonb_typeof(p_basis->'rationale') IS DISTINCT FROM 'string'
  OR jsonb_typeof(p_basis->'causal_assumptions') IS DISTINCT FROM 'array'
  OR jsonb_typeof(p_basis->'reconsider_when') IS DISTINCT FROM 'array'
 THEN RETURN NULL; END IF;
 IF length(btrim(p_basis->>'rationale')) NOT BETWEEN 1 AND 800
  OR jsonb_array_length(p_basis->'causal_assumptions')>8 OR jsonb_array_length(p_basis->'reconsider_when')>8
  OR EXISTS(SELECT 1 FROM jsonb_array_elements((p_basis->'causal_assumptions')||(p_basis->'reconsider_when')) item
   WHERE jsonb_typeof(item)<>'string' OR length(btrim(item#>>'{}')) NOT BETWEEN 1 AND 280)
 THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(p_event,p_owner,p_receipt);
 IF NOT FOUND THEN RETURN NULL; END IF;
 PERFORM 1 FROM reality_internal.owner_routine_delegations_v1
 WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
  AND activated_at=w.grant_activated_at AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_event,p_receipt);
 IF a IS NULL OR a->>'source_system' IS DISTINCT FROM 'github-actions' THEN RETURN NULL; END IF;
 grant_id:=(a->>'source_grant_id')::uuid;
 SELECT * INTO saved FROM reality_internal.ppf_exact_forecast_v1 WHERE forecast_id=p_id;
 IF FOUND THEN
  IF saved.owner_id=p_owner AND saved.target_event_id=p_event AND saved.target_receipt_sha256=p_receipt
   AND saved.source_grant_id=grant_id AND saved.scope_revision=w.scope_revision AND saved.grant_activated_at=w.grant_activated_at
   AND saved.previous_forecast_id IS NOT DISTINCT FROM p_previous AND saved.expected_from=p_from AND saved.expected_by=p_by
   AND saved.success_probability=p_probability AND saved.basis=p_basis
  THEN RETURN to_jsonb(saved); END IF;
  RETURN NULL;
 END IF;
 stamp:=clock_timestamp();
 IF p_from<=stamp OR EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 WHERE target_event_id=p_event)
  OR (p_previous IS NOT NULL AND NOT EXISTS(SELECT 1 FROM reality_internal.ppf_exact_forecast_v1 v
    WHERE v.forecast_id=p_previous AND v.owner_id=p_owner AND v.target_event_id=p_event
    AND v.target_receipt_sha256=p_receipt AND v.target_claim_sha256=a->>'target_claim_sha256'
    AND v.source_grant_id=grant_id AND v.scope_revision=w.scope_revision
    AND v.grant_activated_at=w.grant_activated_at AND v.issued_at<stamp))
 THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.ppf_exact_forecast_v1(forecast_id,owner_id,target_event_id,target_receipt_sha256,target_claim_sha256,
  source_grant_id,scope_revision,grant_activated_at,previous_forecast_id,issued_at,evidence_known_as_of,expected_from,
  expected_by,success_probability,basis)
 VALUES(p_id,p_owner,p_event,p_receipt,a->>'target_claim_sha256',grant_id,w.scope_revision,w.grant_activated_at,
  p_previous,stamp,stamp,p_from,p_by,p_probability,p_basis)
 ON CONFLICT DO NOTHING RETURNING * INTO saved;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN to_jsonb(saved);
END $forecast$;
REVOKE ALL ON FUNCTION reality_internal.record_ppf_exact_forecast_v1(
 uuid,uuid,uuid,uuid,text,timestamptz,timestamptz,numeric,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.evaluate_ppf_exact_forecast_from_verifier_v1()
 RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $score$
DECLARE v jsonb:=NEW.verifier_readback; at_event timestamptz; at_verify timestamptz; a jsonb; w record; success boolean;
BEGIN
 IF v->>'source_system' IS DISTINCT FROM 'github-actions' OR v->>'standing' IS DISTINCT FROM 'CURRENT_VERIFIED'
  OR coalesce(v->>'disposition','') NOT IN ('CONFIRMED','DISPROVEN') OR NOT (v?'actual_event_at') OR
  NOT EXISTS(SELECT 1 FROM reality_internal.ppf_exact_forecast_v1 WHERE target_event_id=NEW.target_event_id)
 THEN RETURN NEW; END IF;
 at_event:=(v->>'actual_event_at')::timestamptz;
 at_verify:=(v->>'verified_at')::timestamptz;
 IF at_event IS NULL OR at_event>at_verify OR at_verify>NEW.recorded_at THEN RETURN NEW; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(
  (v->>'owner_id')::uuid,NEW.target_event_id,v->>'target_receipt_sha256');
 IF a IS NULL OR a->>'source_ref' IS DISTINCT FROM v->>'source_ref'
  OR a->>'target_claim_sha256' IS DISTINCT FROM v->>'target_claim_sha256'
 THEN RETURN NEW; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(
  NEW.target_event_id,(v->>'owner_id')::uuid,v->>'target_receipt_sha256');
 IF NOT FOUND THEN RETURN NEW; END IF;
 success:=v->>'disposition'='CONFIRMED';
 INSERT INTO reality_internal.ppf_exact_forecast_evaluation_v1(forecast_id,outcome_receipt_sha256,evaluation)
 SELECT f.forecast_id,v->>'receipt_sha256',jsonb_build_object(
  'status',CASE WHEN f.issued_at<at_event THEN 'SCORED' ELSE 'ISSUED_AFTER_OR_AT_EVENT' END,
  'issued_at',f.issued_at,'actual_event_at',at_event,'verified_at',at_verify,'outcome_known_at',NEW.recorded_at,
  'actual_success',success,'completion_timing',CASE WHEN f.issued_at>=at_event THEN NULL
    WHEN at_event<f.expected_from THEN 'EARLY' WHEN at_event>f.expected_by THEN 'LATE' ELSE 'IN_WINDOW' END,
  'brier_loss',CASE WHEN f.issued_at<at_event THEN (f.success_probability-(success::int))*(f.success_probability-(success::int)) END,
  'causal_assumptions_verified',false,'non_occurrence_verified',false,'learning_established',false,'execution_authorized',false)
 FROM reality_internal.ppf_exact_forecast_v1 f WHERE f.target_event_id=NEW.target_event_id
  AND f.owner_id=(v->>'owner_id')::uuid AND f.target_receipt_sha256=v->>'target_receipt_sha256'
  AND f.target_claim_sha256=v->>'target_claim_sha256' AND f.source_grant_id=(a->>'source_grant_id')::uuid
  AND f.scope_revision=w.scope_revision AND f.grant_activated_at=w.grant_activated_at
 ON CONFLICT DO NOTHING;
 RETURN NEW;
END $score$;
REVOKE ALL ON FUNCTION reality_internal.evaluate_ppf_exact_forecast_from_verifier_v1() FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS ppf_exact_forecast_after_verified_outcome_v1 ON reality_internal.external_universe_verified_readback_v1;
CREATE TRIGGER ppf_exact_forecast_after_verified_outcome_v1
 AFTER INSERT ON reality_internal.external_universe_verified_readback_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.evaluate_ppf_exact_forecast_from_verifier_v1();

-- Current consumers may not reuse a score after the associated evidence
-- was revoked, withdrawn or corrected. Historical rows are not rewritten.
CREATE OR REPLACE FUNCTION reality_internal.read_current_ppf_forecast_evaluation_v1(
 p_owner uuid,p_forecast uuid
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $current_forecast$
 SELECT jsonb_build_object('forecast_id',f.forecast_id,'status',
  CASE WHEN q.evaluation IS NOT NULL THEN q.evaluation->>'status'
       WHEN v.target_event_id IS NOT NULL THEN 'OUTCOME_TIMING_NOT_ESTABLISHED'
       ELSE 'AWAITING_INDEPENDENT_OUTCOME' END,
  'evaluation',q.evaluation,'outcome_receipt_sha256',q.outcome_receipt_sha256,
  'execution_authorized',false,'learning_established',false)
 FROM reality_internal.ppf_exact_forecast_v1 f
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
  f.target_event_id,f.owner_id,f.target_receipt_sha256) w ON true
 JOIN LATERAL (SELECT reality_internal.read_exact_external_outcome_allowance_v1(
  f.owner_id,f.target_event_id,f.target_receipt_sha256) AS value) a ON true
 LEFT JOIN reality_internal.external_universe_verified_readback_v1 v ON v.target_event_id=f.target_event_id
 LEFT JOIN reality_internal.ppf_exact_forecast_evaluation_v1 q ON q.forecast_id=f.forecast_id
 WHERE f.owner_id=p_owner AND f.forecast_id=p_forecast
  AND w.scope_revision=f.scope_revision AND w.grant_activated_at=f.grant_activated_at
  AND a.value->>'source_grant_id'=f.source_grant_id::text AND a.value->>'target_claim_sha256'=f.target_claim_sha256
  AND (v.target_event_id IS NULL OR (v.verifier_readback->>'standing'='CURRENT_VERIFIED'
    AND v.verifier_readback->>'source_ref'=a.value->>'source_ref'
    AND (q.forecast_id IS NULL OR q.outcome_receipt_sha256=v.verifier_readback->>'receipt_sha256')
    AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 u
      WHERE u.owner_id=f.owner_id AND u.target_event_id=f.target_event_id
      AND u.prior_verifier_receipt_sha256=v.verifier_readback->>'receipt_sha256')));
$current_forecast$;
REVOKE ALL ON FUNCTION reality_internal.read_current_ppf_forecast_evaluation_v1(uuid,uuid)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_ppf_inquiry_forecast_offer_v1(
 p_owner uuid,p_event uuid,p_receipt text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $ppf_offer$
 SELECT jsonb_build_object('offer_ref','sha256:'||encode(sha256(convert_to(jsonb_build_array(
    e.event_id,e.evidence_receipt_sha256,s.scope_revision,s.grant_activated_at,a.value->>'source_grant_id',
    least(s.expires_at,(a.value->>'expires_at')::timestamptz),d.expires_at)::text,'UTF8')),'hex'),
   'evidence_id','evidence_1','outcome_claim',e.observation,
   'available_until',to_char(least(s.expires_at,(a.value->>'expires_at')::timestamptz,d.expires_at) AT TIME ZONE 'UTC',
    'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'execution_authorized',false)
 FROM reality_internal.external_business_observation_outbox_v1 e
 JOIN reality_internal.external_observation_source_scope_v1 s ON s.event_id=e.event_id
 JOIN reality_internal.owner_routine_delegations_v1 d ON d.owner_id=e.owner_id
  AND d.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND d.activated_at=s.grant_activated_at
 JOIN LATERAL (SELECT reality_internal.read_exact_external_outcome_allowance_v1(
  e.owner_id,e.event_id,e.evidence_receipt_sha256) AS value) a ON true
 WHERE e.owner_id=p_owner AND e.event_id=p_event AND e.evidence_receipt_sha256=p_receipt
  AND s.forecast_consideration_enabled AND s.revoked_at IS NULL AND d.enabled
  AND a.value->>'source_system'='github-actions' AND d.expires_at>clock_timestamp()
  AND NOT EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 v WHERE v.target_event_id=e.event_id)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.ppf_exact_forecast_v1 v WHERE v.target_event_id=e.event_id);
$ppf_offer$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_inquiry_forecast_offer_v1(uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;


-- Read only the latest score eligible as of this existing signed candidate.
-- It is context for prioritizing an authorized check, not a new wake,
-- an independently established cause, or a transferable lesson.
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_recheck_forecast_context_v1(
 p_owner uuid,p_target uuid,p_verdict text,p_as_of timestamptz
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $forecast_review$
 SELECT jsonb_build_object('verification_ref',q.outcome_receipt_sha256,'expected_from',f.expected_from,
  'expected_by',f.expected_by,'success_probability',f.success_probability,
  'actual_event_at',q.evaluation->'actual_event_at','actual_success',q.evaluation->'actual_success',
  'outcome_known_at',q.evaluation->'outcome_known_at','timing',q.evaluation->>'completion_timing',
  'decision_value_hypothesis',f.basis->>'decision_value','decision_before',f.basis->'decision_before',
  'causal_assumptions',f.basis->'causal_assumptions','causal_assumptions_verified',false,'execution_authorized',false)
 FROM reality_internal.ppf_exact_forecast_v1 f
 JOIN reality_internal.ppf_exact_forecast_evaluation_v1 q ON q.forecast_id=f.forecast_id
 WHERE f.owner_id=p_owner AND f.target_event_id=p_target AND q.outcome_receipt_sha256=p_verdict
  AND q.evaluation->>'status'='SCORED' AND (q.evaluation->>'outcome_known_at')::timestamptz<=p_as_of
  AND reality_internal.read_current_ppf_forecast_evaluation_v1(p_owner,f.forecast_id)->>'status'='SCORED'
 ORDER BY f.issued_at DESC,f.forecast_id LIMIT 1;
$forecast_review$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_recheck_forecast_context_v1(uuid,uuid,text,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;

-- A scored forecast can wake an already admitted investigation even if its
-- earlier observation-delivery notification was lost. Existing judgment and
-- follow-up source permissions remain separate. Neither the score nor a
-- repeat delivery creates an investigation allowance, reads a provider, or
-- establishes a cause or a lesson.
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_forecast_recheck_delivery_v1(
 p_owner uuid,p_target uuid,p_verdict text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $forecast_delivery$
 SELECT CASE WHEN count(*)=1 THEN (jsonb_agg(batch.offer)->0) END
 FROM (
 SELECT jsonb_build_object('status','VERIFIER_FOLLOWUP_READY','execution_authorized',false,'notice',
  jsonb_build_object('kind','VERIFIER_RECHECK_CANDIDATE','owner_id',p_owner,'event_id',c.trigger_event_id,
   'source_ref',src.source_ref,'evidence_receipt_sha256',c.new_evidence_receipt_sha256,
   'verdict_receipt_sha256',c.verdict_receipt_sha256)) AS offer
 FROM reality_internal.external_verifier_recheck_candidate_v1 c
 JOIN reality_internal.external_verifier_recheck_judgment_v1 j
  ON j.trigger_event_id=c.trigger_event_id AND j.verdict_receipt_sha256=c.verdict_receipt_sha256
 JOIN reality_internal.external_observation_source_scope_v1 src ON src.event_id=c.trigger_event_id
  AND src.owner_id=c.owner_id AND src.scope_id=c.source_scope_id AND src.scope_revision=c.source_scope_revision
  AND src.grant_activated_at=c.grant_activated_at AND src.evidence_receipt_sha256=c.new_evidence_receipt_sha256
 JOIN reality_internal.external_outcome_source_allowance_v1 check_grant
  ON check_grant.source_grant_id=j.check_source_grant_id AND check_grant.owner_id=c.owner_id
 JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=c.owner_id
  AND g.enabled AND g.activated_at=c.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
 WHERE c.owner_id=p_owner AND c.previous_event_id=p_target AND c.verdict_receipt_sha256=p_verdict
  AND c.known_at<=clock_timestamp() AND src.revoked_at IS NULL
  AND (src.release_delivery_capability_sha256 IS NOT NULL OR src.business_delivery_capability_sha256 IS NOT NULL)
  AND j.lease_id IS NULL AND j.revoked_at IS NULL AND j.previous_check_allowance_id IS NULL
  AND j.check_cost_units<=j.read_budget_units AND check_grant.revoked_at IS NULL
  AND least(j.expires_at,j.useful_until,src.expires_at,check_grant.expires_at,g.expires_at)
   >clock_timestamp()+j.check_duration_ms*interval '1 millisecond'
  AND ((j.mechanism_check_kind IS NULL AND check_grant.target_observation_id=c.previous_event_id
   AND check_grant.revalidation_of_receipt_sha256=c.verdict_receipt_sha256)
   OR reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL)
  AND reality_internal.read_ppf_recheck_forecast_context_v1(p_owner,p_target,p_verdict,clock_timestamp()) IS NOT NULL
 LIMIT 2 FOR SHARE OF c,j,src,check_grant,g NOWAIT
 ) batch;
$forecast_delivery$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_forecast_recheck_delivery_v1(uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;

ALTER TABLE reality_internal.external_observation_source_scope_v1
 ADD COLUMN IF NOT EXISTS standing_capability_claim_id uuid,
 ADD COLUMN IF NOT EXISTS standing_capability_evidence_fingerprint text;
DO $standing_pair$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_constraint
  WHERE conrelid='reality_internal.external_observation_source_scope_v1'::regclass
   AND conname='external_observation_standing_exact_pair_v1') THEN
  ALTER TABLE reality_internal.external_observation_source_scope_v1
   ADD CONSTRAINT external_observation_standing_exact_pair_v1 CHECK (
    (standing_capability_claim_id IS NULL AND standing_capability_evidence_fingerprint IS NULL)
    OR (standing_capability_claim_id IS NOT NULL AND standing_capability_evidence_fingerprint IS NOT NULL
     AND standing_capability_evidence_fingerprint ~ '^[a-f0-9]{64}$'));
 END IF;
END $standing_pair$;

    THEN jsonb_build_object('intake_packet',p#>>'{advisory_signal,intake_packet}',
     'output_packet',p#>>'{advisory_signal,output_packet}',
     'intake_transformation',p#>>'{advisory_signal,intake_transformation}',
     'output_transformation',p#>>'{advisory_signal,output_transformation}',
     'output_sha256',p#>>'{advisory_signal,output_sha256}') END,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 -- The proposal is separate from the advisory and cannot change its authority.
 IF p?'forecast_proposal' THEN
  proposed_forecast:=p->'forecast_proposal';
  IF offer IS NULL OR jsonb_typeof(proposed_forecast) IS DISTINCT FROM 'object'
   OR octet_length(proposed_forecast::text)>4096
   OR (proposed_forecast-ARRAY['offer_ref','success_probability','expected_from','expected_by','decision_before',
      'decision_value','rationale','causal_assumptions','reconsider_when'])<>'{}'::jsonb
   OR proposed_forecast->>'offer_ref' IS DISTINCT FROM offer->>'offer_ref'
   OR jsonb_typeof(proposed_forecast->'success_probability') IS DISTINCT FROM 'number'
   OR jsonb_typeof(proposed_forecast->'decision_value') IS DISTINCT FROM 'string'
   OR length(btrim(proposed_forecast->>'decision_value')) NOT BETWEEN 1 AND 280
   OR NOT (coalesce(decision->'evidence_ids','[]'::jsonb)?'evidence_1')
   OR EXISTS(SELECT 1 FROM unnest(ARRAY['expected_from','expected_by','decision_before']) AS k
      WHERE coalesce(proposed_forecast->>k,'') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$')
  THEN RETURN NULL; END IF;
  BEGIN
   decision_before:=(proposed_forecast->>'decision_before')::timestamptz;
   forecast_from:=(proposed_forecast->>'expected_from')::timestamptz;
   forecast_by:=(proposed_forecast->>'expected_by')::timestamptz;
  EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
  IF decision_before<=clock_timestamp() OR decision_before>forecast_from OR forecast_by>(offer->>'available_until')::timestamptz
  THEN RETURN NULL; END IF;
  saved_forecast:=reality_internal.record_ppf_exact_forecast_v1(review.claim_id,NULL,anchor.owner_id,id,
   anchor.evidence_receipt_sha256,forecast_from,forecast_by,(proposed_forecast->>'success_probability')::numeric,
   (proposed_forecast-ARRAY['offer_ref','success_probability','expected_from','expected_by'])||
   jsonb_build_object('advisory_receipt_sha256',receipt,'snapshot_sha256',fingerprint));
  IF saved_forecast IS NULL THEN RETURN NULL; END IF;
  common:=common||jsonb_build_object('forecast_id',saved_forecast->'forecast_id');
 END IF;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common,
  basis_verifier_receipts=reality_internal.ppf_inquiry_basis_verifier_receipts_v1(experiences,prior)
 WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;


-- One independent correction, one affected decision, one bounded new inquiry.
-- A delivery carries an identity only. It cannot request a source read or authorize work.
ALTER TABLE reality_internal.external_universe_verdict_reconsideration_v1
 ADD COLUMN IF NOT EXISTS wake_id uuid NOT NULL DEFAULT pg_catalog.gen_random_uuid(),
 ADD COLUMN IF NOT EXISTS claim_id uuid,
 ADD COLUMN IF NOT EXISTS claim_until timestamptz,
 ADD COLUMN IF NOT EXISTS receipt jsonb;
CREATE UNIQUE INDEX IF NOT EXISTS external_universe_verdict_wake_id_v1
 ON reality_internal.external_universe_verdict_reconsideration_v1(wake_id);

CREATE OR REPLACE FUNCTION reality_internal.external_universe_verdict_wake_v1(
 p_owner uuid,p_channel uuid,p_revision text,p_phase text,p jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $wake$
DECLARE pending reality_internal.external_universe_verdict_reconsideration_v1%rowtype;
 c reality_internal.external_outcome_verdict_correction_v1%rowtype;
 original reality_internal.external_business_observation_outbox_v1%rowtype;
 previous reality_internal.external_universe_inquiry_v1%rowtype;
 w record; target record; delegated record; allowed record; stamp timestamptz;
 base jsonb; observed jsonb; advisory jsonb; answer jsonb; raw text; claim uuid;
BEGIN
 IF coalesce(p_phase,'') NOT IN ('claim','read','record') OR jsonb_typeof(p) IS DISTINCT FROM 'object'
  OR p->>'kind' IS DISTINCT FROM 'VERIFIED_VERDICT_CORRECTION' OR p->>'owner_id' IS DISTINCT FROM p_owner::text
  OR coalesce(p->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 SELECT * INTO pending FROM reality_internal.external_universe_verdict_reconsideration_v1 WHERE wake_id=(p->>'event_id')::uuid;
 IF NOT FOUND OR pending.source_scope_id IS DISTINCT FROM p_channel
  OR pending.source_scope_revision IS DISTINCT FROM p_revision
  OR (p ? 'affected_event_id' AND p->>'affected_event_id' IS DISTINCT FROM pending.decision_event_id::text)
 THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.external_outcome_verdict_correction_v1 WHERE correction_id=pending.correction_id;
 IF NOT FOUND OR c.owner_id IS DISTINCT FROM p_owner OR c.receipt_sha256 IS DISTINCT FROM p->>'evidence_receipt_sha256' THEN RETURN NULL; END IF;
 SELECT * INTO original FROM reality_internal.external_business_observation_outbox_v1 WHERE event_id=pending.decision_event_id;
 IF NOT FOUND OR original.owner_id IS DISTINCT FROM p_owner OR original.source_ref IS DISTINCT FROM p->>'source_ref' THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(
   original.event_id,p_owner,original.evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO target FROM reality_internal.read_external_observation_source_scope_v1(
   c.target_event_id,p_owner,c.proof->>'target_receipt_sha256');
 IF NOT FOUND OR w.scope_id IS DISTINCT FROM p_channel OR target.scope_id IS DISTINCT FROM p_channel
  OR w.scope_revision IS DISTINCT FROM p_revision OR target.scope_revision IS DISTINCT FROM p_revision
  OR w.grant_activated_at IS DISTINCT FROM pending.grant_activated_at
  OR target.grant_activated_at IS DISTINCT FROM pending.grant_activated_at THEN RETURN NULL; END IF;
 SELECT * INTO delegated FROM reality_internal.owner_routine_delegations_v1
 WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
  AND activated_at=pending.grant_activated_at AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO allowed FROM reality_internal.external_outcome_source_allowance_v1
 WHERE source_grant_id=c.source_grant_id AND owner_id=p_owner AND revoked_at IS NULL FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 superseding
    WHERE superseding.target_event_id=c.target_event_id AND superseding.prior_verifier_receipt_sha256=c.receipt_sha256)
  OR NOT EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 root
    WHERE root.target_event_id=c.target_event_id AND root.verifier_readback->>'standing'='CURRENT_VERIFIED')
 THEN RETURN NULL; END IF;
 SELECT * INTO previous FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=original.event_id;
 IF NOT FOUND OR previous.receipt->>'decision_receipt_sha256' IS DISTINCT FROM pending.decision_receipt_sha256
  OR previous.receipt->>'owner_id' IS DISTINCT FROM p_owner::text
  OR previous.receipt->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED' THEN RETURN NULL; END IF;
 SELECT * INTO pending FROM reality_internal.external_universe_verdict_reconsideration_v1
 WHERE correction_id=c.correction_id AND decision_event_id=original.event_id FOR UPDATE;
 stamp:=clock_timestamp();
 IF least(w.expires_at,target.expires_at,delegated.expires_at,allowed.expires_at)<=stamp THEN RETURN NULL; END IF;
 base:=jsonb_build_object('event_id',pending.wake_id,'owner_id',p_owner,'kind','VERIFIED_VERDICT_CORRECTION',
  'source_ref',original.source_ref,'evidence_receipt_sha256',c.receipt_sha256,
  'read_only',true,'installation_authorized',false,'execution_authorized',false,
  'external_actions_authorized',false,'production_changed',false);
 IF p_phase='claim' THEN
  IF pending.receipt IS NOT NULL THEN RETURN pending.receipt; END IF;
  IF pending.claim_until>stamp THEN RETURN base||jsonb_build_object('status','UNIVERSE_EXTERNAL_INQUIRY_BUSY'); END IF;
  -- An interrupted model attempt is not safe to repeat without new authority.
  IF pending.claim_id IS NOT NULL THEN RETURN NULL; END IF;
  UPDATE reality_internal.owner_routine_delegations_v1 SET
   daily_reserved=(CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)+1,
   daily_date=current_date,last_reserved_at=stamp,updated_at=stamp
  WHERE owner_id=p_owner AND enabled AND activated_at=delegated.activated_at AND expires_at>stamp
   AND (CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)<max_daily_inquiries;
  IF NOT FOUND THEN RETURN NULL; END IF;
  claim:=pg_catalog.gen_random_uuid();
  UPDATE reality_internal.external_universe_verdict_reconsideration_v1 SET claim_id=claim,claim_until=stamp+interval '2 minutes'
   WHERE wake_id=pending.wake_id;
  RETURN base||jsonb_build_object('status','UNIVERSE_EVIDENCE_WAKE_LEASED','claim_id',claim,
   'scope','EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1','model_inquiry_authorized',true,'follow_up_model_reserved',false);
 END IF;
 IF pending.receipt IS NOT NULL OR pending.claim_id IS NULL OR pending.claim_until<=stamp
  OR p->>'claim_id' IS DISTINCT FROM pending.claim_id::text THEN RETURN NULL; END IF;
 IF p_phase='read' THEN
  SELECT jsonb_build_object('owner_id',p_owner,'source_ref',original.source_ref,
    'observation_receipt_sha256',c.receipt_sha256,'evidence_basis_sha256',c.proof->>'target_claim_sha256',
    'source_read_authorized',true,'known_at',c.known_at,
    'verdict_correction',jsonb_build_object('kind','INDEPENDENT_VERDICT_CORRECTION',
     'correction_receipt_sha256',c.receipt_sha256,'superseded_receipt_sha256',c.prior_verifier_receipt_sha256,
     'affected_decision_receipt_sha256',pending.decision_receipt_sha256,'known_at',c.known_at,
     'verified_at',c.proof->>'verified_at','exact_claim',o.observation,
     'disposition',CASE c.proof->>'outcome_check' WHEN 'MATCH' THEN 'CONFIRMED' ELSE 'DISPROVEN' END))
  INTO observed FROM reality_internal.external_business_observation_outbox_v1 o WHERE event_id=c.target_event_id;
  advisory:=jsonb_build_object('owner_id',p_owner,'source_ref',original.source_ref,'read_only',true,
    'execution_authorized',false,'independently_verified',false,'anchor_receipt_sha256',original.evidence_receipt_sha256,
    'decision_receipt_sha256',pending.decision_receipt_sha256,'known_at',previous.receipt->>'recorded_at',
    'findings',previous.receipt#>'{decision,findings}');
  RETURN base||jsonb_build_object('status','UNIVERSE_EVIDENCE_WAKE_CURRENT','claim_id',pending.claim_id,
   'model_inquiry_authorized',true,'observations',jsonb_build_array(observed),'prior_findings',advisory);
 END IF;
 raw:=p->>'decision_text';
 IF p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM pending.decision_receipt_sha256
  OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$' OR coalesce(octet_length(raw),0) NOT BETWEEN 2 AND 10000
  OR 'sha256:'||encode(sha256(convert_to(raw,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 BEGIN answer:=raw::jsonb; EXCEPTION WHEN invalid_text_representation THEN RETURN NULL; END;
 IF jsonb_typeof(answer) IS DISTINCT FROM 'object' OR coalesce(answer->>'mode','') NOT IN ('suggest','defer')
  OR jsonb_typeof(answer->'evidence_ids') IS DISTINCT FROM 'array'
  OR NOT (answer->'evidence_ids' @> '["evidence_1"]') THEN RETURN NULL; END IF;
 base:=base||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',pending.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'prior_advisory_receipt_sha256',pending.decision_receipt_sha256,'decision',answer,
  'recorded_at',to_char(stamp AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'decision_receipt_sha256','sha256:'||encode(sha256(convert_to(jsonb_build_array(pending.wake_id,
    c.receipt_sha256,pending.decision_receipt_sha256,p->>'basis_sha256',p->>'decision_sha256')::text,'UTF8')),'hex'));
 UPDATE reality_internal.external_universe_verdict_reconsideration_v1 SET receipt=base WHERE wake_id=pending.wake_id;
 RETURN base;
END $wake$;
REVOKE ALL ON FUNCTION reality_internal.external_universe_verdict_wake_v1(uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

-- Exact installation binding for a hosted isolate. An administrator may
-- provision this independently of owner consent, but it cannot create or
-- extend a provider watch or an evidence-only delegation. No OAuth values
-- are stored here or returned by this RPC.
CREATE TABLE IF NOT EXISTS reality_internal.isolate_external_universe_delivery_v1(
 singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),
 capability_sha256 text NOT NULL CHECK(capability_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 owner_id uuid NOT NULL,
 channel_id uuid NOT NULL REFERENCES reality_internal.calendar_evidence_watch_v1(channel_id),
 channel_revision text NOT NULL CHECK(channel_revision ~ '^sha256:[0-9a-f]{64}$'),
 expires_at timestamptz NOT NULL
);
ALTER TABLE reality_internal.isolate_external_universe_delivery_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_external_universe_delivery_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_isolate_external_universe_delivery_v1(
 p_capability text,p_owner uuid,p_channel uuid,p_path text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $fn$
DECLARE scope reality_internal.isolate_external_universe_delivery_v1%rowtype;
 requested_event uuid;
BEGIN
 IF p_owner IS NULL OR p_channel IS NULL OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR pg_catalog.jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO scope FROM reality_internal.isolate_external_universe_delivery_v1
 WHERE singleton AND owner_id=p_owner AND channel_id=p_channel AND expires_at>pg_catalog.clock_timestamp()
  AND capability_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- Use the same lock order as delivery and inquiry; never validate one
 -- revision and then hand off to a replaced or revoked watch.
 PERFORM 1 FROM reality_internal.calendar_evidence_watch_v1 w
 WHERE w.channel_id=scope.channel_id AND w.owner_id=scope.owner_id
  AND w.channel_revision=scope.channel_revision AND w.revoked_at IS NULL FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_path='calendar' AND p_phase IN ('read','enqueue','lease','access','commit','dispatch','ack','cursor_expired') THEN
  RETURN reality_internal.calendar_evidence_delivery_v1(p_phase,p_channel,p_payload);
 END IF;
 IF p_path='universe' AND p_phase IN ('claim','read','record','fresh_reserve','fresh_current','fresh_access','fresh_commit')
  AND p_payload->>'owner_id'=p_owner::text
  AND coalesce(p_payload->>'event_id','') ~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' THEN
  IF p_payload->>'kind'='VERIFIED_VERDICT_CORRECTION' THEN
   RETURN reality_internal.external_universe_verdict_wake_v1(p_owner,p_channel,scope.channel_revision,p_phase,p_payload);
  END IF;
  requested_event:=(p_payload->>'event_id')::uuid;
  IF EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 o
    JOIN reality_internal.calendar_evidence_wake_v1 w ON w.wake_sha256=o.intake_wake_sha256
    WHERE o.event_id=requested_event AND o.owner_id=p_owner AND w.channel_id=scope.channel_id
     AND w.envelope->>'channel_revision'=scope.channel_revision) THEN
   RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload);
  END IF;
 END IF;
 RETURN NULL;
END $fn$;
REVOKE ALL ON FUNCTION public.reality_isolate_external_universe_delivery_v1(text,uuid,uuid,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_external_universe_delivery_v1(text,uuid,uuid,text,text,jsonb) TO service_role;


-- The independently hosted verifier has a separate, exact transport
-- attestation. No business ingress, deadline, model or Chat credential may
-- select this binding. It neither creates nor extends the source allowance.
CREATE TABLE IF NOT EXISTS reality_internal.isolate_external_outcome_verifier_v1(
 capability_sha256 text PRIMARY KEY CHECK(capability_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 source_grant_id uuid NOT NULL REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id),
 expires_at timestamptz NOT NULL,
 revoked_at timestamptz
);
ALTER TABLE reality_internal.isolate_external_outcome_verifier_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_external_outcome_verifier_v1 FROM PUBLIC,anon,authenticated,service_role;

-- This adapter is reachable only through the prebound independent verifier.
-- A normal check cannot turn itself into a correction or publish a wake.
ALTER TABLE reality_internal.external_universe_verdict_reconsideration_v1
 ADD COLUMN IF NOT EXISTS published_at timestamptz;
CREATE OR REPLACE FUNCTION reality_internal.isolate_verifier_correction_v1(
 p_grant uuid,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $host_correction$
DECLARE grant_scope reality_internal.external_outcome_source_allowance_v1%rowtype;
 watch record; target jsonb; allowance jsonb; attempted jsonb; result jsonb; c reality_internal.external_outcome_verdict_correction_v1%rowtype;
BEGIN
 IF p_phase='record' THEN
  SELECT * INTO watch FROM reality_internal.read_external_observation_source_scope_v1(p_target,p_owner,p_receipt);
  IF NOT FOUND THEN RETURN NULL; END IF;
  PERFORM 1 FROM reality_internal.owner_routine_delegations_v1 WHERE owner_id=p_owner
   AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND activated_at=watch.grant_activated_at
   AND enabled AND expires_at>clock_timestamp() FOR UPDATE;
  IF NOT FOUND THEN RETURN NULL; END IF;
 END IF;
 target:=reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 IF target IS NULL THEN RETURN NULL; END IF;
 SELECT * INTO grant_scope FROM reality_internal.external_outcome_source_allowance_v1
 WHERE source_grant_id=p_grant AND owner_id=p_owner AND target_observation_id=p_target AND target_receipt_sha256=p_receipt
  AND revalidation_of_receipt_sha256 IS NOT NULL AND revoked_at IS NULL AND expires_at>clock_timestamp()
  AND target_claim_sha256=target->>'target_claim_sha256' AND source_system<>target->>'target_source_system'
  AND source_ref<>target->>'target_source_ref' FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 allowance:=jsonb_build_object('owner_id',p_owner,'target_observation_id',p_target,'target_receipt_sha256',p_receipt,
  'source_grant_id',p_grant,'source_system',grant_scope.source_system,'source_ref',grant_scope.source_ref,
  'target_claim_sha256',grant_scope.target_claim_sha256,'expires_at',grant_scope.expires_at,
  'status','CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE','read_only',true,
  'source_read_authorized',true,'execution_authorized',false);
 IF p_phase='target' AND p_payload='{}' THEN RETURN target; END IF;
 IF p_phase='allowance' AND p_payload='{}' THEN RETURN allowance; END IF;
 IF p_phase='record' AND p_payload->'allowance'=allowance THEN
  attempted:=reality_internal.append_external_outcome_correction_v1(p_owner,p_target,p_grant,p_payload->'proof');
  IF attempted IS NULL THEN RETURN NULL; END IF;
 END IF;
 SELECT * INTO c FROM reality_internal.external_outcome_verdict_correction_v1 WHERE source_grant_id=p_grant;
 IF p_phase='replay' AND p_payload=allowance THEN
  result:=allowance-'status'-'expires_at';
  IF NOT FOUND THEN RETURN result||jsonb_build_object('status','EXTERNAL_OUTCOME_NO_RECORDED_VERIFICATION'); END IF;
  RETURN result||jsonb_build_object('status','EXTERNAL_OUTCOME_PREVIOUSLY_VERIFIED',
   'verification_id',c.correction_id,'receipt_sha256',c.receipt_sha256);
 END IF;
 IF c.correction_id IS NULL THEN RETURN NULL; END IF;
 IF p_phase='dispatch' AND p_payload->>'receipt_sha256'=c.receipt_sha256 THEN
  SELECT coalesce(jsonb_agg(x.event),'[]'::jsonb) INTO result FROM (
   SELECT jsonb_build_object('event_id',pending.wake_id,'owner_id',p_owner,'kind','VERIFIED_VERDICT_CORRECTION',
    'source_ref',d.source_ref,'evidence_receipt_sha256',c.receipt_sha256,'affected_event_id',d.event_id) AS event
   FROM reality_internal.external_universe_verdict_reconsideration_v1 pending
   JOIN reality_internal.external_business_observation_outbox_v1 d
    ON d.event_id=pending.decision_event_id AND d.owner_id=p_owner
   WHERE pending.correction_id=c.correction_id AND pending.published_at IS NULL AND pending.receipt IS NULL
    AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 successor
     WHERE successor.target_event_id=c.target_event_id AND successor.prior_verifier_receipt_sha256=c.receipt_sha256)
   ORDER BY pending.wake_id LIMIT 16
  ) x;
  RETURN jsonb_build_object('status','CORRECTION_WAKES_READY','receipt_sha256',c.receipt_sha256,
   'wakes',result,'execution_authorized',false);
 END IF;
 IF p_phase='ack' AND p_payload->>'receipt_sha256'=c.receipt_sha256 THEN
  UPDATE reality_internal.external_universe_verdict_reconsideration_v1
  SET published_at=coalesce(published_at,clock_timestamp())
  WHERE correction_id=c.correction_id AND wake_id::text=p_payload->>'wake_id';
  IF FOUND THEN RETURN jsonb_build_object('status','CORRECTION_WAKE_PUBLISHED','execution_authorized',false); END IF;
 END IF;
 IF p_phase='record' AND attempted IS NOT NULL THEN
  RETURN (c.proof-'outcome_check')||jsonb_build_object('schema','reality-independent-external-outcome-readback-v1',
   'standing','CURRENT_VERIFIED','verification_id',c.correction_id,'receipt_sha256',c.receipt_sha256,
   'disposition',CASE c.proof->>'outcome_check' WHEN 'MATCH' THEN 'CONFIRMED' ELSE 'DISPROVEN' END);
 END IF;
 RETURN NULL;
END $host_correction$;
REVOKE ALL ON FUNCTION reality_internal.isolate_verifier_correction_v1(uuid,uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;


-- An advisory can use only its already approved exact source grant. Reserve
-- one actual provider attempt independently of the model lease. Do not
-- silently retry a provider read after losing an in-flight acknowledgment.
CREATE UNIQUE INDEX IF NOT EXISTS external_verifier_recheck_source_once_v1
 ON reality_internal.external_verifier_recheck_judgment_v1(check_source_grant_id);
CREATE OR REPLACE FUNCTION reality_internal.isolate_adaptive_verifier_check_v1(
 p_grant uuid,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $adaptive$
DECLARE
 c reality_internal.external_verifier_recheck_candidate_v1%rowtype;
 j reality_internal.external_verifier_recheck_judgment_v1%rowtype;
 g reality_internal.external_outcome_source_allowance_v1%rowtype;
 before_row reality_internal.external_universe_verified_readback_v1%rowtype;
 new_scope record; old_scope record; grant_until timestamptz; expires timestamptz;
 stamp timestamptz; out jsonb; proof jsonb; expected_check text; prior_check text;
 evidence_origin text; common_origin boolean; mechanism_offer jsonb; mechanism boolean; original_receipt text; a jsonb;
BEGIN
 IF p_phase NOT IN ('adaptive_admit','adaptive_target','adaptive_allowance','adaptive_replay','adaptive_record','adaptive_unresolved','adaptive_followup')
  OR (p_payload-ARRAY['trigger_event_id','verdict_receipt_sha256','check_lease_id','operation'])<>'{}'::jsonb
  OR coalesce(p_payload->>'trigger_event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  OR coalesce(p_payload->>'verdict_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.external_verifier_recheck_candidate_v1
  WHERE owner_id=p_owner AND trigger_event_id=(p_payload->>'trigger_event_id')::uuid
   AND verdict_receipt_sha256=p_payload->>'verdict_receipt_sha256';
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO new_scope FROM reality_internal.read_external_observation_source_scope_v1(
   c.trigger_event_id,p_owner,c.new_evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO before_row FROM reality_internal.external_universe_verified_readback_v1 WHERE target_event_id=c.previous_event_id;
 IF NOT FOUND THEN RETURN NULL; END IF;
 original_receipt:=before_row.verifier_readback->>'target_receipt_sha256';
 SELECT * INTO old_scope FROM reality_internal.read_external_observation_source_scope_v1(c.previous_event_id,p_owner,original_receipt);
 IF NOT FOUND OR new_scope.scope_id IS DISTINCT FROM c.source_scope_id
  OR new_scope.scope_revision IS DISTINCT FROM c.source_scope_revision
  OR new_scope.grant_activated_at IS DISTINCT FROM c.grant_activated_at
  OR old_scope.scope_id IS DISTINCT FROM c.source_scope_id
  OR old_scope.scope_revision IS DISTINCT FROM c.source_scope_revision
  OR old_scope.grant_activated_at IS DISTINCT FROM c.grant_activated_at THEN RETURN NULL; END IF;
 SELECT expires_at INTO grant_until FROM reality_internal.owner_routine_delegations_v1
  WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
   AND activated_at=c.grant_activated_at AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO j FROM reality_internal.external_verifier_recheck_judgment_v1
  WHERE trigger_event_id=c.trigger_event_id AND verdict_receipt_sha256=c.verdict_receipt_sha256
   AND check_source_grant_id=p_grant AND revoked_at IS NULL AND receipt->>'status'='RECHECK_RECOMMENDED'
   AND receipt->'execution_authorized'='false'::jsonb AND receipt->'external_read_authorized'='false'::jsonb
   FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO g FROM reality_internal.external_outcome_source_allowance_v1
  WHERE source_grant_id=p_grant AND owner_id=p_owner AND target_observation_id=p_target
   AND target_receipt_sha256=p_receipt
   AND revoked_at IS NULL FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 mechanism:=j.mechanism_check_kind IS NOT NULL;
 IF mechanism THEN
  mechanism_offer:=reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id);
  IF mechanism_offer IS NULL OR j.receipt#>>'{dependency_hypothesis,kind}' IS DISTINCT FROM j.mechanism_check_kind
  THEN RETURN NULL; END IF;
 ELSIF p_target<>c.previous_event_id OR p_receipt IS DISTINCT FROM original_receipt
  OR g.revalidation_of_receipt_sha256 IS DISTINCT FROM c.verdict_receipt_sha256 THEN RETURN NULL; END IF;
 expected_check:='sha256:'||encode(sha256(convert_to(
  jsonb_build_array(j.allowance_id,g.source_grant_id,c.verdict_receipt_sha256)::text,'UTF8')),'hex');
 IF j.receipt->>'check_ref' IS DISTINCT FROM expected_check THEN RETURN NULL; END IF;
 stamp:=clock_timestamp();
 expires:=least(j.expires_at,j.useful_until,g.expires_at,old_scope.expires_at,new_scope.expires_at,grant_until,(mechanism_offer->>'scope_expires_at')::timestamptz);
 IF expires<=stamp THEN RETURN NULL; END IF;
 IF j.previous_check_allowance_id IS NOT NULL AND
    reality_internal.read_verifier_followup_basis_v1(j.allowance_id) IS NULL THEN RETURN NULL; END IF;
 IF p_phase='adaptive_followup' THEN
  IF p_payload?'check_lease_id' OR p_payload?'operation' OR
     coalesce(j.check_receipt->>'status','') NOT IN ('ADAPTIVE_CHECK_UNRESOLVED','ADAPTIVE_CHECK_VERDICT_UNCHANGED')
  THEN RETURN NULL; END IF;
  RETURN (SELECT jsonb_build_object('status','VERIFIER_FOLLOWUP_READY','execution_authorized',false,'notice',
   jsonb_build_object('kind','VERIFIER_RECHECK_CANDIDATE','owner_id',p_owner,'event_id',k.trigger_event_id,
    'source_ref',b.source_ref,'evidence_receipt_sha256',k.new_evidence_receipt_sha256,
    'verdict_receipt_sha256',k.verdict_receipt_sha256))
   FROM reality_internal.external_verifier_recheck_judgment_v1 n
   JOIN reality_internal.external_verifier_recheck_candidate_v1 k
    ON k.trigger_event_id=n.trigger_event_id AND k.verdict_receipt_sha256=n.verdict_receipt_sha256
   JOIN reality_internal.external_observation_source_scope_v1 b ON b.event_id=k.trigger_event_id
   JOIN reality_internal.external_outcome_source_allowance_v1 g2 ON g2.source_grant_id=n.check_source_grant_id
   JOIN reality_internal.external_universe_verified_readback_v1 v ON v.target_event_id=c.previous_event_id
   WHERE n.previous_check_allowance_id=j.allowance_id AND n.lease_id IS NULL
     AND b.revoked_at IS NULL AND b.owner_id=p_owner AND b.scope_id=k.source_scope_id
     AND b.scope_revision=k.source_scope_revision AND b.grant_activated_at=k.grant_activated_at
     AND b.evidence_receipt_sha256=k.new_evidence_receipt_sha256
     AND (b.release_delivery_capability_sha256 IS NOT NULL OR b.business_delivery_capability_sha256 IS NOT NULL)
     AND v.verifier_readback->>'standing'='CURRENT_VERIFIED' AND v.verifier_readback->>'receipt_sha256'=k.verdict_receipt_sha256
     AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 r
       WHERE r.target_event_id=c.previous_event_id AND r.prior_verifier_receipt_sha256=k.verdict_receipt_sha256)
     AND least(n.expires_at,n.useful_until,b.expires_at,g2.expires_at,grant_until)
       >clock_timestamp()+n.check_duration_ms*interval '1 millisecond'
     AND reality_internal.read_verifier_followup_basis_v1(n.allowance_id) IS NOT NULL);
 END IF;
 IF p_phase='adaptive_admit' AND j.check_receipt IS NOT NULL THEN
  RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RECOVERED','result',j.check_receipt);
 END IF;
 SELECT * INTO before_row FROM reality_internal.external_universe_verified_readback_v1
  WHERE target_event_id=c.previous_event_id;
 IF NOT FOUND OR before_row.verifier_readback->>'standing' IS DISTINCT FROM 'CURRENT_VERIFIED'
  OR before_row.verifier_readback->>'receipt_sha256' IS DISTINCT FROM c.verdict_receipt_sha256
  OR (NOT mechanism AND before_row.verifier_readback->>'target_claim_sha256' IS DISTINCT FROM g.target_claim_sha256)
  OR EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 r
    WHERE r.target_event_id=c.previous_event_id AND r.prior_verifier_receipt_sha256=c.verdict_receipt_sha256)
 THEN RETURN NULL; END IF;
 IF p_phase='adaptive_admit' THEN
  IF (mechanism AND EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 v
      WHERE v.target_event_id=p_target)) OR j.check_lease_id IS NOT NULL OR j.check_cost_units>j.read_budget_units
   OR expires<=stamp+j.check_duration_ms*interval '1 millisecond' THEN RETURN NULL; END IF;
  j.check_lease_id:=pg_catalog.gen_random_uuid();
  UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET
   check_lease_id=j.check_lease_id,check_started_at=stamp,check_lease_until=least(expires,stamp+interval '45 seconds')
   WHERE allowance_id=j.allowance_id;
  RETURN jsonb_build_object('status','ADAPTIVE_CHECK_LEASED','check_lease_id',j.check_lease_id);
 END IF;
 IF j.check_lease_id IS NULL OR p_payload->>'check_lease_id' IS DISTINCT FROM j.check_lease_id::text
  OR j.check_lease_until<=stamp OR j.check_receipt IS NOT NULL THEN RETURN NULL; END IF;
 IF p_phase='adaptive_unresolved' THEN
  IF coalesce(p_payload#>>'{operation,status}','') NOT IN ('EXTERNAL_OUTCOME_NOT_ESTABLISHED','EXTERNAL_OUTCOME_READ_BASIS_CHANGED')
    OR ((p_payload->'operation')?'reason' AND
      (p_payload#>>'{operation,status}' IS DISTINCT FROM 'EXTERNAL_OUTCOME_NOT_ESTABLISHED' OR
       coalesce(p_payload#>>'{operation,reason}','') NOT IN ('SOURCE_PENDING','SOURCE_INCONCLUSIVE','SOURCE_RECORD_AMBIGUOUS')))
  THEN RETURN NULL; END IF;
  out:=jsonb_strip_nulls(jsonb_build_object('status','ADAPTIVE_CHECK_UNRESOLVED','execution_authorized',false,
    'source_assessment_reason',p_payload#>>'{operation,reason}',
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint));
 ELSIF mechanism THEN
  -- Existing independent readback, but with the mechanism as its own
  -- exact target. Never call the original-claim correction routine here.
  a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
  IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM p_grant::text THEN RETURN NULL; END IF;
  IF p_phase='adaptive_target' THEN
   RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
  ELSIF p_phase='adaptive_allowance' THEN RETURN a;
  ELSIF p_phase='adaptive_replay' THEN RETURN NULL; -- a separate older verdict cannot serve as the new check
  ELSIF p_phase='adaptive_record' THEN
   proof:=p_payload#>'{operation,proof}';
   IF a IS DISTINCT FROM p_payload#>'{operation,allowance}' OR octet_length(proof::text)>4096
    OR proof->>'source_receipt_sha256'=before_row.verifier_readback->>'source_receipt_sha256'
    OR EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 v WHERE v.target_event_id=p_target)
   THEN RETURN NULL; END IF;
   BEGIN
    IF coalesce(proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
     OR (proof->>'verified_at')::timestamptz<j.check_started_at
     OR (proof->>'verified_at')::timestamptz>stamp
    THEN RETURN NULL; END IF;
   EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
   out:=reality_internal.record_external_outcome_under_allowance_v1(p_owner,p_target,proof,a);
   IF out IS NULL THEN RETURN NULL; END IF;
   INSERT INTO reality_internal.external_verifier_dependency_evidence_v1(
    successor_allowance_id,hypothesis_sha256,mechanism_event_id,mechanism_verdict_sha256,mechanism_source_grant_id)
   SELECT n.allowance_id,'sha256:'||encode(sha256(convert_to((j.receipt->'dependency_hypothesis')::text,'UTF8')),'hex'),
    p_target,out->>'receipt_sha256',p_grant
   FROM reality_internal.external_verifier_recheck_judgment_v1 n
   WHERE n.previous_check_allowance_id=j.allowance_id AND n.revoked_at IS NULL
   ON CONFLICT DO NOTHING;
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_VERDICT_UNCHANGED','source_assessment_reason','DEPENDENCY_CLAIM_CHECKED',
    'source_receipt_sha256',proof->>'source_receipt_sha256','mechanism_verdict_sha256',out->>'receipt_sha256',
    'source_ref',g.source_ref,'verified_at',proof->>'verified_at','execution_authorized',false,
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RESULT_RECORDED','result',out);
  END IF;
  RETURN NULL;
 ELSIF p_phase='adaptive_record' THEN
  proof:=p_payload#>'{operation,proof}';
  IF jsonb_typeof(proof) IS DISTINCT FROM 'object' OR
    reality_internal.isolate_verifier_correction_v1(p_grant,p_owner,p_target,p_receipt,'allowance','{}')
       IS DISTINCT FROM p_payload#>'{operation,allowance}' THEN RETURN NULL; END IF;
  BEGIN
   IF coalesce(proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
    OR (proof->>'verified_at')::timestamptz<j.check_started_at
    OR (proof->>'verified_at')::timestamptz>stamp THEN RETURN NULL; END IF;
  EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
  prior_check:=CASE before_row.verifier_readback->>'disposition' WHEN 'CONFIRMED' THEN 'MATCH' WHEN 'DISPROVEN' THEN 'CONTRADICTS' END;
  IF prior_check IS NULL THEN RETURN NULL; END IF;
  -- Validate the scoped proof before interpreting agreement, contradiction, or reuse.
   IF coalesce(proof->>'outcome_check','') NOT IN ('MATCH','CONTRADICTS')
    OR proof->>'schema' IS DISTINCT FROM 'reality-independent-outcome-source-readback-v1'
    OR proof->>'owner_id' IS DISTINCT FROM p_owner::text OR proof->>'target_observation_id' IS DISTINCT FROM p_target::text
    OR proof->>'target_receipt_sha256' IS DISTINCT FROM p_receipt OR proof->>'target_claim_sha256' IS DISTINCT FROM g.target_claim_sha256
    OR proof->>'source_system' IS DISTINCT FROM g.source_system OR proof->>'source_ref' IS DISTINCT FROM g.source_ref
    OR proof->'read_only' IS DISTINCT FROM 'true'::jsonb OR proof->'source_read_authorized' IS DISTINCT FROM 'true'::jsonb
    OR proof->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
    OR octet_length(proof::text)>4096
    OR coalesce(proof->>'source_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$'
    OR proof->>'source_receipt_sha256'=p_receipt
    OR proof->>'source_receipt_sha256'=before_row.verifier_readback->>'source_receipt_sha256'
    OR coalesce(proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
   THEN RETURN NULL; END IF;
  IF EXISTS(
   WITH RECURSIVE earlier(allowance_id,previous_id,result) AS (
    SELECT prior.allowance_id,prior.previous_check_allowance_id,prior.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 prior
     WHERE prior.allowance_id=j.previous_check_allowance_id
    UNION
    SELECT prior.allowance_id,prior.previous_check_allowance_id,prior.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 prior JOIN earlier e ON prior.allowance_id=e.previous_id
   )
   SELECT 1 FROM earlier WHERE result->>'source_receipt_sha256'=proof->>'source_receipt_sha256'
  ) THEN
   -- Preserve what was reported, including a contradiction, but do not
   -- count the same source receipt as new independent evidence.
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_UNRESOLVED','execution_authorized',false,
    'source_assessment_reason','SOURCE_RECEIPT_REUSED','reported_outcome_check',proof->>'outcome_check',
    'source_ref',g.source_ref,'source_receipt_sha256',proof->>'source_receipt_sha256','verified_at',proof->>'verified_at',
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RESULT_RECORDED','result',out);
  END IF;
  evidence_origin:=reality_internal.read_verifier_evidence_origin_v1(
   p_owner,p_target,c.source_scope_revision,c.grant_activated_at,proof->>'source_receipt_sha256',stamp);
  IF evidence_origin IS NOT NULL THEN
   WITH RECURSIVE earlier(allowance_id,previous_id,result) AS (
    SELECT x.allowance_id,x.previous_check_allowance_id,x.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 x WHERE x.allowance_id=j.previous_check_allowance_id
    UNION
    SELECT x.allowance_id,x.previous_check_allowance_id,x.check_receipt
     FROM reality_internal.external_verifier_recheck_judgment_v1 x JOIN earlier e ON x.allowance_id=e.previous_id
   ), considered(receipt) AS (
    SELECT p_receipt UNION SELECT before_row.verifier_readback->>'source_receipt_sha256'
    UNION SELECT result->>'source_receipt_sha256' FROM earlier
   )
   SELECT EXISTS(SELECT 1 FROM considered WHERE receipt IS NOT NULL AND
    reality_internal.read_verifier_evidence_origin_v1(
     p_owner,p_target,c.source_scope_revision,c.grant_activated_at,receipt,stamp)=evidence_origin)
   INTO common_origin;
  END IF;
  IF common_origin IS TRUE THEN
   -- A different receipt and a different provider do not constitute another
   -- source when the independently recorded ancestry converges.
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_UNRESOLVED','execution_authorized',false,
    'source_assessment_reason','SOURCE_COMMON_ORIGIN','evidence_origin_status','COMMON_RECORDED_ORIGIN',
    'origin_receipt_sha256',evidence_origin,'reported_outcome_check',proof->>'outcome_check',
    'source_ref',g.source_ref,'source_receipt_sha256',proof->>'source_receipt_sha256','verified_at',proof->>'verified_at',
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_RESULT_RECORDED','result',out);
  END IF;
  IF proof->>'outcome_check'=prior_check THEN
   out:=jsonb_build_object('status','ADAPTIVE_CHECK_VERDICT_UNCHANGED',
    'evidence_origin_status','INDEPENDENCE_NOT_ESTABLISHED',
    'source_receipt_sha256',proof->>'source_receipt_sha256','verified_at',proof->>'verified_at','execution_authorized',false,
    'known_at_ms',floor(extract(epoch from clock_timestamp())*1000)::bigint);
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
   RETURN jsonb_build_object('status','ADAPTIVE_CHECK_SAME_VERDICT','result',out);
  END IF;
  out:=reality_internal.isolate_verifier_correction_v1(p_grant,p_owner,p_target,p_receipt,'record',p_payload->'operation');
  IF out IS NULL THEN RETURN NULL; END IF;
  UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=jsonb_build_object(
   'status','EXTERNAL_OUTCOME_VERIFICATION_RECORDED','receipt_sha256',out->>'receipt_sha256',
   'verification_id',out->>'verification_id','execution_authorized',false) WHERE allowance_id=j.allowance_id;
  RETURN out;
 ELSE
  RETURN reality_internal.isolate_verifier_correction_v1(
   p_grant,p_owner,p_target,p_receipt,substring(p_phase from 10),p_payload->'operation');
 END IF;
 UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET check_receipt=out WHERE allowance_id=j.allowance_id;
 RETURN out;
END $adaptive$;
REVOKE ALL ON FUNCTION reality_internal.isolate_adaptive_verifier_check_v1(uuid,uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record','dispatch','ack',
    'forecast_recheck_ready','adaptive_admit','adaptive_target','adaptive_allowance','adaptive_replay','adaptive_record','adaptive_unresolved','adaptive_followup')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF starts_with(p_phase,'adaptive_') THEN
  RETURN reality_internal.isolate_adaptive_verifier_check_v1(
   binding.source_grant_id,p_owner,p_target,p_receipt,p_phase,p_payload);
 END IF;
 IF p_phase NOT IN ('dispatch','ack') AND EXISTS(
   SELECT 1 FROM reality_internal.external_verifier_recheck_judgment_v1 j WHERE j.check_source_grant_id=binding.source_grant_id
 ) THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.external_outcome_source_allowance_v1 g
  WHERE g.source_grant_id=binding.source_grant_id AND g.revalidation_of_receipt_sha256 IS NOT NULL)
 THEN RETURN reality_internal.isolate_verifier_correction_v1(
  binding.source_grant_id,p_owner,p_target,p_receipt,p_phase,p_payload); END IF;
 IF p_phase IN ('dispatch','ack') THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
 ELSIF p_phase='forecast_recheck_ready' AND a->>'source_system'='github-actions'
  AND p_payload=jsonb_build_object('receipt_sha256',p_payload->>'receipt_sha256')
  AND coalesce(p_payload->>'receipt_sha256','')~'^sha256:[a-f0-9]{64}$' THEN
  RETURN reality_internal.read_ppf_forecast_recheck_delivery_v1(p_owner,p_target,p_payload->>'receipt_sha256');
 ELSIF p_phase='replay' AND p_payload=a THEN
  RETURN reality_internal.read_external_outcome_verifier_replay_v1(p_owner,p_target,p_receipt,a);
 ELSIF p_phase='record' AND p_payload->'allowance'=a
  AND p_payload->'proof'->>'target_receipt_sha256'=p_receipt THEN
  RETURN reality_internal.record_external_outcome_under_allowance_v1(p_owner,p_target,p_payload->'proof',a);
 END IF;
 RETURN NULL;
END $host$;
REVOKE ALL ON FUNCTION public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb)
 TO service_role;

-- Permit a hosted consumer to read/reason over one already persisted Reality
-- release observation. No INSERT/UPDATE grant is added for any caller.
ALTER TABLE reality_internal.external_observation_source_scope_v1
 ADD COLUMN IF NOT EXISTS release_delivery_capability_sha256 text CHECK(
  release_delivery_capability_sha256 IS NULL OR
  (source_system='reality-release' AND release_delivery_capability_sha256 ~ '^sha256:[0-9a-f]{64}$'));

CREATE UNIQUE INDEX IF NOT EXISTS external_observation_release_delivery_capability_v1
 ON reality_internal.external_observation_source_scope_v1(release_delivery_capability_sha256)
 WHERE release_delivery_capability_sha256 IS NOT NULL;

-- Exact, opted-in delivery for already admitted non-release business observations.
-- Calendar retains its separate watch and credential. No public enrollment.
ALTER TABLE reality_internal.external_observation_source_scope_v1
 ADD COLUMN IF NOT EXISTS business_delivery_capability_sha256 text CHECK(
  business_delivery_capability_sha256 IS NULL OR
  (source_system NOT IN ('reality-release','google-calendar')
   AND business_delivery_capability_sha256 ~ '^sha256:[0-9a-f]{64}$'));
CREATE UNIQUE INDEX IF NOT EXISTS external_observation_business_delivery_capability_v1
 ON reality_internal.external_observation_source_scope_v1(business_delivery_capability_sha256)
 WHERE business_delivery_capability_sha256 IS NOT NULL;

-- Historical RPC name retained for in-service release configurations.
CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid; correction boolean; bound record; recheck boolean; ready jsonb;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record','recheck_ready','recheck_claim','recheck_read','recheck_record','recheck_check_ready','standing_recover')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR coalesce(p_payload->>'kind','') NOT IN ('EXTERNAL_BUSINESS_OBSERVATION','VERIFIED_VERDICT_CORRECTION','VERIFIER_RECHECK_CANDIDATE')
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 correction:=p_payload->>'kind'='VERIFIED_VERDICT_CORRECTION';
 recheck:=p_payload->>'kind'='VERIFIER_RECHECK_CANDIDATE';
 IF (p_phase='recheck_ready' AND p_payload->>'kind'<>'EXTERNAL_BUSINESS_OBSERVATION')
  OR ((p_phase IN ('recheck_claim','recheck_read','recheck_record','recheck_check_ready')) IS DISTINCT FROM recheck)
  OR (recheck AND (coalesce(p_payload->>'verdict_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$'
   OR (p_payload - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256','verdict_receipt_sha256',
     'lease_id','result'])<>'{}'::jsonb
   OR (p_phase='recheck_claim' AND (p_payload?'lease_id' OR p_payload?'result'))
   OR (p_phase IN ('recheck_read','recheck_record') AND coalesce(p_payload->>'lease_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$')
   OR (p_phase='recheck_read' AND p_payload?'result')))
 THEN RETURN NULL; END IF;
 IF correction AND coalesce(p_payload->>'affected_event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(CASE WHEN correction THEN p_payload->>'affected_event_id' ELSE p_payload->>'event_id' END)::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 SELECT s.scope_id,s.owner_id,s.grant_activated_at INTO bound FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event
  AND starts_with(s.source_ref,'provider:'||s.source_system||':')
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND (correction OR s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256')
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND (CASE WHEN s.source_system='reality-release' THEN s.release_delivery_capability_sha256
            ELSE s.business_delivery_capability_sha256 END)
       ='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_phase IN ('standing_recover') THEN
  IF p_payload->>'kind'<>'EXTERNAL_BUSINESS_OBSERVATION'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 e
    WHERE e.event_id=sought_event AND e.owner_id=bound.owner_id
     AND e.source_provider NOT IN ('reality-release','google-calendar')
     AND e.source_ref=p_payload->>'source_ref'
     AND e.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256')
   OR (p_payload - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256',
      'claim_id','intent_id','evidence_fingerprint'])<>'{}'::jsonb
   OR (p_phase='standing_recover' AND
    (p_payload ?| ARRAY['claim_id','intent_id','evidence_fingerprint']))
  THEN RETURN NULL; END IF;
  RETURN reality_internal.exact_standing_business_parent_v1(p_phase,bound.owner_id,sought_event,
   p_payload->>'evidence_receipt_sha256',p_scope_revision,p_payload);
 END IF;
 IF p_phase='recheck_ready' THEN
  SELECT coalesce(jsonb_agg(x.verdict_receipt_sha256 ORDER BY x.verdict_receipt_sha256),'[]'::jsonb)
  INTO ready FROM (
    SELECT c.verdict_receipt_sha256 FROM reality_internal.external_verifier_recheck_candidate_v1 c
    JOIN reality_internal.external_verifier_recheck_judgment_v1 j
     ON j.trigger_event_id=c.trigger_event_id AND j.verdict_receipt_sha256=c.verdict_receipt_sha256
    JOIN reality_internal.external_outcome_source_allowance_v1 a ON a.source_grant_id=j.check_source_grant_id
    JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=c.owner_id AND g.enabled
      AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.activated_at=bound.grant_activated_at
    WHERE c.trigger_event_id=sought_event AND c.owner_id=bound.owner_id AND c.source_scope_id=bound.scope_id
     AND c.source_scope_revision=p_scope_revision AND c.grant_activated_at=bound.grant_activated_at
     AND c.new_evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
     AND j.lease_id IS NULL AND j.revoked_at IS NULL AND j.previous_check_allowance_id IS NULL
     AND j.check_cost_units<=j.read_budget_units
     AND a.owner_id=bound.owner_id AND ((j.mechanism_check_kind IS NULL AND a.target_observation_id=c.previous_event_id
     AND a.revalidation_of_receipt_sha256=c.verdict_receipt_sha256)
      OR reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL) AND a.revoked_at IS NULL
     AND least(j.expires_at,j.useful_until,a.expires_at,g.expires_at)
       >clock_timestamp()+j.check_duration_ms*interval '1 millisecond'
    ORDER BY c.verdict_receipt_sha256 LIMIT 16
  ) x;
  RETURN jsonb_build_object('status','VERIFIER_RECHECK_DELIVERIES_READY','verdict_receipts',ready,'execution_authorized',false);
 END IF;
 IF p_phase='recheck_check_ready' THEN
  RETURN (SELECT jsonb_build_object('status','VERIFIER_ADAPTIVE_CHECK_READY','execution_authorized',false,'notice',
    jsonb_build_object('kind','VERIFIER_ADAPTIVE_EXACT_CHECK','owner_id',c.owner_id,
     'trigger_event_id',c.trigger_event_id,'target_observation_id',g.target_observation_id,
     'target_receipt_sha256',g.target_receipt_sha256,'verdict_receipt_sha256',c.verdict_receipt_sha256))
   FROM reality_internal.external_verifier_recheck_candidate_v1 c
   JOIN reality_internal.external_verifier_recheck_judgment_v1 j
    ON j.trigger_event_id=c.trigger_event_id AND j.verdict_receipt_sha256=c.verdict_receipt_sha256
   JOIN reality_internal.external_outcome_source_allowance_v1 g ON g.source_grant_id=j.check_source_grant_id
   WHERE c.trigger_event_id=sought_event AND c.owner_id=bound.owner_id AND c.source_scope_id=bound.scope_id
    AND c.source_scope_revision=p_scope_revision AND c.grant_activated_at=bound.grant_activated_at
    AND c.verdict_receipt_sha256=p_payload->>'verdict_receipt_sha256'
    AND c.new_evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
    AND j.check_lease_id IS NULL AND j.receipt->>'status'='RECHECK_RECOMMENDED'
    AND (j.previous_check_allowance_id IS NULL OR reality_internal.read_verifier_followup_basis_v1(j.allowance_id) IS NOT NULL)
    AND j.revoked_at IS NULL AND g.revoked_at IS NULL AND g.owner_id=c.owner_id
    AND ((j.mechanism_check_kind IS NULL AND g.target_observation_id=c.previous_event_id
      AND g.revalidation_of_receipt_sha256=c.verdict_receipt_sha256) OR
     (j.receipt#>>'{dependency_hypothesis,kind}'=j.mechanism_check_kind
      AND reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL))
    AND EXISTS(SELECT 1 FROM reality_internal.owner_routine_delegations_v1 own
      WHERE own.owner_id=c.owner_id AND own.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND own.enabled
       AND own.activated_at=c.grant_activated_at AND own.expires_at>clock_timestamp())
    AND least(j.expires_at,j.useful_until,g.expires_at)>clock_timestamp());
 END IF;
 IF recheck THEN
  RETURN reality_internal.external_verifier_recheck_judgment_v1(
   substring(p_phase from 9),bound.owner_id,sought_event,p_payload->>'verdict_receipt_sha256',
   (p_payload->>'lease_id')::uuid,p_payload->'result');
 END IF;
 IF correction THEN RETURN reality_internal.external_universe_verdict_wake_v1(
  bound.owner_id,bound.scope_id,p_scope_revision,p_phase,p_payload); END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;

-- Append-only expectations and their exact independent outcome comparison.
-- Only the existing private Ledger can use this seam; no public endpoint,
-- no new source permission, and no model eligibility or execution decision.
CREATE TABLE IF NOT EXISTS reality_internal.ppf_exact_forecast_v1(
 forecast_id uuid PRIMARY KEY,
 owner_id uuid NOT NULL,
 target_event_id uuid NOT NULL REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 target_receipt_sha256 text NOT NULL,
 target_claim_sha256 text NOT NULL,
 source_grant_id uuid NOT NULL REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id),
 scope_revision text NOT NULL,
 grant_activated_at timestamptz NOT NULL,
 previous_forecast_id uuid UNIQUE REFERENCES reality_internal.ppf_exact_forecast_v1(forecast_id),
 issued_at timestamptz NOT NULL,
 evidence_known_as_of timestamptz NOT NULL CHECK(evidence_known_as_of<=issued_at),
 expected_from timestamptz NOT NULL CHECK(expected_from>issued_at),
 expected_by timestamptz NOT NULL CHECK(expected_by>=expected_from),
 success_probability numeric NOT NULL CHECK(success_probability BETWEEN 0 AND 1),
 basis jsonb NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS ppf_exact_forecast_initial_v1 ON reality_internal.ppf_exact_forecast_v1(source_grant_id)
 WHERE previous_forecast_id IS NULL;
ALTER TABLE reality_internal.ppf_exact_forecast_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.ppf_exact_forecast_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE TABLE IF NOT EXISTS reality_internal.ppf_exact_forecast_evaluation_v1(
 forecast_id uuid PRIMARY KEY REFERENCES reality_internal.ppf_exact_forecast_v1(forecast_id),
 outcome_receipt_sha256 text NOT NULL,
 evaluation jsonb NOT NULL
);
ALTER TABLE reality_internal.ppf_exact_forecast_evaluation_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.ppf_exact_forecast_evaluation_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.record_ppf_exact_forecast_v1(
 p_id uuid,p_previous uuid,p_owner uuid,p_event uuid,p_receipt text,
 p_from timestamptz,p_by timestamptz,p_probability numeric,p_basis jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $forecast$
DECLARE a jsonb; w record; stamp timestamptz; saved reality_internal.ppf_exact_forecast_v1%rowtype; grant_id uuid;
BEGIN
 IF p_id IS NULL OR p_owner IS NULL OR p_event IS NULL OR p_id IS NOT DISTINCT FROM p_previous
  OR p_from IS NULL OR p_by IS NULL OR NOT isfinite(p_from) OR NOT isfinite(p_by) OR p_by<p_from
  OR p_probability IS NULL OR p_probability NOT BETWEEN 0 AND 1
  OR jsonb_typeof(p_basis) IS DISTINCT FROM 'object' OR octet_length(p_basis::text)>4096
  OR (p_basis-ARRAY['rationale','causal_assumptions','reconsider_when','decision_before','decision_value',
     'advisory_receipt_sha256','snapshot_sha256'])<>'{}'::jsonb
  OR jsonb_typeof(p_basis->'rationale') IS DISTINCT FROM 'string'
  OR jsonb_typeof(p_basis->'causal_assumptions') IS DISTINCT FROM 'array'
  OR jsonb_typeof(p_basis->'reconsider_when') IS DISTINCT FROM 'array'
 THEN RETURN NULL; END IF;
 IF length(btrim(p_basis->>'rationale')) NOT BETWEEN 1 AND 800
  OR jsonb_array_length(p_basis->'causal_assumptions')>8 OR jsonb_array_length(p_basis->'reconsider_when')>8
  OR EXISTS(SELECT 1 FROM jsonb_array_elements((p_basis->'causal_assumptions')||(p_basis->'reconsider_when')) item
   WHERE jsonb_typeof(item)<>'string' OR length(btrim(item#>>'{}')) NOT BETWEEN 1 AND 280)
 THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(p_event,p_owner,p_receipt);
 IF NOT FOUND THEN RETURN NULL; END IF;
 PERFORM 1 FROM reality_internal.owner_routine_delegations_v1
 WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
  AND activated_at=w.grant_activated_at AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_event,p_receipt);
 IF a IS NULL OR a->>'source_system' IS DISTINCT FROM 'github-actions' THEN RETURN NULL; END IF;
 grant_id:=(a->>'source_grant_id')::uuid;
 SELECT * INTO saved FROM reality_internal.ppf_exact_forecast_v1 WHERE forecast_id=p_id;
 IF FOUND THEN
  IF saved.owner_id=p_owner AND saved.target_event_id=p_event AND saved.target_receipt_sha256=p_receipt
   AND saved.source_grant_id=grant_id AND saved.scope_revision=w.scope_revision AND saved.grant_activated_at=w.grant_activated_at
   AND saved.previous_forecast_id IS NOT DISTINCT FROM p_previous AND saved.expected_from=p_from AND saved.expected_by=p_by
   AND saved.success_probability=p_probability AND saved.basis=p_basis
  THEN RETURN to_jsonb(saved); END IF;
  RETURN NULL;
 END IF;
 stamp:=clock_timestamp();
 IF p_from<=stamp OR EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 WHERE target_event_id=p_event)
  OR (p_previous IS NOT NULL AND NOT EXISTS(SELECT 1 FROM reality_internal.ppf_exact_forecast_v1 v
    WHERE v.forecast_id=p_previous AND v.owner_id=p_owner AND v.target_event_id=p_event
    AND v.target_receipt_sha256=p_receipt AND v.target_claim_sha256=a->>'target_claim_sha256'
    AND v.source_grant_id=grant_id AND v.scope_revision=w.scope_revision
    AND v.grant_activated_at=w.grant_activated_at AND v.issued_at<stamp))
 THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.ppf_exact_forecast_v1(forecast_id,owner_id,target_event_id,target_receipt_sha256,target_claim_sha256,
  source_grant_id,scope_revision,grant_activated_at,previous_forecast_id,issued_at,evidence_known_as_of,expected_from,
  expected_by,success_probability,basis)
 VALUES(p_id,p_owner,p_event,p_receipt,a->>'target_claim_sha256',grant_id,w.scope_revision,w.grant_activated_at,
  p_previous,stamp,stamp,p_from,p_by,p_probability,p_basis)
 ON CONFLICT DO NOTHING RETURNING * INTO saved;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN to_jsonb(saved);
END $forecast$;
REVOKE ALL ON FUNCTION reality_internal.record_ppf_exact_forecast_v1(
 uuid,uuid,uuid,uuid,text,timestamptz,timestamptz,numeric,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.evaluate_ppf_exact_forecast_from_verifier_v1()
 RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $score$
DECLARE v jsonb:=NEW.verifier_readback; at_event timestamptz; at_verify timestamptz; a jsonb; w record; success boolean;
BEGIN
 IF v->>'source_system' IS DISTINCT FROM 'github-actions' OR v->>'standing' IS DISTINCT FROM 'CURRENT_VERIFIED'
  OR coalesce(v->>'disposition','') NOT IN ('CONFIRMED','DISPROVEN') OR NOT (v?'actual_event_at') OR
  NOT EXISTS(SELECT 1 FROM reality_internal.ppf_exact_forecast_v1 WHERE target_event_id=NEW.target_event_id)
 THEN RETURN NEW; END IF;
 at_event:=(v->>'actual_event_at')::timestamptz;
 at_verify:=(v->>'verified_at')::timestamptz;
 IF at_event IS NULL OR at_event>at_verify OR at_verify>NEW.recorded_at THEN RETURN NEW; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(
  (v->>'owner_id')::uuid,NEW.target_event_id,v->>'target_receipt_sha256');
 IF a IS NULL OR a->>'source_ref' IS DISTINCT FROM v->>'source_ref'
  OR a->>'target_claim_sha256' IS DISTINCT FROM v->>'target_claim_sha256'
 THEN RETURN NEW; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(
  NEW.target_event_id,(v->>'owner_id')::uuid,v->>'target_receipt_sha256');
 IF NOT FOUND THEN RETURN NEW; END IF;
 success:=v->>'disposition'='CONFIRMED';
 INSERT INTO reality_internal.ppf_exact_forecast_evaluation_v1(forecast_id,outcome_receipt_sha256,evaluation)
 SELECT f.forecast_id,v->>'receipt_sha256',jsonb_build_object(
  'status',CASE WHEN f.issued_at<at_event THEN 'SCORED' ELSE 'ISSUED_AFTER_OR_AT_EVENT' END,
  'issued_at',f.issued_at,'actual_event_at',at_event,'verified_at',at_verify,'outcome_known_at',NEW.recorded_at,
  'actual_success',success,'completion_timing',CASE WHEN f.issued_at>=at_event THEN NULL
    WHEN at_event<f.expected_from THEN 'EARLY' WHEN at_event>f.expected_by THEN 'LATE' ELSE 'IN_WINDOW' END,
  'brier_loss',CASE WHEN f.issued_at<at_event THEN (f.success_probability-(success::int))*(f.success_probability-(success::int)) END,
  'causal_assumptions_verified',false,'non_occurrence_verified',false,'learning_established',false,'execution_authorized',false)
 FROM reality_internal.ppf_exact_forecast_v1 f WHERE f.target_event_id=NEW.target_event_id
  AND f.owner_id=(v->>'owner_id')::uuid AND f.target_receipt_sha256=v->>'target_receipt_sha256'
  AND f.target_claim_sha256=v->>'target_claim_sha256' AND f.source_grant_id=(a->>'source_grant_id')::uuid
  AND f.scope_revision=w.scope_revision AND f.grant_activated_at=w.grant_activated_at
 ON CONFLICT DO NOTHING;
 RETURN NEW;
END $score$;
REVOKE ALL ON FUNCTION reality_internal.evaluate_ppf_exact_forecast_from_verifier_v1() FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS ppf_exact_forecast_after_verified_outcome_v1 ON reality_internal.external_universe_verified_readback_v1;
CREATE TRIGGER ppf_exact_forecast_after_verified_outcome_v1
 AFTER INSERT ON reality_internal.external_universe_verified_readback_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.evaluate_ppf_exact_forecast_from_verifier_v1();

-- Current consumers may not reuse a score after the associated evidence
-- was revoked, withdrawn or corrected. Historical rows are not rewritten.
CREATE OR REPLACE FUNCTION reality_internal.read_current_ppf_forecast_evaluation_v1(
 p_owner uuid,p_forecast uuid
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $current_forecast$
 SELECT jsonb_build_object('forecast_id',f.forecast_id,'status',
  CASE WHEN q.evaluation IS NOT NULL THEN q.evaluation->>'status'
       WHEN v.target_event_id IS NOT NULL THEN 'OUTCOME_TIMING_NOT_ESTABLISHED'
       ELSE 'AWAITING_INDEPENDENT_OUTCOME' END,
  'evaluation',q.evaluation,'outcome_receipt_sha256',q.outcome_receipt_sha256,
  'execution_authorized',false,'learning_established',false)
 FROM reality_internal.ppf_exact_forecast_v1 f
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
  f.target_event_id,f.owner_id,f.target_receipt_sha256) w ON true
 JOIN LATERAL (SELECT reality_internal.read_exact_external_outcome_allowance_v1(
  f.owner_id,f.target_event_id,f.target_receipt_sha256) AS value) a ON true
 LEFT JOIN reality_internal.external_universe_verified_readback_v1 v ON v.target_event_id=f.target_event_id
 LEFT JOIN reality_internal.ppf_exact_forecast_evaluation_v1 q ON q.forecast_id=f.forecast_id
 WHERE f.owner_id=p_owner AND f.forecast_id=p_forecast
  AND w.scope_revision=f.scope_revision AND w.grant_activated_at=f.grant_activated_at
  AND a.value->>'source_grant_id'=f.source_grant_id::text AND a.value->>'target_claim_sha256'=f.target_claim_sha256
  AND (v.target_event_id IS NULL OR (v.verifier_readback->>'standing'='CURRENT_VERIFIED'
    AND v.verifier_readback->>'source_ref'=a.value->>'source_ref'
    AND (q.forecast_id IS NULL OR q.outcome_receipt_sha256=v.verifier_readback->>'receipt_sha256')
    AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 u
      WHERE u.owner_id=f.owner_id AND u.target_event_id=f.target_event_id
      AND u.prior_verifier_receipt_sha256=v.verifier_readback->>'receipt_sha256')));
$current_forecast$;
REVOKE ALL ON FUNCTION reality_internal.read_current_ppf_forecast_evaluation_v1(uuid,uuid)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_ppf_inquiry_forecast_offer_v1(
 p_owner uuid,p_event uuid,p_receipt text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $ppf_offer$
 SELECT jsonb_build_object('offer_ref','sha256:'||encode(sha256(convert_to(jsonb_build_array(
    e.event_id,e.evidence_receipt_sha256,s.scope_revision,s.grant_activated_at,a.value->>'source_grant_id',
    least(s.expires_at,(a.value->>'expires_at')::timestamptz),d.expires_at)::text,'UTF8')),'hex'),
   'evidence_id','evidence_1','outcome_claim',e.observation,
   'available_until',to_char(least(s.expires_at,(a.value->>'expires_at')::timestamptz,d.expires_at) AT TIME ZONE 'UTC',
    'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'execution_authorized',false)
 FROM reality_internal.external_business_observation_outbox_v1 e
 JOIN reality_internal.external_observation_source_scope_v1 s ON s.event_id=e.event_id
 JOIN reality_internal.owner_routine_delegations_v1 d ON d.owner_id=e.owner_id
  AND d.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND d.activated_at=s.grant_activated_at
 JOIN LATERAL (SELECT reality_internal.read_exact_external_outcome_allowance_v1(
  e.owner_id,e.event_id,e.evidence_receipt_sha256) AS value) a ON true
 WHERE e.owner_id=p_owner AND e.event_id=p_event AND e.evidence_receipt_sha256=p_receipt
  AND s.forecast_consideration_enabled AND s.revoked_at IS NULL AND d.enabled
  AND a.value->>'source_system'='github-actions' AND d.expires_at>clock_timestamp()
  AND NOT EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 v WHERE v.target_event_id=e.event_id)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.ppf_exact_forecast_v1 v WHERE v.target_event_id=e.event_id);
$ppf_offer$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_inquiry_forecast_offer_v1(uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;


-- Read only the latest score eligible as of this existing signed candidate.
-- It is context for prioritizing an authorized check, not a new wake,
-- an independently established cause, or a transferable lesson.
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_recheck_forecast_context_v1(
 p_owner uuid,p_target uuid,p_verdict text,p_as_of timestamptz
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $forecast_review$
 SELECT jsonb_build_object('verification_ref',q.outcome_receipt_sha256,'expected_from',f.expected_from,
  'expected_by',f.expected_by,'success_probability',f.success_probability,
  'actual_event_at',q.evaluation->'actual_event_at','actual_success',q.evaluation->'actual_success',
  'outcome_known_at',q.evaluation->'outcome_known_at','timing',q.evaluation->>'completion_timing',
  'decision_value_hypothesis',f.basis->>'decision_value','decision_before',f.basis->'decision_before',
  'causal_assumptions',f.basis->'causal_assumptions','causal_assumptions_verified',false,'execution_authorized',false)
 FROM reality_internal.ppf_exact_forecast_v1 f
 JOIN reality_internal.ppf_exact_forecast_evaluation_v1 q ON q.forecast_id=f.forecast_id
 WHERE f.owner_id=p_owner AND f.target_event_id=p_target AND q.outcome_receipt_sha256=p_verdict
  AND q.evaluation->>'status'='SCORED' AND (q.evaluation->>'outcome_known_at')::timestamptz<=p_as_of
  AND reality_internal.read_current_ppf_forecast_evaluation_v1(p_owner,f.forecast_id)->>'status'='SCORED'
 ORDER BY f.issued_at DESC,f.forecast_id LIMIT 1;
$forecast_review$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_recheck_forecast_context_v1(uuid,uuid,text,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;

-- A scored forecast can wake an already admitted investigation even if its
-- earlier observation-delivery notification was lost. Existing judgment and
-- follow-up source permissions remain separate. Neither the score nor a
-- repeat delivery creates an investigation allowance, reads a provider, or
-- establishes a cause or a lesson.
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_forecast_recheck_delivery_v1(
 p_owner uuid,p_target uuid,p_verdict text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $forecast_delivery$
 SELECT CASE WHEN count(*)=1 THEN (jsonb_agg(batch.offer)->0) END
 FROM (
 SELECT jsonb_build_object('status','VERIFIER_FOLLOWUP_READY','execution_authorized',false,'notice',
  jsonb_build_object('kind','VERIFIER_RECHECK_CANDIDATE','owner_id',p_owner,'event_id',c.trigger_event_id,
   'source_ref',src.source_ref,'evidence_receipt_sha256',c.new_evidence_receipt_sha256,
   'verdict_receipt_sha256',c.verdict_receipt_sha256)) AS offer
 FROM reality_internal.external_verifier_recheck_candidate_v1 c
 JOIN reality_internal.external_verifier_recheck_judgment_v1 j
  ON j.trigger_event_id=c.trigger_event_id AND j.verdict_receipt_sha256=c.verdict_receipt_sha256
 JOIN reality_internal.external_observation_source_scope_v1 src ON src.event_id=c.trigger_event_id
  AND src.owner_id=c.owner_id AND src.scope_id=c.source_scope_id AND src.scope_revision=c.source_scope_revision
  AND src.grant_activated_at=c.grant_activated_at AND src.evidence_receipt_sha256=c.new_evidence_receipt_sha256
 JOIN reality_internal.external_outcome_source_allowance_v1 check_grant
  ON check_grant.source_grant_id=j.check_source_grant_id AND check_grant.owner_id=c.owner_id
 JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=c.owner_id
  AND g.enabled AND g.activated_at=c.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
 WHERE c.owner_id=p_owner AND c.previous_event_id=p_target AND c.verdict_receipt_sha256=p_verdict
  AND c.known_at<=clock_timestamp() AND src.revoked_at IS NULL
  AND (src.release_delivery_capability_sha256 IS NOT NULL OR src.business_delivery_capability_sha256 IS NOT NULL)
  AND j.lease_id IS NULL AND j.revoked_at IS NULL AND j.previous_check_allowance_id IS NULL
  AND j.check_cost_units<=j.read_budget_units AND check_grant.revoked_at IS NULL
  AND least(j.expires_at,j.useful_until,src.expires_at,check_grant.expires_at,g.expires_at)
   >clock_timestamp()+j.check_duration_ms*interval '1 millisecond'
  AND ((j.mechanism_check_kind IS NULL AND check_grant.target_observation_id=c.previous_event_id
   AND check_grant.revalidation_of_receipt_sha256=c.verdict_receipt_sha256)
   OR reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL)
  AND reality_internal.read_ppf_recheck_forecast_context_v1(p_owner,p_target,p_verdict,clock_timestamp()) IS NOT NULL
 LIMIT 2 FOR SHARE OF c,j,src,check_grant,g NOWAIT
 ) batch;
$forecast_delivery$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_forecast_recheck_delivery_v1(uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;

ALTER TABLE reality_internal.external_observation_source_scope_v1
 ADD COLUMN IF NOT EXISTS standing_capability_claim_id uuid,
 ADD COLUMN IF NOT EXISTS standing_capability_evidence_fingerprint text;
DO $standing_pair$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_constraint
  WHERE conrelid='reality_internal.external_observation_source_scope_v1'::regclass
   AND conname='external_observation_standing_exact_pair_v1') THEN
  ALTER TABLE reality_internal.external_observation_source_scope_v1
   ADD CONSTRAINT external_observation_standing_exact_pair_v1 CHECK (
    (standing_capability_claim_id IS NULL AND standing_capability_evidence_fingerprint IS NULL)
    OR (standing_capability_claim_id IS NOT NULL AND standing_capability_evidence_fingerprint IS NOT NULL
     AND standing_capability_evidence_fingerprint ~ '^[a-f0-9]{64}$'));
 END IF;
END $standing_pair$;

-- Authenticated Chat passes the session owner, never a browser owner selector.
-- This service-only projection does not use the mutating inquiry phases.
CREATE OR REPLACE FUNCTION public.reality_read_owner_external_universe_advisories_v1(p_owner_id uuid)
RETURNS jsonb LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path TO '' AS $chat_advisory$
 SELECT jsonb_build_object('owner_id',p_owner_id,
  'coverage','CURRENT_AUTHORIZED_RECORDED_ADVISORIES_ONLY',
  'items',coalesce(jsonb_agg(projected ORDER BY known_at DESC,event_id),'[]'::jsonb))
 FROM (
  SELECT a.known_at,a.event_id,jsonb_build_object(
   'source_ref',a.source_ref,'known_at',a.known_at,
   'evidence_receipt_sha256',a.evidence_receipt_sha256,
   'decision_receipt_sha256',d.receipt->>'decision_receipt_sha256',
   'decision',d.receipt->'decision','advisory_signal',d.receipt->'advisory_signal') AS projected
  FROM reality_internal.external_business_observation_outbox_v1 a
  JOIN reality_internal.external_universe_inquiry_v1 d ON d.event_id=a.event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
     a.event_id,p_owner_id,a.evidence_receipt_sha256) s ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=p_owner_id
   AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.enabled
   AND g.activated_at=s.grant_activated_at AND g.expires_at>pg_catalog.clock_timestamp()
  WHERE a.owner_id=p_owner_id AND d.source_scope_id=s.scope_id
   AND d.source_scope_revision=s.scope_revision AND d.grant_activated_at=s.grant_activated_at
   AND d.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
   AND (d.receipt#>>'{decision,mode}'='suggest' OR
     (d.receipt#>>'{decision,mode}'='defer' AND jsonb_typeof(d.receipt#>'{decision,findings}')='array'
      AND d.receipt#>'{decision,findings}'<>'[]'::jsonb))
   AND d.receipt#>'{decision,evidence_ids}' ? 'evidence_1'
   AND d.receipt#>>'{advisory_signal,output_sha256}'=d.receipt->>'decision_sha256'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 newer
     JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
       newer.event_id,p_owner_id,newer.evidence_receipt_sha256) ns ON true
     WHERE newer.owner_id=p_owner_id AND newer.source_ref=a.source_ref
      AND newer.source_provider=a.source_provider AND newer.known_at>a.known_at
      AND ns.scope_id=s.scope_id AND ns.scope_revision=s.scope_revision
      AND ns.grant_activated_at=s.grant_activated_at)
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 c
     WHERE c.owner_id=p_owner_id AND c.prior_verifier_receipt_sha256=ANY(d.basis_verifier_receipts))
  ORDER BY a.known_at DESC,a.event_id LIMIT 5
 ) bounded;
$chat_advisory$;
REVOKE ALL ON FUNCTION public.reality_read_owner_external_universe_advisories_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_owner_external_universe_advisories_v1(uuid) TO service_role;
