-- Draft qualification: bind one confirmed business deadline to the existing
-- Continuity proof and independently observe it. No execution or retry path.
ALTER TABLE reality_internal.owner_business_original_effect_approvals_v1
 ADD COLUMN IF NOT EXISTS ppf_business_deadline_basis jsonb,
 ADD COLUMN IF NOT EXISTS ppf_business_deadline_observation jsonb;

CREATE OR REPLACE FUNCTION reality_internal.protect_ppf_business_deadline_basis_v1()
RETURNS trigger LANGUAGE plpgsql SET search_path TO '' AS $fn$
BEGIN
 IF (TG_OP='INSERT' AND
   (NEW.ppf_business_deadline_basis IS NOT NULL OR NEW.ppf_business_deadline_observation IS NOT NULL))
  OR (TG_OP='UPDATE' AND
   (NEW.ppf_business_deadline_basis,NEW.ppf_business_deadline_observation) IS DISTINCT FROM
   (OLD.ppf_business_deadline_basis,OLD.ppf_business_deadline_observation))
 THEN
  IF current_user IS DISTINCT FROM (SELECT pg_catalog.pg_get_userbyid(c.relowner)
      FROM pg_catalog.pg_class c WHERE c.oid=TG_RELID)
  THEN RAISE EXCEPTION 'PPF_DEADLINE_TRUSTED_LEDGER_WRITER_REQUIRED'; END IF;
 END IF;
 IF TG_OP='UPDATE' AND
  ((OLD.ppf_business_deadline_basis IS NOT NULL AND
     NEW.ppf_business_deadline_basis IS DISTINCT FROM OLD.ppf_business_deadline_basis)
   OR (OLD.ppf_business_deadline_observation IS NOT NULL AND
     NEW.ppf_business_deadline_observation IS DISTINCT FROM OLD.ppf_business_deadline_observation))
 THEN RAISE EXCEPTION 'PPF_DEADLINE_BASIS_OR_OBSERVATION_IMMUTABLE'; END IF;
 RETURN NEW;
END $fn$;

DROP TRIGGER IF EXISTS protect_ppf_business_deadline_basis_v1
 ON reality_internal.owner_business_original_effect_approvals_v1;
CREATE TRIGGER protect_ppf_business_deadline_basis_v1 BEFORE INSERT OR UPDATE
 ON reality_internal.owner_business_original_effect_approvals_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.protect_ppf_business_deadline_basis_v1();

-- The deadline writer owns the private ledger, but the existing read-only
-- guard and its upstream readers require the service role. Change roles only
-- for that fixed read, in the same transaction. Do not loosen either guard
-- or let the read role write deadline evidence.
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_business_deadline_continuity_v1(uuid)
RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path TO '' AS $fn$
 SELECT public.reality_read_final_loop_shared_continuity_guard_v1($1)
$fn$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_business_deadline_continuity_v1(uuid)
 FROM PUBLIC,anon,authenticated;
DO $fn$
DECLARE writer name:=current_user;
 had_schema_create boolean:=pg_catalog.has_schema_privilege('service_role','reality_internal','CREATE');
BEGIN
 IF NOT had_schema_create THEN GRANT CREATE ON SCHEMA reality_internal TO service_role; END IF;
 ALTER FUNCTION reality_internal.read_ppf_business_deadline_continuity_v1(uuid) OWNER TO service_role;
 EXECUTE pg_catalog.format('GRANT EXECUTE ON FUNCTION reality_internal.read_ppf_business_deadline_continuity_v1(uuid) TO %I',writer);
 IF NOT had_schema_create THEN REVOKE CREATE ON SCHEMA reality_internal FROM service_role; END IF;
END $fn$;

CREATE OR REPLACE FUNCTION reality_internal.ppf_business_deadline_source_v1(
 p_owner_id uuid,p_shift_id uuid,p_work text,p_source text
) RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE g jsonb;
BEGIN
 g:=reality_internal.read_ppf_business_deadline_continuity_v1(p_shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED' OR g->>'execution_authorized' IS DISTINCT FROM 'false'
  OR g->>'owner_id' IS DISTINCT FROM p_owner_id::text OR g->>'shift_id' IS DISTINCT FROM p_shift_id::text
  OR COALESCE(g->>'continuity_root_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
  OR COALESCE(g->>'continuity_head_sha256','') !~ '^sha256:[0-9a-f]{64}$'
  OR COALESCE(g->>'revision','') !~ '^[1-9][0-9]{0,8}$'
 THEN RETURN NULL; END IF;
 IF (SELECT count(*) FROM pg_catalog.jsonb_array_elements(
     CASE WHEN pg_catalog.jsonb_typeof(g->'obligations')='array' THEN g->'obligations' ELSE '[]'::jsonb END) x
     WHERE x->>'original_work_id'=p_work AND x->>'source_ref'=p_source
       AND x->>'continuity_identity_verified'='true')<>1
 THEN RETURN NULL; END IF;
 RETURN pg_catalog.jsonb_build_object('continuity_root_id',g->>'continuity_root_id',
  'continuity_head',g->>'continuity_head_sha256','revision',(g->>'revision')::int);
END $fn$;

-- Private entry for the authenticated owner-confirmation caller. An effect
-- approval, model suggestion or lease alone must never call this routine.
DROP FUNCTION IF EXISTS reality_internal.confirm_ppf_business_deadline_v1(uuid,uuid,uuid,timestamptz,text);
CREATE OR REPLACE FUNCTION reality_internal.confirm_ppf_business_deadline_v1(
 p_owner_id uuid,p_packet_id uuid,p_confirmation_id uuid,p_due_at timestamptz,
 p_current_head text,p_confirmed_at timestamptz
) RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE a record; src jsonb; b jsonb; receipt text;
 confirmed_at timestamptz:=COALESCE(p_confirmed_at,pg_catalog.statement_timestamp());
BEGIN
 IF p_confirmation_id IS NULL OR p_due_at IS NULL OR NOT pg_catalog.isfinite(p_due_at)
  OR COALESCE(p_current_head,'') !~ '^sha256:[0-9a-f]{64}$' THEN RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.owner_business_original_effect_approvals_v1
  WHERE owner_id=p_owner_id AND packet_id=p_packet_id FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 src:=reality_internal.ppf_business_deadline_source_v1(a.owner_id,a.shift_id,a.original_work_id,a.source_ref);
 IF src->>'continuity_head' IS DISTINCT FROM p_current_head THEN RETURN NULL; END IF;
 IF a.ppf_business_expectation_id IS NOT NULL THEN
  IF a.ppf_business_expectation_id IS DISTINCT FROM p_confirmation_id
   OR a.ppf_business_due_at IS DISTINCT FROM p_due_at OR a.ppf_business_deadline_basis IS DISTINCT FROM src
  THEN RETURN NULL; END IF;
 ELSE
  IF NOT pg_catalog.isfinite(confirmed_at) OR confirmed_at>pg_catalog.statement_timestamp()
   OR p_due_at<=confirmed_at THEN RETURN NULL; END IF;
  b:=pg_catalog.jsonb_build_array(p_confirmation_id,a.owner_id,a.shift_id,a.packet_id,a.original_work_id,
   a.source_ref,pg_catalog.date_part('epoch',p_due_at),pg_catalog.date_part('epoch',confirmed_at),src);
  receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(b::text,'UTF8')),'hex');
  UPDATE reality_internal.owner_business_original_effect_approvals_v1
   SET ppf_business_expectation_id=p_confirmation_id,ppf_business_due_at=p_due_at,
    ppf_business_expectation_receipt_sha256=receipt,ppf_business_deadline_basis=src WHERE packet_id=a.packet_id;
 END IF;
 RETURN reality_internal.read_ppf_business_deadline_publication_v1(p_owner_id,a.shift_id,p_confirmation_id);
END $fn$;

-- Private exact entry for an authenticated delayed event. An observation is not
-- a failure, receipt of execution, or permission. Re-read independent outcome
-- evidence even if a wake publication acknowledgement was lost.
CREATE OR REPLACE FUNCTION reality_internal.observe_ppf_business_deadline_v1(
 p_expectation_id uuid,p_expectation_receipt_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE a record; src jsonb; proof jsonb; detail jsonb; result_status text;
BEGIN
 SELECT * INTO a FROM reality_internal.owner_business_original_effect_approvals_v1
  WHERE ppf_business_expectation_id=p_expectation_id
   AND ppf_business_expectation_receipt_sha256=p_expectation_receipt_sha256 FOR UPDATE;
 IF NOT FOUND OR a.ppf_business_deadline_basis IS NULL THEN RETURN NULL; END IF;
 IF a.ppf_business_deadline_observation IS NOT NULL THEN
  RETURN pg_catalog.jsonb_build_object('status','OBSERVATION_ALREADY_RECORDED','executionAuthorized',false,
   'receipt',a.ppf_business_deadline_observation->>'receipt_sha256');
 END IF;
 IF a.ppf_business_due_at>pg_catalog.clock_timestamp() THEN RETURN NULL; END IF;
 src:=reality_internal.ppf_business_deadline_source_v1(a.owner_id,a.shift_id,a.original_work_id,a.source_ref);
 IF src IS NULL THEN RETURN NULL; END IF;
 IF src IS DISTINCT FROM a.ppf_business_deadline_basis THEN
  RETURN pg_catalog.jsonb_build_object('status','EXPECTATION_SUPERSEDED','executionAuthorized',false);
 END IF;
 BEGIN
  proof:=reality_internal.read_provider_neutral_original_settlement_v1(a.owner_id,a.shift_id,a.source_ref);
  result_status:=CASE WHEN proof->>'status'='INDEPENDENT_PROVIDER_ORIGINAL_SETTLEMENT_READ_BACK'
   AND proof->>'independent_original_outcome_verified'='true'
   AND proof#>>'{receipt,original_work_id}'=a.original_work_id
   AND a.provider_attempt_scope IS NOT NULL AND proof#>'{receipt,provider_scope}'=a.provider_attempt_scope
   THEN 'INDEPENDENT_OUTCOME_VERIFIED' ELSE 'DEADLINE_DUE_OUTCOME_UNVERIFIED' END;
 EXCEPTION WHEN OTHERS THEN
  result_status:='INDEPENDENT_VERIFIER_UNAVAILABLE';
 END;
 IF reality_internal.ppf_business_deadline_source_v1(a.owner_id,a.shift_id,a.original_work_id,a.source_ref)
  IS DISTINCT FROM src THEN RETURN NULL; END IF;
 detail:=pg_catalog.jsonb_build_object('status',result_status,'expectation_id',p_expectation_id,
  'expectation_receipt_sha256',p_expectation_receipt_sha256,'due_at',a.ppf_business_due_at,
  'observed_at',pg_catalog.clock_timestamp(),'observation_only',true,'execution_authorized',false);
 UPDATE reality_internal.owner_business_original_effect_approvals_v1 SET ppf_business_deadline_observation=
  detail||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(
    pg_catalog.sha256(pg_catalog.convert_to(detail::text,'UTF8')),'hex')) WHERE packet_id=a.packet_id
  RETURNING ppf_business_deadline_observation INTO detail;
 RETURN pg_catalog.jsonb_build_object('status','OBSERVATION_RECORDED','executionAuthorized',false,
  'receipt',detail->>'receipt_sha256');
END $fn$;


CREATE OR REPLACE FUNCTION reality_internal.read_exact_ppf_business_deadline_v1(p_expectation_id uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE a record; src jsonb;
BEGIN
 SELECT * INTO a FROM reality_internal.owner_business_original_effect_approvals_v1
  WHERE ppf_business_expectation_id=p_expectation_id;
 IF NOT FOUND OR a.ppf_business_deadline_basis IS NULL THEN RETURN pg_catalog.jsonb_build_object('status','NOT_FOUND'); END IF;
 src:=reality_internal.ppf_business_deadline_source_v1(a.owner_id,a.shift_id,a.original_work_id,a.source_ref);
 IF src IS NULL THEN RETURN pg_catalog.jsonb_build_object('status','UNAVAILABLE'); END IF;
 IF src IS DISTINCT FROM a.ppf_business_deadline_basis THEN RETURN pg_catalog.jsonb_build_object('status','SUPERSEDED'); END IF;
 RETURN pg_catalog.jsonb_build_object('status','CURRENT','expectation',pg_catalog.jsonb_build_object(
  'expectationId',a.ppf_business_expectation_id,'ownerId',a.owner_id,'shiftId',a.shift_id,
  'kind','OWNER_CONFIRMED_BUSINESS_DEADLINE','continuityRootId',src->>'continuity_root_id',
  'continuityHead',src->>'continuity_head','revision',src->'revision',
  'expectationReceipt',a.ppf_business_expectation_receipt_sha256,
  'dueAt',pg_catalog.to_char(a.ppf_business_due_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"')));
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.read_exact_ppf_business_deadline_v1(uuid), reality_internal.protect_ppf_business_deadline_basis_v1(),
 reality_internal.ppf_business_deadline_source_v1(uuid,uuid,text,text),
 reality_internal.confirm_ppf_business_deadline_v1(uuid,uuid,uuid,timestamptz,text,timestamptz),
 reality_internal.observe_ppf_business_deadline_v1(uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- Use the existing owner/shift read boundary, never the observation writer.
-- Only the native business expectation (not a lease) establishes a due time.
CREATE OR REPLACE FUNCTION reality_internal.project_business_deadline_for_ceo_v1(
 a reality_internal.owner_business_original_effect_approvals_v1
) RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path TO '' AS $fn$
DECLARE basis jsonb:=a.ppf_business_deadline_basis; obs jsonb:=a.ppf_business_deadline_observation;
 proof jsonb; chronology jsonb; state text; due boolean; observed_at timestamptz;
BEGIN
 IF basis IS NULL OR a.ppf_business_expectation_id IS NULL OR a.ppf_business_due_at IS NULL
  OR NOT pg_catalog.isfinite(a.ppf_business_due_at)
  OR coalesce(a.ppf_business_expectation_receipt_sha256,'') !~ '^sha256:[a-f0-9]{64}$'
  OR reality_internal.ppf_business_deadline_source_v1(a.owner_id,a.shift_id,a.original_work_id,a.source_ref)
     IS DISTINCT FROM basis THEN RETURN NULL; END IF;
 IF obs IS NOT NULL AND (obs->>'expectation_id' IS DISTINCT FROM a.ppf_business_expectation_id::text
  OR obs->>'expectation_receipt_sha256' IS DISTINCT FROM a.ppf_business_expectation_receipt_sha256
  OR obs->>'execution_authorized' IS DISTINCT FROM 'false' OR obs->>'observation_only' IS DISTINCT FROM 'true'
  OR obs->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
     pg_catalog.convert_to((obs-'receipt_sha256')::text,'UTF8')),'hex')) THEN RETURN NULL; END IF;
 -- Use the statement clock for unobserved work. A verified native
 -- observation carries its own authoritative time; a long statement may
 -- have started before that deadline even though it can read the receipt.
 IF obs IS NOT NULL THEN
  observed_at:=(obs->>'observed_at')::timestamptz;
  IF observed_at IS NULL OR NOT pg_catalog.isfinite(observed_at)
   OR (obs->>'due_at')::timestamptz IS DISTINCT FROM a.ppf_business_due_at
   OR observed_at<a.ppf_business_due_at THEN RETURN NULL; END IF;
 END IF;
 due:=observed_at IS NOT NULL OR a.ppf_business_due_at<=pg_catalog.statement_timestamp();
 state:=CASE WHEN due THEN 'DEADLINE_DUE_OUTCOME_UNVERIFIED' ELSE 'BUSINESS_DEADLINE_NOT_DUE' END;
 -- Fresh proof can change the current assessment, not the prior observation.
 BEGIN
  proof:=reality_internal.read_provider_neutral_original_settlement_v1(a.owner_id,a.shift_id,a.source_ref);
  IF proof->>'status'='INDEPENDENT_PROVIDER_ORIGINAL_SETTLEMENT_READ_BACK'
   AND proof->>'independent_original_outcome_verified'='true'
   AND proof#>>'{receipt,original_work_id}'=a.original_work_id
   AND pg_catalog.jsonb_typeof(a.provider_attempt_scope)='object'
   AND a.provider_attempt_scope<>'{}'::jsonb AND proof#>'{receipt,provider_scope}'=a.provider_attempt_scope
  THEN state:='INDEPENDENT_OUTCOME_VERIFIED'; chronology:=proof->'chronology'; END IF;
 EXCEPTION WHEN OTHERS THEN state:='INDEPENDENT_VERIFIER_UNAVAILABLE'; END;
 RETURN pg_catalog.jsonb_build_object(
  'packet_id',a.packet_id,'original_work_id',a.original_work_id,'source_ref',a.source_ref,
  'continuity_root_id',basis->>'continuity_root_id','continuity_revision',basis->'revision',
  'continuity_head_sha256',basis->>'continuity_head','due_at',a.ppf_business_due_at,
  'checkpoint_kind','OWNER_CONFIRMED_BUSINESS_DEADLINE','checkpoint_due',due,
  'expectation_id',a.ppf_business_expectation_id,'expectation_receipt_sha256',a.ppf_business_expectation_receipt_sha256,
  'expected_business_completion_at',a.ppf_business_due_at,'business_deadline_status','OWNER_CONFIRMED_BUSINESS_DEADLINE',
  'status',state,'receipt_sha256',obs->>'receipt_sha256','recorded_observation_status',obs->>'status',
  'checkpoint_observed_at',obs->'observed_at','actual_event_at',chronology->'actual_event_at',
  'provider_observed_at',chronology->'provider_observed_at',
  'independent_verification_recorded_at',chronology->'independent_verification_recorded_at',
  'understanding_asserted_at',chronology->'understanding_asserted_at',
  'non_occurrence_verified',false,'execution_authorized',false,'retry_authorized',false);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.project_business_deadline_for_ceo_v1(
 reality_internal.owner_business_original_effect_approvals_v1) FROM PUBLIC,anon,authenticated,service_role;


-- The committed observation is the replay-stable event identity. Independently
-- reread it against current Continuity and outcome evidence before presenting
-- it for executive review. This is not a worker claim or a model allowance.
CREATE OR REPLACE FUNCTION reality_internal.read_exact_ceo_deadline_review_event_v1(
 p_owner_id uuid,p_shift_id uuid,p_expectation_id uuid,p_observation_sha256 text
) RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path TO '' AS $fn$
DECLARE a reality_internal.owner_business_original_effect_approvals_v1; witness jsonb;
BEGIN
 IF p_owner_id IS NULL OR p_shift_id IS NULL OR p_expectation_id IS NULL
  OR coalesce(p_observation_sha256,'') !~ '^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.owner_business_original_effect_approvals_v1
 WHERE owner_id=p_owner_id AND shift_id=p_shift_id AND ppf_business_expectation_id=p_expectation_id
  AND ppf_business_deadline_observation->>'receipt_sha256'=p_observation_sha256;
 IF NOT FOUND THEN RETURN NULL; END IF;
 witness:=reality_internal.project_business_deadline_for_ceo_v1(a);
 IF witness IS NULL OR witness->>'checkpoint_due' IS DISTINCT FROM 'true'
  OR witness->>'receipt_sha256' IS DISTINCT FROM p_observation_sha256
  OR coalesce(witness->>'recorded_observation_status','') NOT IN
      ('DEADLINE_DUE_OUTCOME_UNVERIFIED','INDEPENDENT_VERIFIER_UNAVAILABLE')
  OR coalesce(witness->>'status','') NOT IN ('DEADLINE_DUE_OUTCOME_UNVERIFIED','INDEPENDENT_VERIFIER_UNAVAILABLE')
 THEN RETURN NULL; END IF;
 RETURN pg_catalog.jsonb_build_object('status','CEO_DEADLINE_REVIEW_EVIDENCE_READY',
  'observation_sha256',p_observation_sha256,'owner_id',a.owner_id,'shift_id',a.shift_id,
  'expectation_id',p_expectation_id,'evidence',witness,'read_only',true,
  'model_inquiry_authorized',false,'execution_authorized',false);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_ceo_deadline_review_event_v1(uuid,uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- Install after reality-final-loop-expectation-deadlines-v1.sql. Preserve the
-- 16-row bound, show business deadlines first and mark any omissions.
CREATE OR REPLACE FUNCTION public.reality_read_owner_ppf_expectation_deadlines_v1(p_owner_id uuid,p_shift_id uuid)
 RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO '' AS $fn$
 WITH candidates AS MATERIALIZED (
  SELECT p AS item,k.business
  FROM reality_internal.owner_business_original_effect_approvals_v1 p
  CROSS JOIN (VALUES (true),(false)) AS k(business)
  WHERE p.owner_id=p_owner_id AND p.shift_id=p_shift_id AND
   CASE WHEN k.business THEN p.ppf_business_expectation_id IS NOT NULL
        ELSE p.provider_reservation_binding ? 'ppf_deadline' END
  ORDER BY k.business DESC,p.ppf_business_due_at ASC NULLS LAST,p.reserved_at DESC,p.packet_id LIMIT 17
 ), rows_to_show AS MATERIALIZED (
  SELECT pg_catalog.row_number() OVER(ORDER BY business DESC,(item).ppf_business_due_at ASC NULLS LAST,
   (item).reserved_at DESC,(item).packet_id) AS n,
   CASE WHEN business THEN reality_internal.project_business_deadline_for_ceo_v1(item)
    ELSE reality_internal.project_ppf_expectation_deadline_v1((item).provider_reservation_binding,
     (item).provider_attempt_scope,(item).ppf_deadline_observation) END AS witness
  FROM candidates
 )
 SELECT pg_catalog.jsonb_build_object('status','PPF_EXPECTATION_DEADLINES_READ_ONLY',
  'owner_id',p_owner_id,'shift_id',p_shift_id,'read_only',true,'execution_authorized',false,
  'coverage_complete',pg_catalog.count(*)<=16 AND pg_catalog.count(*) FILTER(WHERE witness IS NULL)=0,
  'expectations',coalesce(pg_catalog.jsonb_agg(witness ORDER BY n)
   FILTER(WHERE n<=16 AND witness IS NOT NULL),'[]'::jsonb))
 FROM rows_to_show
$fn$;
REVOKE ALL ON FUNCTION public.reality_read_owner_ppf_expectation_deadlines_v1(uuid,uuid) FROM PUBLIC,anon,authenticated;
