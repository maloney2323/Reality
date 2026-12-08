\set ON_ERROR_STOP on
BEGIN;
DO $roles$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role;END IF;
END $roles$;
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(
 owner_id uuid,shift_id uuid,request_id uuid,runtime_scope jsonb,activation_dispatch jsonb,prepared_at timestamptz,
 state text,expires_at timestamptz,approved_at timestamptz,claimed_at timestamptz,provider_alias_observed_at timestamptz);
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

\ir ../sql/reality-fresh-recovery-successor-readback-v1.sql
DO $case$
DECLARE o uuid:=gen_random_uuid();s uuid:=gen_random_uuid();r uuid:=gen_random_uuid();root uuid:=gen_random_uuid();
 work text:='work:'||repeat('a',32);src text:='https://github.com/example/example/pull/18';h text:='sha256:'||repeat('b',64);
 scope jsonb;dispatch jsonb;result jsonb;
BEGIN
 scope:=jsonb_build_object('original_work_id',work,'source_ref',src,'continuity_root_id',root,'continuity_head_sha256',h,'continuity_revision',7);
 dispatch:=jsonb_build_object('state','QUEUED','fresh_recovery_preparation_gate',jsonb_build_object(
  'status','FOLLOW_EXISTING_SUCCESSOR_NO_DUPLICATE','request_id',r,'qualification_demand_sha256',h,
  'read_only',true,'preparation_authorized',false,'execution_authorized',false,'installation_authorized',false,'replay_authorized',false),
  'fresh_recovery_qualification_demand',jsonb_build_object('receipt_sha256',h));
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
 VALUES(o,s,r,scope,dispatch,now(),'PREPARED',now()+interval '1 minute',NULL,NULL,NULL);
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
 IF public.reality_read_fresh_recovery_release_direction_v1(o,s,work,src,root,h,8)->>'status'
  IS DISTINCT FROM 'NO_EXACT_FRESH_RECOVERY_DIRECTION'
 THEN RAISE EXCEPTION 'STALE_SCOPE_ACCEPTED';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET claimed_at=now() WHERE request_id=r;
 IF public.reality_read_fresh_recovery_release_direction_v1(o,s,work,src,root,h,7)->>'status'
  IS DISTINCT FROM 'FOLLOW_EXISTING_SUCCESSOR_NO_DUPLICATE'
 THEN RAISE EXCEPTION 'CLAIMED_SUCCESSOR_WAS_RECLASSIFIED_FROM_EXPIRY_ALONE';END IF;
END $case$;
ROLLBACK;
