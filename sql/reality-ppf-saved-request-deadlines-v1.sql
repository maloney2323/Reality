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

-- Reuse the same exact saved expectation for the evidence-only claim and
-- receipt. This does not register a provider callback or enable a grant.
ALTER TABLE reality_internal.ppf_saved_request_deadlines_v1
 ADD COLUMN IF NOT EXISTS universe_claim_id uuid,
 ADD COLUMN IF NOT EXISTS universe_claim_until timestamptz,
 ADD COLUMN IF NOT EXISTS universe_claim_grant_activated_at timestamptz,
 ADD COLUMN IF NOT EXISTS universe_decision jsonb;

-- Same read basis for an authenticated saved Chat turn and its deadline.
-- Resolve the optional external Ledger binding only when both are installed.
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_saved_request_experiences_v1(
 p_owner uuid,p_source uuid,p_head text,p_known_before timestamptz
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
BEGIN
 IF p_head IS NULL OR p_head IS DISTINCT FROM
    reality_internal.ppf_saved_request_deadline_head_v1(p_owner,p_source)
 OR pg_catalog.to_regprocedure('reality_internal.read_ppf_verified_experiences_v1(uuid,timestamptz,uuid,text,uuid,text)') IS NULL
 THEN RETURN '[]'::jsonb; END IF;
 RETURN reality_internal.read_ppf_verified_experiences_v1(p_owner,p_known_before,NULL,NULL,p_source,p_head);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_saved_request_experiences_v1(uuid,uuid,text,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.ppf_experience_basis_v1(p_items jsonb)
RETURNS text LANGUAGE sql IMMUTABLE SECURITY INVOKER SET search_path TO '' AS $fn$
 SELECT CASE WHEN p_items<>'[]'::jsonb THEN
  'sha256:'||encode(sha256(convert_to(p_items::text,'UTF8')),'hex') END
$fn$;
REVOKE ALL ON FUNCTION reality_internal.ppf_experience_basis_v1(jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.ppf_saved_request_universe_inquiry_v1(
 p_phase text,p_owner uuid,p_id uuid,p_ref text,p_observation text,p_claim uuid,
 p_basis text,p_decision_text text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 a reality_internal.ppf_saved_request_deadlines_v1%rowtype;
 at_time timestamptz;
 grant_activated_at timestamptz;
 common jsonb;
 temporal jsonb;
 saved_expectation jsonb;
 d jsonb;
 finding jsonb;
 link jsonb;
 direction text;
 directions text[];
 prior jsonb;
 experiences jsonb;
 experience_basis text;
 fresh_basis text;
 fresh jsonb;
 evidence_count integer;
 reply jsonb;
BEGIN
 IF p_phase IS NULL OR p_phase NOT IN ('claim','read','record')
  OR p_observation IS NULL OR p_observation !~ '^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.ppf_saved_request_deadlines_v1
 WHERE expectation_id=p_id AND owner_id=p_owner
  AND p_ref='supabase:reality_chat_messages:'||source_id::text
  AND observation->>'receipt_sha256'=p_observation
 FOR UPDATE;
 IF NOT FOUND OR reality_internal.ppf_saved_request_deadline_head_v1(a.owner_id,a.source_id)
  IS DISTINCT FROM a.source_head THEN RETURN NULL; END IF;
 common:=pg_catalog.jsonb_build_object('event_id',p_id,'owner_id',p_owner,'source_ref',p_ref,
  'kind','TEMPORAL_OBSERVATION','evidence_receipt_sha256',p_observation,'read_only',true,
  'execution_authorized',false,'installation_authorized',false,'external_actions_authorized',false,
  'production_changed',false);
 IF p_phase='claim' AND a.universe_decision IS NOT NULL THEN RETURN a.universe_decision; END IF;
 SELECT g.activated_at INTO grant_activated_at FROM reality_internal.owner_routine_delegations_v1 g
 WHERE g.owner_id=p_owner AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  AND g.enabled AND g.activated_at IS NOT NULL AND g.expires_at>pg_catalog.clock_timestamp()
 FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 at_time:=pg_catalog.clock_timestamp();
 IF p_phase='claim' THEN
  IF a.universe_claim_until>at_time
   AND a.universe_claim_grant_activated_at IS NOT DISTINCT FROM grant_activated_at THEN
   RETURN common||pg_catalog.jsonb_build_object('status','UNIVERSE_WAKE_LEASE_BUSY');
  END IF;
  UPDATE reality_internal.owner_routine_delegations_v1
  SET daily_reserved=CASE WHEN daily_date=current_date THEN daily_reserved+1 ELSE 1 END,
   daily_date=current_date,last_reserved_at=at_time,updated_at=at_time
  WHERE owner_id=p_owner AND expires_at>at_time
   AND (CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)<max_daily_inquiries;
  IF NOT FOUND THEN RETURN NULL; END IF;
  a.universe_claim_id:=pg_catalog.gen_random_uuid();
  UPDATE reality_internal.ppf_saved_request_deadlines_v1
  SET universe_claim_id=a.universe_claim_id,universe_claim_until=at_time+interval '2 minutes',
   universe_claim_grant_activated_at=grant_activated_at
  WHERE expectation_id=p_id;
  RETURN common||pg_catalog.jsonb_build_object('status','UNIVERSE_EVIDENCE_WAKE_LEASED',
   'claim_id',a.universe_claim_id,'scope','EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1','model_inquiry_authorized',true);
 END IF;
 IF p_claim IS NULL OR p_claim IS DISTINCT FROM a.universe_claim_id
  OR a.universe_claim_until IS NULL OR a.universe_claim_until<=at_time OR a.universe_decision IS NOT NULL
  OR a.universe_claim_grant_activated_at IS DISTINCT FROM grant_activated_at
 THEN RETURN NULL; END IF;
 -- A later wake may see one earlier advisory receipt for exactly the
 -- same version of the owner's source. Exclude findings recorded after this
 -- observation was known to keep redelivery and historical replay stable.
 SELECT q.universe_decision INTO prior
 FROM reality_internal.ppf_saved_request_deadlines_v1 q
 WHERE q.owner_id=p_owner AND q.source_id=a.source_id AND q.source_head=a.source_head
  AND q.expectation_id<>p_id
  AND (q.universe_decision->>'experience_basis_sha256' IS NULL OR
   q.universe_decision->>'experience_basis_sha256'=reality_internal.ppf_experience_basis_v1(
    reality_internal.read_ppf_saved_request_experiences_v1(p_owner,a.source_id,a.source_head,
      (q.observation->>'observed_at')::timestamptz)))
  AND (q.universe_decision->>'fresh_observation_receipt_sha256' IS NULL OR
   reality_internal.is_current_ppf_saved_fresh_receipt_v1(p_owner,q.source_id,q.source_head,q.expectation_id,
    q.universe_decision->>'fresh_observation_receipt_sha256'))
  AND q.universe_decision->'decision'->'findings' IS NOT NULL
  AND pg_catalog.jsonb_array_length(q.universe_decision->'decision'->'findings')>0
  AND (q.universe_decision->>'recorded_at')::timestamptz < (a.observation->>'observed_at')::timestamptz
 ORDER BY (q.universe_decision->>'recorded_at')::timestamptz DESC,q.expectation_id
 LIMIT 1;
 experiences:=reality_internal.read_ppf_saved_request_experiences_v1(
  p_owner,a.source_id,a.source_head,(a.observation->>'observed_at')::timestamptz);
 experience_basis:=reality_internal.ppf_experience_basis_v1(experiences);
 evidence_count:=1+(CASE WHEN prior IS NULL THEN 0 ELSE 1 END)+jsonb_array_length(experiences);
 IF p_phase='read' THEN
  -- The source head above locked the exact owner-authored revision. This is
  -- context about what was expected, never evidence that it happened.
  SELECT pg_catalog.jsonb_build_object('kind','OWNER_RECORDED_EXPECTATION',
   'known_at',pg_catalog.to_char(m.created_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
   'untrusted_text',pg_catalog.left(m.content,1200),'truncated',pg_catalog.length(m.content)>1200)
   INTO saved_expectation FROM public.reality_chat_messages m
   WHERE m.id=a.source_id AND m.user_id=p_owner AND m.role='user' AND m.request_id IS NOT NULL
   AND m.created_at<=(a.observation->>'observed_at')::timestamptz AND pg_catalog.btrim(m.content)<>'';
  temporal:=pg_catalog.jsonb_build_object('source_id',a.source_id,'expectation_id',p_id,
   'source_head_sha256',a.source_head,'expectation_receipt_sha256',a.receipt,
   'observation_receipt_sha256',p_observation,'source_current',true,
   'due_at',pg_catalog.to_char(a.due_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
   'known_at',pg_catalog.to_char((a.observation->>'observed_at')::timestamptz AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'));
  RETURN common||pg_catalog.jsonb_build_object('status','UNIVERSE_EVIDENCE_WAKE_CURRENT',
   'claim_id',p_claim,'model_inquiry_authorized',true,
   'external_experiences',experiences,'experience_basis_sha256',experience_basis,'observations',pg_catalog.jsonb_build_array(
    pg_catalog.jsonb_build_object('owner_id',p_owner,'source_read_authorized',true,'source_ref',p_ref,
     'observation_receipt_sha256',p_observation,'evidence_basis_sha256',a.source_head,
     'known_at',temporal->>'known_at','effective_at',temporal->>'due_at','temporal',temporal,
     'saved_expectation',saved_expectation)),
    'prior_findings',CASE WHEN prior IS NULL THEN NULL ELSE pg_catalog.jsonb_build_object(
     'decision_receipt_sha256',prior->>'decision_receipt_sha256','source_ref',p_ref,
     'known_at',prior->>'recorded_at','findings',prior->'decision'->'findings')
      ||CASE WHEN jsonb_typeof(prior#>'{decision,inquiry_questions}')='array' THEN
    CASE WHEN jsonb_array_length(prior#>'{decision,inquiry_questions}') BETWEEN 1 AND 4
    THEN jsonb_build_object('inquiry_questions',prior#>'{decision,inquiry_questions}') ELSE '{}'::jsonb END ELSE '{}'::jsonb END END);
 END IF;
 fresh_basis:=NULLIF(pg_catalog.split_part(p_basis,'|',4),'');
 IF fresh_basis IS NULL AND EXISTS(
  SELECT FROM reality_internal.ppf_saved_work_fresh_approval_v1 f
  WHERE f.owner_id=p_owner AND f.source_id=a.source_id AND f.source_head=a.source_head
   AND f.entry_kind='TEMPORAL_OBSERVATION' AND f.entry_id=p_id AND f.claim_id=p_claim
   AND f.read_id IS NOT NULL) THEN RETURN NULL; END IF;

 IF fresh_basis IS NOT NULL THEN
  fresh:=reality_internal.ppf_saved_work_fresh_read_v1('read',common||pg_catalog.jsonb_build_object(
   'claim_id',p_claim,'evidence_option_id','read_1','evidence_option_sha256',fresh_basis));
  IF fresh->>'status' IS DISTINCT FROM 'SAVED_WORK_FRESH_INQUIRY_CURRENT'
   OR fresh->>'selected_option_sha256' IS DISTINCT FROM fresh_basis
   OR coalesce(fresh#>>'{selected_observation,observation_receipt_sha256}','') !~ '^sha256:[a-f0-9]{64}$'
  THEN RETURN NULL; END IF;
  evidence_count:=evidence_count+1;
 END IF;
 IF p_basis IS NULL OR p_basis !~ '^sha256:[a-f0-9]{64}([|](sha256:[a-f0-9]{64})?([|](sha256:[a-f0-9]{64})?([|]sha256:[a-f0-9]{64})?)?)?$'
  OR NULLIF(pg_catalog.split_part(p_basis,'|',3),'') IS DISTINCT FROM experience_basis
  OR NULLIF(pg_catalog.split_part(p_basis,'|',2),'') IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR coalesce(pg_catalog.octet_length(p_decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 d:=p_decision_text::jsonb;
 IF pg_catalog.jsonb_typeof(d) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 IF NOT (d ?& ARRAY['mode','reason','next_step','evidence_ids'])
  OR (SELECT count(*) FROM pg_catalog.jsonb_object_keys(d))<>(CASE WHEN d ? 'findings' THEN 5 ELSE 4 END)
  OR coalesce(d->>'mode','') NOT IN ('suggest','defer')
  OR pg_catalog.jsonb_typeof(d->'reason') IS DISTINCT FROM 'string'
  OR length(d->>'reason') NOT BETWEEN 1 AND 440
  OR pg_catalog.jsonb_typeof(d->'next_step') IS DISTINCT FROM 'string'
  OR (CASE WHEN d->>'mode'='defer' THEN d->>'next_step'<>''
      ELSE length(d->>'next_step') NOT BETWEEN 1 AND 360 END)
  OR pg_catalog.jsonb_typeof(d->'evidence_ids') IS DISTINCT FROM 'array'
  OR NOT (d->'evidence_ids' @> '["evidence_1"]'::jsonb)
  OR EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(d->'evidence_ids') ids(value)
   WHERE value NOT IN (SELECT pg_catalog.to_jsonb('evidence_'||n) FROM pg_catalog.generate_series(1,evidence_count) n))
  OR (SELECT count(DISTINCT value) FROM pg_catalog.jsonb_array_elements(d->'evidence_ids'))
     <>pg_catalog.jsonb_array_length(d->'evidence_ids') THEN RETURN NULL; END IF;
 IF d ? 'findings' THEN
  IF pg_catalog.jsonb_typeof(d->'findings') IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
  IF pg_catalog.jsonb_array_length(d->'findings')>2 THEN RETURN NULL; END IF;
  FOR finding IN SELECT value FROM pg_catalog.jsonb_array_elements(d->'findings') LOOP
   IF pg_catalog.jsonb_typeof(finding) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
   IF NOT (finding ?& ARRAY['kind','finding','reconsider_if','evidence_ids'])
    OR (SELECT count(*) FROM pg_catalog.jsonb_object_keys(finding))<>(CASE WHEN finding ? 'temporal_links' THEN 5 ELSE 4 END)
    OR coalesce(finding->>'kind','') NOT IN
     ('RELATIONSHIP_HYPOTHESIS','CONDITIONAL_POSSIBILITY','MATERIAL_UNCERTAINTY')
    OR pg_catalog.jsonb_typeof(finding->'finding') IS DISTINCT FROM 'string'
    OR pg_catalog.length(pg_catalog.btrim(finding->>'finding')) NOT BETWEEN 1 AND 320
    OR pg_catalog.jsonb_typeof(finding->'reconsider_if') IS DISTINCT FROM 'string'
    OR pg_catalog.length(pg_catalog.btrim(finding->>'reconsider_if')) NOT BETWEEN 1 AND 240
    OR pg_catalog.jsonb_typeof(finding->'evidence_ids') IS DISTINCT FROM 'array'
  OR NOT (finding->'evidence_ids' @> '["evidence_1"]'::jsonb)
  OR EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(finding->'evidence_ids') ids(value)
   WHERE value NOT IN (SELECT pg_catalog.to_jsonb('evidence_'||n) FROM pg_catalog.generate_series(1,evidence_count) n))
  OR (SELECT count(DISTINCT value) FROM pg_catalog.jsonb_array_elements(finding->'evidence_ids'))
     <>pg_catalog.jsonb_array_length(finding->'evidence_ids')
   THEN RETURN NULL; END IF;
   IF finding ? 'temporal_links' THEN
    IF pg_catalog.jsonb_typeof(finding->'temporal_links') IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
    IF pg_catalog.jsonb_array_length(finding->'temporal_links')>3 THEN RETURN NULL; END IF;
    directions:=ARRAY[]::text[];
    FOR link IN SELECT value FROM pg_catalog.jsonb_array_elements(finding->'temporal_links') LOOP
     IF pg_catalog.jsonb_typeof(link) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
     IF NOT (link ?& ARRAY['from','to','assessment','evidence_ids'])
      OR (SELECT count(*) FROM pg_catalog.jsonb_object_keys(link))<>4
      OR coalesce(link->>'from','') NOT IN ('PAST','PRESENT','FUTURE')
      OR coalesce(link->>'to','') NOT IN ('PAST','PRESENT','FUTURE')
      OR link->>'from'=link->>'to'
      OR pg_catalog.jsonb_typeof(link->'assessment') IS DISTINCT FROM 'string'
      OR pg_catalog.length(pg_catalog.btrim(link->>'assessment')) NOT BETWEEN 1 AND 180
      OR pg_catalog.jsonb_typeof(link->'evidence_ids') IS DISTINCT FROM 'array'
     THEN RETURN NULL; END IF;
     IF pg_catalog.jsonb_array_length(link->'evidence_ids') NOT BETWEEN 1 AND 4
      OR NOT ((finding->'evidence_ids') @> (link->'evidence_ids'))
      OR (SELECT count(DISTINCT value) FROM pg_catalog.jsonb_array_elements(link->'evidence_ids'))
       <>pg_catalog.jsonb_array_length(link->'evidence_ids')
     THEN RETURN NULL; END IF;
     direction:=(link->>'from')||':'||(link->>'to');
     IF direction=ANY(directions) THEN RETURN NULL; END IF;
     directions:=pg_catalog.array_append(directions,direction);
    END LOOP;
   END IF;
  END LOOP;
 END IF;
 reply:=common||pg_catalog.jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED',
  'claim_id',p_claim,'model_inquiry_authorized',false,'basis_sha256',pg_catalog.split_part(p_basis,'|',1),'decision',d,
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256',
  'experience_basis_sha256',experience_basis,
  'fresh_observation_receipt_sha256',fresh#>>'{selected_observation,observation_receipt_sha256}',
  'recorded_at',pg_catalog.to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'decision_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p_decision_text,'UTF8')),'hex'));
 reply:=reply||pg_catalog.jsonb_build_object('decision_receipt_sha256',
  'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(reply::text,'UTF8')),'hex'));
 UPDATE reality_internal.ppf_saved_request_deadlines_v1 SET universe_decision=reply WHERE expectation_id=p_id;
 RETURN reply;
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.ppf_saved_request_universe_inquiry_v1(text,uuid,uuid,text,text,uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- A fresh read is a separate, one-use approval for one saved turn, entry
-- point and already admitted external record. It is not a learned receipt.
CREATE TABLE IF NOT EXISTS reality_internal.ppf_saved_work_fresh_approval_v1(
 approval_id uuid PRIMARY KEY, owner_id uuid NOT NULL, source_id uuid NOT NULL,
 source_head text NOT NULL, entry_kind text NOT NULL
  CHECK(entry_kind IN ('SAVED_CHAT_INQUIRY','TEMPORAL_OBSERVATION')),
 entry_id uuid NOT NULL, target_event_id uuid NOT NULL, target_receipt text NOT NULL,
 target_scope_id uuid NOT NULL, target_scope_revision text NOT NULL, grant_generation timestamptz NOT NULL,
 expires_at timestamptz NOT NULL, revoked_at timestamptz,
 claim_id uuid, claim_until timestamptz, read_id uuid, read_receipt jsonb,
 UNIQUE(owner_id,source_id,source_head,entry_kind,entry_id)
);
ALTER TABLE reality_internal.ppf_saved_work_fresh_approval_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.ppf_saved_work_fresh_approval_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.is_current_ppf_saved_fresh_receipt_v1(
 p_owner uuid,p_source uuid,p_head text,p_entry uuid,p_receipt text
) RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fresh_current$
BEGIN
 IF to_regprocedure('reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)') IS NULL THEN RETURN false; END IF;
 RETURN EXISTS(
  SELECT FROM reality_internal.ppf_saved_work_fresh_approval_v1 a
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
   a.target_event_id,a.owner_id,a.target_receipt) src ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=a.owner_id
  WHERE a.owner_id=p_owner AND a.source_id=p_source AND a.source_head=p_head AND a.entry_id=p_entry
   AND a.entry_kind='TEMPORAL_OBSERVATION' AND a.revoked_at IS NULL AND a.expires_at>clock_timestamp()
   AND a.read_receipt->>'observation_receipt_sha256'=p_receipt
   AND a.target_scope_id=src.scope_id AND a.target_scope_revision=src.scope_revision
   AND a.grant_generation=src.grant_activated_at AND a.grant_generation=g.activated_at
   AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.enabled AND g.expires_at>clock_timestamp());
END $fresh_current$;
REVOKE ALL ON FUNCTION reality_internal.is_current_ppf_saved_fresh_receipt_v1(uuid,uuid,text,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- Only an authenticated exact saved turn can recover its matching wake's
-- advisory. The owner-wide time view stays time-only. This read issues no
-- claim and does not authorize replay, verification, or access to any feed.
CREATE OR REPLACE FUNCTION public.reality_read_saved_request_universe_advisories_v1(
 p_owner uuid,p_source uuid
) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path TO '' AS $fn$
 SELECT pg_catalog.jsonb_build_object('status','EXACT_SAVED_REQUEST_UNIVERSE_ADVISORIES',
  'owner_id',p_owner,'source_id',p_source,'read_only',true,'execution_authorized',false,
  'external_experiences',reality_internal.read_ppf_saved_request_experiences_v1(
   p_owner,p_source,reality_internal.ppf_saved_request_deadline_head_v1(p_owner,p_source),clock_timestamp()),
  'advisories',COALESCE((
   SELECT pg_catalog.jsonb_agg(x.value ORDER BY x.known_at DESC)
   FROM (
    SELECT pg_catalog.jsonb_build_object(
      'event_id',a.expectation_id,
      'observation_receipt_sha256',a.observation->>'receipt_sha256',
      'decision_receipt_sha256',a.universe_decision->>'decision_receipt_sha256',
      'known_at',a.universe_decision->>'recorded_at',
      'findings',a.universe_decision->'decision'->'findings') AS value,
     (a.universe_decision->>'recorded_at')::timestamptz AS known_at
    FROM reality_internal.ppf_saved_request_deadlines_v1 a
    WHERE a.owner_id=p_owner AND a.source_id=p_source
     AND a.source_head=reality_internal.ppf_saved_request_deadline_head_v1(p_owner,p_source)
     AND a.universe_decision->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
     AND a.universe_decision->>'owner_id'=p_owner::text
     AND a.universe_decision->>'event_id'=a.expectation_id::text
     AND a.universe_decision->>'source_ref'='supabase:reality_chat_messages:'||p_source::text
     AND a.universe_decision->>'evidence_receipt_sha256'=a.observation->>'receipt_sha256'
     AND (a.universe_decision->>'experience_basis_sha256' IS NULL OR
      a.universe_decision->>'experience_basis_sha256'=reality_internal.ppf_experience_basis_v1(
       reality_internal.read_ppf_saved_request_experiences_v1(p_owner,p_source,a.source_head,
        (a.observation->>'observed_at')::timestamptz)))
     AND (a.universe_decision->>'fresh_observation_receipt_sha256' IS NULL OR
      reality_internal.is_current_ppf_saved_fresh_receipt_v1(p_owner,p_source,a.source_head,a.expectation_id,
       a.universe_decision->>'fresh_observation_receipt_sha256'))
     AND CASE WHEN pg_catalog.jsonb_typeof(a.universe_decision->'decision'->'findings')='array'
          THEN pg_catalog.jsonb_array_length(a.universe_decision->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
    ORDER BY (a.universe_decision->>'recorded_at')::timestamptz DESC,a.expectation_id
    LIMIT 2
   ) x
  ),'[]'::jsonb))
 WHERE p_owner IS NOT NULL AND p_source IS NOT NULL
$fn$;
REVOKE ALL ON FUNCTION public.reality_read_saved_request_universe_advisories_v1(uuid,uuid)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_saved_request_universe_advisories_v1(uuid,uuid)
 TO service_role;

-- Delivery credential for one already confirmed expectation in the isolate.
-- No row is seeded by this draft, and this record never grants model work.
CREATE TABLE IF NOT EXISTS reality_internal.isolate_universe_deadline_delivery_v1(
 singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),
 capability_sha256 text NOT NULL CHECK(capability_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 owner_id uuid NOT NULL, expectation_id uuid NOT NULL, expires_at timestamptz NOT NULL
);
ALTER TABLE reality_internal.isolate_universe_deadline_delivery_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_universe_deadline_delivery_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_isolate_universe_deadline_delivery_v1(
 p_capability text,p_owner uuid,p_op text,p_args jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $fn$
DECLARE p_id uuid; g reality_internal.isolate_universe_deadline_delivery_v1%rowtype;
BEGIN
 IF p_owner IS NULL OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR pg_catalog.jsonb_typeof(p_args) IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
 SELECT * INTO g FROM reality_internal.isolate_universe_deadline_delivery_v1
  WHERE singleton AND owner_id=p_owner AND expires_at>pg_catalog.clock_timestamp()
   AND capability_sha256='sha256:'||pg_catalog.encode(
    pg_catalog.sha256(pg_catalog.convert_to(p_capability,'UTF8')),'hex') FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 CASE p_op
  WHEN 'read','observe' THEN
   IF pg_catalog.jsonb_array_length(p_args) <> (CASE WHEN p_op='read' THEN 1 ELSE 2 END)
    THEN RETURN NULL; END IF;
   p_id:=(p_args->>0)::uuid;
  WHEN 'fresh' THEN
   IF pg_catalog.jsonb_array_length(p_args)<>2 OR p_args->1->>'owner_id' IS DISTINCT FROM p_owner::text
    OR p_args->1->>'kind' IS DISTINCT FROM 'TEMPORAL_OBSERVATION' THEN RETURN NULL; END IF;
   p_id:=(p_args->1->>'event_id')::uuid;
  WHEN 'universe' THEN
   IF pg_catalog.jsonb_array_length(p_args) <> 8 OR (p_args->>1)::uuid IS DISTINCT FROM p_owner
    THEN RETURN NULL; END IF;
   p_id:=(p_args->>2)::uuid;
  ELSE RETURN NULL;
 END CASE;
 IF p_id IS DISTINCT FROM g.expectation_id THEN RETURN NULL; END IF;
 PERFORM 1 FROM reality_internal.ppf_saved_request_deadlines_v1
  WHERE expectation_id=p_id AND owner_id=p_owner FOR UPDATE;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NOT_FOUND'); END IF;
 CASE p_op
  WHEN 'read' THEN RETURN reality_internal.read_exact_ppf_saved_request_deadline_v1(p_id);
  WHEN 'observe' THEN RETURN reality_internal.observe_ppf_saved_request_deadline_v1(p_id,p_args->>1);
  WHEN 'fresh' THEN RETURN reality_internal.ppf_saved_work_fresh_read_v1(p_args->>0,p_args->1);
  WHEN 'universe' THEN RETURN reality_internal.ppf_saved_request_universe_inquiry_v1(
   p_args->>0,p_owner,p_id,p_args->>3,p_args->>4,(p_args->>5)::uuid,p_args->>6,p_args->>7);
 END CASE;
 RETURN NULL;
END $fn$;
REVOKE ALL ON FUNCTION public.reality_isolate_universe_deadline_delivery_v1(text,uuid,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_universe_deadline_delivery_v1(text,uuid,text,jsonb) TO service_role;


-- Called only by the authenticated Chat owner-action route. Record IDs
-- match an existing source observation and never supply provider locators.
CREATE OR REPLACE FUNCTION public.reality_set_saved_work_fresh_approval_v1(
 p_owner uuid,p_conversation uuid,p_request uuid,p_source uuid,p_head text,
 p_kind text,p_entry uuid,p_target uuid,p_target_receipt text,p_approval uuid,p_action text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $fresh_approval$
DECLARE w record; t timestamptz; g record; a reality_internal.ppf_saved_work_fresh_approval_v1%rowtype;
BEGIN
 IF p_owner IS NULL OR p_entry IS NULL OR p_approval IS NULL
  OR coalesce(p_action,'') NOT IN ('approve','revoke')
  OR coalesce(p_kind,'') NOT IN ('SAVED_CHAT_INQUIRY','TEMPORAL_OBSERVATION') THEN RETURN NULL; END IF;
 PERFORM 1 FROM public.reality_chat_messages WHERE id=p_source AND user_id=p_owner
  AND conversation_id=p_conversation AND request_id=p_request AND role='user' FOR SHARE;
 IF NOT FOUND OR coalesce(p_head,'') !~ '^sha256:[0-9a-f]{64}$'
  OR p_head IS DISTINCT FROM reality_internal.ppf_saved_request_deadline_head_v1(p_owner,p_source)
  OR (p_kind='SAVED_CHAT_INQUIRY' AND p_entry IS DISTINCT FROM p_request) THEN RETURN NULL; END IF;
 IF p_action='approve' THEN
  IF p_kind='TEMPORAL_OBSERVATION' AND NOT EXISTS(
   SELECT FROM reality_internal.ppf_saved_request_deadlines_v1 d WHERE d.expectation_id=p_entry
    AND d.owner_id=p_owner AND d.source_id=p_source AND d.source_head=p_head)
  THEN RETURN NULL; END IF;
  SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(p_target,p_owner,p_target_receipt);
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT activated_at,expires_at INTO g FROM reality_internal.owner_routine_delegations_v1
   WHERE owner_id=p_owner AND enabled AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
    AND activated_at=w.grant_activated_at AND expires_at>clock_timestamp() FOR UPDATE;
  IF NOT FOUND THEN RETURN NULL; END IF;
  t:=clock_timestamp();
  IF least(g.expires_at,w.expires_at)<=t THEN RETURN NULL; END IF;
  INSERT INTO reality_internal.ppf_saved_work_fresh_approval_v1(
   approval_id,owner_id,source_id,source_head,entry_kind,entry_id,target_event_id,target_receipt,
   target_scope_id,target_scope_revision,grant_generation,expires_at)
  VALUES(p_approval,p_owner,p_source,p_head,p_kind,p_entry,p_target,p_target_receipt,
   w.scope_id,w.scope_revision,g.activated_at,least(g.expires_at,w.expires_at))
  ON CONFLICT DO NOTHING;
 END IF;
 SELECT * INTO a FROM reality_internal.ppf_saved_work_fresh_approval_v1
 WHERE approval_id=p_approval AND owner_id=p_owner AND source_id=p_source AND source_head=p_head
  AND entry_kind=p_kind AND entry_id=p_entry AND target_event_id=p_target AND target_receipt=p_target_receipt
 FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_action='revoke' THEN
  UPDATE reality_internal.ppf_saved_work_fresh_approval_v1 SET revoked_at=coalesce(revoked_at,clock_timestamp())
   WHERE approval_id=a.approval_id;
 ELSIF a.revoked_at IS NOT NULL OR a.expires_at<=clock_timestamp()
  OR a.target_scope_id IS DISTINCT FROM w.scope_id OR a.target_scope_revision IS DISTINCT FROM w.scope_revision
  OR a.grant_generation IS DISTINCT FROM g.activated_at THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('status',CASE WHEN p_action='approve' THEN 'EXACT_SAVED_WORK_FRESH_APPROVED'
  ELSE 'EXACT_SAVED_WORK_FRESH_REVOKED' END,'approval_id',p_approval,'owner_id',p_owner,
  'source_id',p_source,'source_head',p_head,'entry_kind',p_kind,'entry_id',p_entry,
  'target_event_id',p_target,'target_receipt_sha256',p_target_receipt,'execution_authorized',false);
END $fresh_approval$;
REVOKE ALL ON FUNCTION public.reality_set_saved_work_fresh_approval_v1(uuid,uuid,uuid,uuid,text,text,uuid,uuid,text,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_set_saved_work_fresh_approval_v1(uuid,uuid,uuid,uuid,text,text,uuid,uuid,text,uuid,text)
 TO service_role;


-- Read-only choices from current, owner-scoped records. The owner must still
-- select one in Chat; this never reserves a read or returns a provider locator.
CREATE OR REPLACE FUNCTION public.reality_read_saved_work_fresh_choices_v1(
 p_owner uuid,p_conversation uuid,p_request uuid,p_source uuid
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $fresh_choices$
DECLARE h text; entries jsonb; targets jsonb;
BEGIN
 IF NOT EXISTS(SELECT FROM public.reality_chat_messages m WHERE m.id=p_source AND m.user_id=p_owner
  AND m.conversation_id=p_conversation AND m.request_id=p_request AND m.role='user') THEN RETURN NULL; END IF;
 h:=reality_internal.ppf_saved_request_deadline_head_v1(p_owner,p_source);
 IF h IS NULL OR to_regprocedure('reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)') IS NULL
  THEN RETURN NULL; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('entry_kind',p.kind,'entry_id',p.id,'due_at',p.due,
  'approval_id',a.approval_id,'target_event_id',a.target_event_id,'target_receipt_sha256',a.target_receipt,
  'state',CASE WHEN a.revoked_at IS NOT NULL THEN 'REVOKED' WHEN a.approval_id IS NOT NULL THEN 'APPROVED'
   WHEN NOT p.eligible THEN 'CLOSED' ELSE 'AVAILABLE' END) ORDER BY p.due NULLS FIRST,p.id),'[]'::jsonb)
 INTO entries
 FROM (
  SELECT 'SAVED_CHAT_INQUIRY'::text kind,p_request id,NULL::timestamptz due,true eligible
  UNION ALL
  SELECT 'TEMPORAL_OBSERVATION', d.expectation_id,d.due_at,d.observation IS NULL
  FROM (SELECT x.expectation_id,x.due_at,x.observation FROM reality_internal.ppf_saved_request_deadlines_v1 x
   WHERE x.owner_id=p_owner AND x.source_id=p_source AND x.source_head=h
   ORDER BY x.due_at DESC,x.expectation_id LIMIT 5) d
 ) p
 LEFT JOIN reality_internal.ppf_saved_work_fresh_approval_v1 a ON a.owner_id=p_owner AND a.source_id=p_source
  AND a.source_head=h AND a.entry_kind=p.kind AND a.entry_id=p.id;
 SELECT coalesce(jsonb_agg(jsonb_build_object('target_event_id',c.event_id,
  'target_receipt_sha256',c.evidence_receipt_sha256,'observed_at',c.known_at,
  'observation_preview',c.preview) ORDER BY c.known_at DESC,c.event_id),'[]'::jsonb) INTO targets
 FROM (SELECT e.event_id,e.evidence_receipt_sha256,e.known_at,left(e.observation,160) preview
  FROM reality_internal.external_business_observation_outbox_v1 e
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
   e.event_id,p_owner,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=p_owner AND g.enabled
   AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.activated_at=w.grant_activated_at
   AND least(g.expires_at,w.expires_at)>clock_timestamp()
  WHERE e.owner_id=p_owner AND e.source_provider='google-calendar' AND e.known_at<=clock_timestamp()
  ORDER BY e.known_at DESC,e.event_id LIMIT 5) c;
 RETURN jsonb_build_object('status','EXACT_SAVED_WORK_FRESH_CHOICES','owner_id',p_owner,'source_id',p_source,
  'source_head_sha256',h,'entries',entries,'targets',targets,'provider_read_authorized',false,'execution_authorized',false);
END $fresh_choices$;
REVOKE ALL ON FUNCTION public.reality_read_saved_work_fresh_choices_v1(uuid,uuid,uuid,uuid)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_saved_work_fresh_choices_v1(uuid,uuid,uuid,uuid)
 TO service_role;

-- Read only. Provider access is exchanged by the trusted host after
-- reserve; neither ingress nor model can create an approval or a locator.
CREATE OR REPLACE FUNCTION reality_internal.ppf_saved_work_fresh_read_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fresh_read$
DECLARE a reality_internal.ppf_saved_work_fresh_approval_v1%rowtype;
 m public.reality_chat_messages%rowtype; d reality_internal.ppf_saved_request_deadlines_v1%rowtype;
 anchor record;
 w record; stamp timestamptz; k text; ref text; event_id uuid; edge text;
 packet jsonb; option jsonb; finding jsonb; result jsonb; read_uuid uuid; read_sha text;
BEGIN
 IF coalesce(p_phase,'') NOT IN ('claim','read','fresh_reserve','fresh_access','fresh_current','fresh_commit')
  OR jsonb_typeof(p) IS DISTINCT FROM 'object'
  OR coalesce(p->>'owner_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
  OR coalesce(p->>'source_ref','') !~ '^supabase:reality_chat_messages:[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
 THEN RETURN NULL; END IF;
 IF to_regprocedure('reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)') IS NULL
 THEN RETURN NULL; END IF;
 k:=p->>'kind';
 ref:=p->>'source_ref';
 SELECT * INTO m FROM public.reality_chat_messages
 WHERE id=split_part(ref,':',3)::uuid AND user_id=(p->>'owner_id')::uuid AND role='user' FOR SHARE;
 IF NOT FOUND OR m.request_id IS NULL THEN RETURN NULL; END IF;
 IF k='SAVED_CHAT_INQUIRY' THEN
  event_id:=m.request_id;
  -- This is the JS JSON.stringify tuple of two strings; JSON (not JSONB)
  -- preserves string escapes without inserting whitespace in the tuple.
  edge:='sha256:'||encode(sha256(convert_to(
    '['||to_json(ref)::text||','||to_json(m.content)::text||']','UTF8')),'hex');
  IF p->>'request_id' IS DISTINCT FROM event_id::text OR p->>'source_basis_sha256' IS DISTINCT FROM edge
  THEN RETURN NULL; END IF;
  packet:=jsonb_build_object('request_id',event_id,'source_basis_sha256',edge);
 ELSIF k='TEMPORAL_OBSERVATION' THEN
  IF coalesce(p->>'event_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' THEN RETURN NULL; END IF;
  event_id:=(p->>'event_id')::uuid;
  SELECT * INTO d FROM reality_internal.ppf_saved_request_deadlines_v1
   WHERE expectation_id=event_id AND owner_id=m.user_id AND source_id=m.id
    AND observation->>'receipt_sha256'=p->>'evidence_receipt_sha256'
    AND universe_claim_id::text=p->>'claim_id' AND universe_decision IS NULL
    AND universe_claim_until>clock_timestamp() FOR SHARE;
  IF NOT FOUND THEN RETURN NULL; END IF;
  packet:=jsonb_build_object('event_id',event_id,'evidence_receipt_sha256',p->>'evidence_receipt_sha256');
 ELSE RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.ppf_saved_work_fresh_approval_v1 s
 WHERE s.owner_id=m.user_id AND s.source_id=m.id AND s.entry_kind=k AND s.entry_id=event_id
  AND s.source_head=reality_internal.ppf_saved_request_deadline_head_v1(m.user_id,m.id)
  AND s.revoked_at IS NULL AND s.expires_at>clock_timestamp();
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(a.target_event_id,a.owner_id,a.target_receipt);
 IF NOT FOUND OR w.scope_id IS DISTINCT FROM a.target_scope_id OR w.scope_revision IS DISTINCT FROM a.target_scope_revision
    OR w.grant_activated_at IS DISTINCT FROM a.grant_generation THEN RETURN NULL; END IF;
 PERFORM 1 FROM reality_internal.owner_routine_delegations_v1 g WHERE g.owner_id=a.owner_id
  AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.enabled AND g.activated_at=a.grant_generation
  AND g.expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND OR (k='TEMPORAL_OBSERVATION' AND (d.source_head IS DISTINCT FROM a.source_head
   OR d.universe_claim_grant_activated_at IS DISTINCT FROM a.grant_generation)) THEN RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.ppf_saved_work_fresh_approval_v1 s
 WHERE s.approval_id=a.approval_id AND s.revoked_at IS NULL AND s.expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO anchor FROM reality_internal.external_business_observation_outbox_v1 o
  WHERE o.event_id=a.target_event_id AND o.owner_id=a.owner_id AND o.evidence_receipt_sha256=a.target_receipt;
 -- Only a transport with an installed exact-record adapter can be offered;
 -- Calendar remains data transport, not the definition of relevance.
 IF NOT FOUND OR anchor.source_provider<>'google-calendar' OR w.calendar_connection_id IS NULL
  OR anchor.private_provider_event_id IS NULL THEN RETURN NULL; END IF;
 stamp:=clock_timestamp();
 packet:=packet||jsonb_build_object('kind',k,'owner_id',a.owner_id,'source_ref',ref,'read_only',true,
  'execution_authorized',false,'installation_authorized',false,'external_actions_authorized',false,'production_changed',false);
 IF p_phase='claim' THEN
  IF a.claim_id IS NOT NULL THEN RETURN NULL; END IF;
  UPDATE reality_internal.owner_routine_delegations_v1 SET
   daily_reserved=CASE WHEN daily_date=current_date THEN daily_reserved+1 ELSE 1 END,
   daily_date=current_date,last_reserved_at=stamp,updated_at=stamp
  WHERE owner_id=m.user_id AND (CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)<max_daily_inquiries;
  IF NOT FOUND THEN RETURN NULL; END IF;
  a.claim_id:=CASE WHEN k='TEMPORAL_OBSERVATION' THEN d.universe_claim_id ELSE gen_random_uuid() END;
  UPDATE reality_internal.ppf_saved_work_fresh_approval_v1 SET claim_id=a.claim_id,
   claim_until=least(a.expires_at,stamp+interval '2 minutes') WHERE approval_id=a.approval_id;
  RETURN packet||jsonb_build_object('status','SAVED_WORK_FRESH_INQUIRY_RESERVED',
   'claim_id',a.claim_id,'follow_up_model_reserved',true);
 END IF;
 IF a.claim_id IS NULL OR p->>'claim_id' IS DISTINCT FROM a.claim_id::text OR a.claim_until<=stamp THEN RETURN NULL; END IF;
 packet:=packet||jsonb_build_object('claim_id',a.claim_id);
 read_sha:='sha256:'||encode(sha256(convert_to(jsonb_build_array(a.approval_id,a.claim_id,a.source_head,
  a.target_event_id,a.target_receipt,a.target_scope_revision,a.grant_generation)::text,'UTF8')),'hex');
 option:=jsonb_build_object('id','read_1','owner_id',a.owner_id,'source_ref',anchor.source_ref,
  'read_only',true,'exact_read_authorized',true,'basis_sha256',read_sha,'max_cost_units',1,
  'description','Read the latest version of the separately approved provider record.');
 IF p_phase='read' THEN
  IF p ? 'evidence_option_id' OR p ? 'evidence_option_sha256' THEN
   IF p->>'evidence_option_id' IS DISTINCT FROM 'read_1' OR p->>'evidence_option_sha256' IS DISTINCT FROM read_sha
   THEN RETURN NULL; END IF;
   IF a.read_receipt IS NULL THEN RETURN packet||jsonb_build_object('status','UNIVERSE_FRESH_READ_REQUIRED'); END IF;
   packet:=packet||jsonb_build_object('selected_observation',a.read_receipt,
    'selected_option_id','read_1','selected_option_sha256',read_sha);
  END IF;
  RETURN packet||jsonb_build_object('status','SAVED_WORK_FRESH_INQUIRY_CURRENT',
   'snapshot_sha256',read_sha,'authorized_read_options',jsonb_build_array(option));
 END IF;
 IF p->>'evidence_option_id' IS DISTINCT FROM 'read_1' OR p->>'evidence_option_sha256' IS DISTINCT FROM read_sha
  OR a.read_receipt IS NOT NULL THEN RETURN NULL; END IF;
 result:=(packet-'kind'-'source_ref'-'request_id'-'source_basis_sha256')||
  jsonb_build_object('event_id',a.entry_id,'source_ref',anchor.source_ref,'evidence_receipt_sha256',a.target_receipt,
   'channel_id',w.scope_id,'channel_revision',w.scope_revision,'connection_id',w.calendar_connection_id,
   'evidence_option_id','read_1','evidence_option_sha256',read_sha);
 IF p_phase='fresh_reserve' THEN
  IF a.read_id IS NOT NULL THEN RETURN NULL; END IF;
  read_uuid:=gen_random_uuid();
  UPDATE reality_internal.ppf_saved_work_fresh_approval_v1 SET read_id=read_uuid WHERE approval_id=a.approval_id;
  RETURN result||jsonb_build_object('status','CALENDAR_EXACT_READ_RESERVED','read_id',read_uuid);
 END IF;
 IF a.read_id IS NULL OR p->>'read_id' IS DISTINCT FROM a.read_id::text
  OR p->>'connection_id' IS DISTINCT FROM w.calendar_connection_id::text
  OR p->>'channel_id' IS DISTINCT FROM w.scope_id::text OR p->>'channel_revision' IS DISTINCT FROM w.scope_revision
 THEN RETURN NULL; END IF;
 result:=result||jsonb_build_object('read_id',a.read_id);
 IF p_phase='fresh_current' THEN RETURN result||jsonb_build_object('status','CALENDAR_EXACT_READ_CURRENT'); END IF;
 IF p_phase='fresh_access' THEN RETURN result||jsonb_build_object('status','CALENDAR_EXACT_PRIVATE_LOCATOR',
  'provider_event_id',anchor.private_provider_event_id); END IF;
 finding:=p->'observation';
 IF jsonb_typeof(finding) IS DISTINCT FROM 'object' OR finding->>'owner_id' IS DISTINCT FROM a.owner_id::text
  OR finding->>'source_ref' IS DISTINCT FROM anchor.source_ref
  OR coalesce(finding->>'provider_revision_sha256','') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(length(finding->>'observation'),0) NOT BETWEEN 1 AND 1600
  OR coalesce(finding->>'known_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T'
  OR (finding->>'known_at')::timestamptz<anchor.known_at
  OR (finding->>'known_at')::timestamptz>stamp+interval '5 seconds' THEN RETURN NULL; END IF;
 edge:='sha256:'||encode(sha256(convert_to(jsonb_build_array(a.read_id,finding)::text,'UTF8')),'hex');
 UPDATE reality_internal.ppf_saved_work_fresh_approval_v1 SET read_receipt=jsonb_build_object(
  'owner_id',a.owner_id,'source_ref',anchor.source_ref,'source_read_authorized',true,
  'observation_receipt_sha256',edge,'evidence_basis_sha256',finding->>'provider_revision_sha256',
  'observation',finding->>'observation','known_at',finding->>'known_at','effective_at',finding->>'effective_at')
 WHERE approval_id=a.approval_id;
 RETURN result||jsonb_build_object('status','CALENDAR_EXACT_READ_RECORDED',
  'observation_receipt_sha256',edge,'provider_revision_sha256',finding->>'provider_revision_sha256');
END $fresh_read$;
REVOKE ALL ON FUNCTION reality_internal.ppf_saved_work_fresh_read_v1(text,jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- The authenticated Chat service resolves the saved turn before calling
-- this wrapper. Deadline workers use their separate exact expectation RPC.
CREATE OR REPLACE FUNCTION public.reality_saved_chat_fresh_read_v1(p_phase text,p_owner uuid,p jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $fresh_chat$
BEGIN
 IF p_owner IS NULL OR p->>'kind' IS DISTINCT FROM 'SAVED_CHAT_INQUIRY'
  OR p->>'owner_id' IS DISTINCT FROM p_owner::text THEN RETURN NULL; END IF;
 RETURN reality_internal.ppf_saved_work_fresh_read_v1(p_phase,p);
END $fresh_chat$;
REVOKE ALL ON FUNCTION public.reality_saved_chat_fresh_read_v1(text,uuid,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_saved_chat_fresh_read_v1(text,uuid,jsonb) TO service_role;
