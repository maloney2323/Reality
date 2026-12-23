-- Draft only: extend the existing owner-scoped, independently qualified Work reader.
-- Reuses its current native qualification, expiry, revocation and settled-work fences.
-- This projection creates no jobs, categories, shifts, approvals, or source scans.
CREATE OR REPLACE FUNCTION public.reality_read_owner_current_pre_shift_acts_v1(p_owner uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE rows jsonb;
BEGIN
 IF p_owner IS NULL THEN RETURN NULL; END IF;
 SELECT coalesce(jsonb_agg(x.result ORDER BY x.ref),'[]'::jsonb) INTO rows
 FROM (
  SELECT q->>'source_ref' ref,jsonb_build_object(
   'source_ref',q->>'source_ref',
   'qualification_receipt_sha256',q->>'qualification_receipt_sha256',
   'independent_verifier_receipt_sha256',q->>'independent_verifier_receipt_sha256',
   'decision_receipt_sha256',q#>>'{proposal,decision_receipt_sha256}',
   'why_it_matters',q#>>'{proposal,reason}',
   'expected_benefit',q#>>'{proposal,execution_plan,expected_benefit}',
   'success_test',q#>>'{proposal,execution_plan,success_test}',
   'valid_until',q#>>'{proposal,valid_until}',
   'execution_authorized',false) result
  FROM reality_internal.external_universe_inquiry_v1 u
  JOIN reality_internal.external_business_observation_outbox_v1 a ON a.event_id=u.event_id AND a.owner_id=p_owner
  JOIN LATERAL (SELECT u.pre_shift_decision_history->-1 AS r) h ON true
  JOIN LATERAL (SELECT reality_internal.read_current_pre_shift_qualification_v1(p_owner,u.event_id,
   CASE WHEN h.r->>'decision'='ACT' THEN h.r->'proposal' END,
   CASE WHEN h.r->>'decision'='ACT' THEN (h.r->>'verifier_event_id')::uuid END) AS q) v ON true
  WHERE a.source_provider='reality-employee-work' AND h.r->>'decision'='ACT'
   AND q=h.r-'recorded_at'
   AND q->>'qualification_receipt_sha256'=h.r->>'qualification_receipt_sha256'
  ORDER BY a.known_at DESC,a.event_id LIMIT 20
 ) x;
 RETURN jsonb_build_object('status','OWNER_PRE_SHIFT_QUALIFIED_ACTS_READ_ONLY','owner_id',p_owner,
 'read_only',true,'execution_authorized',false,'installation_authorized',false,'items',rows);
END $function$;
