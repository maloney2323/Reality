-- Injected only into the disposable existing Final Loop regression after its
-- actual return writer ran and before that fixture intentionally corrupts it.
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1()
 RETURNS boolean LANGUAGE sql AS 'select true';
ALTER TABLE public.universe_events ADD COLUMN created_at timestamptz DEFAULT clock_timestamp();
DO $canonical_scope$
DECLARE w jsonb; l jsonb; c jsonb; result jsonb;
 o uuid:=public.fid(202); sh uuid:=public.fid(201); t timestamptz;
BEGIN
 w:=reality_internal.read_current_qualification_learning_v1(o,sh,NULL,NULL,NULL);
 l:=w#>'{verified_learning,0}';
 IF jsonb_typeof(l) IS DISTINCT FROM 'object'
 OR jsonb_array_length(w->'verified_learning')<>1
 THEN RAISE EXCEPTION 'EXPECTED_ONE_REAL_FINAL_LOOP_RETURN'; END IF;
 t:=clock_timestamp();
 c:=jsonb_build_object('kind','VERIFIED_SETTLEMENT_LESSON','shift',sh,'root',w->>'continuity_root_id',
  'head',w->>'continuity_head_sha256','revision',w->>'continuity_revision',
  'return_event',l->>'return_event_id','settlement_receipt',l->>'independent_settlement_receipt_id',
  'original_work',l->>'original_work_id','source_ref',l->>'source_ref',
  'receipt','sha256:'||(l->>'learning_delta_hash'));
 result:=reality_internal.project_work_canonical_settlement_candidate_v1(o,c,t);
 IF result IS NULL OR result->>'statement' NOT LIKE '%independently settled%'
 OR reality_internal.project_work_canonical_settlement_candidate_v1(public.fid(102),c,t) IS NOT NULL
 OR reality_internal.project_work_canonical_settlement_candidate_v1(o,c||jsonb_build_object('receipt',public.fhash('0')),t) IS NOT NULL
 OR reality_internal.project_work_canonical_settlement_candidate_v1(o,c,t-interval '1 second') IS NOT NULL
 THEN RAISE EXCEPTION 'REAL_FINAL_LOOP_RETURN_CONTEXT_PROJECTION_INVALID'; END IF;
 RAISE NOTICE 'same original: durable native Final Loop return admitted to exact learning projection';
END $canonical_scope$;
