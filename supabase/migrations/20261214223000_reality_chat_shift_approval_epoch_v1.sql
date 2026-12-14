-- The Chat route alone invokes this extension of the existing completion
-- shift controller. Deploy only to the isolated benchmark candidate.
begin;

create or replace function public.reality_authorize_current_chat_employee_shift_v1(
 p_owner_id uuid,p_conversation_id uuid,p_request_id uuid,p_user_message_id uuid,
 p_user_message_revision bigint,p_goal_revision bigint,p_goal_event_id uuid,
 p_fingerprint text,p_source_observed_at timestamptz,p_start_at timestamptz,p_steps jsonb
) returns jsonb language plpgsql volatile security invoker set search_path='' as $fn$
declare e record;
begin
 if current_user<>'service_role' then raise exception 'CHAT_SHIFT_SERVICE_ROLE_ONLY';end if;
 if p_owner_id is null or p_conversation_id is null or p_request_id is null or p_user_message_id is null
  or coalesce(p_user_message_revision,0)<1 or p_goal_revision is null or p_goal_revision<0
  or coalesce(p_fingerprint,'') !~ '^sha256:[a-f0-9]{64}$'
 then return jsonb_build_object('status','CHAT_SHIFT_PROPOSAL_BINDING_REQUIRED');end if;

 -- Same lock, same transaction as the underlying approval. The existing
 -- after-insert trigger advances this epoch before a new user turn can commit.
 -- The controller still acquires its existing owner-wide duplicate lock.
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
  'reality-goal-pub-v1:'||p_owner_id::text||':'||p_conversation_id::text,0));
 select * into e from public.reality_read_execution_epoch(p_owner_id,p_conversation_id);
 if not found or e.latest_user_request_id is distinct from p_request_id
  or e.user_message_revision is distinct from p_user_message_revision
  or e.goal_revision is distinct from p_goal_revision
  or e.goal_transition_event_id is distinct from p_goal_event_id
  or not exists(select 1 from public.reality_chat_messages m
   where m.id=p_user_message_id and m.user_id=p_owner_id and m.conversation_id=p_conversation_id
    and m.request_id=p_request_id and m.role='user')
 then return jsonb_build_object('status','CHAT_SHIFT_PROPOSAL_SUPERSEDED');end if;

 return public.reality_authorize_employee_completion_shift_v1(p_owner_id,p_fingerprint,
  p_source_observed_at,p_start_at,p_steps);
end $fn$;
revoke all on function public.reality_authorize_current_chat_employee_shift_v1(
 uuid,uuid,uuid,uuid,bigint,bigint,uuid,text,timestamptz,timestamptz,jsonb) from public,anon,authenticated;
grant execute on function public.reality_authorize_current_chat_employee_shift_v1(
 uuid,uuid,uuid,uuid,bigint,bigint,uuid,text,timestamptz,timestamptz,jsonb) to service_role;
commit;
