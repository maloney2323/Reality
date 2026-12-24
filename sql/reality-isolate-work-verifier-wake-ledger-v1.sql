-- Passive candidate only. Existing exact Work grants remain untouched.
BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres'
 OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR to_regclass('reality_internal.isolate_work_verifier_issued_scope_v1') IS NULL
 OR to_regprocedure('reality_internal.is_current_issued_work_verifier_policy_v1(uuid,uuid,uuid)') IS NULL
 THEN RAISE EXCEPTION 'EXACT_ISOLATE_WORK_VERIFIER_WAKE_PREREQUISITES_REQUIRED'; END IF;
END $guard$;

-- This is the transport receipt for one existing Work grant, not a new
-- work item, verification verdict, execution approval, or recovery engine.
CREATE TABLE reality_internal.isolate_work_verifier_wake_delivery_v1(
 source_grant_id uuid PRIMARY KEY REFERENCES reality_internal.isolate_work_verifier_issued_scope_v1(source_grant_id),
 sender_deployment_id text NOT NULL,
 recipient_deployment_id text NOT NULL,
 wake_fingerprint text NOT NULL CHECK(wake_fingerprint~'^sha256:[0-9a-f]{64}$'),
 staged_at timestamptz NOT NULL,
 acknowledged_at timestamptz,
 CHECK(sender_deployment_id<>recipient_deployment_id),
 CHECK(acknowledged_at IS NULL OR acknowledged_at>=staged_at)
);
ALTER TABLE reality_internal.isolate_work_verifier_wake_delivery_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_work_verifier_wake_delivery_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.reality_exact_work_verifier_wake_delivery_v1(
 p_phase text,p_owner uuid,p_target uuid,p_receipt text,p_sender text,p_recipient text,p_policy text,p_intent uuid,p_fingerprint text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $rpc$
DECLARE grant_id uuid; fingerprint text; existing reality_internal.isolate_work_verifier_wake_delivery_v1%ROWTYPE;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR coalesce(p_phase,'') NOT IN ('stage','ack')
 OR p_owner IS NULL OR p_target IS NULL
 OR coalesce(p_receipt,'')!~'^sha256:[0-9a-f]{64}$'
 OR coalesce(p_policy,'')!~'^sha256:[0-9a-f]{64}$'
 OR coalesce(p_sender,'')!~'^dpl_[A-Za-z0-9]{8,96}$'
 OR coalesce(p_recipient,'')!~'^dpl_[A-Za-z0-9]{8,96}$'
 OR p_sender=p_recipient
 OR (p_phase='stage' AND (p_intent IS NOT NULL OR p_fingerprint IS NOT NULL))
 OR (p_phase='ack' AND (p_intent IS NULL OR coalesce(p_fingerprint,'')!~'^sha256:[0-9a-f]{64}$'))
 THEN RETURN NULL; END IF;

 SELECT i.source_grant_id INTO grant_id
 FROM reality_internal.isolate_work_verifier_issued_scope_v1 i
 JOIN reality_internal.archived_work_event_approval_v1 l
 ON (l.event_id,l.owner_id,l.approval_receipt_sha256)=(i.original_event_id,i.owner_id,i.batch_approval_receipt_sha256)
 WHERE (i.owner_id,i.target_event_id,i.target_receipt_sha256,i.readiness_sha256,l.deployment_id)
   =(p_owner,p_target,p_receipt,p_policy,p_sender)
 FOR SHARE OF i,l NOWAIT;
 IF NOT FOUND OR reality_internal.is_current_issued_work_verifier_policy_v1(p_owner,p_target,grant_id) IS DISTINCT FROM true
 THEN RETURN NULL; END IF;

 -- Match the existing signed sender's canonical route fingerprint, including
 -- fixed zero for retry identity; every interpolated string is shape-bound.
 fingerprint:='sha256:'||encode(sha256(convert_to(concat(
  '[',to_json('reality-exact-work-verifier-wake-v1'::text)::text,',',to_json(p_sender)::text,',',
  to_json(p_recipient)::text,',',to_json(p_policy)::text,',',to_json(p_owner::text)::text,',',
  to_json(p_target::text)::text,',',to_json(p_receipt)::text,',0]'),'UTF8')),'hex');
 IF p_phase='ack' AND (p_intent IS DISTINCT FROM grant_id OR p_fingerprint IS DISTINCT FROM fingerprint)
 THEN RETURN NULL; END IF;
 IF p_phase='stage' THEN
  INSERT INTO reality_internal.isolate_work_verifier_wake_delivery_v1(
   source_grant_id,sender_deployment_id,recipient_deployment_id,wake_fingerprint,staged_at)
  VALUES(grant_id,p_sender,p_recipient,fingerprint,clock_timestamp())
  ON CONFLICT(source_grant_id) DO NOTHING;
 END IF;
 SELECT * INTO existing
 FROM reality_internal.isolate_work_verifier_wake_delivery_v1
 WHERE source_grant_id=grant_id AND sender_deployment_id=p_sender
  AND recipient_deployment_id=p_recipient AND wake_fingerprint=fingerprint
 FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;

 -- Only the trusted sender adapter can call ack, after it verifies the
 -- authenticated recipient acknowledgement. This never stores a verdict.
 IF p_phase='ack' AND existing.acknowledged_at IS NULL THEN
  UPDATE reality_internal.isolate_work_verifier_wake_delivery_v1
   SET acknowledged_at=clock_timestamp() WHERE source_grant_id=grant_id
   RETURNING * INTO existing;
 END IF;
 RETURN jsonb_build_object('status',CASE WHEN existing.acknowledged_at IS NULL
  THEN 'VERIFIER_WAKE_PENDING' ELSE 'VERIFIER_WAKE_ACKNOWLEDGED' END,
  'owner_id',p_owner,'target_observation_id',p_target,'target_receipt_sha256',p_receipt,
  'intent_id',grant_id,'wake_fingerprint',fingerprint,
  'verification_received',false,'execution_authorized',false);
END $rpc$;
REVOKE ALL ON FUNCTION public.reality_exact_work_verifier_wake_delivery_v1(text,uuid,uuid,text,text,text,text,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_exact_work_verifier_wake_delivery_v1(text,uuid,uuid,text,text,text,text,uuid,text)
 TO service_role;
COMMIT;
