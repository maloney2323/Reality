-- Read-only verifier assertion; no routines are executed and no credentials
-- or payloads are read. Run after the migrations on a disposable fixture.
DO $verify$
DECLARE a record; b record; fn regprocedure;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN
  RAISE EXCEPTION 'Wrong isolated database';
 END IF;
 FOR a IN SELECT * FROM (VALUES
  ('reality_osc_trigger_runtime','reality_osc_wake_intake'),
  ('reality_osc_worker_runtime','reality_osc_worker'),
  ('reality_osc_issuer_runtime','reality_osc_chat_issuer'),
  ('reality_osc_verifier_runtime','reality_osc_release_verifier')
 ) AS p(login,capability) LOOP
  IF NOT EXISTS(SELECT FROM pg_catalog.pg_roles r WHERE r.rolname=a.login AND r.rolinherit
    AND NOT (r.rolsuper OR r.rolcreatedb OR r.rolcreaterole OR r.rolreplication OR r.rolbypassrls))
   OR (SELECT count(*) FROM pg_catalog.pg_auth_members m
       JOIN pg_catalog.pg_roles r ON r.oid=m.member WHERE r.rolname=a.login)<>1
   OR NOT EXISTS(SELECT FROM pg_catalog.pg_auth_members m
       JOIN pg_catalog.pg_roles r ON r.oid=m.member
       JOIN pg_catalog.pg_roles c ON c.oid=m.roleid WHERE r.rolname=a.login AND c.rolname=a.capability
       AND m.inherit_option AND NOT m.admin_option AND NOT m.set_option)
   OR EXISTS(SELECT FROM pg_catalog.pg_auth_members m JOIN pg_catalog.pg_roles r ON r.oid=m.member
       WHERE r.rolname=a.capability)
  THEN RAISE EXCEPTION 'OSC role membership is not restricted: %', a.login; END IF;
  FOR b IN SELECT * FROM (VALUES
   ('public.reality_osc_ingest_verified_wake_v1(uuid,jsonb,jsonb)','reality_osc_wake_intake'),
   ('public.reality_osc_read_exact_approval_observation_v1(jsonb)','reality_osc_wake_intake'),
   ('public.reality_osc_exact_advisory_ledger_v1(text,jsonb)','reality_osc_worker'),
   ('public.reality_osc_publish_exact_chat_pointer_v1(jsonb)','reality_osc_worker'),
   ('public.reality_osc_issuer_bind_exact_quote_v1(jsonb)','reality_osc_worker'),
   ('public.reality_osc_chat_exact_card_v1(uuid,uuid,uuid)','reality_osc_chat_issuer'),
   ('public.reality_osc_chat_confirm_exact_cap_v1(jsonb)','reality_osc_chat_issuer'),
   ('public.reality_osc_list_exact_chat_pointers_v1(uuid,uuid)','reality_osc_chat_issuer'),
   ('public.reality_osc_list_current_conversation_v1(uuid,uuid)','reality_osc_chat_issuer'),
   ('public.reality_osc_issuer_register_read_grant_v1(jsonb)','reality_osc_chat_issuer'),
   ('public.reality_osc_issuer_revoke_exact_v1(text,text)','reality_osc_chat_issuer'),
   ('public.reality_prepare_standalone_osc_install_v1(jsonb)','reality_osc_release_verifier'),
   ('public.reality_verify_standalone_osc_install_v1(uuid,uuid,jsonb)','reality_osc_release_verifier'),
   ('public.reality_owner_standalone_osc_install_v1(text,uuid,text)','authenticated'),
   ('public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb)','reality_osc_preview_installer'),
   ('public.reality_recheck_standalone_osc_install_claim_v1(uuid,uuid,text)','reality_osc_preview_installer')
  ) AS c(signature,capability) LOOP
   fn:=pg_catalog.to_regprocedure(b.signature);
   IF fn IS NULL OR pg_catalog.has_function_privilege(a.login,fn,'EXECUTE')
      IS DISTINCT FROM (a.capability=b.capability)
    THEN RAISE EXCEPTION 'Unexpected OSC executable grant: %, %', a.login,b.signature; END IF;
  END LOOP;
 END LOOP;
END;
$verify$;
