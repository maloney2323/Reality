BEGIN;
-- Installed and seeded only in the isolated CEO qualification database.
-- No seed is supplied in this draft. This is not a general approval RPC.
CREATE TABLE IF NOT EXISTS reality_internal.isolate_ceo_deadline_rehearsal_v1(
 singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),
 capability_sha256 text NOT NULL CHECK(capability_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 owner_id uuid NOT NULL, shift_id uuid NOT NULL, packet_id uuid NOT NULL,
 expectation_id uuid NOT NULL, due_at timestamptz NOT NULL,
 continuity_head text NOT NULL CHECK(continuity_head ~ '^sha256:[a-f0-9]{64}$')
);
ALTER TABLE reality_internal.isolate_ceo_deadline_rehearsal_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_ceo_deadline_rehearsal_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_isolate_ceo_deadline_rehearsal_v1(
 p_capability text,p_op text,p_args jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $fn$
DECLARE g reality_internal.isolate_ceo_deadline_rehearsal_v1;
 a reality_internal.owner_business_original_effect_approvals_v1;
 d reality_internal.ceo_deadline_review_decisions_v1;
 source jsonb; due text; v_id text; v_owner text; v_shift text; v_receipt text;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$' OR pg_catalog.jsonb_typeof(p_args) IS DISTINCT FROM 'array'
 THEN RETURN NULL; END IF;
 SELECT * INTO g FROM reality_internal.isolate_ceo_deadline_rehearsal_v1 WHERE singleton AND capability_sha256=
  'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p_capability,'UTF8')),'hex');
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.owner_business_original_effect_approvals_v1
  WHERE packet_id=g.packet_id AND owner_id=g.owner_id AND shift_id=g.shift_id;
 IF NOT FOUND OR (a.ppf_business_expectation_id IS NOT NULL AND a.ppf_business_expectation_id<>g.expectation_id)
 THEN RETURN NULL; END IF;
 SELECT * INTO d FROM reality_internal.ceo_deadline_review_decisions_v1
  WHERE expectation_id=g.expectation_id AND owner_id=g.owner_id AND shift_id=g.shift_id;
 due:=pg_catalog.to_char(g.due_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
 v_id:=g.expectation_id::text; v_owner:=g.owner_id::text; v_shift:=g.shift_id::text;
 v_receipt:=a.ppf_business_deadline_observation->>'receipt_sha256';
 IF p_op='card' AND p_args=pg_catalog.jsonb_build_array(g.owner_id) THEN
  IF d.decision IS NOT NULL THEN RETURN pg_catalog.jsonb_build_object('status','DECISION_RECORDED','execution_authorized',false); END IF;
  IF d.expectation_id IS NOT NULL THEN RETURN pg_catalog.jsonb_build_object('status','APPROVAL_RECORDED','execution_authorized',false); END IF;
  source:=reality_internal.ppf_business_deadline_source_v1(a.owner_id,a.shift_id,a.original_work_id,a.source_ref);
  IF source->>'continuity_head' IS DISTINCT FROM g.continuity_head OR g.due_at<=pg_catalog.clock_timestamp()
   OR g.due_at>pg_catalog.clock_timestamp()+interval '6 days' OR v_receipt IS NOT NULL THEN RETURN NULL; END IF;
  RETURN pg_catalog.jsonb_build_object('status','ONE_REVIEW_READY','execution_authorized',false,
   'packet_id',g.packet_id,'expectation_id',g.expectation_id,'due_at',due,'continuity_head',g.continuity_head,
   'original_work_id',a.original_work_id);
 ELSIF p_op='confirm' AND pg_catalog.jsonb_array_length(p_args)=7 AND p_args->>0=v_owner AND p_args->>1=g.packet_id::text
  AND p_args->>2=v_id AND p_args->>3=due AND p_args->>4=g.continuity_head THEN
  RETURN reality_internal.confirm_deadline_with_exact_ceo_review_v1(g.owner_id,g.packet_id,g.expectation_id,
   g.due_at,g.continuity_head,(p_args->>5)::timestamptz,p_args->>6);
 ELSIF p_op='read' AND p_args=pg_catalog.jsonb_build_array(g.expectation_id) THEN
  RETURN reality_internal.read_exact_ppf_business_deadline_v1(g.expectation_id);
 ELSIF p_op='pending' AND p_args=pg_catalog.jsonb_build_array(g.owner_id,g.shift_id,g.expectation_id) THEN
  RETURN reality_internal.read_ppf_business_deadline_publication_v1(g.owner_id,g.shift_id,g.expectation_id);
 ELSIF p_op='ack' AND pg_catalog.jsonb_array_length(p_args)=5 AND p_args->>0=v_owner AND p_args->>1=v_shift
  AND p_args->>2=v_id THEN
  RETURN reality_internal.record_ppf_business_deadline_publication_v1(g.owner_id,g.shift_id,g.expectation_id,p_args->>3,p_args->>4);
 ELSIF p_op='observe' AND pg_catalog.jsonb_array_length(p_args)=2 AND p_args->>0=v_id AND d.expectation_id IS NOT NULL THEN
  RETURN reality_internal.observe_ppf_business_deadline_v1(g.expectation_id,p_args->>1);
 ELSIF p_op IN ('event','claim','record') AND p_args->>0=v_owner AND p_args->>1=v_shift
  AND p_args->>2=v_id AND p_args->>3=v_receipt AND d.expectation_id IS NOT NULL THEN
  IF p_op='event' AND pg_catalog.jsonb_array_length(p_args)=4 THEN
   RETURN reality_internal.read_exact_ceo_deadline_review_event_v1(g.owner_id,g.shift_id,g.expectation_id,v_receipt);
  ELSIF p_op='claim' AND pg_catalog.jsonb_array_length(p_args)=4 THEN
   RETURN reality_internal.claim_exact_ceo_deadline_review_v1(g.owner_id,g.shift_id,g.expectation_id,v_receipt);
  ELSIF p_op='record' AND pg_catalog.jsonb_array_length(p_args)=6 THEN
   RETURN reality_internal.record_exact_ceo_deadline_decision_v1(g.owner_id,g.shift_id,g.expectation_id,v_receipt,
    (p_args->>4)::uuid,(p_args->>5)::jsonb);
  END IF;
 END IF;
 RETURN NULL;
END $fn$;
REVOKE ALL ON FUNCTION public.reality_isolate_ceo_deadline_rehearsal_v1(text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_ceo_deadline_rehearsal_v1(text,text,jsonb) TO service_role;
COMMIT;
