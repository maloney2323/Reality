-- Evidence-only deadline for one immutable version of a saved owner request.
-- Private Ledger storage. No shift, approval, worker, or settlement is created.
CREATE TABLE IF NOT EXISTS reality_internal.ppf_saved_request_deadlines_v1 (
 expectation_id uuid PRIMARY KEY,
 owner_id uuid NOT NULL,
 source_id uuid NOT NULL,
 source_head text NOT NULL,
 due_at timestamptz NOT NULL,
 confirmed_at timestamptz NOT NULL,
 receipt text NOT NULL UNIQUE,
 message_id text,
 observation jsonb,
 CHECK (confirmed_at < due_at)
);
REVOKE ALL ON TABLE reality_internal.ppf_saved_request_deadlines_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.ppf_saved_request_deadline_head_v1(p_owner uuid,p_source uuid)
RETURNS text LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
 SELECT 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.jsonb_build_array('saved-owner-request-v1',m.id,m.user_id,m.conversation_id,
   m.request_id,pg_catalog.date_part('epoch',m.created_at),m.content)::text,'UTF8')),'hex')
 FROM public.reality_chat_messages m
 WHERE m.id=p_source AND m.user_id=p_owner AND m.role='user' AND m.request_id IS NOT NULL
 FOR SHARE OF m
$fn$;

CREATE OR REPLACE FUNCTION reality_internal.read_exact_ppf_saved_request_deadline_v1(p_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE a reality_internal.ppf_saved_request_deadlines_v1%rowtype;
BEGIN
 SELECT * INTO a FROM reality_internal.ppf_saved_request_deadlines_v1 WHERE expectation_id=p_id;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NOT_FOUND'); END IF;
 IF reality_internal.ppf_saved_request_deadline_head_v1(a.owner_id,a.source_id) IS DISTINCT FROM a.source_head
 THEN RETURN pg_catalog.jsonb_build_object('status','SUPERSEDED'); END IF;
 RETURN pg_catalog.jsonb_build_object('status','CURRENT','expectation',pg_catalog.jsonb_build_object(
  'expectationId',a.expectation_id,'ownerId',a.owner_id,'sourceId',a.source_id,'continuityHead',a.source_head,
  'kind','OWNER_CONFIRMED_SAVED_REQUEST_DEADLINE','expectationReceipt',a.receipt,
  'dueAt',pg_catalog.to_char(a.due_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"')));
END $fn$;

CREATE OR REPLACE FUNCTION reality_internal.read_ppf_saved_request_deadline_publication_v1(p_owner uuid,p_source uuid,p_id uuid)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path TO '' AS $fn$
 SELECT pg_catalog.jsonb_build_object('status',CASE WHEN a.message_id IS NOT NULL THEN 'DELIVERY_ACCEPTED_NOT_OBSERVED'
  WHEN a.due_at>pg_catalog.clock_timestamp()+interval '6 days' THEN 'DEADLINE_BEYOND_DELIVERY_WINDOW'
  ELSE 'PUBLICATION_PENDING' END,'expectation_id',a.expectation_id,'expectation_receipt_sha256',a.receipt,
  'message_id',a.message_id,'execution_authorized',false)
 FROM reality_internal.ppf_saved_request_deadlines_v1 a
 WHERE a.expectation_id=p_id AND a.owner_id=p_owner AND a.source_id=p_source
$fn$;

CREATE OR REPLACE FUNCTION reality_internal.confirm_ppf_saved_request_deadline_v1(
 p_owner uuid,p_source uuid,p_id uuid,p_due timestamptz,p_head text,p_confirmed timestamptz)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE current_head text; a reality_internal.ppf_saved_request_deadlines_v1%rowtype; new_receipt text;
BEGIN
 IF p_id IS NULL OR p_due IS NULL OR NOT pg_catalog.isfinite(p_due)
  OR p_confirmed IS NULL OR NOT pg_catalog.isfinite(p_confirmed)
  OR p_confirmed>pg_catalog.statement_timestamp() OR p_due<=p_confirmed THEN RETURN NULL; END IF;
 current_head:=reality_internal.ppf_saved_request_deadline_head_v1(p_owner,p_source);
 IF current_head IS NULL OR current_head IS DISTINCT FROM p_head THEN RETURN NULL; END IF;
 new_receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.jsonb_build_array('saved-owner-deadline-v1',p_owner,p_source,p_id,p_head,
   pg_catalog.date_part('epoch',p_due),pg_catalog.date_part('epoch',p_confirmed))::text,'UTF8')),'hex');
 INSERT INTO reality_internal.ppf_saved_request_deadlines_v1
  (expectation_id,owner_id,source_id,source_head,due_at,confirmed_at,receipt)
 VALUES(p_id,p_owner,p_source,p_head,p_due,p_confirmed,new_receipt) ON CONFLICT (expectation_id) DO NOTHING;
 SELECT * INTO a FROM reality_internal.ppf_saved_request_deadlines_v1 WHERE expectation_id=p_id;
 IF a.receipt IS DISTINCT FROM new_receipt THEN RETURN NULL; END IF;
 RETURN reality_internal.read_ppf_saved_request_deadline_publication_v1(p_owner,p_source,p_id);
END $fn$;

CREATE OR REPLACE FUNCTION reality_internal.record_ppf_saved_request_deadline_publication_v1(
 p_owner uuid,p_source uuid,p_id uuid,p_receipt text,p_message text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
BEGIN
 IF p_message IS NULL OR pg_catalog.length(p_message) NOT BETWEEN 1 AND 256 THEN RETURN NULL; END IF;
 UPDATE reality_internal.ppf_saved_request_deadlines_v1 SET message_id=COALESCE(message_id,p_message)
 WHERE expectation_id=p_id AND owner_id=p_owner AND source_id=p_source AND receipt=p_receipt;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.read_ppf_saved_request_deadline_publication_v1(p_owner,p_source,p_id);
END $fn$;

CREATE OR REPLACE FUNCTION reality_internal.observe_ppf_saved_request_deadline_v1(p_id uuid,p_receipt text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE a reality_internal.ppf_saved_request_deadlines_v1%rowtype; detail jsonb; stamp text;
BEGIN
 SELECT * INTO a FROM reality_internal.ppf_saved_request_deadlines_v1
  WHERE expectation_id=p_id AND receipt=p_receipt FOR UPDATE;
 IF NOT FOUND OR a.due_at>pg_catalog.clock_timestamp() THEN RETURN NULL; END IF;
 IF a.observation IS NOT NULL THEN
  RETURN pg_catalog.jsonb_build_object('status','OBSERVATION_ALREADY_RECORDED',
   'receipt',a.observation->>'receipt_sha256','observedAt',
   pg_catalog.to_char((a.observation->>'observed_at')::timestamptz AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
   'sourceCurrent',reality_internal.ppf_saved_request_deadline_head_v1(a.owner_id,a.source_id)
    IS NOT DISTINCT FROM a.source_head,
   'executionAuthorized',false);
 END IF;
 IF reality_internal.ppf_saved_request_deadline_head_v1(a.owner_id,a.source_id) IS DISTINCT FROM a.source_head
 THEN RETURN pg_catalog.jsonb_build_object('status','EXPECTATION_SUPERSEDED','executionAuthorized',false); END IF;
 -- This lane has no independent business outcome contract. Passage of time
 -- establishes a due observation, not non-occurrence or employee failure.
 detail:=pg_catalog.jsonb_build_object('status','DEADLINE_DUE_OUTCOME_UNVERIFIED','expectation_id',p_id,
  'expectation_receipt_sha256',p_receipt,'due_at',a.due_at,'observed_at',pg_catalog.clock_timestamp(),
  'observation_only',true,'execution_authorized',false);
 stamp:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(detail::text,'UTF8')),'hex');
 UPDATE reality_internal.ppf_saved_request_deadlines_v1 SET observation=detail||
  pg_catalog.jsonb_build_object('receipt_sha256',stamp) WHERE expectation_id=p_id;
 RETURN pg_catalog.jsonb_build_object('status','OBSERVATION_RECORDED','receipt',stamp,'observedAt',
  pg_catalog.to_char((detail->>'observed_at')::timestamptz AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'sourceCurrent',true,
  'executionAuthorized',false);
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.ppf_saved_request_deadline_head_v1(uuid,uuid),
 reality_internal.read_exact_ppf_saved_request_deadline_v1(uuid),
 reality_internal.read_ppf_saved_request_deadline_publication_v1(uuid,uuid,uuid),
 reality_internal.confirm_ppf_saved_request_deadline_v1(uuid,uuid,uuid,timestamptz,text,timestamptz),
 reality_internal.record_ppf_saved_request_deadline_publication_v1(uuid,uuid,uuid,text,text),
 reality_internal.observe_ppf_saved_request_deadline_v1(uuid,text) FROM PUBLIC,anon,authenticated,service_role;

-- Publish only temporal facts, not the saved request content, through the
-- existing owner-authenticated time view. No queue, confirmation or model
-- privileges are inherited through this RPC.
CREATE INDEX IF NOT EXISTS ppf_saved_request_deadlines_owner_due_v1
 ON reality_internal.ppf_saved_request_deadlines_v1(owner_id,due_at DESC,expectation_id);
CREATE OR REPLACE FUNCTION public.reality_read_owner_universe_time_observations_v1(p_owner_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO '' AS $fn$
 SELECT pg_catalog.jsonb_build_object(
  'status','OWNER_UNIVERSE_TIME_OBSERVATIONS_READ_ONLY','owner_id',p_owner_id,
  'execution_authorized',false,'model_inquiry_authorized',false,
  'observations',COALESCE((
   SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'owner_id',a.owner_id,'source_id',a.source_id,'expectation_id',a.expectation_id,
    'source_head_sha256',a.source_head,'expectation_receipt_sha256',a.receipt,
    'observation_receipt_sha256',a.observation->>'receipt_sha256',
    'due_at',pg_catalog.to_char(a.due_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
    'known_at',CASE WHEN a.observation IS NULL THEN NULL ELSE
      pg_catalog.to_char((a.observation->>'observed_at')::timestamptz AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"') END,
    'source_current',m.id IS NOT NULL AND
     ('sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
      pg_catalog.jsonb_build_array('saved-owner-request-v1',m.id,m.user_id,m.conversation_id,
       m.request_id,pg_catalog.date_part('epoch',m.created_at),m.content)::text,'UTF8')),'hex'))=a.source_head
   ) ORDER BY a.due_at DESC,a.expectation_id)
   FROM (
    SELECT * FROM reality_internal.ppf_saved_request_deadlines_v1
    WHERE owner_id=p_owner_id
    ORDER BY due_at DESC,expectation_id LIMIT 16
   ) a
   LEFT JOIN public.reality_chat_messages m ON m.id=a.source_id AND m.user_id=a.owner_id
    AND m.role='user' AND m.request_id IS NOT NULL
  ),'[]'::jsonb))
 WHERE p_owner_id IS NOT NULL
$fn$;
REVOKE ALL ON FUNCTION public.reality_read_owner_universe_time_observations_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_owner_universe_time_observations_v1(uuid) TO service_role;
