-- The event only signals a completed review. Existing release checks and
-- Governed Auto Trigger retain exclusive control of delivery and admission.
CREATE OR REPLACE FUNCTION reality_internal.on_isolate_review_closeout_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $closeout$
DECLARE r record; target jsonb; result jsonb;
BEGIN
 IF current_user<>'service_role' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_delivery_enabled',true) IS DISTINCT FROM 'true'
  OR pg_catalog.current_setting('reality.runtime.isolated_checkpoint_wake_enabled',true) IS DISTINCT FROM 'true'
 THEN RETURN NEW; END IF;
 target:=nullif(pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_qualification',true),'')::jsonb;
 IF target IS NULL THEN RETURN NEW; END IF;
 SELECT owner_id,shift_id,receipt_sha256,original_work_id INTO STRICT r
 FROM reality_internal.shift_continuity_independent_reviews_v1
 WHERE worker_run_id=NEW.run_id AND status='SOURCE_MATCHED_NEEDS_FROZEN_TEST';
 PERFORM reality_internal.observe_isolate_reviewed_maintenance_v1(r.owner_id,r.shift_id,r.receipt_sha256);
 result:=public.reality_produce_isolate_diagnostic_test_release_v1(
   r.owner_id,r.shift_id,r.original_work_id,r.receipt_sha256,target);
 IF result IS NULL THEN RAISE WARNING 'ISOLATE_REVIEW_PENDING_QUALIFICATION'; END IF;
 RETURN NEW;
EXCEPTION WHEN no_data_found THEN RETURN NEW;
 WHEN OTHERS THEN
 -- A delivery failure must never erase the signed review or retry the model.
 RAISE WARNING 'ISOLATE_REVIEW_DELIVERY_PENDING SQLSTATE %',SQLSTATE;
 RETURN NEW;
END $closeout$;
REVOKE ALL ON FUNCTION reality_internal.on_isolate_review_closeout_v1() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER isolate_review_closeout_v1 AFTER UPDATE OF status ON reality_internal.signed_worker_actual_runs_v1
FOR EACH ROW WHEN (OLD.status='STARTED' AND NEW.status='COMPLETED'
 AND NEW.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION')
EXECUTE FUNCTION reality_internal.on_isolate_review_closeout_v1();
