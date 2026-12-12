-- Extend the existing read-only source graph with a connector evidence
-- projection. Existing GitHub paths are unchanged. A source witness is not
-- a canonical shift-worldline admission, settlement, or executable authority.
BEGIN;
CREATE OR REPLACE FUNCTION reality_internal.read_final_loop_connector_source_witness_v1(
 p_owner_id uuid,p_shift_id uuid,p_source_ref text,p_step_index integer
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO '' AS $$
DECLARE p record; q record; g record; w record; a record; v_count integer;
 proof jsonb; digest text; provider text;
BEGIN
 IF current_user NOT IN ('service_role','postgres') THEN RAISE EXCEPTION 'CONNECTOR_SOURCE_WITNESS_SERVICE_ONLY'; END IF;
 IF p_owner_id IS NULL OR p_shift_id IS NULL OR p_step_index IS NULL
 OR p_source_ref IS NULL
 OR p_source_ref!~'^connector:[a-z][a-z0-9_-]{2,63}:[a-f0-9]{8}-[a-f0-9]{4}-[1-8][a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 provider:=pg_catalog.split_part(p_source_ref,':',2);
 SELECT sh.plan_fingerprint,warrant.source_scope INTO w
 FROM reality_internal.governed_employee_shifts_v1 sh
 JOIN reality_internal.governed_employee_completion_warrants_v1 warrant
 ON warrant.owner_id=sh.owner_id AND warrant.shift_id=sh.shift_id AND warrant.plan_fingerprint=sh.plan_fingerprint
 WHERE sh.owner_id=p_owner_id AND sh.shift_id=p_shift_id AND sh.authorized_at IS NOT NULL
 AND sh.closed_at IS NULL AND sh.planned_start_at<=pg_catalog.clock_timestamp()
 AND sh.planned_end_at>pg_catalog.clock_timestamp()
 AND sh.status IN ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK','QUEUED')
 AND warrant.state='ACTIVE' AND warrant.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
 AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(warrant.source_scope) x
  WHERE x->>'step_index'=p_step_index::text AND x->>'source_ref'=p_source_ref)
 AND EXISTS(SELECT 1 FROM reality_internal.governed_employee_shift_steps_v1 st
  WHERE st.shift_id=p_shift_id AND st.step_index=p_step_index AND st.source_ref=p_source_ref);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT count(*) INTO v_count FROM reality_internal.owner_business_original_effect_approvals_v1 b
 WHERE b.owner_id=p_owner_id AND b.shift_id=p_shift_id AND b.source_ref=p_source_ref;
 IF v_count<>1 THEN RETURN NULL;END IF;
 SELECT b.* INTO p FROM reality_internal.owner_business_original_effect_approvals_v1 b
 WHERE b.owner_id=p_owner_id AND b.shift_id=p_shift_id AND b.source_ref=p_source_ref
 AND b.original_work_id~'^work:[a-f0-9]{32}$'
 AND b.authority_state IN ('APPROVED_ONE_USE_NOT_EXECUTED','PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY')
 AND b.approval_request_id IS NOT NULL AND b.approved_at IS NOT NULL
 AND b.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
 AND b.payload_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(b.effect_payload,'UTF8')),'hex');
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT count(*) INTO v_count FROM reality_internal.owner_continuity_qualification_routes_v1 r
 WHERE r.owner_id=p_owner_id AND r.original_work_id=p.original_work_id;
 IF v_count<>1 THEN RETURN NULL; END IF;
 SELECT r.continuity_ref,r.source_epoch_fingerprint INTO q
 FROM reality_internal.owner_continuity_qualification_routes_v1 r
 JOIN reality_internal.owner_continuous_qualification_inbox_v1 i
 ON i.owner_id=r.owner_id AND i.intake_family=r.intake_family AND i.intake_key=r.intake_key AND i.source_ref=r.source_ref
 WHERE r.owner_id=p_owner_id AND r.original_work_id=p.original_work_id AND r.source_ref=p_source_ref
 AND r.continuity_ref=p.continuity_ref AND r.continuity_ref~'^reality:qualification:[a-f0-9]{64}$'
 AND r.source_epoch_fingerprint=p.source_epoch_fingerprint AND r.source_epoch_fingerprint~'^[a-f0-9]{64}$'
 AND i.evidence_fingerprint=r.source_epoch_fingerprint AND i.terminal_observation IS FALSE
 AND i.last_seen_at>=pg_catalog.clock_timestamp()-interval '30 minutes'
 AND r.last_checked_at>=pg_catalog.clock_timestamp()-interval '30 minutes';
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT count(*) INTO v_count FROM public.universe_events u
 WHERE u.event_kind='WORK' AND u.epistemic_status='VERIFIED' AND u.continuity_root_id IS NOT NULL
 AND u.worldline_id IS NOT NULL AND u.payload->>'principal_id'=p_owner_id::text
 AND u.payload->>'original_work_id'=p.original_work_id
 AND (u.payload->>'source_ref'=p_source_ref OR u.provenance->>'source_ref'=p_source_ref)
 AND u.payload->>'acceptance_contract_sha256'~'^sha256:[a-f0-9]{64}$'
 AND u.lineage_hash~'^[a-f0-9]{64}$' AND u.content_hash=
 pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(u.payload),'UTF8')),'hex')
 AND pg_catalog.jsonb_typeof(u.evidence_refs)='array' AND pg_catalog.jsonb_array_length(u.evidence_refs)>0;
 IF v_count<>1 THEN RETURN NULL;END IF;
 SELECT u.event_id,u.continuity_root_id,u.worldline_id,u.lineage_hash,u.content_hash,u.payload->>'acceptance_contract_sha256' AS contract_hash INTO g
 FROM public.universe_events u
 WHERE u.event_kind='WORK' AND u.epistemic_status='VERIFIED' AND u.continuity_root_id IS NOT NULL
 AND u.worldline_id IS NOT NULL AND u.payload->>'principal_id'=p_owner_id::text
 AND u.payload->>'original_work_id'=p.original_work_id
 AND (u.payload->>'source_ref'=p_source_ref OR u.provenance->>'source_ref'=p_source_ref)
 AND u.payload->>'acceptance_contract_sha256'~'^sha256:[a-f0-9]{64}$'
 AND u.lineage_hash~'^[a-f0-9]{64}$' AND u.content_hash=
 pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(u.payload),'UTF8')),'hex')
 AND pg_catalog.jsonb_typeof(u.evidence_refs)='array' AND pg_catalog.jsonb_array_length(u.evidence_refs)>0;
 IF NOT FOUND THEN RETURN NULL;END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.owner_connector_setup_requests_v1 c
 WHERE c.owner_id=p_owner_id AND c.provider_id=provider AND c.credential_saved IS TRUE
 AND c.oauth_consent_granted IS TRUE AND c.provider_access_verified IS TRUE)
 THEN RETURN NULL;END IF;
 SELECT count(*) INTO v_count FROM reality_internal.business_original_executor_contracts_v1 c
 WHERE c.registered_execution_adapter=p.registered_execution_adapter AND c.job_class=p.job_class
 AND c.provider_id=provider AND c.enabled IS TRUE AND c.supported_effect_types ? p.effect_type
 AND c.provider_review_key_sha256~'^sha256:[a-f0-9]{64}$'
 AND c.effect_authority_policy_sha256~'^sha256:[a-f0-9]{64}$'
 AND c.independently_verified_acceptance_sha256~'^sha256:[a-f0-9]{64}$'
 AND c.evidence_checked_at>=pg_catalog.clock_timestamp()-interval '30 days';
 IF v_count<>1 THEN RETURN NULL;END IF;
 SELECT c.provider_review_key_sha256,c.effect_authority_policy_sha256,c.independently_verified_acceptance_sha256 INTO a
 FROM reality_internal.business_original_executor_contracts_v1 c
 WHERE c.registered_execution_adapter=p.registered_execution_adapter AND c.job_class=p.job_class
 AND c.provider_id=provider AND c.enabled IS TRUE AND c.supported_effect_types ? p.effect_type
 AND c.provider_review_key_sha256~'^sha256:[a-f0-9]{64}$'
 AND c.effect_authority_policy_sha256~'^sha256:[a-f0-9]{64}$'
 AND c.independently_verified_acceptance_sha256~'^sha256:[a-f0-9]{64}$'
 AND c.evidence_checked_at>=pg_catalog.clock_timestamp()-interval '30 days';
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- No mutable attempt state or timestamps enter the identity digest.
 proof:=pg_catalog.jsonb_build_object('schema','reality-connector-original-source-witness-v1',
 'owner_id',p_owner_id,'shift_id',p_shift_id,'plan_fingerprint',w.plan_fingerprint,'step_index',p_step_index,
 'original_work_id',p.original_work_id,'source_ref',p_source_ref,'continuity_ref',q.continuity_ref,
 'source_epoch_fingerprint',q.source_epoch_fingerprint,'goal_event_id',g.event_id,'goal_root_id',g.continuity_root_id,
 'goal_worldline_id',g.worldline_id,'goal_content_sha256','sha256:'||g.content_hash,'goal_lineage_sha256','sha256:'||g.lineage_hash,
 'acceptance_contract_sha256',g.contract_hash,'packet_id',p.packet_id,
 'approval_receipt_sha256',p.approval_receipt_sha256,'payload_sha256',p.payload_sha256,
 'registered_execution_adapter',p.registered_execution_adapter,'provider_id',provider,
 'provider_review_key_sha256',a.provider_review_key_sha256,'effect_authority_policy_sha256',a.effect_authority_policy_sha256,
 'adapter_acceptance_sha256',a.independently_verified_acceptance_sha256,'read_only',true,
 'provider_outcome_verified',false,'execution_authorized',false,'original_job_completed',false,'production_changed',false);
 digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(proof::text,'UTF8')),'hex');
 RETURN pg_catalog.jsonb_build_object('status','EXACT_CONNECTOR_ORIGINAL_SOURCE_OBSERVED',
 'original_work_id',p.original_work_id,'authority_state',p.authority_state,'source_proof_sha256',digest,'source_witness',proof,
 'read_only',true,'execution_authorized',false,'original_job_completed',false,'production_changed',false);
END $$;
REVOKE ALL ON FUNCTION reality_internal.read_final_loop_connector_source_witness_v1(uuid,uuid,text,integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_final_loop_connector_source_witness_v1(uuid,uuid,text,integer) TO service_role;
CREATE OR REPLACE FUNCTION public.reality_read_owner_shift_execution_graph_v1(p_owner_id uuid, p_shift_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
 v_shift record;v_step record;v_count int:=0;v_items jsonb:='[]'::jsonb;
 v_source text;v_work text;v_phase text;v_kind text;v_next text;
 v_source_count int;v_matches int;v_verified boolean;
 v_connector jsonb;v_source_proof text;v_terminal jsonb;
begin
 if current_user NOT IN ('service_role','postgres') then
  raise exception 'UNIFIED_SHIFT_EXECUTION_SERVICE_ONLY';end if;
 if p_owner_id is null or p_shift_id is null then
  raise exception 'UNIFIED_SHIFT_OWNER_AND_BATCH_REQUIRED';end if;
 select s.*,w.source_scope,w.state as warrant_state into v_shift
 from reality_internal.governed_employee_shifts_v1 s
 join reality_internal.governed_employee_completion_warrants_v1 w
  on w.shift_id=s.shift_id and w.owner_id=s.owner_id
  and w.plan_fingerprint=s.plan_fingerprint
 where s.shift_id=p_shift_id and s.owner_id=p_owner_id
  and s.authorized_at is not null and s.planned_start_at<=clock_timestamp()
  and s.planned_end_at='infinity'::timestamptz
  and s.closed_at is null
  and s.status in ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  and w.state='ACTIVE';
 if not found then return jsonb_build_object(
  'status','NO_ACTIVE_OWNER_BOUND_EXECUTION_GRAPH',
  'shift_id',p_shift_id,'jobs','[]'::jsonb,
  'new_job_created',false,'installation_authorized',false,
  'production_changed',false);end if;
 v_source_count:=jsonb_array_length(v_shift.source_scope);
 if v_source_count<1 or v_source_count>4 then
  raise exception 'UNIFIED_SHIFT_WORK_SCOPE_SIZE_INVALID';end if;
 for v_step in
  select t.step_index,t.source_ref,t.source_status,t.state,
   t.proof_sha256,t.proof
  from reality_internal.governed_employee_shift_steps_v1 t
  where t.shift_id=v_shift.shift_id and t.step_index between 2 and 5
   and t.source_ref is not null
  order by t.step_index
 loop
  v_count:=v_count+1;
  v_source:=v_step.source_ref;
  if not exists(select 1 from jsonb_array_elements(v_shift.source_scope) x
    where (x->>'step_index')::int=v_step.step_index
      and x->>'source_ref'=v_source) then
   raise exception 'UNIFIED_SHIFT_FROZEN_SOURCE_FINGERPRINT_CHANGED';end if;
  v_source_proof:=v_step.proof_sha256;
  v_verified:=v_step.state='SOURCE_CHECKED'
   and v_step.proof_sha256~'^sha256:[a-f0-9]{64}$'
   and v_step.proof->>'kind'='GITHUB_SOURCE_READBACK'
   and v_step.proof->>'source_url'=v_source
   and v_step.proof->>'provider_checked'='true'
   and v_step.proof->>'read_only'='true'
   and v_step.proof->>'production_changed'='false'
   and v_step.proof_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
    pg_catalog.convert_to(v_step.proof::text,'UTF8')),'hex');
  if v_source LIKE 'connector:%' then
   -- Project a typed, source-backed original from the existing business
   -- evidence. Never reinterpret it as a GitHub source readback.
   v_terminal:=NULL;
   IF pg_catalog.to_regprocedure('reality_internal.read_provider_neutral_original_settlement_v1(uuid,uuid,text)') IS NOT NULL THEN
    v_terminal:=reality_internal.read_provider_neutral_original_settlement_v1(v_shift.owner_id,v_shift.shift_id,v_source);
   END IF;
   IF v_terminal->>'status'='INDEPENDENT_PROVIDER_ORIGINAL_SETTLEMENT_READ_BACK' THEN
    v_connector:=pg_catalog.jsonb_build_object('status','EXACT_CONNECTOR_ORIGINAL_SOURCE_OBSERVED',
     'source_proof_sha256',v_terminal#>>'{receipt,source_proof_sha256}','original_work_id',v_terminal#>>'{receipt,original_work_id}',
     'authority_state','SETTLED');
   ELSE
    v_connector:=reality_internal.read_final_loop_connector_source_witness_v1(
     v_shift.owner_id,v_shift.shift_id,v_source,v_step.step_index::integer);
   END IF;
   v_verified:=coalesce(v_connector->>'status'='EXACT_CONNECTOR_ORIGINAL_SOURCE_OBSERVED',false);
   v_source_proof:=CASE WHEN v_verified THEN v_connector->>'source_proof_sha256' ELSE NULL END;
   v_kind:=CASE WHEN v_verified THEN 'REAL_REGISTERED_BUSINESS_ORIGINAL' ELSE 'UNVERIFIED_SOURCE' END;
   v_work:=CASE WHEN v_verified THEN v_connector->>'original_work_id' ELSE NULL END;
   v_phase:=CASE WHEN v_verified THEN v_connector->>'authority_state' ELSE 'NOT_ADMITTED' END;
   v_next:=CASE WHEN NOT v_verified THEN 'QUALIFY_ORIGINAL_SOURCE'
     WHEN v_phase='SETTLED' THEN 'READ_VERIFIED_PROVIDER_ORIGINAL_SETTLEMENT_NO_REPLAY'
     WHEN v_phase='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY' THEN 'RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY'
     ELSE 'QUALIFY_EXACT_PROVIDER_REGISTRATION_AND_DISPATCH_NO_REPLAY' END;
  elsif not v_verified then
   v_kind:='UNVERIFIED_SOURCE';v_work:=null;
   v_phase:=v_step.state;v_next:='VERIFY_SOURCE_BEFORE_ANY_EXECUTION';
  elsif v_source~'^https://github[.]com/maloney2323/Reality/pull/[1-9][0-9]*$' then
   select count(*),min(a.original_work_id),min(a.phase)
   into v_matches,v_work,v_phase
   from reality_internal.riley_pr_review_originals_v1 a
   where a.shift_id=v_shift.shift_id and a.owner_id=v_shift.owner_id
    and a.source_ref=v_source
    and a.source_proof_sha256=v_step.proof_sha256;
   if v_matches>1 then raise exception 'UNIFIED_PR_ORIGINAL_AMBIGUOUS';end if;
   v_kind:='REAL_PR_REVIEW_ORIGINAL';
   v_next:=case when v_matches=0 then 'ADMIT_ONE_VERIFIED_PR_REVIEW'
     when v_phase='SETTLED' then 'INDEPENDENT_FINAL_PR_RECEIPT_READBACK'
     when v_phase='PREPARED' then 'CONTINUE_VERIFIED_PR_REVIEW'
     else 'READ_CURRENT_PR_REVIEW_PROVIDER_EFFECT' end;
  elsif v_source~'^https://github[.]com/maloney2323/Reality/issues/[1-9][0-9]*$' then
   -- A source-checked issue does NOT become a code repair by inference.
   -- Reconcile only an already admitted, exact shift/source-proof original.
   select count(*),min(j.original_work_id),min(j.phase)
   into v_matches,v_work,v_phase
   from reality_internal.riley_unattended_repair_originals_v1 j
   where j.shift_id=v_shift.shift_id and j.owner_id=v_shift.owner_id
    and j.issue_url=v_source
    and j.issue_number=pg_catalog.split_part(v_source,'/issues/',2)::int
    and j.shift_source_proof_sha256=v_step.proof_sha256
    and j.production_changed=false;
   if v_matches>1 then raise exception 'UNIFIED_REPAIR_ORIGINAL_AMBIGUOUS';end if;
   if v_matches=1 or
      v_source='https://github.com/maloney2323/Reality/issues/263' then
    -- Preserve the existing exact #263 admission/settlement path unchanged.
    v_kind:='REAL_ENGINEERING_REPAIR_ORIGINAL';
    v_next:=case when v_matches=0 then 'ADMIT_VERIFIED_CURRENT_REPAIR'
      when v_phase='SOURCE_ADMITTED' then 'GENERATE_AND_INDEPENDENTLY_TEST_SAME_REPAIR'
      when v_phase='CANDIDATE_VERIFIED_AWAITING_EXACT_APPROVAL'
       then 'REQUEST_EXACT_ARTIFACT_INSTALL_APPROVAL_IN_CHAT'
      when v_phase='SETTLED' then 'VERIFY_DURABLE_ORIGINAL_FINAL_RECEIPT'
      else 'RECONCILE_CURRENT_REPAIR_WITHOUT_REPLAY' end;
   else
    -- A separate, evidence-bound commit-reference triage is not a code
    -- repair, a generated capability, or an installation authorization.
    select count(*),min(c.original_work_id),min(c.phase)
    into v_matches,v_work,v_phase
    from reality_internal.riley_commit_reference_triage_originals_v1 c
    where c.shift_id=v_shift.shift_id and c.owner_id=v_shift.owner_id
      and c.source_ref=v_source
      and c.source_proof_sha256=v_step.proof_sha256
      and c.production_changed=false;
    if v_matches>1 then raise exception 'UNIFIED_COMMIT_TRIAGE_ORIGINAL_AMBIGUOUS';end if;
    if v_matches=1 then
     v_kind:='REAL_COMMIT_REFERENCE_TRIAGE_ORIGINAL';
     v_next:=case
       when v_phase='SOURCE_ADMITTED'
        then 'VERIFY_AND_RECORD_COMMIT_ASSOCIATION_EVIDENCE'
       when v_phase='EVIDENCE_VERIFIED'
        then 'AWAIT_INDEPENDENT_COMMIT_TRIAGE_DISPOSITION'
       when v_phase='SETTLED'
        then 'INDEPENDENT_FINAL_COMMIT_TRIAGE_RECEIPT_READBACK'
       else 'RECONCILE_COMMIT_TRIAGE_WITHOUT_REPLAY' end;
    else
     select count(*),min(q.original_work_id),min(q.phase)
     into v_matches,v_work,v_phase
     from reality_internal.genuine_capability_queue_v1 q
     join public.universe_events orig on orig.event_id=q.original_work_event_id
       and orig.epistemic_status='VERIFIED'
       and orig.payload->>'owner_id'=v_shift.owner_id::text
       and orig.payload->>'original_work_id'=q.original_work_id
       and orig.payload->>'issue_number'=pg_catalog.split_part(v_source,'/issues/',2)
     where q.owner_id=v_shift.owner_id;
     if v_matches>1 then raise exception 'UNIFIED_UNIVERSE_ORIGINAL_AMBIGUOUS';end if;
     v_kind:=case when v_matches=1 then 'GENUINE_UNIVERSE_CAPABILITY_ORIGINAL'
       else 'SOURCE_REVIEW_NOT_YET_AN_EXECUTABLE_ORIGINAL' end;
     v_next:=case when v_matches=1 then
       'EXECUTE_ONLY_WITH_CURRENT_UNIVERSE_GOAL_AND_INDEPENDENT_FROZEN_PROOF'
       else 'QUALIFY_DISTINCT_OWNER_WORK_NO_FAKE_JOB' end;
    end if;
   end if;
  end if;
  v_items:=v_items||jsonb_build_array(jsonb_build_object(
   'source_step_index',v_step.step_index,'source_ref',v_source,
   'source_proof_sha256',v_source_proof,
   'independent_source_proof_verified',v_verified,
   'original_kind',v_kind,'original_work_id',v_work,
   'phase',coalesce(v_phase,'NOT_ADMITTED'),
   'next_governed_action',v_next,
   'provider_final_receipt_ref',case
    when v_kind='REAL_COMMIT_REFERENCE_TRIAGE_ORIGINAL' and v_phase='SETTLED'
    then (select 'supabase:riley_commit_reference_triage_originals_v1:'||c.final_receipt_id::text
     from reality_internal.riley_commit_reference_triage_originals_v1 c
     where c.shift_id=v_shift.shift_id and c.owner_id=v_shift.owner_id
       and c.source_ref=v_source and c.source_proof_sha256=v_step.proof_sha256
       and c.original_work_id=v_work and c.phase='SETTLED'
       and c.execution_origin='OWNER_DIRECTED_CHATGPT_GITHUB_ACTION'
       and c.provider_comment_id>0 and c.final_receipt_id is not null
       and c.production_changed=false) else null end,
   'capability_installation_authorized',false,
   'original_job_completed_by_graph',false,
   'provider_effect_claimed_by_graph',false));
 end loop;
 if v_count<>v_source_count then
  raise exception 'UNIFIED_SHIFT_SELECTED_SOURCE_COUNT_CHANGED';end if;
 return jsonb_build_object(
  'status','OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',
  'shift_id',v_shift.shift_id,'owner_id',v_shift.owner_id,
  'plan_fingerprint',v_shift.plan_fingerprint,
  'completion_bound',true,'selected_sources',v_count,
  'jobs',v_items,'execution_scope_from_owner_warrant_only',true,
  'new_job_created',false,'installation_authorized',false,
  'original_job_completed_by_graph',false,
  'production_changed',false);
end $function$
;
REVOKE ALL ON FUNCTION public.reality_read_owner_shift_execution_graph_v1(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_owner_shift_execution_graph_v1(uuid,uuid) TO service_role;
COMMIT;
