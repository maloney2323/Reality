-- Dormant rollback only. Preserve every receipt, observation and additive
-- relation; reverse active trigger/entry changes and restore prior routines.
BEGIN;
DO $check_rollback$ BEGIN
 IF EXISTS(SELECT FROM reality_internal.isolate_ppf_release_consent_v1 WHERE revoked_at IS NULL AND expires_at>clock_timestamp())
 OR EXISTS(SELECT FROM reality_internal.owner_routine_delegations_v1 WHERE enabled AND expires_at>clock_timestamp())
 OR EXISTS(SELECT FROM reality_internal.calendar_evidence_watch_v1 WHERE revoked_at IS NULL AND expires_at>clock_timestamp())
 OR EXISTS(SELECT FROM reality_internal.external_observation_source_scope_v1 WHERE revoked_at IS NULL AND expires_at>clock_timestamp())
 OR EXISTS(SELECT FROM reality_internal.external_outcome_source_allowance_v1 WHERE revoked_at IS NULL AND expires_at>clock_timestamp())
 OR EXISTS(SELECT FROM reality_internal.ppf_saved_work_fresh_approval_v1 WHERE revoked_at IS NULL AND expires_at>clock_timestamp())
 OR EXISTS(SELECT FROM reality_internal.isolate_external_outcome_verifier_v1 WHERE revoked_at IS NULL AND expires_at>clock_timestamp())
 THEN RAISE EXCEPTION 'PPF_FOUNDATION_SCOPE_NOT_PASSIVE'; END IF;
 IF EXISTS(SELECT FROM (VALUES
 ('public.reality_read_owner_capability_gap_feed_v1(uuid)',$replace_guard$
declare
  r reality_internal.market_research_receipts_v1%rowtype;
  market_item record;
  signal record;
  handoff record;
  work record;
  done record;
  a jsonb;
  item jsonb;
  active_items jsonb := '[]'::jsonb;
  settled_items jsonb := '[]'::jsonb;
  research_count integer := 0;
  observed_count integer := 0;
  tested_count integer := 0;
  queue_count integer := 0;
  verified_gap_count integer := 0;
begin
  if current_user <> 'service_role' or p_owner_id is null then
    raise exception 'GAP_FEED_OWNER_SERVICE_ROLE_REQUIRED';
  end if;
  select * into r
   from reality_internal.market_research_receipts_v1
   where owner_id=p_owner_id order by created_at desc,receipt_id desc limit 1;
  if found and r.report->>'version'='reality-market-intelligence-v1'
   and r.report->>'report_sha256'=r.report_sha256
   and r.report->>'installation_authorized'='false'
   and r.report->>'job_started'='false'
   and r.report->>'production_changed'='false'
   and pg_catalog.jsonb_typeof(r.report->'findings')='array'
   and pg_catalog.jsonb_array_length(r.report->'findings')=r.candidate_count
   and r.candidate_count between 1 and 4 then
   for market_item in
    select f.value as finding,a.assessment,a.assessment_sha256,a.assessed_at
    from pg_catalog.jsonb_array_elements(r.report->'findings') f(value)
    join reality_internal.market_finding_assessments_v1 a
     on a.owner_id=p_owner_id and a.receipt_id=r.receipt_id
      and a.finding_fingerprint=f.value->>'fingerprint'
      and a.report_sha256=r.report_sha256
      and a.source_commit_sha=r.source_commit_sha
    where f.value->>'status'='RESEARCH_HYPOTHESIS_NEEDS_INDEPENDENT_TEST'
      and f.value->>'sandbox_verified'='false'
      and f.value->>'installation_authorized'='false'
      and f.value->>'code_comparison'='SAMPLED_CODE_ONLY_NOT_PROVEN_ABSENT'
   loop
    a:=market_item.assessment;
    if a->>'status'<>'PREHOME_INSPECTED_NEEDS_INDEPENDENT_TEST'
     or a->>'system_gap_verified'<>'false'
     or a->>'independent_test_passed'<>'false'
     or a->>'code_install_authorized'<>'false'
     or a->>'execution_started'<>'false'
     or a->>'source_report_sha256'<>r.report_sha256
     or a->>'pinned_source_commit'<>r.source_commit_sha
     or market_item.assessment_sha256 <>
       pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(a::text,'UTF8')),'hex')
     or pg_catalog.jsonb_typeof(a->'pros')<>'array'
     or pg_catalog.jsonb_typeof(a->'cons')<>'array'
     or length(coalesce(market_item.finding->>'title',''))<8
     or (market_item.finding->>'fingerprint') !~ '^[a-f0-9]{64}$'
    then continue; end if;
    research_count:=research_count+1;
    item:=pg_catalog.jsonb_build_object(
      'key','research:'||(market_item.finding->>'fingerprint'),
      'kind','RESEARCH_OPPORTUNITY',
      'stage','INSPECTED_NEEDS_INDEPENDENT_GAP_TEST',
      'title',left(market_item.finding->>'title',180),
      'what_it_does',left(coalesce(a->>'what_it_does',''),1100),
      'potential_value',left(coalesce(a->>'potential_customer_value',''),700),
      'pros',a->'pros','cons',a->'cons',
      'risk',left(coalesce(a->>'risk',''),700),
      'next_proof',left(coalesce(a->>'next_verification',''),1100),
      'priority',case when a->>'priority'='FIRST_TO_VERIFY' then 2 else 5 end,
      'source_url',market_item.finding->'evidence_urls'->>0,
      'source_receipt',r.receipt_id,
      'source_sha256',r.report_sha256,
      'last_seen_at',market_item.assessed_at,
      'verified_missing_capability',false,
      'candidate_independently_tested',false,
      'owner_approval_needed',false,
      'installation_authorized',false,
      'executable_job',false);
    active_items:=active_items||pg_catalog.jsonb_build_array(item);
   end loop;
  end if;

  -- One source-backed CI failure audit is not the same as a missing
  -- capability. Never elevate provider-audit metadata into a repair job.
  for signal in
   select * from reality_internal.capability_discovery_audit_sightings_v1
   where owner_id=p_owner_id and kind='REPEATED_CI_FAILURE'
     and last_seen_at>pg_catalog.now()-interval '7 days'
     and fingerprint ~ '^[a-f0-9]{64}$'
     and evidence_url ~ '^https://github[.]com/maloney2323/Reality/actions/runs/[1-9][0-9]*$'
   order by last_seen_at desc limit 8
  loop
    observed_count:=observed_count+1;
    item:=pg_catalog.jsonb_build_object(
     'key','ci:'||signal.fingerprint,'kind','CI_FAILURE_INVESTIGATION',
     'stage','OBSERVED_PROVIDER_FAILURE_ROOT_CAUSE_UNKNOWN',
     'title','Investigate source-observed Reality CI failures',
     'what_it_does','Find and fix the underlying failure only if a current independent reproduction confirms it.',
     'potential_value','Could restore reliable verification and reduce repeated failed checks.',
     'pros',pg_catalog.jsonb_build_array(
       'Based on a recorded provider workflow observation',
       'Can be tested against fresh frozen CI runs'),
     'cons',pg_catalog.jsonb_build_array(
       'The original audit can become stale after a later passing run',
       'CI failure does not establish a missing capability'),
     'risk','Re-running or altering the wrong job can mask a legitimate acceptance failure.',
     'next_proof','Read latest provider runs, reproduce the failure, distinguish intentional red acceptance from an outstanding defect, and reconcile previously settled work.',
     'priority',3,'source_url',signal.evidence_url,
     'source_receipt',signal.fingerprint,
     'last_seen_at',signal.last_seen_at,
     'observation_count',signal.observation_count,
     'verified_missing_capability',false,
     'candidate_independently_tested',false,
     'owner_approval_needed',false,
     'installation_authorized',false,'executable_job',false);
    active_items:=active_items||pg_catalog.jsonb_build_array(item);
  end loop;

  -- Independent tests can verify a candidate *artifact*, while installation
  -- still needs a fresh active owner-work binding and explicit approval.
  for handoff in
   select h.*,release.verified_checks,release.provider_run_id,
    release.report as proof_report
   from reality_internal.verified_candidate_handoffs_v1 h
   join reality_internal.verified_capability_receipt_releases_v1 release
     on release.receipt_id=h.receipt_id
    and release.source_issue=h.source_issue
    and release.report->>'source_sha256'=h.candidate_sha256
    and release.report->>'status'='INDEPENDENT_SOURCE_CANDIDATE_PASSED'
    and release.report->>'installation_performed'='false'
    and release.report->>'production_changed'='false'
    and release.verified_checks between 1 and 500
   where h.owner_id=p_owner_id
    and h.phase='AWAITING_FRESH_OWNER_WORK_BINDING'
    and h.owner_install_authorized=false
    and h.original_job_completed=false and h.production_changed=false
    and h.candidate_sha256 ~ '^[a-f0-9]{64}$'
    and h.source_issue>0
    and not exists(
     select 1 from reality_internal.genuine_capability_queue_v1 q
     where q.owner_id=h.owner_id
      and q.original_work_id=h.historical_original_work_id
      and q.phase='SETTLED_ISOLATED')
   order by h.created_at desc limit 6
  loop
    tested_count:=tested_count+1;
    item:=pg_catalog.jsonb_build_object(
     'key','candidate:'||handoff.candidate_sha256,
     'kind','INDEPENDENTLY_TESTED_CANDIDATE',
     'stage','TESTED_AWAITING_FRESH_OWNER_WORK_BINDING',
     'title','Independently tested repair candidate · issue #'||handoff.source_issue,
     'what_it_does','An existing candidate passed '||handoff.verified_checks||
       ' independent source checks. Reality must attach it to a current owner-authorized job before considering installation.',
     'potential_value','May avoid regenerating a candidate for an equivalent verified failure; savings not measured.',
     'pros',pg_catalog.jsonb_build_array(
       'Independent verification result and source hash are preserved',
       'A tested artifact can be reviewed against a fresh original job'),
     'cons',pg_catalog.jsonb_build_array(
       'The previous job is historical, not permission to install now',
       'The current environment and matching failure still require new verification'),
     'risk','Historical tests cannot justify installation into a different job or environment.',
     'next_proof','Verify the current goal, fresh original work, provider status, artifact hash and frozen regression; then request exact owner approval.',
     'priority',1,'source_url',
        'https://github.com/maloney2323/Reality/issues/'||handoff.source_issue,
     'source_receipt',handoff.receipt_id,
     'source_sha256',handoff.candidate_sha256,
     'last_seen_at',handoff.created_at,
     'verified_test_count',handoff.verified_checks,
     'verified_missing_capability',false,
     'candidate_independently_tested',true,
     'owner_approval_needed',true,
     'installation_authorized',false,'executable_job',false);
    active_items:=active_items||pg_catalog.jsonb_build_array(item);
  end loop;

  -- Only genuine original-job queue entries can say "verified gap" when a
  -- matching independent frozen reproduction receipt is durably present.
  for work in
   select q.* from reality_internal.genuine_capability_queue_v1 q
   where q.owner_id=p_owner_id
    and q.phase in ('PENDING_FROZEN_REPRODUCTION',
     'LEASED_FOR_INDEPENDENT_REPRODUCTION',
     'FROZEN_REPRODUCED_AWAITING_CANDIDATE',
     'AWAITING_OWNER_APPROVAL','AWAITING_INSTALLATION_APPROVAL')
   order by q.updated_at desc limit 12
  loop
    queue_count:=queue_count+1;
    if work.verified_frozen_reproduction->>'status'='ORIGINAL_FROZEN_REPRODUCED_RED'
      and work.verified_frozen_reproduction->>'original_work_id'=work.original_work_id
      and work.verified_frozen_reproduction->>'frozen_sha256'=
       pg_catalog.replace(work.frozen_suite_ref,'github:frozen-regression:sha256:','')
    then verified_gap_count:=verified_gap_count+1;end if;
    item:=pg_catalog.jsonb_build_object(
     'key','queue:'||work.trigger_id,
     'kind','GOVERNED_ORIGINAL_JOB_GAP',
     'stage',work.phase,
     'title','Original job capability need · '||left(work.capability_id,90),
     'what_it_does','Existing governed repair worker is processing a source-backed original job.',
     'potential_value','Outcome and savings are not verified until the same job is settled.',
     'pros',pg_catalog.jsonb_build_array('Original work and goal IDs are preserved','Independent frozen tests gate new model generation'),
     'cons',pg_catalog.jsonb_build_array('A failed frozen test alone is not permission to install','Provider effects and original authorization must remain reconciled'),
     'risk','Installation without exact owner consent or after uncertain provider effects is prohibited.',
     'next_proof','Continue existing governed worker; require independently verified candidate and separate owner approval before isolated installation.',
     'priority',0,
     'source_url',case when work.source_ref ~ '^https://github[.]com/maloney2323/Reality/actions/runs/[1-9][0-9]*$'
        then work.source_ref else null end,
     'source_receipt',work.gap_event_id,
     'source_sha256',work.provider_failure_hash,
     'last_seen_at',work.updated_at,
     'verified_missing_capability',
       work.verified_frozen_reproduction->>'status'='ORIGINAL_FROZEN_REPRODUCED_RED'
       and work.verified_frozen_reproduction->>'original_work_id'=work.original_work_id
       and work.verified_frozen_reproduction->>'frozen_sha256'=
        pg_catalog.replace(work.frozen_suite_ref,'github:frozen-regression:sha256:',''),
     'candidate_independently_tested',work.qualification_receipt is not null,
     'owner_approval_needed',work.phase='AWAITING_OWNER_APPROVAL',
     'installation_authorized',false,'executable_job',false);
    active_items:=active_items||pg_catalog.jsonb_build_array(item);
  end loop;

  -- Verified historic installs appear in a separate completed section;
  -- they must never inflate the NEW gap or pending approval counts.
  for done in
   select q.trigger_id,q.original_work_id,q.capability_id,q.updated_at,
     a.installed_commit_sha,a.settlement_receipt,a.install_branch
   from reality_internal.genuine_capability_queue_v1 q
   join reality_internal.genuine_preview_install_approvals_v1 a
    on a.trigger_id=q.trigger_id and a.owner_id=q.owner_id
     and a.original_work_id=q.original_work_id
   where q.owner_id=p_owner_id and q.phase='SETTLED_ISOLATED'
     and a.installed_commit_sha ~ '^[a-f0-9]{40}$'
     and a.settlement_receipt->>'status'='SETTLED_ISOLATED'
     and a.settlement_receipt->>'original_work_id'=q.original_work_id
     and a.settlement_receipt->>'installed_commit_sha'=a.installed_commit_sha
     and a.settlement_receipt->>'independent_outcome_verified'='true'
     and a.settlement_receipt->>'original_job_completed'='true'
     and a.settlement_receipt->>'production_changed'='false'
   order by q.updated_at desc limit 12
  loop
    settled_items:=settled_items||pg_catalog.jsonb_build_array(
     pg_catalog.jsonb_build_object(
      'key','settled:'||done.trigger_id,
      'title','Previously completed · '||left(done.capability_id,90),
      'stage','SETTLED_ISOLATED','source_commit',done.installed_commit_sha,
      'source_url','https://github.com/maloney2323/Reality/commit/'||
       done.installed_commit_sha,
      'original_work_id',done.original_work_id,
      'verified_missing_capability',false,
      'historical_settlement_verified',true,
      'installation_authorized',false,'new_installation_authorized',false,
      'updated_at',done.updated_at));
  end loop;

  if pg_catalog.jsonb_array_length(active_items)>30 then
    raise exception 'GAP_FEED_BOUNDED_RESULT_REQUIRED';
  end if;
  return pg_catalog.jsonb_build_object(
   'ok',true,'status','OWNER_GAP_INTAKE_RECONCILED',
   'owner_id',p_owner_id,
   'items',active_items,
   'settled_history',settled_items,
   'counts',pg_catalog.jsonb_build_object(
     'current_candidates',pg_catalog.jsonb_array_length(active_items),
     'research_assessed',research_count,
     'provider_failures_to_investigate',observed_count,
     'independently_tested_candidates',tested_count,
     'governed_active_queue',queue_count,
     'verified_current_gaps',verified_gap_count,
     'historical_completed',pg_catalog.jsonb_array_length(settled_items)),
   'source_basis','PERSISTED_OWNER_EVIDENCE_NO_PROVIDER_LIVE_REFRESH',
   'read_only',true,'installation_authorized',false,
   'work_started',false,'production_changed',false);
end $replace_guard$),
 ('public.reality_claim_next_standing_capability_schedule_v1()',$replace_guard$
declare g reality_internal.owner_routine_delegations_v1%rowtype;
 feed jsonb; candidate jsonb; item jsonb; fp text;
 record_v reality_internal.owner_capability_employee_schedule_v1%rowtype;
begin
 if current_user<>'service_role'
 then raise exception 'CAPABILITY_CLAIM_SIGNED_SERVICE_REQUIRED';end if;
 for g in select * from reality_internal.owner_routine_delegations_v1
  where enabled=true and scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
   and expires_at>clock_timestamp()
   and (case when daily_date=current_date then daily_reserved else 0 end)
    <max_daily_inquiries
  order by last_reserved_at nulls first,updated_at
  for update skip locked
 loop
  feed:=public.reality_read_owner_capability_gap_feed_v1(g.owner_id);
  if feed->>'status'<>'OWNER_GAP_INTAKE_RECONCILED'
   or feed->>'ok'<>'true' or feed->>'owner_id'<>g.owner_id::text
   or feed->>'read_only'<>'true' or feed->>'production_changed'<>'false'
   or pg_catalog.jsonb_typeof(feed->'items')<>'array'
   or pg_catalog.jsonb_array_length(feed->'items')>20
  then continue;end if;
  candidate:=null;
  for item in
   select value from pg_catalog.jsonb_array_elements(feed->'items') value
   where value->>'executable_job'='false'
    and value->>'installation_authorized'='false'
    and value->>'verified_missing_capability'='false'
    and value->>'kind' in
     ('RESEARCH_OPPORTUNITY','INDEPENDENTLY_TESTED_CANDIDATE',
      'FROZEN_UNBOUND_SOURCE','VERIFIED_SOURCE_CANDIDATE')
   order by
    case when value->>'priority'~'^[0-9]{1,2}$'
     then (value->>'priority')::integer else 9 end,
    value->>'key'
  loop
   if length(item->>'key') not between 3 and 180 or
     length(item->>'title') not between 8 and 240 or
     (item->>'source_url') !~ '^https://'
   then continue;end if;
   fp:=pg_catalog.encode(pg_catalog.sha256(
      pg_catalog.convert_to(item::text,'UTF8')),'hex');
   if exists(select 1 from reality_internal.owner_capability_employee_schedule_v1 t
    where t.owner_id=g.owner_id and t.capability_key=item->>'key'
     and t.evidence_fingerprint=fp) then continue;end if;
   candidate:=item;
   exit;
  end loop;
  if candidate is null then continue;end if;
  insert into reality_internal.owner_capability_employee_schedule_v1(
   owner_id,capability_key,evidence_fingerprint,source_title,
   source_url,source_last_seen_at,priority,capability_kind)
  values(g.owner_id,candidate->>'key',fp,candidate->>'title',
    candidate->>'source_url',
    case when (candidate->>'last_seen_at')~'^20[0-9]{2}-'
     then (candidate->>'last_seen_at')::timestamptz else null end,
    case when (candidate->>'priority')~'^[0-9]{1,2}$'
      then least((candidate->>'priority')::integer,10) else 9 end,
    candidate->>'kind')
  on conflict do nothing returning * into record_v;
  if not found then continue;end if;
  update reality_internal.owner_routine_delegations_v1
   set daily_reserved=case when daily_date=current_date
      then daily_reserved+1 else 1 end,
    daily_date=current_date,last_reserved_at=clock_timestamp(),
    updated_at=clock_timestamp()
   where owner_id=g.owner_id;
  return pg_catalog.jsonb_build_object(
   'status','STANDING_CAPABILITY_ROLE_TRIAGE_CLAIMED',
   'owner_id',g.owner_id,'claim_id',record_v.claim_id,
   'capability_key',record_v.capability_key,
   'evidence_fingerprint',record_v.evidence_fingerprint,
   'source_title',record_v.source_title,'source_url',record_v.source_url,
   'source_last_seen_at',record_v.source_last_seen_at,
   'capability_kind',record_v.capability_kind,
   'priority',record_v.priority,
   'source_observation',candidate,'scope',g.scope,
   'model_triage_authorized',true,
   'execution_authorized',false,'new_original_jobs_created',0,
   'installation_authorized',false,'production_changed',false);
 end loop;
 return pg_catalog.jsonb_build_object(
  'status','NO_NEW_STANDING_CAPABILITY_REQUIRING_ROLE_TRIAGE',
  'model_triage_authorized',false,'new_original_jobs_created',0,
  'execution_authorized',false,'installation_authorized',false,
  'production_changed',false);
end $replace_guard$),
 ('public.reality_record_owner_capability_role_schedule_v1(uuid,uuid,text,text,text,text,text,text,text,text,text,integer,integer,text)',$replace_guard$
declare r reality_internal.owner_capability_employee_schedule_v1%rowtype;
 g reality_internal.owner_routine_delegations_v1%rowtype;
 current_item jsonb; current_feed jsonb; latest_fp text;
begin
 if current_user<>'service_role' or p_owner_id is null or p_claim_id is null
 then raise exception 'CAPABILITY_ROLE_RECORD_OWNER_REQUIRED';end if;
 if p_evidence_fingerprint !~ '^[a-f0-9]{64}$' or
    p_function_id !~ '^[a-z][a-z0-9_]{2,95}$' or
    p_reviewer_function_id !~ '^[a-z][a-z0-9_]{2,95}$' or
    p_function_id=p_reviewer_function_id or
    length(trim(coalesce(p_employee,''))) not between 2 and 100 or
    length(trim(coalesce(p_reviewer,''))) not between 2 and 100 or
    p_employee=p_reviewer or
    length(trim(coalesce(p_rationale,''))) not between 20 and 1000 or
    length(trim(coalesce(p_scope,''))) not between 20 and 1500 or
    length(trim(coalesce(p_test_requirement,''))) not between 20 and 1600 or
    length(trim(coalesce(p_limitations,''))) not between 15 and 1200 or
    p_estimate_low not between 15 and 1440 or
    p_estimate_high not between 15 and 2880 or
    p_estimate_low>p_estimate_high or
    p_model_response_id !~ '^resp_[A-Za-z0-9_-]{4,160}$'
 then raise exception 'CAPABILITY_ROLE_PROPOSAL_INVALID';end if;
 select * into g from reality_internal.owner_routine_delegations_v1
  where owner_id=p_owner_id and enabled=true
   and scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
   and expires_at>clock_timestamp();
 if not found then raise exception 'CAPABILITY_STANDING_OWNER_GRANT_REVOKED';end if;
 select * into r from reality_internal.owner_capability_employee_schedule_v1
  where owner_id=p_owner_id and claim_id=p_claim_id
   and evidence_fingerprint=p_evidence_fingerprint
   and phase='CLAIMED_FOR_ROLE_TRIAGE' for update;
 if not found then raise exception 'CAPABILITY_ROLE_LEASE_STALE_OR_REPLAYED';end if;
 current_feed:=public.reality_read_owner_capability_gap_feed_v1(p_owner_id);
 select value into current_item from pg_catalog.jsonb_array_elements(
  current_feed->'items') value
 where value->>'key'=r.capability_key
 limit 1;
 if current_item is null or
  current_item->>'executable_job'<>'false' or
  current_item->>'installation_authorized'<>'false' or
  current_item->>'verified_missing_capability'<>'false'
 then raise exception 'CAPABILITY_ROLE_SOURCE_CHANGED_OR_QUALIFIED_ELSEWHERE';end if;
 latest_fp:=pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to(current_item::text,'UTF8')),'hex');
 if latest_fp<>r.evidence_fingerprint
 then raise exception 'CAPABILITY_ROLE_EVIDENCE_DRIFT_NO_REPLAY';end if;
 update reality_internal.owner_capability_employee_schedule_v1
  set phase='INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF',
  assigned_employee=p_employee,assigned_function_id=p_function_id,
  independent_reviewer=p_reviewer,reviewer_function_id=p_reviewer_function_id,
  role_rationale=trim(p_rationale),investigation_scope=trim(p_scope),
  independent_test_requirement=trim(p_test_requirement),
  evidence_limitations=trim(p_limitations),
  provisional_minutes_low=p_estimate_low,
  provisional_minutes_high=p_estimate_high,
  model_response_id=p_model_response_id,
  planned_inquiry_at=clock_timestamp(),recorded_at=clock_timestamp()
 where owner_id=p_owner_id and claim_id=p_claim_id
  and phase='CLAIMED_FOR_ROLE_TRIAGE'
 returning * into r;
 if not found then raise exception 'CAPABILITY_ROLE_RECORD_REPLAY';end if;
 return pg_catalog.jsonb_build_object(
  'status','EMPLOYEE_CAPABILITY_INVESTIGATION_SCHEDULED',
  'owner_id',r.owner_id,'claim_id',r.claim_id,
  'capability_key',r.capability_key,
  'evidence_fingerprint',r.evidence_fingerprint,
  'assigned_employee',r.assigned_employee,
  'assigned_function_id',r.assigned_function_id,
  'independent_reviewer',r.independent_reviewer,
  'reviewer_function_id',r.reviewer_function_id,
  'planned_inquiry_at',r.planned_inquiry_at,
  'estimate_minutes_low',r.provisional_minutes_low,
  'estimate_minutes_high',r.provisional_minutes_high,
  'estimated_only_not_measured',true,
  'independent_current_gap_proven',false,
  'existing_governed_worker_required',true,
  'execution_authorized',false,'new_original_jobs_created',0,
  'installation_authorized',false,'production_changed',false);
end $replace_guard$),
 ('public.reality_block_owner_capability_role_schedule_v1(uuid,uuid)',$replace_guard$
begin
 if current_user<>'service_role' or p_owner_id is null or p_claim_id is null
 then raise exception 'CAPABILITY_ROLE_BLOCK_SERVICE_OWNER_REQUIRED';end if;
 update reality_internal.owner_capability_employee_schedule_v1
 set phase='BLOCKED_UNVERIFIED',recorded_at=clock_timestamp()
 where owner_id=p_owner_id and claim_id=p_claim_id and phase='CLAIMED_FOR_ROLE_TRIAGE';
 return pg_catalog.jsonb_build_object('status','CAPABILITY_ROLE_CLAIM_FENCED_NO_REPLAY',
  'original_job_admitted',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false);
end $replace_guard$),
 ('public.reality_read_owner_capability_employee_schedule_v1(uuid)',$replace_guard$
declare result jsonb;
begin
 if current_user<>'service_role' or p_owner_id is null
 then raise exception 'CAPABILITY_SCHEDULE_OWNER_SERVICE_REQUIRED';end if;
 select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
   'capability_key',t.capability_key,'evidence_fingerprint',t.evidence_fingerprint,
   'phase',t.phase,'employee',t.assigned_employee,
   'function_id',t.assigned_function_id,
   'reviewer',t.independent_reviewer,
   'reviewer_function_id',t.reviewer_function_id,
   'planned_inquiry_at',t.planned_inquiry_at,
   'assigned_at',t.recorded_at,
   'scope',t.investigation_scope,
   'independent_test_requirement',t.independent_test_requirement,
   'source_limitations',t.evidence_limitations,
   'estimate_minutes_low',t.provisional_minutes_low,
   'estimate_minutes_high',t.provisional_minutes_high,
   'estimate_is_model_provisional_only',true,
   'independent_current_gap_proven',(
    q.trigger_id is not null
    and q.verified_frozen_reproduction->>'status'='ORIGINAL_FROZEN_REPRODUCED_RED'
    and q.verified_frozen_reproduction->>'original_work_id'=q.original_work_id
   ),
   'existing_original_work_id',case when q.trigger_id is not null
    and q.verified_frozen_reproduction->>'status'='ORIGINAL_FROZEN_REPRODUCED_RED'
    and q.verified_frozen_reproduction->>'original_work_id'=q.original_work_id
     then q.original_work_id else null end,
   'existing_governance_phase',q.phase,
   'execution_authorized_by_schedule',false,
   'original_job_created_by_schedule',false,
   'installation_authorized',false
  ) order by t.priority,t.claimed_at),'[]'::jsonb)
 into result
 from (select t.* from reality_internal.owner_capability_employee_schedule_v1 t
  where t.owner_id=p_owner_id order by t.priority,t.claimed_at limit 50) t
 left join reality_internal.genuine_capability_queue_v1 q
  on t.capability_key='queue:'||q.trigger_id::text
   and q.owner_id=t.owner_id;
 return pg_catalog.jsonb_build_object(
  'status','OWNER_CAPABILITY_EMPLOYEE_SCHEDULE_READ_ONLY',
  'owner_id',p_owner_id,'owner_scope_verified',true,'read_only',true,
  'items',result,'count',pg_catalog.jsonb_array_length(result),
  'new_original_jobs_created',0,'execution_authorized_by_schedule',false,
  'installation_authorized',false,'production_changed',false);
end $replace_guard$),
 ('public.reality_claim_next_scheduled_capability_inquiry_v1()',$replace_guard$
declare g reality_internal.owner_routine_delegations_v1%rowtype;
 t reality_internal.owner_capability_employee_schedule_v1%rowtype;
 feed jsonb;found_item jsonb;fp text;
begin
 if current_user<>'service_role'
 then raise exception 'SCHEDULED_CAPABILITY_INQUIRY_SERVICE_WORKER_REQUIRED';end if;
 for g in select * from reality_internal.owner_routine_delegations_v1
  where enabled=true and expires_at>clock_timestamp()
  and scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  and (case when daily_date=current_date then daily_reserved else 0 end)
   <max_daily_inquiries
  order by last_reserved_at nulls first,updated_at
  for update skip locked
 loop
  select * into t from reality_internal.owner_capability_employee_schedule_v1
  where owner_id=g.owner_id and exact_event_id is null
   and phase='INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF'
   and planned_inquiry_at<=clock_timestamp()
   and assigned_employee is not null and independent_reviewer is not null
   and assigned_employee<>independent_reviewer
   and model_response_id ~ '^resp_[A-Za-z0-9_-]{4,160}$'
   and source_url ~ '^https://'
  order by priority,planned_inquiry_at,claimed_at
  limit 1 for update skip locked;
  if not found then continue;end if;
  feed:=public.reality_read_owner_capability_gap_feed_v1(g.owner_id);
  if feed->>'status'<>'OWNER_GAP_INTAKE_RECONCILED' or
    feed->>'owner_id'<>g.owner_id::text or
    feed->>'ok'<>'true' or feed->>'read_only'<>'true' or
    feed->>'production_changed'<>'false'
  then raise exception 'SCHEDULED_CAPABILITY_CURRENT_FEED_PROOF_UNAVAILABLE';end if;
  select value into found_item from pg_catalog.jsonb_array_elements(feed->'items') value
  where value->>'key'=t.capability_key limit 1;
  if not found or found_item->>'executable_job'<>'false'
    or found_item->>'verified_missing_capability'<>'false'
    or found_item->>'installation_authorized'<>'false'
    or found_item->>'source_url'<>t.source_url
  then
   update reality_internal.owner_capability_employee_schedule_v1
   set phase='INQUIRY_BLOCKED_NEEDS_PROVIDER_PROOF',
    inquiry_block_reason='SOURCE_EPOCH_OR_CURRENT_PROOF_UNVERIFIED',
    inquiry_recorded_at=clock_timestamp()
   where claim_id=t.claim_id and exact_event_id is null;
   continue;
  end if;
  fp:=pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to(found_item::text,'UTF8')),'hex');
  if fp<>t.evidence_fingerprint then
   update reality_internal.owner_capability_employee_schedule_v1
   set phase='INQUIRY_BLOCKED_NEEDS_PROVIDER_PROOF',
    inquiry_block_reason='SOURCE_EPOCH_OR_CURRENT_PROOF_UNVERIFIED',
    inquiry_recorded_at=clock_timestamp()
   where claim_id=t.claim_id and exact_event_id is null;
   continue;
  end if;
  update reality_internal.owner_capability_employee_schedule_v1
  set phase='INQUIRY_CLAIMED',inquiry_lease_id=gen_random_uuid(),
   inquiry_claimed_at=clock_timestamp()
  where claim_id=t.claim_id and exact_event_id is null
   and phase='INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF'
  returning * into t;
  if not found then continue;end if;
  update reality_internal.owner_routine_delegations_v1
  set daily_reserved=case when daily_date=current_date then daily_reserved+1 else 1 end,
   daily_date=current_date,last_reserved_at=clock_timestamp(),
   updated_at=clock_timestamp()
  where owner_id=g.owner_id;
  return pg_catalog.jsonb_build_object(
   'status','OWNER_SCHEDULED_CAPABILITY_INQUIRY_LEASED',
   'owner_id',t.owner_id,'claim_id',t.claim_id,'inquiry_lease_id',t.inquiry_lease_id,
   'capability_key',t.capability_key,'evidence_fingerprint',t.evidence_fingerprint,
   'source_url',t.source_url,'source_last_seen_at',t.source_last_seen_at,
   'source_title',t.source_title,'source_kind',t.capability_kind,
   'assigned_employee',t.assigned_employee,
   'independent_reviewer',t.independent_reviewer,
   'investigation_scope',t.investigation_scope,
   'independent_test_requirement',t.independent_test_requirement,
   'source_observation',found_item,
   'scope',g.scope,'model_inquiry_authorized',true,
   'original_job_created',false,'verified_current_gap',false,
   'execution_authorized',false,'installation_authorized',false,
   'production_changed',false);
 end loop;
 return pg_catalog.jsonb_build_object(
  'status','NO_STANDING_SCHEDULED_CAPABILITY_INQUIRY_DUE',
  'model_inquiry_authorized',false,'original_job_created',false,
  'verified_current_gap',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false);
end $replace_guard$),
 ('public.reality_record_scheduled_capability_inquiry_v1(uuid,uuid,uuid,text,text,text,text,text,text,text,text)',$replace_guard$
 select reality_internal.record_scheduled_capability_inquiry_shared_v1(
  p_owner_id,p_claim_id,p_inquiry_lease_id,p_capability_key,p_evidence_fingerprint,
  p_inquiry_model_response_id,p_source_kind,p_source_proof_sha256,
  p_question,p_findings,p_next_evidence_action,false);
$replace_guard$),
 ('public.reality_block_scheduled_capability_inquiry_v1(uuid,uuid,uuid,text)',$replace_guard$
begin
 if current_user<>'service_role' or p_owner_id is null or
  p_claim_id is null or p_inquiry_lease_id is null or
  p_reason not in ('SOURCE_PROVIDER_UNAVAILABLE',
   'MODEL_OR_REVIEW_PROOF_UNAVAILABLE','SIGNED_WORKER_INQUIRY_TIMED_OUT')
 then raise exception 'CAPABILITY_INQUIRY_FAILURE_OWNER_SCOPE_REQUIRED';end if;
 update reality_internal.owner_capability_employee_schedule_v1
 set phase='INQUIRY_BLOCKED_NEEDS_PROVIDER_PROOF',
  inquiry_block_reason=p_reason,
  inquiry_recorded_at=clock_timestamp()
 where owner_id=p_owner_id and claim_id=p_claim_id
  and inquiry_lease_id=p_inquiry_lease_id and exact_event_id is null
  and phase='INQUIRY_CLAIMED';
 return pg_catalog.jsonb_build_object(
  'status','OWNER_SCHEDULED_CAPABILITY_INQUIRY_BLOCKED',
  'original_job_created',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false);
end $replace_guard$),
 ('reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)',$replace_guard$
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
END $replace_guard$),
 ('reality_internal.read_external_outcome_verification_target_v1(uuid,uuid,text)',$replace_guard$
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
$replace_guard$),
 ('reality_internal.record_independent_external_outcome_v1(uuid,uuid,jsonb)',$replace_guard$
DECLARE
 a reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 o jsonb; v jsonb; saved jsonb; checked timestamptz; actual timestamptz; claim_sha text;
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
 BEGIN
  checked:=(p_proof->>'verified_at')::timestamptz;
  IF p_proof?'actual_event_at' THEN
   IF p_proof->>'source_system' IS DISTINCT FROM 'github-actions'
    OR coalesce(p_proof->>'actual_event_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$' THEN RETURN NULL; END IF;
   actual:=(p_proof->>'actual_event_at')::timestamptz;
   IF actual>checked THEN RETURN NULL; END IF;
  END IF;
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
  'receipt_sha256','sha256:'||encode(sha256(convert_to((jsonb_build_array(p_event,a.evidence_receipt_sha256,
    claim_sha,p_proof->>'source_system',p_proof->>'source_ref',p_proof->>'source_receipt_sha256',
    p_proof->>'outcome_check',checked)||
    CASE WHEN actual IS NULL THEN '[]'::jsonb ELSE jsonb_build_array(actual) END)::text,'UTF8')),'hex'),
  'source_system',p_proof->>'source_system','source_receipt_sha256',p_proof->>'source_receipt_sha256',
  'target_observation_id',p_event,'target_receipt_sha256',a.evidence_receipt_sha256,
  'disposition',CASE WHEN p_proof->>'outcome_check'='MATCH' THEN 'CONFIRMED' ELSE 'DISPROVEN' END,
  'read_only',true,'target_claim_sha256',claim_sha,'verified_at',checked,
  'execution_authorized',false,'source_read_authorized',true,'schema','reality-independent-external-outcome-readback-v1')||
   CASE WHEN actual IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('actual_event_at',actual) END;
 INSERT INTO reality_internal.external_universe_verified_readback_v1(target_event_id,external_observation,verifier_readback)
 VALUES(p_event,o,v||jsonb_build_object('verification_id',pg_catalog.gen_random_uuid())) ON CONFLICT DO NOTHING;
 SELECT verifier_readback INTO saved FROM reality_internal.external_universe_verified_readback_v1
 WHERE target_event_id=p_event AND external_observation=o;
 -- Retry can recover the same receipt, never overwrite or revive it.
 IF (saved-'verification_id') IS DISTINCT FROM v THEN RETURN NULL; END IF;
 RETURN saved;
END $replace_guard$),
 ('reality_internal.read_exact_external_outcome_allowance_v1(uuid,uuid,text)',$replace_guard$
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
   AND g.source_ref<>target->>'target_source_ref' AND g.revalidation_of_receipt_sha256 IS NULL AND g.revoked_at IS NULL AND g.expires_at>clock_timestamp()
   AND (exact_ref IS NULL OR (g.source_system='github-actions' AND g.source_ref=exact_ref))
  LIMIT 2 FOR SHARE OF g NOWAIT) a;
 RETURN matched;
END $replace_guard$),
 ('reality_internal.read_external_outcome_verifier_replay_v1(uuid,uuid,text,jsonb)',$replace_guard$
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
 IF EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 c
  WHERE c.target_event_id=p_event AND c.prior_verifier_receipt_sha256=v->>'receipt_sha256') THEN
  RETURN shape||jsonb_build_object('status','EXTERNAL_OUTCOME_VERDICT_SUPERSEDED');
 END IF;
 RETURN shape||jsonb_build_object('status','EXTERNAL_OUTCOME_PREVIOUSLY_VERIFIED',
  'receipt_sha256',v->>'receipt_sha256','verification_id',v->>'verification_id');
END $replace_guard$),
 ('reality_internal.record_external_outcome_under_allowance_v1(uuid,uuid,jsonb,jsonb)',$replace_guard$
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
END $replace_guard$),
 ('public.reality_set_saved_chat_verified_experience_scope_v1(uuid,uuid,uuid,uuid,text,uuid,text,text,uuid,text)',$replace_guard$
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
     AND r.verifier_readback->>'standing'='CURRENT_VERIFIED'
     AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 c
      WHERE c.target_event_id=r.target_event_id) FOR SHARE OF r;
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
END $replace_guard$),
 ('public.reality_read_saved_chat_verified_experience_choices_v1(uuid,uuid,uuid,uuid)',$replace_guard$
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
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 c WHERE c.target_event_id=v.target_event_id)
   AND (l.target_event_id IS NULL OR (l.approval_id IS NOT NULL AND l.revoked_at IS NULL
    AND l.valid_until>clock_timestamp() AND l.approval_source_scope_id=w.scope_id
    AND l.approval_source_scope_revision=w.scope_revision AND l.approval_grant_activated_at=g.activated_at
    AND l.approval_verifier_receipt_sha256=v.verifier_readback->>'receipt_sha256'))
  ORDER BY v.recorded_at DESC,e.event_id LIMIT 5
 ) c;
 RETURN jsonb_build_object('status','EXACT_CHAT_VERIFIED_EXPERIENCE_CHOICES',
  'owner_id',p_owner,'chat_source_id',p_source,'source_head_sha256',head,'choices',choices,
  'provider_read_authorized',false,'execution_authorized',false);
END $replace_guard$),
 ('reality_internal.read_ppf_verified_experiences_v1(uuid,timestamptz,uuid,text,uuid,text,text)',$replace_guard$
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
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at))
    ||coalesce((SELECT jsonb_build_object('forecastComparison',m.comparison)
        FROM reality_internal.read_ppf_forecast_experience_v1(e.owner_id,e.event_id,
         v.verifier_readback->>'receipt_sha256',p_known_before) m(comparison)
        WHERE m.comparison IS NOT NULL),'{}'::jsonb) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
    AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 c
     WHERE c.target_event_id=v.target_event_id AND c.known_at<=p_known_before)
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
$replace_guard$),
 ('reality_internal.read_ppf_verified_experiences_v1(uuid,timestamptz,uuid,text,uuid,text)',$replace_guard$
 SELECT reality_internal.read_ppf_verified_experiences_v1(
  p_owner,p_known_before,p_channel,p_revision,p_chat_source,p_chat_head,NULL::text)
$replace_guard$),
 ('reality_internal.external_universe_inquiry_v1(text,jsonb)',$replace_guard$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 offer jsonb; proposed_forecast jsonb; saved_forecast jsonb; decision_before timestamptz;
 forecast_from timestamptz; forecast_by timestamptz;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
 corrected_prior jsonb;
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
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_universe_verdict_reconsideration_v1 pending
     WHERE pending.decision_event_id=h.event_id)
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- A newer correction advisory is not the original inquiry and not a new observation.
 -- Reuse it under the same live evidence scope only, after it actually existed.
 SELECT jsonb_build_object('owner_id',e.owner_id,'source_ref',e.source_ref,
  'read_only',true,'execution_authorized',false,'independently_verified',false,
  'anchor_receipt_sha256',e.evidence_receipt_sha256,
  'decision_receipt_sha256',pnd.receipt->>'decision_receipt_sha256',
  'known_at',pnd.receipt->>'recorded_at','findings',pnd.receipt#>'{decision,findings}',
  'correction_verifier_receipt_sha256',c.receipt_sha256)
 INTO corrected_prior
 FROM reality_internal.external_universe_verdict_reconsideration_v1 pnd
 JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=pnd.decision_event_id
 JOIN reality_internal.external_outcome_verdict_correction_v1 c ON c.correction_id=pnd.correction_id
 JOIN reality_internal.external_outcome_source_allowance_v1 a ON a.source_grant_id=c.source_grant_id
 JOIN reality_internal.external_universe_verified_readback_v1 root ON root.target_event_id=c.target_event_id
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
  e.event_id,e.owner_id,e.evidence_receipt_sha256) previous_scope ON true
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
  c.target_event_id,c.owner_id,c.proof->>'target_receipt_sha256') target_scope ON true
 WHERE e.owner_id=anchor.owner_id AND c.owner_id=anchor.owner_id
   AND e.source_ref=anchor.source_ref AND e.source_provider=anchor.source_provider
   AND pnd.source_scope_id=w.scope_id AND previous_scope.scope_id=w.scope_id AND target_scope.scope_id=w.scope_id
   AND pnd.source_scope_revision=w.scope_revision AND previous_scope.scope_revision=w.scope_revision
   AND target_scope.scope_revision=w.scope_revision
   AND pnd.grant_activated_at=w.grant_activated_at AND previous_scope.grant_activated_at=w.grant_activated_at
   AND target_scope.grant_activated_at=w.grant_activated_at
   AND e.known_at<anchor.known_at AND (pnd.receipt->>'recorded_at')::timestamptz<anchor.known_at
   AND pnd.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
   AND a.revoked_at IS NULL AND least(a.expires_at,previous_scope.expires_at,target_scope.expires_at)>clock_timestamp()
   AND root.verifier_readback->>'standing'='CURRENT_VERIFIED'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 c2
     WHERE c2.target_event_id=c.target_event_id AND c2.prior_verifier_receipt_sha256=c.receipt_sha256)
   AND CASE WHEN jsonb_typeof(pnd.receipt#>'{decision,findings}')='array'
        THEN jsonb_array_length(pnd.receipt#>'{decision,findings}') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (pnd.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1 FOR SHARE OF a,root;
 IF corrected_prior IS NOT NULL AND (prior IS NULL OR
   (corrected_prior->>'known_at')::timestamptz>(prior->>'known_at')::timestamptz)
 THEN prior:=corrected_prior; END IF;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 offer:=reality_internal.read_ppf_inquiry_forecast_offer_v1(anchor.owner_id,id,anchor.evidence_receipt_sha256);
 fingerprint:='sha256:'||encode(sha256(convert_to(
  (jsonb_build_array(snapshot,prior,listed_option,experiences)||
    CASE WHEN offer IS NULL THEN '[]'::jsonb ELSE jsonb_build_array(offer) END)::text,'UTF8')),'hex');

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
   ||CASE WHEN offer IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('forecast_offer',offer) END
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 -- Historical evidence stays readable as-of, but don't publish new advice
 -- relying on a verdict superseded while this claim was in flight.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(experiences) r(item)
  JOIN reality_internal.external_outcome_verdict_correction_v1 c
   ON c.prior_verifier_receipt_sha256=r.item#>>'{verification,receipt_sha256}'
  WHERE c.owner_id=anchor.owner_id) THEN RETURN NULL; END IF;
 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to((jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)||
    CASE WHEN p?'forecast_proposal' THEN jsonb_build_array(p->'forecast_proposal') ELSE '[]'::jsonb END)::text,'UTF8')),'hex');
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
 -- The proposal is separate from the advisory and cannot change its authority.
 IF p?'forecast_proposal' THEN
  proposed_forecast:=p->'forecast_proposal';
  IF offer IS NULL OR jsonb_typeof(proposed_forecast) IS DISTINCT FROM 'object'
   OR octet_length(proposed_forecast::text)>4096
   OR (proposed_forecast-ARRAY['offer_ref','success_probability','expected_from','expected_by','decision_before',
      'decision_value','rationale','causal_assumptions','reconsider_when'])<>'{}'::jsonb
   OR proposed_forecast->>'offer_ref' IS DISTINCT FROM offer->>'offer_ref'
   OR jsonb_typeof(proposed_forecast->'success_probability') IS DISTINCT FROM 'number'
   OR jsonb_typeof(proposed_forecast->'decision_value') IS DISTINCT FROM 'string'
   OR length(btrim(proposed_forecast->>'decision_value')) NOT BETWEEN 1 AND 280
   OR NOT (coalesce(decision->'evidence_ids','[]'::jsonb)?'evidence_1')
   OR EXISTS(SELECT 1 FROM unnest(ARRAY['expected_from','expected_by','decision_before']) AS k
      WHERE coalesce(proposed_forecast->>k,'') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$')
  THEN RETURN NULL; END IF;
  BEGIN
   decision_before:=(proposed_forecast->>'decision_before')::timestamptz;
   forecast_from:=(proposed_forecast->>'expected_from')::timestamptz;
   forecast_by:=(proposed_forecast->>'expected_by')::timestamptz;
  EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
  IF decision_before<=clock_timestamp() OR decision_before>forecast_from OR forecast_by>(offer->>'available_until')::timestamptz
  THEN RETURN NULL; END IF;
  saved_forecast:=reality_internal.record_ppf_exact_forecast_v1(review.claim_id,NULL,anchor.owner_id,id,
   anchor.evidence_receipt_sha256,forecast_from,forecast_by,(proposed_forecast->>'success_probability')::numeric,
   (proposed_forecast-ARRAY['offer_ref','success_probability','expected_from','expected_by'])||
   jsonb_build_object('advisory_receipt_sha256',receipt,'snapshot_sha256',fingerprint));
  IF saved_forecast IS NULL THEN RETURN NULL; END IF;
  common:=common||jsonb_build_object('forecast_id',saved_forecast->'forecast_id');
 END IF;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common,
  basis_verifier_receipts=reality_internal.ppf_inquiry_basis_verifier_receipts_v1(experiences,prior)
 WHERE event_id=id;
 RETURN common;
END $replace_guard$),
 ('public.reality_isolate_external_universe_delivery_v1(text,uuid,uuid,text,text,jsonb)',$replace_guard$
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
  IF p_payload->>'kind'='VERIFIED_VERDICT_CORRECTION' THEN
   RETURN reality_internal.external_universe_verdict_wake_v1(p_owner,p_channel,scope.channel_revision,p_phase,p_payload);
  END IF;
  requested_event:=(p_payload->>'event_id')::uuid;
  IF EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 o
    JOIN reality_internal.calendar_evidence_wake_v1 w ON w.wake_sha256=o.intake_wake_sha256
    WHERE o.event_id=requested_event AND o.owner_id=p_owner AND w.channel_id=scope.channel_id
     AND w.envelope->>'channel_revision'=scope.channel_revision) THEN
   RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload);
  END IF;
 END IF;
 RETURN NULL;
END $replace_guard$),
 ('public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb)',$replace_guard$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
 scope_rev text; returned jsonb; hold_basis jsonb; sealed_hold jsonb;
 consent reality_internal.isolate_ppf_release_consent_v1%ROWTYPE;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record','dispatch','ack','ppf_experience','ppf_reconsideration',
    'forecast_recheck_ready','adaptive_admit','adaptive_target','adaptive_allowance','adaptive_replay','adaptive_record','adaptive_unresolved','adaptive_followup')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF starts_with(p_phase,'adaptive_') THEN
  RETURN reality_internal.isolate_adaptive_verifier_check_v1(
   binding.source_grant_id,p_owner,p_target,p_receipt,p_phase,p_payload);
 END IF;
 IF p_phase NOT IN ('dispatch','ack') AND EXISTS(
   SELECT 1 FROM reality_internal.external_verifier_recheck_judgment_v1 j WHERE j.check_source_grant_id=binding.source_grant_id
 ) THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.external_outcome_source_allowance_v1 g
  WHERE g.source_grant_id=binding.source_grant_id AND g.revalidation_of_receipt_sha256 IS NOT NULL)
 THEN RETURN reality_internal.isolate_verifier_correction_v1(
  binding.source_grant_id,p_owner,p_target,p_receipt,p_phase,p_payload); END IF;
 IF p_phase IN ('dispatch','ack') THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
 ELSIF p_phase='forecast_recheck_ready' AND a->>'source_system'='github-actions'
  AND p_payload=jsonb_build_object('receipt_sha256',p_payload->>'receipt_sha256')
  AND coalesce(p_payload->>'receipt_sha256','')~'^sha256:[a-f0-9]{64}$' THEN
  RETURN reality_internal.read_ppf_forecast_recheck_delivery_v1(p_owner,p_target,p_payload->>'receipt_sha256');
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
END $replace_guard$),
 ('public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb)',$replace_guard$
DECLARE sought_event uuid; correction boolean; bound record; recheck boolean; ready jsonb;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record','recheck_ready','recheck_claim','recheck_read','recheck_record','recheck_check_ready','standing_recover')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR coalesce(p_payload->>'kind','') NOT IN ('EXTERNAL_BUSINESS_OBSERVATION','VERIFIED_VERDICT_CORRECTION','VERIFIER_RECHECK_CANDIDATE')
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 correction:=p_payload->>'kind'='VERIFIED_VERDICT_CORRECTION';
 recheck:=p_payload->>'kind'='VERIFIER_RECHECK_CANDIDATE';
 IF (p_phase='recheck_ready' AND p_payload->>'kind'<>'EXTERNAL_BUSINESS_OBSERVATION')
  OR ((p_phase IN ('recheck_claim','recheck_read','recheck_record','recheck_check_ready')) IS DISTINCT FROM recheck)
  OR (recheck AND (coalesce(p_payload->>'verdict_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$'
   OR (p_payload - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256','verdict_receipt_sha256',
     'lease_id','result'])<>'{}'::jsonb
   OR (p_phase='recheck_claim' AND (p_payload?'lease_id' OR p_payload?'result'))
   OR (p_phase IN ('recheck_read','recheck_record') AND coalesce(p_payload->>'lease_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$')
   OR (p_phase='recheck_read' AND p_payload?'result')))
 THEN RETURN NULL; END IF;
 IF correction AND coalesce(p_payload->>'affected_event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(CASE WHEN correction THEN p_payload->>'affected_event_id' ELSE p_payload->>'event_id' END)::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 SELECT s.scope_id,s.owner_id,s.grant_activated_at INTO bound FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event
  AND starts_with(s.source_ref,'provider:'||s.source_system||':')
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND (correction OR s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256')
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND (CASE WHEN s.source_system='reality-release' THEN s.release_delivery_capability_sha256
            ELSE s.business_delivery_capability_sha256 END)
       ='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_phase IN ('standing_recover') THEN
  IF p_payload->>'kind'<>'EXTERNAL_BUSINESS_OBSERVATION'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 e
    WHERE e.event_id=sought_event AND e.owner_id=bound.owner_id
     AND e.source_provider NOT IN ('reality-release','google-calendar')
     AND e.source_ref=p_payload->>'source_ref'
     AND e.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256')
   OR (p_payload - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256',
      'claim_id','intent_id','evidence_fingerprint'])<>'{}'::jsonb
   OR (p_phase='standing_recover' AND
    (p_payload ?| ARRAY['claim_id','intent_id','evidence_fingerprint']))
  THEN RETURN NULL; END IF;
  RETURN reality_internal.exact_standing_business_parent_v1(p_phase,bound.owner_id,sought_event,
   p_payload->>'evidence_receipt_sha256',p_scope_revision,p_payload);
 END IF;
 IF p_phase='recheck_ready' THEN
  SELECT coalesce(jsonb_agg(x.verdict_receipt_sha256 ORDER BY x.verdict_receipt_sha256),'[]'::jsonb)
  INTO ready FROM (
    SELECT c.verdict_receipt_sha256 FROM reality_internal.external_verifier_recheck_candidate_v1 c
    JOIN reality_internal.external_verifier_recheck_judgment_v1 j
     ON j.trigger_event_id=c.trigger_event_id AND j.verdict_receipt_sha256=c.verdict_receipt_sha256
    JOIN reality_internal.external_outcome_source_allowance_v1 a ON a.source_grant_id=j.check_source_grant_id
    JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=c.owner_id AND g.enabled
      AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.activated_at=bound.grant_activated_at
    WHERE c.trigger_event_id=sought_event AND c.owner_id=bound.owner_id AND c.source_scope_id=bound.scope_id
     AND c.source_scope_revision=p_scope_revision AND c.grant_activated_at=bound.grant_activated_at
     AND c.new_evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
     AND j.lease_id IS NULL AND j.revoked_at IS NULL AND j.previous_check_allowance_id IS NULL
     AND j.check_cost_units<=j.read_budget_units
     AND a.owner_id=bound.owner_id AND ((j.mechanism_check_kind IS NULL AND a.target_observation_id=c.previous_event_id
     AND a.revalidation_of_receipt_sha256=c.verdict_receipt_sha256)
      OR reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL) AND a.revoked_at IS NULL
     AND least(j.expires_at,j.useful_until,a.expires_at,g.expires_at)
       >clock_timestamp()+j.check_duration_ms*interval '1 millisecond'
    ORDER BY c.verdict_receipt_sha256 LIMIT 16
  ) x;
  RETURN jsonb_build_object('status','VERIFIER_RECHECK_DELIVERIES_READY','verdict_receipts',ready,'execution_authorized',false);
 END IF;
 IF p_phase='recheck_check_ready' THEN
  RETURN (SELECT jsonb_build_object('status','VERIFIER_ADAPTIVE_CHECK_READY','execution_authorized',false,'notice',
    jsonb_build_object('kind','VERIFIER_ADAPTIVE_EXACT_CHECK','owner_id',c.owner_id,
     'trigger_event_id',c.trigger_event_id,'target_observation_id',g.target_observation_id,
     'target_receipt_sha256',g.target_receipt_sha256,'verdict_receipt_sha256',c.verdict_receipt_sha256))
   FROM reality_internal.external_verifier_recheck_candidate_v1 c
   JOIN reality_internal.external_verifier_recheck_judgment_v1 j
    ON j.trigger_event_id=c.trigger_event_id AND j.verdict_receipt_sha256=c.verdict_receipt_sha256
   JOIN reality_internal.external_outcome_source_allowance_v1 g ON g.source_grant_id=j.check_source_grant_id
   WHERE c.trigger_event_id=sought_event AND c.owner_id=bound.owner_id AND c.source_scope_id=bound.scope_id
    AND c.source_scope_revision=p_scope_revision AND c.grant_activated_at=bound.grant_activated_at
    AND c.verdict_receipt_sha256=p_payload->>'verdict_receipt_sha256'
    AND c.new_evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
    AND j.check_lease_id IS NULL AND j.receipt->>'status'='RECHECK_RECOMMENDED'
    AND (j.previous_check_allowance_id IS NULL OR reality_internal.read_verifier_followup_basis_v1(j.allowance_id) IS NOT NULL)
    AND j.revoked_at IS NULL AND g.revoked_at IS NULL AND g.owner_id=c.owner_id
    AND ((j.mechanism_check_kind IS NULL AND g.target_observation_id=c.previous_event_id
      AND g.revalidation_of_receipt_sha256=c.verdict_receipt_sha256) OR
     (j.receipt#>>'{dependency_hypothesis,kind}'=j.mechanism_check_kind
      AND reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL))
    AND EXISTS(SELECT 1 FROM reality_internal.owner_routine_delegations_v1 own
      WHERE own.owner_id=c.owner_id AND own.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND own.enabled
       AND own.activated_at=c.grant_activated_at AND own.expires_at>clock_timestamp())
    AND least(j.expires_at,j.useful_until,g.expires_at)>clock_timestamp());
 END IF;
 IF recheck THEN
  RETURN reality_internal.external_verifier_recheck_judgment_v1(
   substring(p_phase from 9),bound.owner_id,sought_event,p_payload->>'verdict_receipt_sha256',
   (p_payload->>'lease_id')::uuid,p_payload->'result');
 END IF;
 IF correction THEN RETURN reality_internal.external_universe_verdict_wake_v1(
  bound.owner_id,bound.scope_id,p_scope_revision,p_phase,p_payload); END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $replace_guard$),
 ('public.reality_read_owner_external_universe_advisories_v1(uuid)',$replace_guard$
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
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 c
     WHERE c.owner_id=p_owner_id AND c.prior_verifier_receipt_sha256=ANY(d.basis_verifier_receipts))
  ORDER BY a.known_at DESC,a.event_id LIMIT 5
 ) bounded;
$replace_guard$),
 ('public.reality_prepare_exact_standing_capability_inquiry_v1(uuid,uuid,text)',$replace_guard$
declare t reality_internal.owner_capability_employee_schedule_v1%rowtype;
begin
 if current_user<>'service_role' then
  raise exception 'EXACT_STANDING_INQUIRY_SERVICE_REQUIRED';
 end if;
 select s.* into t from reality_internal.owner_capability_employee_schedule_v1 s
 join reality_internal.owner_routine_delegations_v1 g on g.owner_id=s.owner_id
 where s.owner_id=p_owner_id and s.claim_id=p_claim_id
  and s.evidence_fingerprint=p_evidence_fingerprint
  and s.exact_event_id is not null
  and s.phase='INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF'
  and g.enabled and g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  and g.activated_at=s.exact_grant_activated_at and g.expires_at=s.exact_grant_expires_at
  and g.expires_at>clock_timestamp();
 if not found
  or (t.standing_parent_event_id is not null and
      reality_internal.check_exact_standing_parent_claim_v1(pg_catalog.jsonb_build_object(
    'owner_id',t.owner_id,'event_id',t.standing_parent_event_id,
    'source_ref',t.standing_parent_source_ref,'evidence_receipt_sha256',t.standing_parent_receipt_sha256),
    t.claim_id,t.evidence_fingerprint,t.standing_parent_triage_reserved_at IS NOT NULL)
       is distinct from t.standing_parent_scope_revision) then
  return pg_catalog.jsonb_build_object('status','EXACT_STANDING_INQUIRY_HELD',
   'execution_authorized',false,'installation_authorized',false,'production_changed',false);
 end if;
 return pg_catalog.jsonb_build_object('status','EXACT_STANDING_INQUIRY_DELIVERY_READY',
  'owner_id',t.owner_id,'event_id',t.exact_event_id,'claim_id',t.claim_id,
  'schedule_binding_sha256',t.exact_schedule_binding_sha256,
  'authority_receipt_sha256',t.exact_authority_receipt_sha256,
  'evidence_fingerprint',t.evidence_fingerprint,
  'verified_current_gap',false,'original_job_created',false,
  'execution_authorized',false,'installation_authorized',false,'production_changed',false);
end $replace_guard$),
 ('public.reality_exact_standing_capability_inquiry_v1(text,jsonb)',$replace_guard$
declare
 t reality_internal.owner_capability_employee_schedule_v1%rowtype;
 g reality_internal.owner_routine_delegations_v1%rowtype;
 v_owner uuid; v_claim uuid; v_event uuid; v_worker uuid;
 v_fingerprint text; v_schedule text; v_authority text; v_stage text;
 v_binding jsonb; v_held jsonb; v_result jsonb; v_feed jsonb; v_item jsonb;
 v_reclaim boolean:=false;
 v_parent_revision text;
 v_scope text:='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1';
 v_uuid text:='^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$';
 v_sha text:='^sha256:[a-f0-9]{64}$';
begin
 if current_user<>'service_role' then
  raise exception 'EXACT_STANDING_INQUIRY_SERVICE_REQUIRED';
 end if;
 if pg_catalog.jsonb_typeof(p_payload) is distinct from 'object'
  or coalesce(p_operation,'') not in ('readback','claim','authorize','record')
  or coalesce(p_payload->>'owner_id','') !~ v_uuid
  or coalesce(p_payload->>'claim_id','') !~ v_uuid
  or coalesce(p_payload->>'event_id','') !~ v_uuid
  or coalesce(p_payload->>'worker_lease_id','') !~ v_uuid
  or coalesce(p_payload->>'evidence_fingerprint','') !~ '^[a-f0-9]{64}$'
  or coalesce(p_payload->>'schedule_binding_sha256','') !~ v_sha
  or coalesce(p_payload->>'authority_receipt_sha256','') !~ v_sha
 then raise exception 'EXACT_STANDING_INQUIRY_BINDING_REQUIRED'; end if;
 v_owner:=(p_payload->>'owner_id')::uuid;
 v_claim:=(p_payload->>'claim_id')::uuid;
 v_event:=(p_payload->>'event_id')::uuid;
 v_worker:=(p_payload->>'worker_lease_id')::uuid;
 v_fingerprint:=p_payload->>'evidence_fingerprint';
 v_schedule:=p_payload->>'schedule_binding_sha256';
 v_authority:=p_payload->>'authority_receipt_sha256';
 v_binding:=pg_catalog.jsonb_build_object('owner_id',v_owner,'claim_id',v_claim,
  'event_id',v_event,'worker_lease_id',v_worker,
  'schedule_binding_sha256',v_schedule,'authority_receipt_sha256',v_authority,
  'evidence_fingerprint',v_fingerprint,'verified_current_gap',false,
  'original_job_created',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false);
 v_held:=v_binding||pg_catalog.jsonb_build_object('status','EXACT_STANDING_INQUIRY_HELD',
  'model_inquiry_authorized',false);
 -- Completed history is read-only. No grant renewal is needed to obtain the
 -- exact historical hash, and a new transport attempt is not a new work lease.
 if p_operation='readback' then
  select * into t from reality_internal.owner_capability_employee_schedule_v1
  where owner_id=v_owner and claim_id=v_claim and exact_event_id=v_event
   and evidence_fingerprint=v_fingerprint and exact_schedule_binding_sha256=v_schedule
   and exact_authority_receipt_sha256=v_authority;
  if not found then return v_held;end if;
  if t.phase='INQUIRY_RECORDED_NEEDS_INDEPENDENT_GAP_PROOF'
   and t.inquiry_receipt_sha256 ~ v_sha then
   return v_binding||pg_catalog.jsonb_build_object(
    'status','OWNER_SCHEDULED_CAPABILITY_INQUIRY_RECORDED',
    'inquiry_receipt_sha256',t.inquiry_receipt_sha256,'independent_current_gap_verified',false);
  end if;
  return v_held||pg_catalog.jsonb_build_object('status','EXACT_STANDING_INQUIRY_RECEIPT_NOT_FOUND');
 end if;

 -- Preserve completed history, but check original source authority before every live step.
 select * into t from reality_internal.owner_capability_employee_schedule_v1
 where owner_id=v_owner and claim_id=v_claim and exact_event_id=v_event
  and evidence_fingerprint=v_fingerprint and exact_schedule_binding_sha256=v_schedule
  and exact_authority_receipt_sha256=v_authority;
 if not found then return v_held;end if;
 if t.standing_parent_event_id is not null then
  v_parent_revision:=reality_internal.check_exact_standing_parent_claim_v1(pg_catalog.jsonb_build_object(
    'owner_id',v_owner,'event_id',t.standing_parent_event_id,
    'source_ref',t.standing_parent_source_ref,'evidence_receipt_sha256',t.standing_parent_receipt_sha256),
    t.claim_id,t.evidence_fingerprint,t.standing_parent_triage_reserved_at IS NOT NULL);
  if v_parent_revision is distinct from t.standing_parent_scope_revision then return v_held;end if;
 end if;
 -- Reserve and inspect exactly one owner/row. Hold the current grant lock
 -- through claim or final write so a concurrent revoke must serialize.
 select * into g from reality_internal.owner_routine_delegations_v1
 where owner_id=v_owner and enabled and scope=v_scope
  and expires_at>clock_timestamp() for update;
 if not found then return v_held;end if;
 select * into t from reality_internal.owner_capability_employee_schedule_v1
 where owner_id=v_owner and claim_id=v_claim and exact_event_id=v_event
  and evidence_fingerprint=v_fingerprint and exact_schedule_binding_sha256=v_schedule
  and exact_authority_receipt_sha256=v_authority
  and exact_grant_activated_at=g.activated_at and exact_grant_expires_at=g.expires_at
 for update;
 if not found or g.expires_at<=clock_timestamp()
  or (t.standing_parent_event_id is not null and
      v_parent_revision is distinct from t.standing_parent_scope_revision)
 then return v_held;end if;
 if p_operation='claim' then
  if t.phase='INQUIRY_CLAIMED' and
     t.inquiry_claimed_at>clock_timestamp()-interval '10 minutes' then
   return v_held||pg_catalog.jsonb_build_object('status','EXACT_STANDING_INQUIRY_BUSY');
  end if;
  -- Resume only a claim interrupted before a model attempt was admitted.
  -- Once admitted, an ambiguous external model result must never be replayed.
  v_reclaim:=t.phase='INQUIRY_CLAIMED' and t.inquiry_claimed_at is not null
   and t.inquiry_claimed_at<=clock_timestamp()-interval '10 minutes'
   and t.exact_model_admitted_at is null;
  if not v_reclaim and (t.phase<>'INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF'
   or t.exact_worker_lease_id is not null or t.planned_inquiry_at>clock_timestamp()
   or (case when g.daily_date=current_date then g.daily_reserved else 0 end)>=g.max_daily_inquiries)
  then return v_held;end if;
 else
  if t.phase<>'INQUIRY_CLAIMED' or t.exact_worker_lease_id is distinct from v_worker
   or t.inquiry_lease_id is null or t.inquiry_claimed_at is null
   or t.inquiry_claimed_at<=clock_timestamp()-interval '10 minutes'
  then return v_held;end if;
  if p_operation='authorize' then
   v_stage:=p_payload->>'stage';
   if coalesce(v_stage,'') not in ('SOURCE_READBACK','CUSTOMER_MISSION_READ','CONTINUITY_READ','MODEL_INVESTIGATION','RECORD')
    or p_payload->>'inquiry_lease_id' is distinct from t.inquiry_lease_id::text
   then return v_held;end if;
  elsif p_payload->>'p_owner_id' is distinct from v_owner::text
   or p_payload->>'p_claim_id' is distinct from v_claim::text
   or p_payload->>'p_inquiry_lease_id' is distinct from t.inquiry_lease_id::text
   or p_payload->>'p_capability_key' is distinct from t.capability_key
   or p_payload->>'p_evidence_fingerprint' is distinct from v_fingerprint
  then return v_held;end if;
 end if;
 
 -- Check present source validity, never infer current authorization from a
 -- historical digest or a matching signed transport notice alone.
 v_feed:=public.reality_read_owner_capability_gap_feed_v1(v_owner);
 if v_feed->>'status' is distinct from 'OWNER_GAP_INTAKE_RECONCILED'
  or v_feed->>'owner_id' is distinct from v_owner::text
  or v_feed->>'ok' is distinct from 'true' or v_feed->>'read_only' is distinct from 'true'
  or v_feed->>'production_changed' is distinct from 'false'
  or pg_catalog.jsonb_typeof(v_feed->'items') is distinct from 'array'
 then return v_held;end if;
 select value into v_item from pg_catalog.jsonb_array_elements(v_feed->'items') value
 where value->>'key'=t.capability_key
  and value->>'source_url'=t.source_url
  and value->>'executable_job'='false' and value->>'verified_missing_capability'='false'
  and value->>'installation_authorized'='false'
  and pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(value::text,'UTF8')),'hex')=v_fingerprint
 limit 1;
 if not found or g.expires_at<=clock_timestamp() then return v_held;end if;
 if p_operation<>'claim' and t.inquiry_claimed_at<=clock_timestamp()-interval '10 minutes'
 then return v_held;end if;

 if p_operation='authorize' then
  if v_stage='MODEL_INVESTIGATION' then
   update reality_internal.owner_capability_employee_schedule_v1
   set exact_model_admitted_at=clock_timestamp()
   where owner_id=v_owner and claim_id=v_claim and exact_event_id=v_event
    and exact_worker_lease_id=v_worker and inquiry_lease_id=t.inquiry_lease_id
    and exact_model_admitted_at is null;
   if not found then return v_held;end if;
  elsif v_stage='RECORD' and t.exact_model_admitted_at is null then
   return v_held;
  end if;
  return v_binding||pg_catalog.jsonb_build_object('status','EXACT_STANDING_INQUIRY_STAGE_AUTHORIZED',
   'stage',v_stage,'inquiry_lease_id',t.inquiry_lease_id,'model_inquiry_authorized',true);
 end if;
 if p_operation='record' then
  if t.exact_model_admitted_at is null then return v_held;end if;
  v_result:=reality_internal.record_scheduled_capability_inquiry_shared_v1(
   v_owner,v_claim,t.inquiry_lease_id,t.capability_key,v_fingerprint,
   p_payload->>'p_inquiry_model_response_id',p_payload->>'p_source_kind',
   p_payload->>'p_source_proof_sha256',p_payload->>'p_question',
   p_payload->>'p_findings',p_payload->>'p_next_evidence_action',true);
  return v_result||v_binding;
 end if;

 update reality_internal.owner_capability_employee_schedule_v1
 set phase='INQUIRY_CLAIMED',exact_worker_lease_id=v_worker,
  inquiry_lease_id=gen_random_uuid(),inquiry_claimed_at=clock_timestamp()
 where owner_id=v_owner and claim_id=v_claim and exact_event_id=v_event
  and ((not v_reclaim and phase='INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF')
   or (v_reclaim and phase='INQUIRY_CLAIMED' and exact_model_admitted_at is null))
 returning * into t;
 if not found then return v_held;end if;
 if not v_reclaim then
 update reality_internal.owner_routine_delegations_v1
 set daily_reserved=case when daily_date=current_date then daily_reserved+1 else 1 end,
  daily_date=current_date,last_reserved_at=clock_timestamp(),updated_at=clock_timestamp()
 where owner_id=v_owner;
 end if;
 return v_binding||pg_catalog.jsonb_build_object(
  'status','OWNER_SCHEDULED_CAPABILITY_INQUIRY_LEASED','inquiry_lease_id',t.inquiry_lease_id,
  'capability_key',t.capability_key,'source_url',t.source_url,'source_last_seen_at',t.source_last_seen_at,
  'source_title',t.source_title,'source_kind',t.capability_kind,'assigned_employee',t.assigned_employee,
  'independent_reviewer',t.independent_reviewer,'investigation_scope',t.investigation_scope,
  'independent_test_requirement',t.independent_test_requirement,'source_observation',v_item,
  'scope',g.scope,'model_inquiry_authorized',true);
end $replace_guard$),
 ('public.reality_exact_standing_schedule_intent_v1(text,jsonb)',$replace_guard$
declare
 t reality_internal.owner_capability_employee_schedule_v1%rowtype;
 g reality_internal.owner_routine_delegations_v1%rowtype;
 v_owner uuid; v_claim uuid; v_intent uuid; v_fp text; v_record jsonb; v_result jsonb;
 v_uuid text:='^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$';
 v_status text; v_parent_scope jsonb; v_evidence jsonb; v_bound_parent jsonb;
 v_held jsonb:=pg_catalog.jsonb_build_object('status','EXACT_STANDING_SCHEDULE_INTENT_HELD',
  'verified_current_gap',false,'original_job_created',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false);
begin
 if current_user<>'service_role' then raise exception 'EXACT_STANDING_INQUIRY_SERVICE_REQUIRED';end if;
 IF p_operation='reserve_parent' THEN
  v_result:=jsonb_build_object('status','NO_NEW_STANDING_CAPABILITY_REQUIRING_ROLE_TRIAGE',
    'model_triage_authorized',false,'new_original_jobs_created',0,'execution_authorized',false,
    'installation_authorized',false,'production_changed',false);
  IF jsonb_typeof(p_request) IS DISTINCT FROM 'object'
   OR octet_length(p_request::text)>4096
   OR p_request->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
   OR (p_request - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256','scope_revision'])<>'{}'::jsonb
   OR coalesce(p_request->>'owner_id','') !~ v_uuid OR coalesce(p_request->>'event_id','') !~ v_uuid
   OR coalesce(p_request->>'scope_revision','') !~ '^sha256:[a-f0-9]{64}$'
  THEN RETURN v_result;END IF;
  v_parent_scope:=reality_internal.exact_standing_parent_claim_pin_v1(p_request);
  IF v_parent_scope->>'scope_revision' IS DISTINCT FROM p_request->>'scope_revision'
   OR v_parent_scope->>'claim_id' IS NULL OR v_parent_scope->>'evidence_fingerprint' IS NULL
  THEN RETURN v_result;END IF;
  v_owner:=(p_request->>'owner_id')::uuid;
  v_claim:=(v_parent_scope->>'claim_id')::uuid;
  v_fp:=v_parent_scope->>'evidence_fingerprint';
  SELECT * INTO g FROM reality_internal.owner_routine_delegations_v1
   WHERE owner_id=v_owner AND enabled AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
    AND expires_at>clock_timestamp() FOR UPDATE;
  IF NOT FOUND THEN RETURN v_result;END IF;
  IF (CASE WHEN g.daily_date=current_date THEN g.daily_reserved ELSE 0 END)>=g.max_daily_inquiries THEN RETURN v_result;END IF;
  v_record:=public.reality_read_owner_capability_gap_feed_v1(v_owner);
  IF v_record->>'status' IS DISTINCT FROM 'OWNER_GAP_INTAKE_RECONCILED'
   OR v_record->>'ok' IS DISTINCT FROM 'true' OR v_record->>'read_only' IS DISTINCT FROM 'true'
   OR v_record->>'owner_id' IS DISTINCT FROM v_owner::text
   OR v_record->>'production_changed' IS DISTINCT FROM 'false'
   OR jsonb_typeof(v_record->'items') IS DISTINCT FROM 'array'
  THEN RETURN v_result; END IF;
  IF jsonb_array_length(v_record->'items')>20 THEN RETURN v_result; END IF;
  SELECT item INTO v_evidence FROM jsonb_array_elements(v_record->'items') item
   WHERE length(item->>'key') BETWEEN 3 AND 180 AND length(item->>'title') BETWEEN 8 AND 240
    AND item->>'source_url' ~ '^https://'
    AND item->>'kind' IN ('RESEARCH_OPPORTUNITY','INDEPENDENTLY_TESTED_CANDIDATE','FROZEN_UNBOUND_SOURCE','VERIFIED_SOURCE_CANDIDATE')
    AND item->>'verified_missing_capability'='false' AND item->>'executable_job'='false'
    AND item->>'installation_authorized'='false'
    AND encode(sha256(convert_to(item::text,'UTF8')),'hex')=v_fp LIMIT 1;
  IF NOT FOUND OR g.expires_at<=clock_timestamp() THEN RETURN v_result;END IF;
  BEGIN
   INSERT INTO reality_internal.owner_capability_employee_schedule_v1(
     owner_id,claim_id,capability_key,evidence_fingerprint,source_title,source_url,
     source_last_seen_at,priority,capability_kind,standing_parent_event_id,
     standing_parent_receipt_sha256,standing_parent_source_ref,standing_parent_scope_revision,standing_parent_triage_reserved_at)
   VALUES(v_owner,v_claim,v_evidence->>'key',v_fp,v_evidence->>'title',v_evidence->>'source_url',
    CASE WHEN (v_evidence->>'last_seen_at') ~ '^20[0-9]{2}-'
      THEN (v_evidence->>'last_seen_at')::timestamptz ELSE NULL END,
    CASE WHEN (v_evidence->>'priority') ~ '^[0-9]{1,2}$'
      THEN least((v_evidence->>'priority')::integer,10) ELSE 9 END,
    v_evidence->>'kind',(p_request->>'event_id')::uuid,p_request->>'evidence_receipt_sha256',
    p_request->>'source_ref',v_parent_scope->>'scope_revision',clock_timestamp())
   RETURNING * INTO t;
   UPDATE reality_internal.owner_routine_delegations_v1
   SET daily_reserved=CASE WHEN daily_date=current_date THEN daily_reserved+1 ELSE 1 END,
     daily_date=current_date,last_reserved_at=clock_timestamp(),updated_at=clock_timestamp()
   WHERE owner_id=v_owner;
  EXCEPTION WHEN unique_violation THEN RETURN v_result; END;
  RETURN v_result||jsonb_build_object('status','STANDING_CAPABILITY_ROLE_TRIAGE_CLAIMED',
   'owner_id',v_owner,'claim_id',v_claim,'evidence_fingerprint',v_fp,'capability_key',t.capability_key,
   'source_title',t.source_title,'source_url',t.source_url,'source_last_seen_at',t.source_last_seen_at,
   'capability_kind',t.capability_kind,'priority',t.priority,'source_observation',v_evidence,
   'scope',g.scope,'model_triage_authorized',true);
 END IF;

 IF p_operation='stage_bound' THEN
  IF jsonb_typeof(p_request) IS DISTINCT FROM 'object'
   OR pg_catalog.octet_length(p_request::text)>12000
   OR p_request->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
   OR (p_request - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256','proposal'])<>'{}'::jsonb
   OR coalesce(p_request->>'owner_id','') !~ v_uuid OR coalesce(p_request->>'event_id','') !~ v_uuid
  THEN RETURN v_held;END IF;
  v_parent_scope:=reality_internal.exact_standing_parent_claim_pin_v1(p_request);
  v_status:=v_parent_scope->>'scope_revision';
  IF v_status IS NULL THEN RETURN v_held;END IF;
  v_record:=p_request->'proposal';
  IF v_parent_scope->>'claim_id' IS NOT NULL AND (
   v_record->>'p_claim_id' IS DISTINCT FROM v_parent_scope->>'claim_id'
   OR v_record->>'p_evidence_fingerprint' IS DISTINCT FROM v_parent_scope->>'evidence_fingerprint'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_capability_employee_schedule_v1
      WHERE owner_id=(p_request->>'owner_id')::uuid AND claim_id=(v_parent_scope->>'claim_id')::uuid
       AND standing_parent_event_id=(p_request->>'event_id')::uuid
       AND standing_parent_triage_reserved_at IS NOT NULL))
  THEN RETURN v_held;END IF;
  BEGIN
   v_result:=public.reality_exact_standing_schedule_intent_v1('stage',jsonb_build_object(
    'owner_id',p_request->>'owner_id','claim_id',v_record->>'p_claim_id',
    'evidence_fingerprint',v_record->>'p_evidence_fingerprint','proposal',v_record,
    'bound_parent',p_request-'proposal'));
   IF v_result->>'status' IS DISTINCT FROM 'EXACT_STANDING_SCHEDULE_INTENT_STAGED' THEN RETURN v_held;END IF;
   UPDATE reality_internal.owner_capability_employee_schedule_v1
   SET standing_parent_event_id=(p_request->>'event_id')::uuid,
     standing_parent_receipt_sha256=p_request->>'evidence_receipt_sha256',
     standing_parent_scope_revision=v_status,standing_parent_source_ref=p_request->>'source_ref'
   WHERE owner_id=(v_result->>'owner_id')::uuid AND claim_id=(v_result->>'claim_id')::uuid
    AND exact_schedule_intent_id=(v_result->>'intent_id')::uuid
    AND ((phase='CLAIMED_FOR_ROLE_TRIAGE' AND standing_parent_event_id IS NULL)
      OR (standing_parent_event_id=(p_request->>'event_id')::uuid
       AND standing_parent_receipt_sha256=p_request->>'evidence_receipt_sha256'
       AND standing_parent_scope_revision=v_status
       AND standing_parent_source_ref=p_request->>'source_ref'));
   IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_STANDING_PARENT_SCOPE_MISMATCH';END IF;
  EXCEPTION WHEN unique_violation THEN RETURN v_held;
   WHEN raise_exception THEN
    IF SQLERRM='EXACT_STANDING_PARENT_SCOPE_MISMATCH' THEN RETURN v_held;END IF;
    RAISE;
  END;
  RETURN v_result||jsonb_build_object('status','EXACT_STANDING_SCHEDULE_PARENT_BOUND',
    'parent_event_id',p_request->>'event_id','parent_evidence_receipt_sha256',p_request->>'evidence_receipt_sha256');
 END IF;
 if pg_catalog.jsonb_typeof(p_request) is distinct from 'object'
  or pg_catalog.octet_length(p_request::text)>12000
  or coalesce(p_operation,'') not in ('stage','commit')
  or coalesce(p_request->>'owner_id','') !~ v_uuid
  or coalesce(p_request->>'claim_id','') !~ v_uuid
  or coalesce(p_request->>'evidence_fingerprint','') !~ '^[a-f0-9]{64}$'
 then return v_held;end if;
 v_owner:=(p_request->>'owner_id')::uuid;
 v_claim:=(p_request->>'claim_id')::uuid;
 v_fp:=p_request->>'evidence_fingerprint';
 IF p_operation='stage' AND p_request?'bound_parent' THEN
  v_bound_parent:=p_request->'bound_parent';
  IF jsonb_typeof(v_bound_parent) IS DISTINCT FROM 'object'
   OR v_bound_parent->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
   OR v_bound_parent->>'owner_id' IS DISTINCT FROM v_owner::text
   OR coalesce(v_bound_parent->>'event_id','') !~ v_uuid
   OR (v_bound_parent-ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256'])<>'{}'::jsonb
  THEN RETURN v_held; END IF;
  v_parent_scope:=reality_internal.exact_standing_parent_claim_pin_v1(v_bound_parent);
  IF v_parent_scope->>'scope_revision' IS NULL THEN RETURN v_held; END IF;
 END IF;
 IF p_operation='commit' THEN
  -- Locate the associated source without locking the schedule first.
  SELECT * INTO t FROM reality_internal.owner_capability_employee_schedule_v1
  WHERE owner_id=v_owner AND claim_id=v_claim AND evidence_fingerprint=v_fp;
  IF FOUND AND t.standing_parent_event_id IS NOT NULL THEN
   v_status:=reality_internal.check_exact_standing_parent_claim_v1(pg_catalog.jsonb_build_object(
    'owner_id',v_owner,'event_id',t.standing_parent_event_id,
    'source_ref',t.standing_parent_source_ref,'evidence_receipt_sha256',t.standing_parent_receipt_sha256),
    t.claim_id,t.evidence_fingerprint,t.standing_parent_triage_reserved_at IS NOT NULL);
   IF v_status IS DISTINCT FROM t.standing_parent_scope_revision THEN RETURN v_held;END IF;
  END IF;
 END IF;
 select * into g from reality_internal.owner_routine_delegations_v1
  where owner_id=v_owner and enabled and scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
   and expires_at>clock_timestamp() for update;
 if not found then return v_held;end if;
 select * into t from reality_internal.owner_capability_employee_schedule_v1
  where owner_id=v_owner and claim_id=v_claim and evidence_fingerprint=v_fp for update;
 if not found or g.activated_at>t.claimed_at or g.expires_at<=clock_timestamp()
  or (p_operation='commit' and t.standing_parent_event_id is not null
      and v_status is distinct from t.standing_parent_scope_revision)
 then return v_held;end if;
 if t.exact_schedule_intent_id is not null and
  (t.exact_schedule_intent_epoch is distinct from g.activated_at or
   t.exact_schedule_intent_expires_at is distinct from g.expires_at)
 then return v_held;end if;
 if p_operation='stage' then
  IF t.standing_parent_triage_reserved_at IS NOT NULL AND (
   v_parent_scope->>'scope_revision' IS DISTINCT FROM t.standing_parent_scope_revision
   OR v_parent_scope->>'claim_id' IS DISTINCT FROM t.claim_id::text
   OR v_parent_scope->>'evidence_fingerprint' IS DISTINCT FROM t.evidence_fingerprint
   OR v_bound_parent->>'event_id' IS DISTINCT FROM t.standing_parent_event_id::text
   OR v_bound_parent->>'evidence_receipt_sha256' IS DISTINCT FROM t.standing_parent_receipt_sha256
   OR v_bound_parent->>'source_ref' IS DISTINCT FROM t.standing_parent_source_ref)
  THEN RETURN v_held; END IF;
  v_record:=p_request->'proposal';
  if pg_catalog.jsonb_typeof(v_record) is distinct from 'object'
   or v_record->>'p_owner_id' is distinct from v_owner::text
   or v_record->>'p_claim_id' is distinct from v_claim::text
   or v_record->>'p_evidence_fingerprint' is distinct from v_fp
   or (select count(*) from pg_catalog.jsonb_object_keys(v_record))<>14
   or not (v_record ?& array['p_owner_id','p_claim_id','p_evidence_fingerprint','p_function_id','p_employee',
    'p_reviewer_function_id','p_reviewer','p_rationale','p_scope','p_test_requirement','p_limitations',
    'p_estimate_low','p_estimate_high','p_model_response_id'])
   or coalesce(v_record->>'p_model_response_id','') !~ '^resp_[A-Za-z0-9_-]{4,160}$'
   or coalesce(v_record->>'p_estimate_low','') !~ '^[0-9]{1,4}$'
   or coalesce(v_record->>'p_estimate_high','') !~ '^[0-9]{1,4}$'
  then return v_held;end if;
  if t.exact_schedule_intent_id is null then
   if t.phase<>'CLAIMED_FOR_ROLE_TRIAGE' or t.exact_event_id is not null then return v_held;end if;
   update reality_internal.owner_capability_employee_schedule_v1
   set exact_schedule_intent_id=gen_random_uuid(),exact_schedule_intent_epoch=g.activated_at,
    exact_schedule_intent_expires_at=g.expires_at,exact_schedule_proposal=v_record
   where owner_id=v_owner and claim_id=v_claim returning * into t;
  elsif t.exact_schedule_proposal is distinct from v_record then return v_held;
  end if;
  v_status:='EXACT_STANDING_SCHEDULE_INTENT_STAGED';
 else
  if coalesce(p_request->>'intent_id','') !~ v_uuid then return v_held;end if;
  v_intent:=(p_request->>'intent_id')::uuid;
  if t.exact_schedule_intent_id is distinct from v_intent then return v_held;end if;
  if t.phase='CLAIMED_FOR_ROLE_TRIAGE' then
   v_record:=t.exact_schedule_proposal;
   begin
   v_result:=public.reality_record_owner_capability_role_schedule_v1(v_owner,v_claim,v_fp,
    v_record->>'p_function_id',v_record->>'p_employee',v_record->>'p_reviewer_function_id',
    v_record->>'p_reviewer',v_record->>'p_rationale',v_record->>'p_scope',
    v_record->>'p_test_requirement',v_record->>'p_limitations',
    (v_record->>'p_estimate_low')::int,(v_record->>'p_estimate_high')::int,v_record->>'p_model_response_id');
   exception when raise_exception then
    if sqlerrm in ('CAPABILITY_STANDING_OWNER_GRANT_REVOKED','CAPABILITY_ROLE_SOURCE_CHANGED_OR_QUALIFIED_ELSEWHERE',
      'CAPABILITY_ROLE_EVIDENCE_DRIFT_NO_REPLAY','CAPABILITY_ROLE_PROPOSAL_INVALID')
    then return v_held; else raise; end if;
   end;
   if v_result->>'status' is distinct from 'EMPLOYEE_CAPABILITY_INVESTIGATION_SCHEDULED'
   then raise exception 'EXACT_STANDING_SCHEDULE_COMMIT_UNCONFIRMED';end if;
   select * into t from reality_internal.owner_capability_employee_schedule_v1
    where owner_id=v_owner and claim_id=v_claim;
  end if;
  if t.exact_event_id is null then return v_held;end if;
  if t.phase='INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF' then
   v_status:='EXACT_STANDING_SCHEDULE_COMMITTED';
  elsif t.phase in ('INQUIRY_CLAIMED','INQUIRY_RECORDED_NEEDS_INDEPENDENT_GAP_PROOF') then
   v_status:='EXACT_STANDING_SCHEDULE_ALREADY_DELIVERED';
  else return v_held;
  end if;
 end if;
 return v_held||pg_catalog.jsonb_build_object('status',v_status,'owner_id',v_owner,
  'claim_id',v_claim,'evidence_fingerprint',v_fp,'intent_id',t.exact_schedule_intent_id,
  'event_id',t.exact_event_id);
end $replace_guard$)) AS expected(signature,body)
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(signature) WHERE p.prosrc IS DISTINCT FROM body)
 THEN RAISE EXCEPTION 'PPF_FOUNDATION_EXPECTED_CANDIDATE_MISMATCH'; END IF;
END $check_rollback$;
DROP TRIGGER IF EXISTS external_verifier_stage_recheck_v1 ON reality_internal.external_observation_source_scope_v1;
DROP TRIGGER IF EXISTS ppf_exact_forecast_after_verified_outcome_v1 ON reality_internal.external_universe_verified_readback_v1;
DROP TRIGGER IF EXISTS pin_exact_scheduled_capability_inquiry_v1 ON reality_internal.owner_capability_employee_schedule_v1;
REVOKE SELECT ON TABLE
 reality_internal.verified_capability_receipt_releases_v1,
 reality_internal.market_research_receipts_v1,
 reality_internal.market_stage_investigations_v1,
 reality_internal.market_finding_assessments_v1,
 reality_internal.capability_discovery_audit_sightings_v1,
 reality_internal.verified_candidate_handoffs_v1
 FROM service_role;
REVOKE EXECUTE ON FUNCTION public.reality_read_owner_capability_gap_feed_v1(uuid) FROM service_role;
REVOKE EXECUTE ON FUNCTION public.reality_claim_next_standing_capability_schedule_v1() FROM service_role;
REVOKE EXECUTE ON FUNCTION public.reality_record_owner_capability_role_schedule_v1(uuid,uuid,text,text,text,text,text,text,text,text,text,integer,integer,text) FROM service_role;
REVOKE EXECUTE ON FUNCTION public.reality_block_owner_capability_role_schedule_v1(uuid,uuid) FROM service_role;
REVOKE EXECUTE ON FUNCTION public.reality_read_owner_capability_employee_schedule_v1(uuid) FROM service_role;
REVOKE EXECUTE ON FUNCTION public.reality_claim_next_scheduled_capability_inquiry_v1() FROM service_role;
REVOKE EXECUTE ON FUNCTION public.reality_record_scheduled_capability_inquiry_v1(uuid,uuid,uuid,text,text,text,text,text,text,text,text) FROM service_role;
REVOKE EXECUTE ON FUNCTION public.reality_block_scheduled_capability_inquiry_v1(uuid,uuid,uuid,text) FROM service_role;
REVOKE EXECUTE ON FUNCTION public.reality_prepare_exact_standing_capability_inquiry_v1(uuid,uuid,text) FROM service_role;
REVOKE EXECUTE ON FUNCTION public.reality_exact_standing_capability_inquiry_v1(text,jsonb) FROM service_role;
REVOKE EXECUTE ON FUNCTION public.reality_exact_standing_schedule_intent_v1(text,jsonb) FROM service_role;
REVOKE EXECUTE ON FUNCTION reality_internal.pin_exact_scheduled_capability_inquiry_v1() FROM service_role;
REVOKE EXECUTE ON FUNCTION reality_internal.record_scheduled_capability_inquiry_shared_v1(uuid,uuid,uuid,text,text,text,text,text,text,text,text,boolean) FROM service_role;
REVOKE EXECUTE ON FUNCTION reality_internal.lock_exact_standing_parent_source_v1(jsonb) FROM service_role;
REVOKE EXECUTE ON FUNCTION reality_internal.exact_standing_parent_claim_pin_v1(jsonb) FROM service_role;
REVOKE EXECUTE ON FUNCTION reality_internal.check_exact_standing_parent_claim_v1(jsonb,uuid,text,boolean) FROM service_role;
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

COMMIT;
