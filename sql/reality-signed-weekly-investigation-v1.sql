BEGIN;
-- Evidence-only delivery, carried by the existing signed worker and its lease.
-- No new job, cron, warrant, deployment or approval is issued here.
CREATE TABLE IF NOT EXISTS reality_internal.signed_weekly_investigation_wakes_v1(
 event_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 nonce uuid NOT NULL UNIQUE DEFAULT gen_random_uuid(),
 release_claim_id uuid NOT NULL UNIQUE REFERENCES reality_internal.governed_worker_release_approvals_v1(claim_id),
 owner_id uuid NOT NULL, shift_id uuid NOT NULL, plan_fingerprint text NOT NULL,
 snapshot_sha256 text NOT NULL, source_ref text NOT NULL, employee text NOT NULL,
 release_sha text NOT NULL, expires_at timestamptz NOT NULL,
 request_id bigint, worker_run_id uuid, lease_id uuid,
 UNIQUE(owner_id,shift_id,plan_fingerprint,snapshot_sha256,source_ref)
);
ALTER TABLE reality_internal.signed_weekly_investigation_wakes_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.signed_weekly_investigation_wakes_v1 FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,UPDATE(worker_run_id,lease_id) ON reality_internal.signed_weekly_investigation_wakes_v1 TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.publish_signed_weekly_investigation_v1(p_claim_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fn$
DECLARE a record; d reality_internal.signed_weekly_investigation_wakes_v1; token text; bypass text;
BEGIN
 SELECT r.*,s.plan_fingerprint AS exact_plan INTO a
 FROM reality_internal.governed_worker_release_approvals_v1 r
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.owner_id=r.owner_id AND s.shift_id=r.shift_id
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
  ON w.owner_id=s.owner_id AND w.shift_id=s.shift_id AND w.plan_fingerprint=s.plan_fingerprint
 WHERE r.claim_id=p_claim_id AND r.state='CLAIMED_ONCE' AND r.expires_at>clock_timestamp()
  AND r.capability_key='WEEKLY_SOURCE_INVESTIGATION_EVIDENCE_ONLY'
  AND r.approval_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
  AND r.provider_alias_observed_at>=r.claimed_at
  AND r.provider_alias_observed_deployment_id=r.runtime_scope->>'target_deployment_id'
  AND r.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
  AND r.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
  AND r.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
  AND r.runtime_scope->>'independent_qualification_branch_verified'='true'
  AND r.runtime_scope->>'independent_gateway_ci_verified'='true'
  AND r.runtime_scope->>'exact_runtime_database_contract_verified'='true'
  AND r.runtime_scope->>'child_execution_enabled'='false'
  AND r.runtime_scope->>'parent_delivery_enabled'='false'
  AND r.runtime_scope->>'production_changed'='false'
  AND r.runtime_scope->>'plan_fingerprint'=s.plan_fingerprint
  AND r.runtime_scope->>'snapshot_sha256' ~ '^[a-f0-9]{64}$'
  AND r.runtime_scope->>'source_ref' ~ '^https://github[.]com/maloney2323/Reality/issues/[1-9][0-9]*$'
  AND r.runtime_scope->>'employee' IN ('Avery','Riley','Quinn','Taylor','Casey','Morgan','Jordan','Sage')
  AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
  AND s.status IN ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  AND s.planned_start_at<=clock_timestamp() AND s.planned_end_at='infinity'::timestamptz
  AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS';
 IF NOT FOUND THEN RETURN; END IF;
 INSERT INTO reality_internal.signed_weekly_investigation_wakes_v1(
  release_claim_id,owner_id,shift_id,plan_fingerprint,snapshot_sha256,source_ref,employee,release_sha,expires_at)
 VALUES(a.claim_id,a.owner_id,a.shift_id,a.exact_plan,a.runtime_scope->>'snapshot_sha256',
  a.runtime_scope->>'source_ref',a.runtime_scope->>'employee',a.release_sha,a.expires_at)
 ON CONFLICT DO NOTHING;
 SELECT * INTO d FROM reality_internal.signed_weekly_investigation_wakes_v1
 WHERE release_claim_id=p_claim_id AND request_id IS NULL AND expires_at>clock_timestamp()
 FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1
  WHERE worker_key='preview-governed-employee-shift-worker' AND released_at IS NULL
    AND lease_expires_at>clock_timestamp()) THEN RETURN; END IF;
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_worker_token_20261107'),
        max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
 INTO token,bypass FROM vault.decrypted_secrets
 WHERE name IN('reality_riley_preview_worker_token_20261107','reality_riley_preview_vercel_bypass_20261107');
 IF token IS NULL OR token !~ '^[a-f0-9]{64}$' OR bypass IS NULL OR length(bypass)<10 THEN RETURN; END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET next_wake_at=clock_timestamp()
 WHERE worker_key='preview-governed-employee-shift-worker' AND lease_expires_at<=clock_timestamp();
 UPDATE reality_internal.signed_weekly_investigation_wakes_v1 SET request_id=net.http_post(
  url:='https://'||a.scheduled_alias||'/api/reality/governed-employee-shift-worker',
  body:='{}'::jsonb,headers:=jsonb_build_object(
   'Authorization','Bearer '||token,'x-vercel-protection-bypass',bypass,'Content-Type','application/json',
   'x-reality-governed-owner-id',d.owner_id,'x-reality-governed-shift-id',d.shift_id,
   'x-reality-governed-plan-fingerprint',d.plan_fingerprint,'x-reality-governed-event-id',d.event_id,
   'x-reality-governed-wake-nonce',d.nonce,'x-reality-governed-wake-kind','WEEKLY_SOURCE_INVESTIGATION',
   'x-reality-governed-release-sha',d.release_sha),timeout_milliseconds:=45000)
 WHERE event_id=d.event_id AND request_id IS NULL;
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.publish_signed_weekly_investigation_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.on_signed_weekly_investigation_release_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fn$
DECLARE next_claim uuid;
BEGIN
 IF TG_TABLE_NAME='governed_worker_release_approvals_v1' THEN
  PERFORM reality_internal.publish_signed_weekly_investigation_v1(NEW.claim_id);
 ELSE
  SELECT release_claim_id INTO next_claim FROM reality_internal.signed_weekly_investigation_wakes_v1
  WHERE request_id IS NULL AND expires_at>clock_timestamp() ORDER BY expires_at,event_id LIMIT 1;
  IF FOUND THEN PERFORM reality_internal.publish_signed_weekly_investigation_v1(next_claim); END IF;
 END IF;
 RETURN NEW;
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.on_signed_weekly_investigation_release_v1() FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS zz_signed_weekly_investigation_alias_v1 ON reality_internal.governed_worker_release_approvals_v1;
CREATE TRIGGER zz_signed_weekly_investigation_alias_v1 AFTER UPDATE OF provider_alias_observed_at
 ON reality_internal.governed_worker_release_approvals_v1 FOR EACH ROW
 WHEN (OLD.provider_alias_observed_at IS NULL AND NEW.provider_alias_observed_at IS NOT NULL
  AND NEW.capability_key='WEEKLY_SOURCE_INVESTIGATION_EVIDENCE_ONLY')
 EXECUTE FUNCTION reality_internal.on_signed_weekly_investigation_release_v1();
DROP TRIGGER IF EXISTS zz_signed_weekly_investigation_lease_v1 ON reality_internal.governed_preview_shift_worker_leases_v1;
CREATE TRIGGER zz_signed_weekly_investigation_lease_v1 AFTER UPDATE OF released_at
 ON reality_internal.governed_preview_shift_worker_leases_v1 FOR EACH ROW
 WHEN (OLD.released_at IS NULL AND NEW.released_at IS NOT NULL
  AND NEW.worker_key='preview-governed-employee-shift-worker')
 EXECUTE FUNCTION reality_internal.on_signed_weekly_investigation_release_v1();

CREATE OR REPLACE FUNCTION public.reality_deliver_exact_weekly_investigation_v1(
 p_owner_id uuid,p_shift_id uuid,p_plan_fingerprint text,p_event_id uuid,p_nonce uuid,
 p_release_sha text,p_worker_run_id uuid,p_lease_id uuid,p_phase text,p_evidence jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE d reality_internal.signed_weekly_investigation_wakes_v1;
 v_week reality_internal.next_week_employee_source_snapshots_v1; v_status text;
 v_no constant jsonb:='{"status":"SIGNED_WEEKLY_INVESTIGATION_WITHHELD","execution_authorized":false,"installation_authorized":false,"production_changed":false}';
BEGIN
 IF current_user<>'service_role' OR coalesce(p_phase,'') NOT IN ('claim','read','record') THEN RETURN v_no; END IF;
 SELECT x.* INTO d FROM reality_internal.signed_weekly_investigation_wakes_v1 x
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease_id
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker_run_id
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=x.release_claim_id
 WHERE x.event_id=p_event_id AND x.nonce=p_nonce AND x.release_sha=p_release_sha
  AND x.plan_fingerprint=p_plan_fingerprint AND x.owner_id=p_owner_id AND x.shift_id=p_shift_id
  AND x.request_id>0 AND x.expires_at>clock_timestamp() AND a.expires_at>clock_timestamp()
  AND a.owner_id=x.owner_id AND a.shift_id=x.shift_id AND a.release_sha=x.release_sha
  AND a.runtime_scope->>'plan_fingerprint'=x.plan_fingerprint
  AND a.runtime_scope->>'snapshot_sha256'=x.snapshot_sha256
  AND a.runtime_scope->>'source_ref'=x.source_ref AND a.runtime_scope->>'employee'=x.employee
  AND a.state='CLAIMED_ONCE' AND a.capability_key='WEEKLY_SOURCE_INVESTIGATION_EVIDENCE_ONLY'
  AND a.approval_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.provider_alias_observed_at>=a.claimed_at
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
  AND l.lease_expires_at>clock_timestamp() AND r.status='STARTED' AND r.finished_at IS NULL
  AND r.started_at>=l.claimed_at AND r.started_at>=a.provider_alias_observed_at
 FOR UPDATE OF x FOR SHARE OF a,l,r;
 IF NOT FOUND THEN RETURN v_no; END IF;
 IF p_phase='claim' THEN
  IF d.lease_id=p_lease_id THEN RETURN v_no; END IF;
  v_week:=reality_internal.require_exact_weekly_investigation_snapshot_v1(
   p_owner_id,p_shift_id,p_plan_fingerprint,d.snapshot_sha256,d.source_ref,d.employee);
  SELECT j->'qualification'->>'status' INTO v_status FROM jsonb_array_elements(v_week.open_issues) j
   WHERE j->>'issue_url'=d.source_ref;
  UPDATE reality_internal.signed_weekly_investigation_wakes_v1 SET worker_run_id=p_worker_run_id,lease_id=p_lease_id
   WHERE event_id=p_event_id;
  RETURN v_no||jsonb_build_object('status','SIGNED_WEEKLY_INVESTIGATION_CLAIMED',
   'event_id',d.event_id,'worker_run_id',p_worker_run_id,'owner_id',d.owner_id,'shift_id',d.shift_id,
   'plan_fingerprint',d.plan_fingerprint,'snapshot_sha256',d.snapshot_sha256,
   'source_ref',d.source_ref,'employee',d.employee,'qualification_status',v_status);
 END IF;
 IF d.worker_run_id IS DISTINCT FROM p_worker_run_id OR d.lease_id IS DISTINCT FROM p_lease_id THEN RETURN v_no; END IF;
 IF p_phase='read' THEN
  RETURN public.reality_read_exact_shift_weekly_investigation_v1(
   p_owner_id,p_shift_id,p_plan_fingerprint,d.snapshot_sha256,d.source_ref,d.employee);
 END IF;
 IF jsonb_typeof(p_evidence) IS DISTINCT FROM 'object'
   OR NOT (p_evidence ?& ARRAY['issue_number','issue_updated_at','issue_body_sha256',
    'provider_evidence_sha256','evidence_run_id','evidence_run_conclusion','investigation_status'])
   OR p_evidence->>'issue_number' IS NULL OR p_evidence->>'issue_body_sha256' IS NULL
   OR p_evidence->>'provider_evidence_sha256' IS NULL OR p_evidence->>'evidence_run_conclusion' IS NULL
   OR p_evidence->>'investigation_status' IS NULL THEN RETURN v_no; END IF;
 RETURN public.reality_record_exact_shift_weekly_investigation_v1(
  p_owner_id,p_shift_id,p_plan_fingerprint,d.snapshot_sha256,d.source_ref,d.employee,
  (p_evidence->>'issue_number')::integer,(p_evidence->>'issue_updated_at')::timestamptz,
  p_evidence->>'issue_body_sha256',p_evidence->>'provider_evidence_sha256',
  (p_evidence->>'evidence_run_id')::bigint,p_evidence->>'evidence_run_conclusion',p_evidence->>'investigation_status');
END $fn$;
REVOKE ALL ON FUNCTION public.reality_deliver_exact_weekly_investigation_v1(uuid,uuid,text,uuid,uuid,text,uuid,uuid,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_deliver_exact_weekly_investigation_v1(uuid,uuid,text,uuid,uuid,text,uuid,uuid,text,jsonb) TO service_role;
COMMIT;
