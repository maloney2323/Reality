BEGIN;
DO $g$ BEGIN
 IF current_user<>'postgres' OR NOT reality_internal.isolated_checkpoint_database_identity_v1() OR
 to_regclass('reality_internal.isolate_work_exact_archive_receipt_v1') IS NULL
 THEN RAISE EXCEPTION 'EXACT_HISTORICAL_WORKER_PREREQUISITES'; END IF;
END $g$;
CREATE TABLE reality_internal.isolate_work_historical_exact_exchange_v1(
 owner_id uuid,inventory_sha256 text,deployment_id text,member_sha256 text,
 approval_sha256 text NOT NULL,archive_sha256 text NOT NULL,request jsonb NOT NULL,
 signed_receipt_sha256 text,result jsonb,PRIMARY KEY(owner_id,inventory_sha256,deployment_id,member_sha256));
ALTER TABLE reality_internal.isolate_work_historical_exact_exchange_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_work_historical_exact_exchange_v1
 FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION public.reality_exact_work_historical_receipt_worker_v1(
 p_action text,p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_member text,p_response jsonb DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $f$
DECLARE a reality_internal.isolate_work_exact_archive_receipt_v1%ROWTYPE;
 b reality_internal.isolate_work_historical_receipt_capability_v1%ROWTYPE;
 x reality_internal.isolate_work_historical_exact_exchange_v1%ROWTYPE;
 c jsonb; sec jsonb; req jsonb; q jsonb; expect jsonb; record_body jsonb; out jsonb;
 canonical text; dg text; seed bytea; deadline bigint; nonce uuid; t timestamptz:=clock_timestamp();
 hold constant jsonb:='{"status":"HISTORICAL_RECEIPT_HOLD","job_readiness_verified":false,"execution_authorized":false,"replay_authorized":false}';
BEGIN
 IF NOT reality_internal.isolated_checkpoint_database_identity_v1() OR p_owner IS NULL
 OR coalesce(p_action,'') NOT IN ('mint','accept')
 OR coalesce(p_member,'')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 c:=reality_internal.read_current_work_archive_intent_v1(p_owner,p_inventory,p_deployment,p_approval);
 IF c->>'status' IS DISTINCT FROM 'CURRENT_EXACT_WORK_ARCHIVE_INTENT' THEN RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.isolate_work_exact_archive_receipt_v1
 WHERE (owner_id,inventory_sha256,deployment_id,approval_receipt_sha256)=(p_owner,p_inventory,p_deployment,p_approval)
 AND manifest_sha256=c->>'manifest_sha256' FOR SHARE NOWAIT;
 IF NOT FOUND OR (SELECT count(*) FROM jsonb_array_elements(a.archived_members) v
  WHERE v->>'disposition'='SETTLED_NO_REPLAY'
  AND 'sha256:'||encode(sha256(convert_to(v->>'source_identity','UTF8')),'hex')=p_member)<>1 THEN RETURN hold; END IF;
 SELECT * INTO b FROM reality_internal.isolate_work_historical_receipt_capability_v1
 WHERE (owner_id,inventory_sha256,deployment_id,manifest_sha256)=(p_owner,p_inventory,p_deployment,a.manifest_sha256)
 AND revoked_at IS NULL AND expires_at>t AND verified_at<=t AND capability_receipt_sha256~'^sha256:[a-f0-9]{64}$' FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN hold; END IF;
 sec:=reality_internal.ppf_employee_delivery_secret_v1(b.vault_key_id);
 IF sec->>'purpose' IS DISTINCT FROM 'EXACT_BENCHMARK_WORK_VERIFIER_V1' OR coalesce(sec->>'seed','')!~'^[a-f0-9]{64}$' THEN RETURN hold; END IF;
 seed:=decode(sec->>'seed','hex');
 SELECT * INTO x FROM reality_internal.isolate_work_historical_exact_exchange_v1
 WHERE (owner_id,inventory_sha256,deployment_id,member_sha256)=(p_owner,p_inventory,p_deployment,p_member) FOR UPDATE NOWAIT;
 IF FOUND AND (x.approval_sha256 IS DISTINCT FROM p_approval OR x.archive_sha256 IS DISTINCT FROM a.archive_receipt_sha256
 OR x.request->>'p_phase' IS DISTINCT FROM 'resolve'
 OR x.request->>'p_key_id' IS DISTINCT FROM b.key_id::text) THEN RETURN hold; END IF;
 IF x.result IS NOT NULL THEN RETURN x.result; END IF;
 req:=x.request;
 IF p_action='mint' AND (req IS NULL OR (req->>'p_expires')::bigint<=extract(epoch FROM t)) THEN
  deadline:=least(floor(extract(epoch FROM least(b.expires_at,(c->>'expires_at')::timestamptz)))::bigint,floor(extract(epoch FROM t))::bigint+45);
  IF deadline<=extract(epoch FROM t) THEN RETURN hold; END IF;
  nonce:=gen_random_uuid();
  req:=jsonb_build_object('p_phase','resolve','p_owner',p_owner,'p_inventory',p_inventory,'p_deployment',p_deployment,
   'p_manifest',a.manifest_sha256,'p_key_id',b.key_id,'p_approval',p_approval,'p_nonce',nonce,'p_expires',deadline,
   'p_member',p_member,'p_original',NULL,'p_receipt',NULL);
  INSERT INTO reality_internal.isolate_work_historical_exact_exchange_v1 VALUES
   (p_owner,p_inventory,p_deployment,p_member,p_approval,a.archive_receipt_sha256,req,NULL,NULL)
  ON CONFLICT(owner_id,inventory_sha256,deployment_id,member_sha256) DO UPDATE SET request=EXCLUDED.request;
 END IF;
 IF req IS NULL OR (req->>'p_expires')::bigint<=extract(epoch FROM clock_timestamp()) THEN RETURN hold; END IF;
 canonical:=concat_ws(chr(10),'reality-work-verifier-receipt-request-v1','resolve','hvkfreoagbrphwghjajw','txqgqqievsttobujcsli',
 p_owner::text,p_inventory,p_deployment,a.manifest_sha256,b.key_id::text,p_approval,req->>'p_nonce',req->>'p_expires',
 p_member,'-','-');
 IF p_action='mint' THEN RETURN jsonb_build_object('status','EXACT_HISTORICAL_RECEIPT_REQUEST_READY',
  'endpoint','https://hvkfreoagbrphwghjajw.supabase.co/rest/v1/rpc/reality_work_verifier_receipt_v1',
  'rpc_args',req||jsonb_build_object('p_mac',encode(extensions.hmac(convert_to(canonical,'UTF8'),seed,'sha256'),'hex')));
 END IF;
 IF jsonb_typeof(p_response) IS DISTINCT FROM 'object' OR octet_length(p_response::text)>16384 THEN RETURN hold; END IF;
 q:=p_response->'payload'; record_body:=q->'evidence';
 expect:=jsonb_build_object('status',q->>'status','source_project_ref','hvkfreoagbrphwghjajw',
 'destination_project_ref','txqgqqievsttobujcsli','owner_id',p_owner,'inventory_sha256',p_inventory,'deployment_id',p_deployment,
 'manifest_sha256',a.manifest_sha256,'key_id',b.key_id,'approval_receipt_sha256',p_approval,'nonce',req->'p_nonce','expires',req->'p_expires',
 'source_scope_sha256',b.source_scope_sha256,'member_sha256',p_member,'original_work_id',q->'original_work_id',
 'benchmark_receipt_id',q->'benchmark_receipt_id','receipt_read',q->'receipt_read','job_readiness_verified',false,'execution_authorized',false);
 IF (q-'evidence') IS DISTINCT FROM expect THEN RETURN hold; END IF;
 IF q->>'status'='HISTORICAL_RECEIPT_HOLD' THEN
  IF q?'evidence' OR q->'receipt_read' IS DISTINCT FROM 'false'::jsonb
  OR q->'original_work_id' IS DISTINCT FROM 'null'::jsonb OR q->'benchmark_receipt_id' IS DISTINCT FROM 'null'::jsonb
  THEN RETURN hold; END IF;
 ELSIF q->>'status'='SIGNED_WORK_HISTORICAL_RECEIPT_READ' THEN
  IF q->'receipt_read' IS DISTINCT FROM 'true'::jsonb OR coalesce(q->>'original_work_id','')!~'^[[:alnum:]_.:/-]{1,255}$'
  OR coalesce(q->>'benchmark_receipt_id','')!~'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
  OR jsonb_typeof(record_body) IS DISTINCT FROM 'object'
  OR (record_body-ARRAY['final_evidence_sha256','outcome','recorded_at'])<>'{}'::jsonb
  OR record_body->>'outcome' IS DISTINCT FROM 'SUCCEEDED'
  OR coalesce(record_body->>'final_evidence_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR nullif(record_body->>'recorded_at','') IS NULL THEN RETURN hold; END IF;
 ELSE RETURN hold; END IF;
 dg:='sha256:'||encode(sha256(convert_to(q::text,'UTF8')),'hex');
 IF dg IS DISTINCT FROM p_response->>'receipt_sha256' OR p_response->>'mac' IS DISTINCT FROM
 encode(extensions.hmac(convert_to(concat_ws(chr(10),'reality-work-verifier-receipt-response-v1',canonical,dg),'UTF8'),seed,'sha256'),'hex')
 OR (req->>'p_expires')::bigint<=extract(epoch FROM clock_timestamp()) THEN RETURN hold; END IF;
 out:=CASE WHEN q->>'status'='HISTORICAL_RECEIPT_HOLD' THEN hold||jsonb_build_object('source_receipt_sha256',dg) ELSE jsonb_build_object('status','EXACT_HISTORICAL_RECEIPT_RECORDED','member_sha256',p_member,'source_receipt_sha256',dg,
 'benchmark_receipt_id',q->'benchmark_receipt_id','original_work_id',q->'original_work_id','evidence',record_body,
 'job_readiness_verified',false,'execution_authorized',false,'replay_authorized',false) END;
 UPDATE reality_internal.isolate_work_historical_exact_exchange_v1 SET signed_receipt_sha256=dg,result=out
 WHERE (owner_id,inventory_sha256,deployment_id,member_sha256)=(p_owner,p_inventory,p_deployment,p_member);
 RETURN out;
END $f$;
REVOKE ALL ON FUNCTION public.reality_exact_work_historical_receipt_worker_v1(text,uuid,text,text,text,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_exact_work_historical_receipt_worker_v1(text,uuid,text,text,text,text,jsonb) TO service_role;

CREATE FUNCTION public.reality_read_exact_work_historical_members_v1(p_owner uuid,p_inventory text,p_deployment text,p_approval text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $list$
DECLARE a reality_internal.isolate_work_exact_archive_receipt_v1%ROWTYPE; i jsonb; m jsonb;
BEGIN
 i:=reality_internal.read_current_work_archive_intent_v1(p_owner,p_inventory,p_deployment,p_approval);
 IF i->>'status' IS DISTINCT FROM 'CURRENT_EXACT_WORK_ARCHIVE_INTENT' THEN RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.isolate_work_exact_archive_receipt_v1
 WHERE (owner_id,inventory_sha256,deployment_id,approval_receipt_sha256)=(p_owner,p_inventory,p_deployment,p_approval)
 AND manifest_sha256=i->>'manifest_sha256' FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT jsonb_agg('sha256:'||encode(sha256(convert_to(x->>'source_identity','UTF8')),'hex') ORDER BY x->>'source_identity')
 INTO m FROM jsonb_array_elements(a.archived_members) j(x) WHERE x->>'disposition'='SETTLED_NO_REPLAY';
 IF jsonb_typeof(m) IS DISTINCT FROM 'array' OR jsonb_array_length(m)<>3 THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('status','HISTORICAL_MEMBER_SCOPES_CURRENT','owner_id',p_owner,'inventory_sha256',p_inventory,
  'deployment_id',p_deployment,'approval_receipt_sha256',p_approval,'archive_receipt_sha256',a.archive_receipt_sha256,
  'members',m,'execution_authorized',false,'replay_authorized',false);
END $list$;
REVOKE ALL ON FUNCTION public.reality_read_exact_work_historical_members_v1(uuid,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_work_historical_members_v1(uuid,text,text,text) TO service_role;
COMMIT;
