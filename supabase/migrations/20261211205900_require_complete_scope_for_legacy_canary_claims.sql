-- Existing, isolated probe claims must fail closed on an incomplete readback.
-- This migration does not schedule probes or restore the retired worker calls.
create or replace function public.reality_claim_native263_contents_canary_v1()
returns jsonb language plpgsql security invoker set search_path='' as $fn$
declare
 g jsonb; j reality_internal.riley_unattended_repair_originals_v1%rowtype;
 v reality_internal.native263_contents_canary_probes_v1%rowtype;
 inserted boolean:=false;
begin
 if current_user<>'service_role' then
  raise exception 'NATIVE263_CANARY_SERVICE_ROLE_REQUIRED';
 end if;
 g:=public.reality_read_current_shift_execution_graph_v1();
 if g->>'status' IS DISTINCT FROM 'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED'
  or g->>'shift_id' IS DISTINCT FROM '9460cfff-937a-4105-9093-2e41ab39a950'
  or g->>'execution_scope_from_owner_warrant_only' IS DISTINCT FROM 'true'
  or g->>'completion_bound' IS DISTINCT FROM 'true'
  or g->>'installation_authorized' IS DISTINCT FROM 'false'
  or g->>'production_changed' IS DISTINCT FROM 'false'
  or (select count(*) from pg_catalog.jsonb_array_elements(g->'jobs') item
   where item->>'original_work_id'='work:873a6e74fd14c6beacc9042dd8021dfc'
    and item->>'original_kind'='REAL_ENGINEERING_REPAIR_ORIGINAL'
    and item->>'source_ref'='https://github.com/maloney2323/Reality/issues/263'
    and item->>'phase'='CANDIDATE_VERIFIED_AWAITING_EXACT_APPROVAL'
    and item->>'independent_source_proof_verified'='true'
    and item->>'capability_installation_authorized'='false')<>1
 then raise exception 'NATIVE263_CANARY_ORIGINAL_SHIFT_WARRANT_INVALID'; end if;
 select * into j from reality_internal.riley_unattended_repair_originals_v1
 where original_work_id='work:873a6e74fd14c6beacc9042dd8021dfc';
 if not found or j.shift_id::text IS DISTINCT FROM g->>'shift_id'
  or j.owner_id::text IS DISTINCT FROM g->>'owner_id'
  or j.phase IS DISTINCT FROM 'CANDIDATE_VERIFIED_AWAITING_EXACT_APPROVAL'
  or j.installed is distinct from false
  or j.production_changed is distinct from false
  or j.exact_approval_receipt_ref is not null
  or j.original_settlement_receipt_ref is not null
  or j.candidate_commit_sha IS DISTINCT FROM 'e44ee294f21c73803a2bcdb5a9cb487f0f80fc85'
  or j.candidate_artifact_sha256<>
    'sha256:459e2bbe9a9d9c7037c87542a9cdbebf06f77a6d368d72769c79fdbef7947f48'
 then raise exception 'NATIVE263_CANARY_SOURCE_OR_OWNER_CONTEXT_CHANGED'; end if;
 insert into reality_internal.native263_contents_canary_probes_v1 (
  probe_key,original_work_id,shift_id,state)
 values ('native263-isolated-github-contents-canary-20261112',
  'work:873a6e74fd14c6beacc9042dd8021dfc',
  '9460cfff-937a-4105-9093-2e41ab39a950','CLAIMED')
 on conflict do nothing returning * into v;
 inserted:=found;
 if not inserted then
  select * into v from reality_internal.native263_contents_canary_probes_v1
  where probe_key='native263-isolated-github-contents-canary-20261112';
 end if;
 return pg_catalog.jsonb_build_object(
  'status',case when inserted then 'ONE_INERT_CANARY_WRITE_PROBE_CLAIMED'
   else 'ALREADY_CLAIMED_OR_RECORDED_NEVER_REPOST' end,
  'state',v.state,'result_status',v.result_status,
  'github_http_status',v.github_http_status,
  'provider_commit_sha',v.provider_commit_sha,
  'provider_blob_sha',v.provider_blob_sha,
  'original_work_id',v.original_work_id,'shift_id',v.shift_id,
  'installation_authorized',false,'original_job_completed',false,
  'production_changed',false);
end $fn$;

create or replace function public.reality_claim_native263_contents_canary_v2()
returns jsonb language plpgsql security invoker set search_path='' as $fn$
declare
 g jsonb; j reality_internal.riley_unattended_repair_originals_v1%rowtype;
 v reality_internal.native263_contents_canary_probes_v2%rowtype;
 inserted boolean:=false;
begin
 if current_user<>'service_role' then
  raise exception 'NATIVE263_CANARY_SERVICE_ROLE_REQUIRED';
 end if;
 g:=public.reality_read_current_shift_execution_graph_v1();
 if g->>'status' IS DISTINCT FROM 'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED'
  or g->>'shift_id' IS DISTINCT FROM '9460cfff-937a-4105-9093-2e41ab39a950'
  or g->>'execution_scope_from_owner_warrant_only' IS DISTINCT FROM 'true'
  or g->>'completion_bound' IS DISTINCT FROM 'true'
  or g->>'installation_authorized' IS DISTINCT FROM 'false'
  or g->>'production_changed' IS DISTINCT FROM 'false'
  or (select count(*) from pg_catalog.jsonb_array_elements(g->'jobs') item
   where item->>'original_work_id'='work:873a6e74fd14c6beacc9042dd8021dfc'
    and item->>'original_kind'='REAL_ENGINEERING_REPAIR_ORIGINAL'
    and item->>'source_ref'='https://github.com/maloney2323/Reality/issues/263'
    and item->>'phase'='CANDIDATE_VERIFIED_AWAITING_EXACT_APPROVAL'
    and item->>'independent_source_proof_verified'='true'
    and item->>'capability_installation_authorized'='false')<>1
 then raise exception 'NATIVE263_CANARY_ORIGINAL_SHIFT_WARRANT_INVALID'; end if;
 select * into j from reality_internal.riley_unattended_repair_originals_v1
 where original_work_id='work:873a6e74fd14c6beacc9042dd8021dfc';
 if not found or j.shift_id::text IS DISTINCT FROM g->>'shift_id'
  or j.owner_id::text IS DISTINCT FROM g->>'owner_id'
  or j.phase IS DISTINCT FROM 'CANDIDATE_VERIFIED_AWAITING_EXACT_APPROVAL'
  or j.installed is distinct from false
  or j.production_changed is distinct from false
  or j.exact_approval_receipt_ref is not null
  or j.original_settlement_receipt_ref is not null
  or j.candidate_commit_sha IS DISTINCT FROM 'e44ee294f21c73803a2bcdb5a9cb487f0f80fc85'
  or j.candidate_artifact_sha256<>
    'sha256:459e2bbe9a9d9c7037c87542a9cdbebf06f77a6d368d72769c79fdbef7947f48'
 then raise exception 'NATIVE263_CANARY_SOURCE_OR_OWNER_CONTEXT_CHANGED'; end if;
 insert into reality_internal.native263_contents_canary_probes_v2 (
  probe_key,original_work_id,shift_id,state)
 values ('native263-isolated-github-contents-canary-v2-20261112',
  'work:873a6e74fd14c6beacc9042dd8021dfc',
  '9460cfff-937a-4105-9093-2e41ab39a950','CLAIMED')
 on conflict do nothing returning * into v;
 inserted:=found;
 if not inserted then
  select * into v from reality_internal.native263_contents_canary_probes_v2
  where probe_key='native263-isolated-github-contents-canary-v2-20261112';
 end if;
 return pg_catalog.jsonb_build_object(
  'status',case when inserted then 'ONE_INERT_CANARY_WRITE_PROBE_CLAIMED'
   else 'ALREADY_CLAIMED_OR_RECORDED_NEVER_REPOST' end,
  'state',v.state,'result_status',v.result_status,
  'github_http_status',v.github_http_status,
  'provider_commit_sha',v.provider_commit_sha,
  'provider_blob_sha',v.provider_blob_sha,
  'original_work_id',v.original_work_id,'shift_id',v.shift_id,
  'installation_authorized',false,'original_job_completed',false,
  'production_changed',false);
end $fn$;

create or replace function public.reality_claim_native263_preview_auto_deploy_probe_v1(
 p_preview_head_sha text
) returns jsonb language plpgsql security invoker set search_path='' as $fn$
declare
 g jsonb; j reality_internal.riley_unattended_repair_originals_v1%rowtype;
 w reality_internal.native263_exact_install_warrants_v1%rowtype;
 c reality_internal.native263_preview_auto_deploy_probes_v1%rowtype;
 inserted boolean:=false;
begin
 if current_user<>'service_role' then
  raise exception 'AUTO_DEPLOY_PROBE_TRUSTED_SERVICE_ONLY';end if;
 if coalesce(p_preview_head_sha,'') !~ '^[a-f0-9]{40}$' then
  raise exception 'AUTO_DEPLOY_PREVIEW_HEAD_SHA_REQUIRED';end if;
 g:=public.reality_read_current_shift_execution_graph_v1();
 if g->>'status' IS DISTINCT FROM 'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED'
  or g->>'owner_id' IS DISTINCT FROM '85eeae0b-2988-43c4-b20c-590fb51da70d'
  or g->>'shift_id' IS DISTINCT FROM '9460cfff-937a-4105-9093-2e41ab39a950'
  or g->>'completion_bound' IS DISTINCT FROM 'true'
  or g->>'execution_scope_from_owner_warrant_only' IS DISTINCT FROM 'true'
  or g->>'installation_authorized' IS DISTINCT FROM 'false'
  or g->>'production_changed' IS DISTINCT FROM 'false'
  or (select count(*) from pg_catalog.jsonb_array_elements(g->'jobs') x
   where x->>'original_work_id'='work:873a6e74fd14c6beacc9042dd8021dfc'
    and x->>'phase'='CANDIDATE_VERIFIED_AWAITING_EXACT_APPROVAL'
    and x->>'independent_source_proof_verified'='true'
    and x->>'source_ref'='https://github.com/maloney2323/Reality/issues/263')<>1
 then raise exception 'AUTO_DEPLOY_ORIGINAL_OWNER_WARRANT_DRIFT';end if;
 select * into j from reality_internal.riley_unattended_repair_originals_v1
 where original_work_id='work:873a6e74fd14c6beacc9042dd8021dfc';
 if not found or j.owner_id::text IS DISTINCT FROM g->>'owner_id'
  or j.shift_id::text IS DISTINCT FROM g->>'shift_id'
  or j.installed is distinct from false
  or j.production_changed is distinct from false
  or j.exact_approval_receipt_ref is not null
  or j.original_settlement_receipt_ref is not null
  or j.candidate_commit_sha IS DISTINCT FROM 'e44ee294f21c73803a2bcdb5a9cb487f0f80fc85'
 then raise exception 'AUTO_DEPLOY_EXACT_UNINSTALLED_ORIGINAL_REQUIRED';end if;
 select * into w from reality_internal.native263_exact_install_warrants_v1
 where original_work_id=j.original_work_id;
 if not found or w.owner_id IS DISTINCT FROM j.owner_id or w.shift_id IS DISTINCT FROM j.shift_id
  or w.state IS DISTINCT FROM 'STAGED_UNAPPROVED'
  or w.approval_receipt_id is not null
  or w.owner_approved_at is not null
  or w.installed_commit_sha is not null
  or w.deployment_id is not null
  or w.original_final_receipt_id is not null
  or w.exact_target_branch IS DISTINCT FROM 'reality/isolated-openai-governance-gateway-20261108'
  or w.expected_preinstall_blob_sha IS DISTINCT FROM 'aaf22a1f69a2c3e91e18641cf1ef40d16a563bc0'
 then raise exception 'AUTO_DEPLOY_EXACT_UNAPPROVED_INSTALL_WARRANT_REQUIRED';end if;
 if not exists (
  select 1 from reality_internal.native263_contents_canary_probes_v2
  where probe_key='native263-isolated-github-contents-canary-v2-20261112'
   and state='VERIFIED' and result_status='WRITE_READBACK_VERIFIED'
   and github_http_status=201
 ) then raise exception 'AUTO_DEPLOY_GOVERNED_GITHUB_WRITE_NOT_PROVEN';end if;
 insert into reality_internal.native263_preview_auto_deploy_probes_v1(
   probe_key,original_work_id,shift_id,preview_before_sha)
 values ('native263-active-preview-auto-deploy-20261112',
  j.original_work_id,j.shift_id,p_preview_head_sha)
 on conflict do nothing returning * into c;
 inserted:=found;
 if not inserted then
  select * into c from reality_internal.native263_preview_auto_deploy_probes_v1
  where probe_key='native263-active-preview-auto-deploy-20261112';
 end if;
 return pg_catalog.jsonb_build_object(
  'status',case when inserted then
   'EXACT_INERT_ACTIVE_PREVIEW_DEPLOY_PROBE_CLAIMED'
   else 'EXISTING_ACTIVE_PREVIEW_PROBE_FENCED_NO_REPOST' end,
  'original_work_id',c.original_work_id,'shift_id',c.shift_id,
  'preview_before_sha',c.preview_before_sha,'state',c.state,
  'result_status',c.result_status,'provider_commit_sha',c.provider_commit_sha,
  'provider_http_status',c.provider_http_status,
  'installation_authorized',false,'source_installed',false,
  'original_job_completed',false,'production_changed',false);
end $fn$;
