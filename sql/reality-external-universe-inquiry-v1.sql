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
 PERFORM 1 FROM reality_internal.owner_routine_delegations_v1
 WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
  AND activated_at=w.grant_activated_at AND expires_at>pg_catalog.clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;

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
  CHECK(revalidation_of_receipt_sha256 ~ '^sha256:[0-9a-f]{64}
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
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(
 p_owner uuid,p_known_before timestamptz,p_channel uuid,p_revision text,
 p_chat_source uuid,p_chat_head text,p_provider text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $scope$
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at)) AS item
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

CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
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
   AND h.receipt->>'decision_receipt_sha256' ~ '^sha256:[a-f0-9]{64}
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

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
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 -- Historical evidence stays readable as-of, but do not publish new advice
 -- relying on a verdict that has been superseded while this claim was in flight.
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
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common,
  basis_verifier_receipts=ARRAY(SELECT DISTINCT r.item#>>'{verification,receipt_sha256}'
   FROM jsonb_array_elements(experiences) r(item)
   WHERE r.item#>>'{verification,receipt_sha256}' ~ '^sha256:[a-f0-9]{64}
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;
);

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
 OR coalesce(p_proof->>'source_receipt_sha256','') !~ '^sha256:[0-9a-f]{64}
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
   AND g.source_ref<>target->>'target_source_ref' AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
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
     AND r.verifier_readback->>'standing'='CURRENT_VERIFIED' FOR UPDATE;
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
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(
 p_owner uuid,p_known_before timestamptz,p_channel uuid,p_revision text,
 p_chat_source uuid,p_chat_head text,p_provider text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $scope$
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at)) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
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

CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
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
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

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
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;

 OR coalesce(p_proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z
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
   AND g.source_ref<>target->>'target_source_ref' AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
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
     AND r.verifier_readback->>'standing'='CURRENT_VERIFIED' FOR UPDATE;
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
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(
 p_owner uuid,p_known_before timestamptz,p_channel uuid,p_revision text,
 p_chat_source uuid,p_chat_head text,p_provider text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $scope$
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at)) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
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

CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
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
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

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
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;

 THEN RETURN NULL; END IF;
 -- Serialize against inquiry publication using the same owner-delegation lock.
 PERFORM 1 FROM reality_internal.owner_routine_delegations_v1
  WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
   AND enabled AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 target:=reality_internal.read_external_outcome_verification_target_v1(p_owner,p_event,p_proof->>'target_receipt_sha256');
 IF target IS NULL THEN RETURN NULL; END IF;
 SELECT * INTO source_scope FROM reality_internal.read_external_observation_source_scope_v1(
  p_event,p_owner,p_proof->>'target_receipt_sha256');
 IF NOT FOUND THEN RETURN NULL; END IF;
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
  INSERT INTO reality_internal.external_universe_verdict_reconsideration_v1(
   correction_id,decision_event_id,decision_receipt_sha256,source_scope_id,source_scope_revision,grant_activated_at)
  SELECT saved.correction_id,d.event_id,d.receipt->>'decision_receipt_sha256',
   d.source_scope_id,d.source_scope_revision,d.grant_activated_at
  FROM reality_internal.external_universe_inquiry_v1 d
  WHERE d.basis_verifier_receipts @> ARRAY[previous_receipt]
   AND d.receipt->>'owner_id'=p_owner::text
   AND d.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
   AND d.receipt->>'decision_receipt_sha256' ~ '^sha256:[a-f0-9]{64}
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
   AND g.source_ref<>target->>'target_source_ref' AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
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
     AND r.verifier_readback->>'standing'='CURRENT_VERIFIED' FOR UPDATE;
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
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(
 p_owner uuid,p_known_before timestamptz,p_channel uuid,p_revision text,
 p_chat_source uuid,p_chat_head text,p_provider text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $scope$
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at)) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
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

CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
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
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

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
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;

   AND d.source_scope_id=source_scope.scope_id AND d.source_scope_revision=source_scope.scope_revision
   AND d.grant_activated_at=source_scope.grant_activated_at;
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
   AND g.source_ref<>target->>'target_source_ref' AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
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
     AND r.verifier_readback->>'standing'='CURRENT_VERIFIED' FOR UPDATE;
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
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(
 p_owner uuid,p_known_before timestamptz,p_channel uuid,p_revision text,
 p_chat_source uuid,p_chat_head text,p_provider text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $scope$
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at)) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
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

CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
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
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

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
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;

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

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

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
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;
);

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
 OR p_proof->>'schema' IS DISTINCT FROM 'reality-independent-outcome-source-readback-v1'
 OR p_proof->>'owner_id' IS DISTINCT FROM p_owner::text
 OR p_proof->>'target_observation_id' IS DISTINCT FROM p_event::text
 OR p_proof->'read_only' IS DISTINCT FROM 'true'::jsonb
 OR p_proof->'source_read_authorized' IS DISTINCT FROM 'true'::jsonb
 OR p_proof->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 OR coalesce(p_proof->>'outcome_check','') NOT IN ('MATCH','CONTRADICTS')
 OR coalesce(p_proof->>'source_receipt_sha256','') !~ '^sha256:[0-9a-f]{64}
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
   AND g.source_ref<>target->>'target_source_ref' AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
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
     AND r.verifier_readback->>'standing'='CURRENT_VERIFIED' FOR UPDATE;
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
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(
 p_owner uuid,p_known_before timestamptz,p_channel uuid,p_revision text,
 p_chat_source uuid,p_chat_head text,p_provider text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $scope$
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at)) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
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

CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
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
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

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
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;

 OR coalesce(p_proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z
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
   AND g.source_ref<>target->>'target_source_ref' AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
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
     AND r.verifier_readback->>'standing'='CURRENT_VERIFIED' FOR UPDATE;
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
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(
 p_owner uuid,p_known_before timestamptz,p_channel uuid,p_revision text,
 p_chat_source uuid,p_chat_head text,p_provider text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $scope$
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at)) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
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

CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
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
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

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
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;

 THEN RETURN NULL; END IF;
 -- Same lock order as other evidence paths: source scope, allowance, target verdict.
 target:=reality_internal.read_external_outcome_verification_target_v1(p_owner,p_event,p_proof->>'target_receipt_sha256');
 IF target IS NULL THEN RETURN NULL; END IF;
 SELECT * INTO source_scope FROM reality_internal.read_external_observation_source_scope_v1(
  p_event,p_owner,p_proof->>'target_receipt_sha256');
 IF NOT FOUND THEN RETURN NULL; END IF;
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
  INSERT INTO reality_internal.external_universe_verdict_reconsideration_v1(
   correction_id,decision_event_id,decision_receipt_sha256,source_scope_id,source_scope_revision,grant_activated_at)
  SELECT saved.correction_id,d.event_id,d.receipt->>'decision_receipt_sha256',
   d.source_scope_id,d.source_scope_revision,d.grant_activated_at
  FROM reality_internal.external_universe_inquiry_v1 d
  WHERE d.basis_verifier_receipts @> ARRAY[previous_receipt]
   AND d.receipt->>'owner_id'=p_owner::text
   AND d.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
   AND d.receipt->>'decision_receipt_sha256' ~ '^sha256:[a-f0-9]{64}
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
   AND g.source_ref<>target->>'target_source_ref' AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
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
     AND r.verifier_readback->>'standing'='CURRENT_VERIFIED' FOR UPDATE;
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
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(
 p_owner uuid,p_known_before timestamptz,p_channel uuid,p_revision text,
 p_chat_source uuid,p_chat_head text,p_provider text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $scope$
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at)) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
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

CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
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
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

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
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;

   AND d.source_scope_id=source_scope.scope_id AND d.source_scope_revision=source_scope.scope_revision
   AND d.grant_activated_at=source_scope.grant_activated_at;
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
   AND g.source_ref<>target->>'target_source_ref' AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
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
     AND r.verifier_readback->>'standing'='CURRENT_VERIFIED' FOR UPDATE;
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
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(
 p_owner uuid,p_known_before timestamptz,p_channel uuid,p_revision text,
 p_chat_source uuid,p_chat_head text,p_provider text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $scope$
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at)) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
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

CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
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
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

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
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;
)
 WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;
);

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
 OR p_proof->>'schema' IS DISTINCT FROM 'reality-independent-outcome-source-readback-v1'
 OR p_proof->>'owner_id' IS DISTINCT FROM p_owner::text
 OR p_proof->>'target_observation_id' IS DISTINCT FROM p_event::text
 OR p_proof->'read_only' IS DISTINCT FROM 'true'::jsonb
 OR p_proof->'source_read_authorized' IS DISTINCT FROM 'true'::jsonb
 OR p_proof->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 OR coalesce(p_proof->>'outcome_check','') NOT IN ('MATCH','CONTRADICTS')
 OR coalesce(p_proof->>'source_receipt_sha256','') !~ '^sha256:[0-9a-f]{64}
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
   AND g.source_ref<>target->>'target_source_ref' AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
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
     AND r.verifier_readback->>'standing'='CURRENT_VERIFIED' FOR UPDATE;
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
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(
 p_owner uuid,p_known_before timestamptz,p_channel uuid,p_revision text,
 p_chat_source uuid,p_chat_head text,p_provider text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $scope$
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at)) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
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

CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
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
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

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
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;

 OR coalesce(p_proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z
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
   AND g.source_ref<>target->>'target_source_ref' AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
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
     AND r.verifier_readback->>'standing'='CURRENT_VERIFIED' FOR UPDATE;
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
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(
 p_owner uuid,p_known_before timestamptz,p_channel uuid,p_revision text,
 p_chat_source uuid,p_chat_head text,p_provider text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $scope$
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at)) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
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

CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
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
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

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
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;

 THEN RETURN NULL; END IF;
 -- Same lock order as other evidence paths: source scope, allowance, target verdict.
 target:=reality_internal.read_external_outcome_verification_target_v1(p_owner,p_event,p_proof->>'target_receipt_sha256');
 IF target IS NULL THEN RETURN NULL; END IF;
 SELECT * INTO source_scope FROM reality_internal.read_external_observation_source_scope_v1(
  p_event,p_owner,p_proof->>'target_receipt_sha256');
 IF NOT FOUND THEN RETURN NULL; END IF;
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
  INSERT INTO reality_internal.external_universe_verdict_reconsideration_v1(
   correction_id,decision_event_id,decision_receipt_sha256,source_scope_id,source_scope_revision,grant_activated_at)
  SELECT saved.correction_id,d.event_id,d.receipt->>'decision_receipt_sha256',
   d.source_scope_id,d.source_scope_revision,d.grant_activated_at
  FROM reality_internal.external_universe_inquiry_v1 d
  WHERE d.basis_verifier_receipts @> ARRAY[previous_receipt]
   AND d.receipt->>'owner_id'=p_owner::text
   AND d.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
   AND d.receipt->>'decision_receipt_sha256' ~ '^sha256:[a-f0-9]{64}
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
   AND g.source_ref<>target->>'target_source_ref' AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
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
     AND r.verifier_readback->>'standing'='CURRENT_VERIFIED' FOR UPDATE;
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
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(
 p_owner uuid,p_known_before timestamptz,p_channel uuid,p_revision text,
 p_chat_source uuid,p_chat_head text,p_provider text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $scope$
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at)) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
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

CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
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
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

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
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;

   AND d.source_scope_id=source_scope.scope_id AND d.source_scope_revision=source_scope.scope_revision
   AND d.grant_activated_at=source_scope.grant_activated_at;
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
   AND g.source_ref<>target->>'target_source_ref' AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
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
     AND r.verifier_readback->>'standing'='CURRENT_VERIFIED' FOR UPDATE;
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
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(
 p_owner uuid,p_known_before timestamptz,p_channel uuid,p_revision text,
 p_chat_source uuid,p_chat_head text,p_provider text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $scope$
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at)) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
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

CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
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
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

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
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;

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

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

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
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;
);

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
 OR p_proof->>'schema' IS DISTINCT FROM 'reality-independent-outcome-source-readback-v1'
 OR p_proof->>'owner_id' IS DISTINCT FROM p_owner::text
 OR p_proof->>'target_observation_id' IS DISTINCT FROM p_event::text
 OR p_proof->'read_only' IS DISTINCT FROM 'true'::jsonb
 OR p_proof->'source_read_authorized' IS DISTINCT FROM 'true'::jsonb
 OR p_proof->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 OR coalesce(p_proof->>'outcome_check','') NOT IN ('MATCH','CONTRADICTS')
 OR coalesce(p_proof->>'source_receipt_sha256','') !~ '^sha256:[0-9a-f]{64}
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
   AND g.source_ref<>target->>'target_source_ref' AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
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
     AND r.verifier_readback->>'standing'='CURRENT_VERIFIED' FOR UPDATE;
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
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(
 p_owner uuid,p_known_before timestamptz,p_channel uuid,p_revision text,
 p_chat_source uuid,p_chat_head text,p_provider text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $scope$
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at)) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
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

CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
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
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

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
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;

 OR coalesce(p_proof->>'verified_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z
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
   AND g.source_ref<>target->>'target_source_ref' AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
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
     AND r.verifier_readback->>'standing'='CURRENT_VERIFIED' FOR UPDATE;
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
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(
 p_owner uuid,p_known_before timestamptz,p_channel uuid,p_revision text,
 p_chat_source uuid,p_chat_head text,p_provider text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $scope$
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at)) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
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

CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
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
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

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
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;

 THEN RETURN NULL; END IF;
 -- Same lock order as other evidence paths: source scope, allowance, target verdict.
 target:=reality_internal.read_external_outcome_verification_target_v1(p_owner,p_event,p_proof->>'target_receipt_sha256');
 IF target IS NULL THEN RETURN NULL; END IF;
 SELECT * INTO source_scope FROM reality_internal.read_external_observation_source_scope_v1(
  p_event,p_owner,p_proof->>'target_receipt_sha256');
 IF NOT FOUND THEN RETURN NULL; END IF;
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
  INSERT INTO reality_internal.external_universe_verdict_reconsideration_v1(
   correction_id,decision_event_id,decision_receipt_sha256,source_scope_id,source_scope_revision,grant_activated_at)
  SELECT saved.correction_id,d.event_id,d.receipt->>'decision_receipt_sha256',
   d.source_scope_id,d.source_scope_revision,d.grant_activated_at
  FROM reality_internal.external_universe_inquiry_v1 d
  WHERE d.basis_verifier_receipts @> ARRAY[previous_receipt]
   AND d.receipt->>'owner_id'=p_owner::text
   AND d.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
   AND d.receipt->>'decision_receipt_sha256' ~ '^sha256:[a-f0-9]{64}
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
   AND g.source_ref<>target->>'target_source_ref' AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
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
     AND r.verifier_readback->>'standing'='CURRENT_VERIFIED' FOR UPDATE;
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
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(
 p_owner uuid,p_known_before timestamptz,p_channel uuid,p_revision text,
 p_chat_source uuid,p_chat_head text,p_provider text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $scope$
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at)) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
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

CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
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
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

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
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;

   AND d.source_scope_id=source_scope.scope_id AND d.source_scope_revision=source_scope.scope_revision
   AND d.grant_activated_at=source_scope.grant_activated_at;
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
   AND g.source_ref<>target->>'target_source_ref' AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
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
     AND r.verifier_readback->>'standing'='CURRENT_VERIFIED' FOR UPDATE;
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
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(
 p_owner uuid,p_known_before timestamptz,p_channel uuid,p_revision text,
 p_chat_source uuid,p_chat_head text,p_provider text
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $scope$
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at)) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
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

CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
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
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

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
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb)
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

CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $host$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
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

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;
