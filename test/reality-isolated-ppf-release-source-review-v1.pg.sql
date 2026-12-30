BEGIN;

INSERT INTO reality_internal.isolate_ppf_release_source_review_v1
 VALUES('PPF-RELEASE-01',encode(sha256(convert_to('reality:rlt-01:scope-owner:v1|aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','UTF8')),'hex'),
 'dpl_TestOriginalPreview1234','aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',statement_timestamp()-interval '2 minutes',
 statement_timestamp()-interval '1 minute','123','1','456');
DO $proof$
DECLARE ok jsonb;
BEGIN
 ok:=public.reality_read_isolate_ppf_release_source_review_v1('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','PPF-RELEASE-01');
 IF ok IS NULL OR ok->>'owner_approval_ready' IS DISTINCT FROM 'false'
 OR ok->>'source_read_authorized' IS DISTINCT FROM 'false' OR ok->>'run_id' IS DISTINCT FROM '123'
 OR ok->>'scope_fingerprint' !~ '^sha256:[a-f0-9]{64}$' THEN RAISE EXCEPTION 'correct read must be exact and inert'; END IF;
 IF public.reality_read_isolate_ppf_release_source_review_v1('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','PPF-RELEASE-01') IS NOT NULL
  OR public.reality_read_isolate_ppf_release_source_review_v1('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','RLT-01') IS NOT NULL
  THEN RAISE EXCEPTION 'unrelated caller or review could read source'; END IF;
 IF has_function_privilege('anon','public.reality_read_isolate_ppf_release_source_review_v1(uuid,text)','execute')
 OR has_function_privilege('authenticated','public.reality_read_isolate_ppf_release_source_review_v1(uuid,text)','execute')
 OR NOT has_function_privilege('service_role','public.reality_read_isolate_ppf_release_source_review_v1(uuid,text)','execute')
 OR has_table_privilege('service_role','reality_internal.isolate_ppf_release_source_review_v1','INSERT')
 THEN RAISE EXCEPTION 'unexpected read or write grant'; END IF;
END $proof$;
ROLLBACK;
