-- Passive exact-base isolate candidate. Body fingerprints are from migration
-- 20261102_genuine_universe_settlement_atomic_reconciliation_v1.sql at pinned
-- revision 9f63f21fd8c0ca56c062e27af4ea1cfa72af5ad2. No new callable RPC,
-- privilege, shift, receipt, source access, or hosted operation on install.
BEGIN;
DO $guard$
DECLARE ap oid:=to_regprocedure('public.reality_append_verified_genuine_universe_settlement_v1(uuid,text,bigint)');
        rd oid:=to_regprocedure('public.reality_read_verified_genuine_universe_settlement_v1(text)');
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR ap IS NULL OR rd IS NULL
 OR (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_catalog.pg_proc WHERE oid=ap)
     IS DISTINCT FROM 'ca1bf058c7cdd382c5b0860977baff69f50144f77ba9a9b4a3e5d0c53128329c'
 OR (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_catalog.pg_proc WHERE oid=rd)
     IS DISTINCT FROM 'e6cc7889aec5b68cfd773d2161109031c6b8291dd3c87c8a27a2cdcff377739a'
 THEN RAISE EXCEPTION 'EXACT_ISOLATE_CANONICAL_SETTLEMENT_BASE_REQUIRED'; END IF;
END $guard$;

create or replace function public.reality_append_verified_genuine_universe_settlement_v1(
 p_repairing_trigger_id uuid,p_target_original_work_id text,p_repair_run_id bigint)
returns jsonb language plpgsql security invoker set search_path='' as $$
declare repair reality_internal.genuine_capability_queue_v1%rowtype;
 repair_approval reality_internal.genuine_preview_install_approvals_v1%rowtype;
 repair_cont reality_internal.genuine_original_continuations_v1%rowtype;
 target reality_internal.genuine_original_continuations_v1%rowtype;
 target_approval reality_internal.genuine_preview_install_approvals_v1%rowtype;
 target_queue reality_internal.genuine_capability_queue_v1%rowtype;
 original public.universe_events%rowtype;
 prior public.universe_events%rowtype;
 other public.universe_events%rowtype;
 inserted public.universe_events%rowtype;
 saved reality_internal.genuine_universe_settlement_reconciliations_v1%rowtype;
 payload jsonb; provenance jsonb; basis jsonb; refs jsonb;
 provider_digest text; now_iso text; now_at timestamptz; new_event_id uuid;
 content_sha text; lineage_sha text; tips int; ancestor_count int; root_count int; chain_nodes int;
begin
 if current_user is distinct from 'service_role' then raise exception 'REALITY_UNIVERSE_RECONCILE_SERVICE_ROLE_ONLY';end if;
 if p_repairing_trigger_id is null or coalesce(p_target_original_work_id,'') !~ '^work:[a-f0-9]{32}$'
 or p_repair_run_id is null or p_repair_run_id<1 then
  raise exception 'REALITY_UNIVERSE_RECONCILE_EXACT_WORK_SCOPE_REQUIRED';end if;
 -- Scope all concurrency to one original work identity; an owner approval is
 -- checked below and cannot be inferred from the calling model or request.
 perform pg_catalog.pg_advisory_xact_lock(
  pg_catalog.hashtextextended('reality:universe:settlement:'||p_target_original_work_id,0));
 select * into saved from reality_internal.genuine_universe_settlement_reconciliations_v1
 where target_original_work_id=p_target_original_work_id;
 if saved.target_original_work_id is not null then
  if saved.repairing_trigger_id is distinct from p_repairing_trigger_id or
     saved.repairing_settlement_run_id is distinct from p_repair_run_id or
     public.reality_read_verified_genuine_universe_settlement_v1(p_target_original_work_id)
      ->>'verified_event_id' is distinct from saved.verified_event_id::text
  then raise exception 'REALITY_UNIVERSE_RECONCILE_REPLAY_CONFLICT';end if;
  return saved.receipt;
 end if;
 select * into repair from reality_internal.genuine_capability_queue_v1
 where trigger_id=p_repairing_trigger_id for update;
 select * into repair_approval from reality_internal.genuine_preview_install_approvals_v1
 where trigger_id=p_repairing_trigger_id for share nowait;
 select * into repair_cont from reality_internal.genuine_original_continuations_v1
 where trigger_id=p_repairing_trigger_id for share nowait;
 select * into target from reality_internal.genuine_original_continuations_v1
 where original_work_id=p_target_original_work_id for share nowait;
 select * into target_queue from reality_internal.genuine_capability_queue_v1
 where trigger_id=target.trigger_id for share nowait;
 select * into target_approval from reality_internal.genuine_preview_install_approvals_v1
 where trigger_id=target.trigger_id for share nowait;
 select * into original from public.universe_events where event_id=target_queue.original_work_event_id for share nowait;
 if repair.trigger_id is null or repair_cont.trigger_id is null or
  repair_approval.approval_id is null or target_approval.approval_id is null or
  target_queue.trigger_id is null or repair.owner_id is null or
  repair_cont.owner_id is distinct from repair.owner_id or
  repair_approval.owner_id is distinct from repair.owner_id or
  target_approval.owner_id is distinct from repair.owner_id or
  target_approval.original_work_id is distinct from p_target_original_work_id or
  repair_approval.original_work_id is distinct from repair.original_work_id or
  target_approval.target_environment is distinct from 'ISOLATED_PREVIEW' or
  target_approval.installed_commit_sha is distinct from target.installed_commit_sha or
  repair_approval.installed_commit_sha is distinct from repair_cont.installed_commit_sha or
  target_approval.artifact_hash is distinct from target.artifact_sha256 or
  repair_approval.artifact_hash is distinct from repair_cont.artifact_sha256 or
  target.outcome_receipt is null or
  target_approval.settlement_receipt is distinct from target.outcome_receipt or
  repair_cont.outcome_receipt is null or
  repair_approval.settlement_receipt is distinct from repair_cont.outcome_receipt or
  repair_cont.outcome_receipt->'production_changed' is distinct from 'false'::jsonb or
  repair.capability_id is distinct from 'reality-continuity-settlement-reconciler' or
  repair.original_work_id=p_target_original_work_id or
  repair.phase is distinct from 'SETTLED_ISOLATED' or
  repair_cont.state is distinct from 'SETTLED_ISOLATED' or
  repair_cont.claim_run_id is distinct from p_repair_run_id or
  repair_cont.original_work_id is distinct from repair.original_work_id or
  repair_cont.outcome_receipt->'original_job_completed' is distinct from 'true'::jsonb or
  repair_cont.outcome_receipt->'independent_outcome_verified' is distinct from 'true'::jsonb or
  repair_cont.outcome_receipt->>'github_run_id' is distinct from p_repair_run_id::text or
  repair_cont.outcome_receipt->>'installed_commit_sha' is distinct from repair_approval.installed_commit_sha or
  repair_approval.approval_id is null or repair_approval.consumed_at is null or
  repair_approval.target_environment is distinct from 'ISOLATED_PREVIEW' or
  repair_approval.probation_status is distinct from 'ACTIVE' or
  repair_approval.settlement_receipt is null or
  repair_approval.approval_id is distinct from repair_cont.approval_id or
  target.trigger_id is null or target.state is distinct from 'SETTLED_ISOLATED' or
  target.owner_id is distinct from repair.owner_id or target_queue.owner_id is distinct from repair.owner_id or
  target.outcome_receipt->'independent_outcome_verified' is distinct from 'true'::jsonb or
  target.outcome_receipt->'original_job_completed' is distinct from 'true'::jsonb or
  target.outcome_receipt->'production_changed' is distinct from 'false'::jsonb or
  target.outcome_receipt->>'github_run_id' is distinct from target.claim_run_id::text or
  target.outcome_receipt->>'installed_commit_sha' is distinct from target.installed_commit_sha or
  target_approval.approval_id is distinct from target.approval_id or
  target_approval.consumed_at is null or
  target_approval.probation_status is distinct from 'ACTIVE' or
  original.event_id is null or original.epistemic_status is distinct from 'VERIFIED' or
  original.payload->>'original_work_id' is distinct from p_target_original_work_id or
  original.payload->'original_job_completed' is distinct from 'false'::jsonb or
  original.payload->>'owner_id' is distinct from repair.owner_id::text
 then raise exception 'REALITY_UNIVERSE_RECONCILE_SAME_OWNER_APPROVED_PROVIDER_SETTLEMENT_REQUIRED';end if;
 provider_digest:=target.outcome_receipt->>'provider_outcome_digest';
 if coalesce(provider_digest,'') !~ '^[a-f0-9]{64}$' then
  raise exception 'REALITY_UNIVERSE_RECONCILE_PROVIDER_DIGEST_REQUIRED';end if;
 if exists(select 1 from public.universe_events e where
    e.continuity_root_id=original.continuity_root_id and
    e.worldline_id=original.worldline_id and e.epistemic_status='VERIFIED' and
    e.payload->>'original_work_id'=p_target_original_work_id and
    (e.payload->>'original_job_completed'='true' or e.payload->>'constitutional_phase'='SETTLED'))
 then raise exception 'REALITY_UNIVERSE_RECONCILE_PREEXISTING_COMPLETION_CONFLICT';end if;
 -- Do not guess a timestamp-ordered tail. Exactly one unreferenced chain tip.
 select count(*) into tips from public.universe_events e
 where e.continuity_root_id=original.continuity_root_id and
 e.worldline_id=original.worldline_id and not exists(
 select 1 from public.universe_events child where child.parent_event_id=e.event_id);
 if tips is distinct from 1 then raise exception 'REALITY_UNIVERSE_RECONCILE_CHAIN_TAIL_AMBIGUOUS';end if;
 select * into prior from public.universe_events e
 where e.continuity_root_id=original.continuity_root_id and
 e.worldline_id=original.worldline_id and not exists(
 select 1 from public.universe_events child where child.parent_event_id=e.event_id);
 if prior.event_id is null or coalesce(prior.lineage_hash,'') !~ '^[a-f0-9]{64}$'
 then raise exception 'REALITY_UNIVERSE_RECONCILE_LINEAGE_HEAD_INVALID';end if;
 -- Recheck the original itself against the current tip at append time.
 -- A preview read or a merely co-located event is not sufficient.
 with recursive lineage(event_id,parent_event_id,path) as (
   select prior.event_id,prior.parent_event_id,array[prior.event_id]
   union all
   select p.event_id,p.parent_event_id,l.path||p.event_id
     from lineage l join public.universe_events p on p.event_id=l.parent_event_id
    where p.continuity_root_id=original.continuity_root_id and p.worldline_id=original.worldline_id
      and not p.event_id=any(l.path) and cardinality(l.path)<4096
 )
 select count(*) filter(where event_id=original.event_id),count(*) filter(where parent_event_id is null),count(*)
 into ancestor_count,root_count,chain_nodes from lineage;
 if ancestor_count is distinct from 1 or root_count is distinct from 1 or chain_nodes is distinct from (
  select count(*)::int from public.universe_events e
  where e.continuity_root_id=original.continuity_root_id and e.worldline_id=original.worldline_id
 )
 then raise exception 'REALITY_UNIVERSE_RECONCILE_ORIGINAL_ANCESTRY_MISSING';end if;
 now_at:=clock_timestamp();
 now_iso:=to_char(now_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
 new_event_id:=gen_random_uuid();
 payload:=jsonb_build_object(
  'schema','reality-verified-original-universe-settlement-v1',
  'original_work_id',p_target_original_work_id,
  'repairing_work_id',repair.original_work_id,
  'owner_id',target.owner_id,
  'original_job_completed',true,'constitutional_phase','SETTLED',
  'independent_outcome_verified',true,
  'provider_run_id',target.claim_run_id,
  'provider_outcome_digest',provider_digest,
  'installed_commit_sha',target.installed_commit_sha,
  'artifact_sha256',target.artifact_sha256,
  'owner_approval_id',target.approval_id,
  'repair_owner_approval_id',repair_approval.approval_id,
  'repair_provider_run_id',p_repair_run_id,
  'production_changed',false);
 refs:=jsonb_build_array(
  'github:actions:run:'||target.claim_run_id::text,
  'github:actions:run:'||p_repair_run_id::text);
 provenance:=jsonb_build_object(
  'source','SIGNED_GITHUB_PROVIDER_AND_DURABLE_OWNER_APPROVAL',
  'principal_id',target.owner_id::text,
  'conversation_id',target_queue.conversation_id::text,
  'source_original_event_id',original.event_id::text,
  'source_repair_trigger_id',p_repairing_trigger_id::text,
  'continuity_spine',jsonb_build_object(
    'version','reality-continuity-spine-v2.1',
    'prior_lineage_hash',prior.lineage_hash,
    'source_event_id',original.event_id::text,
    'transformation_receipt_id',null));
 content_sha:=encode(extensions.digest(convert_to(
   public.reality_continuity_canonical_json_v1(payload),'UTF8'),'sha256'),'hex');
 basis:=jsonb_build_object(
  'spine_version','reality-continuity-spine-v2.1',
  'continuity_root_id',original.continuity_root_id::text,
  'worldline_id',original.worldline_id::text,
  'parent_event_id',prior.event_id::text,
  'prior_lineage_hash',prior.lineage_hash,
  'stage','OUTCOME','entity_id',original.entity_id::text,
  'evidence_refs',refs,'transformation_receipt_id',null,
  'effective_time',now_iso,'assertion_time',now_iso,
  'epistemic_status','VERIFIED','payload',payload,'provenance',provenance);
 lineage_sha:=encode(extensions.digest(convert_to(
   public.reality_continuity_canonical_json_v1(basis),'UTF8'),'sha256'),'hex');
 insert into public.universe_events(
  event_id,event_kind,entity_type,entity_id,continuity_root_id,worldline_id,
  parent_event_id,effective_time,assertion_time,epistemic_status,
  payload,evidence_refs,provenance,content_hash,lineage_hash)
 values(new_event_id,'OUTCOME','reality_genuine_original_settlement_v1',
  original.entity_id,original.continuity_root_id,original.worldline_id,
  prior.event_id,now_at,now_at,'VERIFIED',payload,refs,provenance,content_sha,lineage_sha);
 select * into inserted from public.universe_events where event_id=new_event_id;
 if inserted.event_id is null or
   inserted.lineage_hash is distinct from lineage_sha or inserted.content_hash is distinct from content_sha or
   inserted.parent_event_id is distinct from prior.event_id or
   inserted.payload->>'original_work_id' is distinct from p_target_original_work_id
 then raise exception 'REALITY_UNIVERSE_RECONCILE_TRANSACTION_READBACK_FAILED';end if;
 insert into reality_internal.genuine_universe_settlement_reconciliations_v1(
  target_original_work_id,repairing_trigger_id,repairing_work_id,owner_id,
  target_settlement_run_id,repairing_settlement_run_id,verified_event_id,
  target_provider_outcome_digest,receipt)
 values(p_target_original_work_id,p_repairing_trigger_id,repair.original_work_id,
  repair.owner_id,target.claim_run_id,p_repair_run_id,new_event_id,provider_digest,
  jsonb_build_object('status','PERSISTED_AWAITING_INDEPENDENT_READBACK',
    'original_work_id',p_target_original_work_id,
    'repairing_work_id',repair.original_work_id,
    'verified_event_id',new_event_id,'event_lineage_hash',lineage_sha,
    'event_content_hash',content_sha,'parent_event_id',prior.event_id,
    'original_root',original.continuity_root_id,
    'worldline_id',original.worldline_id,
    'repair_provider_run_id',p_repair_run_id,
    'target_provider_outcome_digest',provider_digest,
    'production_changed',false)) returning * into saved;
 return saved.receipt;
end $$;

create or replace function public.reality_read_verified_genuine_universe_settlement_v1(
 p_target_original_work_id text)
returns jsonb language plpgsql security invoker set search_path='' as $$
declare r reality_internal.genuine_universe_settlement_reconciliations_v1%rowtype;
 e public.universe_events%rowtype;
 parent public.universe_events%rowtype;
 basis jsonb; content_sha text; lineage_sha text;
begin
 if current_user is distinct from 'service_role' then raise exception 'REALITY_UNIVERSE_READBACK_SERVICE_ROLE_ONLY';end if;
 select * into r from reality_internal.genuine_universe_settlement_reconciliations_v1
 where target_original_work_id=p_target_original_work_id;
 if r.target_original_work_id is null then
  return jsonb_build_object('status','UNRECONCILED');end if;
 select * into e from public.universe_events where event_id=r.verified_event_id;
 if e.event_id is null or e.epistemic_status is distinct from 'VERIFIED' or
  e.event_kind is distinct from 'OUTCOME' or e.parent_event_id::text is distinct from r.receipt->>'parent_event_id' or
  e.content_hash is distinct from r.receipt->>'event_content_hash' or
  e.lineage_hash is distinct from r.receipt->>'event_lineage_hash' or
  e.payload->'original_job_completed' is distinct from 'true'::jsonb or
  e.payload->>'original_work_id' is distinct from r.target_original_work_id or
  e.payload->>'repairing_work_id' is distinct from r.repairing_work_id or
  e.payload->>'constitutional_phase' is distinct from 'SETTLED' or
  e.continuity_root_id::text is distinct from r.receipt->>'original_root' or
  e.worldline_id::text is distinct from r.receipt->>'worldline_id' or
  e.payload->>'owner_id' is distinct from r.owner_id::text or
  e.payload->>'provider_run_id' is distinct from r.target_settlement_run_id::text or
  e.payload->>'repair_provider_run_id' is distinct from r.repairing_settlement_run_id::text or
  e.payload->>'provider_outcome_digest' is distinct from r.target_provider_outcome_digest or
  e.payload->'independent_outcome_verified' is distinct from 'true'::jsonb or
  e.payload->'production_changed' is distinct from 'false'::jsonb
 then raise exception 'REALITY_UNIVERSE_INDEPENDENT_READBACK_MISMATCH';end if;
 select * into parent from public.universe_events where event_id=e.parent_event_id;
 if parent.event_id is null or parent.continuity_root_id is distinct from e.continuity_root_id or
    parent.worldline_id is distinct from e.worldline_id or
    parent.lineage_hash is distinct from e.provenance#>>'{continuity_spine,prior_lineage_hash}'
 then raise exception 'REALITY_UNIVERSE_INDEPENDENT_READBACK_PARENT_MISMATCH';end if;
 content_sha:=encode(extensions.digest(convert_to(
   public.reality_continuity_canonical_json_v1(e.payload),'UTF8'),'sha256'),'hex');
 basis:=jsonb_build_object(
  'spine_version','reality-continuity-spine-v2.1',
  'continuity_root_id',e.continuity_root_id::text,
  'worldline_id',e.worldline_id::text,'parent_event_id',e.parent_event_id::text,
  'prior_lineage_hash',parent.lineage_hash,'stage','OUTCOME','entity_id',e.entity_id::text,
  'evidence_refs',e.evidence_refs,'transformation_receipt_id',null,
  'effective_time',to_char(e.effective_time at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'assertion_time',to_char(e.assertion_time at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'epistemic_status','VERIFIED','payload',e.payload,'provenance',e.provenance);
 lineage_sha:=encode(extensions.digest(convert_to(
   public.reality_continuity_canonical_json_v1(basis),'UTF8'),'sha256'),'hex');
 if content_sha is distinct from e.content_hash or lineage_sha is distinct from e.lineage_hash
 then raise exception 'REALITY_UNIVERSE_INDEPENDENT_READBACK_HASH_MISMATCH';end if;
 return jsonb_build_object('status','VERIFIED_UNIVERSE_SETTLED',
  'original_work_id',r.target_original_work_id,'repairing_work_id',r.repairing_work_id,
  'verified_event_id',e.event_id,'content_hash',e.content_hash,
  'lineage_hash',e.lineage_hash,'parent_event_id',e.parent_event_id,
  'root',e.continuity_root_id,'worldline_id',e.worldline_id,
  'independent_database_readback',true,'production_changed',false);
end $$;
COMMIT;
