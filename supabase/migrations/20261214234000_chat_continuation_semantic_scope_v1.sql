-- Replace the legacy lexical gate, without changing RPC privileges, warrant, or receipt handling.
CREATE OR REPLACE FUNCTION public.reality_dispatch_existing_chat_maintenance_shift_v1(p_owner_id uuid, p_conversation_id uuid, p_request_id uuid, p_intent jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
 v_message record;v_shift record;v_existing record;
 v_created uuid;v_scope_count integer;
 v_source_sha256 text;
begin
 if current_user<>'service_role' or p_owner_id is null or
    p_conversation_id is null or p_request_id is null then
  raise exception 'CHAT_EXISTING_SHIFT_SIGNED_SERVICE_REQUIRED';
 end if;
 select m.id,m.content,m.created_at into v_message
 from public.reality_chat_messages m
 where m.user_id=p_owner_id and m.conversation_id=p_conversation_id
  and m.request_id=p_request_id and m.role='user' limit 1;
 if found then
  v_source_sha256:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(v_message.content,'UTF8')),'hex');
 end if;
 if v_source_sha256 is null or
    length(v_message.content)>6000 or
    NOT coalesce(
       pg_catalog.jsonb_typeof(p_intent)='object'
       AND p_intent->>'kind'='WORK_REQUEST'
       AND p_intent->>'capability_id'='governed-existing-shift-continuation'
       AND p_intent->'explicit_request'='true'::jsonb
       AND p_intent->>'source_ref'='supabase:reality_chat_messages:'||v_message.id::text
       AND p_intent->>'request_id'=p_request_id::text
       AND p_intent->>'continuation_scope'='EXISTING_SHIFT_ONLY'
       AND p_intent->>'continuation_scope_review'='FULL_TURN_AGREED'
       AND p_intent->>'source_sha256'=v_source_sha256
       AND char_length(p_intent->>'source_quote') BETWEEN 1 AND 500
       AND pg_catalog.btrim(p_intent->>'source_quote')<>''
       AND pg_catalog.strpos(v_message.content,p_intent->>'source_quote')>0
       AND NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_object_keys(
           CASE WHEN pg_catalog.jsonb_typeof(p_intent)='object' THEN p_intent ELSE '{}'::jsonb END) AS k
           WHERE k NOT IN ('kind','capability_id','explicit_request','source_ref','request_id','source_quote','continuation_scope','continuation_scope_review','source_sha256')),
       false) then
  return jsonb_build_object('status','CHAT_EXISTING_SHIFT_EXPLICIT_SIGNED_COMMAND_REQUIRED',
   'installation_authorized',false,'production_changed',false,
   'original_job_completed',false,'new_shift_started',false);
 end if;
 -- The scoped interpretation binds the whole saved instruction, not a
 -- safe-looking clause alone. It supplies no execution or install authority.
 select s.shift_id,s.owner_id,s.authorized_at,w.source_scope into v_shift
 from reality_internal.governed_employee_shifts_v1 s
 join reality_internal.governed_employee_completion_warrants_v1 w
  on w.shift_id=s.shift_id and w.owner_id=s.owner_id
   and w.plan_fingerprint=s.plan_fingerprint
 where s.owner_id=p_owner_id and s.authorized_at is not null
  and s.closed_at is null and s.planned_start_at<=clock_timestamp()
  and s.planned_end_at='infinity'::timestamptz
  and s.status in ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  and w.state='ACTIVE'
  and w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
  and jsonb_typeof(w.source_scope)='array'
  and jsonb_array_length(w.source_scope) between 1 and 4
 order by s.planned_start_at limit 2;
 if not found then
  return jsonb_build_object('status','CHAT_EXISTING_SHIFT_NO_AUTHORIZED_MAINTENANCE_WARRANT',
   'installation_authorized',false,'production_changed',false,
   'original_job_completed',false,'new_shift_started',false);
 end if;
 if (select count(*) from reality_internal.governed_employee_shifts_v1 s
     join reality_internal.governed_employee_completion_warrants_v1 w
      on w.shift_id=s.shift_id and w.owner_id=s.owner_id
     where s.owner_id=p_owner_id and s.authorized_at is not null
      and s.closed_at is null and s.planned_end_at='infinity'::timestamptz
      and w.state='ACTIVE'
      and w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS')<>1 then
  return jsonb_build_object('status','CHAT_EXISTING_SHIFT_AMBIGUOUS_AUTHORIZED_SCOPE',
   'installation_authorized',false,'production_changed',false,
   'original_job_completed',false,'new_shift_started',false);
 end if;
 select count(*) into v_scope_count
 from pg_catalog.jsonb_array_elements(v_shift.source_scope) AS item(entry)
 join reality_internal.owner_internal_maintenance_jobs_v1 m
   on m.incident_id::text=item.entry->>'maintenance_id'
   and m.owner_id=p_owner_id
   and m.source_ref=item.entry->>'source_ref'
   and m.origin_shift_id::text=item.entry->>'origin_shift_id'
   and m.independent_review_receipt_sha256=
      item.entry->>'independent_review_receipt_sha256'
 where m.original_job_completed=false and m.production_changed=false;
 if v_scope_count<>jsonb_array_length(v_shift.source_scope) then
  return jsonb_build_object('status','CHAT_EXISTING_SHIFT_MAINTENANCE_SCOPE_DRIFT',
   'installation_authorized',false,'production_changed',false,
   'original_job_completed',false,'new_shift_started',false);
 end if;
 -- An authenticated continuation is a durable intent, not a worker lease.
 -- Preserve the original request and let the existing independent qualifier
 -- and governed-event broker decide if any work is currently permitted.
 if v_message.created_at<v_shift.authorized_at or not exists(
   select 1 from reality_internal.chat_work_handoffs_v1 h
   where h.message_id=v_message.id and h.owner_id=p_owner_id
    and h.conversation_id=p_conversation_id and h.request_id=p_request_id
    and h.message_sha256=v_source_sha256
    and h.created_at>=v_shift.authorized_at
 ) then
  return jsonb_build_object('status','CHAT_EXISTING_SHIFT_SAVED_SOURCE_UNVERIFIED',
   'installation_authorized',false,'production_changed',false,
   'original_job_completed',false,'new_shift_started',false);
 end if;
 insert into reality_internal.owner_chat_existing_shift_wakes_v1(
  owner_id,conversation_id,request_id,shift_id,chat_source_ref)
 values(p_owner_id,p_conversation_id,p_request_id,v_shift.shift_id,
  'supabase:reality_chat_messages:'||v_message.id::text)
 on conflict do nothing returning owner_id into v_created;
 select w.shift_id,w.conversation_id,w.chat_source_ref,w.network_request_id
 into v_existing from reality_internal.owner_chat_existing_shift_wakes_v1 w
 where w.owner_id=p_owner_id and w.request_id=p_request_id;
 if not found or v_existing.shift_id<>v_shift.shift_id
  or v_existing.conversation_id<>p_conversation_id
  or v_existing.chat_source_ref<>'supabase:reality_chat_messages:'||v_message.id::text
 then raise exception 'CHAT_EXISTING_SHIFT_CONTINUATION_IDENTITY_MISMATCH';end if;
 return jsonb_build_object(
  'status','CHAT_EXISTING_SHIFT_CONTINUATION_INTENT_RECORDED',
  'owner_id',p_owner_id,'shift_id',v_shift.shift_id,'request_id',p_request_id,
  'source_ref',v_existing.chat_source_ref,
  'intent_recorded',true,'wake_enqueued',false,
  'worker_execution_verified',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false,
  'original_job_completed',false,'new_shift_started',false);
end $function$;
REVOKE ALL ON FUNCTION public.reality_dispatch_existing_chat_maintenance_shift_v1(uuid,uuid,uuid,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reality_dispatch_existing_chat_maintenance_shift_v1(uuid,uuid,uuid,jsonb) TO service_role;
