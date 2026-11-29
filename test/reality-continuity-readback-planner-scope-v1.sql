-- Disposable PostgreSQL only. Exercise the exact ALTER FUNCTION candidate.
-- Live proof-equivalence is a separate benchmark gate, not manufactured here.
BEGIN;
CREATE SCHEMA reality_internal;
CREATE FUNCTION reality_internal.read_final_loop_verified_terminal_review_v1(uuid,uuid,text,text,text,bigint)
 RETURNS jsonb LANGUAGE sql STABLE SET search_path TO ''
 AS $$SELECT jsonb_build_object('read_only',true,'join',current_setting('join_collapse_limit'),'from',current_setting('from_collapse_limit'))$$;
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid)
 RETURNS jsonb LANGUAGE sql STABLE SET search_path TO ''
 AS $$SELECT jsonb_build_object('shift_id',$1,'read_only',true,'execution_authorized',false,'original_job_completed',false,'join',current_setting('join_collapse_limit'),'from',current_setting('from_collapse_limit'))$$;
REVOKE ALL ON FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION reality_internal.read_final_loop_verified_terminal_review_v1(uuid,uuid,text,text,text,bigint) FROM PUBLIC;
SET LOCAL join_collapse_limit TO 8;
SET LOCAL from_collapse_limit TO 8;
CREATE TEMP TABLE prior_functions AS
 SELECT oid,prosrc,proacl,prosecdef,provolatile FROM pg_proc
 WHERE oid IN ('public.reality_read_final_loop_shared_continuity_guard_v1(uuid)'::regprocedure,
 'reality_internal.read_final_loop_verified_terminal_review_v1(uuid,uuid,text,text,text,bigint)'::regprocedure);
CREATE TEMP TABLE prior_guard AS SELECT public.reality_read_final_loop_shared_continuity_guard_v1('11111111-1111-4111-8111-111111111111') AS value;
\ir ../sql/reality-continuity-terminal-readback-plan-v1.sql
DO $test$
DECLARE g jsonb; terminal jsonb;
BEGIN
 SELECT public.reality_read_final_loop_shared_continuity_guard_v1('11111111-1111-4111-8111-111111111111') INTO g;
 IF g->>'join' IS DISTINCT FROM '1' OR g->>'from' IS DISTINCT FROM '1'
 OR (g-'join'-'from') IS DISTINCT FROM (SELECT value-'join'-'from' FROM prior_guard)
 THEN RAISE EXCEPTION 'SHARED_GUARD_PLANNER_SCOPE_OR_PROOF_CHANGED'; END IF;
 SELECT reality_internal.read_final_loop_verified_terminal_review_v1(NULL,NULL,NULL,NULL,NULL,NULL) INTO terminal;
 IF terminal->>'join' IS DISTINCT FROM '1' OR terminal->>'from' IS DISTINCT FROM '1'
 THEN RAISE EXCEPTION 'TERMINAL_READER_PLANNER_SCOPE_CHANGED'; END IF;
 IF current_setting('join_collapse_limit')<>'8' OR current_setting('from_collapse_limit')<>'8'
 THEN RAISE EXCEPTION 'PLANNER_SETTING_ESCAPED_FUNCTION'; END IF;
 IF EXISTS(SELECT 1 FROM prior_functions b JOIN pg_proc p USING(oid)
 WHERE (p.prosrc,p.proacl,p.prosecdef,p.provolatile) IS DISTINCT FROM (b.prosrc,b.proacl,b.prosecdef,b.provolatile))
 THEN RAISE EXCEPTION 'FUNCTION_BODY_PRIVILEGE_OR_VOLATILITY_CHANGED'; END IF;
END $test$;
SELECT 'CONTINUITY_READBACK_FUNCTION_LOCAL_PLANNER_SCOPE_PASSED';
ROLLBACK;
