-- Benchmark candidate only. Retain the saved recovery receipt and all
-- one-use, qualification, reconciliation and authority rules. A deadline
-- expiry is not proof that a network request had no effect.
DO $patch$
DECLARE body text:=pg_catalog.pg_get_functiondef(
 'public.reality_read_fresh_recovery_release_direction_v1(uuid,uuid,text,text,uuid,text,bigint)'::regprocedure);
BEGIN
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(body,'UTF8')),'hex')<>'276bfcfbdfb422f2d86a17529584d16680cd3e041fc848dd4bf40d19d8e3911f'
 THEN RAISE EXCEPTION 'FRESH_RECOVERY_DIRECTION_BASELINE_CHANGED';END IF;
 body:=pg_catalog.replace(body,$from$DECLARE n integer; v jsonb;$from$,
 $to$DECLARE n integer; v jsonb; expired_preparation boolean;$to$);
 body:=pg_catalog.replace(body,
 $from$SELECT count(*)::integer,pg_catalog.jsonb_agg(x.gate)->0 INTO n,v
 FROM (SELECT r.activation_dispatch->'fresh_recovery_preparation_gate' AS gate$from$,
 $to$SELECT count(*)::integer,pg_catalog.jsonb_agg(x.gate)->0,pg_catalog.bool_and(x.expired_preparation) INTO n,v,expired_preparation
 FROM (SELECT r.activation_dispatch->'fresh_recovery_preparation_gate' AS gate,
  (r.state='PREPARED' AND r.expires_at<=pg_catalog.statement_timestamp()
   AND r.approved_at IS NULL AND r.claimed_at IS NULL AND r.provider_alias_observed_at IS NULL) AS expired_preparation$to$);
 body:=pg_catalog.replace(body,$from$ RETURN v||pg_catalog.jsonb_build_object('owner_id',p_owner_id,'shift_id',p_shift_id,$from$,
 $to$ IF expired_preparation IS TRUE AND v->>'status'='FOLLOW_EXISTING_SUCCESSOR_NO_DUPLICATE' THEN
  v:=v||pg_catalog.jsonb_build_object('status','EXPIRED_SUCCESSOR_RECONCILIATION_REQUIRED_NO_REPLAY',
   'retained_gate_status','FOLLOW_EXISTING_SUCCESSOR_NO_DUPLICATE','successor_deadline_elapsed',true,
   'next_governed_action','INDEPENDENTLY_RECONCILE_EXACT_EXPIRED_SUCCESSOR',
   'provider_effect_absence_verified',false,'read_only',true,'preparation_authorized',false,
   'execution_authorized',false,'installation_authorized',false,'replay_authorized',false);
 END IF;
 RETURN v||pg_catalog.jsonb_build_object('owner_id',p_owner_id,'shift_id',p_shift_id,$to$);
 IF pg_catalog.strpos(body,'INDEPENDENTLY_RECONCILE_EXACT_EXPIRED_SUCCESSOR')=0
  OR pg_catalog.strpos(body,'pg_catalog.bool_and(x.expired_preparation)')=0
 THEN RAISE EXCEPTION 'FRESH_RECOVERY_DIRECTION_PATCH_INCOMPLETE';END IF;
 EXECUTE body;
END $patch$;
