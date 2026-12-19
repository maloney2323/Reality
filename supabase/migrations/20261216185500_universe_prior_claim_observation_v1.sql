-- Read historical provider proof through the exact active owner-discovery
-- claim. No previous model question or inference is promoted to evidence.
create or replace function public.reality_read_claim_prior_inquiry_observation_v1(
 p_claim_id uuid,p_owner_id uuid)
returns jsonb language plpgsql security invoker set search_path='' as $body$
declare result jsonb;
begin
 if current_user<>'service_role' or p_owner_id is null or p_claim_id is null then
  raise exception 'INQUIRY_PRIOR_OBSERVATION_EXACT_SERVICE_CLAIM_REQUIRED';
 end if;
 select pg_catalog.jsonb_build_object(
  'status','PRIOR_INQUIRY_PROVIDER_OBSERVATION_READ_ONLY',
  'owner_id',c.owner_id,'claim_id',c.claim_id,'employee',c.employee,'source_ref',c.source_ref,
  'prior_claim_id',p.claim_id,'proof_ref',p.provider_proof_sha256,
  'head_sha',p.source_head_sha,'known_at',p.provider_checked_at,'execution_authorized',false)
 into result
 from reality_internal.employee_temporal_inquiries_v1 c
 join lateral (
  select t.claim_id,t.provider_proof_sha256,t.source_head_sha,t.provider_checked_at
  from reality_internal.employee_temporal_inquiries_v1 t
  where t.owner_id=c.owner_id and t.employee=c.employee and t.source_ref=c.source_ref
   and t.evidence_sha256<>c.evidence_sha256 and t.phase='RECORDED'
   and t.finished_at<=c.claimed_at and t.provider_checked_at<=c.claimed_at
   and t.provider_proof_sha256 ~ '^sha256:[a-f0-9]{64}$'
  order by t.provider_checked_at desc,t.claim_id
  limit 1
 ) p on true
 where c.owner_id=p_owner_id and c.claim_id=p_claim_id and c.phase='CLAIMED';
 return result;
end $body$;
revoke execute on function public.reality_read_claim_prior_inquiry_observation_v1(uuid,uuid)
 from public,anon,authenticated;
grant execute on function public.reality_read_claim_prior_inquiry_observation_v1(uuid,uuid)
 to service_role;
