-- Private continuation of the existing inquiry; no new role, connector,
-- model privilege, verifier grant or public read.
CREATE OR REPLACE FUNCTION reality_internal.funded_work_questions_current_v1(
 pin jsonb, owner_id uuid, trial_id uuid, event_id uuid, source_receipt text,
 snapshot text, claim_id uuid, deployment_id text, approval_receipt text)
RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path='' AS $current$
DECLARE advisory jsonb;
BEGIN
 IF jsonb_typeof(pin) IS DISTINCT FROM 'object' OR pin->>'owner_id' IS DISTINCT FROM owner_id::text
 OR pin->>'trial_id' IS DISTINCT FROM trial_id::text OR pin->>'event_id' IS DISTINCT FROM event_id::text
 OR pin->>'evidence_receipt_sha256' IS DISTINCT FROM source_receipt
 OR pin->>'snapshot_sha256' IS DISTINCT FROM snapshot OR pin->>'claim_id' IS DISTINCT FROM claim_id::text
 OR pin->>'deployment_id' IS DISTINCT FROM deployment_id
 OR pin->>'approval_receipt_sha256' IS DISTINCT FROM approval_receipt
 OR coalesce(pin->>'context_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR pin->>'context_sha256' IS DISTINCT FROM
  'sha256:'||encode(sha256(convert_to((pin-'context_sha256')::text,'UTF8')),'hex')
 OR pin->'independently_verified' IS DISTINCT FROM 'false'::jsonb
 OR pin->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 THEN RETURN false; END IF;
 SELECT a.result->'advisory' INTO advisory FROM reality_internal.isolate_work_collective_advisory_v1 a
 WHERE a.trial_id=$3
  AND a.result->>'status'='COLLECTIVE_INDEX_ADVISORY_UNVERIFIED' FOR SHARE NOWAIT;
 RETURN advisory IS NOT NULL AND pin->>'parent_advisory_sha256' IS NOT DISTINCT FROM
  'sha256:'||encode(sha256(convert_to(advisory::text,'UTF8')),'hex');
END $current$;
REVOKE ALL ON FUNCTION reality_internal.funded_work_questions_current_v1(jsonb,uuid,uuid,uuid,text,text,uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
