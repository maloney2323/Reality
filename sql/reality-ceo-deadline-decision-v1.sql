BEGIN;
-- A private, exact-event CEO allowance and append-once decision. Do not
-- grant this table to the delivery role. Installing it activates nothing.
CREATE TABLE IF NOT EXISTS reality_internal.ceo_deadline_review_decisions_v1(
 observation_sha256 text UNIQUE CHECK(observation_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 owner_id uuid NOT NULL, shift_id uuid NOT NULL, expectation_id uuid PRIMARY KEY,
 expectation_receipt_sha256 text NOT NULL CHECK(expectation_receipt_sha256 ~ '^sha256:[a-f0-9]{64}
 owner_approval_receipt_sha256 text NOT NULL CHECK(owner_approval_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 expires_at timestamptz NOT NULL, revoked_at timestamptz,
 claim_id uuid UNIQUE, claimed_basis jsonb, decision jsonb, recorded_at timestamptz,
 CHECK((claim_id IS NULL)=(claimed_basis IS NULL)),
 CHECK((decision IS NULL)=(recorded_at IS NULL))
);
ALTER TABLE reality_internal.ceo_deadline_review_decisions_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.ceo_deadline_review_decisions_v1 FROM PUBLIC,anon,authenticated,service_role;

-- Only authenticated owner ingress may call this private operation. The
-- attestation is a digest of its signed, deployment-bound explicit opt-in.
-- Deadline and one-use approval commit in the same transaction.
CREATE OR REPLACE FUNCTION reality_internal.confirm_deadline_with_exact_ceo_review_v1(
 p_owner uuid,p_packet uuid,p_expectation uuid,p_due timestamptz,p_head text,
 p_confirmed_at timestamptz,p_approval_receipt text
) RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE confirmed jsonb; a reality_internal.owner_business_original_effect_approvals_v1;
 slot reality_internal.ceo_deadline_review_decisions_v1;
BEGIN
 IF p_confirmed_at IS NULL OR NOT pg_catalog.isfinite(p_confirmed_at)
  OR p_confirmed_at>pg_catalog.clock_timestamp() OR p_due IS NULL OR NOT pg_catalog.isfinite(p_due)
  OR p_due<=p_confirmed_at OR p_due>p_confirmed_at+interval '6 days'
  OR coalesce(p_approval_receipt,'') !~ '^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 confirmed:=reality_internal.confirm_ppf_business_deadline_v1(p_owner,p_packet,p_expectation,p_due,p_head,p_confirmed_at);
 IF confirmed IS NULL THEN RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.owner_business_original_effect_approvals_v1
  WHERE packet_id=p_packet AND owner_id=p_owner AND ppf_business_expectation_id=p_expectation;
 IF NOT FOUND OR a.ppf_business_expectation_receipt_sha256 IS DISTINCT FROM confirmed->>'expectation_receipt_sha256'
 THEN RETURN NULL; END IF;
 SELECT * INTO slot FROM reality_internal.ceo_deadline_review_decisions_v1
  WHERE expectation_id=p_expectation FOR UPDATE;
 IF FOUND THEN
  IF slot.owner_id IS DISTINCT FROM p_owner OR slot.shift_id IS DISTINCT FROM a.shift_id
   OR slot.expectation_receipt_sha256 IS DISTINCT FROM a.ppf_business_expectation_receipt_sha256
   OR slot.owner_approval_receipt_sha256 IS DISTINCT FROM p_approval_receipt OR slot.revoked_at IS NOT NULL
  THEN RETURN NULL; END IF;
 ELSE
  IF a.ppf_business_deadline_observation IS NOT NULL THEN RETURN NULL; END IF;
  INSERT INTO reality_internal.ceo_deadline_review_decisions_v1(owner_id,shift_id,expectation_id,
   expectation_receipt_sha256,owner_approval_receipt_sha256,expires_at) VALUES(p_owner,a.shift_id,p_expectation,
   a.ppf_business_expectation_receipt_sha256,p_approval_receipt,p_due+interval '1 day');
 END IF;
 RETURN confirmed||pg_catalog.jsonb_build_object('ceo_review_scope','ONE_ADVISORY_DEADLINE_REVIEW',
  'ceo_approval_receipt_sha256',p_approval_receipt,'model_inquiry_authorized',false,'execution_authorized',false);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.confirm_deadline_with_exact_ceo_review_v1(uuid,uuid,uuid,timestamptz,text,timestamptz,text)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.claim_exact_ceo_deadline_review_v1(
 p_owner uuid,p_shift uuid,p_expectation uuid,p_receipt text
) RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE slot reality_internal.ceo_deadline_review_decisions_v1; basis jsonb;
BEGIN
 SELECT * INTO slot FROM reality_internal.ceo_deadline_review_decisions_v1
  WHERE expectation_id=p_expectation AND owner_id=p_owner AND shift_id=p_shift
  FOR UPDATE;
 IF NOT FOUND OR slot.revoked_at IS NOT NULL OR slot.expires_at<=pg_catalog.clock_timestamp()
  OR (slot.observation_sha256 IS NOT NULL AND slot.observation_sha256<>p_receipt) THEN RETURN NULL; END IF;
 IF slot.decision IS NOT NULL THEN
  RETURN pg_catalog.jsonb_build_object('status','CEO_DECISION_ALREADY_RECORDED','observation_sha256',p_receipt,
   'decision',slot.decision,'model_inquiry_authorized',false,'execution_authorized',false);
 END IF;
 -- Uncertain delivery after claiming never buys another model call.
 IF slot.claim_id IS NOT NULL THEN RETURN NULL; END IF;
 basis:=reality_internal.read_exact_ceo_deadline_review_event_v1(p_owner,p_shift,p_expectation,p_receipt);
 IF basis IS NULL OR basis#>>'{evidence,expectation_receipt_sha256}' IS DISTINCT FROM slot.expectation_receipt_sha256
 THEN RETURN NULL; END IF;
 UPDATE reality_internal.ceo_deadline_review_decisions_v1 SET
  claim_id=pg_catalog.gen_random_uuid(),claimed_basis=basis,observation_sha256=p_receipt WHERE expectation_id=p_expectation
  RETURNING * INTO slot;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_CEO_DEADLINE_REVIEW_CLAIMED','claim_id',slot.claim_id,
  'observation_sha256',p_receipt,'basis',basis,'model_inquiry_authorized',true,'execution_authorized',false);
END $fn$;

CREATE OR REPLACE FUNCTION reality_internal.record_exact_ceo_deadline_decision_v1(
 p_owner uuid,p_shift uuid,p_expectation uuid,p_receipt text,p_claim uuid,p_decision jsonb
) RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE slot reality_internal.ceo_deadline_review_decisions_v1;
BEGIN
 SELECT * INTO slot FROM reality_internal.ceo_deadline_review_decisions_v1
  WHERE observation_sha256=p_receipt AND owner_id=p_owner AND shift_id=p_shift AND expectation_id=p_expectation
   AND claim_id=p_claim FOR UPDATE;
 IF NOT FOUND OR slot.revoked_at IS NOT NULL OR slot.expires_at<=pg_catalog.clock_timestamp() THEN RETURN NULL; END IF;
 IF slot.decision IS NOT NULL THEN
  IF slot.decision IS DISTINCT FROM p_decision THEN RETURN NULL; END IF;
  RETURN pg_catalog.jsonb_build_object('status','CEO_DECISION_ALREADY_RECORDED','observation_sha256',p_receipt,
   'decision',slot.decision,'model_inquiry_authorized',false,'execution_authorized',false);
 END IF;
 IF reality_internal.read_exact_ceo_deadline_review_event_v1(p_owner,p_shift,p_expectation,p_receipt)
     IS DISTINCT FROM slot.claimed_basis THEN RETURN NULL; END IF;
 IF pg_catalog.jsonb_typeof(p_decision) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 IF (SELECT count(*) FROM pg_catalog.jsonb_object_keys(p_decision))<>4
  OR coalesce(p_decision->>'disposition','') NOT IN ('REVIEW_EXPECTATION','DEFER')
  OR pg_catalog.jsonb_typeof(p_decision->'reason') IS DISTINCT FROM 'string'
  OR pg_catalog.length(pg_catalog.btrim(coalesce(p_decision->>'reason',''))) NOT BETWEEN 1 AND 279
  OR coalesce(p_decision->>'mission_revision','') !~ '^[1-9][0-9]{0,15}$'
  OR coalesce(p_decision->>'mission_receipt_id','') !~ '^[a-fA-F0-9]{8}(-[a-fA-F0-9]{4}){3}-[a-fA-F0-9]{12}$'
 THEN RETURN NULL; END IF;
 UPDATE reality_internal.ceo_deadline_review_decisions_v1 SET decision=p_decision,recorded_at=pg_catalog.clock_timestamp()
  WHERE observation_sha256=p_receipt;
 RETURN pg_catalog.jsonb_build_object('status','CEO_DECISION_RECORDED','observation_sha256',p_receipt,
  'decision',p_decision,'model_inquiry_authorized',false,'execution_authorized',false);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.claim_exact_ceo_deadline_review_v1(uuid,uuid,uuid,text),
 reality_internal.record_exact_ceo_deadline_decision_v1(uuid,uuid,uuid,text,uuid,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
),
 owner_approval_receipt_sha256 text NOT NULL CHECK(owner_approval_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 expires_at timestamptz NOT NULL, revoked_at timestamptz,
 claim_id uuid UNIQUE, claimed_basis jsonb, decision jsonb, recorded_at timestamptz,
 CHECK((claim_id IS NULL)=(claimed_basis IS NULL)),
 CHECK((decision IS NULL)=(recorded_at IS NULL))
);
ALTER TABLE reality_internal.ceo_deadline_review_decisions_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.ceo_deadline_review_decisions_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.claim_exact_ceo_deadline_review_v1(
 p_owner uuid,p_shift uuid,p_expectation uuid,p_receipt text
) RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE slot reality_internal.ceo_deadline_review_decisions_v1; basis jsonb;
BEGIN
 SELECT * INTO slot FROM reality_internal.ceo_deadline_review_decisions_v1
  WHERE observation_sha256=p_receipt AND owner_id=p_owner AND shift_id=p_shift AND expectation_id=p_expectation
  FOR UPDATE;
 IF NOT FOUND OR slot.revoked_at IS NOT NULL OR slot.expires_at<=pg_catalog.clock_timestamp() THEN RETURN NULL; END IF;
 IF slot.decision IS NOT NULL THEN
  RETURN pg_catalog.jsonb_build_object('status','CEO_DECISION_ALREADY_RECORDED','observation_sha256',p_receipt,
   'decision',slot.decision,'model_inquiry_authorized',false,'execution_authorized',false);
 END IF;
 -- Uncertain delivery after claiming never buys another model call.
 IF slot.claim_id IS NOT NULL THEN RETURN NULL; END IF;
 basis:=reality_internal.read_exact_ceo_deadline_review_event_v1(p_owner,p_shift,p_expectation,p_receipt);
 IF basis IS NULL THEN RETURN NULL; END IF;
 UPDATE reality_internal.ceo_deadline_review_decisions_v1 SET
  claim_id=pg_catalog.gen_random_uuid(),claimed_basis=basis WHERE observation_sha256=p_receipt
  RETURNING * INTO slot;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_CEO_DEADLINE_REVIEW_CLAIMED','claim_id',slot.claim_id,
  'observation_sha256',p_receipt,'basis',basis,'model_inquiry_authorized',true,'execution_authorized',false);
END $fn$;

CREATE OR REPLACE FUNCTION reality_internal.record_exact_ceo_deadline_decision_v1(
 p_owner uuid,p_shift uuid,p_expectation uuid,p_receipt text,p_claim uuid,p_decision jsonb
) RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE slot reality_internal.ceo_deadline_review_decisions_v1;
BEGIN
 SELECT * INTO slot FROM reality_internal.ceo_deadline_review_decisions_v1
  WHERE observation_sha256=p_receipt AND owner_id=p_owner AND shift_id=p_shift AND expectation_id=p_expectation
   AND claim_id=p_claim FOR UPDATE;
 IF NOT FOUND OR slot.revoked_at IS NOT NULL OR slot.expires_at<=pg_catalog.clock_timestamp() THEN RETURN NULL; END IF;
 IF slot.decision IS NOT NULL THEN
  IF slot.decision IS DISTINCT FROM p_decision THEN RETURN NULL; END IF;
  RETURN pg_catalog.jsonb_build_object('status','CEO_DECISION_ALREADY_RECORDED','observation_sha256',p_receipt,
   'decision',slot.decision,'model_inquiry_authorized',false,'execution_authorized',false);
 END IF;
 IF reality_internal.read_exact_ceo_deadline_review_event_v1(p_owner,p_shift,p_expectation,p_receipt)
     IS DISTINCT FROM slot.claimed_basis THEN RETURN NULL; END IF;
 IF pg_catalog.jsonb_typeof(p_decision) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 IF (SELECT count(*) FROM pg_catalog.jsonb_object_keys(p_decision))<>4
  OR coalesce(p_decision->>'disposition','') NOT IN ('REVIEW_EXPECTATION','DEFER')
  OR pg_catalog.jsonb_typeof(p_decision->'reason') IS DISTINCT FROM 'string'
  OR pg_catalog.length(pg_catalog.btrim(coalesce(p_decision->>'reason',''))) NOT BETWEEN 1 AND 279
  OR coalesce(p_decision->>'mission_revision','') !~ '^[1-9][0-9]{0,15}$'
  OR coalesce(p_decision->>'mission_receipt_id','') !~ '^[a-fA-F0-9]{8}(-[a-fA-F0-9]{4}){3}-[a-fA-F0-9]{12}$'
 THEN RETURN NULL; END IF;
 UPDATE reality_internal.ceo_deadline_review_decisions_v1 SET decision=p_decision,recorded_at=pg_catalog.clock_timestamp()
  WHERE observation_sha256=p_receipt;
 RETURN pg_catalog.jsonb_build_object('status','CEO_DECISION_RECORDED','observation_sha256',p_receipt,
  'decision',p_decision,'model_inquiry_authorized',false,'execution_authorized',false);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.claim_exact_ceo_deadline_review_v1(uuid,uuid,uuid,text),
 reality_internal.record_exact_ceo_deadline_decision_v1(uuid,uuid,uuid,text,uuid,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
