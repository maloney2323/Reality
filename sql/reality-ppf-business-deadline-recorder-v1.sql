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

CREATE OR REPLACE FUNCTION reality_internal.ppf_business_deadline_source_v1(
 p_owner_id uuid,p_shift_id uuid,p_work text,p_source text
) RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE g jsonb;
BEGIN
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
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
