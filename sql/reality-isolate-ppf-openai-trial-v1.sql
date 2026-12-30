-- Draft only; installing adds no enabled allowance, credential, or provider call.
BEGIN;
CREATE TABLE reality_internal.isolate_ppf_openai_trial_v1 (
 singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),
 trial_id uuid NOT NULL UNIQUE,
 owner_id uuid NOT NULL,
 deployment_id text NOT NULL CHECK(deployment_id ~ '^dpl_[A-Za-z0-9]{8,96}$'),
 capability_sha256 text NOT NULL CHECK(capability_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 approved_at timestamptz NOT NULL,
 expires_at timestamptz NOT NULL CHECK(expires_at>approved_at AND expires_at<=approved_at+interval '30 minutes'),
 revoked_at timestamptz,
 reserved_microusd integer NOT NULL DEFAULT 0 CHECK(reserved_microusd BETWEEN 0 AND 1000000),
 reserved_calls integer NOT NULL DEFAULT 0 CHECK(reserved_calls BETWEEN 0 AND 8),
 reserved_input_tokens integer NOT NULL DEFAULT 0 CHECK(reserved_input_tokens BETWEEN 0 AND 80000),
 reserved_output_tokens integer NOT NULL DEFAULT 0 CHECK(reserved_output_tokens BETWEEN 0 AND 24000)
);
CREATE TABLE reality_internal.isolate_ppf_openai_trial_calls_v1 (
 trial_id uuid REFERENCES reality_internal.isolate_ppf_openai_trial_v1(trial_id) NOT NULL,
 attempt_id uuid NOT NULL,
 lane text NOT NULL CHECK(lane IN ('universe','chat')),
 request_sha256 text NOT NULL CHECK(request_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 input_tokens integer NOT NULL CHECK(input_tokens BETWEEN 1 AND 250000),
 max_output_tokens integer NOT NULL CHECK(max_output_tokens BETWEEN 16 AND 4500),
 reserved_microusd integer NOT NULL CHECK(reserved_microusd BETWEEN 1 AND 1000000),
 reserved_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 PRIMARY KEY(trial_id,attempt_id)
);
ALTER TABLE reality_internal.isolate_ppf_openai_trial_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE reality_internal.isolate_ppf_openai_trial_calls_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_ppf_openai_trial_v1,reality_internal.isolate_ppf_openai_trial_calls_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.reality_isolate_reserve_ppf_openai_trial_v1(
 p_capability text,p_trial uuid,p_owner uuid,p_deployment text,p_lane text,p_attempt uuid,
 p_request_sha256 text,p_input_tokens integer,p_max_output_tokens integer
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path='' AS $meter$
DECLARE current_row reality_internal.isolate_ppf_openai_trial_v1%ROWTYPE;
 amount integer; total integer;
BEGIN
 IF p_capability IS NULL OR p_capability !~ '^[a-f0-9]{64}$'
  OR p_trial IS NULL OR p_owner IS NULL OR p_deployment IS NULL OR p_lane IS NULL
  OR p_lane NOT IN ('universe','chat') THEN RETURN NULL; END IF;
 SELECT * INTO current_row FROM reality_internal.isolate_ppf_openai_trial_v1
 WHERE singleton AND trial_id=p_trial AND owner_id=p_owner AND deployment_id=p_deployment
  AND capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND approved_at<=clock_timestamp() AND expires_at>clock_timestamp()
 FOR UPDATE;
 IF NOT FOUND OR (current_row.reserved_microusd>=1000000 OR current_row.reserved_calls>=8
  OR current_row.reserved_input_tokens>=80000) THEN RETURN NULL; END IF;
 IF p_request_sha256 IS NULL OR p_request_sha256 !~ '^sha256:[a-f0-9]{64}$'
  OR p_max_output_tokens IS NULL OR p_max_output_tokens NOT BETWEEN 16 AND 4500 THEN RETURN NULL; END IF;
 IF p_attempt IS NULL AND p_input_tokens IS NULL THEN
  -- Free input-token count preflight only; this response cannot authorize generation.
  IF current_row.reserved_microusd+(55+248*p_max_output_tokens+9)/10>1000000
   OR current_row.reserved_output_tokens+p_max_output_tokens>24000 THEN RETURN NULL; END IF;
  RETURN jsonb_build_object('status','TOKEN_COUNT_ONLY','trial_id',p_trial,'request_sha256',p_request_sha256);
 END IF;
 IF p_attempt IS NULL OR p_input_tokens IS NULL OR p_input_tokens NOT BETWEEN 1 AND 250000 THEN RETURN NULL; END IF;
 -- USD per M tokens, including long-context rates and residency uplift:
 -- ceil(5.50 * input + 24.80 * maximum output), in integer microdollars.
 -- Inputs are uncached for reservation purposes and output includes reasoning.
 amount:=(55*p_input_tokens+248*p_max_output_tokens+9)/10;
 IF current_row.reserved_microusd+amount>1000000 OR current_row.expires_at<=clock_timestamp()
  OR current_row.reserved_input_tokens+p_input_tokens>80000
  OR current_row.reserved_output_tokens+p_max_output_tokens>24000
  OR EXISTS(SELECT 1 FROM reality_internal.isolate_ppf_openai_trial_calls_v1
   WHERE trial_id=p_trial AND attempt_id=p_attempt) THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.isolate_ppf_openai_trial_calls_v1
  (trial_id,attempt_id,lane,request_sha256,input_tokens,max_output_tokens,reserved_microusd)
 VALUES(p_trial,p_attempt,p_lane,p_request_sha256,p_input_tokens,p_max_output_tokens,amount);
 UPDATE reality_internal.isolate_ppf_openai_trial_v1 SET reserved_microusd=reserved_microusd+amount,
  reserved_calls=reserved_calls+1,reserved_input_tokens=reserved_input_tokens+p_input_tokens,
  reserved_output_tokens=reserved_output_tokens+p_max_output_tokens
  WHERE trial_id=p_trial RETURNING reserved_microusd INTO total;
 RETURN jsonb_build_object('status','TRIAL_CALL_RESERVED','trial_id',p_trial,'attempt_id',p_attempt,
  'request_sha256',p_request_sha256,'reserved_microusd',amount,'total_reserved_microusd',total);
END $meter$;
REVOKE ALL ON FUNCTION public.reality_isolate_reserve_ppf_openai_trial_v1(text,uuid,uuid,text,text,uuid,text,integer,integer)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_reserve_ppf_openai_trial_v1(text,uuid,uuid,text,text,uuid,text,integer,integer)
 TO service_role;
COMMIT;
