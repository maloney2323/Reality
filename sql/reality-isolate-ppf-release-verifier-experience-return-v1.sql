-- Keep the existing attested verifier RPC and its role boundaries.
BEGIN;
CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(p_capability text, p_owner uuid, p_target uuid, p_receipt text, p_phase text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
 scope_rev text; returned jsonb;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record','ppf_experience')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
 ELSIF p_phase='replay' AND p_payload=a THEN
  RETURN reality_internal.read_external_outcome_verifier_replay_v1(p_owner,p_target,p_receipt,a);
 ELSIF p_phase='ppf_experience' AND
       p_payload=jsonb_build_object('verification_id',p_payload->'verification_id','receipt_sha256',p_payload->'receipt_sha256') THEN
  SELECT w.scope_revision INTO scope_rev FROM reality_internal.read_external_observation_source_scope_v1(
    p_target,p_owner,p_receipt) w WHERE w.scope_id=binding.source_grant_id;
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT x.item INTO returned FROM jsonb_array_elements(reality_internal.read_ppf_verified_experiences_v1(
    p_owner,clock_timestamp(),binding.source_grant_id,scope_rev,NULL,NULL,'reality-release')) x(item)
  WHERE x.item->'verification'->>'verification_id'=p_payload->>'verification_id'
    AND x.item->'verification'->>'receipt_sha256'=p_payload->>'receipt_sha256';
  RETURN returned;
 ELSIF p_phase='record' AND p_payload->'allowance'=a
  AND p_payload->'proof'->>'target_receipt_sha256'=p_receipt THEN
  RETURN reality_internal.record_external_outcome_under_allowance_v1(p_owner,p_target,p_payload->'proof',a);
 END IF;
 RETURN NULL;
END $function$;
REVOKE ALL ON FUNCTION public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb) TO service_role;
COMMIT;
