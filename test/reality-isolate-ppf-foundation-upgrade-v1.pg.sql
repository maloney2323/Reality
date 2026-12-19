\set ON_ERROR_STOP on
-- Reconstruct cbb90ec8 + installed passive 847799d, then the newer
-- exact read-only live routine/constraint metadata captured before staging.
\ir reality-isolate-discovery-chat-passive-baseline.pg.sql
CREATE SCHEMA IF NOT EXISTS auth;
CREATE TABLE IF NOT EXISTS auth.users(id uuid PRIMARY KEY);
CREATE TABLE public.universe_events(event_id uuid PRIMARY KEY,payload jsonb);
CREATE TABLE reality_internal.goal_publication_epochs(user_id uuid,conversation_id uuid);
\ir ../supabase/migrations/20261101_genuine_capability_queue_v1.sql
\ir ../supabase/migrations/20261101_genuine_exact_owner_preview_approval_v1.sql
\ir ../supabase/migrations/20261101_genuine_approval_service_privileges_v1.sql
ALTER TABLE reality_internal.genuine_preview_install_approvals_v1 ADD COLUMN install_branch text;
\ir ../supabase/migrations/20261102_genuine_signed_model_correction_candidate_supersession_v1.sql
CREATE TABLE reality_internal.external_outcome_source_allowance_v1(
 source_grant_id uuid NOT NULL,
 owner_id uuid NOT NULL,
 target_observation_id uuid NOT NULL,
 target_receipt_sha256 text NOT NULL,
 target_claim_sha256 text NOT NULL,
 source_system text NOT NULL,
 source_ref text NOT NULL,
 expires_at timestamp with time zone NOT NULL,
 revoked_at timestamp with time zone,
 CONSTRAINT external_outcome_source_allowance_v1_check CHECK ((((length(source_ref) >= 12) AND (length(source_ref) <= 1024)) AND starts_with(source_ref, (('provider:'::text || source_system) || ':'::text)))),
 CONSTRAINT external_outcome_source_allowance_v1_pkey PRIMARY KEY (source_grant_id),
 CONSTRAINT external_outcome_source_allowance_v1_source_system_check CHECK ((source_system ~ '^[a-z][a-z0-9-]{1,63}$'::text)),
 CONSTRAINT external_outcome_source_allowance_v1_target_claim_sha256_check CHECK ((target_claim_sha256 ~ '^sha256:[0-9a-f]{64}$'::text)),
 CONSTRAINT external_outcome_source_allowance_v1_target_observation_id_fkey FOREIGN KEY (target_observation_id) REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 CONSTRAINT external_outcome_source_allowance_v_target_receipt_sha256_check CHECK ((target_receipt_sha256 ~ '^sha256:[0-9a-f]{64}$'::text))
);
ALTER TABLE reality_internal.external_outcome_source_allowance_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.external_outcome_source_allowance_v1 FROM PUBLIC,anon,authenticated,service_role;
CREATE TABLE reality_internal.isolate_external_outcome_verifier_v1(
 capability_sha256 text NOT NULL,
 source_grant_id uuid NOT NULL,
 expires_at timestamp with time zone NOT NULL,
 revoked_at timestamp with time zone,
 CONSTRAINT isolate_external_outcome_verifier_v1_capability_sha256_check CHECK ((capability_sha256 ~ '^sha256:[0-9a-f]{64}$'::text)),
 CONSTRAINT isolate_external_outcome_verifier_v1_pkey PRIMARY KEY (capability_sha256),
 CONSTRAINT isolate_external_outcome_verifier_v1_source_grant_id_fkey FOREIGN KEY (source_grant_id) REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id)
);
ALTER TABLE reality_internal.isolate_external_outcome_verifier_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_external_outcome_verifier_v1 FROM PUBLIC,anon,authenticated,service_role;
CREATE TABLE reality_internal.owner_capability_employee_schedule_v1(
 owner_id uuid NOT NULL,
 capability_key text NOT NULL,
 evidence_fingerprint text NOT NULL,
 claim_id uuid NOT NULL DEFAULT gen_random_uuid(),
 phase text NOT NULL DEFAULT 'CLAIMED_FOR_ROLE_TRIAGE'::text,
 source_title text NOT NULL,
 source_url text,
 source_last_seen_at timestamp with time zone,
 priority integer NOT NULL,
 capability_kind text NOT NULL,
 assigned_employee text,
 assigned_function_id text,
 independent_reviewer text,
 reviewer_function_id text,
 role_rationale text,
 investigation_scope text,
 independent_test_requirement text,
 evidence_limitations text,
 provisional_minutes_low integer,
 provisional_minutes_high integer,
 model_response_id text,
 planned_inquiry_at timestamp with time zone,
 claimed_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
 recorded_at timestamp with time zone,
 inquiry_lease_id uuid,
 inquiry_claimed_at timestamp with time zone,
 inquiry_recorded_at timestamp with time zone,
 inquiry_model_response_id text,
 inquiry_receipt_sha256 text,
 inquiry_source_proof_sha256 text,
 inquiry_source_kind text,
 inquiry_question text,
 inquiry_findings text,
 inquiry_next_evidence_action text,
 inquiry_block_reason text,
 CONSTRAINT owner_capability_employee_schedule_v1_capability_key_check CHECK (((length(capability_key) >= 3) AND (length(capability_key) <= 180))),
 CONSTRAINT owner_capability_employee_schedule_v1_check CHECK (((phase <> 'INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF'::text) OR ((assigned_employee IS NOT NULL) AND (assigned_function_id IS NOT NULL) AND (independent_reviewer IS NOT NULL) AND (reviewer_function_id IS NOT NULL) AND (assigned_employee <> independent_reviewer) AND (role_rationale IS NOT NULL) AND (investigation_scope IS NOT NULL) AND (independent_test_requirement IS NOT NULL) AND (evidence_limitations IS NOT NULL) AND (model_response_id IS NOT NULL) AND (provisional_minutes_low IS NOT NULL) AND (provisional_minutes_high IS NOT NULL) AND (provisional_minutes_low <= provisional_minutes_high) AND (planned_inquiry_at IS NOT NULL)))),
 CONSTRAINT owner_capability_employee_schedule_v1_claim_id_key UNIQUE (claim_id),
 CONSTRAINT owner_capability_employee_schedule_v1_phase_check CHECK ((phase = ANY (ARRAY['CLAIMED_FOR_ROLE_TRIAGE'::text, 'INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF'::text, 'INQUIRY_CLAIMED'::text, 'INQUIRY_RECORDED_NEEDS_INDEPENDENT_GAP_PROOF'::text, 'INQUIRY_BLOCKED_NEEDS_PROVIDER_PROOF'::text, 'BLOCKED_UNVERIFIED'::text]))),
 CONSTRAINT owner_capability_employee_schedule_v1_pkey PRIMARY KEY (owner_id, capability_key, evidence_fingerprint),
 CONSTRAINT owner_capability_employee_schedule_v1_priority_check CHECK (((priority >= 0) AND (priority <= 10))),
 CONSTRAINT owner_capability_employee_schedule_v_evidence_fingerprint_check CHECK ((evidence_fingerprint ~ '^[a-f0-9]{64}$'::text)),
 CONSTRAINT owner_capability_inquiry_receipt_scope_v1 CHECK ((((inquiry_receipt_sha256 IS NULL) OR (inquiry_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'::text)) AND ((inquiry_source_proof_sha256 IS NULL) OR (inquiry_source_proof_sha256 ~ '^sha256:[a-f0-9]{64}$'::text)) AND ((inquiry_model_response_id IS NULL) OR (inquiry_model_response_id ~ '^resp_[A-Za-z0-9_-]{4,160}$'::text)) AND ((phase <> 'INQUIRY_RECORDED_NEEDS_INDEPENDENT_GAP_PROOF'::text) OR ((inquiry_lease_id IS NOT NULL) AND (inquiry_recorded_at IS NOT NULL) AND (inquiry_model_response_id IS NOT NULL) AND (inquiry_receipt_sha256 IS NOT NULL) AND (inquiry_source_kind IS NOT NULL) AND (inquiry_question IS NOT NULL) AND (inquiry_findings IS NOT NULL) AND (inquiry_next_evidence_action IS NOT NULL)))))
);
ALTER TABLE reality_internal.owner_capability_employee_schedule_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.owner_capability_employee_schedule_v1 FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE reality_internal.owner_capability_employee_schedule_v1 TO service_role;
-- A release source seen during approval preparation is historical evidence,
-- not an admitted observation, authorization, verification result, or wake.
CREATE TABLE IF NOT EXISTS reality_internal.isolate_ppf_release_source_review_v1 (
 review_id text PRIMARY KEY CHECK (review_id = 'PPF-RELEASE-01'),
 owner_binding_sha256 text NOT NULL CHECK (owner_binding_sha256 ~ '^[a-f0-9]{64}$'),
 deployment_id text NOT NULL CHECK (deployment_id ~ '^dpl_[A-Za-z0-9]{16,48}$'),
 revision text NOT NULL CHECK (revision ~ '^[a-f0-9]{40}$'),
 ready_at timestamptz NOT NULL,
 read_at timestamptz NOT NULL CHECK (read_at >= ready_at),
 run_id text NOT NULL CHECK (run_id ~ '^[1-9][0-9]{0,14}$'),
 run_attempt integer NOT NULL CHECK (run_attempt BETWEEN 1 AND 100000),
 job_id text NOT NULL CHECK (job_id ~ '^[1-9][0-9]{0,14}$')
);
ALTER TABLE reality_internal.isolate_ppf_release_source_review_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_ppf_release_source_review_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_read_isolate_ppf_release_source_review_v1(p_owner uuid,p_review text)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $review$
 SELECT jsonb_build_object(
  'status','PPF_RELEASE_SOURCE_RECORD_PENDING_APPROVAL_WIRING',
  'review_id',s.review_id,'source_system','vercel-deployment','deployment_id',s.deployment_id,
  'revision',s.revision,'provider_state','READY','ready_at',s.ready_at,'read_at',s.read_at,
  'verifier_source_system','github-actions','repository','maloney2323/Reality',
  'run_id',s.run_id,'run_attempt',s.run_attempt,'job_id',s.job_id,
  'scope_fingerprint','sha256:'||encode(sha256(convert_to(jsonb_build_array(
   'ppf-release-source-review-v1',s.review_id,s.owner_binding_sha256,s.deployment_id,s.revision,
   extract(epoch from s.ready_at),extract(epoch from s.read_at),'maloney2323/Reality',
   s.run_id,s.run_attempt,s.job_id)::text,'UTF8')),'hex'),
  'read_only',true,'source_read_authorized',false,'owner_approval_ready',false,
  'shift_started',false,'model_inquiry_authorized',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false)
 FROM reality_internal.isolate_ppf_release_source_review_v1 s
 WHERE s.review_id=p_review AND s.read_at<=statement_timestamp()
  AND s.owner_binding_sha256=encode(sha256(convert_to('reality:rlt-01:scope-owner:v1|'||p_owner::text,'UTF8')),'hex')
$review$;
REVOKE ALL ON FUNCTION public.reality_read_isolate_ppf_release_source_review_v1(uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_isolate_ppf_release_source_review_v1(uuid,text) TO service_role;

CREATE TABLE reality_internal.isolate_ppf_release_consent_v1 (
  scope_fingerprint text PRIMARY KEY CHECK (scope_fingerprint ~ '^sha256:[a-f0-9]{64}$'),
  owner_id uuid NOT NULL REFERENCES auth.users(id),
  review_id text NOT NULL REFERENCES reality_internal.isolate_ppf_release_source_review_v1(review_id),
  approved_at timestamptz NOT NULL,
  expires_at timestamptz NOT NULL CHECK (expires_at > approved_at),
  revoked_at timestamptz CHECK (revoked_at >= approved_at)
);
ALTER TABLE reality_internal.isolate_ppf_release_consent_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_ppf_release_consent_v1 FROM PUBLIC,anon,authenticated,service_role;


CREATE OR REPLACE FUNCTION reality_internal.read_isolate_ppf_release_verifier_source_v1(p_owner uuid, p_event uuid, p_receipt text, p_scope_fingerprint text)
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
 target reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 proposal reality_internal.isolate_ppf_release_source_review_v1%ROWTYPE;
 approved reality_internal.isolate_ppf_release_consent_v1%ROWTYPE;
 review jsonb;
BEGIN
 SELECT * INTO target FROM reality_internal.external_business_observation_outbox_v1
  WHERE event_id=p_event AND owner_id=p_owner AND evidence_receipt_sha256=p_receipt
    AND source_provider='reality-release' AND provider_revision_sha256=p_scope_fingerprint;
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- The publisher must have bound the same reviewed revision and this
 -- specific observation. A canceled source cannot be authorized by consent.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1
  WHERE event_id=p_event AND owner_id=p_owner AND source_system='reality-release'
   AND source_ref=target.source_ref AND evidence_receipt_sha256=p_receipt
   AND scope_revision=p_scope_fingerprint AND revoked_at IS NULL AND expires_at>clock_timestamp()
  FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO proposal FROM reality_internal.isolate_ppf_release_source_review_v1
  WHERE review_id='PPF-RELEASE-01' FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 review:=public.reality_read_isolate_ppf_release_source_review_v1(p_owner,proposal.review_id);
 IF (review->>'scope_fingerprint') IS DISTINCT FROM p_scope_fingerprint
   OR target.source_ref IS DISTINCT FROM
      'provider:reality-release:ppf-release-01:'||proposal.deployment_id
   OR target.observation IS DISTINCT FROM
      format('GitHub Actions job %s in run %s attempt %s passed for revision %s.',
       proposal.job_id,proposal.run_id,proposal.run_attempt,proposal.revision)
 THEN RETURN NULL; END IF;
 SELECT * INTO approved FROM reality_internal.isolate_ppf_release_consent_v1
  WHERE owner_id=p_owner AND review_id=proposal.review_id AND scope_fingerprint=p_scope_fingerprint
    AND revoked_at IS NULL AND expires_at>clock_timestamp()
  FOR SHARE;
 IF NOT FOUND OR target.known_at<approved.approved_at OR target.known_at>clock_timestamp()
 THEN RETURN NULL; END IF;
 RETURN concat('provider:github-actions:',review->>'repository',':',proposal.run_id,':',
  proposal.run_attempt,':',proposal.job_id,':',proposal.revision);
END;
$function$
;
REVOKE ALL ON FUNCTION reality_internal.read_isolate_ppf_release_verifier_source_v1(uuid,uuid,text,text) FROM public,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(p_capability text, p_scope_revision text, p_phase text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
END $function$
;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;
CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(p_capability text, p_owner uuid, p_target uuid, p_receipt text, p_phase text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
 scope_rev text; returned jsonb; hold_basis jsonb; sealed_hold jsonb;
 consent reality_internal.isolate_ppf_release_consent_v1%ROWTYPE;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record','ppf_experience','ppf_reconsideration')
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
 ELSIF p_phase IN ('ppf_experience','ppf_reconsideration') AND
       p_payload=jsonb_build_object('verification_id',p_payload->'verification_id','receipt_sha256',p_payload->'receipt_sha256') THEN
  SELECT w.scope_revision INTO scope_rev FROM reality_internal.read_external_observation_source_scope_v1(
    p_target,p_owner,p_receipt) w WHERE w.scope_id=binding.source_grant_id;
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT x.item INTO returned FROM jsonb_array_elements(reality_internal.read_ppf_verified_experiences_v1(
    p_owner,clock_timestamp(),binding.source_grant_id,scope_rev,NULL,NULL,'reality-release')) x(item)
  WHERE x.item->'verification'->>'verification_id'=p_payload->>'verification_id'
    AND x.item->'verification'->>'receipt_sha256'=p_payload->>'receipt_sha256';
  IF p_phase='ppf_experience' THEN RETURN returned; END IF;
  -- Only the existing independent, committed DISPROVEN receipt can trigger
  -- this native PPF hold. An observed pass cannot open governed work.
  IF returned->'verification'->>'disposition' IS DISTINCT FROM 'DISPROVEN' THEN RETURN NULL; END IF;
  SELECT * INTO consent FROM reality_internal.isolate_ppf_release_consent_v1
  WHERE scope_fingerprint=scope_rev AND owner_id=p_owner AND review_id='PPF-RELEASE-01'
    AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
  IF NOT FOUND OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
  hold_basis:=jsonb_build_object('status','PPF_EXACT_RELEASE_HOLD_RECORDED',
    'reason','PINNED_ACCEPTANCE_CLAIM_DISPROVEN','target_observation_id',p_target,
    'target_receipt_sha256',p_receipt,'verification_id',p_payload->'verification_id',
    'verification_receipt_sha256',p_payload->'receipt_sha256',
    'verification_known_at',returned->'verification'->'known_at',
    'source_scope_revision',scope_rev,'execution_authorized',false,'installation_authorized',false,
    'original_job_completed',false,'production_changed',false);
  INSERT INTO reality_internal.external_universe_inquiry_v1
   (event_id,claim_id,claim_until,source_scope_id,source_scope_revision,grant_activated_at,receipt)
  VALUES(p_target,gen_random_uuid(),consent.expires_at,binding.source_grant_id,scope_rev,consent.approved_at,
   hold_basis||jsonb_build_object('recorded_at',clock_timestamp(),'decision_receipt_sha256',
    'sha256:'||encode(sha256(convert_to(hold_basis::text,'UTF8')),'hex')))
  ON CONFLICT(event_id) DO NOTHING;
  SELECT i.receipt INTO sealed_hold FROM reality_internal.external_universe_inquiry_v1 i
  WHERE i.event_id=p_target AND i.source_scope_id=binding.source_grant_id
   AND i.source_scope_revision=scope_rev AND i.grant_activated_at=consent.approved_at
   AND i.receipt @> hold_basis
   AND i.receipt->>'decision_receipt_sha256'='sha256:'||encode(sha256(convert_to(hold_basis::text,'UTF8')),'hex');
  RETURN sealed_hold;
 ELSIF p_phase='record' AND p_payload->'allowance'=a
  AND p_payload->'proof'->>'target_receipt_sha256'=p_receipt THEN
  RETURN reality_internal.record_external_outcome_under_allowance_v1(p_owner,p_target,p_payload->'proof',a);
 END IF;
 RETURN NULL;
END $function$
;
REVOKE ALL ON FUNCTION public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb) TO service_role;
CREATE OR REPLACE FUNCTION public.reality_isolate_external_universe_delivery_v1(p_capability text, p_owner uuid, p_channel uuid, p_path text, p_phase text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
END $function$
;
REVOKE ALL ON FUNCTION public.reality_isolate_external_universe_delivery_v1(text,uuid,uuid,text,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_external_universe_delivery_v1(text,uuid,uuid,text,text,jsonb) TO service_role;
CREATE OR REPLACE FUNCTION public.reality_read_owner_external_universe_advisories_v1(p_owner_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
   AND d.receipt#>>'{advisory_signal,exact_decision_sha256}'=d.receipt->>'decision_sha256'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 newer
     JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
       newer.event_id,p_owner_id,newer.evidence_receipt_sha256) ns ON true
     WHERE newer.owner_id=p_owner_id AND newer.source_ref=a.source_ref
      AND newer.source_provider=a.source_provider AND newer.known_at>a.known_at
      AND ns.scope_id=s.scope_id AND ns.scope_revision=s.scope_revision
      AND ns.grant_activated_at=s.grant_activated_at)
   -- Passive discovery rollout only: do not surface a lesson-dependent
   -- advisory through this release or add a verifier/outcome dependency.
   AND d.receipt->>'experience_basis_sha256'='sha256:'||
     encode(sha256(convert_to('[]','UTF8')),'hex')
  ORDER BY a.known_at DESC,a.event_id LIMIT 5
 ) bounded;
$function$
;
REVOKE ALL ON FUNCTION public.reality_read_owner_external_universe_advisories_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_owner_external_universe_advisories_v1(uuid) TO service_role;
CREATE OR REPLACE FUNCTION public.reality_read_saved_chat_verified_experience_choices_v1(p_owner uuid, p_conversation uuid, p_request uuid, p_source uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
END $function$
;
REVOKE ALL ON FUNCTION public.reality_read_saved_chat_verified_experience_choices_v1(uuid,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_saved_chat_verified_experience_choices_v1(uuid,uuid,uuid,uuid) TO service_role;
CREATE OR REPLACE FUNCTION public.reality_set_saved_chat_verified_experience_scope_v1(p_owner uuid, p_conversation uuid, p_request uuid, p_source uuid, p_head text, p_target uuid, p_target_receipt text, p_verifier_receipt text, p_approval uuid, p_action text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
END $function$
;
REVOKE ALL ON FUNCTION public.reality_set_saved_chat_verified_experience_scope_v1(uuid,uuid,uuid,uuid,text,uuid,text,text,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_set_saved_chat_verified_experience_scope_v1(uuid,uuid,uuid,uuid,text,uuid,text,text,uuid,text) TO service_role;
CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text, p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
  'advisory_signal',CASE WHEN jsonb_typeof(p->'advisory_signal')='object'
    AND p#>>'{advisory_signal,output_sha256}'='sha256:'||encode(sha256(convert_to(to_json(decision_text)::text,'UTF8')),'hex')
    AND p#>>'{advisory_signal,intake_packet}' ~ '^rsp:[0-9a-f]{32}$'
    AND p#>>'{advisory_signal,output_packet}' ~ '^rsp:[0-9a-f]{32}$'
    AND p#>>'{advisory_signal,intake_transformation}' ~ '^tr:[0-9a-f]{32}$'
    AND p#>>'{advisory_signal,output_transformation}' ~ '^tr:[0-9a-f]{32}$'
    THEN jsonb_build_object('intake_packet',p#>>'{advisory_signal,intake_packet}',
     'output_packet',p#>>'{advisory_signal,output_packet}',
     'intake_transformation',p#>>'{advisory_signal,intake_transformation}',
     'output_transformation',p#>>'{advisory_signal,output_transformation}',
     'output_sha256',p#>>'{advisory_signal,output_sha256}',
     'exact_decision_sha256',p->>'decision_sha256') END,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $function$
;
REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION reality_internal.read_exact_external_outcome_allowance_v1(p_owner uuid, p_event uuid, p_receipt text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE target jsonb; matched jsonb; exact_ref text;
BEGIN
 target:=reality_internal.read_external_outcome_verification_target_v1(p_owner,p_event,p_receipt);
 IF target IS NULL THEN RETURN NULL; END IF;
 IF starts_with(target->>'target_source_ref','provider:reality-release:ppf-release-01:') THEN
  SELECT reality_internal.read_isolate_ppf_release_verifier_source_v1(p_owner,p_event,p_receipt,s.scope_revision)
   INTO exact_ref FROM reality_internal.read_external_observation_source_scope_v1(p_event,p_owner,p_receipt) s;
  IF exact_ref IS NULL THEN RETURN NULL; END IF;
 END IF;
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
   AND (exact_ref IS NULL OR (g.source_system='github-actions' AND g.source_ref=exact_ref))
  LIMIT 2 FOR SHARE OF g NOWAIT) a;
 RETURN matched;
END $function$
;
REVOKE ALL ON FUNCTION reality_internal.read_exact_external_outcome_allowance_v1(uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION reality_internal.read_external_observation_source_scope_v1(p_event uuid, p_owner uuid, p_receipt text)
 RETURNS TABLE(scope_id uuid, scope_revision text, grant_activated_at timestamp with time zone, expires_at timestamp with time zone, calendar_connection_id uuid)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
END $function$
;
REVOKE ALL ON FUNCTION reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION reality_internal.read_external_outcome_verification_target_v1(p_owner uuid, p_event uuid, p_receipt text)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$
 SELECT pg_catalog.jsonb_build_object('status','EXACT_EXTERNAL_VERIFICATION_TARGET_CURRENT',
  'owner_id',a.owner_id,'target_observation_id',a.event_id,'target_receipt_sha256',a.evidence_receipt_sha256,
  'target_claim_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    pg_catalog.to_json(a.observation)::text,'UTF8')),'hex'),
  'target_source_system',a.source_provider,'target_source_ref',a.source_ref,
  'target_known_at',a.known_at,'read_only',true,'execution_authorized',false)
 FROM reality_internal.external_business_observation_outbox_v1 a
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
   a.event_id,a.owner_id,a.evidence_receipt_sha256) w ON true
 WHERE a.owner_id=p_owner AND a.event_id=p_event AND a.evidence_receipt_sha256=p_receipt
  AND a.known_at<=pg_catalog.clock_timestamp()
  AND pg_catalog.length(pg_catalog.btrim(a.observation)) BETWEEN 1 AND 500
  AND pg_catalog.length(a.observation)<=500
  AND w.expires_at>pg_catalog.clock_timestamp()
  AND CASE WHEN pg_catalog.starts_with(a.source_ref,'provider:reality-release:ppf-release-01:') THEN
   reality_internal.read_isolate_ppf_release_verifier_source_v1(
     a.owner_id,a.event_id,a.evidence_receipt_sha256,w.scope_revision) IS NOT NULL
  ELSE EXISTS (
   SELECT 1 FROM reality_internal.owner_routine_delegations_v1 g WHERE g.owner_id=a.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
    AND g.enabled AND g.expires_at>pg_catalog.clock_timestamp() FOR SHARE OF g NOWAIT
  ) END
$function$
;
REVOKE ALL ON FUNCTION reality_internal.read_external_outcome_verification_target_v1(uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION reality_internal.read_external_outcome_verifier_replay_v1(p_owner uuid, p_event uuid, p_receipt text, p_allowance jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
END $function$
;
REVOKE ALL ON FUNCTION reality_internal.read_external_outcome_verifier_replay_v1(uuid,uuid,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION reality_internal.read_isolate_ppf_release_verified_experience_v1(p_owner uuid, p_event uuid, p_target_receipt text, p_scope_fingerprint text, p_as_of timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
 exact_ref text; allowance jsonb;
 observation jsonb; verification jsonb; learned_at timestamptz;
BEGIN
 IF p_owner IS NULL OR p_event IS NULL OR p_as_of IS NULL OR
    NOT pg_catalog.isfinite(p_as_of) OR p_as_of>pg_catalog.clock_timestamp() THEN RETURN NULL; END IF;
 exact_ref:=reality_internal.read_isolate_ppf_release_verifier_source_v1(
  p_owner,p_event,p_target_receipt,p_scope_fingerprint);
 IF exact_ref IS NULL THEN RETURN NULL; END IF;
 allowance:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_event,p_target_receipt);
 IF allowance IS NULL OR allowance->>'source_ref' IS DISTINCT FROM exact_ref THEN RETURN NULL; END IF;
 SELECT r.external_observation,r.verifier_readback,r.recorded_at INTO observation,verification,learned_at
 FROM reality_internal.external_universe_verified_readback_v1 r
 WHERE r.target_event_id=p_event;
 IF NOT FOUND OR learned_at IS NULL THEN RETURN NULL; END IF;
 IF learned_at>p_as_of OR observation->>'owner_id' IS DISTINCT FROM p_owner::text
  OR observation->>'observation_id' IS DISTINCT FROM p_event::text
  OR observation->>'receipt_sha256' IS DISTINCT FROM p_target_receipt
  OR verification->>'owner_id' IS DISTINCT FROM p_owner::text
  OR verification->>'target_observation_id' IS DISTINCT FROM p_event::text
  OR verification->>'target_receipt_sha256' IS DISTINCT FROM p_target_receipt
  OR verification->>'target_claim_sha256' IS DISTINCT FROM (allowance->>'target_claim_sha256')
  OR verification->>'source_ref' IS DISTINCT FROM exact_ref
  OR verification->>'standing' IS DISTINCT FROM 'CURRENT_VERIFIED'
 THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('observation',observation,'verification',verification||jsonb_build_object('known_at',learned_at));
END;
$function$
;
REVOKE ALL ON FUNCTION reality_internal.read_isolate_ppf_release_verified_experience_v1(uuid,uuid,text,text,timestamp with time zone) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(p_owner uuid, p_known_before timestamp with time zone, p_channel uuid, p_revision text, p_chat_source uuid, p_chat_head text)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$
 SELECT reality_internal.read_ppf_verified_experiences_v1(
  p_owner,p_known_before,p_channel,p_revision,p_chat_source,p_chat_head,NULL::text)
$function$
;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_verified_experiences_v1(uuid,timestamp with time zone,uuid,text,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(p_owner uuid, p_known_before timestamp with time zone, p_channel uuid, p_revision text, p_chat_source uuid, p_chat_head text, p_provider text)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$
 SELECT CASE WHEN p_provider='reality-release' THEN (
  -- A release outcome can only feed a later inquiry in the very same
  -- exact scope; a Chat source, other release or standing grant cannot
  -- select it by substituting for the original one-use consent.
  SELECT CASE WHEN count(*)=1 THEN coalesce(jsonb_agg(r.item) FILTER (WHERE r.item IS NOT NULL),'[]'::jsonb)
              ELSE '[]'::jsonb END
  FROM (
    SELECT reality_internal.read_isolate_ppf_release_verified_experience_v1(
      e.owner_id,e.event_id,e.evidence_receipt_sha256,p_revision,p_known_before) AS item
    FROM reality_internal.external_business_observation_outbox_v1 e
    JOIN reality_internal.external_observation_source_scope_v1 w ON w.event_id=e.event_id
      AND w.owner_id=e.owner_id AND w.evidence_receipt_sha256=e.evidence_receipt_sha256
    WHERE p_channel IS NOT NULL AND p_chat_source IS NULL AND p_chat_head IS NULL
      AND w.scope_id=p_channel AND w.scope_revision=p_revision AND w.source_system='reality-release'
      AND e.owner_id=p_owner AND e.source_provider='reality-release'
      AND pg_catalog.starts_with(e.source_ref,'provider:reality-release:ppf-release-01:')
      AND e.known_at<p_known_before
    LIMIT 2
  ) r
 ) ELSE (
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
 ) END
$function$
;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_verified_experiences_v1(uuid,timestamp with time zone,uuid,text,uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION reality_internal.record_external_outcome_under_allowance_v1(p_owner uuid, p_event uuid, p_proof jsonb, p_allowance jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
END $function$
;
REVOKE ALL ON FUNCTION reality_internal.record_external_outcome_under_allowance_v1(uuid,uuid,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION reality_internal.record_independent_external_outcome_v1(p_owner uuid, p_event uuid, p_proof jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
 IF pg_catalog.starts_with(a.source_ref,'provider:reality-release:ppf-release-01:') THEN
  IF (p_proof->>'source_system') IS DISTINCT FROM 'github-actions'
   OR reality_internal.read_isolate_ppf_release_verifier_source_v1(
     p_owner,p_event,a.evidence_receipt_sha256,w.scope_revision) IS DISTINCT FROM (p_proof->>'source_ref')
   OR reality_internal.read_exact_external_outcome_allowance_v1(
     p_owner,p_event,a.evidence_receipt_sha256) IS NULL
  THEN RETURN NULL; END IF;
 ELSE
  PERFORM 1 FROM reality_internal.owner_routine_delegations_v1
  WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
   AND activated_at=w.grant_activated_at AND expires_at>pg_catalog.clock_timestamp() FOR SHARE;
  IF NOT FOUND THEN RETURN NULL; END IF;
 END IF;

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
END $function$
;
REVOKE ALL ON FUNCTION reality_internal.record_independent_external_outcome_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- A pre-existing durable, dormant advisory may not be changed by install.
INSERT INTO reality_internal.external_business_observation_outbox_v1(event_id,intake_wake_sha256,source_provider,
 owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
VALUES('b0000000-0000-4000-8000-000000000001','sha256:'||repeat('1',64),'fixture-business',
 'b0000000-0000-4000-8000-000000000002','provider:fixture-business:archived',
 'sha256:'||repeat('2',64),'sha256:'||repeat('3',64),clock_timestamp(),'Pre-upgrade fixture record');
INSERT INTO reality_internal.external_universe_inquiry_v1(event_id,claim_id,claim_until,receipt)
VALUES('b0000000-0000-4000-8000-000000000001','b0000000-0000-4000-8000-000000000003',
 clock_timestamp()-interval '1 minute','{"fixture":"previously committed"}');
\ir ../sql/reality-isolate-ppf-foundation-apply-v1.sql
DO $verify$
BEGIN
 IF (SELECT receipt FROM reality_internal.external_universe_inquiry_v1 WHERE event_id='b0000000-0000-4000-8000-000000000001')
     IS DISTINCT FROM '{"fixture":"previously committed"}'::jsonb
 OR has_function_privilege('authenticated','public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb)','EXECUTE')
 OR has_function_privilege('anon','public.reality_exact_standing_schedule_intent_v1(text,jsonb)','EXECUTE')
 OR has_table_privilege('authenticated','reality_internal.ppf_exact_forecast_v1','SELECT')
 OR has_table_privilege('service_role','reality_internal.external_universe_verified_readback_v1','INSERT')
 OR (SELECT COUNT(*) FROM reality_internal.external_outcome_source_allowance_v1)<>0
 OR (SELECT COUNT(*) FROM reality_internal.owner_routine_delegations_v1)<>0
 THEN RAISE EXCEPTION 'PPF_FOUNDATION_UPGRADE_CHANGED_EXISTING_SCOPE_OR_RECEIPT'; END IF;
END $verify$;
