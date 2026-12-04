-- Connect the existing qualified release packet and standing-warrant event to the
-- existing independent Release Controller and pg_net transport. No new worker,
-- cron, job, approval, production effect or authority creation.
ALTER TABLE reality_internal.governed_worker_release_approvals_v1
 ADD COLUMN IF NOT EXISTS activation_dispatch jsonb;

-- Return the actual, independently stored provider response to the existing
-- continuity incident ledger. This runs without a signed worker. A rejection
-- is evidence, never permission to release a fence or repeat the request.
CREATE OR REPLACE FUNCTION reality_internal.observe_qualified_benchmark_activation_returns_v1(p_shift_id uuid DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $return$
DECLARE a record; h record; body jsonb; evidence jsonb; digest text; observed integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'ACTIVATION_RETURN_OBSERVER_POSTGRES_REQUIRED';END IF;
 FOR a IN SELECT r.* FROM reality_internal.governed_worker_release_approvals_v1 r
  JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=r.shift_id AND s.owner_id=r.owner_id
  WHERE (p_shift_id IS NULL OR r.shift_id=p_shift_id)
   AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
   AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND r.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","production_changed":false}'::jsonb
   AND r.state IN ('PREPARED','EXPIRED_UNAPPROVED') AND r.claim_id IS NULL
   AND r.approval_receipt_sha256 IS NULL AND r.provider_alias_observed_at IS NULL
   AND r.activation_dispatch->>'state'='QUEUED'
   AND NOT (r.activation_dispatch ? 'return_observation')
   AND r.activation_dispatch->>'request_id'=r.request_id::text
   AND r.activation_dispatch->>'proposal_fingerprint'=r.proposal_fingerprint
   AND r.activation_dispatch->>'release_sha'=r.release_sha
   AND r.activation_dispatch->>'network_request_id'~'^[1-9][0-9]{0,17}(p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $event$
DECLARE a record; w record; g jsonb; h text; tok text; bypass text; req bigint; stamp timestamptz:=pg_catalog.clock_timestamp(); marker jsonb;
BEGIN
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND state='PREPARED' AND expires_at>stamp
 AND approval_receipt_sha256 IS NULL AND claim_id IS NULL AND activation_dispatch IS NULL
 AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
 AND runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false,"independent_diagnostic_ci_verified":true,"independent_gateway_ci_verified":true,"runtime_same_shift_verified":true,"independent_qualification_branch_verified":true}'::jsonb
 AND runtime_scope->>'owner_id'=owner_id::text AND runtime_scope->>'shift_id'=shift_id::text
 AND runtime_scope->>'release_sha'=release_sha AND runtime_scope->>'release_ref'=release_ref
 AND runtime_scope->>'scheduled_alias'=scheduled_alias AND runtime_scope->>'capability_key'=capability_key
 AND runtime_scope->>'provider_release_proof_sha256'=provider_release_proof_sha256
 AND runtime_scope->>'independent_isolation_proof_sha256'=independent_isolation_proof_sha256
 AND runtime_scope->'activation_artifact'->>'artifact_kind'='GITHUB_CI_SOURCE_BUNDLE'
 AND runtime_scope->'activation_artifact'->>'artifact_sha256'~'^sha256:[a-f0-9]{64}$'
 AND runtime_scope->'activation_artifact'->>'release_sha'=release_sha
 AND runtime_scope->'activation_artifact'->>'run_id'=runtime_scope->>'diagnostic_ci_run_id'
 AND runtime_scope->>'target_deployment_id'~'^dpl_[A-Za-z0-9_-]{8,75}$'
 AND runtime_scope->>'activation_controller_host'~'^reality-[a-z0-9]+-maloney2323-5310s-projects[.]vercel[.]app$'
 AND runtime_scope->>'activation_controller_host'<>scheduled_alias
 AND NOT runtime_scope ? 'additional_source_authority'
 FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('state','NO_CURRENT_UNDISPATCHED_QUALIFIED_PACKET');END IF;
 -- Serialise competing release events for the same stable alias. A prior
 -- unresolved provider delivery must be reconciled, not overtaken.
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
 OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 prior
  WHERE prior.scheduled_alias=a.scheduled_alias AND prior.request_id<>a.request_id
   AND prior.activation_dispatch->>'state' IN ('CLAIMED_FOR_QUEUE','QUEUED','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY')
   AND prior.provider_alias_observed_at IS NULL)
 THEN RETURN pg_catalog.jsonb_build_object('state','EARLIER_ACTIVATION_DELIVERY_RECONCILIATION_REQUIRED');END IF;
 -- The existing Final Loop worker lease is shared operational evidence, not
 -- a permission grant. Never switch its release while a worker owns capacity.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
  WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
   AND l.lease_expires_at>pg_catalog.clock_timestamp()) THEN
  RETURN pg_catalog.jsonb_build_object('state','EXISTING_SIGNED_WORKER_ACTIVE_DEFER_ACTIVATION');END IF;
 SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE x.shift_id=a.shift_id AND x.owner_id=a.owner_id AND x.state='ACTIVE'
 AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' AND s.closed_at IS NULL
 AND s.authorized_at IS NOT NULL AND s.planned_start_at<=stamp AND s.planned_end_at>stamp
 AND x.plan_fingerprint=a.runtime_scope->>'plan_fingerprint';
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('state','NO_CURRENT_MAINTENANCE_WARRANT');END IF;
 g:=w.benchmark_activation_delegation_history->-1;
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
 'owner_id',a.owner_id,'shift_id',a.shift_id,'plan_fingerprint',w.plan_fingerprint,
 'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
 'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false),false)
 OR coalesce(g->>'grant_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR g->>'grant_receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((g-'grant_receipt_sha256')::text,'UTF8')),'hex')
 OR (g->>'expires_at')::timestamptz<=stamp
 OR g->>'source_scope_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
 OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=a.runtime_scope->>'source_ref')
 THEN RETURN pg_catalog.jsonb_build_object('state','STANDING_DELEGATION_NOT_CURRENT');END IF;
 -- No pre-consent release may consume a later standing grant. A newly
 -- qualified successor still has to satisfy all existing proof gates.
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 consent
  WHERE consent.request_id::text=g->>'consent_request_id' AND consent.owner_id=a.owner_id
  AND consent.shift_id=a.shift_id AND consent.proposal_fingerprint=g->>'consent_proposal_fingerprint'
  AND a.prepared_at>=consent.prepared_at)
 THEN RETURN pg_catalog.jsonb_build_object('state','ACTIVATION_PACKET_PREDATES_EXACT_CONSENT');END IF;
 -- The exact recovery demand must still be current; the independent controller
 -- repeats the full canonical qualification and grant check before consumption.
 IF NOT EXISTS(SELECT 1 FROM reality_internal.owner_continuity_qualification_routes_v1 q
 WHERE q.owner_id=a.owner_id AND q.source_ref=a.runtime_scope->>'source_ref'
 AND q.intake_family='SIGNED_SHIFT_SOURCE' AND q.reconciliation_receipt_sha256=a.runtime_scope->>'qualifier_receipt_sha256'
 AND q.reconciliation_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
 AND q.reconciliation_snapshot->>'shift_id'=a.shift_id::text
 AND q.reconciliation_snapshot->>'original_candidate_work_id'=a.runtime_scope->>'original_work_id'
 AND q.reconciliation_checked_at>stamp-interval '20 minutes')
 OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
 WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.incident_id::text=a.runtime_scope->>'diagnostic_incident_id'
 AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256' AND i.phase='DETECTED')
 THEN RETURN pg_catalog.jsonb_build_object('state','RECOVERY_DEMAND_NOT_CURRENT');END IF;
 -- Never dispatch to a supplied arbitrary URL, branch alias or production.
 -- Host came from the independently read immutable READY deployment and is
 -- frozen in the exact packet fingerprint. Existing operator authentication
 -- remains unchanged; credentials never leave the database except to that
 -- existing same-project release-control endpoint over HTTPS.
 h:=a.runtime_scope->>'activation_controller_host';
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
        max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
 INTO tok,bypass FROM vault.decrypted_secrets WHERE name IN
 ('reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
 IF coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN
  RETURN pg_catalog.jsonb_build_object('state','EXISTING_RELEASE_TRANSPORT_NOT_CONFIGURED');END IF;
 marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
 'grant_id',g->>'grant_id','release_sha',a.release_sha,'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
 'claimed_at',stamp,'production_changed',false,'activation_proven',false,'worker_dispatched_proven',false);
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=marker WHERE request_id=a.request_id AND state='PREPARED' AND activation_dispatch IS NULL;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('state','ACTIVATION_TRANSPORT_ALREADY_CLAIMED');END IF;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:='{"intent":"SWITCH_EXACT_APPROVED_RELEASE"}'::jsonb,
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||tok)||
    CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
   timeout_milliseconds:=65000);
  IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'ACTIVATION_QUEUE_UNVERIFIED';END IF;
  marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',pg_catalog.clock_timestamp());
 EXCEPTION WHEN OTHERS THEN
  marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');
 END;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=marker WHERE request_id=a.request_id;
 RETURN marker;
END $event$;
REVOKE ALL ON FUNCTION reality_internal.notify_qualified_benchmark_activation_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $trigger$
DECLARE req uuid;
BEGIN
 IF TG_TABLE_NAME='governed_worker_release_approvals_v1' THEN
  PERFORM reality_internal.notify_qualified_benchmark_activation_v1(NEW.request_id);
 ELSIF TG_TABLE_NAME='governed_employee_completion_warrants_v1' THEN
  IF NEW.benchmark_activation_delegation_history->-1->>'state'='ACTIVE' THEN
   -- The grant event must start with the exact packet the owner reviewed.
   -- Later qualified packets are considered by their independent events.
   req:=(NEW.benchmark_activation_delegation_history->-1->>'consent_request_id')::uuid;
   IF req IS NOT NULL THEN PERFORM reality_internal.notify_qualified_benchmark_activation_v1(req); END IF;
  END IF;
 ELSIF TG_TABLE_NAME='owner_continuity_qualification_routes_v1' THEN
  FOR req IN SELECT a.request_id FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.owner_id=NEW.owner_id AND a.runtime_scope->>'source_ref'=NEW.source_ref
   AND a.runtime_scope->>'qualifier_receipt_sha256'=NEW.reconciliation_receipt_sha256
   AND a.state='PREPARED' AND a.activation_dispatch IS NULL
  LOOP PERFORM reality_internal.notify_qualified_benchmark_activation_v1(req);END LOOP;
 END IF;
 RETURN NEW;
END $trigger$;
REVOKE ALL ON FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1() FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS final_loop_qualified_activation_packet_v1 ON reality_internal.governed_worker_release_approvals_v1;
CREATE TRIGGER final_loop_qualified_activation_packet_v1 AFTER INSERT ON reality_internal.governed_worker_release_approvals_v1
 FOR EACH ROW WHEN (NEW.state='PREPARED' AND NEW.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE') EXECUTE FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1();
DROP TRIGGER IF EXISTS final_loop_qualified_activation_grant_v1 ON reality_internal.governed_employee_completion_warrants_v1;
CREATE TRIGGER final_loop_qualified_activation_grant_v1 AFTER UPDATE OF benchmark_activation_delegation_history ON reality_internal.governed_employee_completion_warrants_v1
 FOR EACH ROW WHEN (OLD.benchmark_activation_delegation_history IS DISTINCT FROM NEW.benchmark_activation_delegation_history) EXECUTE FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1();
DROP TRIGGER IF EXISTS final_loop_qualified_activation_recovery_v1 ON reality_internal.owner_continuity_qualification_routes_v1;
CREATE TRIGGER final_loop_qualified_activation_recovery_v1 AFTER INSERT OR UPDATE OF reconciliation_receipt_sha256,reconciliation_checked_at ON reality_internal.owner_continuity_qualification_routes_v1
 FOR EACH ROW WHEN (NEW.intake_family='SIGNED_SHIFT_SOURCE' AND NEW.reconciliation_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY') EXECUTE FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1();

CREATE OR REPLACE FUNCTION public.reality_owner_delegate_benchmark_activation_v1(p_shift_id uuid, p_request_id uuid, p_proposal_fingerprint text, p_intent text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE w record; a record; grant_record jsonb; now_at timestamptz:=pg_catalog.clock_timestamp();
BEGIN
 IF auth.jwt()->>'role' IS DISTINCT FROM 'authenticated' OR auth.uid() IS NULL
 OR p_intent NOT IN ('AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_8H','AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_UNTIL_WARRANT_COMPLETE','REVOKE_DIAGNOSTIC_BENCHMARK_ACTIVATION') THEN
 RAISE EXCEPTION 'BENCHMARK_ACTIVATION_EXPLICIT_AUTHENTICATED_OWNER_REQUIRED';END IF;
 SELECT x.*,s.planned_end_at INTO w
 FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE x.shift_id=p_shift_id AND x.owner_id=auth.uid() AND x.state='ACTIVE'
 AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' AND s.closed_at IS NULL
 AND s.authorized_at IS NOT NULL AND s.planned_start_at<=now_at AND s.planned_end_at>now_at FOR UPDATE OF x;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','BENCHMARK_ACTIVATION_PARENT_WARRANT_NOT_CURRENT');END IF;
 IF p_intent='REVOKE_DIAGNOSTIC_BENCHMARK_ACTIVATION' THEN
  UPDATE reality_internal.governed_employee_completion_warrants_v1 SET benchmark_activation_delegation_history=benchmark_activation_delegation_history||
   pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('state','REVOKED','at',now_at,'owner_id',auth.uid()))
  WHERE shift_id=p_shift_id;
  RETURN pg_catalog.jsonb_build_object('status','OWNER_BENCHMARK_ACTIVATION_DELEGATION_REVOKED');
 END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND owner_id=auth.uid() AND shift_id=p_shift_id AND proposal_fingerprint=p_proposal_fingerprint
 AND state='PREPARED' AND expires_at>now_at AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
 AND runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
 AND runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
 AND runtime_scope->'activation_artifact'->>'artifact_sha256'~'^sha256:[a-f0-9]{64}$'
 AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=runtime_scope->>'source_ref');
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','BENCHMARK_ACTIVATION_EXACT_QUALIFIED_PACKET_REQUIRED');END IF;
 grant_record:=pg_catalog.jsonb_build_object('state','ACTIVE','grant_id',pg_catalog.gen_random_uuid(),'owner_id',auth.uid(),
 'shift_id',p_shift_id,'scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY','plan_fingerprint',w.plan_fingerprint,
 'source_scope_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex'),
 'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
 'issued_at',now_at,'expires_at',CASE WHEN p_intent='AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_UNTIL_WARRANT_COMPLETE' THEN w.planned_end_at ELSE LEAST(w.planned_end_at,now_at+interval '8 hours') END,
 'completion_condition',CASE WHEN p_intent='AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_UNTIL_WARRANT_COMPLETE' THEN w.mode ELSE 'LEGACY_FIXED_TIME_DELEGATION' END,
 'consent_request_id',p_request_id,'consent_proposal_fingerprint',p_proposal_fingerprint,
 'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false);
 grant_record:=grant_record||pg_catalog.jsonb_build_object('grant_receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(grant_record::text,'UTF8')),'hex'));
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET benchmark_activation_delegation_history=benchmark_activation_delegation_history||pg_catalog.jsonb_build_array(grant_record)
 WHERE shift_id=p_shift_id AND owner_id=auth.uid();
 RETURN grant_record||pg_catalog.jsonb_build_object('status','OWNER_BENCHMARK_ACTIVATION_DELEGATION_ACTIVE',
 'activation_dispatch',(SELECT activation_dispatch FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=p_request_id));
END $function$
;
REVOKE ALL ON FUNCTION public.reality_owner_delegate_benchmark_activation_v1(uuid,uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_owner_delegate_benchmark_activation_v1(uuid,uuid,text,text) TO authenticated;

   AND r.runtime_scope->>'original_work_id'~'^work:[a-f0-9]{32}(p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $event$
DECLARE a record; w record; g jsonb; h text; tok text; bypass text; req bigint; stamp timestamptz:=pg_catalog.clock_timestamp(); marker jsonb;
BEGIN
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND state='PREPARED' AND expires_at>stamp
 AND approval_receipt_sha256 IS NULL AND claim_id IS NULL AND activation_dispatch IS NULL
 AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
 AND runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false,"independent_diagnostic_ci_verified":true,"independent_gateway_ci_verified":true,"runtime_same_shift_verified":true,"independent_qualification_branch_verified":true}'::jsonb
 AND runtime_scope->>'owner_id'=owner_id::text AND runtime_scope->>'shift_id'=shift_id::text
 AND runtime_scope->>'release_sha'=release_sha AND runtime_scope->>'release_ref'=release_ref
 AND runtime_scope->>'scheduled_alias'=scheduled_alias AND runtime_scope->>'capability_key'=capability_key
 AND runtime_scope->>'provider_release_proof_sha256'=provider_release_proof_sha256
 AND runtime_scope->>'independent_isolation_proof_sha256'=independent_isolation_proof_sha256
 AND runtime_scope->'activation_artifact'->>'artifact_kind'='GITHUB_CI_SOURCE_BUNDLE'
 AND runtime_scope->'activation_artifact'->>'artifact_sha256'~'^sha256:[a-f0-9]{64}$'
 AND runtime_scope->'activation_artifact'->>'release_sha'=release_sha
 AND runtime_scope->'activation_artifact'->>'run_id'=runtime_scope->>'diagnostic_ci_run_id'
 AND runtime_scope->>'target_deployment_id'~'^dpl_[A-Za-z0-9_-]{8,75}$'
 AND runtime_scope->>'activation_controller_host'~'^reality-[a-z0-9]+-maloney2323-5310s-projects[.]vercel[.]app$'
 AND runtime_scope->>'activation_controller_host'<>scheduled_alias
 AND NOT runtime_scope ? 'additional_source_authority'
 FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('state','NO_CURRENT_UNDISPATCHED_QUALIFIED_PACKET');END IF;
 -- Serialise competing release events for the same stable alias. A prior
 -- unresolved provider delivery must be reconciled, not overtaken.
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
 OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 prior
  WHERE prior.scheduled_alias=a.scheduled_alias AND prior.request_id<>a.request_id
   AND prior.activation_dispatch->>'state' IN ('CLAIMED_FOR_QUEUE','QUEUED','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY')
   AND prior.provider_alias_observed_at IS NULL)
 THEN RETURN pg_catalog.jsonb_build_object('state','EARLIER_ACTIVATION_DELIVERY_RECONCILIATION_REQUIRED');END IF;
 -- The existing Final Loop worker lease is shared operational evidence, not
 -- a permission grant. Never switch its release while a worker owns capacity.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
  WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
   AND l.lease_expires_at>pg_catalog.clock_timestamp()) THEN
  RETURN pg_catalog.jsonb_build_object('state','EXISTING_SIGNED_WORKER_ACTIVE_DEFER_ACTIVATION');END IF;
 SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE x.shift_id=a.shift_id AND x.owner_id=a.owner_id AND x.state='ACTIVE'
 AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' AND s.closed_at IS NULL
 AND s.authorized_at IS NOT NULL AND s.planned_start_at<=stamp AND s.planned_end_at>stamp
 AND x.plan_fingerprint=a.runtime_scope->>'plan_fingerprint';
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('state','NO_CURRENT_MAINTENANCE_WARRANT');END IF;
 g:=w.benchmark_activation_delegation_history->-1;
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
 'owner_id',a.owner_id,'shift_id',a.shift_id,'plan_fingerprint',w.plan_fingerprint,
 'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
 'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false),false)
 OR coalesce(g->>'grant_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR g->>'grant_receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((g-'grant_receipt_sha256')::text,'UTF8')),'hex')
 OR (g->>'expires_at')::timestamptz<=stamp
 OR g->>'source_scope_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
 OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=a.runtime_scope->>'source_ref')
 THEN RETURN pg_catalog.jsonb_build_object('state','STANDING_DELEGATION_NOT_CURRENT');END IF;
 -- The exact recovery demand must still be current; the independent controller
 -- repeats the full canonical qualification and grant check before consumption.
 IF NOT EXISTS(SELECT 1 FROM reality_internal.owner_continuity_qualification_routes_v1 q
 WHERE q.owner_id=a.owner_id AND q.source_ref=a.runtime_scope->>'source_ref'
 AND q.intake_family='SIGNED_SHIFT_SOURCE' AND q.reconciliation_receipt_sha256=a.runtime_scope->>'qualifier_receipt_sha256'
 AND q.reconciliation_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
 AND q.reconciliation_snapshot->>'shift_id'=a.shift_id::text
 AND q.reconciliation_snapshot->>'original_candidate_work_id'=a.runtime_scope->>'original_work_id'
 AND q.reconciliation_checked_at>stamp-interval '20 minutes')
 OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
 WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.incident_id::text=a.runtime_scope->>'diagnostic_incident_id'
 AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256' AND i.phase='DETECTED')
 THEN RETURN pg_catalog.jsonb_build_object('state','RECOVERY_DEMAND_NOT_CURRENT');END IF;
 -- Never dispatch to a supplied arbitrary URL, branch alias or production.
 -- Host came from the independently read immutable READY deployment and is
 -- frozen in the exact packet fingerprint. Existing operator authentication
 -- remains unchanged; credentials never leave the database except to that
 -- existing same-project release-control endpoint over HTTPS.
 h:=a.runtime_scope->>'activation_controller_host';
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
        max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
 INTO tok,bypass FROM vault.decrypted_secrets WHERE name IN
 ('reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
 IF coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN
  RETURN pg_catalog.jsonb_build_object('state','EXISTING_RELEASE_TRANSPORT_NOT_CONFIGURED');END IF;
 marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
 'grant_id',g->>'grant_id','release_sha',a.release_sha,'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
 'claimed_at',stamp,'production_changed',false,'activation_proven',false,'worker_dispatched_proven',false);
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=marker WHERE request_id=a.request_id AND state='PREPARED' AND activation_dispatch IS NULL;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('state','ACTIVATION_TRANSPORT_ALREADY_CLAIMED');END IF;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:='{"intent":"SWITCH_EXACT_APPROVED_RELEASE"}'::jsonb,
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||tok)||
    CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
   timeout_milliseconds:=65000);
  IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'ACTIVATION_QUEUE_UNVERIFIED';END IF;
  marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',pg_catalog.clock_timestamp());
 EXCEPTION WHEN OTHERS THEN
  marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');
 END;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=marker WHERE request_id=a.request_id;
 RETURN marker;
END $event$;
REVOKE ALL ON FUNCTION reality_internal.notify_qualified_benchmark_activation_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $trigger$
DECLARE req uuid;
BEGIN
 IF TG_TABLE_NAME='governed_worker_release_approvals_v1' THEN
  PERFORM reality_internal.notify_qualified_benchmark_activation_v1(NEW.request_id);
 ELSIF TG_TABLE_NAME='governed_employee_completion_warrants_v1' THEN
  IF NEW.benchmark_activation_delegation_history->-1->>'state'='ACTIVE' THEN
   FOR req IN SELECT a.request_id FROM reality_internal.governed_worker_release_approvals_v1 a
    WHERE a.shift_id=NEW.shift_id AND a.owner_id=NEW.owner_id AND a.state='PREPARED' AND a.activation_dispatch IS NULL
   LOOP PERFORM reality_internal.notify_qualified_benchmark_activation_v1(req); END LOOP;
  END IF;
 ELSIF TG_TABLE_NAME='owner_continuity_qualification_routes_v1' THEN
  FOR req IN SELECT a.request_id FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.owner_id=NEW.owner_id AND a.runtime_scope->>'source_ref'=NEW.source_ref
   AND a.runtime_scope->>'qualifier_receipt_sha256'=NEW.reconciliation_receipt_sha256
   AND a.state='PREPARED' AND a.activation_dispatch IS NULL
  LOOP PERFORM reality_internal.notify_qualified_benchmark_activation_v1(req);END LOOP;
 END IF;
 RETURN NEW;
END $trigger$;
REVOKE ALL ON FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1() FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS final_loop_qualified_activation_packet_v1 ON reality_internal.governed_worker_release_approvals_v1;
CREATE TRIGGER final_loop_qualified_activation_packet_v1 AFTER INSERT ON reality_internal.governed_worker_release_approvals_v1
 FOR EACH ROW WHEN (NEW.state='PREPARED' AND NEW.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE') EXECUTE FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1();
DROP TRIGGER IF EXISTS final_loop_qualified_activation_grant_v1 ON reality_internal.governed_employee_completion_warrants_v1;
CREATE TRIGGER final_loop_qualified_activation_grant_v1 AFTER UPDATE OF benchmark_activation_delegation_history ON reality_internal.governed_employee_completion_warrants_v1
 FOR EACH ROW WHEN (OLD.benchmark_activation_delegation_history IS DISTINCT FROM NEW.benchmark_activation_delegation_history) EXECUTE FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1();
DROP TRIGGER IF EXISTS final_loop_qualified_activation_recovery_v1 ON reality_internal.owner_continuity_qualification_routes_v1;
CREATE TRIGGER final_loop_qualified_activation_recovery_v1 AFTER INSERT OR UPDATE OF reconciliation_receipt_sha256,reconciliation_checked_at ON reality_internal.owner_continuity_qualification_routes_v1
 FOR EACH ROW WHEN (NEW.intake_family='SIGNED_SHIFT_SOURCE' AND NEW.reconciliation_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY') EXECUTE FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1();

CREATE OR REPLACE FUNCTION public.reality_owner_delegate_benchmark_activation_v1(p_shift_id uuid, p_request_id uuid, p_proposal_fingerprint text, p_intent text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE w record; a record; grant_record jsonb; now_at timestamptz:=pg_catalog.clock_timestamp();
BEGIN
 IF auth.jwt()->>'role' IS DISTINCT FROM 'authenticated' OR auth.uid() IS NULL
 OR p_intent NOT IN ('AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_8H','AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_UNTIL_WARRANT_COMPLETE','REVOKE_DIAGNOSTIC_BENCHMARK_ACTIVATION') THEN
 RAISE EXCEPTION 'BENCHMARK_ACTIVATION_EXPLICIT_AUTHENTICATED_OWNER_REQUIRED';END IF;
 SELECT x.*,s.planned_end_at INTO w
 FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE x.shift_id=p_shift_id AND x.owner_id=auth.uid() AND x.state='ACTIVE'
 AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' AND s.closed_at IS NULL
 AND s.authorized_at IS NOT NULL AND s.planned_start_at<=now_at AND s.planned_end_at>now_at FOR UPDATE OF x;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','BENCHMARK_ACTIVATION_PARENT_WARRANT_NOT_CURRENT');END IF;
 IF p_intent='REVOKE_DIAGNOSTIC_BENCHMARK_ACTIVATION' THEN
  UPDATE reality_internal.governed_employee_completion_warrants_v1 SET benchmark_activation_delegation_history=benchmark_activation_delegation_history||
   pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('state','REVOKED','at',now_at,'owner_id',auth.uid()))
  WHERE shift_id=p_shift_id;
  RETURN pg_catalog.jsonb_build_object('status','OWNER_BENCHMARK_ACTIVATION_DELEGATION_REVOKED');
 END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND owner_id=auth.uid() AND shift_id=p_shift_id AND proposal_fingerprint=p_proposal_fingerprint
 AND state='PREPARED' AND expires_at>now_at AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
 AND runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
 AND runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
 AND runtime_scope->'activation_artifact'->>'artifact_sha256'~'^sha256:[a-f0-9]{64}$'
 AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=runtime_scope->>'source_ref');
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','BENCHMARK_ACTIVATION_EXACT_QUALIFIED_PACKET_REQUIRED');END IF;
 grant_record:=pg_catalog.jsonb_build_object('state','ACTIVE','grant_id',pg_catalog.gen_random_uuid(),'owner_id',auth.uid(),
 'shift_id',p_shift_id,'scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY','plan_fingerprint',w.plan_fingerprint,
 'source_scope_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex'),
 'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
 'issued_at',now_at,'expires_at',CASE WHEN p_intent='AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_UNTIL_WARRANT_COMPLETE' THEN w.planned_end_at ELSE LEAST(w.planned_end_at,now_at+interval '8 hours') END,
 'completion_condition',CASE WHEN p_intent='AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_UNTIL_WARRANT_COMPLETE' THEN w.mode ELSE 'LEGACY_FIXED_TIME_DELEGATION' END,
 'consent_request_id',p_request_id,'consent_proposal_fingerprint',p_proposal_fingerprint,
 'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false);
 grant_record:=grant_record||pg_catalog.jsonb_build_object('grant_receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(grant_record::text,'UTF8')),'hex'));
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET benchmark_activation_delegation_history=benchmark_activation_delegation_history||pg_catalog.jsonb_build_array(grant_record)
 WHERE shift_id=p_shift_id AND owner_id=auth.uid();
 RETURN grant_record||pg_catalog.jsonb_build_object('status','OWNER_BENCHMARK_ACTIVATION_DELEGATION_ACTIVE',
 'activation_dispatch',(SELECT activation_dispatch FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=p_request_id));
END $function$
;
REVOKE ALL ON FUNCTION public.reality_owner_delegate_benchmark_activation_v1(uuid,uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_owner_delegate_benchmark_activation_v1(uuid,uuid,text,text) TO authenticated;

   AND r.runtime_scope->>'source_ref'~'^https://github[.]com/[^/]+/[^/]+/pull/[1-9][0-9]*(p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $event$
DECLARE a record; w record; g jsonb; h text; tok text; bypass text; req bigint; stamp timestamptz:=pg_catalog.clock_timestamp(); marker jsonb;
BEGIN
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND state='PREPARED' AND expires_at>stamp
 AND approval_receipt_sha256 IS NULL AND claim_id IS NULL AND activation_dispatch IS NULL
 AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
 AND runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false,"independent_diagnostic_ci_verified":true,"independent_gateway_ci_verified":true,"runtime_same_shift_verified":true,"independent_qualification_branch_verified":true}'::jsonb
 AND runtime_scope->>'owner_id'=owner_id::text AND runtime_scope->>'shift_id'=shift_id::text
 AND runtime_scope->>'release_sha'=release_sha AND runtime_scope->>'release_ref'=release_ref
 AND runtime_scope->>'scheduled_alias'=scheduled_alias AND runtime_scope->>'capability_key'=capability_key
 AND runtime_scope->>'provider_release_proof_sha256'=provider_release_proof_sha256
 AND runtime_scope->>'independent_isolation_proof_sha256'=independent_isolation_proof_sha256
 AND runtime_scope->'activation_artifact'->>'artifact_kind'='GITHUB_CI_SOURCE_BUNDLE'
 AND runtime_scope->'activation_artifact'->>'artifact_sha256'~'^sha256:[a-f0-9]{64}$'
 AND runtime_scope->'activation_artifact'->>'release_sha'=release_sha
 AND runtime_scope->'activation_artifact'->>'run_id'=runtime_scope->>'diagnostic_ci_run_id'
 AND runtime_scope->>'target_deployment_id'~'^dpl_[A-Za-z0-9_-]{8,75}$'
 AND runtime_scope->>'activation_controller_host'~'^reality-[a-z0-9]+-maloney2323-5310s-projects[.]vercel[.]app$'
 AND runtime_scope->>'activation_controller_host'<>scheduled_alias
 AND NOT runtime_scope ? 'additional_source_authority'
 FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('state','NO_CURRENT_UNDISPATCHED_QUALIFIED_PACKET');END IF;
 -- Serialise competing release events for the same stable alias. A prior
 -- unresolved provider delivery must be reconciled, not overtaken.
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
 OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 prior
  WHERE prior.scheduled_alias=a.scheduled_alias AND prior.request_id<>a.request_id
   AND prior.activation_dispatch->>'state' IN ('CLAIMED_FOR_QUEUE','QUEUED','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY')
   AND prior.provider_alias_observed_at IS NULL)
 THEN RETURN pg_catalog.jsonb_build_object('state','EARLIER_ACTIVATION_DELIVERY_RECONCILIATION_REQUIRED');END IF;
 -- The existing Final Loop worker lease is shared operational evidence, not
 -- a permission grant. Never switch its release while a worker owns capacity.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
  WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
   AND l.lease_expires_at>pg_catalog.clock_timestamp()) THEN
  RETURN pg_catalog.jsonb_build_object('state','EXISTING_SIGNED_WORKER_ACTIVE_DEFER_ACTIVATION');END IF;
 SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE x.shift_id=a.shift_id AND x.owner_id=a.owner_id AND x.state='ACTIVE'
 AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' AND s.closed_at IS NULL
 AND s.authorized_at IS NOT NULL AND s.planned_start_at<=stamp AND s.planned_end_at>stamp
 AND x.plan_fingerprint=a.runtime_scope->>'plan_fingerprint';
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('state','NO_CURRENT_MAINTENANCE_WARRANT');END IF;
 g:=w.benchmark_activation_delegation_history->-1;
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
 'owner_id',a.owner_id,'shift_id',a.shift_id,'plan_fingerprint',w.plan_fingerprint,
 'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
 'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false),false)
 OR coalesce(g->>'grant_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR g->>'grant_receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((g-'grant_receipt_sha256')::text,'UTF8')),'hex')
 OR (g->>'expires_at')::timestamptz<=stamp
 OR g->>'source_scope_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
 OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=a.runtime_scope->>'source_ref')
 THEN RETURN pg_catalog.jsonb_build_object('state','STANDING_DELEGATION_NOT_CURRENT');END IF;
 -- The exact recovery demand must still be current; the independent controller
 -- repeats the full canonical qualification and grant check before consumption.
 IF NOT EXISTS(SELECT 1 FROM reality_internal.owner_continuity_qualification_routes_v1 q
 WHERE q.owner_id=a.owner_id AND q.source_ref=a.runtime_scope->>'source_ref'
 AND q.intake_family='SIGNED_SHIFT_SOURCE' AND q.reconciliation_receipt_sha256=a.runtime_scope->>'qualifier_receipt_sha256'
 AND q.reconciliation_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
 AND q.reconciliation_snapshot->>'shift_id'=a.shift_id::text
 AND q.reconciliation_snapshot->>'original_candidate_work_id'=a.runtime_scope->>'original_work_id'
 AND q.reconciliation_checked_at>stamp-interval '20 minutes')
 OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
 WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.incident_id::text=a.runtime_scope->>'diagnostic_incident_id'
 AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256' AND i.phase='DETECTED')
 THEN RETURN pg_catalog.jsonb_build_object('state','RECOVERY_DEMAND_NOT_CURRENT');END IF;
 -- Never dispatch to a supplied arbitrary URL, branch alias or production.
 -- Host came from the independently read immutable READY deployment and is
 -- frozen in the exact packet fingerprint. Existing operator authentication
 -- remains unchanged; credentials never leave the database except to that
 -- existing same-project release-control endpoint over HTTPS.
 h:=a.runtime_scope->>'activation_controller_host';
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
        max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
 INTO tok,bypass FROM vault.decrypted_secrets WHERE name IN
 ('reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
 IF coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN
  RETURN pg_catalog.jsonb_build_object('state','EXISTING_RELEASE_TRANSPORT_NOT_CONFIGURED');END IF;
 marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
 'grant_id',g->>'grant_id','release_sha',a.release_sha,'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
 'claimed_at',stamp,'production_changed',false,'activation_proven',false,'worker_dispatched_proven',false);
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=marker WHERE request_id=a.request_id AND state='PREPARED' AND activation_dispatch IS NULL;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('state','ACTIVATION_TRANSPORT_ALREADY_CLAIMED');END IF;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:='{"intent":"SWITCH_EXACT_APPROVED_RELEASE"}'::jsonb,
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||tok)||
    CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
   timeout_milliseconds:=65000);
  IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'ACTIVATION_QUEUE_UNVERIFIED';END IF;
  marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',pg_catalog.clock_timestamp());
 EXCEPTION WHEN OTHERS THEN
  marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');
 END;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=marker WHERE request_id=a.request_id;
 RETURN marker;
END $event$;
REVOKE ALL ON FUNCTION reality_internal.notify_qualified_benchmark_activation_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $trigger$
DECLARE req uuid;
BEGIN
 IF TG_TABLE_NAME='governed_worker_release_approvals_v1' THEN
  PERFORM reality_internal.notify_qualified_benchmark_activation_v1(NEW.request_id);
 ELSIF TG_TABLE_NAME='governed_employee_completion_warrants_v1' THEN
  IF NEW.benchmark_activation_delegation_history->-1->>'state'='ACTIVE' THEN
   FOR req IN SELECT a.request_id FROM reality_internal.governed_worker_release_approvals_v1 a
    WHERE a.shift_id=NEW.shift_id AND a.owner_id=NEW.owner_id AND a.state='PREPARED' AND a.activation_dispatch IS NULL
   LOOP PERFORM reality_internal.notify_qualified_benchmark_activation_v1(req); END LOOP;
  END IF;
 ELSIF TG_TABLE_NAME='owner_continuity_qualification_routes_v1' THEN
  FOR req IN SELECT a.request_id FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.owner_id=NEW.owner_id AND a.runtime_scope->>'source_ref'=NEW.source_ref
   AND a.runtime_scope->>'qualifier_receipt_sha256'=NEW.reconciliation_receipt_sha256
   AND a.state='PREPARED' AND a.activation_dispatch IS NULL
  LOOP PERFORM reality_internal.notify_qualified_benchmark_activation_v1(req);END LOOP;
 END IF;
 RETURN NEW;
END $trigger$;
REVOKE ALL ON FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1() FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS final_loop_qualified_activation_packet_v1 ON reality_internal.governed_worker_release_approvals_v1;
CREATE TRIGGER final_loop_qualified_activation_packet_v1 AFTER INSERT ON reality_internal.governed_worker_release_approvals_v1
 FOR EACH ROW WHEN (NEW.state='PREPARED' AND NEW.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE') EXECUTE FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1();
DROP TRIGGER IF EXISTS final_loop_qualified_activation_grant_v1 ON reality_internal.governed_employee_completion_warrants_v1;
CREATE TRIGGER final_loop_qualified_activation_grant_v1 AFTER UPDATE OF benchmark_activation_delegation_history ON reality_internal.governed_employee_completion_warrants_v1
 FOR EACH ROW WHEN (OLD.benchmark_activation_delegation_history IS DISTINCT FROM NEW.benchmark_activation_delegation_history) EXECUTE FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1();
DROP TRIGGER IF EXISTS final_loop_qualified_activation_recovery_v1 ON reality_internal.owner_continuity_qualification_routes_v1;
CREATE TRIGGER final_loop_qualified_activation_recovery_v1 AFTER INSERT OR UPDATE OF reconciliation_receipt_sha256,reconciliation_checked_at ON reality_internal.owner_continuity_qualification_routes_v1
 FOR EACH ROW WHEN (NEW.intake_family='SIGNED_SHIFT_SOURCE' AND NEW.reconciliation_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY') EXECUTE FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1();

CREATE OR REPLACE FUNCTION public.reality_owner_delegate_benchmark_activation_v1(p_shift_id uuid, p_request_id uuid, p_proposal_fingerprint text, p_intent text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE w record; a record; grant_record jsonb; now_at timestamptz:=pg_catalog.clock_timestamp();
BEGIN
 IF auth.jwt()->>'role' IS DISTINCT FROM 'authenticated' OR auth.uid() IS NULL
 OR p_intent NOT IN ('AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_8H','AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_UNTIL_WARRANT_COMPLETE','REVOKE_DIAGNOSTIC_BENCHMARK_ACTIVATION') THEN
 RAISE EXCEPTION 'BENCHMARK_ACTIVATION_EXPLICIT_AUTHENTICATED_OWNER_REQUIRED';END IF;
 SELECT x.*,s.planned_end_at INTO w
 FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE x.shift_id=p_shift_id AND x.owner_id=auth.uid() AND x.state='ACTIVE'
 AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' AND s.closed_at IS NULL
 AND s.authorized_at IS NOT NULL AND s.planned_start_at<=now_at AND s.planned_end_at>now_at FOR UPDATE OF x;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','BENCHMARK_ACTIVATION_PARENT_WARRANT_NOT_CURRENT');END IF;
 IF p_intent='REVOKE_DIAGNOSTIC_BENCHMARK_ACTIVATION' THEN
  UPDATE reality_internal.governed_employee_completion_warrants_v1 SET benchmark_activation_delegation_history=benchmark_activation_delegation_history||
   pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('state','REVOKED','at',now_at,'owner_id',auth.uid()))
  WHERE shift_id=p_shift_id;
  RETURN pg_catalog.jsonb_build_object('status','OWNER_BENCHMARK_ACTIVATION_DELEGATION_REVOKED');
 END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND owner_id=auth.uid() AND shift_id=p_shift_id AND proposal_fingerprint=p_proposal_fingerprint
 AND state='PREPARED' AND expires_at>now_at AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
 AND runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
 AND runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
 AND runtime_scope->'activation_artifact'->>'artifact_sha256'~'^sha256:[a-f0-9]{64}$'
 AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=runtime_scope->>'source_ref');
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','BENCHMARK_ACTIVATION_EXACT_QUALIFIED_PACKET_REQUIRED');END IF;
 grant_record:=pg_catalog.jsonb_build_object('state','ACTIVE','grant_id',pg_catalog.gen_random_uuid(),'owner_id',auth.uid(),
 'shift_id',p_shift_id,'scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY','plan_fingerprint',w.plan_fingerprint,
 'source_scope_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex'),
 'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
 'issued_at',now_at,'expires_at',CASE WHEN p_intent='AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_UNTIL_WARRANT_COMPLETE' THEN w.planned_end_at ELSE LEAST(w.planned_end_at,now_at+interval '8 hours') END,
 'completion_condition',CASE WHEN p_intent='AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_UNTIL_WARRANT_COMPLETE' THEN w.mode ELSE 'LEGACY_FIXED_TIME_DELEGATION' END,
 'consent_request_id',p_request_id,'consent_proposal_fingerprint',p_proposal_fingerprint,
 'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false);
 grant_record:=grant_record||pg_catalog.jsonb_build_object('grant_receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(grant_record::text,'UTF8')),'hex'));
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET benchmark_activation_delegation_history=benchmark_activation_delegation_history||pg_catalog.jsonb_build_array(grant_record)
 WHERE shift_id=p_shift_id AND owner_id=auth.uid();
 RETURN grant_record||pg_catalog.jsonb_build_object('status','OWNER_BENCHMARK_ACTIVATION_DELEGATION_ACTIVE',
 'activation_dispatch',(SELECT activation_dispatch FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=p_request_id));
END $function$
;
REVOKE ALL ON FUNCTION public.reality_owner_delegate_benchmark_activation_v1(uuid,uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_owner_delegate_benchmark_activation_v1(uuid,uuid,text,text) TO authenticated;

   ORDER BY r.expires_at LIMIT 50 FOR UPDATE OF r SKIP LOCKED
 LOOP
  SELECT * INTO h FROM net._http_response WHERE id=(a.activation_dispatch->>'network_request_id')::bigint
   AND status_code=403 AND timed_out=false AND error_msg IS NULL
   AND created>=(a.activation_dispatch->>'claimed_at')::timestamptz
   AND created<=(a.activation_dispatch->>'claimed_at')::timestamptz+interval '2 minutes';
  IF NOT FOUND THEN CONTINUE;END IF;
  BEGIN body:=h.content::jsonb; EXCEPTION WHEN invalid_text_representation THEN CONTINUE;END;
  IF body IS DISTINCT FROM '{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","production_changed":false,"original_job_completed":false,"owner_approval_granted_by_controller":false,"new_shift_started":false}'::jsonb THEN CONTINUE;END IF;
  evidence:=pg_catalog.jsonb_build_object('schema','reality-operational-provider-return-v1',
   'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
   'source_ref',a.runtime_scope->>'source_ref','continuity_root_id',a.runtime_scope->>'continuity_root_id',
   'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
   'continuity_revision',a.runtime_scope->'continuity_revision',
   'request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'release_sha',a.release_sha,
   'network_request_id',h.id,'provider_http_status',h.status_code,'observed_at',h.created,
   'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(h.content,'UTF8')),'hex'),
   'blocker_code','GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED',
   'investigation_only',true,'root_cause_verified',false,'replay_authorized',false,
   'execution_authorized',false,'installation_authorized',false,'production_changed',false,
   'original_job_completed',false,'activation_proven',false);
  digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
  INSERT INTO reality_internal.owner_shift_continuity_incidents_v1
   (owner_id,shift_id,kind,evidence_key,error_summary,evidence_sha256,source_evidence)
   VALUES(a.owner_id,a.shift_id,'ELIGIBLE_WORK_NO_DISPATCH',
    pg_catalog.substr(digest,8),'Qualified diagnostic release activation was rejected by the existing controller: HTTP 403 GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED. Investigate service authentication and reconcile the delivery without replay.',digest,evidence)
   ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||
   pg_catalog.jsonb_build_object('return_observation',evidence||pg_catalog.jsonb_build_object('evidence_sha256',digest))
   WHERE request_id=a.request_id AND NOT (activation_dispatch ? 'return_observation');
  observed:=observed+1;
 END LOOP;
 RETURN observed;
END $return$;
REVOKE ALL ON FUNCTION reality_internal.observe_qualified_benchmark_activation_returns_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.notify_qualified_benchmark_activation_v1(p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $event$
DECLARE a record; w record; g jsonb; h text; tok text; bypass text; req bigint; stamp timestamptz:=pg_catalog.clock_timestamp(); marker jsonb;
BEGIN
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND state='PREPARED' AND expires_at>stamp
 AND approval_receipt_sha256 IS NULL AND claim_id IS NULL AND activation_dispatch IS NULL
 AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
 AND runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false,"independent_diagnostic_ci_verified":true,"independent_gateway_ci_verified":true,"runtime_same_shift_verified":true,"independent_qualification_branch_verified":true}'::jsonb
 AND runtime_scope->>'owner_id'=owner_id::text AND runtime_scope->>'shift_id'=shift_id::text
 AND runtime_scope->>'release_sha'=release_sha AND runtime_scope->>'release_ref'=release_ref
 AND runtime_scope->>'scheduled_alias'=scheduled_alias AND runtime_scope->>'capability_key'=capability_key
 AND runtime_scope->>'provider_release_proof_sha256'=provider_release_proof_sha256
 AND runtime_scope->>'independent_isolation_proof_sha256'=independent_isolation_proof_sha256
 AND runtime_scope->'activation_artifact'->>'artifact_kind'='GITHUB_CI_SOURCE_BUNDLE'
 AND runtime_scope->'activation_artifact'->>'artifact_sha256'~'^sha256:[a-f0-9]{64}$'
 AND runtime_scope->'activation_artifact'->>'release_sha'=release_sha
 AND runtime_scope->'activation_artifact'->>'run_id'=runtime_scope->>'diagnostic_ci_run_id'
 AND runtime_scope->>'target_deployment_id'~'^dpl_[A-Za-z0-9_-]{8,75}$'
 AND runtime_scope->>'activation_controller_host'~'^reality-[a-z0-9]+-maloney2323-5310s-projects[.]vercel[.]app$'
 AND runtime_scope->>'activation_controller_host'<>scheduled_alias
 AND NOT runtime_scope ? 'additional_source_authority'
 FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('state','NO_CURRENT_UNDISPATCHED_QUALIFIED_PACKET');END IF;
 -- Serialise competing release events for the same stable alias. A prior
 -- unresolved provider delivery must be reconciled, not overtaken.
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
 OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 prior
  WHERE prior.scheduled_alias=a.scheduled_alias AND prior.request_id<>a.request_id
   AND prior.activation_dispatch->>'state' IN ('CLAIMED_FOR_QUEUE','QUEUED','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY')
   AND prior.provider_alias_observed_at IS NULL)
 THEN RETURN pg_catalog.jsonb_build_object('state','EARLIER_ACTIVATION_DELIVERY_RECONCILIATION_REQUIRED');END IF;
 -- The existing Final Loop worker lease is shared operational evidence, not
 -- a permission grant. Never switch its release while a worker owns capacity.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
  WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
   AND l.lease_expires_at>pg_catalog.clock_timestamp()) THEN
  RETURN pg_catalog.jsonb_build_object('state','EXISTING_SIGNED_WORKER_ACTIVE_DEFER_ACTIVATION');END IF;
 SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE x.shift_id=a.shift_id AND x.owner_id=a.owner_id AND x.state='ACTIVE'
 AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' AND s.closed_at IS NULL
 AND s.authorized_at IS NOT NULL AND s.planned_start_at<=stamp AND s.planned_end_at>stamp
 AND x.plan_fingerprint=a.runtime_scope->>'plan_fingerprint';
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('state','NO_CURRENT_MAINTENANCE_WARRANT');END IF;
 g:=w.benchmark_activation_delegation_history->-1;
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
 'owner_id',a.owner_id,'shift_id',a.shift_id,'plan_fingerprint',w.plan_fingerprint,
 'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
 'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false),false)
 OR coalesce(g->>'grant_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR g->>'grant_receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((g-'grant_receipt_sha256')::text,'UTF8')),'hex')
 OR (g->>'expires_at')::timestamptz<=stamp
 OR g->>'source_scope_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
 OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=a.runtime_scope->>'source_ref')
 THEN RETURN pg_catalog.jsonb_build_object('state','STANDING_DELEGATION_NOT_CURRENT');END IF;
 -- The exact recovery demand must still be current; the independent controller
 -- repeats the full canonical qualification and grant check before consumption.
 IF NOT EXISTS(SELECT 1 FROM reality_internal.owner_continuity_qualification_routes_v1 q
 WHERE q.owner_id=a.owner_id AND q.source_ref=a.runtime_scope->>'source_ref'
 AND q.intake_family='SIGNED_SHIFT_SOURCE' AND q.reconciliation_receipt_sha256=a.runtime_scope->>'qualifier_receipt_sha256'
 AND q.reconciliation_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
 AND q.reconciliation_snapshot->>'shift_id'=a.shift_id::text
 AND q.reconciliation_snapshot->>'original_candidate_work_id'=a.runtime_scope->>'original_work_id'
 AND q.reconciliation_checked_at>stamp-interval '20 minutes')
 OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
 WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.incident_id::text=a.runtime_scope->>'diagnostic_incident_id'
 AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256' AND i.phase='DETECTED')
 THEN RETURN pg_catalog.jsonb_build_object('state','RECOVERY_DEMAND_NOT_CURRENT');END IF;
 -- Never dispatch to a supplied arbitrary URL, branch alias or production.
 -- Host came from the independently read immutable READY deployment and is
 -- frozen in the exact packet fingerprint. Existing operator authentication
 -- remains unchanged; credentials never leave the database except to that
 -- existing same-project release-control endpoint over HTTPS.
 h:=a.runtime_scope->>'activation_controller_host';
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
        max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
 INTO tok,bypass FROM vault.decrypted_secrets WHERE name IN
 ('reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
 IF coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN
  RETURN pg_catalog.jsonb_build_object('state','EXISTING_RELEASE_TRANSPORT_NOT_CONFIGURED');END IF;
 marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
 'grant_id',g->>'grant_id','release_sha',a.release_sha,'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
 'claimed_at',stamp,'production_changed',false,'activation_proven',false,'worker_dispatched_proven',false);
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=marker WHERE request_id=a.request_id AND state='PREPARED' AND activation_dispatch IS NULL;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('state','ACTIVATION_TRANSPORT_ALREADY_CLAIMED');END IF;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:='{"intent":"SWITCH_EXACT_APPROVED_RELEASE"}'::jsonb,
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||tok)||
    CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
   timeout_milliseconds:=65000);
  IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'ACTIVATION_QUEUE_UNVERIFIED';END IF;
  marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',pg_catalog.clock_timestamp());
 EXCEPTION WHEN OTHERS THEN
  marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');
 END;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=marker WHERE request_id=a.request_id;
 RETURN marker;
END $event$;
REVOKE ALL ON FUNCTION reality_internal.notify_qualified_benchmark_activation_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $trigger$
DECLARE req uuid;
BEGIN
 IF TG_TABLE_NAME='governed_worker_release_approvals_v1' THEN
  PERFORM reality_internal.notify_qualified_benchmark_activation_v1(NEW.request_id);
 ELSIF TG_TABLE_NAME='governed_employee_completion_warrants_v1' THEN
  IF NEW.benchmark_activation_delegation_history->-1->>'state'='ACTIVE' THEN
   FOR req IN SELECT a.request_id FROM reality_internal.governed_worker_release_approvals_v1 a
    WHERE a.shift_id=NEW.shift_id AND a.owner_id=NEW.owner_id AND a.state='PREPARED' AND a.activation_dispatch IS NULL
   LOOP PERFORM reality_internal.notify_qualified_benchmark_activation_v1(req); END LOOP;
  END IF;
 ELSIF TG_TABLE_NAME='owner_continuity_qualification_routes_v1' THEN
  FOR req IN SELECT a.request_id FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.owner_id=NEW.owner_id AND a.runtime_scope->>'source_ref'=NEW.source_ref
   AND a.runtime_scope->>'qualifier_receipt_sha256'=NEW.reconciliation_receipt_sha256
   AND a.state='PREPARED' AND a.activation_dispatch IS NULL
  LOOP PERFORM reality_internal.notify_qualified_benchmark_activation_v1(req);END LOOP;
 END IF;
 RETURN NEW;
END $trigger$;
REVOKE ALL ON FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1() FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS final_loop_qualified_activation_packet_v1 ON reality_internal.governed_worker_release_approvals_v1;
CREATE TRIGGER final_loop_qualified_activation_packet_v1 AFTER INSERT ON reality_internal.governed_worker_release_approvals_v1
 FOR EACH ROW WHEN (NEW.state='PREPARED' AND NEW.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE') EXECUTE FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1();
DROP TRIGGER IF EXISTS final_loop_qualified_activation_grant_v1 ON reality_internal.governed_employee_completion_warrants_v1;
CREATE TRIGGER final_loop_qualified_activation_grant_v1 AFTER UPDATE OF benchmark_activation_delegation_history ON reality_internal.governed_employee_completion_warrants_v1
 FOR EACH ROW WHEN (OLD.benchmark_activation_delegation_history IS DISTINCT FROM NEW.benchmark_activation_delegation_history) EXECUTE FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1();
DROP TRIGGER IF EXISTS final_loop_qualified_activation_recovery_v1 ON reality_internal.owner_continuity_qualification_routes_v1;
CREATE TRIGGER final_loop_qualified_activation_recovery_v1 AFTER INSERT OR UPDATE OF reconciliation_receipt_sha256,reconciliation_checked_at ON reality_internal.owner_continuity_qualification_routes_v1
 FOR EACH ROW WHEN (NEW.intake_family='SIGNED_SHIFT_SOURCE' AND NEW.reconciliation_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY') EXECUTE FUNCTION reality_internal.on_qualified_benchmark_activation_event_v1();

CREATE OR REPLACE FUNCTION public.reality_owner_delegate_benchmark_activation_v1(p_shift_id uuid, p_request_id uuid, p_proposal_fingerprint text, p_intent text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE w record; a record; grant_record jsonb; now_at timestamptz:=pg_catalog.clock_timestamp();
BEGIN
 IF auth.jwt()->>'role' IS DISTINCT FROM 'authenticated' OR auth.uid() IS NULL
 OR p_intent NOT IN ('AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_8H','AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_UNTIL_WARRANT_COMPLETE','REVOKE_DIAGNOSTIC_BENCHMARK_ACTIVATION') THEN
 RAISE EXCEPTION 'BENCHMARK_ACTIVATION_EXPLICIT_AUTHENTICATED_OWNER_REQUIRED';END IF;
 SELECT x.*,s.planned_end_at INTO w
 FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE x.shift_id=p_shift_id AND x.owner_id=auth.uid() AND x.state='ACTIVE'
 AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' AND s.closed_at IS NULL
 AND s.authorized_at IS NOT NULL AND s.planned_start_at<=now_at AND s.planned_end_at>now_at FOR UPDATE OF x;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','BENCHMARK_ACTIVATION_PARENT_WARRANT_NOT_CURRENT');END IF;
 IF p_intent='REVOKE_DIAGNOSTIC_BENCHMARK_ACTIVATION' THEN
  UPDATE reality_internal.governed_employee_completion_warrants_v1 SET benchmark_activation_delegation_history=benchmark_activation_delegation_history||
   pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('state','REVOKED','at',now_at,'owner_id',auth.uid()))
  WHERE shift_id=p_shift_id;
  RETURN pg_catalog.jsonb_build_object('status','OWNER_BENCHMARK_ACTIVATION_DELEGATION_REVOKED');
 END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND owner_id=auth.uid() AND shift_id=p_shift_id AND proposal_fingerprint=p_proposal_fingerprint
 AND state='PREPARED' AND expires_at>now_at AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
 AND runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
 AND runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
 AND runtime_scope->'activation_artifact'->>'artifact_sha256'~'^sha256:[a-f0-9]{64}$'
 AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=runtime_scope->>'source_ref');
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','BENCHMARK_ACTIVATION_EXACT_QUALIFIED_PACKET_REQUIRED');END IF;
 grant_record:=pg_catalog.jsonb_build_object('state','ACTIVE','grant_id',pg_catalog.gen_random_uuid(),'owner_id',auth.uid(),
 'shift_id',p_shift_id,'scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY','plan_fingerprint',w.plan_fingerprint,
 'source_scope_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex'),
 'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
 'issued_at',now_at,'expires_at',CASE WHEN p_intent='AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_UNTIL_WARRANT_COMPLETE' THEN w.planned_end_at ELSE LEAST(w.planned_end_at,now_at+interval '8 hours') END,
 'completion_condition',CASE WHEN p_intent='AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_UNTIL_WARRANT_COMPLETE' THEN w.mode ELSE 'LEGACY_FIXED_TIME_DELEGATION' END,
 'consent_request_id',p_request_id,'consent_proposal_fingerprint',p_proposal_fingerprint,
 'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false);
 grant_record:=grant_record||pg_catalog.jsonb_build_object('grant_receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(grant_record::text,'UTF8')),'hex'));
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET benchmark_activation_delegation_history=benchmark_activation_delegation_history||pg_catalog.jsonb_build_array(grant_record)
 WHERE shift_id=p_shift_id AND owner_id=auth.uid();
 RETURN grant_record||pg_catalog.jsonb_build_object('status','OWNER_BENCHMARK_ACTIVATION_DELEGATION_ACTIVE',
 'activation_dispatch',(SELECT activation_dispatch FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=p_request_id));
END $function$
;
REVOKE ALL ON FUNCTION public.reality_owner_delegate_benchmark_activation_v1(uuid,uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_owner_delegate_benchmark_activation_v1(uuid,uuid,text,text) TO authenticated;
