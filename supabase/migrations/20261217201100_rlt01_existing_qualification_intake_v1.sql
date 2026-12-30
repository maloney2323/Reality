-- Preview-only caller. Stage ONE observed owner request as a qualification
-- candidate in the existing inbox. This is not an admitted/claimed original,
-- a signed review packet, a release approval, or a shift/wake.
create or replace function public.reality_read_stage_rlt01_qualification_intake_v1(
 p_owner_id uuid,p_expected_scope text
) returns jsonb language plpgsql set search_path to ''
as $function$
declare
 binding constant text := '5e49fa57af8e123c0e5609ee51651eec0f98980574d05d3199711e5279353421';
 source_pin constant text := 'b0dd359e90079c7d8fae3874f18f56e61ee0f42ec3415f6ad5603e9703060076';
 scope_pin constant text := 'RLT-01|txqgqqievsttobujcsli|31507c66c3593638b75aeddc0d93cefcda064b50|5bee2c738c3943b3093154ecf99fe21d4c86c348|335b7673a69d6325d77d3ddfa977fdd54f40fd1a|test/reality-signed-original-lineage-no-replay-v1.test.js|57339a5fd80b085f6bf678a4aefc8f284b33a3f6';
 family constant text := 'ISOLATED_RELEASE_READINESS';
 intent_state constant text := 'PINNED_OWNER_SCOPE_VERIFIED';
 qualification constant text := 'NEEDS_INDEPENDENT_ISOLATED_READINESS_QUALIFICATION';
 next_step constant text := 'QUALIFY_EXISTING_SIGNED_WORKER_AND_INDEPENDENT_VERIFIER_BEFORE_APPROVAL';
 plan_ref constant text := 'github:maloney2323/Reality:31507c66c3593638b75aeddc0d93cefcda064b50:docs/reality-isolated-same-shift-rehearsal-v1.md';
 fingerprint text;
 seen_at timestamptz;
 item reality_internal.owner_continuous_qualification_inbox_v1%rowtype;
 result text;
begin
 if current_user<>'service_role' or p_owner_id is null or
    pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
     'reality:rlt-01:scope-owner:v1|'||p_owner_id::text,'UTF8')),'hex')<>binding
 then raise exception 'RLT01_VERIFIED_OWNER_REQUIRED'; end if;
 select m.created_at into strict seen_at
 from public.reality_chat_messages m
 where m.user_id=p_owner_id and m.role='user' and
  pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.concat_ws('|',
   m.user_id,m.conversation_id,m.request_id,'supabase:reality_chat_messages:'||m.id,m.content),'UTF8')),'hex')=source_pin;
 fingerprint:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   'reality:rlt01:qualification-intake:v1|'||scope_pin||'|'||p_owner_id::text||'|'||source_pin,
  'UTF8')),'hex');
 if p_expected_scope is not null and p_expected_scope is distinct from fingerprint
 then raise exception 'RLT01_SCOPE_CHANGED_NO_REGISTRATION'; end if;
 if p_expected_scope is not null then
  insert into reality_internal.owner_continuous_qualification_inbox_v1
    (owner_id,intake_family,intake_key,source_ref,title,source_state,evidence_fingerprint,
     qualification_state,next_action,terminal_observation,source_observed_at)
   values(p_owner_id,family,'RLT-01',plan_ref,'RLT-01: Reality release-readiness check',
    intent_state,fingerprint,qualification,next_step,false,seen_at)
   on conflict(owner_id,intake_family,intake_key) do nothing;
 end if;
 select * into item from reality_internal.owner_continuous_qualification_inbox_v1 i
  where i.owner_id=p_owner_id and i.intake_family=family and i.intake_key='RLT-01';
 if not found then
  if p_expected_scope is not null then raise exception 'RLT01_INBOX_WRITE_UNVERIFIED'; end if;
  result:='RLT01_EXACT_SCOPE_READY_TO_REGISTER';
 elsif item.evidence_fingerprint is distinct from fingerprint or
       item.source_ref is distinct from plan_ref or
       item.source_state is distinct from intent_state or
       item.qualification_state is distinct from qualification or
       item.next_action is distinct from next_step or item.terminal_observation is distinct from false or
       item.source_observed_at is distinct from seen_at then
  raise exception 'RLT01_EXISTING_INBOX_SCOPE_CHANGED_NO_REPLAY';
 else
  result:='RLT01_CANDIDATE_REGISTERED_AWAITING_QUALIFICATION';
 end if;
 return pg_catalog.jsonb_build_object('status',result,'owner_id',p_owner_id,
  'job_id','RLT-01','scope_fingerprint',fingerprint,'gate',next_step,
  'owner_approval_ready',false,'new_original_admitted',false,'shift_started',false,
  'execution_authorized',false,'installation_authorized',false,'production_changed',false);
end $function$;
revoke all on function public.reality_read_stage_rlt01_qualification_intake_v1(uuid,text)
 from public,anon,authenticated;
grant execute on function public.reality_read_stage_rlt01_qualification_intake_v1(uuid,text)
 to service_role;
