\set ON_ERROR_STOP on
BEGIN;
DO $roles$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated;END IF;
END $roles$;
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(
 owner_id uuid,shift_id uuid,request_id uuid,runtime_scope jsonb,activation_dispatch jsonb,prepared_at timestamptz,
 state text,expires_at timestamptz,approved_at timestamptz,claimed_at timestamptz,provider_alias_observed_at timestamptz,
 claim_id uuid,approval_receipt_sha256 text,proposal_fingerprint text,release_sha text,scheduled_alias text,provider_alias_observed_deployment_id text);
CREATE OR REPLACE FUNCTION public.reality_read_fresh_recovery_release_direction_v1(p_owner_id uuid, p_shift_id uuid, p_original_work_id text, p_source_ref text, p_root uuid, p_head text, p_revision bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE n integer; v jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_owner_id IS NULL OR p_shift_id IS NULL
  OR p_root IS NULL OR p_revision IS NULL OR p_revision<1 OR coalesce(p_head,'') !~ '^sha256:[a-f0-9]{64}$'
  OR NULLIF(p_original_work_id,'') IS NULL OR NULLIF(p_source_ref,'') IS NULL
 THEN RETURN NULL;END IF;
 SELECT count(*)::integer,pg_catalog.jsonb_agg(x.gate)->0 INTO n,v
 FROM (SELECT r.activation_dispatch->'fresh_recovery_preparation_gate' AS gate
  FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE r.owner_id=p_owner_id AND r.shift_id=p_shift_id
   AND r.runtime_scope @> pg_catalog.jsonb_build_object('original_work_id',p_original_work_id,'source_ref',p_source_ref,
    'continuity_root_id',p_root,'continuity_head_sha256',p_head,'continuity_revision',p_revision)
   AND r.activation_dispatch#>>'{fresh_recovery_preparation_gate,request_id}'=r.request_id::text
   AND r.activation_dispatch#>>'{fresh_recovery_preparation_gate,qualification_demand_sha256}'=
    r.activation_dispatch#>>'{fresh_recovery_qualification_demand,receipt_sha256}'
  ORDER BY r.prepared_at DESC,r.request_id LIMIT 2)x;
 IF n<>1 THEN RETURN pg_catalog.jsonb_build_object('status',CASE WHEN n=0 THEN 'NO_EXACT_FRESH_RECOVERY_DIRECTION'
   ELSE 'AMBIGUOUS_FRESH_RECOVERY_DIRECTION' END,'read_only',true,'preparation_authorized',false,
   'execution_authorized',false,'installation_authorized',false,'replay_authorized',false);END IF;
 RETURN v||pg_catalog.jsonb_build_object('owner_id',p_owner_id,'shift_id',p_shift_id,
  'original_work_id',p_original_work_id,'source_ref',p_source_ref,'continuity_root_id',p_root,
  'continuity_head_sha256',p_head,'continuity_revision',p_revision);
END $function$;

-- Exercise the repository's actual bounded verifier, including its
-- approval digest, original-work identity, transition and worker-return checks.
ALTER TABLE reality_internal.governed_worker_release_approvals_v1 ADD COLUMN capability_key text, ADD COLUMN release_ref text;
CREATE TABLE reality_internal.final_loop_child_approval_packets_v1(
 owner_id uuid,shift_id uuid,packet_id uuid,plan_id uuid,parent_original_work_id text,source_ref text,state text,
 authority_effect text,same_obligation_recovery_approval jsonb,corrective_recovery_approval jsonb,
 source_manifest_sha256 text,acceptance_contract_sha256 text,owner_approval_receipt_sha256 text);
CREATE TABLE reality_internal.final_loop_resume_events_v1(
 event_id uuid,owner_id uuid,shift_id uuid,original_work_id text,source_ref text,release_continuation_claim_id uuid,
 predispatch_delivery_recovery_receipt jsonb,previous_receipt_sha256 text,continuity_head_sha256 text,continuity_revision bigint,
 source_receipt_sha256 text,event_causality_sha256 text,governed_wake_worker_run_id uuid,state text,signal_kind text,
 signal_next_action text,governed_wake_nonce uuid,governed_wake_request_id bigint,governed_wake_requested_at timestamptz,
 governed_wake_queued_at timestamptz,ledger_return_condition_sha256 text);
CREATE TABLE public.universe_events(event_id uuid,parent_event_id uuid,continuity_root_id uuid,worldline_id uuid,
 lineage_hash text,event_kind text,epistemic_status text,entity_type text,payload jsonb,evidence_refs jsonb,content_hash text,provenance jsonb);
CREATE TABLE reality_internal.final_loop_transition_receipts_v1(
 owner_id uuid,shift_id uuid,original_work_id text,source_ref text,continuity_root_id uuid,continuity_head_sha256 text,
 expected_revision bigint,worker_run_id uuid,decision text,reason_code text,receipt_sha256 text);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid,status text,finished_at timestamptz,started_at timestamptz,worker_stage text);
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(
 worker_run_id uuid,release_claim_id uuid,running_release_sha text,running_release_ref text,owner_id uuid,shift_id uuid,operating_lane text,release_receipt_sha256 text);
CREATE OR REPLACE FUNCTION public.reality_continuity_canonical_json_v1(p jsonb)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare result text;
begin
 if p is null or jsonb_typeof(p)='null' then return 'null';end if;
 if jsonb_typeof(p)='object' then
  select '{'||coalesce(string_agg(to_jsonb(k)::text||':'||
   public.reality_continuity_canonical_json_v1(v),',' order by k),'')||'}'
  into result from jsonb_each(p) as pairs(k,v);
  return result;
 elsif jsonb_typeof(p)='array' then
  select '['||coalesce(string_agg(public.reality_continuity_canonical_json_v1(v),',' order by seq),'')||']'
  into result from jsonb_array_elements(p) with ordinality as items(v,seq);
  return result;
 end if;
 return p::text;
end $function$;

\ir ../sql/reality-final-loop-corrective-release-reconciliation-v1.sql
\ir ../sql/reality-fresh-recovery-successor-readback-v1.sql
DO $case$
DECLARE o uuid:=gen_random_uuid();s uuid:=gen_random_uuid();r uuid:=gen_random_uuid();root uuid:=gen_random_uuid();
 work text:='work:'||repeat('a',32);src text:='https://github.com/example/example/pull/18';h text:='sha256:'||repeat('b',64);
 scope jsonb;dispatch jsonb;result jsonb;proof jsonb;failure jsonb;unknown_outcome jsonb;demand jsonb;expired_at timestamptz; newer uuid:=gen_random_uuid();base_claim uuid:=gen_random_uuid();
 release_sha text:=repeat('e',40);
 packet uuid:=gen_random_uuid();plan_id uuid:=gen_random_uuid();line uuid:=gen_random_uuid();
 tail uuid:=gen_random_uuid();returned uuid:=gen_random_uuid();run_id uuid:=gen_random_uuid();
 approval jsonb;proposal jsonb;horizon jsonb;payload jsonb;observations jsonb;obs_digest text;
BEGIN
 scope:=jsonb_build_object('original_work_id',work,'source_ref',src,'continuity_root_id',root,'continuity_head_sha256',h,'continuity_revision',7);
 dispatch:=jsonb_build_object('state','QUEUED','fresh_recovery_preparation_gate',jsonb_build_object(
  'status','FOLLOW_EXISTING_SUCCESSOR_NO_DUPLICATE','request_id',r,'qualification_demand_sha256',h,
  'read_only',true,'preparation_authorized',false,'execution_authorized',false,'installation_authorized',false,'replay_authorized',false),
  'fresh_recovery_qualification_demand',jsonb_build_object('receipt_sha256',h));
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
 VALUES(o,s,r,scope,dispatch,now(),'PREPARED',now()+interval '1 minute',NULL,NULL,NULL,NULL,NULL,h,release_sha,'fixture-alias',NULL);
 result:=public.reality_read_fresh_recovery_release_direction_v1(o,s,work,src,root,h,7);
 IF result->>'status' IS DISTINCT FROM 'FOLLOW_EXISTING_SUCCESSOR_NO_DUPLICATE'
 THEN RAISE EXCEPTION 'CURRENT_SUCCESSOR_MUST_STILL_DEDUPLICATE: %',result;END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=now()-interval '1 minute' WHERE request_id=r;
 result:=public.reality_read_fresh_recovery_release_direction_v1(o,s,work,src,root,h,7);
 IF NOT coalesce(result @> jsonb_build_object('status','EXPIRED_SUCCESSOR_RECONCILIATION_REQUIRED_NO_REPLAY',
  'next_governed_action','INDEPENDENTLY_RECONCILE_EXACT_EXPIRED_SUCCESSOR','request_id',r,'read_only',true,
  'provider_effect_absence_verified',false,'preparation_authorized',false,'execution_authorized',false,
  'installation_authorized',false,'replay_authorized',false),false)
  OR (SELECT activation_dispatch FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=r) IS DISTINCT FROM dispatch
  OR (SELECT count(*) FROM reality_internal.governed_worker_release_approvals_v1)<>1
 THEN RAISE EXCEPTION 'EXPIRED_SUCCESSOR_WAS_FOLLOWED_REPLAYED_OR_CHANGED: %',result;END IF;
 SELECT expires_at INTO expired_at FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=r;
 failure:='{"schema":"reality-operational-provider-return-v1","activation_proven":false,"execution_authorized":false,"production_changed":false}'::jsonb||
  jsonb_build_object('request_id',r,'response_sha256',h);
 failure:=failure||jsonb_build_object('evidence_sha256','sha256:'||encode(sha256(convert_to(failure::text,'UTF8')),'hex'));
 unknown_outcome:='{"schema":"reality-benchmark-activation-timeout-verifier-receipt-v1","verdict":"OUTCOME_UNKNOWN","historical_provider_effect_verified":false,"provider_nonexecution_verified":false,"execution_authorized":false,"replay_authorized":false}'::jsonb||
  jsonb_build_object('request_id',r,'failure_evidence_sha256',failure->>'evidence_sha256');
 unknown_outcome:=unknown_outcome||jsonb_build_object('receipt_sha256','sha256:'||encode(sha256(convert_to(unknown_outcome::text,'UTF8')),'hex'));
 proof:='{"schema":"reality-benchmark-pre-switch-timeout-verdict-v1","verdict":"ABORTED_BEFORE_SWITCH","historical_switch_effect":"NOT_REACHED","old_attempt_actionability":"EXPIRED_AND_UNCLAIMED","preparation_storage_effect_known":false,"successor_requalification_required":true,"execution_authorized":false,"installation_authorized":false,"successor_authorized":false,"replay_authorized":false,"production_changed":false}'::jsonb||
  jsonb_build_object('request_id',r,'owner_id',o,'shift_id',s,'original_work_id',work,'source_ref',src,
   'release_sha',release_sha,'proposal_fingerprint',h,'attempt_expired_at',expired_at,
   'prior_unknown_receipt_sha256',unknown_outcome->>'receipt_sha256','failure_evidence_sha256',failure->>'evidence_sha256','response_sha256',h);
 proof:=proof||jsonb_build_object('receipt_sha256','sha256:'||encode(sha256(convert_to(proof::text,'UTF8')),'hex'));
 demand:='{"schema":"reality-recovery-qualification-demand-v1","status":"PENDING_FRESH_QUALIFICATION","next_governed_action":"REQUALIFY_DISTINCT_PREPARATION_ON_EXISTING_OBLIGATION","qualification_only":true,"preparation_effect_unknown":true,"material_unknown_effect_reconciliation_required":true,"current_authority_check_required":true,"existing_obligation_budget_required":true,"successor_authorized":false,"replay_authorized":false}'::jsonb||
  jsonb_build_object('prior_request_id',r,'owner_id',o,'shift_id',s,'original_work_id',work,'source_ref',src,'basis_receipt_sha256',proof->>'receipt_sha256');
 demand:=demand||jsonb_build_object('receipt_sha256','sha256:'||encode(sha256(convert_to(demand::text,'UTF8')),'hex'));
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=dispatch||jsonb_build_object(
  'pre_switch_timeout_verdict',proof,'return_observation',failure,'timeout_effect_verifier_receipt',unknown_outcome,
  'fresh_recovery_qualification_demand',demand,'fresh_recovery_preparation_gate',
  (dispatch->'fresh_recovery_preparation_gate')||jsonb_build_object('qualification_demand_sha256',demand->>'receipt_sha256')) WHERE request_id=r;
 result:=public.reality_read_fresh_recovery_release_direction_v1(o,s,work,src,root,h,7);
 IF NOT coalesce(result @> '{"status":"EXPIRED_SUCCESSOR_PRE_SWITCH_RECONCILED_PREPARATION_EFFECT_UNKNOWN","worker_switch_nonoccurrence_verified":true,"preparation_storage_effect_known":false,"provider_effect_absence_verified":false,"material_unknown_effect_reconciliation_required":true,"preparation_authorized":false,"replay_authorized":false}',false)
 THEN RAISE EXCEPTION 'PRE_SWITCH_PROOF_NOT_REUSED: %',result;END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=jsonb_set(activation_dispatch,
  '{pre_switch_timeout_verdict,response_sha256}',to_jsonb('sha256:'||repeat('d',64))) WHERE request_id=r;
 IF public.reality_read_fresh_recovery_release_direction_v1(o,s,work,src,root,h,7)->>'status'
  IS DISTINCT FROM 'EXPIRED_SUCCESSOR_RECONCILIATION_REQUIRED_NO_REPLAY'
 THEN RAISE EXCEPTION 'ALTERED_VERIFIER_CHAIN_ACCEPTED';END IF;
 IF public.reality_read_fresh_recovery_release_direction_v1(o,s,work,src,root,h,8)->>'status'
  IS DISTINCT FROM 'NO_EXACT_FRESH_RECOVERY_DIRECTION'
 THEN RAISE EXCEPTION 'STALE_SCOPE_ACCEPTED';END IF;
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
 VALUES(o,s,newer,scope,'{}',now(),'CLAIMED_ONCE',now()+interval '1 minute',now(),now(),now(),gen_random_uuid(),h,h,repeat('c',40),'fixture-alias','fixture-newer');
 result:=public.reality_read_fresh_recovery_release_direction_v1(o,s,work,src,root,h,7);
 IF NOT coalesce(result @> jsonb_build_object('status','FOLLOW_EXISTING_SUCCESSOR_NO_DUPLICATE','request_id',r,
  'successor_request_id',newer,'successor_state','CLAIMED_ONCE','successor_continuity_lineage_verified',true,'preparation_authorized',false,'replay_authorized',false),false)
 THEN RAISE EXCEPTION 'EXPIRED_PREDECESSOR_MASKED_EXISTING_SUCCESSOR: %',result;END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET runtime_scope=scope||jsonb_build_object('continuity_root_id',gen_random_uuid()) WHERE request_id=newer;
 result:=public.reality_read_fresh_recovery_release_direction_v1(o,s,work,src,root,h,7);
 IF NOT coalesce(result @> '{"status":"EXISTING_SUCCESSOR_CAUSAL_LINEAGE_UNVERIFIED_NO_DISPATCH","successor_continuity_lineage_verified":false,"preparation_authorized":false,"replay_authorized":false}',false)
 THEN RAISE EXCEPTION 'CROSS_ROOT_SUCCESSOR_WAS_TRUSTED: %',result;END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=scope||
  jsonb_build_object('continuity_revision',8,'continuity_head_sha256','sha256:'||repeat('d',64)) WHERE request_id=newer;
 IF public.reality_read_fresh_recovery_release_direction_v1(o,s,work,src,root,h,7)->>'status'
  IS DISTINCT FROM 'EXISTING_SUCCESSOR_CAUSAL_LINEAGE_UNVERIFIED_NO_DISPATCH'
 THEN RAISE EXCEPTION 'UNPROVEN_ADVANCEMENT_WAS_TRUSTED';END IF;
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
 (owner_id,shift_id,request_id,runtime_scope,activation_dispatch,prepared_at,state,expires_at,approved_at,claimed_at,provider_alias_observed_at,
  claim_id,approval_receipt_sha256,proposal_fingerprint,release_sha,scheduled_alias,provider_alias_observed_deployment_id,capability_key,release_ref)
 VALUES(o,s,gen_random_uuid(),scope||jsonb_build_object('target_deployment_id','fixture-deployment',
  'target_environment','CANONICAL_BENCHMARK_PREVIEW','exact_runtime_database_contract_verified',true,
  'independent_gateway_ci_verified',true,'independent_qualification_branch_verified',true,
  'independent_transport_proof_sha256',h,'child_execution_enabled',false,'parent_delivery_enabled',false,
  'production_changed',false,'qualifier_receipt_sha256',h),'{}',
  now()-interval '1 hour','CLAIMED_ONCE',now()+interval '1 minute',now(),now(),now(),base_claim,h,h,repeat('e',40),
  'fixture-alias','fixture-deployment','VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM','fixture-ref');
 horizon:='{"remaining_attempts":0,"replay_permitted":false}'::jsonb;
 proposal:=scope||jsonb_build_object('owner_id',o,'shift_id',s,'packet_id',packet,'plan_id',plan_id,
  'source_manifest_sha256',h,'acceptance_contract_sha256',h,'prior_owner_approval_receipt_sha256',h,
  'terminal_recovery_history',horizon,'historical_invocation_replay_authorized',false,
  'new_budget_authorized',false,'unfinished_scopes',jsonb_build_array('one'));
 approval:=jsonb_build_object('schema','reality-final-loop-same-obligation-recovery-approval-v1',
  'proposal',proposal,'proposal_sha256','sha256:'||encode(sha256(convert_to(proposal::text,'UTF8')),'hex'),
  'approved',true,'historical_invocation_replay_authorized',false);
 approval:=approval||jsonb_build_object('approval_receipt_sha256','sha256:'||encode(sha256(convert_to(approval::text,'UTF8')),'hex'));
 INSERT INTO reality_internal.final_loop_child_approval_packets_v1
 VALUES(o,s,packet,plan_id,work,src,'EFFECT_RESERVED_RECONCILE_ONLY','READ_ONLY_INTERNAL_PR_REVIEW',approval,NULL,h,h,h);
 INSERT INTO public.universe_events(event_id,continuity_root_id,worldline_id,lineage_hash) VALUES(tail,root,line,repeat('b',64));
 observations:=jsonb_build_array(jsonb_build_object('source_ref',src,'provider_outcome_verified',false));
 obs_digest:='sha256:'||encode(sha256(convert_to(observations::text,'UTF8')),'hex');
 payload:=jsonb_build_object('owner_id',o,'shift_id',s,'original_work_id',work,'source_ref',src,
  'execution_authorized',false,'original_job_completed',false,'replay_authorized',false,'production_changed',false,
  'terminal_recovery_history',horizon,'observation_sha256',obs_digest,'invocation_observations',observations);
 INSERT INTO public.universe_events VALUES(returned,tail,root,line,repeat('d',64),'OBSERVATION','OBSERVED',
  'reality_final_loop_invocation_observation_v1',payload,jsonb_build_array(obs_digest),
  encode(sha256(convert_to(public.reality_continuity_canonical_json_v1(payload),'UTF8')),'hex'),
  jsonb_build_object('worker_run_id',run_id,'continuity_spine',jsonb_build_object('prior_lineage_hash',repeat('b',64),'source_event_id',tail)));
 INSERT INTO reality_internal.final_loop_transition_receipts_v1 VALUES(o,s,work,src,root,h,7,run_id,'SUSPEND','PROVIDER_EFFECT_UNCERTAIN',h);
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(run_id,'COMPLETED',now(),now()-interval '1 second','LEDGER_RETURN_RESPONSE_PUBLICATION');
 INSERT INTO reality_internal.final_loop_resume_events_v1 VALUES(gen_random_uuid(),o,s,work,src,base_claim,NULL,h,h,7,h,h,run_id,
  'SHADOW_OBSERVED','QUALIFIER_PROOF_CHANGED','VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM',gen_random_uuid(),123,
  now()-interval '3 seconds',now()-interval '2 seconds',h);
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1
 VALUES(run_id,base_claim,repeat('e',40),'fixture-ref',o,s,'NORMAL_SIGNED_SHIFT',h);
 IF public.reality_read_fresh_recovery_release_direction_v1(o,s,work,src,root,h,7)->>'status'
  IS DISTINCT FROM 'FOLLOW_EXISTING_SUCCESSOR_NO_DUPLICATE'
 THEN RAISE EXCEPTION 'INDEPENDENTLY_VERIFIED_ADVANCEMENT_NOT_CARRIED';END IF;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET worker_stage='WORKER_RESPONSE_PUBLICATION' WHERE signed_worker_actual_runs_v1.run_id=(SELECT worker_run_id FROM reality_internal.governed_signed_worker_release_wakes_v1 WHERE release_claim_id=base_claim);
 IF public.reality_read_fresh_recovery_release_direction_v1(o,s,work,src,root,h,7)->>'status'
  IS DISTINCT FROM 'EXISTING_SUCCESSOR_CAUSAL_LINEAGE_UNVERIFIED_NO_DISPATCH'
 THEN RAISE EXCEPTION 'WRONG_SIGNED_PUBLICATION_STAGE_PASSED_REAL_VERIFIER';END IF;

 UPDATE reality_internal.governed_worker_release_approvals_v1 SET claimed_at=now() WHERE request_id=r;
 IF public.reality_read_fresh_recovery_release_direction_v1(o,s,work,src,root,h,7)->>'status'
  IS DISTINCT FROM 'FOLLOW_EXISTING_SUCCESSOR_NO_DUPLICATE'
 THEN RAISE EXCEPTION 'CLAIMED_SUCCESSOR_WAS_RECLASSIFIED_FROM_EXPIRY_ALONE';END IF;
END $case$;
ROLLBACK;
