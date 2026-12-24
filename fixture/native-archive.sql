-- Supplemental private record on the same original Ledger row; never returned
-- in claim/Chat responses. No new grants or public endpoint.
ALTER TABLE reality_internal.external_universe_inquiry_v1
 ADD COLUMN IF NOT EXISTS decision_basis_archive jsonb;

CREATE OR REPLACE FUNCTION reality_internal.freeze_universe_decision_basis_v1(
 p_mode text,p_event uuid,p_owner uuid,p_claim uuid,p_evidence text,p_snapshot text,
 p_recorded_at timestamptz,p_slice jsonb,p_decision_text text,p_signals jsonb)
RETURNS jsonb
LANGUAGE plpgsql SECURITY INVOKER IMMUTABLE SET search_path=''
AS $basis$
DECLARE item jsonb; notes jsonb; t timestamptz; recorded_stamp text; basis jsonb; evidence jsonb;
BEGIN
 IF p_mode IS NULL OR p_mode NOT IN ('ordinary','funded') OR
    p_event IS NULL OR p_owner IS NULL OR p_claim IS NULL OR
    coalesce(p_evidence,'')!~'^sha256:[0-9a-f]{64}$' OR
    coalesce(p_snapshot,'')!~'^sha256:[0-9a-f]{64}$' OR
    p_recorded_at IS NULL OR NOT isfinite(p_recorded_at) OR
    jsonb_typeof(p_slice) IS DISTINCT FROM 'object' OR
    coalesce(octet_length(p_decision_text),0) NOT BETWEEN 2 AND 10000 OR
    jsonb_typeof(p_signals) IS DISTINCT FROM 'object' OR
    coalesce(p_signals->>'intake_packet','') !~ '^rsp:[a-f0-9]{32}$' OR
    coalesce(p_signals->>'output_packet','') !~ '^rsp:[a-f0-9]{32}$' OR
    coalesce(p_signals->>'intake_transformation','') !~ '^tr:[a-f0-9]{32}$' OR
    coalesce(p_signals->>'output_transformation','') !~ '^tr:[a-f0-9]{32}$' OR
    p_signals->>'output_sha256' IS DISTINCT FROM
       'sha256:'||encode(sha256(convert_to(to_json(p_decision_text)::text,'UTF8')),'hex')
 THEN RETURN NULL; END IF;
 evidence:=p_slice->'observations';
 IF jsonb_typeof(evidence) IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
 IF jsonb_array_length(evidence) NOT BETWEEN 1 AND 8 OR
    evidence#>>'{0,observation_receipt_sha256}' IS DISTINCT FROM p_evidence THEN RETURN NULL; END IF;
 IF coalesce(p_slice->'selected_observation','null') <> 'null'::jsonb THEN
   evidence:=evidence||jsonb_build_array(p_slice->'selected_observation');
 END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(evidence) LOOP
  IF item->>'owner_id' IS DISTINCT FROM p_owner::text OR
     item->'source_read_authorized' IS DISTINCT FROM 'true'::jsonb OR
     coalesce(item->>'observation_receipt_sha256','')!~'^sha256:[0-9a-f]{64}$' OR
     coalesce(item->>'known_at','')!~'^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(\.\d{1,6})?Z$' THEN RETURN NULL; END IF;
  BEGIN t:=(item->>'known_at')::timestamptz;
  EXCEPTION WHEN datetime_field_overflow OR invalid_datetime_format THEN RETURN NULL;
  END;
  IF t>p_recorded_at THEN RETURN NULL; END IF;
 END LOOP;
 notes:=p_decision_text::jsonb;
 IF jsonb_typeof(notes) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 recorded_stamp:=to_char(p_recorded_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"');
 basis:=jsonb_build_object('format','EXACT_UNIVERSE_DECISION_BASIS_V1','mode',p_mode,
  'event_id',p_event,'owner_id',p_owner,'claim_id',p_claim,
  'evidence_receipt_sha256',p_evidence,'snapshot_sha256',p_snapshot,'recorded_at',recorded_stamp,
  'ledger_inputs',p_slice,'signal_receipts',p_signals,
  'judgment_json',p_decision_text,'judgment_independently_verified',false,'execution_authorized',false);
 IF octet_length(basis::text)>131072 THEN RETURN NULL; END IF;
 RETURN basis||jsonb_build_object('archive_sha256','sha256:'||encode(sha256(convert_to(basis::text,'UTF8')),'hex'));
END $basis$;
REVOKE ALL ON FUNCTION reality_internal.freeze_universe_decision_basis_v1(
 text,uuid,uuid,uuid,text,text,timestamptz,jsonb,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
