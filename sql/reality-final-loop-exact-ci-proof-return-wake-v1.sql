-- Package compatibility check. The authoritative wake is installed by the
-- qualifier migration. Never replace it with a second, stale function body.
DO $baseline$
BEGIN
 IF NOT EXISTS(
  SELECT 1 FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_language l ON l.oid=p.prolang
  WHERE p.oid=pg_catalog.to_regprocedure('reality_internal.on_final_loop_governed_wake_v1()')
   AND p.prorettype='pg_catalog.trigger'::pg_catalog.regtype AND l.lanname='plpgsql'
   AND p.prosecdef AND EXISTS(SELECT 1 FROM pg_catalog.pg_options_to_table(p.proconfig) cfg
    WHERE cfg.option_name='search_path' AND cfg.option_value IN ('','""'))
   AND pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p.prosrc,'UTF8')),'hex')='4f58a929b6165dad71140c3de3683723be0bd7d10310ccd9390992d821a16eb0'
 ) THEN RAISE EXCEPTION 'EXACT_CASE_CI_WAKE_BASELINE_CHANGED'; END IF;
END $baseline$;
