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
DECLARE a record; h record; body jsonb; evidence jsonb; digest text; blocker text; classification text; observed integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'ACTIVATION_RETURN_OBSERVER_POSTGRES_REQUIRED';END IF;
 PERFORM reality_internal.record_diagnostic_activation_supersessions_v1(p_shift_id);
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
   AND r.activation_dispatch->>'network_request_id'~'^[1-9][0-9]{0,17}$'
   AND r.runtime_scope->>'original_work_id'~'^work:[a-f0-9]{32}$'
   AND r.runtime_scope->>'source_ref'~'^https://github[.]com/[^/]+/[^/]+/pull/[1-9][0-9]*$'
   ORDER BY r.expires_at LIMIT 50 FOR UPDATE OF r SKIP LOCKED
 LOOP
  SELECT * INTO h FROM net._http_response WHERE id=(a.activation_dispatch->>'network_request_id')::bigint
   AND (status_code>=400 OR timed_out IS TRUE OR error_msg IS NOT NULL)
   AND created>=(a.activation_dispatch->>'claimed_at')::timestamptz
   AND created<=(a.activation_dispatch->>'claimed_at')::timestamptz+interval '2 minutes';
  IF NOT FOUND THEN CONTINUE;END IF;
  -- Transport evidence does not establish the downstream effect. Only the
  -- exact controller rejection contract identifies its pre-effect auth gate.
  BEGIN body:=h.content::jsonb; EXCEPTION WHEN invalid_text_representation THEN body:=NULL;END;
  blocker:='GOVERNED_RELEASE_DELIVERY_OUTCOME_UNVERIFIED';
  classification:=CASE WHEN h.timed_out IS TRUE THEN 'TRANSPORT_TIMEOUT'
    WHEN h.error_msg IS NOT NULL THEN 'TRANSPORT_FAILURE'
    WHEN h.status_code=401 THEN 'AUTHENTICATION_REJECTED'
    WHEN h.status_code=403 THEN 'ACCESS_DENIED'
    WHEN h.status_code=429 THEN 'RATE_LIMITED'
    WHEN h.status_code>=500 THEN 'PROVIDER_UNAVAILABLE'
    ELSE 'PROVIDER_REQUEST_REJECTED' END;
  IF h.status_code=403 AND h.timed_out IS FALSE AND h.error_msg IS NULL
   AND body='{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","production_changed":false,"original_job_completed":false,"owner_approval_granted_by_controller":false,"new_shift_started":false}'::jsonb
  THEN blocker:='GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED';classification:='AUTHENTICATION_REJECTED';END IF;
  evidence:=pg_catalog.jsonb_build_object('schema','reality-operational-provider-return-v1',
   'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
   'source_ref',a.runtime_scope->>'source_ref','continuity_root_id',a.runtime_scope->>'continuity_root_id',
   'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
   'continuity_revision',a.runtime_scope->'continuity_revision',
   'request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'release_sha',a.release_sha,
   'network_request_id',h.id,'provider_http_status',h.status_code,'observed_at',h.created,
   'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(coalesce(h.content,''),'UTF8')),'hex'),
   'blocker_code',blocker,'failure_classification',classification,
   'transport_timed_out',coalesce(h.timed_out,false),'transport_error_observed',h.error_msg IS NOT NULL,
   'investigation_only',true,'root_cause_verified',false,'replay_authorized',false,
   'execution_authorized',false,'installation_authorized',false,'production_changed',false,
   'original_job_completed',false,'activation_proven',false);
  digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
  INSERT INTO reality_internal.owner_shift_continuity_incidents_v1
   (owner_id,shift_id,kind,evidence_key,error_summary,evidence_sha256,source_evidence)
   VALUES(a.owner_id,a.shift_id,'ELIGIBLE_WORK_NO_DISPATCH',
    pg_catalog.substr(digest,8),'Qualified diagnostic activation return: '||blocker||' ('||classification||'). Independently investigate and reconcile the existing delivery without replay.',digest,evidence)
   ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||
   pg_catalog.jsonb_build_object('return_observation',evidence||pg_catalog.jsonb_build_object('evidence_sha256',digest))
   WHERE request_id=a.request_id AND NOT (activation_dispatch ? 'return_observation');
  observed:=observed+1;
 END LOOP;
 -- An authenticated, consumed activation interrupted by a database restart
 -- is not a pre-effect rejection. Preserve the claim and report the missing
 -- terminal observation to the same continuity incident ledger. A recycled
 -- pg_net request ID is not a witness to the historical provider effect.
 FOR a IN SELECT r.* FROM reality_internal.governed_worker_release_approvals_v1 r
  JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=r.shift_id AND s.owner_id=r.owner_id
  WHERE (p_shift_id IS NULL OR r.shift_id=p_shift_id)
   AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
   AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND r.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","production_changed":false,"child_execution_enabled":false,"parent_delivery_enabled":false}'::jsonb
   AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL
   AND r.approval_receipt_sha256~'^sha256:[a-f0-9]{64}
REVOKE ALL ON FUNCTION reality_internal.observe_qualified_benchmark_activation_returns_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Existing Recovery Qualifier's independent control-plane diagnostic adapter.
-- An observation does not need a worker lease to be classified, and does not
-- confer an execution, credential mutation, alias write or replay permission.
CREATE OR REPLACE FUNCTION reality_internal.qualify_operational_activation_recovery_v1(p_shift_id uuid DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $qualify_return$
DECLARE a record; ev jsonb; q jsonb; kind text; action text; token_configured boolean; n integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'OPERATIONAL_RECOVERY_QUALIFIER_POSTGRES_REQUIRED';END IF;
 FOR a IN SELECT r.*,i.incident_id,i.source_evidence AS incident_evidence,i.evidence_sha256 AS incident_digest
  FROM reality_internal.governed_worker_release_approvals_v1 r
  JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=r.owner_id AND i.shift_id=r.shift_id
   AND i.evidence_sha256=r.activation_dispatch->'return_observation'->>'evidence_sha256'
  JOIN reality_internal.governed_employee_shifts_v1 s ON s.owner_id=r.owner_id AND s.shift_id=r.shift_id
  JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.owner_id=r.owner_id AND w.shift_id=r.shift_id
    AND w.plan_fingerprint=s.plan_fingerprint AND w.plan_fingerprint=r.runtime_scope->>'plan_fingerprint'
  WHERE (p_shift_id IS NULL OR r.shift_id=p_shift_id)
   AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
   AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
   AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) item WHERE item->>'source_ref'=r.runtime_scope->>'source_ref')
   AND i.phase IN ('DETECTED','BLOCKED_NEEDS_EVIDENCE')
   AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND r.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND r.activation_dispatch->>'state'='QUEUED'
   AND r.activation_dispatch ? 'return_observation' AND NOT(r.activation_dispatch ? 'recovery_qualification')
   AND r.claim_id IS NULL AND r.approval_receipt_sha256 IS NULL AND r.provider_alias_observed_at IS NULL
   AND i.source_evidence @> '{"schema":"reality-operational-provider-return-v1","investigation_only":true,"root_cause_verified":false,"replay_authorized":false,"execution_authorized":false,"installation_authorized":false,"production_changed":false,"original_job_completed":false,"activation_proven":false}'::jsonb
   AND i.source_evidence->>'owner_id'=r.owner_id::text AND i.source_evidence->>'shift_id'=r.shift_id::text
   AND i.source_evidence->>'original_work_id'=r.runtime_scope->>'original_work_id'
   AND i.source_evidence->>'source_ref'=r.runtime_scope->>'source_ref'
   AND i.source_evidence->>'request_id'=r.request_id::text
   AND i.source_evidence->>'proposal_fingerprint'=r.proposal_fingerprint
   AND i.source_evidence->>'release_sha'=r.release_sha
   AND i.source_evidence->>'network_request_id'=r.activation_dispatch->>'network_request_id'
   AND i.source_evidence=((r.activation_dispatch->'return_observation')-'evidence_sha256'::text)
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
  ORDER BY r.expires_at LIMIT 50 FOR UPDATE OF r SKIP LOCKED
 LOOP
  ev:=a.incident_evidence;
  -- Classify the existing immutable evidence, including legacy observations.
  -- Only bounded fixed codes leave this adapter; raw transport text and
  -- credentials never enter the qualifier, employee context or user projection.
  kind:=CASE WHEN ev->>'blocker_code'='GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED' THEN 'AUTHENTICATION_REJECTED'
    WHEN ev->>'failure_classification' IN ('AUTHENTICATION_REJECTED','ACCESS_DENIED','RATE_LIMITED','TRANSPORT_TIMEOUT','TRANSPORT_FAILURE','PROVIDER_UNAVAILABLE','PROVIDER_REQUEST_REJECTED')
     THEN ev->>'failure_classification' ELSE 'INDETERMINATE' END;
  action:=CASE kind WHEN 'AUTHENTICATION_REJECTED' THEN 'VERIFY_BOUND_PROVIDER_CREDENTIAL'
    WHEN 'ACCESS_DENIED' THEN 'VERIFY_PROVIDER_TOKEN_SCOPE_AND_RESOURCE_ACCESS'
    WHEN 'RATE_LIMITED' THEN 'READ_PROVIDER_RATE_LIMIT_AND_RECONCILE_NO_REPLAY'
    ELSE 'RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY' END;
  token_configured:=NULL;
  IF kind='AUTHENTICATION_REJECTED' THEN
   SELECT count(*)=1 AND coalesce(pg_catalog.bool_and(decrypted_secret~'^[a-f0-9]{64}$'),false)
    INTO token_configured FROM vault.decrypted_secrets WHERE name='reality_final_loop_release_operator_token_v1';
  END IF;
  q:=pg_catalog.jsonb_build_object('schema','reality-operational-recovery-qualification-v1',
   'status','QUALIFIED_INDEPENDENT_CONTROL_PLANE_INVESTIGATION','owner_id',a.owner_id,'shift_id',a.shift_id,
   'original_work_id',ev->>'original_work_id','source_ref',ev->>'source_ref','incident_id',a.incident_id,
   'request_id',a.request_id,'source_evidence_sha256',a.incident_digest,
   'classification',kind,'next_governed_action',action,
   'existing_diagnostic_boundary','INDEPENDENT_RELEASE_CONTROL_PLANE',
   'source_credential_configured',token_configured,'target_credential_binding_verified',false,
   'investigation_worker_required',false,'provider_effect_verified',false,
   'root_cause_verified',false,'replay_authorized',false,'execution_authorized',false,
   'installation_authorized',false,'production_changed',false,'original_job_completed',false);
  q:=q||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(q::text,'UTF8')),'hex'),'qualified_at',pg_catalog.clock_timestamp());
  UPDATE reality_internal.governed_worker_release_approvals_v1
   SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_qualification',q)
   WHERE request_id=a.request_id AND NOT(activation_dispatch ? 'recovery_qualification');
  n:=n+1;
 END LOOP;
 RETURN n;
END $qualify_return$;
REVOKE ALL ON FUNCTION reality_internal.qualify_operational_activation_recovery_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Reuse the existing Vault-bound operator credential without copying it to
-- Vercel or exposing it to the model. The signed transport is purpose-bound
-- to one exact durable packet, immutable deployment and fresh delivery.
CREATE OR REPLACE FUNCTION reality_internal.verify_benchmark_release_transport_v1(p_message text,p_signature text)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path='' AS $transport_verify$
 SELECT count(*)=1 AND coalesce(pg_catalog.bool_and(
  decrypted_secret~'^[a-f0-9]{64}$' AND p_signature~'^[a-f0-9]{64}$' AND
  pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(p_message,'UTF8'),pg_catalog.convert_to(decrypted_secret,'UTF8'),'sha256'),'hex')=p_signature),false)
 FROM vault.decrypted_secrets WHERE name='reality_final_loop_release_operator_token_v1';
$transport_verify$;
REVOKE ALL ON FUNCTION reality_internal.verify_benchmark_release_transport_v1(text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.verify_benchmark_release_transport_v1(text,text) TO service_role;

-- The standing owner grant is a scope boundary, not a permission to replay
-- the old packet. Recovery does not require the old qualification to remain
-- fresh: the successor must independently qualify again before any effect.
CREATE OR REPLACE FUNCTION reality_internal.benchmark_rejected_delivery_current_v1(p_request_id uuid)
RETURNS boolean LANGUAGE sql SET search_path='' AS $rejected_current$
 SELECT EXISTS(
  SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=a.shift_id AND s.owner_id=a.owner_id
  JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id AND w.plan_fingerprint=s.plan_fingerprint
  JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=a.owner_id AND i.shift_id=a.shift_id
   AND i.evidence_sha256=a.activation_dispatch->'return_observation'->>'evidence_sha256'
  CROSS JOIN LATERAL (SELECT w.benchmark_activation_delegation_history->-1 AS g) gr
  WHERE a.request_id=p_request_id AND a.state IN ('PREPARED','EXPIRED_UNAPPROVED')
   AND a.claim_id IS NULL AND a.approval_receipt_sha256 IS NULL AND a.provider_alias_observed_at IS NULL
   AND a.expires_at<=pg_catalog.clock_timestamp()
   AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND a.activation_dispatch->>'state'='QUEUED'
   AND a.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND a.runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
   AND i.phase IN ('DETECTED','BLOCKED_NEEDS_EVIDENCE')
   AND i.source_evidence=((a.activation_dispatch->'return_observation')-'evidence_sha256'::text)
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND i.source_evidence->>'blocker_code'='GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED'
   AND i.source_evidence->>'request_id'=a.request_id::text
   AND i.source_evidence->>'original_work_id'=a.runtime_scope->>'original_work_id'
   AND i.source_evidence->>'source_ref'=a.runtime_scope->>'source_ref'
   AND i.source_evidence->>'proposal_fingerprint'=a.proposal_fingerprint
   AND i.source_evidence->>'release_sha'=a.release_sha
   AND a.activation_dispatch->'recovery_qualification'->>'status'='QUALIFIED_INDEPENDENT_CONTROL_PLANE_INVESTIGATION'
   AND a.activation_dispatch->'recovery_qualification'->>'source_evidence_sha256'=i.evidence_sha256
   AND a.activation_dispatch->'recovery_qualification'->>'incident_id'=i.incident_id::text
   AND a.activation_dispatch->'recovery_qualification'->>'receipt_sha256'=
    'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(((a.activation_dispatch->'recovery_qualification')-'receipt_sha256'::text-'qualified_at'::text)::text,'UTF8')),'hex')
   AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
   AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   AND gr.g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
     'owner_id',a.owner_id,'shift_id',a.shift_id,'plan_fingerprint',w.plan_fingerprint,
     'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
     'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false)
   AND (gr.g->>'expires_at')::timestamptz>pg_catalog.clock_timestamp()
   AND gr.g->>'grant_receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((gr.g-'grant_receipt_sha256')::text,'UTF8')),'hex')
   AND gr.g->>'source_scope_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=a.runtime_scope->>'source_ref')
   AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 consent WHERE consent.request_id::text=gr.g->>'consent_request_id'
     AND consent.owner_id=a.owner_id AND consent.shift_id=a.shift_id AND consent.proposal_fingerprint=gr.g->>'consent_proposal_fingerprint')
 );
$rejected_current$;
REVOKE ALL ON FUNCTION reality_internal.benchmark_rejected_delivery_current_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.benchmark_rejected_delivery_current_v1(uuid) TO service_role;

-- The existing watchdog can initiate the independent controller even when
-- the signed worker is unavailable. Pin selection is separately verified,
-- benchmark-only configuration, never a model-provided URL or authority.
CREATE OR REPLACE FUNCTION reality_internal.notify_qualified_benchmark_recovery_v1()
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $recover_notify$
DECLARE a record; h record; pin jsonb; marker jsonb; body jsonb; observation jsonb; history jsonb; prior_target text; pre_effect boolean; tok text; bypass text; issued bigint; signature text; req bigint; n integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'RECOVERY_TRANSPORT_POSTGRES_REQUIRED';END IF;
 FOR a IN SELECT r.* FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE r.activation_dispatch ? 'recovery_target'
   AND reality_internal.benchmark_rejected_delivery_current_v1(r.request_id)
  ORDER BY r.prepared_at LIMIT 10 FOR UPDATE OF r SKIP LOCKED
 LOOP
  pin:=a.activation_dispatch->'recovery_target';
  IF NOT coalesce(pin @> '{"benchmark_only":true,"independent_ci_verified":true,"ready_preview_verified":true}'::jsonb,false)
   OR coalesce(pin->>'host','')!~'^reality-[a-z0-9]+-maloney2323-5310s-projects[.]vercel[.]app$'
   OR coalesce(pin->>'deployment_id','')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
   OR coalesce(pin->>'commit','')!~'^[a-f0-9]{40}$'
   OR pin->>'branch' IS DISTINCT FROM a.release_ref OR pin->>'host'=a.scheduled_alias
   OR pin->>'deployment_id'=a.runtime_scope->>'target_deployment_id'
   OR NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
   OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
     AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp())
  THEN CONTINUE;END IF;
  -- Every terminal transport return is part of the same original recovery.
  -- Preserve the previous attempt and the exact returned facts, rather than
  -- leaving an authenticated but rejected diagnostic indefinitely queued.
  marker:=a.activation_dispatch->'recovery_transport';
  history:=coalesce(a.activation_dispatch->'recovery_transport_history','[]'::jsonb);
  IF marker IS NOT NULL THEN
   IF marker->>'state'<>'QUEUED' OR coalesce(marker->>'network_request_id','')!~'^[0-9]{1,18}$'
     OR marker->>'queued_at' IS NULL THEN CONTINUE;END IF;
   SELECT * INTO h FROM net._http_response WHERE id=(marker->>'network_request_id')::bigint
    AND created>=(marker->>'queued_at')::timestamptz
    AND created<=(marker->>'queued_at')::timestamptz+interval '3 minutes';
   IF NOT FOUND THEN CONTINUE;END IF;
   BEGIN body:=h.content::jsonb; EXCEPTION WHEN invalid_text_representation THEN body:=NULL;END;
   pre_effect:=coalesce(h.status_code=409 AND h.timed_out IS FALSE AND h.error_msg IS NULL
    AND marker->>'authenticated_at' IS NOT NULL
    AND body @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb
    AND coalesce(body->>'qualification_status','')~'^[A-Z][A-Z0-9_]{3,110}$',false);
   observation:=pg_catalog.jsonb_build_object('schema','reality-operational-recovery-return-v1','request_id',a.request_id,
    'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
    'recovery_qualification_sha256',a.activation_dispatch->'recovery_qualification'->>'receipt_sha256',
    'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
    'network_request_id',h.id,'observed_at',h.created,'provider_http_status',h.status_code,
    'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(coalesce(h.content,''),'UTF8')),'hex'),
    'status',CASE WHEN pre_effect THEN 'QUALIFICATION_REJECTED_BEFORE_RELEASE_EFFECT' ELSE 'RECOVERY_RETURN_EFFECT_UNVERIFIED' END,
    'qualification_status',CASE WHEN pre_effect THEN body->>'qualification_status' ELSE NULL END,
    'next_governed_action',CASE WHEN pre_effect THEN 'REQUALIFY_CORRECTED_EXISTING_PROVIDER_PATH' ELSE 'RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY' END,
    'prior_diagnostic_delivery_effect_verified_absent',pre_effect,'execution_authorized',false,'replay_authorized',false,'production_changed',false,'original_job_completed',false);
   observation:=observation||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(observation::text,'UTF8')),'hex'));
   IF NOT(marker ? 'return_observation') THEN
    marker:=marker||pg_catalog.jsonb_build_object('return_observation',observation);
    UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker)
     WHERE request_id=a.request_id;
   ELSIF marker->'return_observation' IS DISTINCT FROM observation THEN CONTINUE;END IF;
   -- A different independently qualified preview is a fresh diagnostic
   -- continuation, not replay of the rejected controller delivery.
   -- The unresolved original activation fence remains intact. No mutation
   -- can be attempted if the previous transport's effect is uncertain.
   IF NOT pre_effect OR pin->>'commit'=marker->>'target_commit' OR pin->>'deployment_id'=marker->>'target_deployment'
    OR coalesce(pin->>'verified_at','')='' OR (pin->>'verified_at')::timestamptz<=h.created
    OR pg_catalog.jsonb_typeof(history)<>'array' OR pg_catalog.jsonb_array_length(history)>=2
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) item WHERE item->>'target_commit'=pin->>'commit' OR item->>'target_deployment'=pin->>'deployment_id')
   THEN CONTINUE;END IF;
   history:=history||pg_catalog.jsonb_build_array(marker);
   UPDATE reality_internal.governed_worker_release_approvals_v1
    SET activation_dispatch=(activation_dispatch-'recovery_transport'::text)||pg_catalog.jsonb_build_object('recovery_transport_history',history)
    WHERE request_id=a.request_id AND activation_dispatch->'recovery_transport'=marker;
   IF NOT FOUND THEN CONTINUE;END IF;
  END IF;
  SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
         max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
   INTO tok,bypass FROM vault.decrypted_secrets WHERE name IN ('reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
  IF coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN CONTINUE;END IF;
  issued:=floor(extract(epoch FROM pg_catalog.clock_timestamp()))::bigint;
  signature:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',
   'RECOVER_REJECTED_DIAGNOSTIC_RELEASE',a.request_id::text,a.proposal_fingerprint,pin->>'commit',pin->>'deployment_id',issued::text),'UTF8'),
   pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
  marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','issued_at',issued,'target_commit',pin->>'commit','target_deployment',pin->>'deployment_id',
    'replay_authorized',false,'execution_authorized',false,'production_changed',false);
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker)
   WHERE request_id=a.request_id AND NOT(activation_dispatch ? 'recovery_transport');
  IF NOT FOUND THEN CONTINUE;END IF;
  BEGIN
   req:=net.http_post(url:='https://'||(pin->>'host')||'/api/reality/governed-worker-release-control-plane',
    body:=pg_catalog.jsonb_build_object('intent','RECOVER_REJECTED_DIAGNOSTIC_RELEASE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',signature),
    headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
      CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
    timeout_milliseconds:=65000);
   IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'RECOVERY_QUEUE_UNVERIFIED';END IF;
   marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',pg_catalog.clock_timestamp());
  EXCEPTION WHEN OTHERS THEN marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');END;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker)
   WHERE request_id=a.request_id;
  n:=n+1;
 END LOOP;
 -- Reconcile only a still-current exact prepared packet. The existing
 -- notifier owns the locked no-authentication proof and grant checks.
 FOR a IN SELECT r.request_id FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE r.state='PREPARED' AND r.expires_at>pg_catalog.clock_timestamp()
   AND r.claim_id IS NULL AND r.approval_receipt_sha256 IS NULL AND r.provider_alias_observed_at IS NULL
   AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND r.runtime_scope->>'diagnostic_only'='true'
   AND r.activation_dispatch->>'state'='QUEUED'
   AND NOT(r.activation_dispatch ? 'authenticated_at')
   AND NOT(r.activation_dispatch ? 'preauthentication_restart_history')
   AND r.activation_dispatch->>'queued_at' IS NOT NULL
   AND (r.activation_dispatch->>'queued_at')::timestamptz<pg_catalog.pg_postmaster_start_time()
  ORDER BY r.prepared_at LIMIT 10
 LOOP
  BEGIN
   IF reality_internal.notify_qualified_benchmark_activation_v1(a.request_id)->>'state'='QUEUED' THEN n:=n+1;END IF;
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'ACTIVATION_RESTART_RECONCILIATION_PENDING SQLSTATE=%',SQLSTATE;END;
 END LOOP;
 -- The existing watchdog is also the missed-preparation recovery boundary.
 -- Reuse the latest independently observed diagnostic release and its
 -- immutable receipt; the preparation adapter owns all exact grant checks.
 IF pg_catalog.to_regprocedure('reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid)') IS NOT NULL THEN
  FOR a IN SELECT r.request_id FROM reality_internal.governed_worker_release_approvals_v1 r
   WHERE r.state='CLAIMED_ONCE' AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
    AND r.runtime_scope->>'diagnostic_only'='true'
    -- A failed test-preparation worker can also have a new diagnostic incident.
    -- The preparation reader, not the prior capability type, qualifies it.
    AND r.provider_alias_observed_at IS NOT NULL
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
      WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.provider_alias_observed_at)
   ORDER BY r.provider_alias_observed_at DESC LIMIT 10
  LOOP
   BEGIN
    IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(a.request_id) IS NOT NULL THEN n:=n+1;END IF;
   EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'DIAGNOSTIC_REVIEW_PREPARATION_PENDING_DURABLE_EVIDENCE_RETAINED SQLSTATE=%',SQLSTATE;
   END;
  END LOOP;
 END IF;
 RETURN n;
END $recover_notify$;
REVOKE ALL ON FUNCTION reality_internal.notify_qualified_benchmark_recovery_v1() FROM PUBLIC,anon,authenticated,service_role;


-- Preparation-only continuation of a completed diagnostic on the existing
-- release ledger. The standing grant, signed run, current evidence and
-- exact original are independently checked. No new authority is created.
CREATE OR REPLACE FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $review_prepare_read$
DECLARE a record; w record; g jsonb; evidence jsonb; d jsonb; interruption jsonb; failed_retry jsonb;
BEGIN
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_request_id AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL
  AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND r.provider_alias_observed_at IS NOT NULL
  AND r.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND r.runtime_scope->>'target_deployment_id'~'^dpl_[A-Za-z0-9_-]{8,75}$'
  AND r.release_sha~'^[a-f0-9]{40}$' AND r.release_ref~'^[A-Za-z0-9][A-Za-z0-9/_-]{3,145}$'
  AND r.runtime_scope->>'owner_id'=r.owner_id::text AND r.runtime_scope->>'shift_id'=r.shift_id::text
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE x.shift_id=a.shift_id AND x.owner_id=a.owner_id AND x.state='ACTIVE'
  AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
  AND x.plan_fingerprint=a.runtime_scope->>'plan_fingerprint'
  AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL AND s.planned_start_at<=clock_timestamp() AND s.planned_end_at>clock_timestamp();
 IF NOT FOUND THEN RETURN NULL;END IF;
 g:=w.benchmark_activation_delegation_history->-1;
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
  'owner_id',a.owner_id,'shift_id',a.shift_id,'plan_fingerprint',w.plan_fingerprint,
  'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
  'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false),false)
  OR (g->>'expires_at')::timestamptz<=clock_timestamp()
  OR g->>'grant_receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((g-'grant_receipt_sha256')::text,'UTF8')),'hex')
  OR g->>'source_scope_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=a.runtime_scope->>'source_ref')
  OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 c
   WHERE c.request_id::text=g->>'consent_request_id' AND c.owner_id=a.owner_id AND c.shift_id=a.shift_id
    AND c.proposal_fingerprint=g->>'consent_proposal_fingerprint' AND a.prepared_at>=c.prepared_at)
  THEN RETURN NULL;END IF;

 -- A fresh interruption is a new exact preparation demand, not a completed investigation.
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true' THEN
  SELECT i.source_evidence->'interrupted_operation_receipt' INTO interruption
  FROM reality_internal.owner_shift_continuity_incidents_v1 i
  JOIN reality_internal.signed_worker_actual_runs_v1 run
   ON run.run_id::text=i.source_evidence->'interrupted_operation_receipt'->>'run_id'
   AND run.status='FAILED' AND run.finished_at IS NOT NULL
   AND run.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
   AND wake.owner_id=i.owner_id AND wake.shift_id=i.shift_id AND wake.release_claim_id=a.claim_id
   AND wake.running_release_sha=a.release_sha AND wake.release_receipt_sha256=run.interrupted_evidence_failure_v1->>'release_receipt_sha256'
  WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.incident_id::text=d->>'diagnostic_incident_id'
   AND i.phase='DETECTED' AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
   AND i.evidence_sha256=d->>'diagnostic_evidence_sha256'
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND i.source_evidence @> '{"blocker_code":"LEASE_EXPIRED_UNSETTLED","investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","provider_outcome_verified":false,"provider_nonexecution_verified":false,"replay_authorized":false,"execution_authorized":false,"installation_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb
   AND i.source_evidence->>'original_work_id'=d->>'original_work_id' AND i.source_evidence->>'source_ref'=d->>'source_ref'
   AND run.interrupted_evidence_failure_v1->>'release_claim_id'=a.claim_id::text
   AND run.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((run.interrupted_evidence_failure_v1-'receipt_sha256'::text)::text,'UTF8')),'hex');
  IF interruption IS NOT NULL AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
   WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
    AND p.capability_key=a.capability_key AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
    AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
    AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','INTERRUPTED_DIAGNOSTIC_SUCCESSOR',
    'interruption_receipt_sha256',interruption->>'receipt_sha256','grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
  RETURN NULL;
 END IF;
 -- A failed claimed investigation is neither a fresh interruption nor a
 -- successful review. Reuse the existing preparation transport with its
 -- own receipt and one-use marker, without resetting the attempt budget.
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
  'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
 AND pg_catalog.to_regprocedure('reality_internal.read_failed_qualifier_diagnostic_retry_v1(uuid)') IS NOT NULL THEN
  failed_retry:=reality_internal.read_failed_qualifier_diagnostic_retry_v1(a.claim_id);
  IF failed_retry->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.capability_key=a.capability_key AND p.request_id<>a.request_id AND p.prepared_at>a.prepared_at
     AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
     AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY',
    'retry_receipt_sha256',failed_retry->>'receipt_sha256',
    'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
 END IF;
 IF a.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN RETURN NULL;END IF;
 IF a.runtime_scope->>'diagnostic_review_continuation_v1'='true' THEN
  IF pg_catalog.to_regprocedure('reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text)') IS NULL THEN RETURN NULL;END IF;
  evidence:=reality_internal.read_qualified_diagnostic_test_scope_v1(a.shift_id,a.runtime_scope->>'original_work_id',NULL);
  d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
  IF NOT coalesce(d @> pg_catalog.jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY',
    'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref',
    'original_work_id',a.runtime_scope->>'original_work_id','diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
    'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256','continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
    'continuity_revision',a.runtime_scope->'continuity_revision','diagnostic_test_preparation_v1',true,
    'diagnostic_review_receipt_sha256',evidence->>'review_receipt_sha256'),false)
   OR evidence->>'status' IS DISTINCT FROM 'EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED'
   OR evidence->>'grant_receipt_sha256' IS DISTINCT FROM g->>'grant_receipt_sha256'
   OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.runtime_scope->>'diagnostic_test_preparation_v1'='true'
     AND p.runtime_scope->>'diagnostic_review_receipt_sha256'=evidence->>'review_receipt_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
   THEN RETURN NULL;END IF;
  RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
   'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
   'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
 END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
  a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
  a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint);
 IF evidence->>'evidence_kind' IS DISTINCT FROM 'QUALIFIER_ARCHITECTURE_DIAGNOSTIC'
  OR evidence->>'incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
  OR evidence->>'review_predecessor_receipt_sha256' IS DISTINCT FROM a.runtime_scope->>'diagnostic_evidence_sha256'
  OR coalesce(evidence->>'investigation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 i WHERE i.incident_id=(evidence->>'incident_id')::uuid)
  THEN RETURN NULL;END IF;
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF d->>'status' IS DISTINCT FROM 'EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY'
  OR d->>'owner_id' IS DISTINCT FROM a.owner_id::text OR d->>'shift_id' IS DISTINCT FROM a.shift_id::text
  OR d->>'original_work_id' IS DISTINCT FROM a.runtime_scope->>'original_work_id'
  OR d->>'source_ref' IS DISTINCT FROM a.runtime_scope->>'source_ref'
  OR d->>'diagnostic_incident_id' IS DISTINCT FROM evidence->>'incident_id'
  OR d->>'diagnostic_evidence_sha256' IS DISTINCT FROM evidence->>'review_predecessor_receipt_sha256'
  OR d->>'qualifier_receipt_sha256' IS DISTINCT FROM evidence->>'qualifier_receipt_sha256'
  OR d->>'continuity_head_sha256' IS DISTINCT FROM a.runtime_scope->>'continuity_head_sha256'
  OR d->>'continuity_revision' IS DISTINCT FROM a.runtime_scope->>'continuity_revision'
  OR NOT coalesce(d @> '{"diagnostic_only":true,"read_only":true,"execution_authorized":false,"installation_authorized":false,"replay_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb,false)
  THEN RETURN NULL;END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.capability_key=a.capability_key AND p.runtime_scope->>'original_work_id'=d->>'original_work_id'
   AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
   AND p.runtime_scope->>'diagnostic_review_continuation_v1'='true'
   AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
  THEN RETURN NULL;END IF;
 RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
  'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
  'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
END $review_prepare_read$;
REVOKE ALL ON FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(uuid) TO service_role;

-- The branch-managed preview is a discovery address for PREPARATION ONLY.
-- It can never receive the activation/alias-write transport. The controller
-- independently verifies its immutable deployment, CI and standing grant
-- before the existing exact-packet trigger initiates activation.
CREATE OR REPLACE FUNCTION reality_internal.notify_benchmark_diagnostic_review_preparation_v1(p_request_id uuid)
RETURNS bigint LANGUAGE plpgsql SET search_path='' AS $review_prepare_notify$
DECLARE a record; d jsonb; h text; tok text; bypass text; marker jsonb; history jsonb; hret record; b jsonb; stamp timestamptz:=clock_timestamp(); issued bigint; sig text; req bigint; marker_key text; history_key text; evidence_key text; domain text; preauth_timeout boolean:=false; returned jsonb; restart_receipt jsonb; restart_binding text;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=p_request_id FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL;END IF;
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
  OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at>stamp) THEN RETURN NULL;END IF;
 d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
 IF d IS NULL THEN RETURN NULL;END IF;
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_preparation_preview_host_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
 INTO h,tok,bypass FROM vault.decrypted_secrets WHERE name IN
  ('reality_final_loop_release_preparation_preview_host_v1','reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
 IF coalesce(h,'')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
  OR h=a.scheduled_alias OR coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN RETURN NULL;END IF;
 marker_key:=CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' ELSE 'review_preparation' END;
 evidence_key:=CASE marker_key WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
 history_key:=marker_key||'_history';
 marker:=a.activation_dispatch->marker_key;
 history:=coalesce(a.activation_dispatch->history_key,'[]'::jsonb);
 IF marker IS NOT NULL THEN
  -- A consumed receipt is never reused. A later, independently observed
  -- database restart may reconcile a distinct authenticated interruption
  -- within the existing history limit and the same preparation-only scope.
  -- A terminal authentication timeout may be reconciled before a fresh
  -- preparation-only delivery if the locked marker proves no committed auth.
  IF marker->>'state'<>'QUEUED' OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR (marker->>'queued_at')::timestamptz>stamp-interval '5 minutes'
   OR pg_catalog.jsonb_typeof(history)<>'array' OR pg_catalog.jsonb_array_length(history)>=2 THEN RETURN NULL;END IF;
  SELECT * INTO hret FROM net._http_response WHERE id=(marker->>'network_request_id')::bigint
   AND status_code IN (403,409,503) AND timed_out IS FALSE AND error_msg IS NULL
   AND created>=(marker->>'queued_at')::timestamptz AND created<=(marker->>'queued_at')::timestamptz+interval '2 minutes';
  IF NOT FOUND THEN
   -- A missing unlogged transport return after a restart is an observed
   -- continuity gap, not proof that the authenticated operation did not run.
   -- Preserve the qualified frontier and exact evidence for reconciliation.
   IF marker->>'authenticated_at' IS NOT NULL
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND marker->>'issued_at'~'^[0-9]{1,18}$'
    AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
    AND pg_catalog.pg_postmaster_start_time()>(marker->>'authenticated_at')::timestamptz
    AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
    AND NOT EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    AND NOT EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    AND NOT (marker ? 'restart_gap_observation') THEN
    returned:=pg_catalog.jsonb_build_object(
     'schema','reality-preparation-restart-gap-observation-v1',
     'status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
     'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
     'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
     'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
     'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
     'investigation_receipt_sha256',marker->>'investigation_receipt_sha256',
     'diagnostic_review_receipt_sha256',marker->>'diagnostic_review_receipt_sha256',
     'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
     'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
     'database_started_at',pg_catalog.pg_postmaster_start_time(),'observed_at',stamp,
     'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
     'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
     'replay_authorized',false,'original_job_completed',false,'production_changed',false);
    returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
    UPDATE reality_internal.governed_worker_release_approvals_v1
     SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker||pg_catalog.jsonb_build_object('restart_gap_observation',returned))
     WHERE request_id=a.request_id AND activation_dispatch->marker_key=marker;
   END IF;
   -- Only the exact frozen-test preparation lane can consume a restart
   -- observation. A new preparation is not a replay of the old worker or
   -- an assertion that its provider outcome is known. The existing insert
   -- trigger fences late controller writes to the newly authenticated target.
   restart_receipt:=marker->'restart_gap_observation';
   IF marker_key<>'review_preparation' OR d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
    OR restart_receipt IS NULL
    OR restart_receipt->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=restart_receipt->>'receipt_sha256' OR prior->>'restart_reconciliation_receipt_sha256'=restart_receipt->>'receipt_sha256')
    OR (marker ? 'restart_reconciliation_receipt_sha256' AND NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256' AND prior->'return_observation'->>'status'='FRESH_PREPARATION_ONLY_FENCED' AND prior->'return_observation'->>'restart_receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'))
    OR NOT coalesce(restart_receipt @> pg_catalog.jsonb_build_object(
      'schema','reality-preparation-restart-gap-observation-v1','status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
      'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
      'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
      'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
      'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
      'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
      'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256',
      'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
      'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
      'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
      'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
      'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
    OR restart_receipt->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((restart_receipt-'receipt_sha256')::text,'UTF8')),'hex')
    OR (restart_receipt->>'database_started_at')::timestamptz<=(marker->>'authenticated_at')::timestamptz
    OR (restart_receipt->>'database_started_at')::timestamptz>pg_catalog.pg_postmaster_start_time()
    OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
    OR EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    OR EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
      WHERE successor.request_id<>a.request_id AND successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
       AND successor.scheduled_alias=a.scheduled_alias AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
       AND successor.runtime_scope->>'source_ref'=d->>'source_ref'
       AND successor.runtime_scope->>'diagnostic_review_receipt_sha256'=d->>'diagnostic_review_receipt_sha256')
   THEN RETURN NULL;END IF;
   restart_binding:=restart_receipt->>'receipt_sha256';
   returned:=pg_catalog.jsonb_build_object('schema','reality-preparation-restart-reconciliation-v1',
    'restart_receipt_sha256',restart_binding,'status','FRESH_PREPARATION_ONLY_FENCED',
    'request_id',a.request_id,'reconciled_at',stamp,'successor_packet_observed_absent',true,
    'previous_signature_expired',true,'provider_outcome_verified',false,
    'preparation_only',true,'execution_authorized',false,'installation_authorized',false,
    'replay_authorized',false,'original_job_completed',false,'production_changed',false);
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
  ELSE
  -- A recovered preparation can only advance again on new restart evidence,
  -- not on a potentially reused transient HTTP identity.
  IF marker ? 'restart_reconciliation_receipt_sha256' THEN RETURN NULL;END IF;
  BEGIN b:=hret.content::jsonb; EXCEPTION WHEN invalid_text_representation THEN RETURN NULL;END;
  preauth_timeout:=coalesce(hret.status_code=503
   AND NOT (marker ? 'authenticated_at') AND NOT (marker ? 'target_commit') AND NOT (marker ? 'target_deployment')
   AND marker->>'issued_at'~'^[0-9]{1,18}$'
   AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
   AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
   AND b @> '{"status":"GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED","provider_failure":{"provider":"SUPABASE","operation":"reality_authenticate_benchmark_release_transport_v1","classification":"TIMEOUT","automatic_replay_permitted":false,"effect_reconciliation_required":true},"next_governed_action":"RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
     WHERE successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
      AND successor.scheduled_alias=a.scheduled_alias AND successor.request_id<>a.request_id
      AND successor.prepared_at>=(marker->>'queued_at')::timestamptz
      AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
      AND successor.runtime_scope->>'source_ref'=d->>'source_ref'),false);
  -- The row lock and expired signature fence delayed authentication.
  -- No effect is inferred and no execution is replayed.
  IF NOT preauth_timeout THEN
   IF marker->>'authenticated_at' IS NULL THEN RETURN NULL;END IF;
  IF NOT (
   (hret.status_code=409 AND coalesce(b @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
   OR (hret.status_code=403 AND marker_key='diagnostic_retry_preparation'
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND coalesce(b @> '{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
  ) THEN RETURN NULL;END IF;
  END IF;
  returned:=pg_catalog.jsonb_build_object('http_status',hret.status_code,'observed_at',hret.created,
    'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(hret.content,'UTF8')),'hex'),
    'qualification_status',b->>'qualification_status','release_switch_attempted',false,'execution_authorized',false);
  IF preauth_timeout THEN
   returned:=returned||pg_catalog.jsonb_build_object('schema','reality-preparation-authentication-timeout-reconciliation-v1',
    'request_id',a.request_id,'previous_network_request_id',(marker->>'network_request_id')::bigint,
    'previous_issued_at',(marker->>'issued_at')::bigint,'reconciled_at',stamp,
    'authentication_commit_observed_absent',true,'successor_packet_observed_absent',true,'previous_signature_expired',true,
    'preparation_only',true,'provider_outcome_verified',false,'replay_authorized',false,
    'original_job_completed',false,'production_changed',false);
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
  END IF;
  END IF; -- retained response or independently bound restart observation
  history:=history||pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('return_observation',returned));
 END IF;
 issued:=floor(extract(epoch FROM stamp))::bigint;
 sig:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|',domain,
  'PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR',a.request_id::text,a.proposal_fingerprint,a.release_ref,h,
  d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_evidence_sha256' END,restart_binding,issued::text),'UTF8'),pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
 marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','issued_at',issued,'controller_host',h,'release_ref',a.release_ref,
  evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','grant_receipt_sha256',d->>'grant_receipt_sha256',
  'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END;
 IF restart_binding IS NOT NULL THEN marker:=marker||pg_catalog.jsonb_build_object('restart_reconciliation_receipt_sha256',restart_binding);END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=coalesce(activation_dispatch,'{}'::jsonb)||pg_catalog.jsonb_build_object(marker_key,marker,history_key,history)
 WHERE request_id=a.request_id;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:=pg_catalog.jsonb_build_object('intent','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR','request_id',a.request_id,
    'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',sig),
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
    CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
   timeout_milliseconds:=65000);
  IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'REVIEW_PREPARATION_QUEUE_UNVERIFIED';END IF;
  marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',clock_timestamp());
 EXCEPTION WHEN OTHERS THEN marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');req:=NULL;END;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker)
 WHERE request_id=a.request_id;
 RETURN req;
END $review_prepare_notify$;
REVOKE ALL ON FUNCTION reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_authenticate_benchmark_release_transport_v1(p_request_id uuid,p_proposal_fingerprint text,p_intent text,p_issued_at bigint,p_signature text,p_target_commit text,p_target_deployment text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $authenticate_transport$
DECLARE a record; marker jsonb; is_recovery boolean; msg text; d jsonb; marker_key text; evidence_key text; domain text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RELEASE_TRANSPORT_SERVICE_ONLY';END IF;
 IF p_intent NOT IN ('SWITCH_EXACT_APPROVED_RELEASE','RECOVER_REJECTED_DIAGNOSTIC_RELEASE','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR')
  OR p_request_id IS NULL OR p_issued_at IS NULL OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
  OR coalesce(p_signature,'')!~'^[a-f0-9]{64}$' OR coalesce(p_target_commit,'')!~'^[a-f0-9]{40}$'
  OR coalesce(p_target_deployment,'')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;

 -- A preparation request is bound to the previously observed exact
 -- diagnostic and a fresh one-use signature. It cannot enter switch logic.
 IF p_intent='PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR' THEN
  SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
  WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint AND state='CLAIMED_ONCE' FOR UPDATE;
  IF NOT FOUND OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR a.release_sha=p_target_commit OR a.runtime_scope->>'target_deployment_id'=p_target_deployment
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
  marker_key:=CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' ELSE 'review_preparation' END;
 evidence_key:=CASE marker_key WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
  marker:=a.activation_dispatch->marker_key;
  IF d IS NULL OR marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
   OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text OR marker->>'release_ref' IS DISTINCT FROM a.release_ref
   OR coalesce(marker->>'controller_host','')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR marker->>'grant_receipt_sha256' IS DISTINCT FROM d->>'grant_receipt_sha256'
   OR (marker_key='review_preparation' AND marker ? 'restart_reconciliation_receipt_sha256' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'review_preparation_history','[]'::jsonb)) prior
    WHERE prior ? 'restart_gap_observation'
     AND (prior->>'target_commit'=p_target_commit OR prior->>'target_deployment'=p_target_deployment)))
   OR (marker_key='diagnostic_retry_preparation' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'diagnostic_retry_preparation_history','[]'::jsonb)) old
    WHERE old->'return_observation'->>'http_status'='403'
     AND (old->>'target_commit'=p_target_commit OR old->>'target_deployment'=p_target_deployment)))
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  msg:=pg_catalog.concat_ws('|',domain,p_intent,a.request_id::text,a.proposal_fingerprint,
   a.release_ref,marker->>'controller_host',d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_evidence_sha256' END,marker->>'restart_reconciliation_receipt_sha256',p_issued_at::text);
  IF abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',clock_timestamp(),'target_commit',p_target_commit,'target_deployment',p_target_deployment);
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker) WHERE request_id=a.request_id;
  RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
   'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',d->>'source_ref','original_work_id',d->>'original_work_id',
   'target_commit',p_target_commit,'target_deployment',p_target_deployment,'target_release_ref',a.release_ref,'intent',p_intent,
   evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','preparation_only',true,'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END;
 END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint
  AND claim_id IS NULL AND approval_receipt_sha256 IS NULL AND provider_alias_observed_at IS NULL
  AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' FOR UPDATE;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 is_recovery:=p_intent='RECOVER_REJECTED_DIAGNOSTIC_RELEASE';
 IF is_recovery THEN
  IF NOT reality_internal.benchmark_rejected_delivery_current_v1(a.request_id) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch->'recovery_transport';
 ELSE
  IF a.state<>'PREPARED' OR a.expires_at<=pg_catalog.clock_timestamp()
   OR p_target_commit<>a.release_sha OR p_target_deployment IS DISTINCT FROM a.runtime_scope->>'target_deployment_id'
   OR reality_internal.benchmark_activation_grant_current_v1(a.owner_id,a.shift_id,a.runtime_scope) IS NULL
  THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch;
 END IF;
 IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
  OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text
  OR marker->>'target_commit' IS DISTINCT FROM p_target_commit
  OR marker->>'target_deployment' IS DISTINCT FROM p_target_deployment
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 msg:=pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',p_intent,a.request_id::text,a.proposal_fingerprint,p_target_commit,p_target_deployment,p_issued_at::text);
 IF NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',pg_catalog.clock_timestamp());
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=CASE WHEN is_recovery
  THEN activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker) ELSE marker END
 WHERE request_id=a.request_id;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
  'target_commit',p_target_commit,'target_deployment',p_target_deployment,'intent',p_intent,'execution_authorized',false,'production_changed',false);
END $authenticate_transport$;
REVOKE ALL ON FUNCTION public.reality_authenticate_benchmark_release_transport_v1(uuid,text,text,bigint,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_authenticate_benchmark_release_transport_v1(uuid,text,text,bigint,text,text,text) TO service_role;

-- The previous delivery may be reconciled only on exact pre-effect rejection,
-- durable response digest and independent provider readback of the previous
-- alias. Never manufacture a successful alias observation or permit replay.
CREATE OR REPLACE FUNCTION public.reality_reconcile_rejected_benchmark_release_v1(p_request_id uuid,p_proposal_fingerprint text,p_observation jsonb,p_target_commit text,p_target_deployment text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $reconcile_rejection$
DECLARE a record; h record; evidence jsonb; receipt text; marker jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RELEASE_RECONCILIATION_SERVICE_ONLY';END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint FOR UPDATE;
 IF NOT FOUND OR NOT reality_internal.benchmark_rejected_delivery_current_v1(p_request_id)
 THEN RETURN pg_catalog.jsonb_build_object('status','REJECTED_RELEASE_RECONCILIATION_UNVERIFIED');END IF;
 marker:=a.activation_dispatch->'recovery_transport';
 IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker->>'target_commit' IS DISTINCT FROM p_target_commit
  OR marker->>'target_deployment' IS DISTINCT FROM p_target_deployment
  OR marker->>'authenticated_at' IS NULL OR (marker->>'authenticated_at')::timestamptz<pg_catalog.clock_timestamp()-interval '2 minutes'
  OR NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
  OR NOT coalesce(p_observation @> pg_catalog.jsonb_build_object('provider','VERCEL','independently_observed',true,'project_verified',true,'preview_only',true,
    'alias',a.scheduled_alias,'deployment_id',a.runtime_scope->>'rollback_previous_deployment_id',
    'resolved_release_sha',a.previous_release_sha,'resolved_branch',a.previous_release_ref),false)
  OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp())
 THEN RETURN pg_catalog.jsonb_build_object('status','REJECTED_RELEASE_RECONCILIATION_UNVERIFIED');END IF;
 SELECT * INTO h FROM net._http_response WHERE id=(a.activation_dispatch->>'network_request_id')::bigint
 AND status_code=403 AND timed_out=false AND error_msg IS NULL
 AND created=(a.activation_dispatch->'return_observation'->>'observed_at')::timestamptz
 AND 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(content,'UTF8')),'hex')=a.activation_dispatch->'return_observation'->>'response_sha256';
 IF NOT FOUND OR h.content::jsonb IS DISTINCT FROM '{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","production_changed":false,"original_job_completed":false,"owner_approval_granted_by_controller":false,"new_shift_started":false}'::jsonb
 THEN RETURN pg_catalog.jsonb_build_object('status','REJECTED_RELEASE_RECONCILIATION_UNVERIFIED');END IF;
 evidence:=pg_catalog.jsonb_build_object('schema','reality-pre-effect-release-rejection-reconciliation-v1','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'response_sha256',a.activation_dispatch->'return_observation'->>'response_sha256','qualification_receipt_sha256',a.activation_dispatch->'recovery_qualification'->>'receipt_sha256',
  'independent_alias_observation',p_observation,'credential_transport_authenticated',true,'old_request_replay_permitted',false,
  'old_release_effect_verified_absent',true,'original_job_completed',false,'execution_authorized',false,'production_changed',false,'observed_at',pg_catalog.clock_timestamp());
 receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET state='EXPIRED_UNAPPROVED',
  activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('state','RECONCILED_PRE_EFFECT_REJECTION','recovery_reconciliation',evidence||pg_catalog.jsonb_build_object('receipt_sha256',receipt))
 WHERE request_id=a.request_id;
 RETURN pg_catalog.jsonb_build_object('status','PRE_EFFECT_REJECTION_INDEPENDENTLY_RECONCILED','receipt_sha256',receipt,'old_request_replay_permitted',false,'fresh_qualification_required',true,'production_changed',false);
END $reconcile_rejection$;
REVOKE ALL ON FUNCTION public.reality_reconcile_rejected_benchmark_release_v1(uuid,text,jsonb,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_reconcile_rejected_benchmark_release_v1(uuid,text,jsonb,text,text) TO service_role;


-- Retrieve durable, exact release lineage. A historical delivery can remain
-- outcome-unknown while its operational fence is independently superseded.
-- Never infer that the old provider effect did not occur.
CREATE OR REPLACE FUNCTION reality_internal.read_diagnostic_activation_supersession_v1(
 p_prior_request_id uuid,p_expected_current_sha text DEFAULT NULL,p_expected_current_deployment text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $supersession$
DECLARE a record; proof jsonb; n integer;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 old
 WHERE old.request_id=p_prior_request_id AND old.state='CLAIMED_ONCE' AND old.claim_id IS NOT NULL
  AND old.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND old.provider_alias_observed_at IS NULL AND old.provider_alias_observed_deployment_id IS NULL
  AND old.expires_at<clock_timestamp()-interval '2 minutes'
  AND old.claimed_at IS NOT NULL AND old.claimed_at<old.expires_at
  AND old.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND old.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND old.runtime_scope->>'original_work_id'~'^work:[a-f0-9]{32}$'
  AND old.runtime_scope->>'diagnostic_evidence_sha256'~'^sha256:[a-f0-9]{64}$'
  AND old.runtime_scope->>'continuity_head_sha256'~'^sha256:[a-f0-9]{64}$'
  AND old.activation_dispatch->>'state'='QUEUED'
  AND old.activation_dispatch->>'request_id'=old.request_id::text
  AND old.activation_dispatch->>'proposal_fingerprint'=old.proposal_fingerprint
  AND old.activation_dispatch->>'release_sha'=old.release_sha
  AND old.activation_dispatch->>'network_request_id'~'^[1-9][0-9]{0,17}$'
  AND old.activation_dispatch->>'authenticated_at' IS NOT NULL
  AND (old.activation_dispatch->>'authenticated_at')::timestamptz<=old.claimed_at
  AND NOT coalesce(old.activation_authority ? 'rollback_claim_id',false)
  AND NOT EXISTS(SELECT 1 FROM net.http_request_queue h WHERE h.id::text=old.activation_dispatch->>'network_request_id')
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.release_claim_id=old.claim_id);
 IF NOT FOUND THEN RETURN NULL;END IF;
 WITH RECURSIVE witnessed AS MATERIALIZED (
  SELECT b.request_id,b.release_sha,b.release_ref,b.previous_release_sha,b.previous_release_ref,
   b.runtime_scope->>'target_deployment_id' AS deployment,
   b.runtime_scope->>'rollback_previous_deployment_id' AS previous_deployment,
   b.provider_alias_observed_at,b.prepared_at,b.claimed_at,b.claim_id,
   w.worker_run_id,w.release_receipt_sha256,r.finished_at,
   ev.event_id,ev.source_receipt_sha256
  FROM reality_internal.governed_worker_release_approvals_v1 b
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.release_claim_id=b.claim_id
   AND w.owner_id=b.owner_id AND w.shift_id=b.shift_id AND w.running_release_sha=b.release_sha
   AND w.running_release_ref=b.release_ref AND w.operating_lane='NORMAL_SIGNED_SHIFT'
   AND b.capability_key=ANY(w.registered_capabilities)
   AND w.release_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    pg_catalog.concat_ws('|',w.worker_run_id::text,w.owner_id::text,w.shift_id::text,w.running_release_sha,
     w.running_release_ref,w.release_claim_id::text,pg_catalog.array_to_string(w.registered_capabilities,',')),'UTF8')),'hex')
  JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=w.worker_run_id
   AND r.status='COMPLETED' AND r.started_at>=b.provider_alias_observed_at AND r.finished_at>=w.recorded_at
  JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.governed_wake_worker_run_id=w.worker_run_id
   AND ev.release_continuation_claim_id=b.claim_id AND ev.owner_id=b.owner_id AND ev.shift_id=b.shift_id
   AND ev.original_work_id=b.runtime_scope->>'original_work_id' AND ev.source_ref=b.runtime_scope->>'source_ref'
   AND ev.continuity_head_sha256=b.runtime_scope->>'continuity_head_sha256'
   AND ev.continuity_revision::text=b.runtime_scope->>'continuity_revision' AND ev.state='SHADOW_OBSERVED'
   AND ev.source_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND ((ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND r.worker_stage='DIAGNOSTIC_INVESTIGATION_RESPONSE_PUBLICATION')
     OR (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND r.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION')
     OR (ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND r.worker_stage='DIAGNOSTIC_TEST_PREPARATION_RESPONSE_PUBLICATION'))
  WHERE b.owner_id=a.owner_id AND b.shift_id=a.shift_id AND b.scheduled_alias=a.scheduled_alias
   AND b.capability_key=a.capability_key AND b.state='CLAIMED_ONCE' AND b.release_sha<>a.release_sha
   AND b.runtime_scope->>'target_deployment_id'<>a.runtime_scope->>'target_deployment_id'
   AND b.prepared_at>a.claimed_at AND b.provider_alias_observed_at>=b.claimed_at
   AND b.provider_alias_observed_deployment_id=b.runtime_scope->>'target_deployment_id'
   AND b.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","runtime_same_shift_verified":true,"independent_qualification_branch_verified":true,"independent_gateway_ci_verified":true,"independent_diagnostic_ci_verified":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND b.runtime_scope->>'original_work_id'=a.runtime_scope->>'original_work_id'
   AND b.runtime_scope->>'source_ref'=a.runtime_scope->>'source_ref'
   AND b.runtime_scope->>'diagnostic_evidence_sha256'=a.runtime_scope->>'diagnostic_evidence_sha256'
   AND b.runtime_scope->>'diagnostic_incident_id'=a.runtime_scope->>'diagnostic_incident_id'
   AND b.runtime_scope->>'continuity_root_id'=a.runtime_scope->>'continuity_root_id'
   AND b.runtime_scope->>'continuity_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
   AND b.runtime_scope->>'continuity_revision'=a.runtime_scope->>'continuity_revision'
   AND b.runtime_scope->>'plan_fingerprint'=a.runtime_scope->>'plan_fingerprint'
   AND b.independent_ci_run_id>0 AND b.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.provider_release_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.runtime_scope->>'provider_release_proof_sha256'=b.provider_release_proof_sha256
   AND b.runtime_scope->>'independent_isolation_proof_sha256'=b.independent_isolation_proof_sha256
   AND b.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND NOT coalesce(b.activation_authority ? 'rollback_claim_id',false)
 ), chain AS (
  SELECT w.*,ARRAY[w.request_id] AS visited,
   pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('request_id',w.request_id,'claim_id',w.claim_id,
    'release_sha',w.release_sha,'deployment',w.deployment,'alias_observed_at',w.provider_alias_observed_at,
    'worker_run_id',w.worker_run_id,'worker_receipt_sha256',w.release_receipt_sha256,
    'completed_at',w.finished_at,'event_id',w.event_id,'event_receipt_sha256',w.source_receipt_sha256)) AS lineage
  FROM witnessed w
  WHERE w.previous_release_sha=a.previous_release_sha AND w.previous_release_ref=a.previous_release_ref
   AND w.previous_deployment=a.runtime_scope->>'rollback_previous_deployment_id'
  UNION ALL
  SELECT w.*,c.visited||w.request_id,c.lineage||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
   'request_id',w.request_id,'claim_id',w.claim_id,'release_sha',w.release_sha,'deployment',w.deployment,
   'alias_observed_at',w.provider_alias_observed_at,'worker_run_id',w.worker_run_id,
   'worker_receipt_sha256',w.release_receipt_sha256,'completed_at',w.finished_at,
   'event_id',w.event_id,'event_receipt_sha256',w.source_receipt_sha256))
  FROM chain c JOIN witnessed w ON w.previous_release_sha=c.release_sha AND w.previous_release_ref=c.release_ref
   AND w.previous_deployment=c.deployment AND w.prepared_at>=c.provider_alias_observed_at
   AND w.provider_alias_observed_at>c.provider_alias_observed_at
  WHERE NOT w.request_id=ANY(c.visited) AND pg_catalog.cardinality(c.visited)<32
 ), exact_current AS (
  SELECT c.* FROM chain c
  WHERE c.provider_alias_observed_at>a.expires_at+interval '2 minutes'
   AND c.finished_at>=c.provider_alias_observed_at
   AND (p_expected_current_sha IS NULL OR c.release_sha=p_expected_current_sha)
   AND (p_expected_current_deployment IS NULL OR c.deployment=p_expected_current_deployment)
   -- An exact historical anchor may be re-read after its successor activates.
   -- Null arguments retain latest-completed semantics for new historical receipts.
   AND ((p_expected_current_sha IS NOT NULL AND p_expected_current_deployment IS NOT NULL)
    OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>c.provider_alias_observed_at))
 )
 SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'schema','reality-diagnostic-operational-supersession-v1',
  'status','HISTORICAL_OUTCOME_UNKNOWN_CURRENT_RELEASE_CHAIN_VERIFIED',
  'prior_request_id',a.request_id,'prior_claim_id',a.claim_id,'prior_release_sha',a.release_sha,
  'prior_network_request_id',a.activation_dispatch->>'network_request_id','prior_expired_at',a.expires_at,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
  'source_ref',a.runtime_scope->>'source_ref','diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'current_release_sha',c.release_sha,'current_deployment',c.deployment,'release_lineage',c.lineage,
  'historical_outcome_verified',false,'prior_effect_absence_verified',false,'historical_record_preserved',true,
  'replay_authorized',false,'new_authority_granted',false,'execution_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false))->0
 INTO n,proof FROM exact_current c;
 IF n<>1 THEN RETURN NULL;END IF;
 RETURN proof||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(
  pg_catalog.sha256(pg_catalog.convert_to(proof::text,'UTF8')),'hex'));
END $supersession$;
REVOKE ALL ON FUNCTION reality_internal.read_diagnostic_activation_supersession_v1(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;

-- Past is immutable evidence. Present is independently observed activation.
-- Future worker completion is a separate proof obligation, never a precondition
-- for the first eligible wake. No new grant or settlement is derived here.
CREATE OR REPLACE FUNCTION reality_internal.read_diagnostic_activation_present_eligibility_v1(
 p_prior_request_id uuid,p_expected_current_sha text DEFAULT NULL,p_expected_current_deployment text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $present_eligibility$
DECLARE a record; h jsonb; anchored jsonb; result jsonb; n integer;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 old
 WHERE old.request_id=p_prior_request_id;
 IF NOT FOUND THEN RETURN NULL;END IF;
 h:=a.activation_dispatch->'operational_supersession';
 IF h IS NULL THEN
  h:=reality_internal.read_diagnostic_activation_supersession_v1(p_prior_request_id,NULL,NULL);
 END IF;
 IF NOT coalesce(h @> pg_catalog.jsonb_build_object(
  'schema','reality-diagnostic-operational-supersession-v1',
  'status','HISTORICAL_OUTCOME_UNKNOWN_CURRENT_RELEASE_CHAIN_VERIFIED',
  'prior_request_id',a.request_id,'prior_claim_id',a.claim_id,'prior_release_sha',a.release_sha,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
  'source_ref',a.runtime_scope->>'source_ref','diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'historical_outcome_verified',false,'prior_effect_absence_verified',false,'historical_record_preserved',true,
  'replay_authorized',false,'new_authority_granted',false,'execution_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false),false)
 OR h->>'current_release_sha' IS NULL OR h->>'current_deployment' IS NULL
 OR h->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to((h-'receipt_sha256'::text)::text,'UTF8')),'hex')
 THEN RETURN NULL;END IF;
 anchored:=reality_internal.read_diagnostic_activation_supersession_v1(a.request_id,h->>'current_release_sha',h->>'current_deployment');
 IF anchored IS DISTINCT FROM h THEN RETURN NULL;END IF;
 -- Extend only the exact independently observed release chain, not a model
 -- guess, pending packet, transport success, or unobserved alias.
 WITH RECURSIVE qualified AS MATERIALIZED (
  SELECT b.request_id,b.claim_id,b.release_sha,b.release_ref,b.previous_release_sha,b.previous_release_ref,
   b.runtime_scope->>'target_deployment_id' deployment,b.runtime_scope->>'rollback_previous_deployment_id' previous_deployment,
   b.prepared_at,b.claimed_at,b.provider_alias_observed_at,b.runtime_scope,b.activation_dispatch
  FROM reality_internal.governed_worker_release_approvals_v1 b
  WHERE b.owner_id=a.owner_id AND b.shift_id=a.shift_id AND b.scheduled_alias=a.scheduled_alias
   AND b.capability_key=a.capability_key AND b.state='CLAIMED_ONCE' AND b.claim_id IS NOT NULL
   AND b.claimed_at>=b.prepared_at AND b.provider_alias_observed_at>=b.claimed_at
   AND b.provider_alias_observed_deployment_id=b.runtime_scope->>'target_deployment_id'
   AND b.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","runtime_same_shift_verified":true,"independent_qualification_branch_verified":true,"independent_gateway_ci_verified":true,"independent_diagnostic_ci_verified":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND b.runtime_scope->>'original_work_id'=a.runtime_scope->>'original_work_id'
   AND b.runtime_scope->>'source_ref'=a.runtime_scope->>'source_ref'
   AND b.runtime_scope->>'continuity_root_id'=a.runtime_scope->>'continuity_root_id'
   AND b.runtime_scope->>'continuity_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
   AND b.runtime_scope->>'continuity_revision'=a.runtime_scope->>'continuity_revision'
   AND b.runtime_scope->>'plan_fingerprint'=a.runtime_scope->>'plan_fingerprint'
   AND b.independent_ci_run_id>0
   AND b.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.provider_release_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.runtime_scope->>'provider_release_proof_sha256'=b.provider_release_proof_sha256
   AND b.runtime_scope->>'independent_isolation_proof_sha256'=b.independent_isolation_proof_sha256
   AND NOT coalesce(b.activation_authority ? 'rollback_claim_id',false)
 ), chain AS (
  SELECT q.*,ARRAY[q.request_id] visited FROM qualified q
   WHERE q.release_sha=h->>'current_release_sha' AND q.deployment=h->>'current_deployment'
   AND q.request_id::text=h->'release_lineage'->-1->>'request_id'
  UNION ALL
  SELECT q.*,c.visited||q.request_id FROM chain c JOIN qualified q
   ON q.previous_release_sha=c.release_sha AND q.previous_release_ref=c.release_ref
   AND q.previous_deployment=c.deployment AND q.prepared_at>=c.provider_alias_observed_at
   AND q.provider_alias_observed_at>c.provider_alias_observed_at
   AND (
    (q.runtime_scope->>'diagnostic_incident_id'=c.runtime_scope->>'diagnostic_incident_id'
     AND q.runtime_scope->>'diagnostic_evidence_sha256'=c.runtime_scope->>'diagnostic_evidence_sha256')
    OR EXISTS(
     SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
     JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id::text=i.source_evidence->'interrupted_operation_receipt'->>'run_id'
      AND r.status='FAILED' AND r.finished_at IS NOT NULL
      AND r.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
     JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
      AND w.owner_id=i.owner_id AND w.shift_id=i.shift_id AND w.release_claim_id=c.claim_id
      AND w.running_release_sha=c.release_sha AND w.release_receipt_sha256=r.interrupted_evidence_failure_v1->>'release_receipt_sha256'
     WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
      AND i.incident_id::text=q.runtime_scope->>'diagnostic_incident_id'
      AND i.evidence_sha256=q.runtime_scope->>'diagnostic_evidence_sha256'
      AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
      AND i.source_evidence @> '{"blocker_code":"LEASE_EXPIRED_UNSETTLED","investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","replay_authorized":false,"execution_authorized":false}'::jsonb
      AND r.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((r.interrupted_evidence_failure_v1-'receipt_sha256'::text)::text,'UTF8')),'hex')
      AND r.interrupted_evidence_failure_v1->>'release_claim_id'=c.claim_id::text
      AND i.source_evidence->>'original_work_id'=q.runtime_scope->>'original_work_id'
      AND i.source_evidence->>'source_ref'=q.runtime_scope->>'source_ref'
      AND c.activation_dispatch->'interruption_preparation' @> pg_catalog.jsonb_build_object(
       'state','QUEUED','preparation_kind','INTERRUPTED_DIAGNOSTIC_SUCCESSOR','target_commit',q.release_sha,
       'target_deployment',q.deployment,'diagnostic_incident_id',i.incident_id,'diagnostic_evidence_sha256',i.evidence_sha256,
       'interruption_receipt_sha256',r.interrupted_evidence_failure_v1->>'receipt_sha256','execution_authorized',false,'production_changed',false)
      AND c.activation_dispatch->'interruption_preparation'->>'authenticated_at' IS NOT NULL
      AND (c.activation_dispatch->'interruption_preparation'->>'authenticated_at')::timestamptz<=q.prepared_at
    ))
  WHERE NOT q.request_id=ANY(c.visited) AND pg_catalog.cardinality(c.visited)<32
 )
 SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'schema','reality-diagnostic-present-eligibility-v1','status','PAST_PROOF_PRESENT_ACTIVATION_VERIFIED',
  'historical_receipt_sha256',h->>'receipt_sha256','prior_request_id',a.request_id,
  'current_request_id',c.request_id,'current_release_sha',c.release_sha,'current_deployment',c.deployment,
  'current_alias_observed_at',c.provider_alias_observed_at,'observed_release_chain',c.visited,
  'future_completion_required_for_settlement',true,'worker_completion_verified_by_this_receipt',false,
  'historical_outcome_verified',false,'replay_authorized',false,'new_authority_granted',false,
  'execution_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false))->0
 INTO n,result FROM chain c
 WHERE (p_expected_current_sha IS NULL OR c.release_sha=p_expected_current_sha)
  AND (p_expected_current_deployment IS NULL OR c.deployment=p_expected_current_deployment)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>c.provider_alias_observed_at);
 IF n<>1 THEN RETURN NULL;END IF;
 RETURN result||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(
  pg_catalog.sha256(pg_catalog.convert_to(result::text,'UTF8')),'hex'));
END $present_eligibility$;
REVOKE ALL ON FUNCTION reality_internal.read_diagnostic_activation_present_eligibility_v1(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;


-- Preserve the first durable supersession receipt without changing the old
-- delivery state or asserting that its effect never happened. The gate still
-- checks the live durable lineage on every new release.
CREATE OR REPLACE FUNCTION reality_internal.record_diagnostic_activation_supersessions_v1(p_shift_id uuid DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $record_supersession$
DECLARE a record; proof jsonb; n integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'SUPERSESSION_OBSERVER_POSTGRES_REQUIRED';END IF;
 FOR a IN SELECT r.request_id FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE (p_shift_id IS NULL OR r.shift_id=p_shift_id) AND r.state='CLAIMED_ONCE'
   AND r.provider_alias_observed_at IS NULL AND r.activation_dispatch->>'state'='QUEUED'
   AND NOT coalesce(r.activation_dispatch ? 'operational_supersession',false)
  ORDER BY r.prepared_at LIMIT 50 FOR UPDATE SKIP LOCKED
 LOOP
  proof:=reality_internal.read_diagnostic_activation_supersession_v1(a.request_id,NULL,NULL);
  IF proof IS NULL THEN CONTINUE;END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||
   pg_catalog.jsonb_build_object('operational_supersession',proof)
  WHERE request_id=a.request_id AND NOT coalesce(activation_dispatch ? 'operational_supersession',false);
  IF FOUND THEN n:=n+1;END IF;
 END LOOP;
 RETURN n;
END $record_supersession$;
REVOKE ALL ON FUNCTION reality_internal.record_diagnostic_activation_supersessions_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.notify_qualified_benchmark_activation_v1(p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $event$
DECLARE a record; w record; g jsonb; h text; tok text; bypass text; req bigint; stamp timestamptz:=pg_catalog.clock_timestamp(); marker jsonb; issued bigint; signature text; failed_retry_current boolean:=false; prior_marker jsonb; restart_evidence jsonb; restart_digest text; activation_history jsonb:='[]'::jsonb;
BEGIN
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND state='PREPARED' AND expires_at>stamp
 AND approval_receipt_sha256 IS NULL AND claim_id IS NULL AND provider_alias_observed_at IS NULL
 AND (activation_dispatch IS NULL OR (activation_dispatch->>'state'='QUEUED' AND NOT(activation_dispatch ? 'authenticated_at') AND NOT(activation_dispatch ? 'return_observation') AND NOT(activation_dispatch ? 'preauthentication_restart_history')))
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
 prior_marker:=a.activation_dispatch;
 -- An unlogged transport can disappear on a database restart. Under the
 -- same locked packet, prove authentication never committed, the old
 -- signature expired, and the queue/response are absent. This is a fresh
 -- transport for the unchanged qualified packet, not an effect replay.
 IF prior_marker IS NOT NULL THEN
  IF NOT coalesce(prior_marker @> pg_catalog.jsonb_build_object('state','QUEUED','request_id',a.request_id,
    'proposal_fingerprint',a.proposal_fingerprint,'release_sha',a.release_sha,'target_commit',a.release_sha,
    'target_deployment',a.runtime_scope->>'target_deployment_id','production_changed',false,
    'activation_proven',false,'worker_dispatched_proven',false),false)
   OR coalesce(prior_marker->>'issued_at','') !~ '^[0-9]{1,18}$'
   OR coalesce(prior_marker->>'network_request_id','') !~ '^[1-9][0-9]{0,17}$'
   OR prior_marker->>'queued_at' IS NULL
   OR extract(epoch FROM stamp)<=(prior_marker->>'issued_at')::bigint+120
   OR pg_catalog.pg_postmaster_start_time()<=(prior_marker->>'queued_at')::timestamptz
   OR EXISTS(SELECT 1 FROM net.http_request_queue x WHERE x.id=(prior_marker->>'network_request_id')::bigint)
   OR EXISTS(SELECT 1 FROM net._http_response x WHERE x.id=(prior_marker->>'network_request_id')::bigint AND x.created>=(prior_marker->>'queued_at')::timestamptz)
  THEN RETURN pg_catalog.jsonb_build_object('state','NO_CURRENT_UNDISPATCHED_QUALIFIED_PACKET');END IF;
 END IF;
 -- Serialise competing release events for the same stable alias. A prior
 -- unresolved provider delivery must be reconciled, not overtaken.
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
 OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 prior
  WHERE prior.scheduled_alias=a.scheduled_alias AND prior.request_id<>a.request_id
   AND prior.activation_dispatch->>'state' IN ('CLAIMED_FOR_QUEUE','QUEUED','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY')
   AND prior.provider_alias_observed_at IS NULL
   AND reality_internal.read_diagnostic_activation_present_eligibility_v1(prior.request_id,a.previous_release_sha,a.runtime_scope->>'rollback_previous_deployment_id') IS NULL
   -- A terminal, earlier diagnostic request with a later independently
   -- observed same-original alias is no longer the current alias fence.
   -- Never rewrite its historical outcome or permit replay.
   AND NOT (prior.state='CLAIMED_ONCE' AND prior.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
    AND prior.runtime_scope->>'diagnostic_only'='true'
    AND EXISTS(SELECT 1 FROM net._http_response hret
     JOIN reality_internal.governed_worker_release_approvals_v1 observed
      ON observed.scheduled_alias=prior.scheduled_alias AND observed.owner_id=prior.owner_id AND observed.shift_id=prior.shift_id
       AND observed.capability_key=prior.capability_key AND observed.state='CLAIMED_ONCE'
       AND observed.runtime_scope->>'diagnostic_only'='true'
       AND observed.runtime_scope->>'original_work_id'=prior.runtime_scope->>'original_work_id'
       AND observed.runtime_scope->>'source_ref'=prior.runtime_scope->>'source_ref'
       AND observed.runtime_scope->>'diagnostic_evidence_sha256'=prior.runtime_scope->>'diagnostic_evidence_sha256'
       AND observed.provider_alias_observed_at>hret.created AND observed.prepared_at>hret.created
       AND observed.provider_alias_observed_at>=observed.claimed_at
       AND observed.provider_alias_observed_deployment_id=observed.runtime_scope->>'target_deployment_id'
       AND observed.release_sha=a.previous_release_sha AND observed.release_ref=a.previous_release_ref
       AND observed.runtime_scope->>'target_deployment_id'=a.runtime_scope->>'rollback_previous_deployment_id'
     WHERE hret.id::text=prior.activation_dispatch->>'network_request_id' AND hret.status_code=503
      AND hret.timed_out IS FALSE AND hret.error_msg IS NULL
      AND CASE WHEN hret.content IS JSON THEN hret.content::jsonb->>'status'='GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED' ELSE false END)))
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
 IF a.runtime_scope->>'diagnostic_review_continuation_v1'='true'
  AND a.runtime_scope->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
  AND a.runtime_scope->>'diagnostic_review_receipt_sha256' IS NULL
  AND pg_catalog.to_regprocedure('reality_internal.read_failed_qualifier_diagnostic_retry_v1(uuid)') IS NOT NULL THEN
  SELECT EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
   WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id
    AND i.incident_id::text=a.runtime_scope->>'diagnostic_incident_id'
    AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256' AND i.phase='BLOCKED_NEEDS_EVIDENCE'
    AND EXISTS(
   SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 prior
   CROSS JOIN LATERAL (SELECT reality_internal.read_failed_qualifier_diagnostic_retry_v1(prior.claim_id) AS proof) p
   WHERE prior.owner_id=a.owner_id AND prior.shift_id=a.shift_id AND prior.scheduled_alias=a.scheduled_alias
    AND prior.state='CLAIMED_ONCE' AND prior.capability_key=a.capability_key
    AND prior.release_sha=a.previous_release_sha AND prior.release_ref=a.previous_release_ref
    AND prior.provider_alias_observed_at IS NOT NULL
    AND prior.provider_alias_observed_deployment_id=a.runtime_scope->>'rollback_previous_deployment_id'
    AND prior.release_sha<>a.release_sha AND prior.runtime_scope->>'target_deployment_id'<>a.runtime_scope->>'target_deployment_id'
    AND p.proof->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
    AND p.proof->>'diagnostic_incident_id'=i.incident_id::text
    AND p.proof->>'diagnostic_evidence_sha256'=i.evidence_sha256
    AND p.proof->>'original_work_id'=a.runtime_scope->>'original_work_id'
    AND p.proof->>'source_ref'=a.runtime_scope->>'source_ref'
    AND p.proof->>'continuity_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
    AND p.proof->>'continuity_revision'=a.runtime_scope->>'continuity_revision'
    AND p.proof @> '{"diagnostic_only":true,"execution_authorized":false,"replay_authorized":false,"new_attempt_authorized":false,"production_changed":false}'::jsonb
    AND prior.activation_dispatch->'diagnostic_retry_preparation' @> pg_catalog.jsonb_build_object(
     'state','QUEUED','preparation_kind','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY','target_commit',a.release_sha,
     'target_deployment',a.runtime_scope->>'target_deployment_id','diagnostic_incident_id',i.incident_id,
     'diagnostic_evidence_sha256',i.evidence_sha256,'retry_receipt_sha256',p.proof->>'receipt_sha256',
     'grant_receipt_sha256',g->>'grant_receipt_sha256','execution_authorized',false,'production_changed',false)
    AND (prior.activation_dispatch->'diagnostic_retry_preparation'->>'authenticated_at')::timestamptz<=a.prepared_at
    AND a.prepared_at>(p.proof->'last_investigation_failure'->>'failed_at')::timestamptz
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=prior.scheduled_alias AND newer.provider_alias_observed_at>prior.provider_alias_observed_at)
  )) INTO failed_retry_current;
 END IF;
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
 AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256'
 AND (i.phase='DETECTED' OR (i.phase='BLOCKED_NEEDS_EVIDENCE' AND failed_retry_current) OR (i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  AND a.runtime_scope->>'diagnostic_review_continuation_v1'='true'
  AND reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
   a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
   a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint)->>'evidence_kind'='QUALIFIER_ARCHITECTURE_DIAGNOSTIC')))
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
 IF prior_marker IS NOT NULL THEN
  -- Retain the existing verifier's source qualification and the exact
  -- standing grant; do not label a provider outcome verified.
  IF prior_marker->>'grant_id' IS DISTINCT FROM g->>'grant_id' THEN
   RETURN pg_catalog.jsonb_build_object('state','ACTIVATION_RESTART_GRANT_MISMATCH');END IF;
  restart_evidence:=pg_catalog.jsonb_build_object('schema','reality-activation-preauthentication-restart-v1',
   'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
   'source_ref',a.runtime_scope->>'source_ref','continuity_root_id',a.runtime_scope->>'continuity_root_id',
   'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
   'request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'release_sha',a.release_sha,
   'target_deployment',a.runtime_scope->>'target_deployment_id','grant_receipt_sha256',g->>'grant_receipt_sha256',
   'network_request_id',prior_marker->>'network_request_id','prior_issued_at',prior_marker->>'issued_at',
   'queued_at',prior_marker->>'queued_at','database_started_at',pg_catalog.pg_postmaster_start_time(),
   'observed_at',stamp,'authentication_commit_observed_absent',true,'previous_signature_expired',true,
   'activation_proven',false,'provider_outcome_verified',false,'investigation_only',true,
   'root_cause_verified',false,'replay_authorized',false,'execution_authorized',false,
   'installation_authorized',false,'production_changed',false,'original_job_completed',false,
   'next_governed_action','FRESH_EXACT_ACTIVATION_TRANSPORT');
  restart_digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(restart_evidence::text,'UTF8')),'hex');
  INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,kind,evidence_key,error_summary,evidence_sha256,source_evidence)
   VALUES(a.owner_id,a.shift_id,'ELIGIBLE_WORK_NO_DISPATCH',pg_catalog.substr(restart_digest,8),
    'Activation transport interrupted before authentication; exact packet preserved and fresh transport qualified without replay.',restart_digest,restart_evidence)
   ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING;
  activation_history:=pg_catalog.jsonb_build_array(prior_marker||pg_catalog.jsonb_build_object('restart_observation',
   restart_evidence||pg_catalog.jsonb_build_object('receipt_sha256',restart_digest)));
 END IF;
 issued:=floor(extract(epoch FROM pg_catalog.clock_timestamp()))::bigint;
 signature:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',
  'SWITCH_EXACT_APPROVED_RELEASE',a.request_id::text,a.proposal_fingerprint,a.release_sha,a.runtime_scope->>'target_deployment_id',issued::text),'UTF8'),
  pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
 marker:=pg_catalog.jsonb_build_object('issued_at',issued,'target_commit',a.release_sha,'target_deployment',a.runtime_scope->>'target_deployment_id','state','CLAIMED_FOR_QUEUE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
 'grant_id',g->>'grant_id','release_sha',a.release_sha,'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
 'claimed_at',stamp,'production_changed',false,'activation_proven',false,'worker_dispatched_proven',false);
 IF prior_marker IS NOT NULL THEN marker:=marker||pg_catalog.jsonb_build_object('preauthentication_restart_history',activation_history,'preauthentication_restart_receipt_sha256',restart_digest);END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=marker WHERE request_id=a.request_id AND state='PREPARED' AND activation_dispatch IS NOT DISTINCT FROM prior_marker;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('state','ACTIVATION_TRANSPORT_ALREADY_CLAIMED');END IF;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:=pg_catalog.jsonb_build_object('intent','SWITCH_EXACT_APPROVED_RELEASE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',signature),
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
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
DECLARE req uuid; predecessor record; current_marker jsonb;
BEGIN
 IF TG_TABLE_NAME='governed_worker_release_approvals_v1' THEN
  -- A previously authenticated controller can return late after a database
  -- restart. Serialize exact reviewed preparation against the same locked
  -- predecessor used by the notifier; do not allow an old or unrelated
  -- target to create a successor packet or cause an activation wake.
  IF NEW.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN
   FOR predecessor IN SELECT a.* FROM reality_internal.governed_worker_release_approvals_v1 a
    WHERE a.request_id<>NEW.request_id AND a.owner_id=NEW.owner_id AND a.shift_id=NEW.shift_id
     AND a.scheduled_alias=NEW.scheduled_alias AND a.state='CLAIMED_ONCE'
     AND a.runtime_scope->>'original_work_id'=NEW.runtime_scope->>'original_work_id'
     AND a.runtime_scope->>'source_ref'=NEW.runtime_scope->>'source_ref'
     AND a.activation_dispatch->'review_preparation'->>'diagnostic_review_receipt_sha256'=NEW.runtime_scope->>'diagnostic_review_receipt_sha256'
     AND (a.activation_dispatch->'review_preparation' ? 'restart_gap_observation'
       OR a.activation_dispatch->'review_preparation' ? 'restart_reconciliation_receipt_sha256')
    FOR UPDATE OF a
   LOOP
    current_marker:=predecessor.activation_dispatch->'review_preparation';
    IF coalesce(current_marker->>'restart_reconciliation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
     OR current_marker->>'state' IS DISTINCT FROM 'QUEUED'
     OR current_marker->>'authenticated_at' IS NULL
     OR current_marker->>'target_commit' IS DISTINCT FROM NEW.release_sha
     OR current_marker->>'target_deployment' IS DISTINCT FROM NEW.runtime_scope->>'target_deployment_id'
     OR predecessor.release_sha IS DISTINCT FROM NEW.previous_release_sha
     OR predecessor.release_ref IS DISTINCT FROM NEW.previous_release_ref
     OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(predecessor.activation_dispatch->'review_preparation_history','[]'::jsonb)) AS prior_marker
       WHERE prior_marker->'restart_gap_observation'->>'receipt_sha256'=current_marker->>'restart_reconciliation_receipt_sha256'
        AND prior_marker->'return_observation'->>'status'='FRESH_PREPARATION_ONLY_FENCED'
        AND prior_marker->'return_observation'->>'restart_receipt_sha256'=current_marker->>'restart_reconciliation_receipt_sha256')
     OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 other
       WHERE other.request_id<>NEW.request_id AND other.owner_id=NEW.owner_id AND other.shift_id=NEW.shift_id
        AND other.scheduled_alias=NEW.scheduled_alias AND other.state<>'EXPIRED_UNAPPROVED'
        AND other.runtime_scope->>'diagnostic_test_preparation_v1'='true'
        AND other.runtime_scope->>'original_work_id'=NEW.runtime_scope->>'original_work_id'
        AND other.runtime_scope->>'source_ref'=NEW.runtime_scope->>'source_ref'
        AND other.runtime_scope->>'diagnostic_review_receipt_sha256'=NEW.runtime_scope->>'diagnostic_review_receipt_sha256')
    THEN RAISE EXCEPTION 'DIAGNOSTIC_RESTART_PREPARATION_FRONTIER_FENCE';END IF;
   END LOOP;
  END IF;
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

   AND r.claimed_at<r.expires_at AND r.expires_at<pg_catalog.clock_timestamp()-interval '2 minutes'
   AND r.claimed_at<pg_catalog.pg_postmaster_start_time()
   AND r.provider_alias_observed_at IS NULL AND r.provider_alias_observed_deployment_id IS NULL
   AND r.activation_dispatch->>'state'='QUEUED'
   AND r.activation_dispatch->>'request_id'=r.request_id::text
   AND r.activation_dispatch->>'proposal_fingerprint'=r.proposal_fingerprint
   AND r.activation_dispatch->>'release_sha'=r.release_sha
   AND r.activation_dispatch->>'network_request_id'~'^[1-9][0-9]{0,17}
REVOKE ALL ON FUNCTION reality_internal.observe_qualified_benchmark_activation_returns_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Existing Recovery Qualifier's independent control-plane diagnostic adapter.
-- An observation does not need a worker lease to be classified, and does not
-- confer an execution, credential mutation, alias write or replay permission.
CREATE OR REPLACE FUNCTION reality_internal.qualify_operational_activation_recovery_v1(p_shift_id uuid DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $qualify_return$
DECLARE a record; ev jsonb; q jsonb; kind text; action text; token_configured boolean; n integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'OPERATIONAL_RECOVERY_QUALIFIER_POSTGRES_REQUIRED';END IF;
 FOR a IN SELECT r.*,i.incident_id,i.source_evidence AS incident_evidence,i.evidence_sha256 AS incident_digest
  FROM reality_internal.governed_worker_release_approvals_v1 r
  JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=r.owner_id AND i.shift_id=r.shift_id
   AND i.evidence_sha256=r.activation_dispatch->'return_observation'->>'evidence_sha256'
  JOIN reality_internal.governed_employee_shifts_v1 s ON s.owner_id=r.owner_id AND s.shift_id=r.shift_id
  JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.owner_id=r.owner_id AND w.shift_id=r.shift_id
    AND w.plan_fingerprint=s.plan_fingerprint AND w.plan_fingerprint=r.runtime_scope->>'plan_fingerprint'
  WHERE (p_shift_id IS NULL OR r.shift_id=p_shift_id)
   AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
   AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
   AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) item WHERE item->>'source_ref'=r.runtime_scope->>'source_ref')
   AND i.phase IN ('DETECTED','BLOCKED_NEEDS_EVIDENCE')
   AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND r.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND r.activation_dispatch->>'state'='QUEUED'
   AND r.activation_dispatch ? 'return_observation' AND NOT(r.activation_dispatch ? 'recovery_qualification')
   AND r.claim_id IS NULL AND r.approval_receipt_sha256 IS NULL AND r.provider_alias_observed_at IS NULL
   AND i.source_evidence @> '{"schema":"reality-operational-provider-return-v1","investigation_only":true,"root_cause_verified":false,"replay_authorized":false,"execution_authorized":false,"installation_authorized":false,"production_changed":false,"original_job_completed":false,"activation_proven":false}'::jsonb
   AND i.source_evidence->>'owner_id'=r.owner_id::text AND i.source_evidence->>'shift_id'=r.shift_id::text
   AND i.source_evidence->>'original_work_id'=r.runtime_scope->>'original_work_id'
   AND i.source_evidence->>'source_ref'=r.runtime_scope->>'source_ref'
   AND i.source_evidence->>'request_id'=r.request_id::text
   AND i.source_evidence->>'proposal_fingerprint'=r.proposal_fingerprint
   AND i.source_evidence->>'release_sha'=r.release_sha
   AND i.source_evidence->>'network_request_id'=r.activation_dispatch->>'network_request_id'
   AND i.source_evidence=((r.activation_dispatch->'return_observation')-'evidence_sha256'::text)
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
  ORDER BY r.expires_at LIMIT 50 FOR UPDATE OF r SKIP LOCKED
 LOOP
  ev:=a.incident_evidence;
  -- Classify the existing immutable evidence, including legacy observations.
  -- Only bounded fixed codes leave this adapter; raw transport text and
  -- credentials never enter the qualifier, employee context or user projection.
  kind:=CASE WHEN ev->>'blocker_code'='GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED' THEN 'AUTHENTICATION_REJECTED'
    WHEN ev->>'failure_classification' IN ('AUTHENTICATION_REJECTED','ACCESS_DENIED','RATE_LIMITED','TRANSPORT_TIMEOUT','TRANSPORT_FAILURE','PROVIDER_UNAVAILABLE','PROVIDER_REQUEST_REJECTED')
     THEN ev->>'failure_classification' ELSE 'INDETERMINATE' END;
  action:=CASE kind WHEN 'AUTHENTICATION_REJECTED' THEN 'VERIFY_BOUND_PROVIDER_CREDENTIAL'
    WHEN 'ACCESS_DENIED' THEN 'VERIFY_PROVIDER_TOKEN_SCOPE_AND_RESOURCE_ACCESS'
    WHEN 'RATE_LIMITED' THEN 'READ_PROVIDER_RATE_LIMIT_AND_RECONCILE_NO_REPLAY'
    ELSE 'RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY' END;
  token_configured:=NULL;
  IF kind='AUTHENTICATION_REJECTED' THEN
   SELECT count(*)=1 AND coalesce(pg_catalog.bool_and(decrypted_secret~'^[a-f0-9]{64}$'),false)
    INTO token_configured FROM vault.decrypted_secrets WHERE name='reality_final_loop_release_operator_token_v1';
  END IF;
  q:=pg_catalog.jsonb_build_object('schema','reality-operational-recovery-qualification-v1',
   'status','QUALIFIED_INDEPENDENT_CONTROL_PLANE_INVESTIGATION','owner_id',a.owner_id,'shift_id',a.shift_id,
   'original_work_id',ev->>'original_work_id','source_ref',ev->>'source_ref','incident_id',a.incident_id,
   'request_id',a.request_id,'source_evidence_sha256',a.incident_digest,
   'classification',kind,'next_governed_action',action,
   'existing_diagnostic_boundary','INDEPENDENT_RELEASE_CONTROL_PLANE',
   'source_credential_configured',token_configured,'target_credential_binding_verified',false,
   'investigation_worker_required',false,'provider_effect_verified',false,
   'root_cause_verified',false,'replay_authorized',false,'execution_authorized',false,
   'installation_authorized',false,'production_changed',false,'original_job_completed',false);
  q:=q||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(q::text,'UTF8')),'hex'),'qualified_at',pg_catalog.clock_timestamp());
  UPDATE reality_internal.governed_worker_release_approvals_v1
   SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_qualification',q)
   WHERE request_id=a.request_id AND NOT(activation_dispatch ? 'recovery_qualification');
  n:=n+1;
 END LOOP;
 RETURN n;
END $qualify_return$;
REVOKE ALL ON FUNCTION reality_internal.qualify_operational_activation_recovery_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Reuse the existing Vault-bound operator credential without copying it to
-- Vercel or exposing it to the model. The signed transport is purpose-bound
-- to one exact durable packet, immutable deployment and fresh delivery.
CREATE OR REPLACE FUNCTION reality_internal.verify_benchmark_release_transport_v1(p_message text,p_signature text)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path='' AS $transport_verify$
 SELECT count(*)=1 AND coalesce(pg_catalog.bool_and(
  decrypted_secret~'^[a-f0-9]{64}$' AND p_signature~'^[a-f0-9]{64}$' AND
  pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(p_message,'UTF8'),pg_catalog.convert_to(decrypted_secret,'UTF8'),'sha256'),'hex')=p_signature),false)
 FROM vault.decrypted_secrets WHERE name='reality_final_loop_release_operator_token_v1';
$transport_verify$;
REVOKE ALL ON FUNCTION reality_internal.verify_benchmark_release_transport_v1(text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.verify_benchmark_release_transport_v1(text,text) TO service_role;

-- The standing owner grant is a scope boundary, not a permission to replay
-- the old packet. Recovery does not require the old qualification to remain
-- fresh: the successor must independently qualify again before any effect.
CREATE OR REPLACE FUNCTION reality_internal.benchmark_rejected_delivery_current_v1(p_request_id uuid)
RETURNS boolean LANGUAGE sql SET search_path='' AS $rejected_current$
 SELECT EXISTS(
  SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=a.shift_id AND s.owner_id=a.owner_id
  JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id AND w.plan_fingerprint=s.plan_fingerprint
  JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=a.owner_id AND i.shift_id=a.shift_id
   AND i.evidence_sha256=a.activation_dispatch->'return_observation'->>'evidence_sha256'
  CROSS JOIN LATERAL (SELECT w.benchmark_activation_delegation_history->-1 AS g) gr
  WHERE a.request_id=p_request_id AND a.state IN ('PREPARED','EXPIRED_UNAPPROVED')
   AND a.claim_id IS NULL AND a.approval_receipt_sha256 IS NULL AND a.provider_alias_observed_at IS NULL
   AND a.expires_at<=pg_catalog.clock_timestamp()
   AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND a.activation_dispatch->>'state'='QUEUED'
   AND a.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND a.runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
   AND i.phase IN ('DETECTED','BLOCKED_NEEDS_EVIDENCE')
   AND i.source_evidence=((a.activation_dispatch->'return_observation')-'evidence_sha256'::text)
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND i.source_evidence->>'blocker_code'='GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED'
   AND i.source_evidence->>'request_id'=a.request_id::text
   AND i.source_evidence->>'original_work_id'=a.runtime_scope->>'original_work_id'
   AND i.source_evidence->>'source_ref'=a.runtime_scope->>'source_ref'
   AND i.source_evidence->>'proposal_fingerprint'=a.proposal_fingerprint
   AND i.source_evidence->>'release_sha'=a.release_sha
   AND a.activation_dispatch->'recovery_qualification'->>'status'='QUALIFIED_INDEPENDENT_CONTROL_PLANE_INVESTIGATION'
   AND a.activation_dispatch->'recovery_qualification'->>'source_evidence_sha256'=i.evidence_sha256
   AND a.activation_dispatch->'recovery_qualification'->>'incident_id'=i.incident_id::text
   AND a.activation_dispatch->'recovery_qualification'->>'receipt_sha256'=
    'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(((a.activation_dispatch->'recovery_qualification')-'receipt_sha256'::text-'qualified_at'::text)::text,'UTF8')),'hex')
   AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
   AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   AND gr.g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
     'owner_id',a.owner_id,'shift_id',a.shift_id,'plan_fingerprint',w.plan_fingerprint,
     'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
     'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false)
   AND (gr.g->>'expires_at')::timestamptz>pg_catalog.clock_timestamp()
   AND gr.g->>'grant_receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((gr.g-'grant_receipt_sha256')::text,'UTF8')),'hex')
   AND gr.g->>'source_scope_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=a.runtime_scope->>'source_ref')
   AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 consent WHERE consent.request_id::text=gr.g->>'consent_request_id'
     AND consent.owner_id=a.owner_id AND consent.shift_id=a.shift_id AND consent.proposal_fingerprint=gr.g->>'consent_proposal_fingerprint')
 );
$rejected_current$;
REVOKE ALL ON FUNCTION reality_internal.benchmark_rejected_delivery_current_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.benchmark_rejected_delivery_current_v1(uuid) TO service_role;

-- The existing watchdog can initiate the independent controller even when
-- the signed worker is unavailable. Pin selection is separately verified,
-- benchmark-only configuration, never a model-provided URL or authority.
CREATE OR REPLACE FUNCTION reality_internal.notify_qualified_benchmark_recovery_v1()
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $recover_notify$
DECLARE a record; h record; pin jsonb; marker jsonb; body jsonb; observation jsonb; history jsonb; prior_target text; pre_effect boolean; tok text; bypass text; issued bigint; signature text; req bigint; n integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'RECOVERY_TRANSPORT_POSTGRES_REQUIRED';END IF;
 FOR a IN SELECT r.* FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE r.activation_dispatch ? 'recovery_target'
   AND reality_internal.benchmark_rejected_delivery_current_v1(r.request_id)
  ORDER BY r.prepared_at LIMIT 10 FOR UPDATE OF r SKIP LOCKED
 LOOP
  pin:=a.activation_dispatch->'recovery_target';
  IF NOT coalesce(pin @> '{"benchmark_only":true,"independent_ci_verified":true,"ready_preview_verified":true}'::jsonb,false)
   OR coalesce(pin->>'host','')!~'^reality-[a-z0-9]+-maloney2323-5310s-projects[.]vercel[.]app$'
   OR coalesce(pin->>'deployment_id','')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
   OR coalesce(pin->>'commit','')!~'^[a-f0-9]{40}$'
   OR pin->>'branch' IS DISTINCT FROM a.release_ref OR pin->>'host'=a.scheduled_alias
   OR pin->>'deployment_id'=a.runtime_scope->>'target_deployment_id'
   OR NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
   OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
     AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp())
  THEN CONTINUE;END IF;
  -- Every terminal transport return is part of the same original recovery.
  -- Preserve the previous attempt and the exact returned facts, rather than
  -- leaving an authenticated but rejected diagnostic indefinitely queued.
  marker:=a.activation_dispatch->'recovery_transport';
  history:=coalesce(a.activation_dispatch->'recovery_transport_history','[]'::jsonb);
  IF marker IS NOT NULL THEN
   IF marker->>'state'<>'QUEUED' OR coalesce(marker->>'network_request_id','')!~'^[0-9]{1,18}$'
     OR marker->>'queued_at' IS NULL THEN CONTINUE;END IF;
   SELECT * INTO h FROM net._http_response WHERE id=(marker->>'network_request_id')::bigint
    AND created>=(marker->>'queued_at')::timestamptz
    AND created<=(marker->>'queued_at')::timestamptz+interval '3 minutes';
   IF NOT FOUND THEN CONTINUE;END IF;
   BEGIN body:=h.content::jsonb; EXCEPTION WHEN invalid_text_representation THEN body:=NULL;END;
   pre_effect:=coalesce(h.status_code=409 AND h.timed_out IS FALSE AND h.error_msg IS NULL
    AND marker->>'authenticated_at' IS NOT NULL
    AND body @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb
    AND coalesce(body->>'qualification_status','')~'^[A-Z][A-Z0-9_]{3,110}$',false);
   observation:=pg_catalog.jsonb_build_object('schema','reality-operational-recovery-return-v1','request_id',a.request_id,
    'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
    'recovery_qualification_sha256',a.activation_dispatch->'recovery_qualification'->>'receipt_sha256',
    'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
    'network_request_id',h.id,'observed_at',h.created,'provider_http_status',h.status_code,
    'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(coalesce(h.content,''),'UTF8')),'hex'),
    'status',CASE WHEN pre_effect THEN 'QUALIFICATION_REJECTED_BEFORE_RELEASE_EFFECT' ELSE 'RECOVERY_RETURN_EFFECT_UNVERIFIED' END,
    'qualification_status',CASE WHEN pre_effect THEN body->>'qualification_status' ELSE NULL END,
    'next_governed_action',CASE WHEN pre_effect THEN 'REQUALIFY_CORRECTED_EXISTING_PROVIDER_PATH' ELSE 'RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY' END,
    'prior_diagnostic_delivery_effect_verified_absent',pre_effect,'execution_authorized',false,'replay_authorized',false,'production_changed',false,'original_job_completed',false);
   observation:=observation||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(observation::text,'UTF8')),'hex'));
   IF NOT(marker ? 'return_observation') THEN
    marker:=marker||pg_catalog.jsonb_build_object('return_observation',observation);
    UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker)
     WHERE request_id=a.request_id;
   ELSIF marker->'return_observation' IS DISTINCT FROM observation THEN CONTINUE;END IF;
   -- A different independently qualified preview is a fresh diagnostic
   -- continuation, not replay of the rejected controller delivery.
   -- The unresolved original activation fence remains intact. No mutation
   -- can be attempted if the previous transport's effect is uncertain.
   IF NOT pre_effect OR pin->>'commit'=marker->>'target_commit' OR pin->>'deployment_id'=marker->>'target_deployment'
    OR coalesce(pin->>'verified_at','')='' OR (pin->>'verified_at')::timestamptz<=h.created
    OR pg_catalog.jsonb_typeof(history)<>'array' OR pg_catalog.jsonb_array_length(history)>=2
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) item WHERE item->>'target_commit'=pin->>'commit' OR item->>'target_deployment'=pin->>'deployment_id')
   THEN CONTINUE;END IF;
   history:=history||pg_catalog.jsonb_build_array(marker);
   UPDATE reality_internal.governed_worker_release_approvals_v1
    SET activation_dispatch=(activation_dispatch-'recovery_transport'::text)||pg_catalog.jsonb_build_object('recovery_transport_history',history)
    WHERE request_id=a.request_id AND activation_dispatch->'recovery_transport'=marker;
   IF NOT FOUND THEN CONTINUE;END IF;
  END IF;
  SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
         max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
   INTO tok,bypass FROM vault.decrypted_secrets WHERE name IN ('reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
  IF coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN CONTINUE;END IF;
  issued:=floor(extract(epoch FROM pg_catalog.clock_timestamp()))::bigint;
  signature:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',
   'RECOVER_REJECTED_DIAGNOSTIC_RELEASE',a.request_id::text,a.proposal_fingerprint,pin->>'commit',pin->>'deployment_id',issued::text),'UTF8'),
   pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
  marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','issued_at',issued,'target_commit',pin->>'commit','target_deployment',pin->>'deployment_id',
    'replay_authorized',false,'execution_authorized',false,'production_changed',false);
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker)
   WHERE request_id=a.request_id AND NOT(activation_dispatch ? 'recovery_transport');
  IF NOT FOUND THEN CONTINUE;END IF;
  BEGIN
   req:=net.http_post(url:='https://'||(pin->>'host')||'/api/reality/governed-worker-release-control-plane',
    body:=pg_catalog.jsonb_build_object('intent','RECOVER_REJECTED_DIAGNOSTIC_RELEASE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',signature),
    headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
      CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
    timeout_milliseconds:=65000);
   IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'RECOVERY_QUEUE_UNVERIFIED';END IF;
   marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',pg_catalog.clock_timestamp());
  EXCEPTION WHEN OTHERS THEN marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');END;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker)
   WHERE request_id=a.request_id;
  n:=n+1;
 END LOOP;
 -- Reconcile only a still-current exact prepared packet. The existing
 -- notifier owns the locked no-authentication proof and grant checks.
 FOR a IN SELECT r.request_id FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE r.state='PREPARED' AND r.expires_at>pg_catalog.clock_timestamp()
   AND r.claim_id IS NULL AND r.approval_receipt_sha256 IS NULL AND r.provider_alias_observed_at IS NULL
   AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND r.runtime_scope->>'diagnostic_only'='true'
   AND r.activation_dispatch->>'state'='QUEUED'
   AND NOT(r.activation_dispatch ? 'authenticated_at')
   AND NOT(r.activation_dispatch ? 'preauthentication_restart_history')
   AND r.activation_dispatch->>'queued_at' IS NOT NULL
   AND (r.activation_dispatch->>'queued_at')::timestamptz<pg_catalog.pg_postmaster_start_time()
  ORDER BY r.prepared_at LIMIT 10
 LOOP
  BEGIN
   IF reality_internal.notify_qualified_benchmark_activation_v1(a.request_id)->>'state'='QUEUED' THEN n:=n+1;END IF;
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'ACTIVATION_RESTART_RECONCILIATION_PENDING SQLSTATE=%',SQLSTATE;END;
 END LOOP;
 -- The existing watchdog is also the missed-preparation recovery boundary.
 -- Reuse the latest independently observed diagnostic release and its
 -- immutable receipt; the preparation adapter owns all exact grant checks.
 IF pg_catalog.to_regprocedure('reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid)') IS NOT NULL THEN
  FOR a IN SELECT r.request_id FROM reality_internal.governed_worker_release_approvals_v1 r
   WHERE r.state='CLAIMED_ONCE' AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
    AND r.runtime_scope->>'diagnostic_only'='true'
    -- A failed test-preparation worker can also have a new diagnostic incident.
    -- The preparation reader, not the prior capability type, qualifies it.
    AND r.provider_alias_observed_at IS NOT NULL
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
      WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.provider_alias_observed_at)
   ORDER BY r.provider_alias_observed_at DESC LIMIT 10
  LOOP
   BEGIN
    IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(a.request_id) IS NOT NULL THEN n:=n+1;END IF;
   EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'DIAGNOSTIC_REVIEW_PREPARATION_PENDING_DURABLE_EVIDENCE_RETAINED SQLSTATE=%',SQLSTATE;
   END;
  END LOOP;
 END IF;
 RETURN n;
END $recover_notify$;
REVOKE ALL ON FUNCTION reality_internal.notify_qualified_benchmark_recovery_v1() FROM PUBLIC,anon,authenticated,service_role;


-- Preparation-only continuation of a completed diagnostic on the existing
-- release ledger. The standing grant, signed run, current evidence and
-- exact original are independently checked. No new authority is created.
CREATE OR REPLACE FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $review_prepare_read$
DECLARE a record; w record; g jsonb; evidence jsonb; d jsonb; interruption jsonb; failed_retry jsonb;
BEGIN
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_request_id AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL
  AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND r.provider_alias_observed_at IS NOT NULL
  AND r.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND r.runtime_scope->>'target_deployment_id'~'^dpl_[A-Za-z0-9_-]{8,75}$'
  AND r.release_sha~'^[a-f0-9]{40}$' AND r.release_ref~'^[A-Za-z0-9][A-Za-z0-9/_-]{3,145}$'
  AND r.runtime_scope->>'owner_id'=r.owner_id::text AND r.runtime_scope->>'shift_id'=r.shift_id::text
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE x.shift_id=a.shift_id AND x.owner_id=a.owner_id AND x.state='ACTIVE'
  AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
  AND x.plan_fingerprint=a.runtime_scope->>'plan_fingerprint'
  AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL AND s.planned_start_at<=clock_timestamp() AND s.planned_end_at>clock_timestamp();
 IF NOT FOUND THEN RETURN NULL;END IF;
 g:=w.benchmark_activation_delegation_history->-1;
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
  'owner_id',a.owner_id,'shift_id',a.shift_id,'plan_fingerprint',w.plan_fingerprint,
  'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
  'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false),false)
  OR (g->>'expires_at')::timestamptz<=clock_timestamp()
  OR g->>'grant_receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((g-'grant_receipt_sha256')::text,'UTF8')),'hex')
  OR g->>'source_scope_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=a.runtime_scope->>'source_ref')
  OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 c
   WHERE c.request_id::text=g->>'consent_request_id' AND c.owner_id=a.owner_id AND c.shift_id=a.shift_id
    AND c.proposal_fingerprint=g->>'consent_proposal_fingerprint' AND a.prepared_at>=c.prepared_at)
  THEN RETURN NULL;END IF;

 -- A fresh interruption is a new exact preparation demand, not a completed investigation.
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true' THEN
  SELECT i.source_evidence->'interrupted_operation_receipt' INTO interruption
  FROM reality_internal.owner_shift_continuity_incidents_v1 i
  JOIN reality_internal.signed_worker_actual_runs_v1 run
   ON run.run_id::text=i.source_evidence->'interrupted_operation_receipt'->>'run_id'
   AND run.status='FAILED' AND run.finished_at IS NOT NULL
   AND run.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
   AND wake.owner_id=i.owner_id AND wake.shift_id=i.shift_id AND wake.release_claim_id=a.claim_id
   AND wake.running_release_sha=a.release_sha AND wake.release_receipt_sha256=run.interrupted_evidence_failure_v1->>'release_receipt_sha256'
  WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.incident_id::text=d->>'diagnostic_incident_id'
   AND i.phase='DETECTED' AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
   AND i.evidence_sha256=d->>'diagnostic_evidence_sha256'
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND i.source_evidence @> '{"blocker_code":"LEASE_EXPIRED_UNSETTLED","investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","provider_outcome_verified":false,"provider_nonexecution_verified":false,"replay_authorized":false,"execution_authorized":false,"installation_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb
   AND i.source_evidence->>'original_work_id'=d->>'original_work_id' AND i.source_evidence->>'source_ref'=d->>'source_ref'
   AND run.interrupted_evidence_failure_v1->>'release_claim_id'=a.claim_id::text
   AND run.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((run.interrupted_evidence_failure_v1-'receipt_sha256'::text)::text,'UTF8')),'hex');
  IF interruption IS NOT NULL AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
   WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
    AND p.capability_key=a.capability_key AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
    AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
    AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','INTERRUPTED_DIAGNOSTIC_SUCCESSOR',
    'interruption_receipt_sha256',interruption->>'receipt_sha256','grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
  RETURN NULL;
 END IF;
 -- A failed claimed investigation is neither a fresh interruption nor a
 -- successful review. Reuse the existing preparation transport with its
 -- own receipt and one-use marker, without resetting the attempt budget.
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
  'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
 AND pg_catalog.to_regprocedure('reality_internal.read_failed_qualifier_diagnostic_retry_v1(uuid)') IS NOT NULL THEN
  failed_retry:=reality_internal.read_failed_qualifier_diagnostic_retry_v1(a.claim_id);
  IF failed_retry->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.capability_key=a.capability_key AND p.request_id<>a.request_id AND p.prepared_at>a.prepared_at
     AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
     AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY',
    'retry_receipt_sha256',failed_retry->>'receipt_sha256',
    'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
 END IF;
 IF a.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN RETURN NULL;END IF;
 IF a.runtime_scope->>'diagnostic_review_continuation_v1'='true' THEN
  IF pg_catalog.to_regprocedure('reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text)') IS NULL THEN RETURN NULL;END IF;
  evidence:=reality_internal.read_qualified_diagnostic_test_scope_v1(a.shift_id,a.runtime_scope->>'original_work_id',NULL);
  d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
  IF NOT coalesce(d @> pg_catalog.jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY',
    'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref',
    'original_work_id',a.runtime_scope->>'original_work_id','diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
    'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256','continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
    'continuity_revision',a.runtime_scope->'continuity_revision','diagnostic_test_preparation_v1',true,
    'diagnostic_review_receipt_sha256',evidence->>'review_receipt_sha256'),false)
   OR evidence->>'status' IS DISTINCT FROM 'EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED'
   OR evidence->>'grant_receipt_sha256' IS DISTINCT FROM g->>'grant_receipt_sha256'
   OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.runtime_scope->>'diagnostic_test_preparation_v1'='true'
     AND p.runtime_scope->>'diagnostic_review_receipt_sha256'=evidence->>'review_receipt_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
   THEN RETURN NULL;END IF;
  RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
   'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
   'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
 END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
  a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
  a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint);
 IF evidence->>'evidence_kind' IS DISTINCT FROM 'QUALIFIER_ARCHITECTURE_DIAGNOSTIC'
  OR evidence->>'incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
  OR evidence->>'review_predecessor_receipt_sha256' IS DISTINCT FROM a.runtime_scope->>'diagnostic_evidence_sha256'
  OR coalesce(evidence->>'investigation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 i WHERE i.incident_id=(evidence->>'incident_id')::uuid)
  THEN RETURN NULL;END IF;
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF d->>'status' IS DISTINCT FROM 'EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY'
  OR d->>'owner_id' IS DISTINCT FROM a.owner_id::text OR d->>'shift_id' IS DISTINCT FROM a.shift_id::text
  OR d->>'original_work_id' IS DISTINCT FROM a.runtime_scope->>'original_work_id'
  OR d->>'source_ref' IS DISTINCT FROM a.runtime_scope->>'source_ref'
  OR d->>'diagnostic_incident_id' IS DISTINCT FROM evidence->>'incident_id'
  OR d->>'diagnostic_evidence_sha256' IS DISTINCT FROM evidence->>'review_predecessor_receipt_sha256'
  OR d->>'qualifier_receipt_sha256' IS DISTINCT FROM evidence->>'qualifier_receipt_sha256'
  OR d->>'continuity_head_sha256' IS DISTINCT FROM a.runtime_scope->>'continuity_head_sha256'
  OR d->>'continuity_revision' IS DISTINCT FROM a.runtime_scope->>'continuity_revision'
  OR NOT coalesce(d @> '{"diagnostic_only":true,"read_only":true,"execution_authorized":false,"installation_authorized":false,"replay_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb,false)
  THEN RETURN NULL;END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.capability_key=a.capability_key AND p.runtime_scope->>'original_work_id'=d->>'original_work_id'
   AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
   AND p.runtime_scope->>'diagnostic_review_continuation_v1'='true'
   AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
  THEN RETURN NULL;END IF;
 RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
  'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
  'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
END $review_prepare_read$;
REVOKE ALL ON FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(uuid) TO service_role;

-- The branch-managed preview is a discovery address for PREPARATION ONLY.
-- It can never receive the activation/alias-write transport. The controller
-- independently verifies its immutable deployment, CI and standing grant
-- before the existing exact-packet trigger initiates activation.
CREATE OR REPLACE FUNCTION reality_internal.notify_benchmark_diagnostic_review_preparation_v1(p_request_id uuid)
RETURNS bigint LANGUAGE plpgsql SET search_path='' AS $review_prepare_notify$
DECLARE a record; d jsonb; h text; tok text; bypass text; marker jsonb; history jsonb; hret record; b jsonb; stamp timestamptz:=clock_timestamp(); issued bigint; sig text; req bigint; marker_key text; history_key text; evidence_key text; domain text; preauth_timeout boolean:=false; returned jsonb; restart_receipt jsonb; restart_binding text;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=p_request_id FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL;END IF;
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
  OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at>stamp) THEN RETURN NULL;END IF;
 d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
 IF d IS NULL THEN RETURN NULL;END IF;
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_preparation_preview_host_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
 INTO h,tok,bypass FROM vault.decrypted_secrets WHERE name IN
  ('reality_final_loop_release_preparation_preview_host_v1','reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
 IF coalesce(h,'')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
  OR h=a.scheduled_alias OR coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN RETURN NULL;END IF;
 marker_key:=CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' ELSE 'review_preparation' END;
 evidence_key:=CASE marker_key WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
 history_key:=marker_key||'_history';
 marker:=a.activation_dispatch->marker_key;
 history:=coalesce(a.activation_dispatch->history_key,'[]'::jsonb);
 IF marker IS NOT NULL THEN
  -- A consumed receipt is never reused. A later, independently observed
  -- database restart may reconcile a distinct authenticated interruption
  -- within the existing history limit and the same preparation-only scope.
  -- A terminal authentication timeout may be reconciled before a fresh
  -- preparation-only delivery if the locked marker proves no committed auth.
  IF marker->>'state'<>'QUEUED' OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR (marker->>'queued_at')::timestamptz>stamp-interval '5 minutes'
   OR pg_catalog.jsonb_typeof(history)<>'array' OR pg_catalog.jsonb_array_length(history)>=2 THEN RETURN NULL;END IF;
  SELECT * INTO hret FROM net._http_response WHERE id=(marker->>'network_request_id')::bigint
   AND status_code IN (403,409,503) AND timed_out IS FALSE AND error_msg IS NULL
   AND created>=(marker->>'queued_at')::timestamptz AND created<=(marker->>'queued_at')::timestamptz+interval '2 minutes';
  IF NOT FOUND THEN
   -- A missing unlogged transport return after a restart is an observed
   -- continuity gap, not proof that the authenticated operation did not run.
   -- Preserve the qualified frontier and exact evidence for reconciliation.
   IF marker->>'authenticated_at' IS NOT NULL
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND marker->>'issued_at'~'^[0-9]{1,18}$'
    AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
    AND pg_catalog.pg_postmaster_start_time()>(marker->>'authenticated_at')::timestamptz
    AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
    AND NOT EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    AND NOT EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    AND NOT (marker ? 'restart_gap_observation') THEN
    returned:=pg_catalog.jsonb_build_object(
     'schema','reality-preparation-restart-gap-observation-v1',
     'status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
     'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
     'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
     'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
     'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
     'investigation_receipt_sha256',marker->>'investigation_receipt_sha256',
     'diagnostic_review_receipt_sha256',marker->>'diagnostic_review_receipt_sha256',
     'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
     'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
     'database_started_at',pg_catalog.pg_postmaster_start_time(),'observed_at',stamp,
     'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
     'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
     'replay_authorized',false,'original_job_completed',false,'production_changed',false);
    returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
    UPDATE reality_internal.governed_worker_release_approvals_v1
     SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker||pg_catalog.jsonb_build_object('restart_gap_observation',returned))
     WHERE request_id=a.request_id AND activation_dispatch->marker_key=marker;
   END IF;
   -- Only the exact frozen-test preparation lane can consume a restart
   -- observation. A new preparation is not a replay of the old worker or
   -- an assertion that its provider outcome is known. The existing insert
   -- trigger fences late controller writes to the newly authenticated target.
   restart_receipt:=marker->'restart_gap_observation';
   IF marker_key<>'review_preparation' OR d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
    OR restart_receipt IS NULL
    OR restart_receipt->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=restart_receipt->>'receipt_sha256' OR prior->>'restart_reconciliation_receipt_sha256'=restart_receipt->>'receipt_sha256')
    OR (marker ? 'restart_reconciliation_receipt_sha256' AND NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256' AND prior->'return_observation'->>'status'='FRESH_PREPARATION_ONLY_FENCED' AND prior->'return_observation'->>'restart_receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'))
    OR NOT coalesce(restart_receipt @> pg_catalog.jsonb_build_object(
      'schema','reality-preparation-restart-gap-observation-v1','status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
      'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
      'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
      'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
      'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
      'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
      'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256',
      'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
      'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
      'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
      'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
      'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
    OR restart_receipt->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((restart_receipt-'receipt_sha256')::text,'UTF8')),'hex')
    OR (restart_receipt->>'database_started_at')::timestamptz<=(marker->>'authenticated_at')::timestamptz
    OR (restart_receipt->>'database_started_at')::timestamptz>pg_catalog.pg_postmaster_start_time()
    OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
    OR EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    OR EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
      WHERE successor.request_id<>a.request_id AND successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
       AND successor.scheduled_alias=a.scheduled_alias AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
       AND successor.runtime_scope->>'source_ref'=d->>'source_ref'
       AND successor.runtime_scope->>'diagnostic_review_receipt_sha256'=d->>'diagnostic_review_receipt_sha256')
   THEN RETURN NULL;END IF;
   restart_binding:=restart_receipt->>'receipt_sha256';
   returned:=pg_catalog.jsonb_build_object('schema','reality-preparation-restart-reconciliation-v1',
    'restart_receipt_sha256',restart_binding,'status','FRESH_PREPARATION_ONLY_FENCED',
    'request_id',a.request_id,'reconciled_at',stamp,'successor_packet_observed_absent',true,
    'previous_signature_expired',true,'provider_outcome_verified',false,
    'preparation_only',true,'execution_authorized',false,'installation_authorized',false,
    'replay_authorized',false,'original_job_completed',false,'production_changed',false);
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
  ELSE
  -- A recovered preparation can only advance again on new restart evidence,
  -- not on a potentially reused transient HTTP identity.
  IF marker ? 'restart_reconciliation_receipt_sha256' THEN RETURN NULL;END IF;
  BEGIN b:=hret.content::jsonb; EXCEPTION WHEN invalid_text_representation THEN RETURN NULL;END;
  preauth_timeout:=coalesce(hret.status_code=503
   AND NOT (marker ? 'authenticated_at') AND NOT (marker ? 'target_commit') AND NOT (marker ? 'target_deployment')
   AND marker->>'issued_at'~'^[0-9]{1,18}$'
   AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
   AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
   AND b @> '{"status":"GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED","provider_failure":{"provider":"SUPABASE","operation":"reality_authenticate_benchmark_release_transport_v1","classification":"TIMEOUT","automatic_replay_permitted":false,"effect_reconciliation_required":true},"next_governed_action":"RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
     WHERE successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
      AND successor.scheduled_alias=a.scheduled_alias AND successor.request_id<>a.request_id
      AND successor.prepared_at>=(marker->>'queued_at')::timestamptz
      AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
      AND successor.runtime_scope->>'source_ref'=d->>'source_ref'),false);
  -- The row lock and expired signature fence delayed authentication.
  -- No effect is inferred and no execution is replayed.
  IF NOT preauth_timeout THEN
   IF marker->>'authenticated_at' IS NULL THEN RETURN NULL;END IF;
  IF NOT (
   (hret.status_code=409 AND coalesce(b @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
   OR (hret.status_code=403 AND marker_key='diagnostic_retry_preparation'
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND coalesce(b @> '{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
  ) THEN RETURN NULL;END IF;
  END IF;
  returned:=pg_catalog.jsonb_build_object('http_status',hret.status_code,'observed_at',hret.created,
    'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(hret.content,'UTF8')),'hex'),
    'qualification_status',b->>'qualification_status','release_switch_attempted',false,'execution_authorized',false);
  IF preauth_timeout THEN
   returned:=returned||pg_catalog.jsonb_build_object('schema','reality-preparation-authentication-timeout-reconciliation-v1',
    'request_id',a.request_id,'previous_network_request_id',(marker->>'network_request_id')::bigint,
    'previous_issued_at',(marker->>'issued_at')::bigint,'reconciled_at',stamp,
    'authentication_commit_observed_absent',true,'successor_packet_observed_absent',true,'previous_signature_expired',true,
    'preparation_only',true,'provider_outcome_verified',false,'replay_authorized',false,
    'original_job_completed',false,'production_changed',false);
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
  END IF;
  END IF; -- retained response or independently bound restart observation
  history:=history||pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('return_observation',returned));
 END IF;
 issued:=floor(extract(epoch FROM stamp))::bigint;
 sig:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|',domain,
  'PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR',a.request_id::text,a.proposal_fingerprint,a.release_ref,h,
  d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_evidence_sha256' END,restart_binding,issued::text),'UTF8'),pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
 marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','issued_at',issued,'controller_host',h,'release_ref',a.release_ref,
  evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','grant_receipt_sha256',d->>'grant_receipt_sha256',
  'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END;
 IF restart_binding IS NOT NULL THEN marker:=marker||pg_catalog.jsonb_build_object('restart_reconciliation_receipt_sha256',restart_binding);END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=coalesce(activation_dispatch,'{}'::jsonb)||pg_catalog.jsonb_build_object(marker_key,marker,history_key,history)
 WHERE request_id=a.request_id;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:=pg_catalog.jsonb_build_object('intent','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR','request_id',a.request_id,
    'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',sig),
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
    CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
   timeout_milliseconds:=65000);
  IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'REVIEW_PREPARATION_QUEUE_UNVERIFIED';END IF;
  marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',clock_timestamp());
 EXCEPTION WHEN OTHERS THEN marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');req:=NULL;END;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker)
 WHERE request_id=a.request_id;
 RETURN req;
END $review_prepare_notify$;
REVOKE ALL ON FUNCTION reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_authenticate_benchmark_release_transport_v1(p_request_id uuid,p_proposal_fingerprint text,p_intent text,p_issued_at bigint,p_signature text,p_target_commit text,p_target_deployment text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $authenticate_transport$
DECLARE a record; marker jsonb; is_recovery boolean; msg text; d jsonb; marker_key text; evidence_key text; domain text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RELEASE_TRANSPORT_SERVICE_ONLY';END IF;
 IF p_intent NOT IN ('SWITCH_EXACT_APPROVED_RELEASE','RECOVER_REJECTED_DIAGNOSTIC_RELEASE','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR')
  OR p_request_id IS NULL OR p_issued_at IS NULL OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
  OR coalesce(p_signature,'')!~'^[a-f0-9]{64}$' OR coalesce(p_target_commit,'')!~'^[a-f0-9]{40}$'
  OR coalesce(p_target_deployment,'')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;

 -- A preparation request is bound to the previously observed exact
 -- diagnostic and a fresh one-use signature. It cannot enter switch logic.
 IF p_intent='PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR' THEN
  SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
  WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint AND state='CLAIMED_ONCE' FOR UPDATE;
  IF NOT FOUND OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR a.release_sha=p_target_commit OR a.runtime_scope->>'target_deployment_id'=p_target_deployment
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
  marker_key:=CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' ELSE 'review_preparation' END;
 evidence_key:=CASE marker_key WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
  marker:=a.activation_dispatch->marker_key;
  IF d IS NULL OR marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
   OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text OR marker->>'release_ref' IS DISTINCT FROM a.release_ref
   OR coalesce(marker->>'controller_host','')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR marker->>'grant_receipt_sha256' IS DISTINCT FROM d->>'grant_receipt_sha256'
   OR (marker_key='review_preparation' AND marker ? 'restart_reconciliation_receipt_sha256' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'review_preparation_history','[]'::jsonb)) prior
    WHERE prior ? 'restart_gap_observation'
     AND (prior->>'target_commit'=p_target_commit OR prior->>'target_deployment'=p_target_deployment)))
   OR (marker_key='diagnostic_retry_preparation' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'diagnostic_retry_preparation_history','[]'::jsonb)) old
    WHERE old->'return_observation'->>'http_status'='403'
     AND (old->>'target_commit'=p_target_commit OR old->>'target_deployment'=p_target_deployment)))
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  msg:=pg_catalog.concat_ws('|',domain,p_intent,a.request_id::text,a.proposal_fingerprint,
   a.release_ref,marker->>'controller_host',d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_evidence_sha256' END,marker->>'restart_reconciliation_receipt_sha256',p_issued_at::text);
  IF abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',clock_timestamp(),'target_commit',p_target_commit,'target_deployment',p_target_deployment);
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker) WHERE request_id=a.request_id;
  RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
   'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',d->>'source_ref','original_work_id',d->>'original_work_id',
   'target_commit',p_target_commit,'target_deployment',p_target_deployment,'target_release_ref',a.release_ref,'intent',p_intent,
   evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','preparation_only',true,'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END;
 END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint
  AND claim_id IS NULL AND approval_receipt_sha256 IS NULL AND provider_alias_observed_at IS NULL
  AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' FOR UPDATE;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 is_recovery:=p_intent='RECOVER_REJECTED_DIAGNOSTIC_RELEASE';
 IF is_recovery THEN
  IF NOT reality_internal.benchmark_rejected_delivery_current_v1(a.request_id) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch->'recovery_transport';
 ELSE
  IF a.state<>'PREPARED' OR a.expires_at<=pg_catalog.clock_timestamp()
   OR p_target_commit<>a.release_sha OR p_target_deployment IS DISTINCT FROM a.runtime_scope->>'target_deployment_id'
   OR reality_internal.benchmark_activation_grant_current_v1(a.owner_id,a.shift_id,a.runtime_scope) IS NULL
  THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch;
 END IF;
 IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
  OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text
  OR marker->>'target_commit' IS DISTINCT FROM p_target_commit
  OR marker->>'target_deployment' IS DISTINCT FROM p_target_deployment
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 msg:=pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',p_intent,a.request_id::text,a.proposal_fingerprint,p_target_commit,p_target_deployment,p_issued_at::text);
 IF NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',pg_catalog.clock_timestamp());
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=CASE WHEN is_recovery
  THEN activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker) ELSE marker END
 WHERE request_id=a.request_id;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
  'target_commit',p_target_commit,'target_deployment',p_target_deployment,'intent',p_intent,'execution_authorized',false,'production_changed',false);
END $authenticate_transport$;
REVOKE ALL ON FUNCTION public.reality_authenticate_benchmark_release_transport_v1(uuid,text,text,bigint,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_authenticate_benchmark_release_transport_v1(uuid,text,text,bigint,text,text,text) TO service_role;

-- The previous delivery may be reconciled only on exact pre-effect rejection,
-- durable response digest and independent provider readback of the previous
-- alias. Never manufacture a successful alias observation or permit replay.
CREATE OR REPLACE FUNCTION public.reality_reconcile_rejected_benchmark_release_v1(p_request_id uuid,p_proposal_fingerprint text,p_observation jsonb,p_target_commit text,p_target_deployment text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $reconcile_rejection$
DECLARE a record; h record; evidence jsonb; receipt text; marker jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RELEASE_RECONCILIATION_SERVICE_ONLY';END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint FOR UPDATE;
 IF NOT FOUND OR NOT reality_internal.benchmark_rejected_delivery_current_v1(p_request_id)
 THEN RETURN pg_catalog.jsonb_build_object('status','REJECTED_RELEASE_RECONCILIATION_UNVERIFIED');END IF;
 marker:=a.activation_dispatch->'recovery_transport';
 IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker->>'target_commit' IS DISTINCT FROM p_target_commit
  OR marker->>'target_deployment' IS DISTINCT FROM p_target_deployment
  OR marker->>'authenticated_at' IS NULL OR (marker->>'authenticated_at')::timestamptz<pg_catalog.clock_timestamp()-interval '2 minutes'
  OR NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
  OR NOT coalesce(p_observation @> pg_catalog.jsonb_build_object('provider','VERCEL','independently_observed',true,'project_verified',true,'preview_only',true,
    'alias',a.scheduled_alias,'deployment_id',a.runtime_scope->>'rollback_previous_deployment_id',
    'resolved_release_sha',a.previous_release_sha,'resolved_branch',a.previous_release_ref),false)
  OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp())
 THEN RETURN pg_catalog.jsonb_build_object('status','REJECTED_RELEASE_RECONCILIATION_UNVERIFIED');END IF;
 SELECT * INTO h FROM net._http_response WHERE id=(a.activation_dispatch->>'network_request_id')::bigint
 AND status_code=403 AND timed_out=false AND error_msg IS NULL
 AND created=(a.activation_dispatch->'return_observation'->>'observed_at')::timestamptz
 AND 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(content,'UTF8')),'hex')=a.activation_dispatch->'return_observation'->>'response_sha256';
 IF NOT FOUND OR h.content::jsonb IS DISTINCT FROM '{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","production_changed":false,"original_job_completed":false,"owner_approval_granted_by_controller":false,"new_shift_started":false}'::jsonb
 THEN RETURN pg_catalog.jsonb_build_object('status','REJECTED_RELEASE_RECONCILIATION_UNVERIFIED');END IF;
 evidence:=pg_catalog.jsonb_build_object('schema','reality-pre-effect-release-rejection-reconciliation-v1','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'response_sha256',a.activation_dispatch->'return_observation'->>'response_sha256','qualification_receipt_sha256',a.activation_dispatch->'recovery_qualification'->>'receipt_sha256',
  'independent_alias_observation',p_observation,'credential_transport_authenticated',true,'old_request_replay_permitted',false,
  'old_release_effect_verified_absent',true,'original_job_completed',false,'execution_authorized',false,'production_changed',false,'observed_at',pg_catalog.clock_timestamp());
 receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET state='EXPIRED_UNAPPROVED',
  activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('state','RECONCILED_PRE_EFFECT_REJECTION','recovery_reconciliation',evidence||pg_catalog.jsonb_build_object('receipt_sha256',receipt))
 WHERE request_id=a.request_id;
 RETURN pg_catalog.jsonb_build_object('status','PRE_EFFECT_REJECTION_INDEPENDENTLY_RECONCILED','receipt_sha256',receipt,'old_request_replay_permitted',false,'fresh_qualification_required',true,'production_changed',false);
END $reconcile_rejection$;
REVOKE ALL ON FUNCTION public.reality_reconcile_rejected_benchmark_release_v1(uuid,text,jsonb,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_reconcile_rejected_benchmark_release_v1(uuid,text,jsonb,text,text) TO service_role;


-- Retrieve durable, exact release lineage. A historical delivery can remain
-- outcome-unknown while its operational fence is independently superseded.
-- Never infer that the old provider effect did not occur.
CREATE OR REPLACE FUNCTION reality_internal.read_diagnostic_activation_supersession_v1(
 p_prior_request_id uuid,p_expected_current_sha text DEFAULT NULL,p_expected_current_deployment text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $supersession$
DECLARE a record; proof jsonb; n integer;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 old
 WHERE old.request_id=p_prior_request_id AND old.state='CLAIMED_ONCE' AND old.claim_id IS NOT NULL
  AND old.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND old.provider_alias_observed_at IS NULL AND old.provider_alias_observed_deployment_id IS NULL
  AND old.expires_at<clock_timestamp()-interval '2 minutes'
  AND old.claimed_at IS NOT NULL AND old.claimed_at<old.expires_at
  AND old.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND old.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND old.runtime_scope->>'original_work_id'~'^work:[a-f0-9]{32}$'
  AND old.runtime_scope->>'diagnostic_evidence_sha256'~'^sha256:[a-f0-9]{64}$'
  AND old.runtime_scope->>'continuity_head_sha256'~'^sha256:[a-f0-9]{64}$'
  AND old.activation_dispatch->>'state'='QUEUED'
  AND old.activation_dispatch->>'request_id'=old.request_id::text
  AND old.activation_dispatch->>'proposal_fingerprint'=old.proposal_fingerprint
  AND old.activation_dispatch->>'release_sha'=old.release_sha
  AND old.activation_dispatch->>'network_request_id'~'^[1-9][0-9]{0,17}$'
  AND old.activation_dispatch->>'authenticated_at' IS NOT NULL
  AND (old.activation_dispatch->>'authenticated_at')::timestamptz<=old.claimed_at
  AND NOT coalesce(old.activation_authority ? 'rollback_claim_id',false)
  AND NOT EXISTS(SELECT 1 FROM net.http_request_queue h WHERE h.id::text=old.activation_dispatch->>'network_request_id')
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.release_claim_id=old.claim_id);
 IF NOT FOUND THEN RETURN NULL;END IF;
 WITH RECURSIVE witnessed AS MATERIALIZED (
  SELECT b.request_id,b.release_sha,b.release_ref,b.previous_release_sha,b.previous_release_ref,
   b.runtime_scope->>'target_deployment_id' AS deployment,
   b.runtime_scope->>'rollback_previous_deployment_id' AS previous_deployment,
   b.provider_alias_observed_at,b.prepared_at,b.claimed_at,b.claim_id,
   w.worker_run_id,w.release_receipt_sha256,r.finished_at,
   ev.event_id,ev.source_receipt_sha256
  FROM reality_internal.governed_worker_release_approvals_v1 b
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.release_claim_id=b.claim_id
   AND w.owner_id=b.owner_id AND w.shift_id=b.shift_id AND w.running_release_sha=b.release_sha
   AND w.running_release_ref=b.release_ref AND w.operating_lane='NORMAL_SIGNED_SHIFT'
   AND b.capability_key=ANY(w.registered_capabilities)
   AND w.release_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    pg_catalog.concat_ws('|',w.worker_run_id::text,w.owner_id::text,w.shift_id::text,w.running_release_sha,
     w.running_release_ref,w.release_claim_id::text,pg_catalog.array_to_string(w.registered_capabilities,',')),'UTF8')),'hex')
  JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=w.worker_run_id
   AND r.status='COMPLETED' AND r.started_at>=b.provider_alias_observed_at AND r.finished_at>=w.recorded_at
  JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.governed_wake_worker_run_id=w.worker_run_id
   AND ev.release_continuation_claim_id=b.claim_id AND ev.owner_id=b.owner_id AND ev.shift_id=b.shift_id
   AND ev.original_work_id=b.runtime_scope->>'original_work_id' AND ev.source_ref=b.runtime_scope->>'source_ref'
   AND ev.continuity_head_sha256=b.runtime_scope->>'continuity_head_sha256'
   AND ev.continuity_revision::text=b.runtime_scope->>'continuity_revision' AND ev.state='SHADOW_OBSERVED'
   AND ev.source_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND ((ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND r.worker_stage='DIAGNOSTIC_INVESTIGATION_RESPONSE_PUBLICATION')
     OR (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND r.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION')
     OR (ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND r.worker_stage='DIAGNOSTIC_TEST_PREPARATION_RESPONSE_PUBLICATION'))
  WHERE b.owner_id=a.owner_id AND b.shift_id=a.shift_id AND b.scheduled_alias=a.scheduled_alias
   AND b.capability_key=a.capability_key AND b.state='CLAIMED_ONCE' AND b.release_sha<>a.release_sha
   AND b.runtime_scope->>'target_deployment_id'<>a.runtime_scope->>'target_deployment_id'
   AND b.prepared_at>a.claimed_at AND b.provider_alias_observed_at>=b.claimed_at
   AND b.provider_alias_observed_deployment_id=b.runtime_scope->>'target_deployment_id'
   AND b.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","runtime_same_shift_verified":true,"independent_qualification_branch_verified":true,"independent_gateway_ci_verified":true,"independent_diagnostic_ci_verified":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND b.runtime_scope->>'original_work_id'=a.runtime_scope->>'original_work_id'
   AND b.runtime_scope->>'source_ref'=a.runtime_scope->>'source_ref'
   AND b.runtime_scope->>'diagnostic_evidence_sha256'=a.runtime_scope->>'diagnostic_evidence_sha256'
   AND b.runtime_scope->>'diagnostic_incident_id'=a.runtime_scope->>'diagnostic_incident_id'
   AND b.runtime_scope->>'continuity_root_id'=a.runtime_scope->>'continuity_root_id'
   AND b.runtime_scope->>'continuity_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
   AND b.runtime_scope->>'continuity_revision'=a.runtime_scope->>'continuity_revision'
   AND b.runtime_scope->>'plan_fingerprint'=a.runtime_scope->>'plan_fingerprint'
   AND b.independent_ci_run_id>0 AND b.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.provider_release_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.runtime_scope->>'provider_release_proof_sha256'=b.provider_release_proof_sha256
   AND b.runtime_scope->>'independent_isolation_proof_sha256'=b.independent_isolation_proof_sha256
   AND b.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND NOT coalesce(b.activation_authority ? 'rollback_claim_id',false)
 ), chain AS (
  SELECT w.*,ARRAY[w.request_id] AS visited,
   pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('request_id',w.request_id,'claim_id',w.claim_id,
    'release_sha',w.release_sha,'deployment',w.deployment,'alias_observed_at',w.provider_alias_observed_at,
    'worker_run_id',w.worker_run_id,'worker_receipt_sha256',w.release_receipt_sha256,
    'completed_at',w.finished_at,'event_id',w.event_id,'event_receipt_sha256',w.source_receipt_sha256)) AS lineage
  FROM witnessed w
  WHERE w.previous_release_sha=a.previous_release_sha AND w.previous_release_ref=a.previous_release_ref
   AND w.previous_deployment=a.runtime_scope->>'rollback_previous_deployment_id'
  UNION ALL
  SELECT w.*,c.visited||w.request_id,c.lineage||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
   'request_id',w.request_id,'claim_id',w.claim_id,'release_sha',w.release_sha,'deployment',w.deployment,
   'alias_observed_at',w.provider_alias_observed_at,'worker_run_id',w.worker_run_id,
   'worker_receipt_sha256',w.release_receipt_sha256,'completed_at',w.finished_at,
   'event_id',w.event_id,'event_receipt_sha256',w.source_receipt_sha256))
  FROM chain c JOIN witnessed w ON w.previous_release_sha=c.release_sha AND w.previous_release_ref=c.release_ref
   AND w.previous_deployment=c.deployment AND w.prepared_at>=c.provider_alias_observed_at
   AND w.provider_alias_observed_at>c.provider_alias_observed_at
  WHERE NOT w.request_id=ANY(c.visited) AND pg_catalog.cardinality(c.visited)<32
 ), exact_current AS (
  SELECT c.* FROM chain c
  WHERE c.provider_alias_observed_at>a.expires_at+interval '2 minutes'
   AND c.finished_at>=c.provider_alias_observed_at
   AND (p_expected_current_sha IS NULL OR c.release_sha=p_expected_current_sha)
   AND (p_expected_current_deployment IS NULL OR c.deployment=p_expected_current_deployment)
   -- An exact historical anchor may be re-read after its successor activates.
   -- Null arguments retain latest-completed semantics for new historical receipts.
   AND ((p_expected_current_sha IS NOT NULL AND p_expected_current_deployment IS NOT NULL)
    OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>c.provider_alias_observed_at))
 )
 SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'schema','reality-diagnostic-operational-supersession-v1',
  'status','HISTORICAL_OUTCOME_UNKNOWN_CURRENT_RELEASE_CHAIN_VERIFIED',
  'prior_request_id',a.request_id,'prior_claim_id',a.claim_id,'prior_release_sha',a.release_sha,
  'prior_network_request_id',a.activation_dispatch->>'network_request_id','prior_expired_at',a.expires_at,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
  'source_ref',a.runtime_scope->>'source_ref','diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'current_release_sha',c.release_sha,'current_deployment',c.deployment,'release_lineage',c.lineage,
  'historical_outcome_verified',false,'prior_effect_absence_verified',false,'historical_record_preserved',true,
  'replay_authorized',false,'new_authority_granted',false,'execution_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false))->0
 INTO n,proof FROM exact_current c;
 IF n<>1 THEN RETURN NULL;END IF;
 RETURN proof||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(
  pg_catalog.sha256(pg_catalog.convert_to(proof::text,'UTF8')),'hex'));
END $supersession$;
REVOKE ALL ON FUNCTION reality_internal.read_diagnostic_activation_supersession_v1(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;

-- Past is immutable evidence. Present is independently observed activation.
-- Future worker completion is a separate proof obligation, never a precondition
-- for the first eligible wake. No new grant or settlement is derived here.
CREATE OR REPLACE FUNCTION reality_internal.read_diagnostic_activation_present_eligibility_v1(
 p_prior_request_id uuid,p_expected_current_sha text DEFAULT NULL,p_expected_current_deployment text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $present_eligibility$
DECLARE a record; h jsonb; anchored jsonb; result jsonb; n integer;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 old
 WHERE old.request_id=p_prior_request_id;
 IF NOT FOUND THEN RETURN NULL;END IF;
 h:=a.activation_dispatch->'operational_supersession';
 IF h IS NULL THEN
  h:=reality_internal.read_diagnostic_activation_supersession_v1(p_prior_request_id,NULL,NULL);
 END IF;
 IF NOT coalesce(h @> pg_catalog.jsonb_build_object(
  'schema','reality-diagnostic-operational-supersession-v1',
  'status','HISTORICAL_OUTCOME_UNKNOWN_CURRENT_RELEASE_CHAIN_VERIFIED',
  'prior_request_id',a.request_id,'prior_claim_id',a.claim_id,'prior_release_sha',a.release_sha,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
  'source_ref',a.runtime_scope->>'source_ref','diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'historical_outcome_verified',false,'prior_effect_absence_verified',false,'historical_record_preserved',true,
  'replay_authorized',false,'new_authority_granted',false,'execution_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false),false)
 OR h->>'current_release_sha' IS NULL OR h->>'current_deployment' IS NULL
 OR h->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to((h-'receipt_sha256'::text)::text,'UTF8')),'hex')
 THEN RETURN NULL;END IF;
 anchored:=reality_internal.read_diagnostic_activation_supersession_v1(a.request_id,h->>'current_release_sha',h->>'current_deployment');
 IF anchored IS DISTINCT FROM h THEN RETURN NULL;END IF;
 -- Extend only the exact independently observed release chain, not a model
 -- guess, pending packet, transport success, or unobserved alias.
 WITH RECURSIVE qualified AS MATERIALIZED (
  SELECT b.request_id,b.claim_id,b.release_sha,b.release_ref,b.previous_release_sha,b.previous_release_ref,
   b.runtime_scope->>'target_deployment_id' deployment,b.runtime_scope->>'rollback_previous_deployment_id' previous_deployment,
   b.prepared_at,b.claimed_at,b.provider_alias_observed_at,b.runtime_scope,b.activation_dispatch
  FROM reality_internal.governed_worker_release_approvals_v1 b
  WHERE b.owner_id=a.owner_id AND b.shift_id=a.shift_id AND b.scheduled_alias=a.scheduled_alias
   AND b.capability_key=a.capability_key AND b.state='CLAIMED_ONCE' AND b.claim_id IS NOT NULL
   AND b.claimed_at>=b.prepared_at AND b.provider_alias_observed_at>=b.claimed_at
   AND b.provider_alias_observed_deployment_id=b.runtime_scope->>'target_deployment_id'
   AND b.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","runtime_same_shift_verified":true,"independent_qualification_branch_verified":true,"independent_gateway_ci_verified":true,"independent_diagnostic_ci_verified":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND b.runtime_scope->>'original_work_id'=a.runtime_scope->>'original_work_id'
   AND b.runtime_scope->>'source_ref'=a.runtime_scope->>'source_ref'
   AND b.runtime_scope->>'continuity_root_id'=a.runtime_scope->>'continuity_root_id'
   AND b.runtime_scope->>'continuity_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
   AND b.runtime_scope->>'continuity_revision'=a.runtime_scope->>'continuity_revision'
   AND b.runtime_scope->>'plan_fingerprint'=a.runtime_scope->>'plan_fingerprint'
   AND b.independent_ci_run_id>0
   AND b.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.provider_release_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.runtime_scope->>'provider_release_proof_sha256'=b.provider_release_proof_sha256
   AND b.runtime_scope->>'independent_isolation_proof_sha256'=b.independent_isolation_proof_sha256
   AND NOT coalesce(b.activation_authority ? 'rollback_claim_id',false)
 ), chain AS (
  SELECT q.*,ARRAY[q.request_id] visited FROM qualified q
   WHERE q.release_sha=h->>'current_release_sha' AND q.deployment=h->>'current_deployment'
   AND q.request_id::text=h->'release_lineage'->-1->>'request_id'
  UNION ALL
  SELECT q.*,c.visited||q.request_id FROM chain c JOIN qualified q
   ON q.previous_release_sha=c.release_sha AND q.previous_release_ref=c.release_ref
   AND q.previous_deployment=c.deployment AND q.prepared_at>=c.provider_alias_observed_at
   AND q.provider_alias_observed_at>c.provider_alias_observed_at
   AND (
    (q.runtime_scope->>'diagnostic_incident_id'=c.runtime_scope->>'diagnostic_incident_id'
     AND q.runtime_scope->>'diagnostic_evidence_sha256'=c.runtime_scope->>'diagnostic_evidence_sha256')
    OR EXISTS(
     SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
     JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id::text=i.source_evidence->'interrupted_operation_receipt'->>'run_id'
      AND r.status='FAILED' AND r.finished_at IS NOT NULL
      AND r.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
     JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
      AND w.owner_id=i.owner_id AND w.shift_id=i.shift_id AND w.release_claim_id=c.claim_id
      AND w.running_release_sha=c.release_sha AND w.release_receipt_sha256=r.interrupted_evidence_failure_v1->>'release_receipt_sha256'
     WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
      AND i.incident_id::text=q.runtime_scope->>'diagnostic_incident_id'
      AND i.evidence_sha256=q.runtime_scope->>'diagnostic_evidence_sha256'
      AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
      AND i.source_evidence @> '{"blocker_code":"LEASE_EXPIRED_UNSETTLED","investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","replay_authorized":false,"execution_authorized":false}'::jsonb
      AND r.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((r.interrupted_evidence_failure_v1-'receipt_sha256'::text)::text,'UTF8')),'hex')
      AND r.interrupted_evidence_failure_v1->>'release_claim_id'=c.claim_id::text
      AND i.source_evidence->>'original_work_id'=q.runtime_scope->>'original_work_id'
      AND i.source_evidence->>'source_ref'=q.runtime_scope->>'source_ref'
      AND c.activation_dispatch->'interruption_preparation' @> pg_catalog.jsonb_build_object(
       'state','QUEUED','preparation_kind','INTERRUPTED_DIAGNOSTIC_SUCCESSOR','target_commit',q.release_sha,
       'target_deployment',q.deployment,'diagnostic_incident_id',i.incident_id,'diagnostic_evidence_sha256',i.evidence_sha256,
       'interruption_receipt_sha256',r.interrupted_evidence_failure_v1->>'receipt_sha256','execution_authorized',false,'production_changed',false)
      AND c.activation_dispatch->'interruption_preparation'->>'authenticated_at' IS NOT NULL
      AND (c.activation_dispatch->'interruption_preparation'->>'authenticated_at')::timestamptz<=q.prepared_at
    ))
  WHERE NOT q.request_id=ANY(c.visited) AND pg_catalog.cardinality(c.visited)<32
 )
 SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'schema','reality-diagnostic-present-eligibility-v1','status','PAST_PROOF_PRESENT_ACTIVATION_VERIFIED',
  'historical_receipt_sha256',h->>'receipt_sha256','prior_request_id',a.request_id,
  'current_request_id',c.request_id,'current_release_sha',c.release_sha,'current_deployment',c.deployment,
  'current_alias_observed_at',c.provider_alias_observed_at,'observed_release_chain',c.visited,
  'future_completion_required_for_settlement',true,'worker_completion_verified_by_this_receipt',false,
  'historical_outcome_verified',false,'replay_authorized',false,'new_authority_granted',false,
  'execution_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false))->0
 INTO n,result FROM chain c
 WHERE (p_expected_current_sha IS NULL OR c.release_sha=p_expected_current_sha)
  AND (p_expected_current_deployment IS NULL OR c.deployment=p_expected_current_deployment)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>c.provider_alias_observed_at);
 IF n<>1 THEN RETURN NULL;END IF;
 RETURN result||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(
  pg_catalog.sha256(pg_catalog.convert_to(result::text,'UTF8')),'hex'));
END $present_eligibility$;
REVOKE ALL ON FUNCTION reality_internal.read_diagnostic_activation_present_eligibility_v1(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;


-- Preserve the first durable supersession receipt without changing the old
-- delivery state or asserting that its effect never happened. The gate still
-- checks the live durable lineage on every new release.
CREATE OR REPLACE FUNCTION reality_internal.record_diagnostic_activation_supersessions_v1(p_shift_id uuid DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $record_supersession$
DECLARE a record; proof jsonb; n integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'SUPERSESSION_OBSERVER_POSTGRES_REQUIRED';END IF;
 FOR a IN SELECT r.request_id FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE (p_shift_id IS NULL OR r.shift_id=p_shift_id) AND r.state='CLAIMED_ONCE'
   AND r.provider_alias_observed_at IS NULL AND r.activation_dispatch->>'state'='QUEUED'
   AND NOT coalesce(r.activation_dispatch ? 'operational_supersession',false)
  ORDER BY r.prepared_at LIMIT 50 FOR UPDATE SKIP LOCKED
 LOOP
  proof:=reality_internal.read_diagnostic_activation_supersession_v1(a.request_id,NULL,NULL);
  IF proof IS NULL THEN CONTINUE;END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||
   pg_catalog.jsonb_build_object('operational_supersession',proof)
  WHERE request_id=a.request_id AND NOT coalesce(activation_dispatch ? 'operational_supersession',false);
  IF FOUND THEN n:=n+1;END IF;
 END LOOP;
 RETURN n;
END $record_supersession$;
REVOKE ALL ON FUNCTION reality_internal.record_diagnostic_activation_supersessions_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.notify_qualified_benchmark_activation_v1(p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $event$
DECLARE a record; w record; g jsonb; h text; tok text; bypass text; req bigint; stamp timestamptz:=pg_catalog.clock_timestamp(); marker jsonb; issued bigint; signature text; failed_retry_current boolean:=false; prior_marker jsonb; restart_evidence jsonb; restart_digest text; activation_history jsonb:='[]'::jsonb;
BEGIN
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND state='PREPARED' AND expires_at>stamp
 AND approval_receipt_sha256 IS NULL AND claim_id IS NULL AND provider_alias_observed_at IS NULL
 AND (activation_dispatch IS NULL OR (activation_dispatch->>'state'='QUEUED' AND NOT(activation_dispatch ? 'authenticated_at') AND NOT(activation_dispatch ? 'return_observation') AND NOT(activation_dispatch ? 'preauthentication_restart_history')))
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
 prior_marker:=a.activation_dispatch;
 -- An unlogged transport can disappear on a database restart. Under the
 -- same locked packet, prove authentication never committed, the old
 -- signature expired, and the queue/response are absent. This is a fresh
 -- transport for the unchanged qualified packet, not an effect replay.
 IF prior_marker IS NOT NULL THEN
  IF NOT coalesce(prior_marker @> pg_catalog.jsonb_build_object('state','QUEUED','request_id',a.request_id,
    'proposal_fingerprint',a.proposal_fingerprint,'release_sha',a.release_sha,'target_commit',a.release_sha,
    'target_deployment',a.runtime_scope->>'target_deployment_id','production_changed',false,
    'activation_proven',false,'worker_dispatched_proven',false),false)
   OR coalesce(prior_marker->>'issued_at','') !~ '^[0-9]{1,18}$'
   OR coalesce(prior_marker->>'network_request_id','') !~ '^[1-9][0-9]{0,17}$'
   OR prior_marker->>'queued_at' IS NULL
   OR extract(epoch FROM stamp)<=(prior_marker->>'issued_at')::bigint+120
   OR pg_catalog.pg_postmaster_start_time()<=(prior_marker->>'queued_at')::timestamptz
   OR EXISTS(SELECT 1 FROM net.http_request_queue x WHERE x.id=(prior_marker->>'network_request_id')::bigint)
   OR EXISTS(SELECT 1 FROM net._http_response x WHERE x.id=(prior_marker->>'network_request_id')::bigint AND x.created>=(prior_marker->>'queued_at')::timestamptz)
  THEN RETURN pg_catalog.jsonb_build_object('state','NO_CURRENT_UNDISPATCHED_QUALIFIED_PACKET');END IF;
 END IF;
 -- Serialise competing release events for the same stable alias. A prior
 -- unresolved provider delivery must be reconciled, not overtaken.
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
 OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 prior
  WHERE prior.scheduled_alias=a.scheduled_alias AND prior.request_id<>a.request_id
   AND prior.activation_dispatch->>'state' IN ('CLAIMED_FOR_QUEUE','QUEUED','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY')
   AND prior.provider_alias_observed_at IS NULL
   AND reality_internal.read_diagnostic_activation_present_eligibility_v1(prior.request_id,a.previous_release_sha,a.runtime_scope->>'rollback_previous_deployment_id') IS NULL
   -- A terminal, earlier diagnostic request with a later independently
   -- observed same-original alias is no longer the current alias fence.
   -- Never rewrite its historical outcome or permit replay.
   AND NOT (prior.state='CLAIMED_ONCE' AND prior.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
    AND prior.runtime_scope->>'diagnostic_only'='true'
    AND EXISTS(SELECT 1 FROM net._http_response hret
     JOIN reality_internal.governed_worker_release_approvals_v1 observed
      ON observed.scheduled_alias=prior.scheduled_alias AND observed.owner_id=prior.owner_id AND observed.shift_id=prior.shift_id
       AND observed.capability_key=prior.capability_key AND observed.state='CLAIMED_ONCE'
       AND observed.runtime_scope->>'diagnostic_only'='true'
       AND observed.runtime_scope->>'original_work_id'=prior.runtime_scope->>'original_work_id'
       AND observed.runtime_scope->>'source_ref'=prior.runtime_scope->>'source_ref'
       AND observed.runtime_scope->>'diagnostic_evidence_sha256'=prior.runtime_scope->>'diagnostic_evidence_sha256'
       AND observed.provider_alias_observed_at>hret.created AND observed.prepared_at>hret.created
       AND observed.provider_alias_observed_at>=observed.claimed_at
       AND observed.provider_alias_observed_deployment_id=observed.runtime_scope->>'target_deployment_id'
       AND observed.release_sha=a.previous_release_sha AND observed.release_ref=a.previous_release_ref
       AND observed.runtime_scope->>'target_deployment_id'=a.runtime_scope->>'rollback_previous_deployment_id'
     WHERE hret.id::text=prior.activation_dispatch->>'network_request_id' AND hret.status_code=503
      AND hret.timed_out IS FALSE AND hret.error_msg IS NULL
      AND CASE WHEN hret.content IS JSON THEN hret.content::jsonb->>'status'='GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED' ELSE false END)))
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
 IF a.runtime_scope->>'diagnostic_review_continuation_v1'='true'
  AND a.runtime_scope->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
  AND a.runtime_scope->>'diagnostic_review_receipt_sha256' IS NULL
  AND pg_catalog.to_regprocedure('reality_internal.read_failed_qualifier_diagnostic_retry_v1(uuid)') IS NOT NULL THEN
  SELECT EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
   WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id
    AND i.incident_id::text=a.runtime_scope->>'diagnostic_incident_id'
    AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256' AND i.phase='BLOCKED_NEEDS_EVIDENCE'
    AND EXISTS(
   SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 prior
   CROSS JOIN LATERAL (SELECT reality_internal.read_failed_qualifier_diagnostic_retry_v1(prior.claim_id) AS proof) p
   WHERE prior.owner_id=a.owner_id AND prior.shift_id=a.shift_id AND prior.scheduled_alias=a.scheduled_alias
    AND prior.state='CLAIMED_ONCE' AND prior.capability_key=a.capability_key
    AND prior.release_sha=a.previous_release_sha AND prior.release_ref=a.previous_release_ref
    AND prior.provider_alias_observed_at IS NOT NULL
    AND prior.provider_alias_observed_deployment_id=a.runtime_scope->>'rollback_previous_deployment_id'
    AND prior.release_sha<>a.release_sha AND prior.runtime_scope->>'target_deployment_id'<>a.runtime_scope->>'target_deployment_id'
    AND p.proof->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
    AND p.proof->>'diagnostic_incident_id'=i.incident_id::text
    AND p.proof->>'diagnostic_evidence_sha256'=i.evidence_sha256
    AND p.proof->>'original_work_id'=a.runtime_scope->>'original_work_id'
    AND p.proof->>'source_ref'=a.runtime_scope->>'source_ref'
    AND p.proof->>'continuity_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
    AND p.proof->>'continuity_revision'=a.runtime_scope->>'continuity_revision'
    AND p.proof @> '{"diagnostic_only":true,"execution_authorized":false,"replay_authorized":false,"new_attempt_authorized":false,"production_changed":false}'::jsonb
    AND prior.activation_dispatch->'diagnostic_retry_preparation' @> pg_catalog.jsonb_build_object(
     'state','QUEUED','preparation_kind','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY','target_commit',a.release_sha,
     'target_deployment',a.runtime_scope->>'target_deployment_id','diagnostic_incident_id',i.incident_id,
     'diagnostic_evidence_sha256',i.evidence_sha256,'retry_receipt_sha256',p.proof->>'receipt_sha256',
     'grant_receipt_sha256',g->>'grant_receipt_sha256','execution_authorized',false,'production_changed',false)
    AND (prior.activation_dispatch->'diagnostic_retry_preparation'->>'authenticated_at')::timestamptz<=a.prepared_at
    AND a.prepared_at>(p.proof->'last_investigation_failure'->>'failed_at')::timestamptz
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=prior.scheduled_alias AND newer.provider_alias_observed_at>prior.provider_alias_observed_at)
  )) INTO failed_retry_current;
 END IF;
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
 AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256'
 AND (i.phase='DETECTED' OR (i.phase='BLOCKED_NEEDS_EVIDENCE' AND failed_retry_current) OR (i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  AND a.runtime_scope->>'diagnostic_review_continuation_v1'='true'
  AND reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
   a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
   a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint)->>'evidence_kind'='QUALIFIER_ARCHITECTURE_DIAGNOSTIC')))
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
 IF prior_marker IS NOT NULL THEN
  -- Retain the existing verifier's source qualification and the exact
  -- standing grant; do not label a provider outcome verified.
  IF prior_marker->>'grant_id' IS DISTINCT FROM g->>'grant_id' THEN
   RETURN pg_catalog.jsonb_build_object('state','ACTIVATION_RESTART_GRANT_MISMATCH');END IF;
  restart_evidence:=pg_catalog.jsonb_build_object('schema','reality-activation-preauthentication-restart-v1',
   'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
   'source_ref',a.runtime_scope->>'source_ref','continuity_root_id',a.runtime_scope->>'continuity_root_id',
   'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
   'request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'release_sha',a.release_sha,
   'target_deployment',a.runtime_scope->>'target_deployment_id','grant_receipt_sha256',g->>'grant_receipt_sha256',
   'network_request_id',prior_marker->>'network_request_id','prior_issued_at',prior_marker->>'issued_at',
   'queued_at',prior_marker->>'queued_at','database_started_at',pg_catalog.pg_postmaster_start_time(),
   'observed_at',stamp,'authentication_commit_observed_absent',true,'previous_signature_expired',true,
   'activation_proven',false,'provider_outcome_verified',false,'investigation_only',true,
   'root_cause_verified',false,'replay_authorized',false,'execution_authorized',false,
   'installation_authorized',false,'production_changed',false,'original_job_completed',false,
   'next_governed_action','FRESH_EXACT_ACTIVATION_TRANSPORT');
  restart_digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(restart_evidence::text,'UTF8')),'hex');
  INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,kind,evidence_key,error_summary,evidence_sha256,source_evidence)
   VALUES(a.owner_id,a.shift_id,'ELIGIBLE_WORK_NO_DISPATCH',pg_catalog.substr(restart_digest,8),
    'Activation transport interrupted before authentication; exact packet preserved and fresh transport qualified without replay.',restart_digest,restart_evidence)
   ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING;
  activation_history:=pg_catalog.jsonb_build_array(prior_marker||pg_catalog.jsonb_build_object('restart_observation',
   restart_evidence||pg_catalog.jsonb_build_object('receipt_sha256',restart_digest)));
 END IF;
 issued:=floor(extract(epoch FROM pg_catalog.clock_timestamp()))::bigint;
 signature:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',
  'SWITCH_EXACT_APPROVED_RELEASE',a.request_id::text,a.proposal_fingerprint,a.release_sha,a.runtime_scope->>'target_deployment_id',issued::text),'UTF8'),
  pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
 marker:=pg_catalog.jsonb_build_object('issued_at',issued,'target_commit',a.release_sha,'target_deployment',a.runtime_scope->>'target_deployment_id','state','CLAIMED_FOR_QUEUE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
 'grant_id',g->>'grant_id','release_sha',a.release_sha,'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
 'claimed_at',stamp,'production_changed',false,'activation_proven',false,'worker_dispatched_proven',false);
 IF prior_marker IS NOT NULL THEN marker:=marker||pg_catalog.jsonb_build_object('preauthentication_restart_history',activation_history,'preauthentication_restart_receipt_sha256',restart_digest);END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=marker WHERE request_id=a.request_id AND state='PREPARED' AND activation_dispatch IS NOT DISTINCT FROM prior_marker;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('state','ACTIVATION_TRANSPORT_ALREADY_CLAIMED');END IF;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:=pg_catalog.jsonb_build_object('intent','SWITCH_EXACT_APPROVED_RELEASE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',signature),
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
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
DECLARE req uuid; predecessor record; current_marker jsonb;
BEGIN
 IF TG_TABLE_NAME='governed_worker_release_approvals_v1' THEN
  -- A previously authenticated controller can return late after a database
  -- restart. Serialize exact reviewed preparation against the same locked
  -- predecessor used by the notifier; do not allow an old or unrelated
  -- target to create a successor packet or cause an activation wake.
  IF NEW.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN
   FOR predecessor IN SELECT a.* FROM reality_internal.governed_worker_release_approvals_v1 a
    WHERE a.request_id<>NEW.request_id AND a.owner_id=NEW.owner_id AND a.shift_id=NEW.shift_id
     AND a.scheduled_alias=NEW.scheduled_alias AND a.state='CLAIMED_ONCE'
     AND a.runtime_scope->>'original_work_id'=NEW.runtime_scope->>'original_work_id'
     AND a.runtime_scope->>'source_ref'=NEW.runtime_scope->>'source_ref'
     AND a.activation_dispatch->'review_preparation'->>'diagnostic_review_receipt_sha256'=NEW.runtime_scope->>'diagnostic_review_receipt_sha256'
     AND (a.activation_dispatch->'review_preparation' ? 'restart_gap_observation'
       OR a.activation_dispatch->'review_preparation' ? 'restart_reconciliation_receipt_sha256')
    FOR UPDATE OF a
   LOOP
    current_marker:=predecessor.activation_dispatch->'review_preparation';
    IF coalesce(current_marker->>'restart_reconciliation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
     OR current_marker->>'state' IS DISTINCT FROM 'QUEUED'
     OR current_marker->>'authenticated_at' IS NULL
     OR current_marker->>'target_commit' IS DISTINCT FROM NEW.release_sha
     OR current_marker->>'target_deployment' IS DISTINCT FROM NEW.runtime_scope->>'target_deployment_id'
     OR predecessor.release_sha IS DISTINCT FROM NEW.previous_release_sha
     OR predecessor.release_ref IS DISTINCT FROM NEW.previous_release_ref
     OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(predecessor.activation_dispatch->'review_preparation_history','[]'::jsonb)) AS prior_marker
       WHERE prior_marker->'restart_gap_observation'->>'receipt_sha256'=current_marker->>'restart_reconciliation_receipt_sha256'
        AND prior_marker->'return_observation'->>'status'='FRESH_PREPARATION_ONLY_FENCED'
        AND prior_marker->'return_observation'->>'restart_receipt_sha256'=current_marker->>'restart_reconciliation_receipt_sha256')
     OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 other
       WHERE other.request_id<>NEW.request_id AND other.owner_id=NEW.owner_id AND other.shift_id=NEW.shift_id
        AND other.scheduled_alias=NEW.scheduled_alias AND other.state<>'EXPIRED_UNAPPROVED'
        AND other.runtime_scope->>'diagnostic_test_preparation_v1'='true'
        AND other.runtime_scope->>'original_work_id'=NEW.runtime_scope->>'original_work_id'
        AND other.runtime_scope->>'source_ref'=NEW.runtime_scope->>'source_ref'
        AND other.runtime_scope->>'diagnostic_review_receipt_sha256'=NEW.runtime_scope->>'diagnostic_review_receipt_sha256')
    THEN RAISE EXCEPTION 'DIAGNOSTIC_RESTART_PREPARATION_FRONTIER_FENCE';END IF;
   END LOOP;
  END IF;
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

   AND r.activation_dispatch->>'authenticated_at' IS NOT NULL
   AND (r.activation_dispatch->>'authenticated_at')::timestamptz<=r.claimed_at
   AND NOT (r.activation_dispatch ? 'claimed_activation_gap_observation')
   AND NOT (r.activation_dispatch ? 'operational_supersession')
   AND NOT coalesce(r.activation_authority ? 'rollback_claim_id',false)
   AND r.runtime_scope->>'original_work_id'~'^work:[a-f0-9]{32}
REVOKE ALL ON FUNCTION reality_internal.observe_qualified_benchmark_activation_returns_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Existing Recovery Qualifier's independent control-plane diagnostic adapter.
-- An observation does not need a worker lease to be classified, and does not
-- confer an execution, credential mutation, alias write or replay permission.
CREATE OR REPLACE FUNCTION reality_internal.qualify_operational_activation_recovery_v1(p_shift_id uuid DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $qualify_return$
DECLARE a record; ev jsonb; q jsonb; kind text; action text; token_configured boolean; n integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'OPERATIONAL_RECOVERY_QUALIFIER_POSTGRES_REQUIRED';END IF;
 FOR a IN SELECT r.*,i.incident_id,i.source_evidence AS incident_evidence,i.evidence_sha256 AS incident_digest
  FROM reality_internal.governed_worker_release_approvals_v1 r
  JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=r.owner_id AND i.shift_id=r.shift_id
   AND i.evidence_sha256=r.activation_dispatch->'return_observation'->>'evidence_sha256'
  JOIN reality_internal.governed_employee_shifts_v1 s ON s.owner_id=r.owner_id AND s.shift_id=r.shift_id
  JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.owner_id=r.owner_id AND w.shift_id=r.shift_id
    AND w.plan_fingerprint=s.plan_fingerprint AND w.plan_fingerprint=r.runtime_scope->>'plan_fingerprint'
  WHERE (p_shift_id IS NULL OR r.shift_id=p_shift_id)
   AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
   AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
   AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) item WHERE item->>'source_ref'=r.runtime_scope->>'source_ref')
   AND i.phase IN ('DETECTED','BLOCKED_NEEDS_EVIDENCE')
   AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND r.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND r.activation_dispatch->>'state'='QUEUED'
   AND r.activation_dispatch ? 'return_observation' AND NOT(r.activation_dispatch ? 'recovery_qualification')
   AND r.claim_id IS NULL AND r.approval_receipt_sha256 IS NULL AND r.provider_alias_observed_at IS NULL
   AND i.source_evidence @> '{"schema":"reality-operational-provider-return-v1","investigation_only":true,"root_cause_verified":false,"replay_authorized":false,"execution_authorized":false,"installation_authorized":false,"production_changed":false,"original_job_completed":false,"activation_proven":false}'::jsonb
   AND i.source_evidence->>'owner_id'=r.owner_id::text AND i.source_evidence->>'shift_id'=r.shift_id::text
   AND i.source_evidence->>'original_work_id'=r.runtime_scope->>'original_work_id'
   AND i.source_evidence->>'source_ref'=r.runtime_scope->>'source_ref'
   AND i.source_evidence->>'request_id'=r.request_id::text
   AND i.source_evidence->>'proposal_fingerprint'=r.proposal_fingerprint
   AND i.source_evidence->>'release_sha'=r.release_sha
   AND i.source_evidence->>'network_request_id'=r.activation_dispatch->>'network_request_id'
   AND i.source_evidence=((r.activation_dispatch->'return_observation')-'evidence_sha256'::text)
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
  ORDER BY r.expires_at LIMIT 50 FOR UPDATE OF r SKIP LOCKED
 LOOP
  ev:=a.incident_evidence;
  -- Classify the existing immutable evidence, including legacy observations.
  -- Only bounded fixed codes leave this adapter; raw transport text and
  -- credentials never enter the qualifier, employee context or user projection.
  kind:=CASE WHEN ev->>'blocker_code'='GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED' THEN 'AUTHENTICATION_REJECTED'
    WHEN ev->>'failure_classification' IN ('AUTHENTICATION_REJECTED','ACCESS_DENIED','RATE_LIMITED','TRANSPORT_TIMEOUT','TRANSPORT_FAILURE','PROVIDER_UNAVAILABLE','PROVIDER_REQUEST_REJECTED')
     THEN ev->>'failure_classification' ELSE 'INDETERMINATE' END;
  action:=CASE kind WHEN 'AUTHENTICATION_REJECTED' THEN 'VERIFY_BOUND_PROVIDER_CREDENTIAL'
    WHEN 'ACCESS_DENIED' THEN 'VERIFY_PROVIDER_TOKEN_SCOPE_AND_RESOURCE_ACCESS'
    WHEN 'RATE_LIMITED' THEN 'READ_PROVIDER_RATE_LIMIT_AND_RECONCILE_NO_REPLAY'
    ELSE 'RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY' END;
  token_configured:=NULL;
  IF kind='AUTHENTICATION_REJECTED' THEN
   SELECT count(*)=1 AND coalesce(pg_catalog.bool_and(decrypted_secret~'^[a-f0-9]{64}$'),false)
    INTO token_configured FROM vault.decrypted_secrets WHERE name='reality_final_loop_release_operator_token_v1';
  END IF;
  q:=pg_catalog.jsonb_build_object('schema','reality-operational-recovery-qualification-v1',
   'status','QUALIFIED_INDEPENDENT_CONTROL_PLANE_INVESTIGATION','owner_id',a.owner_id,'shift_id',a.shift_id,
   'original_work_id',ev->>'original_work_id','source_ref',ev->>'source_ref','incident_id',a.incident_id,
   'request_id',a.request_id,'source_evidence_sha256',a.incident_digest,
   'classification',kind,'next_governed_action',action,
   'existing_diagnostic_boundary','INDEPENDENT_RELEASE_CONTROL_PLANE',
   'source_credential_configured',token_configured,'target_credential_binding_verified',false,
   'investigation_worker_required',false,'provider_effect_verified',false,
   'root_cause_verified',false,'replay_authorized',false,'execution_authorized',false,
   'installation_authorized',false,'production_changed',false,'original_job_completed',false);
  q:=q||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(q::text,'UTF8')),'hex'),'qualified_at',pg_catalog.clock_timestamp());
  UPDATE reality_internal.governed_worker_release_approvals_v1
   SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_qualification',q)
   WHERE request_id=a.request_id AND NOT(activation_dispatch ? 'recovery_qualification');
  n:=n+1;
 END LOOP;
 RETURN n;
END $qualify_return$;
REVOKE ALL ON FUNCTION reality_internal.qualify_operational_activation_recovery_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Reuse the existing Vault-bound operator credential without copying it to
-- Vercel or exposing it to the model. The signed transport is purpose-bound
-- to one exact durable packet, immutable deployment and fresh delivery.
CREATE OR REPLACE FUNCTION reality_internal.verify_benchmark_release_transport_v1(p_message text,p_signature text)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path='' AS $transport_verify$
 SELECT count(*)=1 AND coalesce(pg_catalog.bool_and(
  decrypted_secret~'^[a-f0-9]{64}$' AND p_signature~'^[a-f0-9]{64}$' AND
  pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(p_message,'UTF8'),pg_catalog.convert_to(decrypted_secret,'UTF8'),'sha256'),'hex')=p_signature),false)
 FROM vault.decrypted_secrets WHERE name='reality_final_loop_release_operator_token_v1';
$transport_verify$;
REVOKE ALL ON FUNCTION reality_internal.verify_benchmark_release_transport_v1(text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.verify_benchmark_release_transport_v1(text,text) TO service_role;

-- The standing owner grant is a scope boundary, not a permission to replay
-- the old packet. Recovery does not require the old qualification to remain
-- fresh: the successor must independently qualify again before any effect.
CREATE OR REPLACE FUNCTION reality_internal.benchmark_rejected_delivery_current_v1(p_request_id uuid)
RETURNS boolean LANGUAGE sql SET search_path='' AS $rejected_current$
 SELECT EXISTS(
  SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=a.shift_id AND s.owner_id=a.owner_id
  JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id AND w.plan_fingerprint=s.plan_fingerprint
  JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=a.owner_id AND i.shift_id=a.shift_id
   AND i.evidence_sha256=a.activation_dispatch->'return_observation'->>'evidence_sha256'
  CROSS JOIN LATERAL (SELECT w.benchmark_activation_delegation_history->-1 AS g) gr
  WHERE a.request_id=p_request_id AND a.state IN ('PREPARED','EXPIRED_UNAPPROVED')
   AND a.claim_id IS NULL AND a.approval_receipt_sha256 IS NULL AND a.provider_alias_observed_at IS NULL
   AND a.expires_at<=pg_catalog.clock_timestamp()
   AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND a.activation_dispatch->>'state'='QUEUED'
   AND a.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND a.runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
   AND i.phase IN ('DETECTED','BLOCKED_NEEDS_EVIDENCE')
   AND i.source_evidence=((a.activation_dispatch->'return_observation')-'evidence_sha256'::text)
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND i.source_evidence->>'blocker_code'='GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED'
   AND i.source_evidence->>'request_id'=a.request_id::text
   AND i.source_evidence->>'original_work_id'=a.runtime_scope->>'original_work_id'
   AND i.source_evidence->>'source_ref'=a.runtime_scope->>'source_ref'
   AND i.source_evidence->>'proposal_fingerprint'=a.proposal_fingerprint
   AND i.source_evidence->>'release_sha'=a.release_sha
   AND a.activation_dispatch->'recovery_qualification'->>'status'='QUALIFIED_INDEPENDENT_CONTROL_PLANE_INVESTIGATION'
   AND a.activation_dispatch->'recovery_qualification'->>'source_evidence_sha256'=i.evidence_sha256
   AND a.activation_dispatch->'recovery_qualification'->>'incident_id'=i.incident_id::text
   AND a.activation_dispatch->'recovery_qualification'->>'receipt_sha256'=
    'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(((a.activation_dispatch->'recovery_qualification')-'receipt_sha256'::text-'qualified_at'::text)::text,'UTF8')),'hex')
   AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
   AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   AND gr.g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
     'owner_id',a.owner_id,'shift_id',a.shift_id,'plan_fingerprint',w.plan_fingerprint,
     'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
     'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false)
   AND (gr.g->>'expires_at')::timestamptz>pg_catalog.clock_timestamp()
   AND gr.g->>'grant_receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((gr.g-'grant_receipt_sha256')::text,'UTF8')),'hex')
   AND gr.g->>'source_scope_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=a.runtime_scope->>'source_ref')
   AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 consent WHERE consent.request_id::text=gr.g->>'consent_request_id'
     AND consent.owner_id=a.owner_id AND consent.shift_id=a.shift_id AND consent.proposal_fingerprint=gr.g->>'consent_proposal_fingerprint')
 );
$rejected_current$;
REVOKE ALL ON FUNCTION reality_internal.benchmark_rejected_delivery_current_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.benchmark_rejected_delivery_current_v1(uuid) TO service_role;

-- The existing watchdog can initiate the independent controller even when
-- the signed worker is unavailable. Pin selection is separately verified,
-- benchmark-only configuration, never a model-provided URL or authority.
CREATE OR REPLACE FUNCTION reality_internal.notify_qualified_benchmark_recovery_v1()
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $recover_notify$
DECLARE a record; h record; pin jsonb; marker jsonb; body jsonb; observation jsonb; history jsonb; prior_target text; pre_effect boolean; tok text; bypass text; issued bigint; signature text; req bigint; n integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'RECOVERY_TRANSPORT_POSTGRES_REQUIRED';END IF;
 FOR a IN SELECT r.* FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE r.activation_dispatch ? 'recovery_target'
   AND reality_internal.benchmark_rejected_delivery_current_v1(r.request_id)
  ORDER BY r.prepared_at LIMIT 10 FOR UPDATE OF r SKIP LOCKED
 LOOP
  pin:=a.activation_dispatch->'recovery_target';
  IF NOT coalesce(pin @> '{"benchmark_only":true,"independent_ci_verified":true,"ready_preview_verified":true}'::jsonb,false)
   OR coalesce(pin->>'host','')!~'^reality-[a-z0-9]+-maloney2323-5310s-projects[.]vercel[.]app$'
   OR coalesce(pin->>'deployment_id','')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
   OR coalesce(pin->>'commit','')!~'^[a-f0-9]{40}$'
   OR pin->>'branch' IS DISTINCT FROM a.release_ref OR pin->>'host'=a.scheduled_alias
   OR pin->>'deployment_id'=a.runtime_scope->>'target_deployment_id'
   OR NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
   OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
     AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp())
  THEN CONTINUE;END IF;
  -- Every terminal transport return is part of the same original recovery.
  -- Preserve the previous attempt and the exact returned facts, rather than
  -- leaving an authenticated but rejected diagnostic indefinitely queued.
  marker:=a.activation_dispatch->'recovery_transport';
  history:=coalesce(a.activation_dispatch->'recovery_transport_history','[]'::jsonb);
  IF marker IS NOT NULL THEN
   IF marker->>'state'<>'QUEUED' OR coalesce(marker->>'network_request_id','')!~'^[0-9]{1,18}$'
     OR marker->>'queued_at' IS NULL THEN CONTINUE;END IF;
   SELECT * INTO h FROM net._http_response WHERE id=(marker->>'network_request_id')::bigint
    AND created>=(marker->>'queued_at')::timestamptz
    AND created<=(marker->>'queued_at')::timestamptz+interval '3 minutes';
   IF NOT FOUND THEN CONTINUE;END IF;
   BEGIN body:=h.content::jsonb; EXCEPTION WHEN invalid_text_representation THEN body:=NULL;END;
   pre_effect:=coalesce(h.status_code=409 AND h.timed_out IS FALSE AND h.error_msg IS NULL
    AND marker->>'authenticated_at' IS NOT NULL
    AND body @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb
    AND coalesce(body->>'qualification_status','')~'^[A-Z][A-Z0-9_]{3,110}$',false);
   observation:=pg_catalog.jsonb_build_object('schema','reality-operational-recovery-return-v1','request_id',a.request_id,
    'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
    'recovery_qualification_sha256',a.activation_dispatch->'recovery_qualification'->>'receipt_sha256',
    'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
    'network_request_id',h.id,'observed_at',h.created,'provider_http_status',h.status_code,
    'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(coalesce(h.content,''),'UTF8')),'hex'),
    'status',CASE WHEN pre_effect THEN 'QUALIFICATION_REJECTED_BEFORE_RELEASE_EFFECT' ELSE 'RECOVERY_RETURN_EFFECT_UNVERIFIED' END,
    'qualification_status',CASE WHEN pre_effect THEN body->>'qualification_status' ELSE NULL END,
    'next_governed_action',CASE WHEN pre_effect THEN 'REQUALIFY_CORRECTED_EXISTING_PROVIDER_PATH' ELSE 'RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY' END,
    'prior_diagnostic_delivery_effect_verified_absent',pre_effect,'execution_authorized',false,'replay_authorized',false,'production_changed',false,'original_job_completed',false);
   observation:=observation||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(observation::text,'UTF8')),'hex'));
   IF NOT(marker ? 'return_observation') THEN
    marker:=marker||pg_catalog.jsonb_build_object('return_observation',observation);
    UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker)
     WHERE request_id=a.request_id;
   ELSIF marker->'return_observation' IS DISTINCT FROM observation THEN CONTINUE;END IF;
   -- A different independently qualified preview is a fresh diagnostic
   -- continuation, not replay of the rejected controller delivery.
   -- The unresolved original activation fence remains intact. No mutation
   -- can be attempted if the previous transport's effect is uncertain.
   IF NOT pre_effect OR pin->>'commit'=marker->>'target_commit' OR pin->>'deployment_id'=marker->>'target_deployment'
    OR coalesce(pin->>'verified_at','')='' OR (pin->>'verified_at')::timestamptz<=h.created
    OR pg_catalog.jsonb_typeof(history)<>'array' OR pg_catalog.jsonb_array_length(history)>=2
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) item WHERE item->>'target_commit'=pin->>'commit' OR item->>'target_deployment'=pin->>'deployment_id')
   THEN CONTINUE;END IF;
   history:=history||pg_catalog.jsonb_build_array(marker);
   UPDATE reality_internal.governed_worker_release_approvals_v1
    SET activation_dispatch=(activation_dispatch-'recovery_transport'::text)||pg_catalog.jsonb_build_object('recovery_transport_history',history)
    WHERE request_id=a.request_id AND activation_dispatch->'recovery_transport'=marker;
   IF NOT FOUND THEN CONTINUE;END IF;
  END IF;
  SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
         max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
   INTO tok,bypass FROM vault.decrypted_secrets WHERE name IN ('reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
  IF coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN CONTINUE;END IF;
  issued:=floor(extract(epoch FROM pg_catalog.clock_timestamp()))::bigint;
  signature:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',
   'RECOVER_REJECTED_DIAGNOSTIC_RELEASE',a.request_id::text,a.proposal_fingerprint,pin->>'commit',pin->>'deployment_id',issued::text),'UTF8'),
   pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
  marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','issued_at',issued,'target_commit',pin->>'commit','target_deployment',pin->>'deployment_id',
    'replay_authorized',false,'execution_authorized',false,'production_changed',false);
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker)
   WHERE request_id=a.request_id AND NOT(activation_dispatch ? 'recovery_transport');
  IF NOT FOUND THEN CONTINUE;END IF;
  BEGIN
   req:=net.http_post(url:='https://'||(pin->>'host')||'/api/reality/governed-worker-release-control-plane',
    body:=pg_catalog.jsonb_build_object('intent','RECOVER_REJECTED_DIAGNOSTIC_RELEASE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',signature),
    headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
      CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
    timeout_milliseconds:=65000);
   IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'RECOVERY_QUEUE_UNVERIFIED';END IF;
   marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',pg_catalog.clock_timestamp());
  EXCEPTION WHEN OTHERS THEN marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');END;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker)
   WHERE request_id=a.request_id;
  n:=n+1;
 END LOOP;
 -- Reconcile only a still-current exact prepared packet. The existing
 -- notifier owns the locked no-authentication proof and grant checks.
 FOR a IN SELECT r.request_id FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE r.state='PREPARED' AND r.expires_at>pg_catalog.clock_timestamp()
   AND r.claim_id IS NULL AND r.approval_receipt_sha256 IS NULL AND r.provider_alias_observed_at IS NULL
   AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND r.runtime_scope->>'diagnostic_only'='true'
   AND r.activation_dispatch->>'state'='QUEUED'
   AND NOT(r.activation_dispatch ? 'authenticated_at')
   AND NOT(r.activation_dispatch ? 'preauthentication_restart_history')
   AND r.activation_dispatch->>'queued_at' IS NOT NULL
   AND (r.activation_dispatch->>'queued_at')::timestamptz<pg_catalog.pg_postmaster_start_time()
  ORDER BY r.prepared_at LIMIT 10
 LOOP
  BEGIN
   IF reality_internal.notify_qualified_benchmark_activation_v1(a.request_id)->>'state'='QUEUED' THEN n:=n+1;END IF;
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'ACTIVATION_RESTART_RECONCILIATION_PENDING SQLSTATE=%',SQLSTATE;END;
 END LOOP;
 -- The existing watchdog is also the missed-preparation recovery boundary.
 -- Reuse the latest independently observed diagnostic release and its
 -- immutable receipt; the preparation adapter owns all exact grant checks.
 IF pg_catalog.to_regprocedure('reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid)') IS NOT NULL THEN
  FOR a IN SELECT r.request_id FROM reality_internal.governed_worker_release_approvals_v1 r
   WHERE r.state='CLAIMED_ONCE' AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
    AND r.runtime_scope->>'diagnostic_only'='true'
    -- A failed test-preparation worker can also have a new diagnostic incident.
    -- The preparation reader, not the prior capability type, qualifies it.
    AND r.provider_alias_observed_at IS NOT NULL
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
      WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.provider_alias_observed_at)
   ORDER BY r.provider_alias_observed_at DESC LIMIT 10
  LOOP
   BEGIN
    IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(a.request_id) IS NOT NULL THEN n:=n+1;END IF;
   EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'DIAGNOSTIC_REVIEW_PREPARATION_PENDING_DURABLE_EVIDENCE_RETAINED SQLSTATE=%',SQLSTATE;
   END;
  END LOOP;
 END IF;
 RETURN n;
END $recover_notify$;
REVOKE ALL ON FUNCTION reality_internal.notify_qualified_benchmark_recovery_v1() FROM PUBLIC,anon,authenticated,service_role;


-- Preparation-only continuation of a completed diagnostic on the existing
-- release ledger. The standing grant, signed run, current evidence and
-- exact original are independently checked. No new authority is created.
CREATE OR REPLACE FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $review_prepare_read$
DECLARE a record; w record; g jsonb; evidence jsonb; d jsonb; interruption jsonb; failed_retry jsonb;
BEGIN
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_request_id AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL
  AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND r.provider_alias_observed_at IS NOT NULL
  AND r.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND r.runtime_scope->>'target_deployment_id'~'^dpl_[A-Za-z0-9_-]{8,75}$'
  AND r.release_sha~'^[a-f0-9]{40}$' AND r.release_ref~'^[A-Za-z0-9][A-Za-z0-9/_-]{3,145}$'
  AND r.runtime_scope->>'owner_id'=r.owner_id::text AND r.runtime_scope->>'shift_id'=r.shift_id::text
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE x.shift_id=a.shift_id AND x.owner_id=a.owner_id AND x.state='ACTIVE'
  AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
  AND x.plan_fingerprint=a.runtime_scope->>'plan_fingerprint'
  AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL AND s.planned_start_at<=clock_timestamp() AND s.planned_end_at>clock_timestamp();
 IF NOT FOUND THEN RETURN NULL;END IF;
 g:=w.benchmark_activation_delegation_history->-1;
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
  'owner_id',a.owner_id,'shift_id',a.shift_id,'plan_fingerprint',w.plan_fingerprint,
  'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
  'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false),false)
  OR (g->>'expires_at')::timestamptz<=clock_timestamp()
  OR g->>'grant_receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((g-'grant_receipt_sha256')::text,'UTF8')),'hex')
  OR g->>'source_scope_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=a.runtime_scope->>'source_ref')
  OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 c
   WHERE c.request_id::text=g->>'consent_request_id' AND c.owner_id=a.owner_id AND c.shift_id=a.shift_id
    AND c.proposal_fingerprint=g->>'consent_proposal_fingerprint' AND a.prepared_at>=c.prepared_at)
  THEN RETURN NULL;END IF;

 -- A fresh interruption is a new exact preparation demand, not a completed investigation.
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true' THEN
  SELECT i.source_evidence->'interrupted_operation_receipt' INTO interruption
  FROM reality_internal.owner_shift_continuity_incidents_v1 i
  JOIN reality_internal.signed_worker_actual_runs_v1 run
   ON run.run_id::text=i.source_evidence->'interrupted_operation_receipt'->>'run_id'
   AND run.status='FAILED' AND run.finished_at IS NOT NULL
   AND run.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
   AND wake.owner_id=i.owner_id AND wake.shift_id=i.shift_id AND wake.release_claim_id=a.claim_id
   AND wake.running_release_sha=a.release_sha AND wake.release_receipt_sha256=run.interrupted_evidence_failure_v1->>'release_receipt_sha256'
  WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.incident_id::text=d->>'diagnostic_incident_id'
   AND i.phase='DETECTED' AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
   AND i.evidence_sha256=d->>'diagnostic_evidence_sha256'
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND i.source_evidence @> '{"blocker_code":"LEASE_EXPIRED_UNSETTLED","investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","provider_outcome_verified":false,"provider_nonexecution_verified":false,"replay_authorized":false,"execution_authorized":false,"installation_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb
   AND i.source_evidence->>'original_work_id'=d->>'original_work_id' AND i.source_evidence->>'source_ref'=d->>'source_ref'
   AND run.interrupted_evidence_failure_v1->>'release_claim_id'=a.claim_id::text
   AND run.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((run.interrupted_evidence_failure_v1-'receipt_sha256'::text)::text,'UTF8')),'hex');
  IF interruption IS NOT NULL AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
   WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
    AND p.capability_key=a.capability_key AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
    AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
    AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','INTERRUPTED_DIAGNOSTIC_SUCCESSOR',
    'interruption_receipt_sha256',interruption->>'receipt_sha256','grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
  RETURN NULL;
 END IF;
 -- A failed claimed investigation is neither a fresh interruption nor a
 -- successful review. Reuse the existing preparation transport with its
 -- own receipt and one-use marker, without resetting the attempt budget.
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
  'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
 AND pg_catalog.to_regprocedure('reality_internal.read_failed_qualifier_diagnostic_retry_v1(uuid)') IS NOT NULL THEN
  failed_retry:=reality_internal.read_failed_qualifier_diagnostic_retry_v1(a.claim_id);
  IF failed_retry->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.capability_key=a.capability_key AND p.request_id<>a.request_id AND p.prepared_at>a.prepared_at
     AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
     AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY',
    'retry_receipt_sha256',failed_retry->>'receipt_sha256',
    'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
 END IF;
 IF a.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN RETURN NULL;END IF;
 IF a.runtime_scope->>'diagnostic_review_continuation_v1'='true' THEN
  IF pg_catalog.to_regprocedure('reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text)') IS NULL THEN RETURN NULL;END IF;
  evidence:=reality_internal.read_qualified_diagnostic_test_scope_v1(a.shift_id,a.runtime_scope->>'original_work_id',NULL);
  d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
  IF NOT coalesce(d @> pg_catalog.jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY',
    'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref',
    'original_work_id',a.runtime_scope->>'original_work_id','diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
    'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256','continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
    'continuity_revision',a.runtime_scope->'continuity_revision','diagnostic_test_preparation_v1',true,
    'diagnostic_review_receipt_sha256',evidence->>'review_receipt_sha256'),false)
   OR evidence->>'status' IS DISTINCT FROM 'EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED'
   OR evidence->>'grant_receipt_sha256' IS DISTINCT FROM g->>'grant_receipt_sha256'
   OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.runtime_scope->>'diagnostic_test_preparation_v1'='true'
     AND p.runtime_scope->>'diagnostic_review_receipt_sha256'=evidence->>'review_receipt_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
   THEN RETURN NULL;END IF;
  RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
   'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
   'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
 END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
  a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
  a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint);
 IF evidence->>'evidence_kind' IS DISTINCT FROM 'QUALIFIER_ARCHITECTURE_DIAGNOSTIC'
  OR evidence->>'incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
  OR evidence->>'review_predecessor_receipt_sha256' IS DISTINCT FROM a.runtime_scope->>'diagnostic_evidence_sha256'
  OR coalesce(evidence->>'investigation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 i WHERE i.incident_id=(evidence->>'incident_id')::uuid)
  THEN RETURN NULL;END IF;
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF d->>'status' IS DISTINCT FROM 'EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY'
  OR d->>'owner_id' IS DISTINCT FROM a.owner_id::text OR d->>'shift_id' IS DISTINCT FROM a.shift_id::text
  OR d->>'original_work_id' IS DISTINCT FROM a.runtime_scope->>'original_work_id'
  OR d->>'source_ref' IS DISTINCT FROM a.runtime_scope->>'source_ref'
  OR d->>'diagnostic_incident_id' IS DISTINCT FROM evidence->>'incident_id'
  OR d->>'diagnostic_evidence_sha256' IS DISTINCT FROM evidence->>'review_predecessor_receipt_sha256'
  OR d->>'qualifier_receipt_sha256' IS DISTINCT FROM evidence->>'qualifier_receipt_sha256'
  OR d->>'continuity_head_sha256' IS DISTINCT FROM a.runtime_scope->>'continuity_head_sha256'
  OR d->>'continuity_revision' IS DISTINCT FROM a.runtime_scope->>'continuity_revision'
  OR NOT coalesce(d @> '{"diagnostic_only":true,"read_only":true,"execution_authorized":false,"installation_authorized":false,"replay_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb,false)
  THEN RETURN NULL;END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.capability_key=a.capability_key AND p.runtime_scope->>'original_work_id'=d->>'original_work_id'
   AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
   AND p.runtime_scope->>'diagnostic_review_continuation_v1'='true'
   AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
  THEN RETURN NULL;END IF;
 RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
  'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
  'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
END $review_prepare_read$;
REVOKE ALL ON FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(uuid) TO service_role;

-- The branch-managed preview is a discovery address for PREPARATION ONLY.
-- It can never receive the activation/alias-write transport. The controller
-- independently verifies its immutable deployment, CI and standing grant
-- before the existing exact-packet trigger initiates activation.
CREATE OR REPLACE FUNCTION reality_internal.notify_benchmark_diagnostic_review_preparation_v1(p_request_id uuid)
RETURNS bigint LANGUAGE plpgsql SET search_path='' AS $review_prepare_notify$
DECLARE a record; d jsonb; h text; tok text; bypass text; marker jsonb; history jsonb; hret record; b jsonb; stamp timestamptz:=clock_timestamp(); issued bigint; sig text; req bigint; marker_key text; history_key text; evidence_key text; domain text; preauth_timeout boolean:=false; returned jsonb; restart_receipt jsonb; restart_binding text;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=p_request_id FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL;END IF;
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
  OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at>stamp) THEN RETURN NULL;END IF;
 d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
 IF d IS NULL THEN RETURN NULL;END IF;
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_preparation_preview_host_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
 INTO h,tok,bypass FROM vault.decrypted_secrets WHERE name IN
  ('reality_final_loop_release_preparation_preview_host_v1','reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
 IF coalesce(h,'')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
  OR h=a.scheduled_alias OR coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN RETURN NULL;END IF;
 marker_key:=CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' ELSE 'review_preparation' END;
 evidence_key:=CASE marker_key WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
 history_key:=marker_key||'_history';
 marker:=a.activation_dispatch->marker_key;
 history:=coalesce(a.activation_dispatch->history_key,'[]'::jsonb);
 IF marker IS NOT NULL THEN
  -- A consumed receipt is never reused. A later, independently observed
  -- database restart may reconcile a distinct authenticated interruption
  -- within the existing history limit and the same preparation-only scope.
  -- A terminal authentication timeout may be reconciled before a fresh
  -- preparation-only delivery if the locked marker proves no committed auth.
  IF marker->>'state'<>'QUEUED' OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR (marker->>'queued_at')::timestamptz>stamp-interval '5 minutes'
   OR pg_catalog.jsonb_typeof(history)<>'array' OR pg_catalog.jsonb_array_length(history)>=2 THEN RETURN NULL;END IF;
  SELECT * INTO hret FROM net._http_response WHERE id=(marker->>'network_request_id')::bigint
   AND status_code IN (403,409,503) AND timed_out IS FALSE AND error_msg IS NULL
   AND created>=(marker->>'queued_at')::timestamptz AND created<=(marker->>'queued_at')::timestamptz+interval '2 minutes';
  IF NOT FOUND THEN
   -- A missing unlogged transport return after a restart is an observed
   -- continuity gap, not proof that the authenticated operation did not run.
   -- Preserve the qualified frontier and exact evidence for reconciliation.
   IF marker->>'authenticated_at' IS NOT NULL
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND marker->>'issued_at'~'^[0-9]{1,18}$'
    AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
    AND pg_catalog.pg_postmaster_start_time()>(marker->>'authenticated_at')::timestamptz
    AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
    AND NOT EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    AND NOT EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    AND NOT (marker ? 'restart_gap_observation') THEN
    returned:=pg_catalog.jsonb_build_object(
     'schema','reality-preparation-restart-gap-observation-v1',
     'status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
     'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
     'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
     'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
     'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
     'investigation_receipt_sha256',marker->>'investigation_receipt_sha256',
     'diagnostic_review_receipt_sha256',marker->>'diagnostic_review_receipt_sha256',
     'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
     'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
     'database_started_at',pg_catalog.pg_postmaster_start_time(),'observed_at',stamp,
     'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
     'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
     'replay_authorized',false,'original_job_completed',false,'production_changed',false);
    returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
    UPDATE reality_internal.governed_worker_release_approvals_v1
     SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker||pg_catalog.jsonb_build_object('restart_gap_observation',returned))
     WHERE request_id=a.request_id AND activation_dispatch->marker_key=marker;
   END IF;
   -- Only the exact frozen-test preparation lane can consume a restart
   -- observation. A new preparation is not a replay of the old worker or
   -- an assertion that its provider outcome is known. The existing insert
   -- trigger fences late controller writes to the newly authenticated target.
   restart_receipt:=marker->'restart_gap_observation';
   IF marker_key<>'review_preparation' OR d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
    OR restart_receipt IS NULL
    OR restart_receipt->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=restart_receipt->>'receipt_sha256' OR prior->>'restart_reconciliation_receipt_sha256'=restart_receipt->>'receipt_sha256')
    OR (marker ? 'restart_reconciliation_receipt_sha256' AND NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256' AND prior->'return_observation'->>'status'='FRESH_PREPARATION_ONLY_FENCED' AND prior->'return_observation'->>'restart_receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'))
    OR NOT coalesce(restart_receipt @> pg_catalog.jsonb_build_object(
      'schema','reality-preparation-restart-gap-observation-v1','status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
      'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
      'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
      'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
      'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
      'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
      'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256',
      'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
      'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
      'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
      'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
      'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
    OR restart_receipt->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((restart_receipt-'receipt_sha256')::text,'UTF8')),'hex')
    OR (restart_receipt->>'database_started_at')::timestamptz<=(marker->>'authenticated_at')::timestamptz
    OR (restart_receipt->>'database_started_at')::timestamptz>pg_catalog.pg_postmaster_start_time()
    OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
    OR EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    OR EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
      WHERE successor.request_id<>a.request_id AND successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
       AND successor.scheduled_alias=a.scheduled_alias AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
       AND successor.runtime_scope->>'source_ref'=d->>'source_ref'
       AND successor.runtime_scope->>'diagnostic_review_receipt_sha256'=d->>'diagnostic_review_receipt_sha256')
   THEN RETURN NULL;END IF;
   restart_binding:=restart_receipt->>'receipt_sha256';
   returned:=pg_catalog.jsonb_build_object('schema','reality-preparation-restart-reconciliation-v1',
    'restart_receipt_sha256',restart_binding,'status','FRESH_PREPARATION_ONLY_FENCED',
    'request_id',a.request_id,'reconciled_at',stamp,'successor_packet_observed_absent',true,
    'previous_signature_expired',true,'provider_outcome_verified',false,
    'preparation_only',true,'execution_authorized',false,'installation_authorized',false,
    'replay_authorized',false,'original_job_completed',false,'production_changed',false);
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
  ELSE
  -- A recovered preparation can only advance again on new restart evidence,
  -- not on a potentially reused transient HTTP identity.
  IF marker ? 'restart_reconciliation_receipt_sha256' THEN RETURN NULL;END IF;
  BEGIN b:=hret.content::jsonb; EXCEPTION WHEN invalid_text_representation THEN RETURN NULL;END;
  preauth_timeout:=coalesce(hret.status_code=503
   AND NOT (marker ? 'authenticated_at') AND NOT (marker ? 'target_commit') AND NOT (marker ? 'target_deployment')
   AND marker->>'issued_at'~'^[0-9]{1,18}$'
   AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
   AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
   AND b @> '{"status":"GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED","provider_failure":{"provider":"SUPABASE","operation":"reality_authenticate_benchmark_release_transport_v1","classification":"TIMEOUT","automatic_replay_permitted":false,"effect_reconciliation_required":true},"next_governed_action":"RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
     WHERE successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
      AND successor.scheduled_alias=a.scheduled_alias AND successor.request_id<>a.request_id
      AND successor.prepared_at>=(marker->>'queued_at')::timestamptz
      AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
      AND successor.runtime_scope->>'source_ref'=d->>'source_ref'),false);
  -- The row lock and expired signature fence delayed authentication.
  -- No effect is inferred and no execution is replayed.
  IF NOT preauth_timeout THEN
   IF marker->>'authenticated_at' IS NULL THEN RETURN NULL;END IF;
  IF NOT (
   (hret.status_code=409 AND coalesce(b @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
   OR (hret.status_code=403 AND marker_key='diagnostic_retry_preparation'
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND coalesce(b @> '{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
  ) THEN RETURN NULL;END IF;
  END IF;
  returned:=pg_catalog.jsonb_build_object('http_status',hret.status_code,'observed_at',hret.created,
    'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(hret.content,'UTF8')),'hex'),
    'qualification_status',b->>'qualification_status','release_switch_attempted',false,'execution_authorized',false);
  IF preauth_timeout THEN
   returned:=returned||pg_catalog.jsonb_build_object('schema','reality-preparation-authentication-timeout-reconciliation-v1',
    'request_id',a.request_id,'previous_network_request_id',(marker->>'network_request_id')::bigint,
    'previous_issued_at',(marker->>'issued_at')::bigint,'reconciled_at',stamp,
    'authentication_commit_observed_absent',true,'successor_packet_observed_absent',true,'previous_signature_expired',true,
    'preparation_only',true,'provider_outcome_verified',false,'replay_authorized',false,
    'original_job_completed',false,'production_changed',false);
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
  END IF;
  END IF; -- retained response or independently bound restart observation
  history:=history||pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('return_observation',returned));
 END IF;
 issued:=floor(extract(epoch FROM stamp))::bigint;
 sig:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|',domain,
  'PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR',a.request_id::text,a.proposal_fingerprint,a.release_ref,h,
  d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_evidence_sha256' END,restart_binding,issued::text),'UTF8'),pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
 marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','issued_at',issued,'controller_host',h,'release_ref',a.release_ref,
  evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','grant_receipt_sha256',d->>'grant_receipt_sha256',
  'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END;
 IF restart_binding IS NOT NULL THEN marker:=marker||pg_catalog.jsonb_build_object('restart_reconciliation_receipt_sha256',restart_binding);END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=coalesce(activation_dispatch,'{}'::jsonb)||pg_catalog.jsonb_build_object(marker_key,marker,history_key,history)
 WHERE request_id=a.request_id;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:=pg_catalog.jsonb_build_object('intent','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR','request_id',a.request_id,
    'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',sig),
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
    CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
   timeout_milliseconds:=65000);
  IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'REVIEW_PREPARATION_QUEUE_UNVERIFIED';END IF;
  marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',clock_timestamp());
 EXCEPTION WHEN OTHERS THEN marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');req:=NULL;END;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker)
 WHERE request_id=a.request_id;
 RETURN req;
END $review_prepare_notify$;
REVOKE ALL ON FUNCTION reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_authenticate_benchmark_release_transport_v1(p_request_id uuid,p_proposal_fingerprint text,p_intent text,p_issued_at bigint,p_signature text,p_target_commit text,p_target_deployment text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $authenticate_transport$
DECLARE a record; marker jsonb; is_recovery boolean; msg text; d jsonb; marker_key text; evidence_key text; domain text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RELEASE_TRANSPORT_SERVICE_ONLY';END IF;
 IF p_intent NOT IN ('SWITCH_EXACT_APPROVED_RELEASE','RECOVER_REJECTED_DIAGNOSTIC_RELEASE','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR')
  OR p_request_id IS NULL OR p_issued_at IS NULL OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
  OR coalesce(p_signature,'')!~'^[a-f0-9]{64}$' OR coalesce(p_target_commit,'')!~'^[a-f0-9]{40}$'
  OR coalesce(p_target_deployment,'')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;

 -- A preparation request is bound to the previously observed exact
 -- diagnostic and a fresh one-use signature. It cannot enter switch logic.
 IF p_intent='PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR' THEN
  SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
  WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint AND state='CLAIMED_ONCE' FOR UPDATE;
  IF NOT FOUND OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR a.release_sha=p_target_commit OR a.runtime_scope->>'target_deployment_id'=p_target_deployment
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
  marker_key:=CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' ELSE 'review_preparation' END;
 evidence_key:=CASE marker_key WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
  marker:=a.activation_dispatch->marker_key;
  IF d IS NULL OR marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
   OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text OR marker->>'release_ref' IS DISTINCT FROM a.release_ref
   OR coalesce(marker->>'controller_host','')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR marker->>'grant_receipt_sha256' IS DISTINCT FROM d->>'grant_receipt_sha256'
   OR (marker_key='review_preparation' AND marker ? 'restart_reconciliation_receipt_sha256' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'review_preparation_history','[]'::jsonb)) prior
    WHERE prior ? 'restart_gap_observation'
     AND (prior->>'target_commit'=p_target_commit OR prior->>'target_deployment'=p_target_deployment)))
   OR (marker_key='diagnostic_retry_preparation' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'diagnostic_retry_preparation_history','[]'::jsonb)) old
    WHERE old->'return_observation'->>'http_status'='403'
     AND (old->>'target_commit'=p_target_commit OR old->>'target_deployment'=p_target_deployment)))
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  msg:=pg_catalog.concat_ws('|',domain,p_intent,a.request_id::text,a.proposal_fingerprint,
   a.release_ref,marker->>'controller_host',d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_evidence_sha256' END,marker->>'restart_reconciliation_receipt_sha256',p_issued_at::text);
  IF abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',clock_timestamp(),'target_commit',p_target_commit,'target_deployment',p_target_deployment);
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker) WHERE request_id=a.request_id;
  RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
   'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',d->>'source_ref','original_work_id',d->>'original_work_id',
   'target_commit',p_target_commit,'target_deployment',p_target_deployment,'target_release_ref',a.release_ref,'intent',p_intent,
   evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','preparation_only',true,'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END;
 END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint
  AND claim_id IS NULL AND approval_receipt_sha256 IS NULL AND provider_alias_observed_at IS NULL
  AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' FOR UPDATE;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 is_recovery:=p_intent='RECOVER_REJECTED_DIAGNOSTIC_RELEASE';
 IF is_recovery THEN
  IF NOT reality_internal.benchmark_rejected_delivery_current_v1(a.request_id) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch->'recovery_transport';
 ELSE
  IF a.state<>'PREPARED' OR a.expires_at<=pg_catalog.clock_timestamp()
   OR p_target_commit<>a.release_sha OR p_target_deployment IS DISTINCT FROM a.runtime_scope->>'target_deployment_id'
   OR reality_internal.benchmark_activation_grant_current_v1(a.owner_id,a.shift_id,a.runtime_scope) IS NULL
  THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch;
 END IF;
 IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
  OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text
  OR marker->>'target_commit' IS DISTINCT FROM p_target_commit
  OR marker->>'target_deployment' IS DISTINCT FROM p_target_deployment
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 msg:=pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',p_intent,a.request_id::text,a.proposal_fingerprint,p_target_commit,p_target_deployment,p_issued_at::text);
 IF NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',pg_catalog.clock_timestamp());
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=CASE WHEN is_recovery
  THEN activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker) ELSE marker END
 WHERE request_id=a.request_id;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
  'target_commit',p_target_commit,'target_deployment',p_target_deployment,'intent',p_intent,'execution_authorized',false,'production_changed',false);
END $authenticate_transport$;
REVOKE ALL ON FUNCTION public.reality_authenticate_benchmark_release_transport_v1(uuid,text,text,bigint,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_authenticate_benchmark_release_transport_v1(uuid,text,text,bigint,text,text,text) TO service_role;

-- The previous delivery may be reconciled only on exact pre-effect rejection,
-- durable response digest and independent provider readback of the previous
-- alias. Never manufacture a successful alias observation or permit replay.
CREATE OR REPLACE FUNCTION public.reality_reconcile_rejected_benchmark_release_v1(p_request_id uuid,p_proposal_fingerprint text,p_observation jsonb,p_target_commit text,p_target_deployment text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $reconcile_rejection$
DECLARE a record; h record; evidence jsonb; receipt text; marker jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RELEASE_RECONCILIATION_SERVICE_ONLY';END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint FOR UPDATE;
 IF NOT FOUND OR NOT reality_internal.benchmark_rejected_delivery_current_v1(p_request_id)
 THEN RETURN pg_catalog.jsonb_build_object('status','REJECTED_RELEASE_RECONCILIATION_UNVERIFIED');END IF;
 marker:=a.activation_dispatch->'recovery_transport';
 IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker->>'target_commit' IS DISTINCT FROM p_target_commit
  OR marker->>'target_deployment' IS DISTINCT FROM p_target_deployment
  OR marker->>'authenticated_at' IS NULL OR (marker->>'authenticated_at')::timestamptz<pg_catalog.clock_timestamp()-interval '2 minutes'
  OR NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
  OR NOT coalesce(p_observation @> pg_catalog.jsonb_build_object('provider','VERCEL','independently_observed',true,'project_verified',true,'preview_only',true,
    'alias',a.scheduled_alias,'deployment_id',a.runtime_scope->>'rollback_previous_deployment_id',
    'resolved_release_sha',a.previous_release_sha,'resolved_branch',a.previous_release_ref),false)
  OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp())
 THEN RETURN pg_catalog.jsonb_build_object('status','REJECTED_RELEASE_RECONCILIATION_UNVERIFIED');END IF;
 SELECT * INTO h FROM net._http_response WHERE id=(a.activation_dispatch->>'network_request_id')::bigint
 AND status_code=403 AND timed_out=false AND error_msg IS NULL
 AND created=(a.activation_dispatch->'return_observation'->>'observed_at')::timestamptz
 AND 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(content,'UTF8')),'hex')=a.activation_dispatch->'return_observation'->>'response_sha256';
 IF NOT FOUND OR h.content::jsonb IS DISTINCT FROM '{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","production_changed":false,"original_job_completed":false,"owner_approval_granted_by_controller":false,"new_shift_started":false}'::jsonb
 THEN RETURN pg_catalog.jsonb_build_object('status','REJECTED_RELEASE_RECONCILIATION_UNVERIFIED');END IF;
 evidence:=pg_catalog.jsonb_build_object('schema','reality-pre-effect-release-rejection-reconciliation-v1','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'response_sha256',a.activation_dispatch->'return_observation'->>'response_sha256','qualification_receipt_sha256',a.activation_dispatch->'recovery_qualification'->>'receipt_sha256',
  'independent_alias_observation',p_observation,'credential_transport_authenticated',true,'old_request_replay_permitted',false,
  'old_release_effect_verified_absent',true,'original_job_completed',false,'execution_authorized',false,'production_changed',false,'observed_at',pg_catalog.clock_timestamp());
 receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET state='EXPIRED_UNAPPROVED',
  activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('state','RECONCILED_PRE_EFFECT_REJECTION','recovery_reconciliation',evidence||pg_catalog.jsonb_build_object('receipt_sha256',receipt))
 WHERE request_id=a.request_id;
 RETURN pg_catalog.jsonb_build_object('status','PRE_EFFECT_REJECTION_INDEPENDENTLY_RECONCILED','receipt_sha256',receipt,'old_request_replay_permitted',false,'fresh_qualification_required',true,'production_changed',false);
END $reconcile_rejection$;
REVOKE ALL ON FUNCTION public.reality_reconcile_rejected_benchmark_release_v1(uuid,text,jsonb,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_reconcile_rejected_benchmark_release_v1(uuid,text,jsonb,text,text) TO service_role;


-- Retrieve durable, exact release lineage. A historical delivery can remain
-- outcome-unknown while its operational fence is independently superseded.
-- Never infer that the old provider effect did not occur.
CREATE OR REPLACE FUNCTION reality_internal.read_diagnostic_activation_supersession_v1(
 p_prior_request_id uuid,p_expected_current_sha text DEFAULT NULL,p_expected_current_deployment text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $supersession$
DECLARE a record; proof jsonb; n integer;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 old
 WHERE old.request_id=p_prior_request_id AND old.state='CLAIMED_ONCE' AND old.claim_id IS NOT NULL
  AND old.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND old.provider_alias_observed_at IS NULL AND old.provider_alias_observed_deployment_id IS NULL
  AND old.expires_at<clock_timestamp()-interval '2 minutes'
  AND old.claimed_at IS NOT NULL AND old.claimed_at<old.expires_at
  AND old.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND old.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND old.runtime_scope->>'original_work_id'~'^work:[a-f0-9]{32}$'
  AND old.runtime_scope->>'diagnostic_evidence_sha256'~'^sha256:[a-f0-9]{64}$'
  AND old.runtime_scope->>'continuity_head_sha256'~'^sha256:[a-f0-9]{64}$'
  AND old.activation_dispatch->>'state'='QUEUED'
  AND old.activation_dispatch->>'request_id'=old.request_id::text
  AND old.activation_dispatch->>'proposal_fingerprint'=old.proposal_fingerprint
  AND old.activation_dispatch->>'release_sha'=old.release_sha
  AND old.activation_dispatch->>'network_request_id'~'^[1-9][0-9]{0,17}$'
  AND old.activation_dispatch->>'authenticated_at' IS NOT NULL
  AND (old.activation_dispatch->>'authenticated_at')::timestamptz<=old.claimed_at
  AND NOT coalesce(old.activation_authority ? 'rollback_claim_id',false)
  AND NOT EXISTS(SELECT 1 FROM net.http_request_queue h WHERE h.id::text=old.activation_dispatch->>'network_request_id')
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.release_claim_id=old.claim_id);
 IF NOT FOUND THEN RETURN NULL;END IF;
 WITH RECURSIVE witnessed AS MATERIALIZED (
  SELECT b.request_id,b.release_sha,b.release_ref,b.previous_release_sha,b.previous_release_ref,
   b.runtime_scope->>'target_deployment_id' AS deployment,
   b.runtime_scope->>'rollback_previous_deployment_id' AS previous_deployment,
   b.provider_alias_observed_at,b.prepared_at,b.claimed_at,b.claim_id,
   w.worker_run_id,w.release_receipt_sha256,r.finished_at,
   ev.event_id,ev.source_receipt_sha256
  FROM reality_internal.governed_worker_release_approvals_v1 b
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.release_claim_id=b.claim_id
   AND w.owner_id=b.owner_id AND w.shift_id=b.shift_id AND w.running_release_sha=b.release_sha
   AND w.running_release_ref=b.release_ref AND w.operating_lane='NORMAL_SIGNED_SHIFT'
   AND b.capability_key=ANY(w.registered_capabilities)
   AND w.release_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    pg_catalog.concat_ws('|',w.worker_run_id::text,w.owner_id::text,w.shift_id::text,w.running_release_sha,
     w.running_release_ref,w.release_claim_id::text,pg_catalog.array_to_string(w.registered_capabilities,',')),'UTF8')),'hex')
  JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=w.worker_run_id
   AND r.status='COMPLETED' AND r.started_at>=b.provider_alias_observed_at AND r.finished_at>=w.recorded_at
  JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.governed_wake_worker_run_id=w.worker_run_id
   AND ev.release_continuation_claim_id=b.claim_id AND ev.owner_id=b.owner_id AND ev.shift_id=b.shift_id
   AND ev.original_work_id=b.runtime_scope->>'original_work_id' AND ev.source_ref=b.runtime_scope->>'source_ref'
   AND ev.continuity_head_sha256=b.runtime_scope->>'continuity_head_sha256'
   AND ev.continuity_revision::text=b.runtime_scope->>'continuity_revision' AND ev.state='SHADOW_OBSERVED'
   AND ev.source_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND ((ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND r.worker_stage='DIAGNOSTIC_INVESTIGATION_RESPONSE_PUBLICATION')
     OR (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND r.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION')
     OR (ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND r.worker_stage='DIAGNOSTIC_TEST_PREPARATION_RESPONSE_PUBLICATION'))
  WHERE b.owner_id=a.owner_id AND b.shift_id=a.shift_id AND b.scheduled_alias=a.scheduled_alias
   AND b.capability_key=a.capability_key AND b.state='CLAIMED_ONCE' AND b.release_sha<>a.release_sha
   AND b.runtime_scope->>'target_deployment_id'<>a.runtime_scope->>'target_deployment_id'
   AND b.prepared_at>a.claimed_at AND b.provider_alias_observed_at>=b.claimed_at
   AND b.provider_alias_observed_deployment_id=b.runtime_scope->>'target_deployment_id'
   AND b.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","runtime_same_shift_verified":true,"independent_qualification_branch_verified":true,"independent_gateway_ci_verified":true,"independent_diagnostic_ci_verified":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND b.runtime_scope->>'original_work_id'=a.runtime_scope->>'original_work_id'
   AND b.runtime_scope->>'source_ref'=a.runtime_scope->>'source_ref'
   AND b.runtime_scope->>'diagnostic_evidence_sha256'=a.runtime_scope->>'diagnostic_evidence_sha256'
   AND b.runtime_scope->>'diagnostic_incident_id'=a.runtime_scope->>'diagnostic_incident_id'
   AND b.runtime_scope->>'continuity_root_id'=a.runtime_scope->>'continuity_root_id'
   AND b.runtime_scope->>'continuity_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
   AND b.runtime_scope->>'continuity_revision'=a.runtime_scope->>'continuity_revision'
   AND b.runtime_scope->>'plan_fingerprint'=a.runtime_scope->>'plan_fingerprint'
   AND b.independent_ci_run_id>0 AND b.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.provider_release_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.runtime_scope->>'provider_release_proof_sha256'=b.provider_release_proof_sha256
   AND b.runtime_scope->>'independent_isolation_proof_sha256'=b.independent_isolation_proof_sha256
   AND b.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND NOT coalesce(b.activation_authority ? 'rollback_claim_id',false)
 ), chain AS (
  SELECT w.*,ARRAY[w.request_id] AS visited,
   pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('request_id',w.request_id,'claim_id',w.claim_id,
    'release_sha',w.release_sha,'deployment',w.deployment,'alias_observed_at',w.provider_alias_observed_at,
    'worker_run_id',w.worker_run_id,'worker_receipt_sha256',w.release_receipt_sha256,
    'completed_at',w.finished_at,'event_id',w.event_id,'event_receipt_sha256',w.source_receipt_sha256)) AS lineage
  FROM witnessed w
  WHERE w.previous_release_sha=a.previous_release_sha AND w.previous_release_ref=a.previous_release_ref
   AND w.previous_deployment=a.runtime_scope->>'rollback_previous_deployment_id'
  UNION ALL
  SELECT w.*,c.visited||w.request_id,c.lineage||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
   'request_id',w.request_id,'claim_id',w.claim_id,'release_sha',w.release_sha,'deployment',w.deployment,
   'alias_observed_at',w.provider_alias_observed_at,'worker_run_id',w.worker_run_id,
   'worker_receipt_sha256',w.release_receipt_sha256,'completed_at',w.finished_at,
   'event_id',w.event_id,'event_receipt_sha256',w.source_receipt_sha256))
  FROM chain c JOIN witnessed w ON w.previous_release_sha=c.release_sha AND w.previous_release_ref=c.release_ref
   AND w.previous_deployment=c.deployment AND w.prepared_at>=c.provider_alias_observed_at
   AND w.provider_alias_observed_at>c.provider_alias_observed_at
  WHERE NOT w.request_id=ANY(c.visited) AND pg_catalog.cardinality(c.visited)<32
 ), exact_current AS (
  SELECT c.* FROM chain c
  WHERE c.provider_alias_observed_at>a.expires_at+interval '2 minutes'
   AND c.finished_at>=c.provider_alias_observed_at
   AND (p_expected_current_sha IS NULL OR c.release_sha=p_expected_current_sha)
   AND (p_expected_current_deployment IS NULL OR c.deployment=p_expected_current_deployment)
   -- An exact historical anchor may be re-read after its successor activates.
   -- Null arguments retain latest-completed semantics for new historical receipts.
   AND ((p_expected_current_sha IS NOT NULL AND p_expected_current_deployment IS NOT NULL)
    OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>c.provider_alias_observed_at))
 )
 SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'schema','reality-diagnostic-operational-supersession-v1',
  'status','HISTORICAL_OUTCOME_UNKNOWN_CURRENT_RELEASE_CHAIN_VERIFIED',
  'prior_request_id',a.request_id,'prior_claim_id',a.claim_id,'prior_release_sha',a.release_sha,
  'prior_network_request_id',a.activation_dispatch->>'network_request_id','prior_expired_at',a.expires_at,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
  'source_ref',a.runtime_scope->>'source_ref','diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'current_release_sha',c.release_sha,'current_deployment',c.deployment,'release_lineage',c.lineage,
  'historical_outcome_verified',false,'prior_effect_absence_verified',false,'historical_record_preserved',true,
  'replay_authorized',false,'new_authority_granted',false,'execution_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false))->0
 INTO n,proof FROM exact_current c;
 IF n<>1 THEN RETURN NULL;END IF;
 RETURN proof||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(
  pg_catalog.sha256(pg_catalog.convert_to(proof::text,'UTF8')),'hex'));
END $supersession$;
REVOKE ALL ON FUNCTION reality_internal.read_diagnostic_activation_supersession_v1(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;

-- Past is immutable evidence. Present is independently observed activation.
-- Future worker completion is a separate proof obligation, never a precondition
-- for the first eligible wake. No new grant or settlement is derived here.
CREATE OR REPLACE FUNCTION reality_internal.read_diagnostic_activation_present_eligibility_v1(
 p_prior_request_id uuid,p_expected_current_sha text DEFAULT NULL,p_expected_current_deployment text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $present_eligibility$
DECLARE a record; h jsonb; anchored jsonb; result jsonb; n integer;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 old
 WHERE old.request_id=p_prior_request_id;
 IF NOT FOUND THEN RETURN NULL;END IF;
 h:=a.activation_dispatch->'operational_supersession';
 IF h IS NULL THEN
  h:=reality_internal.read_diagnostic_activation_supersession_v1(p_prior_request_id,NULL,NULL);
 END IF;
 IF NOT coalesce(h @> pg_catalog.jsonb_build_object(
  'schema','reality-diagnostic-operational-supersession-v1',
  'status','HISTORICAL_OUTCOME_UNKNOWN_CURRENT_RELEASE_CHAIN_VERIFIED',
  'prior_request_id',a.request_id,'prior_claim_id',a.claim_id,'prior_release_sha',a.release_sha,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
  'source_ref',a.runtime_scope->>'source_ref','diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'historical_outcome_verified',false,'prior_effect_absence_verified',false,'historical_record_preserved',true,
  'replay_authorized',false,'new_authority_granted',false,'execution_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false),false)
 OR h->>'current_release_sha' IS NULL OR h->>'current_deployment' IS NULL
 OR h->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to((h-'receipt_sha256'::text)::text,'UTF8')),'hex')
 THEN RETURN NULL;END IF;
 anchored:=reality_internal.read_diagnostic_activation_supersession_v1(a.request_id,h->>'current_release_sha',h->>'current_deployment');
 IF anchored IS DISTINCT FROM h THEN RETURN NULL;END IF;
 -- Extend only the exact independently observed release chain, not a model
 -- guess, pending packet, transport success, or unobserved alias.
 WITH RECURSIVE qualified AS MATERIALIZED (
  SELECT b.request_id,b.claim_id,b.release_sha,b.release_ref,b.previous_release_sha,b.previous_release_ref,
   b.runtime_scope->>'target_deployment_id' deployment,b.runtime_scope->>'rollback_previous_deployment_id' previous_deployment,
   b.prepared_at,b.claimed_at,b.provider_alias_observed_at,b.runtime_scope,b.activation_dispatch
  FROM reality_internal.governed_worker_release_approvals_v1 b
  WHERE b.owner_id=a.owner_id AND b.shift_id=a.shift_id AND b.scheduled_alias=a.scheduled_alias
   AND b.capability_key=a.capability_key AND b.state='CLAIMED_ONCE' AND b.claim_id IS NOT NULL
   AND b.claimed_at>=b.prepared_at AND b.provider_alias_observed_at>=b.claimed_at
   AND b.provider_alias_observed_deployment_id=b.runtime_scope->>'target_deployment_id'
   AND b.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","runtime_same_shift_verified":true,"independent_qualification_branch_verified":true,"independent_gateway_ci_verified":true,"independent_diagnostic_ci_verified":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND b.runtime_scope->>'original_work_id'=a.runtime_scope->>'original_work_id'
   AND b.runtime_scope->>'source_ref'=a.runtime_scope->>'source_ref'
   AND b.runtime_scope->>'continuity_root_id'=a.runtime_scope->>'continuity_root_id'
   AND b.runtime_scope->>'continuity_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
   AND b.runtime_scope->>'continuity_revision'=a.runtime_scope->>'continuity_revision'
   AND b.runtime_scope->>'plan_fingerprint'=a.runtime_scope->>'plan_fingerprint'
   AND b.independent_ci_run_id>0
   AND b.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.provider_release_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.runtime_scope->>'provider_release_proof_sha256'=b.provider_release_proof_sha256
   AND b.runtime_scope->>'independent_isolation_proof_sha256'=b.independent_isolation_proof_sha256
   AND NOT coalesce(b.activation_authority ? 'rollback_claim_id',false)
 ), chain AS (
  SELECT q.*,ARRAY[q.request_id] visited FROM qualified q
   WHERE q.release_sha=h->>'current_release_sha' AND q.deployment=h->>'current_deployment'
   AND q.request_id::text=h->'release_lineage'->-1->>'request_id'
  UNION ALL
  SELECT q.*,c.visited||q.request_id FROM chain c JOIN qualified q
   ON q.previous_release_sha=c.release_sha AND q.previous_release_ref=c.release_ref
   AND q.previous_deployment=c.deployment AND q.prepared_at>=c.provider_alias_observed_at
   AND q.provider_alias_observed_at>c.provider_alias_observed_at
   AND (
    (q.runtime_scope->>'diagnostic_incident_id'=c.runtime_scope->>'diagnostic_incident_id'
     AND q.runtime_scope->>'diagnostic_evidence_sha256'=c.runtime_scope->>'diagnostic_evidence_sha256')
    OR EXISTS(
     SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
     JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id::text=i.source_evidence->'interrupted_operation_receipt'->>'run_id'
      AND r.status='FAILED' AND r.finished_at IS NOT NULL
      AND r.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
     JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
      AND w.owner_id=i.owner_id AND w.shift_id=i.shift_id AND w.release_claim_id=c.claim_id
      AND w.running_release_sha=c.release_sha AND w.release_receipt_sha256=r.interrupted_evidence_failure_v1->>'release_receipt_sha256'
     WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
      AND i.incident_id::text=q.runtime_scope->>'diagnostic_incident_id'
      AND i.evidence_sha256=q.runtime_scope->>'diagnostic_evidence_sha256'
      AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
      AND i.source_evidence @> '{"blocker_code":"LEASE_EXPIRED_UNSETTLED","investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","replay_authorized":false,"execution_authorized":false}'::jsonb
      AND r.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((r.interrupted_evidence_failure_v1-'receipt_sha256'::text)::text,'UTF8')),'hex')
      AND r.interrupted_evidence_failure_v1->>'release_claim_id'=c.claim_id::text
      AND i.source_evidence->>'original_work_id'=q.runtime_scope->>'original_work_id'
      AND i.source_evidence->>'source_ref'=q.runtime_scope->>'source_ref'
      AND c.activation_dispatch->'interruption_preparation' @> pg_catalog.jsonb_build_object(
       'state','QUEUED','preparation_kind','INTERRUPTED_DIAGNOSTIC_SUCCESSOR','target_commit',q.release_sha,
       'target_deployment',q.deployment,'diagnostic_incident_id',i.incident_id,'diagnostic_evidence_sha256',i.evidence_sha256,
       'interruption_receipt_sha256',r.interrupted_evidence_failure_v1->>'receipt_sha256','execution_authorized',false,'production_changed',false)
      AND c.activation_dispatch->'interruption_preparation'->>'authenticated_at' IS NOT NULL
      AND (c.activation_dispatch->'interruption_preparation'->>'authenticated_at')::timestamptz<=q.prepared_at
    ))
  WHERE NOT q.request_id=ANY(c.visited) AND pg_catalog.cardinality(c.visited)<32
 )
 SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'schema','reality-diagnostic-present-eligibility-v1','status','PAST_PROOF_PRESENT_ACTIVATION_VERIFIED',
  'historical_receipt_sha256',h->>'receipt_sha256','prior_request_id',a.request_id,
  'current_request_id',c.request_id,'current_release_sha',c.release_sha,'current_deployment',c.deployment,
  'current_alias_observed_at',c.provider_alias_observed_at,'observed_release_chain',c.visited,
  'future_completion_required_for_settlement',true,'worker_completion_verified_by_this_receipt',false,
  'historical_outcome_verified',false,'replay_authorized',false,'new_authority_granted',false,
  'execution_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false))->0
 INTO n,result FROM chain c
 WHERE (p_expected_current_sha IS NULL OR c.release_sha=p_expected_current_sha)
  AND (p_expected_current_deployment IS NULL OR c.deployment=p_expected_current_deployment)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>c.provider_alias_observed_at);
 IF n<>1 THEN RETURN NULL;END IF;
 RETURN result||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(
  pg_catalog.sha256(pg_catalog.convert_to(result::text,'UTF8')),'hex'));
END $present_eligibility$;
REVOKE ALL ON FUNCTION reality_internal.read_diagnostic_activation_present_eligibility_v1(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;


-- Preserve the first durable supersession receipt without changing the old
-- delivery state or asserting that its effect never happened. The gate still
-- checks the live durable lineage on every new release.
CREATE OR REPLACE FUNCTION reality_internal.record_diagnostic_activation_supersessions_v1(p_shift_id uuid DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $record_supersession$
DECLARE a record; proof jsonb; n integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'SUPERSESSION_OBSERVER_POSTGRES_REQUIRED';END IF;
 FOR a IN SELECT r.request_id FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE (p_shift_id IS NULL OR r.shift_id=p_shift_id) AND r.state='CLAIMED_ONCE'
   AND r.provider_alias_observed_at IS NULL AND r.activation_dispatch->>'state'='QUEUED'
   AND NOT coalesce(r.activation_dispatch ? 'operational_supersession',false)
  ORDER BY r.prepared_at LIMIT 50 FOR UPDATE SKIP LOCKED
 LOOP
  proof:=reality_internal.read_diagnostic_activation_supersession_v1(a.request_id,NULL,NULL);
  IF proof IS NULL THEN CONTINUE;END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||
   pg_catalog.jsonb_build_object('operational_supersession',proof)
  WHERE request_id=a.request_id AND NOT coalesce(activation_dispatch ? 'operational_supersession',false);
  IF FOUND THEN n:=n+1;END IF;
 END LOOP;
 RETURN n;
END $record_supersession$;
REVOKE ALL ON FUNCTION reality_internal.record_diagnostic_activation_supersessions_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.notify_qualified_benchmark_activation_v1(p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $event$
DECLARE a record; w record; g jsonb; h text; tok text; bypass text; req bigint; stamp timestamptz:=pg_catalog.clock_timestamp(); marker jsonb; issued bigint; signature text; failed_retry_current boolean:=false; prior_marker jsonb; restart_evidence jsonb; restart_digest text; activation_history jsonb:='[]'::jsonb;
BEGIN
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND state='PREPARED' AND expires_at>stamp
 AND approval_receipt_sha256 IS NULL AND claim_id IS NULL AND provider_alias_observed_at IS NULL
 AND (activation_dispatch IS NULL OR (activation_dispatch->>'state'='QUEUED' AND NOT(activation_dispatch ? 'authenticated_at') AND NOT(activation_dispatch ? 'return_observation') AND NOT(activation_dispatch ? 'preauthentication_restart_history')))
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
 prior_marker:=a.activation_dispatch;
 -- An unlogged transport can disappear on a database restart. Under the
 -- same locked packet, prove authentication never committed, the old
 -- signature expired, and the queue/response are absent. This is a fresh
 -- transport for the unchanged qualified packet, not an effect replay.
 IF prior_marker IS NOT NULL THEN
  IF NOT coalesce(prior_marker @> pg_catalog.jsonb_build_object('state','QUEUED','request_id',a.request_id,
    'proposal_fingerprint',a.proposal_fingerprint,'release_sha',a.release_sha,'target_commit',a.release_sha,
    'target_deployment',a.runtime_scope->>'target_deployment_id','production_changed',false,
    'activation_proven',false,'worker_dispatched_proven',false),false)
   OR coalesce(prior_marker->>'issued_at','') !~ '^[0-9]{1,18}$'
   OR coalesce(prior_marker->>'network_request_id','') !~ '^[1-9][0-9]{0,17}$'
   OR prior_marker->>'queued_at' IS NULL
   OR extract(epoch FROM stamp)<=(prior_marker->>'issued_at')::bigint+120
   OR pg_catalog.pg_postmaster_start_time()<=(prior_marker->>'queued_at')::timestamptz
   OR EXISTS(SELECT 1 FROM net.http_request_queue x WHERE x.id=(prior_marker->>'network_request_id')::bigint)
   OR EXISTS(SELECT 1 FROM net._http_response x WHERE x.id=(prior_marker->>'network_request_id')::bigint AND x.created>=(prior_marker->>'queued_at')::timestamptz)
  THEN RETURN pg_catalog.jsonb_build_object('state','NO_CURRENT_UNDISPATCHED_QUALIFIED_PACKET');END IF;
 END IF;
 -- Serialise competing release events for the same stable alias. A prior
 -- unresolved provider delivery must be reconciled, not overtaken.
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
 OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 prior
  WHERE prior.scheduled_alias=a.scheduled_alias AND prior.request_id<>a.request_id
   AND prior.activation_dispatch->>'state' IN ('CLAIMED_FOR_QUEUE','QUEUED','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY')
   AND prior.provider_alias_observed_at IS NULL
   AND reality_internal.read_diagnostic_activation_present_eligibility_v1(prior.request_id,a.previous_release_sha,a.runtime_scope->>'rollback_previous_deployment_id') IS NULL
   -- A terminal, earlier diagnostic request with a later independently
   -- observed same-original alias is no longer the current alias fence.
   -- Never rewrite its historical outcome or permit replay.
   AND NOT (prior.state='CLAIMED_ONCE' AND prior.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
    AND prior.runtime_scope->>'diagnostic_only'='true'
    AND EXISTS(SELECT 1 FROM net._http_response hret
     JOIN reality_internal.governed_worker_release_approvals_v1 observed
      ON observed.scheduled_alias=prior.scheduled_alias AND observed.owner_id=prior.owner_id AND observed.shift_id=prior.shift_id
       AND observed.capability_key=prior.capability_key AND observed.state='CLAIMED_ONCE'
       AND observed.runtime_scope->>'diagnostic_only'='true'
       AND observed.runtime_scope->>'original_work_id'=prior.runtime_scope->>'original_work_id'
       AND observed.runtime_scope->>'source_ref'=prior.runtime_scope->>'source_ref'
       AND observed.runtime_scope->>'diagnostic_evidence_sha256'=prior.runtime_scope->>'diagnostic_evidence_sha256'
       AND observed.provider_alias_observed_at>hret.created AND observed.prepared_at>hret.created
       AND observed.provider_alias_observed_at>=observed.claimed_at
       AND observed.provider_alias_observed_deployment_id=observed.runtime_scope->>'target_deployment_id'
       AND observed.release_sha=a.previous_release_sha AND observed.release_ref=a.previous_release_ref
       AND observed.runtime_scope->>'target_deployment_id'=a.runtime_scope->>'rollback_previous_deployment_id'
     WHERE hret.id::text=prior.activation_dispatch->>'network_request_id' AND hret.status_code=503
      AND hret.timed_out IS FALSE AND hret.error_msg IS NULL
      AND CASE WHEN hret.content IS JSON THEN hret.content::jsonb->>'status'='GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED' ELSE false END)))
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
 IF a.runtime_scope->>'diagnostic_review_continuation_v1'='true'
  AND a.runtime_scope->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
  AND a.runtime_scope->>'diagnostic_review_receipt_sha256' IS NULL
  AND pg_catalog.to_regprocedure('reality_internal.read_failed_qualifier_diagnostic_retry_v1(uuid)') IS NOT NULL THEN
  SELECT EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
   WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id
    AND i.incident_id::text=a.runtime_scope->>'diagnostic_incident_id'
    AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256' AND i.phase='BLOCKED_NEEDS_EVIDENCE'
    AND EXISTS(
   SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 prior
   CROSS JOIN LATERAL (SELECT reality_internal.read_failed_qualifier_diagnostic_retry_v1(prior.claim_id) AS proof) p
   WHERE prior.owner_id=a.owner_id AND prior.shift_id=a.shift_id AND prior.scheduled_alias=a.scheduled_alias
    AND prior.state='CLAIMED_ONCE' AND prior.capability_key=a.capability_key
    AND prior.release_sha=a.previous_release_sha AND prior.release_ref=a.previous_release_ref
    AND prior.provider_alias_observed_at IS NOT NULL
    AND prior.provider_alias_observed_deployment_id=a.runtime_scope->>'rollback_previous_deployment_id'
    AND prior.release_sha<>a.release_sha AND prior.runtime_scope->>'target_deployment_id'<>a.runtime_scope->>'target_deployment_id'
    AND p.proof->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
    AND p.proof->>'diagnostic_incident_id'=i.incident_id::text
    AND p.proof->>'diagnostic_evidence_sha256'=i.evidence_sha256
    AND p.proof->>'original_work_id'=a.runtime_scope->>'original_work_id'
    AND p.proof->>'source_ref'=a.runtime_scope->>'source_ref'
    AND p.proof->>'continuity_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
    AND p.proof->>'continuity_revision'=a.runtime_scope->>'continuity_revision'
    AND p.proof @> '{"diagnostic_only":true,"execution_authorized":false,"replay_authorized":false,"new_attempt_authorized":false,"production_changed":false}'::jsonb
    AND prior.activation_dispatch->'diagnostic_retry_preparation' @> pg_catalog.jsonb_build_object(
     'state','QUEUED','preparation_kind','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY','target_commit',a.release_sha,
     'target_deployment',a.runtime_scope->>'target_deployment_id','diagnostic_incident_id',i.incident_id,
     'diagnostic_evidence_sha256',i.evidence_sha256,'retry_receipt_sha256',p.proof->>'receipt_sha256',
     'grant_receipt_sha256',g->>'grant_receipt_sha256','execution_authorized',false,'production_changed',false)
    AND (prior.activation_dispatch->'diagnostic_retry_preparation'->>'authenticated_at')::timestamptz<=a.prepared_at
    AND a.prepared_at>(p.proof->'last_investigation_failure'->>'failed_at')::timestamptz
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=prior.scheduled_alias AND newer.provider_alias_observed_at>prior.provider_alias_observed_at)
  )) INTO failed_retry_current;
 END IF;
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
 AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256'
 AND (i.phase='DETECTED' OR (i.phase='BLOCKED_NEEDS_EVIDENCE' AND failed_retry_current) OR (i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  AND a.runtime_scope->>'diagnostic_review_continuation_v1'='true'
  AND reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
   a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
   a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint)->>'evidence_kind'='QUALIFIER_ARCHITECTURE_DIAGNOSTIC')))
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
 IF prior_marker IS NOT NULL THEN
  -- Retain the existing verifier's source qualification and the exact
  -- standing grant; do not label a provider outcome verified.
  IF prior_marker->>'grant_id' IS DISTINCT FROM g->>'grant_id' THEN
   RETURN pg_catalog.jsonb_build_object('state','ACTIVATION_RESTART_GRANT_MISMATCH');END IF;
  restart_evidence:=pg_catalog.jsonb_build_object('schema','reality-activation-preauthentication-restart-v1',
   'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
   'source_ref',a.runtime_scope->>'source_ref','continuity_root_id',a.runtime_scope->>'continuity_root_id',
   'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
   'request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'release_sha',a.release_sha,
   'target_deployment',a.runtime_scope->>'target_deployment_id','grant_receipt_sha256',g->>'grant_receipt_sha256',
   'network_request_id',prior_marker->>'network_request_id','prior_issued_at',prior_marker->>'issued_at',
   'queued_at',prior_marker->>'queued_at','database_started_at',pg_catalog.pg_postmaster_start_time(),
   'observed_at',stamp,'authentication_commit_observed_absent',true,'previous_signature_expired',true,
   'activation_proven',false,'provider_outcome_verified',false,'investigation_only',true,
   'root_cause_verified',false,'replay_authorized',false,'execution_authorized',false,
   'installation_authorized',false,'production_changed',false,'original_job_completed',false,
   'next_governed_action','FRESH_EXACT_ACTIVATION_TRANSPORT');
  restart_digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(restart_evidence::text,'UTF8')),'hex');
  INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,kind,evidence_key,error_summary,evidence_sha256,source_evidence)
   VALUES(a.owner_id,a.shift_id,'ELIGIBLE_WORK_NO_DISPATCH',pg_catalog.substr(restart_digest,8),
    'Activation transport interrupted before authentication; exact packet preserved and fresh transport qualified without replay.',restart_digest,restart_evidence)
   ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING;
  activation_history:=pg_catalog.jsonb_build_array(prior_marker||pg_catalog.jsonb_build_object('restart_observation',
   restart_evidence||pg_catalog.jsonb_build_object('receipt_sha256',restart_digest)));
 END IF;
 issued:=floor(extract(epoch FROM pg_catalog.clock_timestamp()))::bigint;
 signature:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',
  'SWITCH_EXACT_APPROVED_RELEASE',a.request_id::text,a.proposal_fingerprint,a.release_sha,a.runtime_scope->>'target_deployment_id',issued::text),'UTF8'),
  pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
 marker:=pg_catalog.jsonb_build_object('issued_at',issued,'target_commit',a.release_sha,'target_deployment',a.runtime_scope->>'target_deployment_id','state','CLAIMED_FOR_QUEUE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
 'grant_id',g->>'grant_id','release_sha',a.release_sha,'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
 'claimed_at',stamp,'production_changed',false,'activation_proven',false,'worker_dispatched_proven',false);
 IF prior_marker IS NOT NULL THEN marker:=marker||pg_catalog.jsonb_build_object('preauthentication_restart_history',activation_history,'preauthentication_restart_receipt_sha256',restart_digest);END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=marker WHERE request_id=a.request_id AND state='PREPARED' AND activation_dispatch IS NOT DISTINCT FROM prior_marker;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('state','ACTIVATION_TRANSPORT_ALREADY_CLAIMED');END IF;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:=pg_catalog.jsonb_build_object('intent','SWITCH_EXACT_APPROVED_RELEASE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',signature),
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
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
DECLARE req uuid; predecessor record; current_marker jsonb;
BEGIN
 IF TG_TABLE_NAME='governed_worker_release_approvals_v1' THEN
  -- A previously authenticated controller can return late after a database
  -- restart. Serialize exact reviewed preparation against the same locked
  -- predecessor used by the notifier; do not allow an old or unrelated
  -- target to create a successor packet or cause an activation wake.
  IF NEW.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN
   FOR predecessor IN SELECT a.* FROM reality_internal.governed_worker_release_approvals_v1 a
    WHERE a.request_id<>NEW.request_id AND a.owner_id=NEW.owner_id AND a.shift_id=NEW.shift_id
     AND a.scheduled_alias=NEW.scheduled_alias AND a.state='CLAIMED_ONCE'
     AND a.runtime_scope->>'original_work_id'=NEW.runtime_scope->>'original_work_id'
     AND a.runtime_scope->>'source_ref'=NEW.runtime_scope->>'source_ref'
     AND a.activation_dispatch->'review_preparation'->>'diagnostic_review_receipt_sha256'=NEW.runtime_scope->>'diagnostic_review_receipt_sha256'
     AND (a.activation_dispatch->'review_preparation' ? 'restart_gap_observation'
       OR a.activation_dispatch->'review_preparation' ? 'restart_reconciliation_receipt_sha256')
    FOR UPDATE OF a
   LOOP
    current_marker:=predecessor.activation_dispatch->'review_preparation';
    IF coalesce(current_marker->>'restart_reconciliation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
     OR current_marker->>'state' IS DISTINCT FROM 'QUEUED'
     OR current_marker->>'authenticated_at' IS NULL
     OR current_marker->>'target_commit' IS DISTINCT FROM NEW.release_sha
     OR current_marker->>'target_deployment' IS DISTINCT FROM NEW.runtime_scope->>'target_deployment_id'
     OR predecessor.release_sha IS DISTINCT FROM NEW.previous_release_sha
     OR predecessor.release_ref IS DISTINCT FROM NEW.previous_release_ref
     OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(predecessor.activation_dispatch->'review_preparation_history','[]'::jsonb)) AS prior_marker
       WHERE prior_marker->'restart_gap_observation'->>'receipt_sha256'=current_marker->>'restart_reconciliation_receipt_sha256'
        AND prior_marker->'return_observation'->>'status'='FRESH_PREPARATION_ONLY_FENCED'
        AND prior_marker->'return_observation'->>'restart_receipt_sha256'=current_marker->>'restart_reconciliation_receipt_sha256')
     OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 other
       WHERE other.request_id<>NEW.request_id AND other.owner_id=NEW.owner_id AND other.shift_id=NEW.shift_id
        AND other.scheduled_alias=NEW.scheduled_alias AND other.state<>'EXPIRED_UNAPPROVED'
        AND other.runtime_scope->>'diagnostic_test_preparation_v1'='true'
        AND other.runtime_scope->>'original_work_id'=NEW.runtime_scope->>'original_work_id'
        AND other.runtime_scope->>'source_ref'=NEW.runtime_scope->>'source_ref'
        AND other.runtime_scope->>'diagnostic_review_receipt_sha256'=NEW.runtime_scope->>'diagnostic_review_receipt_sha256')
    THEN RAISE EXCEPTION 'DIAGNOSTIC_RESTART_PREPARATION_FRONTIER_FENCE';END IF;
   END LOOP;
  END IF;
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

   AND r.runtime_scope->>'source_ref'~'^https://github[.]com/[^/]+/[^/]+/pull/[1-9][0-9]*
REVOKE ALL ON FUNCTION reality_internal.observe_qualified_benchmark_activation_returns_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Existing Recovery Qualifier's independent control-plane diagnostic adapter.
-- An observation does not need a worker lease to be classified, and does not
-- confer an execution, credential mutation, alias write or replay permission.
CREATE OR REPLACE FUNCTION reality_internal.qualify_operational_activation_recovery_v1(p_shift_id uuid DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $qualify_return$
DECLARE a record; ev jsonb; q jsonb; kind text; action text; token_configured boolean; n integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'OPERATIONAL_RECOVERY_QUALIFIER_POSTGRES_REQUIRED';END IF;
 FOR a IN SELECT r.*,i.incident_id,i.source_evidence AS incident_evidence,i.evidence_sha256 AS incident_digest
  FROM reality_internal.governed_worker_release_approvals_v1 r
  JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=r.owner_id AND i.shift_id=r.shift_id
   AND i.evidence_sha256=r.activation_dispatch->'return_observation'->>'evidence_sha256'
  JOIN reality_internal.governed_employee_shifts_v1 s ON s.owner_id=r.owner_id AND s.shift_id=r.shift_id
  JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.owner_id=r.owner_id AND w.shift_id=r.shift_id
    AND w.plan_fingerprint=s.plan_fingerprint AND w.plan_fingerprint=r.runtime_scope->>'plan_fingerprint'
  WHERE (p_shift_id IS NULL OR r.shift_id=p_shift_id)
   AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
   AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
   AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) item WHERE item->>'source_ref'=r.runtime_scope->>'source_ref')
   AND i.phase IN ('DETECTED','BLOCKED_NEEDS_EVIDENCE')
   AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND r.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND r.activation_dispatch->>'state'='QUEUED'
   AND r.activation_dispatch ? 'return_observation' AND NOT(r.activation_dispatch ? 'recovery_qualification')
   AND r.claim_id IS NULL AND r.approval_receipt_sha256 IS NULL AND r.provider_alias_observed_at IS NULL
   AND i.source_evidence @> '{"schema":"reality-operational-provider-return-v1","investigation_only":true,"root_cause_verified":false,"replay_authorized":false,"execution_authorized":false,"installation_authorized":false,"production_changed":false,"original_job_completed":false,"activation_proven":false}'::jsonb
   AND i.source_evidence->>'owner_id'=r.owner_id::text AND i.source_evidence->>'shift_id'=r.shift_id::text
   AND i.source_evidence->>'original_work_id'=r.runtime_scope->>'original_work_id'
   AND i.source_evidence->>'source_ref'=r.runtime_scope->>'source_ref'
   AND i.source_evidence->>'request_id'=r.request_id::text
   AND i.source_evidence->>'proposal_fingerprint'=r.proposal_fingerprint
   AND i.source_evidence->>'release_sha'=r.release_sha
   AND i.source_evidence->>'network_request_id'=r.activation_dispatch->>'network_request_id'
   AND i.source_evidence=((r.activation_dispatch->'return_observation')-'evidence_sha256'::text)
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
  ORDER BY r.expires_at LIMIT 50 FOR UPDATE OF r SKIP LOCKED
 LOOP
  ev:=a.incident_evidence;
  -- Classify the existing immutable evidence, including legacy observations.
  -- Only bounded fixed codes leave this adapter; raw transport text and
  -- credentials never enter the qualifier, employee context or user projection.
  kind:=CASE WHEN ev->>'blocker_code'='GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED' THEN 'AUTHENTICATION_REJECTED'
    WHEN ev->>'failure_classification' IN ('AUTHENTICATION_REJECTED','ACCESS_DENIED','RATE_LIMITED','TRANSPORT_TIMEOUT','TRANSPORT_FAILURE','PROVIDER_UNAVAILABLE','PROVIDER_REQUEST_REJECTED')
     THEN ev->>'failure_classification' ELSE 'INDETERMINATE' END;
  action:=CASE kind WHEN 'AUTHENTICATION_REJECTED' THEN 'VERIFY_BOUND_PROVIDER_CREDENTIAL'
    WHEN 'ACCESS_DENIED' THEN 'VERIFY_PROVIDER_TOKEN_SCOPE_AND_RESOURCE_ACCESS'
    WHEN 'RATE_LIMITED' THEN 'READ_PROVIDER_RATE_LIMIT_AND_RECONCILE_NO_REPLAY'
    ELSE 'RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY' END;
  token_configured:=NULL;
  IF kind='AUTHENTICATION_REJECTED' THEN
   SELECT count(*)=1 AND coalesce(pg_catalog.bool_and(decrypted_secret~'^[a-f0-9]{64}$'),false)
    INTO token_configured FROM vault.decrypted_secrets WHERE name='reality_final_loop_release_operator_token_v1';
  END IF;
  q:=pg_catalog.jsonb_build_object('schema','reality-operational-recovery-qualification-v1',
   'status','QUALIFIED_INDEPENDENT_CONTROL_PLANE_INVESTIGATION','owner_id',a.owner_id,'shift_id',a.shift_id,
   'original_work_id',ev->>'original_work_id','source_ref',ev->>'source_ref','incident_id',a.incident_id,
   'request_id',a.request_id,'source_evidence_sha256',a.incident_digest,
   'classification',kind,'next_governed_action',action,
   'existing_diagnostic_boundary','INDEPENDENT_RELEASE_CONTROL_PLANE',
   'source_credential_configured',token_configured,'target_credential_binding_verified',false,
   'investigation_worker_required',false,'provider_effect_verified',false,
   'root_cause_verified',false,'replay_authorized',false,'execution_authorized',false,
   'installation_authorized',false,'production_changed',false,'original_job_completed',false);
  q:=q||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(q::text,'UTF8')),'hex'),'qualified_at',pg_catalog.clock_timestamp());
  UPDATE reality_internal.governed_worker_release_approvals_v1
   SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_qualification',q)
   WHERE request_id=a.request_id AND NOT(activation_dispatch ? 'recovery_qualification');
  n:=n+1;
 END LOOP;
 RETURN n;
END $qualify_return$;
REVOKE ALL ON FUNCTION reality_internal.qualify_operational_activation_recovery_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Reuse the existing Vault-bound operator credential without copying it to
-- Vercel or exposing it to the model. The signed transport is purpose-bound
-- to one exact durable packet, immutable deployment and fresh delivery.
CREATE OR REPLACE FUNCTION reality_internal.verify_benchmark_release_transport_v1(p_message text,p_signature text)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path='' AS $transport_verify$
 SELECT count(*)=1 AND coalesce(pg_catalog.bool_and(
  decrypted_secret~'^[a-f0-9]{64}$' AND p_signature~'^[a-f0-9]{64}$' AND
  pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(p_message,'UTF8'),pg_catalog.convert_to(decrypted_secret,'UTF8'),'sha256'),'hex')=p_signature),false)
 FROM vault.decrypted_secrets WHERE name='reality_final_loop_release_operator_token_v1';
$transport_verify$;
REVOKE ALL ON FUNCTION reality_internal.verify_benchmark_release_transport_v1(text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.verify_benchmark_release_transport_v1(text,text) TO service_role;

-- The standing owner grant is a scope boundary, not a permission to replay
-- the old packet. Recovery does not require the old qualification to remain
-- fresh: the successor must independently qualify again before any effect.
CREATE OR REPLACE FUNCTION reality_internal.benchmark_rejected_delivery_current_v1(p_request_id uuid)
RETURNS boolean LANGUAGE sql SET search_path='' AS $rejected_current$
 SELECT EXISTS(
  SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=a.shift_id AND s.owner_id=a.owner_id
  JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id AND w.plan_fingerprint=s.plan_fingerprint
  JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=a.owner_id AND i.shift_id=a.shift_id
   AND i.evidence_sha256=a.activation_dispatch->'return_observation'->>'evidence_sha256'
  CROSS JOIN LATERAL (SELECT w.benchmark_activation_delegation_history->-1 AS g) gr
  WHERE a.request_id=p_request_id AND a.state IN ('PREPARED','EXPIRED_UNAPPROVED')
   AND a.claim_id IS NULL AND a.approval_receipt_sha256 IS NULL AND a.provider_alias_observed_at IS NULL
   AND a.expires_at<=pg_catalog.clock_timestamp()
   AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND a.activation_dispatch->>'state'='QUEUED'
   AND a.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND a.runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
   AND i.phase IN ('DETECTED','BLOCKED_NEEDS_EVIDENCE')
   AND i.source_evidence=((a.activation_dispatch->'return_observation')-'evidence_sha256'::text)
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND i.source_evidence->>'blocker_code'='GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED'
   AND i.source_evidence->>'request_id'=a.request_id::text
   AND i.source_evidence->>'original_work_id'=a.runtime_scope->>'original_work_id'
   AND i.source_evidence->>'source_ref'=a.runtime_scope->>'source_ref'
   AND i.source_evidence->>'proposal_fingerprint'=a.proposal_fingerprint
   AND i.source_evidence->>'release_sha'=a.release_sha
   AND a.activation_dispatch->'recovery_qualification'->>'status'='QUALIFIED_INDEPENDENT_CONTROL_PLANE_INVESTIGATION'
   AND a.activation_dispatch->'recovery_qualification'->>'source_evidence_sha256'=i.evidence_sha256
   AND a.activation_dispatch->'recovery_qualification'->>'incident_id'=i.incident_id::text
   AND a.activation_dispatch->'recovery_qualification'->>'receipt_sha256'=
    'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(((a.activation_dispatch->'recovery_qualification')-'receipt_sha256'::text-'qualified_at'::text)::text,'UTF8')),'hex')
   AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
   AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   AND gr.g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
     'owner_id',a.owner_id,'shift_id',a.shift_id,'plan_fingerprint',w.plan_fingerprint,
     'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
     'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false)
   AND (gr.g->>'expires_at')::timestamptz>pg_catalog.clock_timestamp()
   AND gr.g->>'grant_receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((gr.g-'grant_receipt_sha256')::text,'UTF8')),'hex')
   AND gr.g->>'source_scope_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=a.runtime_scope->>'source_ref')
   AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 consent WHERE consent.request_id::text=gr.g->>'consent_request_id'
     AND consent.owner_id=a.owner_id AND consent.shift_id=a.shift_id AND consent.proposal_fingerprint=gr.g->>'consent_proposal_fingerprint')
 );
$rejected_current$;
REVOKE ALL ON FUNCTION reality_internal.benchmark_rejected_delivery_current_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.benchmark_rejected_delivery_current_v1(uuid) TO service_role;

-- The existing watchdog can initiate the independent controller even when
-- the signed worker is unavailable. Pin selection is separately verified,
-- benchmark-only configuration, never a model-provided URL or authority.
CREATE OR REPLACE FUNCTION reality_internal.notify_qualified_benchmark_recovery_v1()
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $recover_notify$
DECLARE a record; h record; pin jsonb; marker jsonb; body jsonb; observation jsonb; history jsonb; prior_target text; pre_effect boolean; tok text; bypass text; issued bigint; signature text; req bigint; n integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'RECOVERY_TRANSPORT_POSTGRES_REQUIRED';END IF;
 FOR a IN SELECT r.* FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE r.activation_dispatch ? 'recovery_target'
   AND reality_internal.benchmark_rejected_delivery_current_v1(r.request_id)
  ORDER BY r.prepared_at LIMIT 10 FOR UPDATE OF r SKIP LOCKED
 LOOP
  pin:=a.activation_dispatch->'recovery_target';
  IF NOT coalesce(pin @> '{"benchmark_only":true,"independent_ci_verified":true,"ready_preview_verified":true}'::jsonb,false)
   OR coalesce(pin->>'host','')!~'^reality-[a-z0-9]+-maloney2323-5310s-projects[.]vercel[.]app$'
   OR coalesce(pin->>'deployment_id','')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
   OR coalesce(pin->>'commit','')!~'^[a-f0-9]{40}$'
   OR pin->>'branch' IS DISTINCT FROM a.release_ref OR pin->>'host'=a.scheduled_alias
   OR pin->>'deployment_id'=a.runtime_scope->>'target_deployment_id'
   OR NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
   OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
     AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp())
  THEN CONTINUE;END IF;
  -- Every terminal transport return is part of the same original recovery.
  -- Preserve the previous attempt and the exact returned facts, rather than
  -- leaving an authenticated but rejected diagnostic indefinitely queued.
  marker:=a.activation_dispatch->'recovery_transport';
  history:=coalesce(a.activation_dispatch->'recovery_transport_history','[]'::jsonb);
  IF marker IS NOT NULL THEN
   IF marker->>'state'<>'QUEUED' OR coalesce(marker->>'network_request_id','')!~'^[0-9]{1,18}$'
     OR marker->>'queued_at' IS NULL THEN CONTINUE;END IF;
   SELECT * INTO h FROM net._http_response WHERE id=(marker->>'network_request_id')::bigint
    AND created>=(marker->>'queued_at')::timestamptz
    AND created<=(marker->>'queued_at')::timestamptz+interval '3 minutes';
   IF NOT FOUND THEN CONTINUE;END IF;
   BEGIN body:=h.content::jsonb; EXCEPTION WHEN invalid_text_representation THEN body:=NULL;END;
   pre_effect:=coalesce(h.status_code=409 AND h.timed_out IS FALSE AND h.error_msg IS NULL
    AND marker->>'authenticated_at' IS NOT NULL
    AND body @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb
    AND coalesce(body->>'qualification_status','')~'^[A-Z][A-Z0-9_]{3,110}$',false);
   observation:=pg_catalog.jsonb_build_object('schema','reality-operational-recovery-return-v1','request_id',a.request_id,
    'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
    'recovery_qualification_sha256',a.activation_dispatch->'recovery_qualification'->>'receipt_sha256',
    'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
    'network_request_id',h.id,'observed_at',h.created,'provider_http_status',h.status_code,
    'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(coalesce(h.content,''),'UTF8')),'hex'),
    'status',CASE WHEN pre_effect THEN 'QUALIFICATION_REJECTED_BEFORE_RELEASE_EFFECT' ELSE 'RECOVERY_RETURN_EFFECT_UNVERIFIED' END,
    'qualification_status',CASE WHEN pre_effect THEN body->>'qualification_status' ELSE NULL END,
    'next_governed_action',CASE WHEN pre_effect THEN 'REQUALIFY_CORRECTED_EXISTING_PROVIDER_PATH' ELSE 'RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY' END,
    'prior_diagnostic_delivery_effect_verified_absent',pre_effect,'execution_authorized',false,'replay_authorized',false,'production_changed',false,'original_job_completed',false);
   observation:=observation||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(observation::text,'UTF8')),'hex'));
   IF NOT(marker ? 'return_observation') THEN
    marker:=marker||pg_catalog.jsonb_build_object('return_observation',observation);
    UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker)
     WHERE request_id=a.request_id;
   ELSIF marker->'return_observation' IS DISTINCT FROM observation THEN CONTINUE;END IF;
   -- A different independently qualified preview is a fresh diagnostic
   -- continuation, not replay of the rejected controller delivery.
   -- The unresolved original activation fence remains intact. No mutation
   -- can be attempted if the previous transport's effect is uncertain.
   IF NOT pre_effect OR pin->>'commit'=marker->>'target_commit' OR pin->>'deployment_id'=marker->>'target_deployment'
    OR coalesce(pin->>'verified_at','')='' OR (pin->>'verified_at')::timestamptz<=h.created
    OR pg_catalog.jsonb_typeof(history)<>'array' OR pg_catalog.jsonb_array_length(history)>=2
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) item WHERE item->>'target_commit'=pin->>'commit' OR item->>'target_deployment'=pin->>'deployment_id')
   THEN CONTINUE;END IF;
   history:=history||pg_catalog.jsonb_build_array(marker);
   UPDATE reality_internal.governed_worker_release_approvals_v1
    SET activation_dispatch=(activation_dispatch-'recovery_transport'::text)||pg_catalog.jsonb_build_object('recovery_transport_history',history)
    WHERE request_id=a.request_id AND activation_dispatch->'recovery_transport'=marker;
   IF NOT FOUND THEN CONTINUE;END IF;
  END IF;
  SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
         max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
   INTO tok,bypass FROM vault.decrypted_secrets WHERE name IN ('reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
  IF coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN CONTINUE;END IF;
  issued:=floor(extract(epoch FROM pg_catalog.clock_timestamp()))::bigint;
  signature:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',
   'RECOVER_REJECTED_DIAGNOSTIC_RELEASE',a.request_id::text,a.proposal_fingerprint,pin->>'commit',pin->>'deployment_id',issued::text),'UTF8'),
   pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
  marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','issued_at',issued,'target_commit',pin->>'commit','target_deployment',pin->>'deployment_id',
    'replay_authorized',false,'execution_authorized',false,'production_changed',false);
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker)
   WHERE request_id=a.request_id AND NOT(activation_dispatch ? 'recovery_transport');
  IF NOT FOUND THEN CONTINUE;END IF;
  BEGIN
   req:=net.http_post(url:='https://'||(pin->>'host')||'/api/reality/governed-worker-release-control-plane',
    body:=pg_catalog.jsonb_build_object('intent','RECOVER_REJECTED_DIAGNOSTIC_RELEASE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',signature),
    headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
      CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
    timeout_milliseconds:=65000);
   IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'RECOVERY_QUEUE_UNVERIFIED';END IF;
   marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',pg_catalog.clock_timestamp());
  EXCEPTION WHEN OTHERS THEN marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');END;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker)
   WHERE request_id=a.request_id;
  n:=n+1;
 END LOOP;
 -- Reconcile only a still-current exact prepared packet. The existing
 -- notifier owns the locked no-authentication proof and grant checks.
 FOR a IN SELECT r.request_id FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE r.state='PREPARED' AND r.expires_at>pg_catalog.clock_timestamp()
   AND r.claim_id IS NULL AND r.approval_receipt_sha256 IS NULL AND r.provider_alias_observed_at IS NULL
   AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND r.runtime_scope->>'diagnostic_only'='true'
   AND r.activation_dispatch->>'state'='QUEUED'
   AND NOT(r.activation_dispatch ? 'authenticated_at')
   AND NOT(r.activation_dispatch ? 'preauthentication_restart_history')
   AND r.activation_dispatch->>'queued_at' IS NOT NULL
   AND (r.activation_dispatch->>'queued_at')::timestamptz<pg_catalog.pg_postmaster_start_time()
  ORDER BY r.prepared_at LIMIT 10
 LOOP
  BEGIN
   IF reality_internal.notify_qualified_benchmark_activation_v1(a.request_id)->>'state'='QUEUED' THEN n:=n+1;END IF;
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'ACTIVATION_RESTART_RECONCILIATION_PENDING SQLSTATE=%',SQLSTATE;END;
 END LOOP;
 -- The existing watchdog is also the missed-preparation recovery boundary.
 -- Reuse the latest independently observed diagnostic release and its
 -- immutable receipt; the preparation adapter owns all exact grant checks.
 IF pg_catalog.to_regprocedure('reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid)') IS NOT NULL THEN
  FOR a IN SELECT r.request_id FROM reality_internal.governed_worker_release_approvals_v1 r
   WHERE r.state='CLAIMED_ONCE' AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
    AND r.runtime_scope->>'diagnostic_only'='true'
    -- A failed test-preparation worker can also have a new diagnostic incident.
    -- The preparation reader, not the prior capability type, qualifies it.
    AND r.provider_alias_observed_at IS NOT NULL
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
      WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.provider_alias_observed_at)
   ORDER BY r.provider_alias_observed_at DESC LIMIT 10
  LOOP
   BEGIN
    IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(a.request_id) IS NOT NULL THEN n:=n+1;END IF;
   EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'DIAGNOSTIC_REVIEW_PREPARATION_PENDING_DURABLE_EVIDENCE_RETAINED SQLSTATE=%',SQLSTATE;
   END;
  END LOOP;
 END IF;
 RETURN n;
END $recover_notify$;
REVOKE ALL ON FUNCTION reality_internal.notify_qualified_benchmark_recovery_v1() FROM PUBLIC,anon,authenticated,service_role;


-- Preparation-only continuation of a completed diagnostic on the existing
-- release ledger. The standing grant, signed run, current evidence and
-- exact original are independently checked. No new authority is created.
CREATE OR REPLACE FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $review_prepare_read$
DECLARE a record; w record; g jsonb; evidence jsonb; d jsonb; interruption jsonb; failed_retry jsonb;
BEGIN
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_request_id AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL
  AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND r.provider_alias_observed_at IS NOT NULL
  AND r.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND r.runtime_scope->>'target_deployment_id'~'^dpl_[A-Za-z0-9_-]{8,75}$'
  AND r.release_sha~'^[a-f0-9]{40}$' AND r.release_ref~'^[A-Za-z0-9][A-Za-z0-9/_-]{3,145}$'
  AND r.runtime_scope->>'owner_id'=r.owner_id::text AND r.runtime_scope->>'shift_id'=r.shift_id::text
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE x.shift_id=a.shift_id AND x.owner_id=a.owner_id AND x.state='ACTIVE'
  AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
  AND x.plan_fingerprint=a.runtime_scope->>'plan_fingerprint'
  AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL AND s.planned_start_at<=clock_timestamp() AND s.planned_end_at>clock_timestamp();
 IF NOT FOUND THEN RETURN NULL;END IF;
 g:=w.benchmark_activation_delegation_history->-1;
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
  'owner_id',a.owner_id,'shift_id',a.shift_id,'plan_fingerprint',w.plan_fingerprint,
  'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
  'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false),false)
  OR (g->>'expires_at')::timestamptz<=clock_timestamp()
  OR g->>'grant_receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((g-'grant_receipt_sha256')::text,'UTF8')),'hex')
  OR g->>'source_scope_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=a.runtime_scope->>'source_ref')
  OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 c
   WHERE c.request_id::text=g->>'consent_request_id' AND c.owner_id=a.owner_id AND c.shift_id=a.shift_id
    AND c.proposal_fingerprint=g->>'consent_proposal_fingerprint' AND a.prepared_at>=c.prepared_at)
  THEN RETURN NULL;END IF;

 -- A fresh interruption is a new exact preparation demand, not a completed investigation.
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true' THEN
  SELECT i.source_evidence->'interrupted_operation_receipt' INTO interruption
  FROM reality_internal.owner_shift_continuity_incidents_v1 i
  JOIN reality_internal.signed_worker_actual_runs_v1 run
   ON run.run_id::text=i.source_evidence->'interrupted_operation_receipt'->>'run_id'
   AND run.status='FAILED' AND run.finished_at IS NOT NULL
   AND run.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
   AND wake.owner_id=i.owner_id AND wake.shift_id=i.shift_id AND wake.release_claim_id=a.claim_id
   AND wake.running_release_sha=a.release_sha AND wake.release_receipt_sha256=run.interrupted_evidence_failure_v1->>'release_receipt_sha256'
  WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.incident_id::text=d->>'diagnostic_incident_id'
   AND i.phase='DETECTED' AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
   AND i.evidence_sha256=d->>'diagnostic_evidence_sha256'
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND i.source_evidence @> '{"blocker_code":"LEASE_EXPIRED_UNSETTLED","investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","provider_outcome_verified":false,"provider_nonexecution_verified":false,"replay_authorized":false,"execution_authorized":false,"installation_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb
   AND i.source_evidence->>'original_work_id'=d->>'original_work_id' AND i.source_evidence->>'source_ref'=d->>'source_ref'
   AND run.interrupted_evidence_failure_v1->>'release_claim_id'=a.claim_id::text
   AND run.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((run.interrupted_evidence_failure_v1-'receipt_sha256'::text)::text,'UTF8')),'hex');
  IF interruption IS NOT NULL AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
   WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
    AND p.capability_key=a.capability_key AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
    AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
    AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','INTERRUPTED_DIAGNOSTIC_SUCCESSOR',
    'interruption_receipt_sha256',interruption->>'receipt_sha256','grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
  RETURN NULL;
 END IF;
 -- A failed claimed investigation is neither a fresh interruption nor a
 -- successful review. Reuse the existing preparation transport with its
 -- own receipt and one-use marker, without resetting the attempt budget.
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
  'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
 AND pg_catalog.to_regprocedure('reality_internal.read_failed_qualifier_diagnostic_retry_v1(uuid)') IS NOT NULL THEN
  failed_retry:=reality_internal.read_failed_qualifier_diagnostic_retry_v1(a.claim_id);
  IF failed_retry->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.capability_key=a.capability_key AND p.request_id<>a.request_id AND p.prepared_at>a.prepared_at
     AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
     AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY',
    'retry_receipt_sha256',failed_retry->>'receipt_sha256',
    'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
 END IF;
 IF a.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN RETURN NULL;END IF;
 IF a.runtime_scope->>'diagnostic_review_continuation_v1'='true' THEN
  IF pg_catalog.to_regprocedure('reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text)') IS NULL THEN RETURN NULL;END IF;
  evidence:=reality_internal.read_qualified_diagnostic_test_scope_v1(a.shift_id,a.runtime_scope->>'original_work_id',NULL);
  d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
  IF NOT coalesce(d @> pg_catalog.jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY',
    'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref',
    'original_work_id',a.runtime_scope->>'original_work_id','diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
    'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256','continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
    'continuity_revision',a.runtime_scope->'continuity_revision','diagnostic_test_preparation_v1',true,
    'diagnostic_review_receipt_sha256',evidence->>'review_receipt_sha256'),false)
   OR evidence->>'status' IS DISTINCT FROM 'EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED'
   OR evidence->>'grant_receipt_sha256' IS DISTINCT FROM g->>'grant_receipt_sha256'
   OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.runtime_scope->>'diagnostic_test_preparation_v1'='true'
     AND p.runtime_scope->>'diagnostic_review_receipt_sha256'=evidence->>'review_receipt_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
   THEN RETURN NULL;END IF;
  RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
   'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
   'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
 END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
  a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
  a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint);
 IF evidence->>'evidence_kind' IS DISTINCT FROM 'QUALIFIER_ARCHITECTURE_DIAGNOSTIC'
  OR evidence->>'incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
  OR evidence->>'review_predecessor_receipt_sha256' IS DISTINCT FROM a.runtime_scope->>'diagnostic_evidence_sha256'
  OR coalesce(evidence->>'investigation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 i WHERE i.incident_id=(evidence->>'incident_id')::uuid)
  THEN RETURN NULL;END IF;
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF d->>'status' IS DISTINCT FROM 'EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY'
  OR d->>'owner_id' IS DISTINCT FROM a.owner_id::text OR d->>'shift_id' IS DISTINCT FROM a.shift_id::text
  OR d->>'original_work_id' IS DISTINCT FROM a.runtime_scope->>'original_work_id'
  OR d->>'source_ref' IS DISTINCT FROM a.runtime_scope->>'source_ref'
  OR d->>'diagnostic_incident_id' IS DISTINCT FROM evidence->>'incident_id'
  OR d->>'diagnostic_evidence_sha256' IS DISTINCT FROM evidence->>'review_predecessor_receipt_sha256'
  OR d->>'qualifier_receipt_sha256' IS DISTINCT FROM evidence->>'qualifier_receipt_sha256'
  OR d->>'continuity_head_sha256' IS DISTINCT FROM a.runtime_scope->>'continuity_head_sha256'
  OR d->>'continuity_revision' IS DISTINCT FROM a.runtime_scope->>'continuity_revision'
  OR NOT coalesce(d @> '{"diagnostic_only":true,"read_only":true,"execution_authorized":false,"installation_authorized":false,"replay_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb,false)
  THEN RETURN NULL;END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.capability_key=a.capability_key AND p.runtime_scope->>'original_work_id'=d->>'original_work_id'
   AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
   AND p.runtime_scope->>'diagnostic_review_continuation_v1'='true'
   AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
  THEN RETURN NULL;END IF;
 RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
  'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
  'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
END $review_prepare_read$;
REVOKE ALL ON FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(uuid) TO service_role;

-- The branch-managed preview is a discovery address for PREPARATION ONLY.
-- It can never receive the activation/alias-write transport. The controller
-- independently verifies its immutable deployment, CI and standing grant
-- before the existing exact-packet trigger initiates activation.
CREATE OR REPLACE FUNCTION reality_internal.notify_benchmark_diagnostic_review_preparation_v1(p_request_id uuid)
RETURNS bigint LANGUAGE plpgsql SET search_path='' AS $review_prepare_notify$
DECLARE a record; d jsonb; h text; tok text; bypass text; marker jsonb; history jsonb; hret record; b jsonb; stamp timestamptz:=clock_timestamp(); issued bigint; sig text; req bigint; marker_key text; history_key text; evidence_key text; domain text; preauth_timeout boolean:=false; returned jsonb; restart_receipt jsonb; restart_binding text;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=p_request_id FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL;END IF;
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
  OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at>stamp) THEN RETURN NULL;END IF;
 d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
 IF d IS NULL THEN RETURN NULL;END IF;
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_preparation_preview_host_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
 INTO h,tok,bypass FROM vault.decrypted_secrets WHERE name IN
  ('reality_final_loop_release_preparation_preview_host_v1','reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
 IF coalesce(h,'')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
  OR h=a.scheduled_alias OR coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN RETURN NULL;END IF;
 marker_key:=CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' ELSE 'review_preparation' END;
 evidence_key:=CASE marker_key WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
 history_key:=marker_key||'_history';
 marker:=a.activation_dispatch->marker_key;
 history:=coalesce(a.activation_dispatch->history_key,'[]'::jsonb);
 IF marker IS NOT NULL THEN
  -- A consumed receipt is never reused. A later, independently observed
  -- database restart may reconcile a distinct authenticated interruption
  -- within the existing history limit and the same preparation-only scope.
  -- A terminal authentication timeout may be reconciled before a fresh
  -- preparation-only delivery if the locked marker proves no committed auth.
  IF marker->>'state'<>'QUEUED' OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR (marker->>'queued_at')::timestamptz>stamp-interval '5 minutes'
   OR pg_catalog.jsonb_typeof(history)<>'array' OR pg_catalog.jsonb_array_length(history)>=2 THEN RETURN NULL;END IF;
  SELECT * INTO hret FROM net._http_response WHERE id=(marker->>'network_request_id')::bigint
   AND status_code IN (403,409,503) AND timed_out IS FALSE AND error_msg IS NULL
   AND created>=(marker->>'queued_at')::timestamptz AND created<=(marker->>'queued_at')::timestamptz+interval '2 minutes';
  IF NOT FOUND THEN
   -- A missing unlogged transport return after a restart is an observed
   -- continuity gap, not proof that the authenticated operation did not run.
   -- Preserve the qualified frontier and exact evidence for reconciliation.
   IF marker->>'authenticated_at' IS NOT NULL
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND marker->>'issued_at'~'^[0-9]{1,18}$'
    AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
    AND pg_catalog.pg_postmaster_start_time()>(marker->>'authenticated_at')::timestamptz
    AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
    AND NOT EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    AND NOT EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    AND NOT (marker ? 'restart_gap_observation') THEN
    returned:=pg_catalog.jsonb_build_object(
     'schema','reality-preparation-restart-gap-observation-v1',
     'status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
     'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
     'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
     'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
     'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
     'investigation_receipt_sha256',marker->>'investigation_receipt_sha256',
     'diagnostic_review_receipt_sha256',marker->>'diagnostic_review_receipt_sha256',
     'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
     'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
     'database_started_at',pg_catalog.pg_postmaster_start_time(),'observed_at',stamp,
     'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
     'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
     'replay_authorized',false,'original_job_completed',false,'production_changed',false);
    returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
    UPDATE reality_internal.governed_worker_release_approvals_v1
     SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker||pg_catalog.jsonb_build_object('restart_gap_observation',returned))
     WHERE request_id=a.request_id AND activation_dispatch->marker_key=marker;
   END IF;
   -- Only the exact frozen-test preparation lane can consume a restart
   -- observation. A new preparation is not a replay of the old worker or
   -- an assertion that its provider outcome is known. The existing insert
   -- trigger fences late controller writes to the newly authenticated target.
   restart_receipt:=marker->'restart_gap_observation';
   IF marker_key<>'review_preparation' OR d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
    OR restart_receipt IS NULL
    OR restart_receipt->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=restart_receipt->>'receipt_sha256' OR prior->>'restart_reconciliation_receipt_sha256'=restart_receipt->>'receipt_sha256')
    OR (marker ? 'restart_reconciliation_receipt_sha256' AND NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256' AND prior->'return_observation'->>'status'='FRESH_PREPARATION_ONLY_FENCED' AND prior->'return_observation'->>'restart_receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'))
    OR NOT coalesce(restart_receipt @> pg_catalog.jsonb_build_object(
      'schema','reality-preparation-restart-gap-observation-v1','status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
      'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
      'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
      'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
      'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
      'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
      'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256',
      'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
      'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
      'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
      'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
      'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
    OR restart_receipt->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((restart_receipt-'receipt_sha256')::text,'UTF8')),'hex')
    OR (restart_receipt->>'database_started_at')::timestamptz<=(marker->>'authenticated_at')::timestamptz
    OR (restart_receipt->>'database_started_at')::timestamptz>pg_catalog.pg_postmaster_start_time()
    OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
    OR EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    OR EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
      WHERE successor.request_id<>a.request_id AND successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
       AND successor.scheduled_alias=a.scheduled_alias AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
       AND successor.runtime_scope->>'source_ref'=d->>'source_ref'
       AND successor.runtime_scope->>'diagnostic_review_receipt_sha256'=d->>'diagnostic_review_receipt_sha256')
   THEN RETURN NULL;END IF;
   restart_binding:=restart_receipt->>'receipt_sha256';
   returned:=pg_catalog.jsonb_build_object('schema','reality-preparation-restart-reconciliation-v1',
    'restart_receipt_sha256',restart_binding,'status','FRESH_PREPARATION_ONLY_FENCED',
    'request_id',a.request_id,'reconciled_at',stamp,'successor_packet_observed_absent',true,
    'previous_signature_expired',true,'provider_outcome_verified',false,
    'preparation_only',true,'execution_authorized',false,'installation_authorized',false,
    'replay_authorized',false,'original_job_completed',false,'production_changed',false);
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
  ELSE
  -- A recovered preparation can only advance again on new restart evidence,
  -- not on a potentially reused transient HTTP identity.
  IF marker ? 'restart_reconciliation_receipt_sha256' THEN RETURN NULL;END IF;
  BEGIN b:=hret.content::jsonb; EXCEPTION WHEN invalid_text_representation THEN RETURN NULL;END;
  preauth_timeout:=coalesce(hret.status_code=503
   AND NOT (marker ? 'authenticated_at') AND NOT (marker ? 'target_commit') AND NOT (marker ? 'target_deployment')
   AND marker->>'issued_at'~'^[0-9]{1,18}$'
   AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
   AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
   AND b @> '{"status":"GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED","provider_failure":{"provider":"SUPABASE","operation":"reality_authenticate_benchmark_release_transport_v1","classification":"TIMEOUT","automatic_replay_permitted":false,"effect_reconciliation_required":true},"next_governed_action":"RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
     WHERE successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
      AND successor.scheduled_alias=a.scheduled_alias AND successor.request_id<>a.request_id
      AND successor.prepared_at>=(marker->>'queued_at')::timestamptz
      AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
      AND successor.runtime_scope->>'source_ref'=d->>'source_ref'),false);
  -- The row lock and expired signature fence delayed authentication.
  -- No effect is inferred and no execution is replayed.
  IF NOT preauth_timeout THEN
   IF marker->>'authenticated_at' IS NULL THEN RETURN NULL;END IF;
  IF NOT (
   (hret.status_code=409 AND coalesce(b @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
   OR (hret.status_code=403 AND marker_key='diagnostic_retry_preparation'
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND coalesce(b @> '{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
  ) THEN RETURN NULL;END IF;
  END IF;
  returned:=pg_catalog.jsonb_build_object('http_status',hret.status_code,'observed_at',hret.created,
    'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(hret.content,'UTF8')),'hex'),
    'qualification_status',b->>'qualification_status','release_switch_attempted',false,'execution_authorized',false);
  IF preauth_timeout THEN
   returned:=returned||pg_catalog.jsonb_build_object('schema','reality-preparation-authentication-timeout-reconciliation-v1',
    'request_id',a.request_id,'previous_network_request_id',(marker->>'network_request_id')::bigint,
    'previous_issued_at',(marker->>'issued_at')::bigint,'reconciled_at',stamp,
    'authentication_commit_observed_absent',true,'successor_packet_observed_absent',true,'previous_signature_expired',true,
    'preparation_only',true,'provider_outcome_verified',false,'replay_authorized',false,
    'original_job_completed',false,'production_changed',false);
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
  END IF;
  END IF; -- retained response or independently bound restart observation
  history:=history||pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('return_observation',returned));
 END IF;
 issued:=floor(extract(epoch FROM stamp))::bigint;
 sig:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|',domain,
  'PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR',a.request_id::text,a.proposal_fingerprint,a.release_ref,h,
  d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_evidence_sha256' END,restart_binding,issued::text),'UTF8'),pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
 marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','issued_at',issued,'controller_host',h,'release_ref',a.release_ref,
  evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','grant_receipt_sha256',d->>'grant_receipt_sha256',
  'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END;
 IF restart_binding IS NOT NULL THEN marker:=marker||pg_catalog.jsonb_build_object('restart_reconciliation_receipt_sha256',restart_binding);END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=coalesce(activation_dispatch,'{}'::jsonb)||pg_catalog.jsonb_build_object(marker_key,marker,history_key,history)
 WHERE request_id=a.request_id;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:=pg_catalog.jsonb_build_object('intent','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR','request_id',a.request_id,
    'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',sig),
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
    CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
   timeout_milliseconds:=65000);
  IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'REVIEW_PREPARATION_QUEUE_UNVERIFIED';END IF;
  marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',clock_timestamp());
 EXCEPTION WHEN OTHERS THEN marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');req:=NULL;END;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker)
 WHERE request_id=a.request_id;
 RETURN req;
END $review_prepare_notify$;
REVOKE ALL ON FUNCTION reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_authenticate_benchmark_release_transport_v1(p_request_id uuid,p_proposal_fingerprint text,p_intent text,p_issued_at bigint,p_signature text,p_target_commit text,p_target_deployment text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $authenticate_transport$
DECLARE a record; marker jsonb; is_recovery boolean; msg text; d jsonb; marker_key text; evidence_key text; domain text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RELEASE_TRANSPORT_SERVICE_ONLY';END IF;
 IF p_intent NOT IN ('SWITCH_EXACT_APPROVED_RELEASE','RECOVER_REJECTED_DIAGNOSTIC_RELEASE','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR')
  OR p_request_id IS NULL OR p_issued_at IS NULL OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
  OR coalesce(p_signature,'')!~'^[a-f0-9]{64}$' OR coalesce(p_target_commit,'')!~'^[a-f0-9]{40}$'
  OR coalesce(p_target_deployment,'')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;

 -- A preparation request is bound to the previously observed exact
 -- diagnostic and a fresh one-use signature. It cannot enter switch logic.
 IF p_intent='PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR' THEN
  SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
  WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint AND state='CLAIMED_ONCE' FOR UPDATE;
  IF NOT FOUND OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR a.release_sha=p_target_commit OR a.runtime_scope->>'target_deployment_id'=p_target_deployment
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
  marker_key:=CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' ELSE 'review_preparation' END;
 evidence_key:=CASE marker_key WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
  marker:=a.activation_dispatch->marker_key;
  IF d IS NULL OR marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
   OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text OR marker->>'release_ref' IS DISTINCT FROM a.release_ref
   OR coalesce(marker->>'controller_host','')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR marker->>'grant_receipt_sha256' IS DISTINCT FROM d->>'grant_receipt_sha256'
   OR (marker_key='review_preparation' AND marker ? 'restart_reconciliation_receipt_sha256' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'review_preparation_history','[]'::jsonb)) prior
    WHERE prior ? 'restart_gap_observation'
     AND (prior->>'target_commit'=p_target_commit OR prior->>'target_deployment'=p_target_deployment)))
   OR (marker_key='diagnostic_retry_preparation' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'diagnostic_retry_preparation_history','[]'::jsonb)) old
    WHERE old->'return_observation'->>'http_status'='403'
     AND (old->>'target_commit'=p_target_commit OR old->>'target_deployment'=p_target_deployment)))
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  msg:=pg_catalog.concat_ws('|',domain,p_intent,a.request_id::text,a.proposal_fingerprint,
   a.release_ref,marker->>'controller_host',d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_evidence_sha256' END,marker->>'restart_reconciliation_receipt_sha256',p_issued_at::text);
  IF abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',clock_timestamp(),'target_commit',p_target_commit,'target_deployment',p_target_deployment);
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker) WHERE request_id=a.request_id;
  RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
   'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',d->>'source_ref','original_work_id',d->>'original_work_id',
   'target_commit',p_target_commit,'target_deployment',p_target_deployment,'target_release_ref',a.release_ref,'intent',p_intent,
   evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','preparation_only',true,'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END;
 END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint
  AND claim_id IS NULL AND approval_receipt_sha256 IS NULL AND provider_alias_observed_at IS NULL
  AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' FOR UPDATE;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 is_recovery:=p_intent='RECOVER_REJECTED_DIAGNOSTIC_RELEASE';
 IF is_recovery THEN
  IF NOT reality_internal.benchmark_rejected_delivery_current_v1(a.request_id) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch->'recovery_transport';
 ELSE
  IF a.state<>'PREPARED' OR a.expires_at<=pg_catalog.clock_timestamp()
   OR p_target_commit<>a.release_sha OR p_target_deployment IS DISTINCT FROM a.runtime_scope->>'target_deployment_id'
   OR reality_internal.benchmark_activation_grant_current_v1(a.owner_id,a.shift_id,a.runtime_scope) IS NULL
  THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch;
 END IF;
 IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
  OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text
  OR marker->>'target_commit' IS DISTINCT FROM p_target_commit
  OR marker->>'target_deployment' IS DISTINCT FROM p_target_deployment
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 msg:=pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',p_intent,a.request_id::text,a.proposal_fingerprint,p_target_commit,p_target_deployment,p_issued_at::text);
 IF NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',pg_catalog.clock_timestamp());
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=CASE WHEN is_recovery
  THEN activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker) ELSE marker END
 WHERE request_id=a.request_id;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
  'target_commit',p_target_commit,'target_deployment',p_target_deployment,'intent',p_intent,'execution_authorized',false,'production_changed',false);
END $authenticate_transport$;
REVOKE ALL ON FUNCTION public.reality_authenticate_benchmark_release_transport_v1(uuid,text,text,bigint,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_authenticate_benchmark_release_transport_v1(uuid,text,text,bigint,text,text,text) TO service_role;

-- The previous delivery may be reconciled only on exact pre-effect rejection,
-- durable response digest and independent provider readback of the previous
-- alias. Never manufacture a successful alias observation or permit replay.
CREATE OR REPLACE FUNCTION public.reality_reconcile_rejected_benchmark_release_v1(p_request_id uuid,p_proposal_fingerprint text,p_observation jsonb,p_target_commit text,p_target_deployment text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $reconcile_rejection$
DECLARE a record; h record; evidence jsonb; receipt text; marker jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RELEASE_RECONCILIATION_SERVICE_ONLY';END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint FOR UPDATE;
 IF NOT FOUND OR NOT reality_internal.benchmark_rejected_delivery_current_v1(p_request_id)
 THEN RETURN pg_catalog.jsonb_build_object('status','REJECTED_RELEASE_RECONCILIATION_UNVERIFIED');END IF;
 marker:=a.activation_dispatch->'recovery_transport';
 IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker->>'target_commit' IS DISTINCT FROM p_target_commit
  OR marker->>'target_deployment' IS DISTINCT FROM p_target_deployment
  OR marker->>'authenticated_at' IS NULL OR (marker->>'authenticated_at')::timestamptz<pg_catalog.clock_timestamp()-interval '2 minutes'
  OR NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
  OR NOT coalesce(p_observation @> pg_catalog.jsonb_build_object('provider','VERCEL','independently_observed',true,'project_verified',true,'preview_only',true,
    'alias',a.scheduled_alias,'deployment_id',a.runtime_scope->>'rollback_previous_deployment_id',
    'resolved_release_sha',a.previous_release_sha,'resolved_branch',a.previous_release_ref),false)
  OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp())
 THEN RETURN pg_catalog.jsonb_build_object('status','REJECTED_RELEASE_RECONCILIATION_UNVERIFIED');END IF;
 SELECT * INTO h FROM net._http_response WHERE id=(a.activation_dispatch->>'network_request_id')::bigint
 AND status_code=403 AND timed_out=false AND error_msg IS NULL
 AND created=(a.activation_dispatch->'return_observation'->>'observed_at')::timestamptz
 AND 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(content,'UTF8')),'hex')=a.activation_dispatch->'return_observation'->>'response_sha256';
 IF NOT FOUND OR h.content::jsonb IS DISTINCT FROM '{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","production_changed":false,"original_job_completed":false,"owner_approval_granted_by_controller":false,"new_shift_started":false}'::jsonb
 THEN RETURN pg_catalog.jsonb_build_object('status','REJECTED_RELEASE_RECONCILIATION_UNVERIFIED');END IF;
 evidence:=pg_catalog.jsonb_build_object('schema','reality-pre-effect-release-rejection-reconciliation-v1','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'response_sha256',a.activation_dispatch->'return_observation'->>'response_sha256','qualification_receipt_sha256',a.activation_dispatch->'recovery_qualification'->>'receipt_sha256',
  'independent_alias_observation',p_observation,'credential_transport_authenticated',true,'old_request_replay_permitted',false,
  'old_release_effect_verified_absent',true,'original_job_completed',false,'execution_authorized',false,'production_changed',false,'observed_at',pg_catalog.clock_timestamp());
 receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET state='EXPIRED_UNAPPROVED',
  activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('state','RECONCILED_PRE_EFFECT_REJECTION','recovery_reconciliation',evidence||pg_catalog.jsonb_build_object('receipt_sha256',receipt))
 WHERE request_id=a.request_id;
 RETURN pg_catalog.jsonb_build_object('status','PRE_EFFECT_REJECTION_INDEPENDENTLY_RECONCILED','receipt_sha256',receipt,'old_request_replay_permitted',false,'fresh_qualification_required',true,'production_changed',false);
END $reconcile_rejection$;
REVOKE ALL ON FUNCTION public.reality_reconcile_rejected_benchmark_release_v1(uuid,text,jsonb,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_reconcile_rejected_benchmark_release_v1(uuid,text,jsonb,text,text) TO service_role;


-- Retrieve durable, exact release lineage. A historical delivery can remain
-- outcome-unknown while its operational fence is independently superseded.
-- Never infer that the old provider effect did not occur.
CREATE OR REPLACE FUNCTION reality_internal.read_diagnostic_activation_supersession_v1(
 p_prior_request_id uuid,p_expected_current_sha text DEFAULT NULL,p_expected_current_deployment text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $supersession$
DECLARE a record; proof jsonb; n integer;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 old
 WHERE old.request_id=p_prior_request_id AND old.state='CLAIMED_ONCE' AND old.claim_id IS NOT NULL
  AND old.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND old.provider_alias_observed_at IS NULL AND old.provider_alias_observed_deployment_id IS NULL
  AND old.expires_at<clock_timestamp()-interval '2 minutes'
  AND old.claimed_at IS NOT NULL AND old.claimed_at<old.expires_at
  AND old.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND old.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND old.runtime_scope->>'original_work_id'~'^work:[a-f0-9]{32}$'
  AND old.runtime_scope->>'diagnostic_evidence_sha256'~'^sha256:[a-f0-9]{64}$'
  AND old.runtime_scope->>'continuity_head_sha256'~'^sha256:[a-f0-9]{64}$'
  AND old.activation_dispatch->>'state'='QUEUED'
  AND old.activation_dispatch->>'request_id'=old.request_id::text
  AND old.activation_dispatch->>'proposal_fingerprint'=old.proposal_fingerprint
  AND old.activation_dispatch->>'release_sha'=old.release_sha
  AND old.activation_dispatch->>'network_request_id'~'^[1-9][0-9]{0,17}$'
  AND old.activation_dispatch->>'authenticated_at' IS NOT NULL
  AND (old.activation_dispatch->>'authenticated_at')::timestamptz<=old.claimed_at
  AND NOT coalesce(old.activation_authority ? 'rollback_claim_id',false)
  AND NOT EXISTS(SELECT 1 FROM net.http_request_queue h WHERE h.id::text=old.activation_dispatch->>'network_request_id')
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.release_claim_id=old.claim_id);
 IF NOT FOUND THEN RETURN NULL;END IF;
 WITH RECURSIVE witnessed AS MATERIALIZED (
  SELECT b.request_id,b.release_sha,b.release_ref,b.previous_release_sha,b.previous_release_ref,
   b.runtime_scope->>'target_deployment_id' AS deployment,
   b.runtime_scope->>'rollback_previous_deployment_id' AS previous_deployment,
   b.provider_alias_observed_at,b.prepared_at,b.claimed_at,b.claim_id,
   w.worker_run_id,w.release_receipt_sha256,r.finished_at,
   ev.event_id,ev.source_receipt_sha256
  FROM reality_internal.governed_worker_release_approvals_v1 b
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.release_claim_id=b.claim_id
   AND w.owner_id=b.owner_id AND w.shift_id=b.shift_id AND w.running_release_sha=b.release_sha
   AND w.running_release_ref=b.release_ref AND w.operating_lane='NORMAL_SIGNED_SHIFT'
   AND b.capability_key=ANY(w.registered_capabilities)
   AND w.release_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    pg_catalog.concat_ws('|',w.worker_run_id::text,w.owner_id::text,w.shift_id::text,w.running_release_sha,
     w.running_release_ref,w.release_claim_id::text,pg_catalog.array_to_string(w.registered_capabilities,',')),'UTF8')),'hex')
  JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=w.worker_run_id
   AND r.status='COMPLETED' AND r.started_at>=b.provider_alias_observed_at AND r.finished_at>=w.recorded_at
  JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.governed_wake_worker_run_id=w.worker_run_id
   AND ev.release_continuation_claim_id=b.claim_id AND ev.owner_id=b.owner_id AND ev.shift_id=b.shift_id
   AND ev.original_work_id=b.runtime_scope->>'original_work_id' AND ev.source_ref=b.runtime_scope->>'source_ref'
   AND ev.continuity_head_sha256=b.runtime_scope->>'continuity_head_sha256'
   AND ev.continuity_revision::text=b.runtime_scope->>'continuity_revision' AND ev.state='SHADOW_OBSERVED'
   AND ev.source_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND ((ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND r.worker_stage='DIAGNOSTIC_INVESTIGATION_RESPONSE_PUBLICATION')
     OR (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND r.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION')
     OR (ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND r.worker_stage='DIAGNOSTIC_TEST_PREPARATION_RESPONSE_PUBLICATION'))
  WHERE b.owner_id=a.owner_id AND b.shift_id=a.shift_id AND b.scheduled_alias=a.scheduled_alias
   AND b.capability_key=a.capability_key AND b.state='CLAIMED_ONCE' AND b.release_sha<>a.release_sha
   AND b.runtime_scope->>'target_deployment_id'<>a.runtime_scope->>'target_deployment_id'
   AND b.prepared_at>a.claimed_at AND b.provider_alias_observed_at>=b.claimed_at
   AND b.provider_alias_observed_deployment_id=b.runtime_scope->>'target_deployment_id'
   AND b.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","runtime_same_shift_verified":true,"independent_qualification_branch_verified":true,"independent_gateway_ci_verified":true,"independent_diagnostic_ci_verified":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND b.runtime_scope->>'original_work_id'=a.runtime_scope->>'original_work_id'
   AND b.runtime_scope->>'source_ref'=a.runtime_scope->>'source_ref'
   AND b.runtime_scope->>'diagnostic_evidence_sha256'=a.runtime_scope->>'diagnostic_evidence_sha256'
   AND b.runtime_scope->>'diagnostic_incident_id'=a.runtime_scope->>'diagnostic_incident_id'
   AND b.runtime_scope->>'continuity_root_id'=a.runtime_scope->>'continuity_root_id'
   AND b.runtime_scope->>'continuity_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
   AND b.runtime_scope->>'continuity_revision'=a.runtime_scope->>'continuity_revision'
   AND b.runtime_scope->>'plan_fingerprint'=a.runtime_scope->>'plan_fingerprint'
   AND b.independent_ci_run_id>0 AND b.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.provider_release_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.runtime_scope->>'provider_release_proof_sha256'=b.provider_release_proof_sha256
   AND b.runtime_scope->>'independent_isolation_proof_sha256'=b.independent_isolation_proof_sha256
   AND b.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND NOT coalesce(b.activation_authority ? 'rollback_claim_id',false)
 ), chain AS (
  SELECT w.*,ARRAY[w.request_id] AS visited,
   pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('request_id',w.request_id,'claim_id',w.claim_id,
    'release_sha',w.release_sha,'deployment',w.deployment,'alias_observed_at',w.provider_alias_observed_at,
    'worker_run_id',w.worker_run_id,'worker_receipt_sha256',w.release_receipt_sha256,
    'completed_at',w.finished_at,'event_id',w.event_id,'event_receipt_sha256',w.source_receipt_sha256)) AS lineage
  FROM witnessed w
  WHERE w.previous_release_sha=a.previous_release_sha AND w.previous_release_ref=a.previous_release_ref
   AND w.previous_deployment=a.runtime_scope->>'rollback_previous_deployment_id'
  UNION ALL
  SELECT w.*,c.visited||w.request_id,c.lineage||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
   'request_id',w.request_id,'claim_id',w.claim_id,'release_sha',w.release_sha,'deployment',w.deployment,
   'alias_observed_at',w.provider_alias_observed_at,'worker_run_id',w.worker_run_id,
   'worker_receipt_sha256',w.release_receipt_sha256,'completed_at',w.finished_at,
   'event_id',w.event_id,'event_receipt_sha256',w.source_receipt_sha256))
  FROM chain c JOIN witnessed w ON w.previous_release_sha=c.release_sha AND w.previous_release_ref=c.release_ref
   AND w.previous_deployment=c.deployment AND w.prepared_at>=c.provider_alias_observed_at
   AND w.provider_alias_observed_at>c.provider_alias_observed_at
  WHERE NOT w.request_id=ANY(c.visited) AND pg_catalog.cardinality(c.visited)<32
 ), exact_current AS (
  SELECT c.* FROM chain c
  WHERE c.provider_alias_observed_at>a.expires_at+interval '2 minutes'
   AND c.finished_at>=c.provider_alias_observed_at
   AND (p_expected_current_sha IS NULL OR c.release_sha=p_expected_current_sha)
   AND (p_expected_current_deployment IS NULL OR c.deployment=p_expected_current_deployment)
   -- An exact historical anchor may be re-read after its successor activates.
   -- Null arguments retain latest-completed semantics for new historical receipts.
   AND ((p_expected_current_sha IS NOT NULL AND p_expected_current_deployment IS NOT NULL)
    OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>c.provider_alias_observed_at))
 )
 SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'schema','reality-diagnostic-operational-supersession-v1',
  'status','HISTORICAL_OUTCOME_UNKNOWN_CURRENT_RELEASE_CHAIN_VERIFIED',
  'prior_request_id',a.request_id,'prior_claim_id',a.claim_id,'prior_release_sha',a.release_sha,
  'prior_network_request_id',a.activation_dispatch->>'network_request_id','prior_expired_at',a.expires_at,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
  'source_ref',a.runtime_scope->>'source_ref','diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'current_release_sha',c.release_sha,'current_deployment',c.deployment,'release_lineage',c.lineage,
  'historical_outcome_verified',false,'prior_effect_absence_verified',false,'historical_record_preserved',true,
  'replay_authorized',false,'new_authority_granted',false,'execution_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false))->0
 INTO n,proof FROM exact_current c;
 IF n<>1 THEN RETURN NULL;END IF;
 RETURN proof||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(
  pg_catalog.sha256(pg_catalog.convert_to(proof::text,'UTF8')),'hex'));
END $supersession$;
REVOKE ALL ON FUNCTION reality_internal.read_diagnostic_activation_supersession_v1(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;

-- Past is immutable evidence. Present is independently observed activation.
-- Future worker completion is a separate proof obligation, never a precondition
-- for the first eligible wake. No new grant or settlement is derived here.
CREATE OR REPLACE FUNCTION reality_internal.read_diagnostic_activation_present_eligibility_v1(
 p_prior_request_id uuid,p_expected_current_sha text DEFAULT NULL,p_expected_current_deployment text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $present_eligibility$
DECLARE a record; h jsonb; anchored jsonb; result jsonb; n integer;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 old
 WHERE old.request_id=p_prior_request_id;
 IF NOT FOUND THEN RETURN NULL;END IF;
 h:=a.activation_dispatch->'operational_supersession';
 IF h IS NULL THEN
  h:=reality_internal.read_diagnostic_activation_supersession_v1(p_prior_request_id,NULL,NULL);
 END IF;
 IF NOT coalesce(h @> pg_catalog.jsonb_build_object(
  'schema','reality-diagnostic-operational-supersession-v1',
  'status','HISTORICAL_OUTCOME_UNKNOWN_CURRENT_RELEASE_CHAIN_VERIFIED',
  'prior_request_id',a.request_id,'prior_claim_id',a.claim_id,'prior_release_sha',a.release_sha,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
  'source_ref',a.runtime_scope->>'source_ref','diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'historical_outcome_verified',false,'prior_effect_absence_verified',false,'historical_record_preserved',true,
  'replay_authorized',false,'new_authority_granted',false,'execution_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false),false)
 OR h->>'current_release_sha' IS NULL OR h->>'current_deployment' IS NULL
 OR h->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to((h-'receipt_sha256'::text)::text,'UTF8')),'hex')
 THEN RETURN NULL;END IF;
 anchored:=reality_internal.read_diagnostic_activation_supersession_v1(a.request_id,h->>'current_release_sha',h->>'current_deployment');
 IF anchored IS DISTINCT FROM h THEN RETURN NULL;END IF;
 -- Extend only the exact independently observed release chain, not a model
 -- guess, pending packet, transport success, or unobserved alias.
 WITH RECURSIVE qualified AS MATERIALIZED (
  SELECT b.request_id,b.claim_id,b.release_sha,b.release_ref,b.previous_release_sha,b.previous_release_ref,
   b.runtime_scope->>'target_deployment_id' deployment,b.runtime_scope->>'rollback_previous_deployment_id' previous_deployment,
   b.prepared_at,b.claimed_at,b.provider_alias_observed_at,b.runtime_scope,b.activation_dispatch
  FROM reality_internal.governed_worker_release_approvals_v1 b
  WHERE b.owner_id=a.owner_id AND b.shift_id=a.shift_id AND b.scheduled_alias=a.scheduled_alias
   AND b.capability_key=a.capability_key AND b.state='CLAIMED_ONCE' AND b.claim_id IS NOT NULL
   AND b.claimed_at>=b.prepared_at AND b.provider_alias_observed_at>=b.claimed_at
   AND b.provider_alias_observed_deployment_id=b.runtime_scope->>'target_deployment_id'
   AND b.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","runtime_same_shift_verified":true,"independent_qualification_branch_verified":true,"independent_gateway_ci_verified":true,"independent_diagnostic_ci_verified":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND b.runtime_scope->>'original_work_id'=a.runtime_scope->>'original_work_id'
   AND b.runtime_scope->>'source_ref'=a.runtime_scope->>'source_ref'
   AND b.runtime_scope->>'continuity_root_id'=a.runtime_scope->>'continuity_root_id'
   AND b.runtime_scope->>'continuity_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
   AND b.runtime_scope->>'continuity_revision'=a.runtime_scope->>'continuity_revision'
   AND b.runtime_scope->>'plan_fingerprint'=a.runtime_scope->>'plan_fingerprint'
   AND b.independent_ci_run_id>0
   AND b.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.provider_release_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.runtime_scope->>'provider_release_proof_sha256'=b.provider_release_proof_sha256
   AND b.runtime_scope->>'independent_isolation_proof_sha256'=b.independent_isolation_proof_sha256
   AND NOT coalesce(b.activation_authority ? 'rollback_claim_id',false)
 ), chain AS (
  SELECT q.*,ARRAY[q.request_id] visited FROM qualified q
   WHERE q.release_sha=h->>'current_release_sha' AND q.deployment=h->>'current_deployment'
   AND q.request_id::text=h->'release_lineage'->-1->>'request_id'
  UNION ALL
  SELECT q.*,c.visited||q.request_id FROM chain c JOIN qualified q
   ON q.previous_release_sha=c.release_sha AND q.previous_release_ref=c.release_ref
   AND q.previous_deployment=c.deployment AND q.prepared_at>=c.provider_alias_observed_at
   AND q.provider_alias_observed_at>c.provider_alias_observed_at
   AND (
    (q.runtime_scope->>'diagnostic_incident_id'=c.runtime_scope->>'diagnostic_incident_id'
     AND q.runtime_scope->>'diagnostic_evidence_sha256'=c.runtime_scope->>'diagnostic_evidence_sha256')
    OR EXISTS(
     SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
     JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id::text=i.source_evidence->'interrupted_operation_receipt'->>'run_id'
      AND r.status='FAILED' AND r.finished_at IS NOT NULL
      AND r.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
     JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
      AND w.owner_id=i.owner_id AND w.shift_id=i.shift_id AND w.release_claim_id=c.claim_id
      AND w.running_release_sha=c.release_sha AND w.release_receipt_sha256=r.interrupted_evidence_failure_v1->>'release_receipt_sha256'
     WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
      AND i.incident_id::text=q.runtime_scope->>'diagnostic_incident_id'
      AND i.evidence_sha256=q.runtime_scope->>'diagnostic_evidence_sha256'
      AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
      AND i.source_evidence @> '{"blocker_code":"LEASE_EXPIRED_UNSETTLED","investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","replay_authorized":false,"execution_authorized":false}'::jsonb
      AND r.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((r.interrupted_evidence_failure_v1-'receipt_sha256'::text)::text,'UTF8')),'hex')
      AND r.interrupted_evidence_failure_v1->>'release_claim_id'=c.claim_id::text
      AND i.source_evidence->>'original_work_id'=q.runtime_scope->>'original_work_id'
      AND i.source_evidence->>'source_ref'=q.runtime_scope->>'source_ref'
      AND c.activation_dispatch->'interruption_preparation' @> pg_catalog.jsonb_build_object(
       'state','QUEUED','preparation_kind','INTERRUPTED_DIAGNOSTIC_SUCCESSOR','target_commit',q.release_sha,
       'target_deployment',q.deployment,'diagnostic_incident_id',i.incident_id,'diagnostic_evidence_sha256',i.evidence_sha256,
       'interruption_receipt_sha256',r.interrupted_evidence_failure_v1->>'receipt_sha256','execution_authorized',false,'production_changed',false)
      AND c.activation_dispatch->'interruption_preparation'->>'authenticated_at' IS NOT NULL
      AND (c.activation_dispatch->'interruption_preparation'->>'authenticated_at')::timestamptz<=q.prepared_at
    ))
  WHERE NOT q.request_id=ANY(c.visited) AND pg_catalog.cardinality(c.visited)<32
 )
 SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'schema','reality-diagnostic-present-eligibility-v1','status','PAST_PROOF_PRESENT_ACTIVATION_VERIFIED',
  'historical_receipt_sha256',h->>'receipt_sha256','prior_request_id',a.request_id,
  'current_request_id',c.request_id,'current_release_sha',c.release_sha,'current_deployment',c.deployment,
  'current_alias_observed_at',c.provider_alias_observed_at,'observed_release_chain',c.visited,
  'future_completion_required_for_settlement',true,'worker_completion_verified_by_this_receipt',false,
  'historical_outcome_verified',false,'replay_authorized',false,'new_authority_granted',false,
  'execution_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false))->0
 INTO n,result FROM chain c
 WHERE (p_expected_current_sha IS NULL OR c.release_sha=p_expected_current_sha)
  AND (p_expected_current_deployment IS NULL OR c.deployment=p_expected_current_deployment)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>c.provider_alias_observed_at);
 IF n<>1 THEN RETURN NULL;END IF;
 RETURN result||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(
  pg_catalog.sha256(pg_catalog.convert_to(result::text,'UTF8')),'hex'));
END $present_eligibility$;
REVOKE ALL ON FUNCTION reality_internal.read_diagnostic_activation_present_eligibility_v1(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;


-- Preserve the first durable supersession receipt without changing the old
-- delivery state or asserting that its effect never happened. The gate still
-- checks the live durable lineage on every new release.
CREATE OR REPLACE FUNCTION reality_internal.record_diagnostic_activation_supersessions_v1(p_shift_id uuid DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $record_supersession$
DECLARE a record; proof jsonb; n integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'SUPERSESSION_OBSERVER_POSTGRES_REQUIRED';END IF;
 FOR a IN SELECT r.request_id FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE (p_shift_id IS NULL OR r.shift_id=p_shift_id) AND r.state='CLAIMED_ONCE'
   AND r.provider_alias_observed_at IS NULL AND r.activation_dispatch->>'state'='QUEUED'
   AND NOT coalesce(r.activation_dispatch ? 'operational_supersession',false)
  ORDER BY r.prepared_at LIMIT 50 FOR UPDATE SKIP LOCKED
 LOOP
  proof:=reality_internal.read_diagnostic_activation_supersession_v1(a.request_id,NULL,NULL);
  IF proof IS NULL THEN CONTINUE;END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||
   pg_catalog.jsonb_build_object('operational_supersession',proof)
  WHERE request_id=a.request_id AND NOT coalesce(activation_dispatch ? 'operational_supersession',false);
  IF FOUND THEN n:=n+1;END IF;
 END LOOP;
 RETURN n;
END $record_supersession$;
REVOKE ALL ON FUNCTION reality_internal.record_diagnostic_activation_supersessions_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.notify_qualified_benchmark_activation_v1(p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $event$
DECLARE a record; w record; g jsonb; h text; tok text; bypass text; req bigint; stamp timestamptz:=pg_catalog.clock_timestamp(); marker jsonb; issued bigint; signature text; failed_retry_current boolean:=false; prior_marker jsonb; restart_evidence jsonb; restart_digest text; activation_history jsonb:='[]'::jsonb;
BEGIN
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND state='PREPARED' AND expires_at>stamp
 AND approval_receipt_sha256 IS NULL AND claim_id IS NULL AND provider_alias_observed_at IS NULL
 AND (activation_dispatch IS NULL OR (activation_dispatch->>'state'='QUEUED' AND NOT(activation_dispatch ? 'authenticated_at') AND NOT(activation_dispatch ? 'return_observation') AND NOT(activation_dispatch ? 'preauthentication_restart_history')))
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
 prior_marker:=a.activation_dispatch;
 -- An unlogged transport can disappear on a database restart. Under the
 -- same locked packet, prove authentication never committed, the old
 -- signature expired, and the queue/response are absent. This is a fresh
 -- transport for the unchanged qualified packet, not an effect replay.
 IF prior_marker IS NOT NULL THEN
  IF NOT coalesce(prior_marker @> pg_catalog.jsonb_build_object('state','QUEUED','request_id',a.request_id,
    'proposal_fingerprint',a.proposal_fingerprint,'release_sha',a.release_sha,'target_commit',a.release_sha,
    'target_deployment',a.runtime_scope->>'target_deployment_id','production_changed',false,
    'activation_proven',false,'worker_dispatched_proven',false),false)
   OR coalesce(prior_marker->>'issued_at','') !~ '^[0-9]{1,18}$'
   OR coalesce(prior_marker->>'network_request_id','') !~ '^[1-9][0-9]{0,17}$'
   OR prior_marker->>'queued_at' IS NULL
   OR extract(epoch FROM stamp)<=(prior_marker->>'issued_at')::bigint+120
   OR pg_catalog.pg_postmaster_start_time()<=(prior_marker->>'queued_at')::timestamptz
   OR EXISTS(SELECT 1 FROM net.http_request_queue x WHERE x.id=(prior_marker->>'network_request_id')::bigint)
   OR EXISTS(SELECT 1 FROM net._http_response x WHERE x.id=(prior_marker->>'network_request_id')::bigint AND x.created>=(prior_marker->>'queued_at')::timestamptz)
  THEN RETURN pg_catalog.jsonb_build_object('state','NO_CURRENT_UNDISPATCHED_QUALIFIED_PACKET');END IF;
 END IF;
 -- Serialise competing release events for the same stable alias. A prior
 -- unresolved provider delivery must be reconciled, not overtaken.
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
 OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 prior
  WHERE prior.scheduled_alias=a.scheduled_alias AND prior.request_id<>a.request_id
   AND prior.activation_dispatch->>'state' IN ('CLAIMED_FOR_QUEUE','QUEUED','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY')
   AND prior.provider_alias_observed_at IS NULL
   AND reality_internal.read_diagnostic_activation_present_eligibility_v1(prior.request_id,a.previous_release_sha,a.runtime_scope->>'rollback_previous_deployment_id') IS NULL
   -- A terminal, earlier diagnostic request with a later independently
   -- observed same-original alias is no longer the current alias fence.
   -- Never rewrite its historical outcome or permit replay.
   AND NOT (prior.state='CLAIMED_ONCE' AND prior.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
    AND prior.runtime_scope->>'diagnostic_only'='true'
    AND EXISTS(SELECT 1 FROM net._http_response hret
     JOIN reality_internal.governed_worker_release_approvals_v1 observed
      ON observed.scheduled_alias=prior.scheduled_alias AND observed.owner_id=prior.owner_id AND observed.shift_id=prior.shift_id
       AND observed.capability_key=prior.capability_key AND observed.state='CLAIMED_ONCE'
       AND observed.runtime_scope->>'diagnostic_only'='true'
       AND observed.runtime_scope->>'original_work_id'=prior.runtime_scope->>'original_work_id'
       AND observed.runtime_scope->>'source_ref'=prior.runtime_scope->>'source_ref'
       AND observed.runtime_scope->>'diagnostic_evidence_sha256'=prior.runtime_scope->>'diagnostic_evidence_sha256'
       AND observed.provider_alias_observed_at>hret.created AND observed.prepared_at>hret.created
       AND observed.provider_alias_observed_at>=observed.claimed_at
       AND observed.provider_alias_observed_deployment_id=observed.runtime_scope->>'target_deployment_id'
       AND observed.release_sha=a.previous_release_sha AND observed.release_ref=a.previous_release_ref
       AND observed.runtime_scope->>'target_deployment_id'=a.runtime_scope->>'rollback_previous_deployment_id'
     WHERE hret.id::text=prior.activation_dispatch->>'network_request_id' AND hret.status_code=503
      AND hret.timed_out IS FALSE AND hret.error_msg IS NULL
      AND CASE WHEN hret.content IS JSON THEN hret.content::jsonb->>'status'='GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED' ELSE false END)))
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
 IF a.runtime_scope->>'diagnostic_review_continuation_v1'='true'
  AND a.runtime_scope->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
  AND a.runtime_scope->>'diagnostic_review_receipt_sha256' IS NULL
  AND pg_catalog.to_regprocedure('reality_internal.read_failed_qualifier_diagnostic_retry_v1(uuid)') IS NOT NULL THEN
  SELECT EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
   WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id
    AND i.incident_id::text=a.runtime_scope->>'diagnostic_incident_id'
    AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256' AND i.phase='BLOCKED_NEEDS_EVIDENCE'
    AND EXISTS(
   SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 prior
   CROSS JOIN LATERAL (SELECT reality_internal.read_failed_qualifier_diagnostic_retry_v1(prior.claim_id) AS proof) p
   WHERE prior.owner_id=a.owner_id AND prior.shift_id=a.shift_id AND prior.scheduled_alias=a.scheduled_alias
    AND prior.state='CLAIMED_ONCE' AND prior.capability_key=a.capability_key
    AND prior.release_sha=a.previous_release_sha AND prior.release_ref=a.previous_release_ref
    AND prior.provider_alias_observed_at IS NOT NULL
    AND prior.provider_alias_observed_deployment_id=a.runtime_scope->>'rollback_previous_deployment_id'
    AND prior.release_sha<>a.release_sha AND prior.runtime_scope->>'target_deployment_id'<>a.runtime_scope->>'target_deployment_id'
    AND p.proof->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
    AND p.proof->>'diagnostic_incident_id'=i.incident_id::text
    AND p.proof->>'diagnostic_evidence_sha256'=i.evidence_sha256
    AND p.proof->>'original_work_id'=a.runtime_scope->>'original_work_id'
    AND p.proof->>'source_ref'=a.runtime_scope->>'source_ref'
    AND p.proof->>'continuity_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
    AND p.proof->>'continuity_revision'=a.runtime_scope->>'continuity_revision'
    AND p.proof @> '{"diagnostic_only":true,"execution_authorized":false,"replay_authorized":false,"new_attempt_authorized":false,"production_changed":false}'::jsonb
    AND prior.activation_dispatch->'diagnostic_retry_preparation' @> pg_catalog.jsonb_build_object(
     'state','QUEUED','preparation_kind','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY','target_commit',a.release_sha,
     'target_deployment',a.runtime_scope->>'target_deployment_id','diagnostic_incident_id',i.incident_id,
     'diagnostic_evidence_sha256',i.evidence_sha256,'retry_receipt_sha256',p.proof->>'receipt_sha256',
     'grant_receipt_sha256',g->>'grant_receipt_sha256','execution_authorized',false,'production_changed',false)
    AND (prior.activation_dispatch->'diagnostic_retry_preparation'->>'authenticated_at')::timestamptz<=a.prepared_at
    AND a.prepared_at>(p.proof->'last_investigation_failure'->>'failed_at')::timestamptz
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=prior.scheduled_alias AND newer.provider_alias_observed_at>prior.provider_alias_observed_at)
  )) INTO failed_retry_current;
 END IF;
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
 AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256'
 AND (i.phase='DETECTED' OR (i.phase='BLOCKED_NEEDS_EVIDENCE' AND failed_retry_current) OR (i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  AND a.runtime_scope->>'diagnostic_review_continuation_v1'='true'
  AND reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
   a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
   a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint)->>'evidence_kind'='QUALIFIER_ARCHITECTURE_DIAGNOSTIC')))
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
 IF prior_marker IS NOT NULL THEN
  -- Retain the existing verifier's source qualification and the exact
  -- standing grant; do not label a provider outcome verified.
  IF prior_marker->>'grant_id' IS DISTINCT FROM g->>'grant_id' THEN
   RETURN pg_catalog.jsonb_build_object('state','ACTIVATION_RESTART_GRANT_MISMATCH');END IF;
  restart_evidence:=pg_catalog.jsonb_build_object('schema','reality-activation-preauthentication-restart-v1',
   'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
   'source_ref',a.runtime_scope->>'source_ref','continuity_root_id',a.runtime_scope->>'continuity_root_id',
   'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
   'request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'release_sha',a.release_sha,
   'target_deployment',a.runtime_scope->>'target_deployment_id','grant_receipt_sha256',g->>'grant_receipt_sha256',
   'network_request_id',prior_marker->>'network_request_id','prior_issued_at',prior_marker->>'issued_at',
   'queued_at',prior_marker->>'queued_at','database_started_at',pg_catalog.pg_postmaster_start_time(),
   'observed_at',stamp,'authentication_commit_observed_absent',true,'previous_signature_expired',true,
   'activation_proven',false,'provider_outcome_verified',false,'investigation_only',true,
   'root_cause_verified',false,'replay_authorized',false,'execution_authorized',false,
   'installation_authorized',false,'production_changed',false,'original_job_completed',false,
   'next_governed_action','FRESH_EXACT_ACTIVATION_TRANSPORT');
  restart_digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(restart_evidence::text,'UTF8')),'hex');
  INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,kind,evidence_key,error_summary,evidence_sha256,source_evidence)
   VALUES(a.owner_id,a.shift_id,'ELIGIBLE_WORK_NO_DISPATCH',pg_catalog.substr(restart_digest,8),
    'Activation transport interrupted before authentication; exact packet preserved and fresh transport qualified without replay.',restart_digest,restart_evidence)
   ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING;
  activation_history:=pg_catalog.jsonb_build_array(prior_marker||pg_catalog.jsonb_build_object('restart_observation',
   restart_evidence||pg_catalog.jsonb_build_object('receipt_sha256',restart_digest)));
 END IF;
 issued:=floor(extract(epoch FROM pg_catalog.clock_timestamp()))::bigint;
 signature:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',
  'SWITCH_EXACT_APPROVED_RELEASE',a.request_id::text,a.proposal_fingerprint,a.release_sha,a.runtime_scope->>'target_deployment_id',issued::text),'UTF8'),
  pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
 marker:=pg_catalog.jsonb_build_object('issued_at',issued,'target_commit',a.release_sha,'target_deployment',a.runtime_scope->>'target_deployment_id','state','CLAIMED_FOR_QUEUE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
 'grant_id',g->>'grant_id','release_sha',a.release_sha,'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
 'claimed_at',stamp,'production_changed',false,'activation_proven',false,'worker_dispatched_proven',false);
 IF prior_marker IS NOT NULL THEN marker:=marker||pg_catalog.jsonb_build_object('preauthentication_restart_history',activation_history,'preauthentication_restart_receipt_sha256',restart_digest);END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=marker WHERE request_id=a.request_id AND state='PREPARED' AND activation_dispatch IS NOT DISTINCT FROM prior_marker;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('state','ACTIVATION_TRANSPORT_ALREADY_CLAIMED');END IF;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:=pg_catalog.jsonb_build_object('intent','SWITCH_EXACT_APPROVED_RELEASE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',signature),
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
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
DECLARE req uuid; predecessor record; current_marker jsonb;
BEGIN
 IF TG_TABLE_NAME='governed_worker_release_approvals_v1' THEN
  -- A previously authenticated controller can return late after a database
  -- restart. Serialize exact reviewed preparation against the same locked
  -- predecessor used by the notifier; do not allow an old or unrelated
  -- target to create a successor packet or cause an activation wake.
  IF NEW.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN
   FOR predecessor IN SELECT a.* FROM reality_internal.governed_worker_release_approvals_v1 a
    WHERE a.request_id<>NEW.request_id AND a.owner_id=NEW.owner_id AND a.shift_id=NEW.shift_id
     AND a.scheduled_alias=NEW.scheduled_alias AND a.state='CLAIMED_ONCE'
     AND a.runtime_scope->>'original_work_id'=NEW.runtime_scope->>'original_work_id'
     AND a.runtime_scope->>'source_ref'=NEW.runtime_scope->>'source_ref'
     AND a.activation_dispatch->'review_preparation'->>'diagnostic_review_receipt_sha256'=NEW.runtime_scope->>'diagnostic_review_receipt_sha256'
     AND (a.activation_dispatch->'review_preparation' ? 'restart_gap_observation'
       OR a.activation_dispatch->'review_preparation' ? 'restart_reconciliation_receipt_sha256')
    FOR UPDATE OF a
   LOOP
    current_marker:=predecessor.activation_dispatch->'review_preparation';
    IF coalesce(current_marker->>'restart_reconciliation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
     OR current_marker->>'state' IS DISTINCT FROM 'QUEUED'
     OR current_marker->>'authenticated_at' IS NULL
     OR current_marker->>'target_commit' IS DISTINCT FROM NEW.release_sha
     OR current_marker->>'target_deployment' IS DISTINCT FROM NEW.runtime_scope->>'target_deployment_id'
     OR predecessor.release_sha IS DISTINCT FROM NEW.previous_release_sha
     OR predecessor.release_ref IS DISTINCT FROM NEW.previous_release_ref
     OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(predecessor.activation_dispatch->'review_preparation_history','[]'::jsonb)) AS prior_marker
       WHERE prior_marker->'restart_gap_observation'->>'receipt_sha256'=current_marker->>'restart_reconciliation_receipt_sha256'
        AND prior_marker->'return_observation'->>'status'='FRESH_PREPARATION_ONLY_FENCED'
        AND prior_marker->'return_observation'->>'restart_receipt_sha256'=current_marker->>'restart_reconciliation_receipt_sha256')
     OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 other
       WHERE other.request_id<>NEW.request_id AND other.owner_id=NEW.owner_id AND other.shift_id=NEW.shift_id
        AND other.scheduled_alias=NEW.scheduled_alias AND other.state<>'EXPIRED_UNAPPROVED'
        AND other.runtime_scope->>'diagnostic_test_preparation_v1'='true'
        AND other.runtime_scope->>'original_work_id'=NEW.runtime_scope->>'original_work_id'
        AND other.runtime_scope->>'source_ref'=NEW.runtime_scope->>'source_ref'
        AND other.runtime_scope->>'diagnostic_review_receipt_sha256'=NEW.runtime_scope->>'diagnostic_review_receipt_sha256')
    THEN RAISE EXCEPTION 'DIAGNOSTIC_RESTART_PREPARATION_FRONTIER_FENCE';END IF;
   END LOOP;
  END IF;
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

   AND r.runtime_scope->>'continuity_head_sha256'~'^sha256:[a-f0-9]{64}
REVOKE ALL ON FUNCTION reality_internal.observe_qualified_benchmark_activation_returns_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Existing Recovery Qualifier's independent control-plane diagnostic adapter.
-- An observation does not need a worker lease to be classified, and does not
-- confer an execution, credential mutation, alias write or replay permission.
CREATE OR REPLACE FUNCTION reality_internal.qualify_operational_activation_recovery_v1(p_shift_id uuid DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $qualify_return$
DECLARE a record; ev jsonb; q jsonb; kind text; action text; token_configured boolean; n integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'OPERATIONAL_RECOVERY_QUALIFIER_POSTGRES_REQUIRED';END IF;
 FOR a IN SELECT r.*,i.incident_id,i.source_evidence AS incident_evidence,i.evidence_sha256 AS incident_digest
  FROM reality_internal.governed_worker_release_approvals_v1 r
  JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=r.owner_id AND i.shift_id=r.shift_id
   AND i.evidence_sha256=r.activation_dispatch->'return_observation'->>'evidence_sha256'
  JOIN reality_internal.governed_employee_shifts_v1 s ON s.owner_id=r.owner_id AND s.shift_id=r.shift_id
  JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.owner_id=r.owner_id AND w.shift_id=r.shift_id
    AND w.plan_fingerprint=s.plan_fingerprint AND w.plan_fingerprint=r.runtime_scope->>'plan_fingerprint'
  WHERE (p_shift_id IS NULL OR r.shift_id=p_shift_id)
   AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
   AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
   AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) item WHERE item->>'source_ref'=r.runtime_scope->>'source_ref')
   AND i.phase IN ('DETECTED','BLOCKED_NEEDS_EVIDENCE')
   AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND r.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND r.activation_dispatch->>'state'='QUEUED'
   AND r.activation_dispatch ? 'return_observation' AND NOT(r.activation_dispatch ? 'recovery_qualification')
   AND r.claim_id IS NULL AND r.approval_receipt_sha256 IS NULL AND r.provider_alias_observed_at IS NULL
   AND i.source_evidence @> '{"schema":"reality-operational-provider-return-v1","investigation_only":true,"root_cause_verified":false,"replay_authorized":false,"execution_authorized":false,"installation_authorized":false,"production_changed":false,"original_job_completed":false,"activation_proven":false}'::jsonb
   AND i.source_evidence->>'owner_id'=r.owner_id::text AND i.source_evidence->>'shift_id'=r.shift_id::text
   AND i.source_evidence->>'original_work_id'=r.runtime_scope->>'original_work_id'
   AND i.source_evidence->>'source_ref'=r.runtime_scope->>'source_ref'
   AND i.source_evidence->>'request_id'=r.request_id::text
   AND i.source_evidence->>'proposal_fingerprint'=r.proposal_fingerprint
   AND i.source_evidence->>'release_sha'=r.release_sha
   AND i.source_evidence->>'network_request_id'=r.activation_dispatch->>'network_request_id'
   AND i.source_evidence=((r.activation_dispatch->'return_observation')-'evidence_sha256'::text)
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
  ORDER BY r.expires_at LIMIT 50 FOR UPDATE OF r SKIP LOCKED
 LOOP
  ev:=a.incident_evidence;
  -- Classify the existing immutable evidence, including legacy observations.
  -- Only bounded fixed codes leave this adapter; raw transport text and
  -- credentials never enter the qualifier, employee context or user projection.
  kind:=CASE WHEN ev->>'blocker_code'='GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED' THEN 'AUTHENTICATION_REJECTED'
    WHEN ev->>'failure_classification' IN ('AUTHENTICATION_REJECTED','ACCESS_DENIED','RATE_LIMITED','TRANSPORT_TIMEOUT','TRANSPORT_FAILURE','PROVIDER_UNAVAILABLE','PROVIDER_REQUEST_REJECTED')
     THEN ev->>'failure_classification' ELSE 'INDETERMINATE' END;
  action:=CASE kind WHEN 'AUTHENTICATION_REJECTED' THEN 'VERIFY_BOUND_PROVIDER_CREDENTIAL'
    WHEN 'ACCESS_DENIED' THEN 'VERIFY_PROVIDER_TOKEN_SCOPE_AND_RESOURCE_ACCESS'
    WHEN 'RATE_LIMITED' THEN 'READ_PROVIDER_RATE_LIMIT_AND_RECONCILE_NO_REPLAY'
    ELSE 'RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY' END;
  token_configured:=NULL;
  IF kind='AUTHENTICATION_REJECTED' THEN
   SELECT count(*)=1 AND coalesce(pg_catalog.bool_and(decrypted_secret~'^[a-f0-9]{64}$'),false)
    INTO token_configured FROM vault.decrypted_secrets WHERE name='reality_final_loop_release_operator_token_v1';
  END IF;
  q:=pg_catalog.jsonb_build_object('schema','reality-operational-recovery-qualification-v1',
   'status','QUALIFIED_INDEPENDENT_CONTROL_PLANE_INVESTIGATION','owner_id',a.owner_id,'shift_id',a.shift_id,
   'original_work_id',ev->>'original_work_id','source_ref',ev->>'source_ref','incident_id',a.incident_id,
   'request_id',a.request_id,'source_evidence_sha256',a.incident_digest,
   'classification',kind,'next_governed_action',action,
   'existing_diagnostic_boundary','INDEPENDENT_RELEASE_CONTROL_PLANE',
   'source_credential_configured',token_configured,'target_credential_binding_verified',false,
   'investigation_worker_required',false,'provider_effect_verified',false,
   'root_cause_verified',false,'replay_authorized',false,'execution_authorized',false,
   'installation_authorized',false,'production_changed',false,'original_job_completed',false);
  q:=q||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(q::text,'UTF8')),'hex'),'qualified_at',pg_catalog.clock_timestamp());
  UPDATE reality_internal.governed_worker_release_approvals_v1
   SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_qualification',q)
   WHERE request_id=a.request_id AND NOT(activation_dispatch ? 'recovery_qualification');
  n:=n+1;
 END LOOP;
 RETURN n;
END $qualify_return$;
REVOKE ALL ON FUNCTION reality_internal.qualify_operational_activation_recovery_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Reuse the existing Vault-bound operator credential without copying it to
-- Vercel or exposing it to the model. The signed transport is purpose-bound
-- to one exact durable packet, immutable deployment and fresh delivery.
CREATE OR REPLACE FUNCTION reality_internal.verify_benchmark_release_transport_v1(p_message text,p_signature text)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path='' AS $transport_verify$
 SELECT count(*)=1 AND coalesce(pg_catalog.bool_and(
  decrypted_secret~'^[a-f0-9]{64}$' AND p_signature~'^[a-f0-9]{64}$' AND
  pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(p_message,'UTF8'),pg_catalog.convert_to(decrypted_secret,'UTF8'),'sha256'),'hex')=p_signature),false)
 FROM vault.decrypted_secrets WHERE name='reality_final_loop_release_operator_token_v1';
$transport_verify$;
REVOKE ALL ON FUNCTION reality_internal.verify_benchmark_release_transport_v1(text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.verify_benchmark_release_transport_v1(text,text) TO service_role;

-- The standing owner grant is a scope boundary, not a permission to replay
-- the old packet. Recovery does not require the old qualification to remain
-- fresh: the successor must independently qualify again before any effect.
CREATE OR REPLACE FUNCTION reality_internal.benchmark_rejected_delivery_current_v1(p_request_id uuid)
RETURNS boolean LANGUAGE sql SET search_path='' AS $rejected_current$
 SELECT EXISTS(
  SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=a.shift_id AND s.owner_id=a.owner_id
  JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id AND w.plan_fingerprint=s.plan_fingerprint
  JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=a.owner_id AND i.shift_id=a.shift_id
   AND i.evidence_sha256=a.activation_dispatch->'return_observation'->>'evidence_sha256'
  CROSS JOIN LATERAL (SELECT w.benchmark_activation_delegation_history->-1 AS g) gr
  WHERE a.request_id=p_request_id AND a.state IN ('PREPARED','EXPIRED_UNAPPROVED')
   AND a.claim_id IS NULL AND a.approval_receipt_sha256 IS NULL AND a.provider_alias_observed_at IS NULL
   AND a.expires_at<=pg_catalog.clock_timestamp()
   AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND a.activation_dispatch->>'state'='QUEUED'
   AND a.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND a.runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
   AND i.phase IN ('DETECTED','BLOCKED_NEEDS_EVIDENCE')
   AND i.source_evidence=((a.activation_dispatch->'return_observation')-'evidence_sha256'::text)
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND i.source_evidence->>'blocker_code'='GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED'
   AND i.source_evidence->>'request_id'=a.request_id::text
   AND i.source_evidence->>'original_work_id'=a.runtime_scope->>'original_work_id'
   AND i.source_evidence->>'source_ref'=a.runtime_scope->>'source_ref'
   AND i.source_evidence->>'proposal_fingerprint'=a.proposal_fingerprint
   AND i.source_evidence->>'release_sha'=a.release_sha
   AND a.activation_dispatch->'recovery_qualification'->>'status'='QUALIFIED_INDEPENDENT_CONTROL_PLANE_INVESTIGATION'
   AND a.activation_dispatch->'recovery_qualification'->>'source_evidence_sha256'=i.evidence_sha256
   AND a.activation_dispatch->'recovery_qualification'->>'incident_id'=i.incident_id::text
   AND a.activation_dispatch->'recovery_qualification'->>'receipt_sha256'=
    'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(((a.activation_dispatch->'recovery_qualification')-'receipt_sha256'::text-'qualified_at'::text)::text,'UTF8')),'hex')
   AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
   AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   AND gr.g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
     'owner_id',a.owner_id,'shift_id',a.shift_id,'plan_fingerprint',w.plan_fingerprint,
     'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
     'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false)
   AND (gr.g->>'expires_at')::timestamptz>pg_catalog.clock_timestamp()
   AND gr.g->>'grant_receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((gr.g-'grant_receipt_sha256')::text,'UTF8')),'hex')
   AND gr.g->>'source_scope_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=a.runtime_scope->>'source_ref')
   AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 consent WHERE consent.request_id::text=gr.g->>'consent_request_id'
     AND consent.owner_id=a.owner_id AND consent.shift_id=a.shift_id AND consent.proposal_fingerprint=gr.g->>'consent_proposal_fingerprint')
 );
$rejected_current$;
REVOKE ALL ON FUNCTION reality_internal.benchmark_rejected_delivery_current_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.benchmark_rejected_delivery_current_v1(uuid) TO service_role;

-- The existing watchdog can initiate the independent controller even when
-- the signed worker is unavailable. Pin selection is separately verified,
-- benchmark-only configuration, never a model-provided URL or authority.
CREATE OR REPLACE FUNCTION reality_internal.notify_qualified_benchmark_recovery_v1()
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $recover_notify$
DECLARE a record; h record; pin jsonb; marker jsonb; body jsonb; observation jsonb; history jsonb; prior_target text; pre_effect boolean; tok text; bypass text; issued bigint; signature text; req bigint; n integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'RECOVERY_TRANSPORT_POSTGRES_REQUIRED';END IF;
 FOR a IN SELECT r.* FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE r.activation_dispatch ? 'recovery_target'
   AND reality_internal.benchmark_rejected_delivery_current_v1(r.request_id)
  ORDER BY r.prepared_at LIMIT 10 FOR UPDATE OF r SKIP LOCKED
 LOOP
  pin:=a.activation_dispatch->'recovery_target';
  IF NOT coalesce(pin @> '{"benchmark_only":true,"independent_ci_verified":true,"ready_preview_verified":true}'::jsonb,false)
   OR coalesce(pin->>'host','')!~'^reality-[a-z0-9]+-maloney2323-5310s-projects[.]vercel[.]app$'
   OR coalesce(pin->>'deployment_id','')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
   OR coalesce(pin->>'commit','')!~'^[a-f0-9]{40}$'
   OR pin->>'branch' IS DISTINCT FROM a.release_ref OR pin->>'host'=a.scheduled_alias
   OR pin->>'deployment_id'=a.runtime_scope->>'target_deployment_id'
   OR NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
   OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
     AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp())
  THEN CONTINUE;END IF;
  -- Every terminal transport return is part of the same original recovery.
  -- Preserve the previous attempt and the exact returned facts, rather than
  -- leaving an authenticated but rejected diagnostic indefinitely queued.
  marker:=a.activation_dispatch->'recovery_transport';
  history:=coalesce(a.activation_dispatch->'recovery_transport_history','[]'::jsonb);
  IF marker IS NOT NULL THEN
   IF marker->>'state'<>'QUEUED' OR coalesce(marker->>'network_request_id','')!~'^[0-9]{1,18}$'
     OR marker->>'queued_at' IS NULL THEN CONTINUE;END IF;
   SELECT * INTO h FROM net._http_response WHERE id=(marker->>'network_request_id')::bigint
    AND created>=(marker->>'queued_at')::timestamptz
    AND created<=(marker->>'queued_at')::timestamptz+interval '3 minutes';
   IF NOT FOUND THEN CONTINUE;END IF;
   BEGIN body:=h.content::jsonb; EXCEPTION WHEN invalid_text_representation THEN body:=NULL;END;
   pre_effect:=coalesce(h.status_code=409 AND h.timed_out IS FALSE AND h.error_msg IS NULL
    AND marker->>'authenticated_at' IS NOT NULL
    AND body @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb
    AND coalesce(body->>'qualification_status','')~'^[A-Z][A-Z0-9_]{3,110}$',false);
   observation:=pg_catalog.jsonb_build_object('schema','reality-operational-recovery-return-v1','request_id',a.request_id,
    'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
    'recovery_qualification_sha256',a.activation_dispatch->'recovery_qualification'->>'receipt_sha256',
    'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
    'network_request_id',h.id,'observed_at',h.created,'provider_http_status',h.status_code,
    'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(coalesce(h.content,''),'UTF8')),'hex'),
    'status',CASE WHEN pre_effect THEN 'QUALIFICATION_REJECTED_BEFORE_RELEASE_EFFECT' ELSE 'RECOVERY_RETURN_EFFECT_UNVERIFIED' END,
    'qualification_status',CASE WHEN pre_effect THEN body->>'qualification_status' ELSE NULL END,
    'next_governed_action',CASE WHEN pre_effect THEN 'REQUALIFY_CORRECTED_EXISTING_PROVIDER_PATH' ELSE 'RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY' END,
    'prior_diagnostic_delivery_effect_verified_absent',pre_effect,'execution_authorized',false,'replay_authorized',false,'production_changed',false,'original_job_completed',false);
   observation:=observation||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(observation::text,'UTF8')),'hex'));
   IF NOT(marker ? 'return_observation') THEN
    marker:=marker||pg_catalog.jsonb_build_object('return_observation',observation);
    UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker)
     WHERE request_id=a.request_id;
   ELSIF marker->'return_observation' IS DISTINCT FROM observation THEN CONTINUE;END IF;
   -- A different independently qualified preview is a fresh diagnostic
   -- continuation, not replay of the rejected controller delivery.
   -- The unresolved original activation fence remains intact. No mutation
   -- can be attempted if the previous transport's effect is uncertain.
   IF NOT pre_effect OR pin->>'commit'=marker->>'target_commit' OR pin->>'deployment_id'=marker->>'target_deployment'
    OR coalesce(pin->>'verified_at','')='' OR (pin->>'verified_at')::timestamptz<=h.created
    OR pg_catalog.jsonb_typeof(history)<>'array' OR pg_catalog.jsonb_array_length(history)>=2
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) item WHERE item->>'target_commit'=pin->>'commit' OR item->>'target_deployment'=pin->>'deployment_id')
   THEN CONTINUE;END IF;
   history:=history||pg_catalog.jsonb_build_array(marker);
   UPDATE reality_internal.governed_worker_release_approvals_v1
    SET activation_dispatch=(activation_dispatch-'recovery_transport'::text)||pg_catalog.jsonb_build_object('recovery_transport_history',history)
    WHERE request_id=a.request_id AND activation_dispatch->'recovery_transport'=marker;
   IF NOT FOUND THEN CONTINUE;END IF;
  END IF;
  SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
         max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
   INTO tok,bypass FROM vault.decrypted_secrets WHERE name IN ('reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
  IF coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN CONTINUE;END IF;
  issued:=floor(extract(epoch FROM pg_catalog.clock_timestamp()))::bigint;
  signature:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',
   'RECOVER_REJECTED_DIAGNOSTIC_RELEASE',a.request_id::text,a.proposal_fingerprint,pin->>'commit',pin->>'deployment_id',issued::text),'UTF8'),
   pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
  marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','issued_at',issued,'target_commit',pin->>'commit','target_deployment',pin->>'deployment_id',
    'replay_authorized',false,'execution_authorized',false,'production_changed',false);
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker)
   WHERE request_id=a.request_id AND NOT(activation_dispatch ? 'recovery_transport');
  IF NOT FOUND THEN CONTINUE;END IF;
  BEGIN
   req:=net.http_post(url:='https://'||(pin->>'host')||'/api/reality/governed-worker-release-control-plane',
    body:=pg_catalog.jsonb_build_object('intent','RECOVER_REJECTED_DIAGNOSTIC_RELEASE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',signature),
    headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
      CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
    timeout_milliseconds:=65000);
   IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'RECOVERY_QUEUE_UNVERIFIED';END IF;
   marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',pg_catalog.clock_timestamp());
  EXCEPTION WHEN OTHERS THEN marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');END;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker)
   WHERE request_id=a.request_id;
  n:=n+1;
 END LOOP;
 -- Reconcile only a still-current exact prepared packet. The existing
 -- notifier owns the locked no-authentication proof and grant checks.
 FOR a IN SELECT r.request_id FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE r.state='PREPARED' AND r.expires_at>pg_catalog.clock_timestamp()
   AND r.claim_id IS NULL AND r.approval_receipt_sha256 IS NULL AND r.provider_alias_observed_at IS NULL
   AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND r.runtime_scope->>'diagnostic_only'='true'
   AND r.activation_dispatch->>'state'='QUEUED'
   AND NOT(r.activation_dispatch ? 'authenticated_at')
   AND NOT(r.activation_dispatch ? 'preauthentication_restart_history')
   AND r.activation_dispatch->>'queued_at' IS NOT NULL
   AND (r.activation_dispatch->>'queued_at')::timestamptz<pg_catalog.pg_postmaster_start_time()
  ORDER BY r.prepared_at LIMIT 10
 LOOP
  BEGIN
   IF reality_internal.notify_qualified_benchmark_activation_v1(a.request_id)->>'state'='QUEUED' THEN n:=n+1;END IF;
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'ACTIVATION_RESTART_RECONCILIATION_PENDING SQLSTATE=%',SQLSTATE;END;
 END LOOP;
 -- The existing watchdog is also the missed-preparation recovery boundary.
 -- Reuse the latest independently observed diagnostic release and its
 -- immutable receipt; the preparation adapter owns all exact grant checks.
 IF pg_catalog.to_regprocedure('reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid)') IS NOT NULL THEN
  FOR a IN SELECT r.request_id FROM reality_internal.governed_worker_release_approvals_v1 r
   WHERE r.state='CLAIMED_ONCE' AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
    AND r.runtime_scope->>'diagnostic_only'='true'
    -- A failed test-preparation worker can also have a new diagnostic incident.
    -- The preparation reader, not the prior capability type, qualifies it.
    AND r.provider_alias_observed_at IS NOT NULL
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
      WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.provider_alias_observed_at)
   ORDER BY r.provider_alias_observed_at DESC LIMIT 10
  LOOP
   BEGIN
    IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(a.request_id) IS NOT NULL THEN n:=n+1;END IF;
   EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'DIAGNOSTIC_REVIEW_PREPARATION_PENDING_DURABLE_EVIDENCE_RETAINED SQLSTATE=%',SQLSTATE;
   END;
  END LOOP;
 END IF;
 RETURN n;
END $recover_notify$;
REVOKE ALL ON FUNCTION reality_internal.notify_qualified_benchmark_recovery_v1() FROM PUBLIC,anon,authenticated,service_role;


-- Preparation-only continuation of a completed diagnostic on the existing
-- release ledger. The standing grant, signed run, current evidence and
-- exact original are independently checked. No new authority is created.
CREATE OR REPLACE FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $review_prepare_read$
DECLARE a record; w record; g jsonb; evidence jsonb; d jsonb; interruption jsonb; failed_retry jsonb;
BEGIN
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_request_id AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL
  AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND r.provider_alias_observed_at IS NOT NULL
  AND r.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND r.runtime_scope->>'target_deployment_id'~'^dpl_[A-Za-z0-9_-]{8,75}$'
  AND r.release_sha~'^[a-f0-9]{40}$' AND r.release_ref~'^[A-Za-z0-9][A-Za-z0-9/_-]{3,145}$'
  AND r.runtime_scope->>'owner_id'=r.owner_id::text AND r.runtime_scope->>'shift_id'=r.shift_id::text
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE x.shift_id=a.shift_id AND x.owner_id=a.owner_id AND x.state='ACTIVE'
  AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
  AND x.plan_fingerprint=a.runtime_scope->>'plan_fingerprint'
  AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL AND s.planned_start_at<=clock_timestamp() AND s.planned_end_at>clock_timestamp();
 IF NOT FOUND THEN RETURN NULL;END IF;
 g:=w.benchmark_activation_delegation_history->-1;
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
  'owner_id',a.owner_id,'shift_id',a.shift_id,'plan_fingerprint',w.plan_fingerprint,
  'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
  'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false),false)
  OR (g->>'expires_at')::timestamptz<=clock_timestamp()
  OR g->>'grant_receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((g-'grant_receipt_sha256')::text,'UTF8')),'hex')
  OR g->>'source_scope_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=a.runtime_scope->>'source_ref')
  OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 c
   WHERE c.request_id::text=g->>'consent_request_id' AND c.owner_id=a.owner_id AND c.shift_id=a.shift_id
    AND c.proposal_fingerprint=g->>'consent_proposal_fingerprint' AND a.prepared_at>=c.prepared_at)
  THEN RETURN NULL;END IF;

 -- A fresh interruption is a new exact preparation demand, not a completed investigation.
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true' THEN
  SELECT i.source_evidence->'interrupted_operation_receipt' INTO interruption
  FROM reality_internal.owner_shift_continuity_incidents_v1 i
  JOIN reality_internal.signed_worker_actual_runs_v1 run
   ON run.run_id::text=i.source_evidence->'interrupted_operation_receipt'->>'run_id'
   AND run.status='FAILED' AND run.finished_at IS NOT NULL
   AND run.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
   AND wake.owner_id=i.owner_id AND wake.shift_id=i.shift_id AND wake.release_claim_id=a.claim_id
   AND wake.running_release_sha=a.release_sha AND wake.release_receipt_sha256=run.interrupted_evidence_failure_v1->>'release_receipt_sha256'
  WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.incident_id::text=d->>'diagnostic_incident_id'
   AND i.phase='DETECTED' AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
   AND i.evidence_sha256=d->>'diagnostic_evidence_sha256'
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND i.source_evidence @> '{"blocker_code":"LEASE_EXPIRED_UNSETTLED","investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","provider_outcome_verified":false,"provider_nonexecution_verified":false,"replay_authorized":false,"execution_authorized":false,"installation_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb
   AND i.source_evidence->>'original_work_id'=d->>'original_work_id' AND i.source_evidence->>'source_ref'=d->>'source_ref'
   AND run.interrupted_evidence_failure_v1->>'release_claim_id'=a.claim_id::text
   AND run.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((run.interrupted_evidence_failure_v1-'receipt_sha256'::text)::text,'UTF8')),'hex');
  IF interruption IS NOT NULL AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
   WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
    AND p.capability_key=a.capability_key AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
    AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
    AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','INTERRUPTED_DIAGNOSTIC_SUCCESSOR',
    'interruption_receipt_sha256',interruption->>'receipt_sha256','grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
  RETURN NULL;
 END IF;
 -- A failed claimed investigation is neither a fresh interruption nor a
 -- successful review. Reuse the existing preparation transport with its
 -- own receipt and one-use marker, without resetting the attempt budget.
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
  'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
 AND pg_catalog.to_regprocedure('reality_internal.read_failed_qualifier_diagnostic_retry_v1(uuid)') IS NOT NULL THEN
  failed_retry:=reality_internal.read_failed_qualifier_diagnostic_retry_v1(a.claim_id);
  IF failed_retry->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.capability_key=a.capability_key AND p.request_id<>a.request_id AND p.prepared_at>a.prepared_at
     AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
     AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY',
    'retry_receipt_sha256',failed_retry->>'receipt_sha256',
    'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
 END IF;
 IF a.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN RETURN NULL;END IF;
 IF a.runtime_scope->>'diagnostic_review_continuation_v1'='true' THEN
  IF pg_catalog.to_regprocedure('reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text)') IS NULL THEN RETURN NULL;END IF;
  evidence:=reality_internal.read_qualified_diagnostic_test_scope_v1(a.shift_id,a.runtime_scope->>'original_work_id',NULL);
  d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
  IF NOT coalesce(d @> pg_catalog.jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY',
    'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref',
    'original_work_id',a.runtime_scope->>'original_work_id','diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
    'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256','continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
    'continuity_revision',a.runtime_scope->'continuity_revision','diagnostic_test_preparation_v1',true,
    'diagnostic_review_receipt_sha256',evidence->>'review_receipt_sha256'),false)
   OR evidence->>'status' IS DISTINCT FROM 'EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED'
   OR evidence->>'grant_receipt_sha256' IS DISTINCT FROM g->>'grant_receipt_sha256'
   OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.runtime_scope->>'diagnostic_test_preparation_v1'='true'
     AND p.runtime_scope->>'diagnostic_review_receipt_sha256'=evidence->>'review_receipt_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
   THEN RETURN NULL;END IF;
  RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
   'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
   'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
 END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
  a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
  a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint);
 IF evidence->>'evidence_kind' IS DISTINCT FROM 'QUALIFIER_ARCHITECTURE_DIAGNOSTIC'
  OR evidence->>'incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
  OR evidence->>'review_predecessor_receipt_sha256' IS DISTINCT FROM a.runtime_scope->>'diagnostic_evidence_sha256'
  OR coalesce(evidence->>'investigation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 i WHERE i.incident_id=(evidence->>'incident_id')::uuid)
  THEN RETURN NULL;END IF;
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF d->>'status' IS DISTINCT FROM 'EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY'
  OR d->>'owner_id' IS DISTINCT FROM a.owner_id::text OR d->>'shift_id' IS DISTINCT FROM a.shift_id::text
  OR d->>'original_work_id' IS DISTINCT FROM a.runtime_scope->>'original_work_id'
  OR d->>'source_ref' IS DISTINCT FROM a.runtime_scope->>'source_ref'
  OR d->>'diagnostic_incident_id' IS DISTINCT FROM evidence->>'incident_id'
  OR d->>'diagnostic_evidence_sha256' IS DISTINCT FROM evidence->>'review_predecessor_receipt_sha256'
  OR d->>'qualifier_receipt_sha256' IS DISTINCT FROM evidence->>'qualifier_receipt_sha256'
  OR d->>'continuity_head_sha256' IS DISTINCT FROM a.runtime_scope->>'continuity_head_sha256'
  OR d->>'continuity_revision' IS DISTINCT FROM a.runtime_scope->>'continuity_revision'
  OR NOT coalesce(d @> '{"diagnostic_only":true,"read_only":true,"execution_authorized":false,"installation_authorized":false,"replay_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb,false)
  THEN RETURN NULL;END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.capability_key=a.capability_key AND p.runtime_scope->>'original_work_id'=d->>'original_work_id'
   AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
   AND p.runtime_scope->>'diagnostic_review_continuation_v1'='true'
   AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
  THEN RETURN NULL;END IF;
 RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
  'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
  'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
END $review_prepare_read$;
REVOKE ALL ON FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(uuid) TO service_role;

-- The branch-managed preview is a discovery address for PREPARATION ONLY.
-- It can never receive the activation/alias-write transport. The controller
-- independently verifies its immutable deployment, CI and standing grant
-- before the existing exact-packet trigger initiates activation.
CREATE OR REPLACE FUNCTION reality_internal.notify_benchmark_diagnostic_review_preparation_v1(p_request_id uuid)
RETURNS bigint LANGUAGE plpgsql SET search_path='' AS $review_prepare_notify$
DECLARE a record; d jsonb; h text; tok text; bypass text; marker jsonb; history jsonb; hret record; b jsonb; stamp timestamptz:=clock_timestamp(); issued bigint; sig text; req bigint; marker_key text; history_key text; evidence_key text; domain text; preauth_timeout boolean:=false; returned jsonb; restart_receipt jsonb; restart_binding text;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=p_request_id FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL;END IF;
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
  OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at>stamp) THEN RETURN NULL;END IF;
 d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
 IF d IS NULL THEN RETURN NULL;END IF;
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_preparation_preview_host_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
 INTO h,tok,bypass FROM vault.decrypted_secrets WHERE name IN
  ('reality_final_loop_release_preparation_preview_host_v1','reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
 IF coalesce(h,'')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
  OR h=a.scheduled_alias OR coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN RETURN NULL;END IF;
 marker_key:=CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' ELSE 'review_preparation' END;
 evidence_key:=CASE marker_key WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
 history_key:=marker_key||'_history';
 marker:=a.activation_dispatch->marker_key;
 history:=coalesce(a.activation_dispatch->history_key,'[]'::jsonb);
 IF marker IS NOT NULL THEN
  -- A consumed receipt is never reused. A later, independently observed
  -- database restart may reconcile a distinct authenticated interruption
  -- within the existing history limit and the same preparation-only scope.
  -- A terminal authentication timeout may be reconciled before a fresh
  -- preparation-only delivery if the locked marker proves no committed auth.
  IF marker->>'state'<>'QUEUED' OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR (marker->>'queued_at')::timestamptz>stamp-interval '5 minutes'
   OR pg_catalog.jsonb_typeof(history)<>'array' OR pg_catalog.jsonb_array_length(history)>=2 THEN RETURN NULL;END IF;
  SELECT * INTO hret FROM net._http_response WHERE id=(marker->>'network_request_id')::bigint
   AND status_code IN (403,409,503) AND timed_out IS FALSE AND error_msg IS NULL
   AND created>=(marker->>'queued_at')::timestamptz AND created<=(marker->>'queued_at')::timestamptz+interval '2 minutes';
  IF NOT FOUND THEN
   -- A missing unlogged transport return after a restart is an observed
   -- continuity gap, not proof that the authenticated operation did not run.
   -- Preserve the qualified frontier and exact evidence for reconciliation.
   IF marker->>'authenticated_at' IS NOT NULL
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND marker->>'issued_at'~'^[0-9]{1,18}$'
    AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
    AND pg_catalog.pg_postmaster_start_time()>(marker->>'authenticated_at')::timestamptz
    AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
    AND NOT EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    AND NOT EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    AND NOT (marker ? 'restart_gap_observation') THEN
    returned:=pg_catalog.jsonb_build_object(
     'schema','reality-preparation-restart-gap-observation-v1',
     'status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
     'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
     'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
     'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
     'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
     'investigation_receipt_sha256',marker->>'investigation_receipt_sha256',
     'diagnostic_review_receipt_sha256',marker->>'diagnostic_review_receipt_sha256',
     'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
     'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
     'database_started_at',pg_catalog.pg_postmaster_start_time(),'observed_at',stamp,
     'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
     'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
     'replay_authorized',false,'original_job_completed',false,'production_changed',false);
    returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
    UPDATE reality_internal.governed_worker_release_approvals_v1
     SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker||pg_catalog.jsonb_build_object('restart_gap_observation',returned))
     WHERE request_id=a.request_id AND activation_dispatch->marker_key=marker;
   END IF;
   -- Only the exact frozen-test preparation lane can consume a restart
   -- observation. A new preparation is not a replay of the old worker or
   -- an assertion that its provider outcome is known. The existing insert
   -- trigger fences late controller writes to the newly authenticated target.
   restart_receipt:=marker->'restart_gap_observation';
   IF marker_key<>'review_preparation' OR d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
    OR restart_receipt IS NULL
    OR restart_receipt->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=restart_receipt->>'receipt_sha256' OR prior->>'restart_reconciliation_receipt_sha256'=restart_receipt->>'receipt_sha256')
    OR (marker ? 'restart_reconciliation_receipt_sha256' AND NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256' AND prior->'return_observation'->>'status'='FRESH_PREPARATION_ONLY_FENCED' AND prior->'return_observation'->>'restart_receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'))
    OR NOT coalesce(restart_receipt @> pg_catalog.jsonb_build_object(
      'schema','reality-preparation-restart-gap-observation-v1','status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
      'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
      'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
      'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
      'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
      'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
      'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256',
      'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
      'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
      'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
      'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
      'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
    OR restart_receipt->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((restart_receipt-'receipt_sha256')::text,'UTF8')),'hex')
    OR (restart_receipt->>'database_started_at')::timestamptz<=(marker->>'authenticated_at')::timestamptz
    OR (restart_receipt->>'database_started_at')::timestamptz>pg_catalog.pg_postmaster_start_time()
    OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
    OR EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    OR EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
      WHERE successor.request_id<>a.request_id AND successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
       AND successor.scheduled_alias=a.scheduled_alias AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
       AND successor.runtime_scope->>'source_ref'=d->>'source_ref'
       AND successor.runtime_scope->>'diagnostic_review_receipt_sha256'=d->>'diagnostic_review_receipt_sha256')
   THEN RETURN NULL;END IF;
   restart_binding:=restart_receipt->>'receipt_sha256';
   returned:=pg_catalog.jsonb_build_object('schema','reality-preparation-restart-reconciliation-v1',
    'restart_receipt_sha256',restart_binding,'status','FRESH_PREPARATION_ONLY_FENCED',
    'request_id',a.request_id,'reconciled_at',stamp,'successor_packet_observed_absent',true,
    'previous_signature_expired',true,'provider_outcome_verified',false,
    'preparation_only',true,'execution_authorized',false,'installation_authorized',false,
    'replay_authorized',false,'original_job_completed',false,'production_changed',false);
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
  ELSE
  -- A recovered preparation can only advance again on new restart evidence,
  -- not on a potentially reused transient HTTP identity.
  IF marker ? 'restart_reconciliation_receipt_sha256' THEN RETURN NULL;END IF;
  BEGIN b:=hret.content::jsonb; EXCEPTION WHEN invalid_text_representation THEN RETURN NULL;END;
  preauth_timeout:=coalesce(hret.status_code=503
   AND NOT (marker ? 'authenticated_at') AND NOT (marker ? 'target_commit') AND NOT (marker ? 'target_deployment')
   AND marker->>'issued_at'~'^[0-9]{1,18}$'
   AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
   AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
   AND b @> '{"status":"GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED","provider_failure":{"provider":"SUPABASE","operation":"reality_authenticate_benchmark_release_transport_v1","classification":"TIMEOUT","automatic_replay_permitted":false,"effect_reconciliation_required":true},"next_governed_action":"RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
     WHERE successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
      AND successor.scheduled_alias=a.scheduled_alias AND successor.request_id<>a.request_id
      AND successor.prepared_at>=(marker->>'queued_at')::timestamptz
      AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
      AND successor.runtime_scope->>'source_ref'=d->>'source_ref'),false);
  -- The row lock and expired signature fence delayed authentication.
  -- No effect is inferred and no execution is replayed.
  IF NOT preauth_timeout THEN
   IF marker->>'authenticated_at' IS NULL THEN RETURN NULL;END IF;
  IF NOT (
   (hret.status_code=409 AND coalesce(b @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
   OR (hret.status_code=403 AND marker_key='diagnostic_retry_preparation'
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND coalesce(b @> '{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
  ) THEN RETURN NULL;END IF;
  END IF;
  returned:=pg_catalog.jsonb_build_object('http_status',hret.status_code,'observed_at',hret.created,
    'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(hret.content,'UTF8')),'hex'),
    'qualification_status',b->>'qualification_status','release_switch_attempted',false,'execution_authorized',false);
  IF preauth_timeout THEN
   returned:=returned||pg_catalog.jsonb_build_object('schema','reality-preparation-authentication-timeout-reconciliation-v1',
    'request_id',a.request_id,'previous_network_request_id',(marker->>'network_request_id')::bigint,
    'previous_issued_at',(marker->>'issued_at')::bigint,'reconciled_at',stamp,
    'authentication_commit_observed_absent',true,'successor_packet_observed_absent',true,'previous_signature_expired',true,
    'preparation_only',true,'provider_outcome_verified',false,'replay_authorized',false,
    'original_job_completed',false,'production_changed',false);
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
  END IF;
  END IF; -- retained response or independently bound restart observation
  history:=history||pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('return_observation',returned));
 END IF;
 issued:=floor(extract(epoch FROM stamp))::bigint;
 sig:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|',domain,
  'PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR',a.request_id::text,a.proposal_fingerprint,a.release_ref,h,
  d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_evidence_sha256' END,restart_binding,issued::text),'UTF8'),pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
 marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','issued_at',issued,'controller_host',h,'release_ref',a.release_ref,
  evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','grant_receipt_sha256',d->>'grant_receipt_sha256',
  'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END;
 IF restart_binding IS NOT NULL THEN marker:=marker||pg_catalog.jsonb_build_object('restart_reconciliation_receipt_sha256',restart_binding);END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=coalesce(activation_dispatch,'{}'::jsonb)||pg_catalog.jsonb_build_object(marker_key,marker,history_key,history)
 WHERE request_id=a.request_id;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:=pg_catalog.jsonb_build_object('intent','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR','request_id',a.request_id,
    'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',sig),
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
    CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
   timeout_milliseconds:=65000);
  IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'REVIEW_PREPARATION_QUEUE_UNVERIFIED';END IF;
  marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',clock_timestamp());
 EXCEPTION WHEN OTHERS THEN marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');req:=NULL;END;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker)
 WHERE request_id=a.request_id;
 RETURN req;
END $review_prepare_notify$;
REVOKE ALL ON FUNCTION reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_authenticate_benchmark_release_transport_v1(p_request_id uuid,p_proposal_fingerprint text,p_intent text,p_issued_at bigint,p_signature text,p_target_commit text,p_target_deployment text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $authenticate_transport$
DECLARE a record; marker jsonb; is_recovery boolean; msg text; d jsonb; marker_key text; evidence_key text; domain text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RELEASE_TRANSPORT_SERVICE_ONLY';END IF;
 IF p_intent NOT IN ('SWITCH_EXACT_APPROVED_RELEASE','RECOVER_REJECTED_DIAGNOSTIC_RELEASE','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR')
  OR p_request_id IS NULL OR p_issued_at IS NULL OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
  OR coalesce(p_signature,'')!~'^[a-f0-9]{64}$' OR coalesce(p_target_commit,'')!~'^[a-f0-9]{40}$'
  OR coalesce(p_target_deployment,'')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;

 -- A preparation request is bound to the previously observed exact
 -- diagnostic and a fresh one-use signature. It cannot enter switch logic.
 IF p_intent='PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR' THEN
  SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
  WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint AND state='CLAIMED_ONCE' FOR UPDATE;
  IF NOT FOUND OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR a.release_sha=p_target_commit OR a.runtime_scope->>'target_deployment_id'=p_target_deployment
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
  marker_key:=CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' ELSE 'review_preparation' END;
 evidence_key:=CASE marker_key WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
  marker:=a.activation_dispatch->marker_key;
  IF d IS NULL OR marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
   OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text OR marker->>'release_ref' IS DISTINCT FROM a.release_ref
   OR coalesce(marker->>'controller_host','')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR marker->>'grant_receipt_sha256' IS DISTINCT FROM d->>'grant_receipt_sha256'
   OR (marker_key='review_preparation' AND marker ? 'restart_reconciliation_receipt_sha256' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'review_preparation_history','[]'::jsonb)) prior
    WHERE prior ? 'restart_gap_observation'
     AND (prior->>'target_commit'=p_target_commit OR prior->>'target_deployment'=p_target_deployment)))
   OR (marker_key='diagnostic_retry_preparation' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'diagnostic_retry_preparation_history','[]'::jsonb)) old
    WHERE old->'return_observation'->>'http_status'='403'
     AND (old->>'target_commit'=p_target_commit OR old->>'target_deployment'=p_target_deployment)))
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  msg:=pg_catalog.concat_ws('|',domain,p_intent,a.request_id::text,a.proposal_fingerprint,
   a.release_ref,marker->>'controller_host',d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_evidence_sha256' END,marker->>'restart_reconciliation_receipt_sha256',p_issued_at::text);
  IF abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',clock_timestamp(),'target_commit',p_target_commit,'target_deployment',p_target_deployment);
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker) WHERE request_id=a.request_id;
  RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
   'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',d->>'source_ref','original_work_id',d->>'original_work_id',
   'target_commit',p_target_commit,'target_deployment',p_target_deployment,'target_release_ref',a.release_ref,'intent',p_intent,
   evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','preparation_only',true,'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END;
 END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint
  AND claim_id IS NULL AND approval_receipt_sha256 IS NULL AND provider_alias_observed_at IS NULL
  AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' FOR UPDATE;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 is_recovery:=p_intent='RECOVER_REJECTED_DIAGNOSTIC_RELEASE';
 IF is_recovery THEN
  IF NOT reality_internal.benchmark_rejected_delivery_current_v1(a.request_id) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch->'recovery_transport';
 ELSE
  IF a.state<>'PREPARED' OR a.expires_at<=pg_catalog.clock_timestamp()
   OR p_target_commit<>a.release_sha OR p_target_deployment IS DISTINCT FROM a.runtime_scope->>'target_deployment_id'
   OR reality_internal.benchmark_activation_grant_current_v1(a.owner_id,a.shift_id,a.runtime_scope) IS NULL
  THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch;
 END IF;
 IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
  OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text
  OR marker->>'target_commit' IS DISTINCT FROM p_target_commit
  OR marker->>'target_deployment' IS DISTINCT FROM p_target_deployment
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 msg:=pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',p_intent,a.request_id::text,a.proposal_fingerprint,p_target_commit,p_target_deployment,p_issued_at::text);
 IF NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',pg_catalog.clock_timestamp());
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=CASE WHEN is_recovery
  THEN activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker) ELSE marker END
 WHERE request_id=a.request_id;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
  'target_commit',p_target_commit,'target_deployment',p_target_deployment,'intent',p_intent,'execution_authorized',false,'production_changed',false);
END $authenticate_transport$;
REVOKE ALL ON FUNCTION public.reality_authenticate_benchmark_release_transport_v1(uuid,text,text,bigint,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_authenticate_benchmark_release_transport_v1(uuid,text,text,bigint,text,text,text) TO service_role;

-- The previous delivery may be reconciled only on exact pre-effect rejection,
-- durable response digest and independent provider readback of the previous
-- alias. Never manufacture a successful alias observation or permit replay.
CREATE OR REPLACE FUNCTION public.reality_reconcile_rejected_benchmark_release_v1(p_request_id uuid,p_proposal_fingerprint text,p_observation jsonb,p_target_commit text,p_target_deployment text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $reconcile_rejection$
DECLARE a record; h record; evidence jsonb; receipt text; marker jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RELEASE_RECONCILIATION_SERVICE_ONLY';END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint FOR UPDATE;
 IF NOT FOUND OR NOT reality_internal.benchmark_rejected_delivery_current_v1(p_request_id)
 THEN RETURN pg_catalog.jsonb_build_object('status','REJECTED_RELEASE_RECONCILIATION_UNVERIFIED');END IF;
 marker:=a.activation_dispatch->'recovery_transport';
 IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker->>'target_commit' IS DISTINCT FROM p_target_commit
  OR marker->>'target_deployment' IS DISTINCT FROM p_target_deployment
  OR marker->>'authenticated_at' IS NULL OR (marker->>'authenticated_at')::timestamptz<pg_catalog.clock_timestamp()-interval '2 minutes'
  OR NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
  OR NOT coalesce(p_observation @> pg_catalog.jsonb_build_object('provider','VERCEL','independently_observed',true,'project_verified',true,'preview_only',true,
    'alias',a.scheduled_alias,'deployment_id',a.runtime_scope->>'rollback_previous_deployment_id',
    'resolved_release_sha',a.previous_release_sha,'resolved_branch',a.previous_release_ref),false)
  OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp())
 THEN RETURN pg_catalog.jsonb_build_object('status','REJECTED_RELEASE_RECONCILIATION_UNVERIFIED');END IF;
 SELECT * INTO h FROM net._http_response WHERE id=(a.activation_dispatch->>'network_request_id')::bigint
 AND status_code=403 AND timed_out=false AND error_msg IS NULL
 AND created=(a.activation_dispatch->'return_observation'->>'observed_at')::timestamptz
 AND 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(content,'UTF8')),'hex')=a.activation_dispatch->'return_observation'->>'response_sha256';
 IF NOT FOUND OR h.content::jsonb IS DISTINCT FROM '{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","production_changed":false,"original_job_completed":false,"owner_approval_granted_by_controller":false,"new_shift_started":false}'::jsonb
 THEN RETURN pg_catalog.jsonb_build_object('status','REJECTED_RELEASE_RECONCILIATION_UNVERIFIED');END IF;
 evidence:=pg_catalog.jsonb_build_object('schema','reality-pre-effect-release-rejection-reconciliation-v1','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'response_sha256',a.activation_dispatch->'return_observation'->>'response_sha256','qualification_receipt_sha256',a.activation_dispatch->'recovery_qualification'->>'receipt_sha256',
  'independent_alias_observation',p_observation,'credential_transport_authenticated',true,'old_request_replay_permitted',false,
  'old_release_effect_verified_absent',true,'original_job_completed',false,'execution_authorized',false,'production_changed',false,'observed_at',pg_catalog.clock_timestamp());
 receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET state='EXPIRED_UNAPPROVED',
  activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('state','RECONCILED_PRE_EFFECT_REJECTION','recovery_reconciliation',evidence||pg_catalog.jsonb_build_object('receipt_sha256',receipt))
 WHERE request_id=a.request_id;
 RETURN pg_catalog.jsonb_build_object('status','PRE_EFFECT_REJECTION_INDEPENDENTLY_RECONCILED','receipt_sha256',receipt,'old_request_replay_permitted',false,'fresh_qualification_required',true,'production_changed',false);
END $reconcile_rejection$;
REVOKE ALL ON FUNCTION public.reality_reconcile_rejected_benchmark_release_v1(uuid,text,jsonb,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_reconcile_rejected_benchmark_release_v1(uuid,text,jsonb,text,text) TO service_role;


-- Retrieve durable, exact release lineage. A historical delivery can remain
-- outcome-unknown while its operational fence is independently superseded.
-- Never infer that the old provider effect did not occur.
CREATE OR REPLACE FUNCTION reality_internal.read_diagnostic_activation_supersession_v1(
 p_prior_request_id uuid,p_expected_current_sha text DEFAULT NULL,p_expected_current_deployment text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $supersession$
DECLARE a record; proof jsonb; n integer;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 old
 WHERE old.request_id=p_prior_request_id AND old.state='CLAIMED_ONCE' AND old.claim_id IS NOT NULL
  AND old.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND old.provider_alias_observed_at IS NULL AND old.provider_alias_observed_deployment_id IS NULL
  AND old.expires_at<clock_timestamp()-interval '2 minutes'
  AND old.claimed_at IS NOT NULL AND old.claimed_at<old.expires_at
  AND old.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND old.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND old.runtime_scope->>'original_work_id'~'^work:[a-f0-9]{32}$'
  AND old.runtime_scope->>'diagnostic_evidence_sha256'~'^sha256:[a-f0-9]{64}$'
  AND old.runtime_scope->>'continuity_head_sha256'~'^sha256:[a-f0-9]{64}$'
  AND old.activation_dispatch->>'state'='QUEUED'
  AND old.activation_dispatch->>'request_id'=old.request_id::text
  AND old.activation_dispatch->>'proposal_fingerprint'=old.proposal_fingerprint
  AND old.activation_dispatch->>'release_sha'=old.release_sha
  AND old.activation_dispatch->>'network_request_id'~'^[1-9][0-9]{0,17}$'
  AND old.activation_dispatch->>'authenticated_at' IS NOT NULL
  AND (old.activation_dispatch->>'authenticated_at')::timestamptz<=old.claimed_at
  AND NOT coalesce(old.activation_authority ? 'rollback_claim_id',false)
  AND NOT EXISTS(SELECT 1 FROM net.http_request_queue h WHERE h.id::text=old.activation_dispatch->>'network_request_id')
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.release_claim_id=old.claim_id);
 IF NOT FOUND THEN RETURN NULL;END IF;
 WITH RECURSIVE witnessed AS MATERIALIZED (
  SELECT b.request_id,b.release_sha,b.release_ref,b.previous_release_sha,b.previous_release_ref,
   b.runtime_scope->>'target_deployment_id' AS deployment,
   b.runtime_scope->>'rollback_previous_deployment_id' AS previous_deployment,
   b.provider_alias_observed_at,b.prepared_at,b.claimed_at,b.claim_id,
   w.worker_run_id,w.release_receipt_sha256,r.finished_at,
   ev.event_id,ev.source_receipt_sha256
  FROM reality_internal.governed_worker_release_approvals_v1 b
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.release_claim_id=b.claim_id
   AND w.owner_id=b.owner_id AND w.shift_id=b.shift_id AND w.running_release_sha=b.release_sha
   AND w.running_release_ref=b.release_ref AND w.operating_lane='NORMAL_SIGNED_SHIFT'
   AND b.capability_key=ANY(w.registered_capabilities)
   AND w.release_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    pg_catalog.concat_ws('|',w.worker_run_id::text,w.owner_id::text,w.shift_id::text,w.running_release_sha,
     w.running_release_ref,w.release_claim_id::text,pg_catalog.array_to_string(w.registered_capabilities,',')),'UTF8')),'hex')
  JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=w.worker_run_id
   AND r.status='COMPLETED' AND r.started_at>=b.provider_alias_observed_at AND r.finished_at>=w.recorded_at
  JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.governed_wake_worker_run_id=w.worker_run_id
   AND ev.release_continuation_claim_id=b.claim_id AND ev.owner_id=b.owner_id AND ev.shift_id=b.shift_id
   AND ev.original_work_id=b.runtime_scope->>'original_work_id' AND ev.source_ref=b.runtime_scope->>'source_ref'
   AND ev.continuity_head_sha256=b.runtime_scope->>'continuity_head_sha256'
   AND ev.continuity_revision::text=b.runtime_scope->>'continuity_revision' AND ev.state='SHADOW_OBSERVED'
   AND ev.source_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND ((ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND r.worker_stage='DIAGNOSTIC_INVESTIGATION_RESPONSE_PUBLICATION')
     OR (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND r.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION')
     OR (ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND r.worker_stage='DIAGNOSTIC_TEST_PREPARATION_RESPONSE_PUBLICATION'))
  WHERE b.owner_id=a.owner_id AND b.shift_id=a.shift_id AND b.scheduled_alias=a.scheduled_alias
   AND b.capability_key=a.capability_key AND b.state='CLAIMED_ONCE' AND b.release_sha<>a.release_sha
   AND b.runtime_scope->>'target_deployment_id'<>a.runtime_scope->>'target_deployment_id'
   AND b.prepared_at>a.claimed_at AND b.provider_alias_observed_at>=b.claimed_at
   AND b.provider_alias_observed_deployment_id=b.runtime_scope->>'target_deployment_id'
   AND b.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","runtime_same_shift_verified":true,"independent_qualification_branch_verified":true,"independent_gateway_ci_verified":true,"independent_diagnostic_ci_verified":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND b.runtime_scope->>'original_work_id'=a.runtime_scope->>'original_work_id'
   AND b.runtime_scope->>'source_ref'=a.runtime_scope->>'source_ref'
   AND b.runtime_scope->>'diagnostic_evidence_sha256'=a.runtime_scope->>'diagnostic_evidence_sha256'
   AND b.runtime_scope->>'diagnostic_incident_id'=a.runtime_scope->>'diagnostic_incident_id'
   AND b.runtime_scope->>'continuity_root_id'=a.runtime_scope->>'continuity_root_id'
   AND b.runtime_scope->>'continuity_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
   AND b.runtime_scope->>'continuity_revision'=a.runtime_scope->>'continuity_revision'
   AND b.runtime_scope->>'plan_fingerprint'=a.runtime_scope->>'plan_fingerprint'
   AND b.independent_ci_run_id>0 AND b.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.provider_release_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.runtime_scope->>'provider_release_proof_sha256'=b.provider_release_proof_sha256
   AND b.runtime_scope->>'independent_isolation_proof_sha256'=b.independent_isolation_proof_sha256
   AND b.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND NOT coalesce(b.activation_authority ? 'rollback_claim_id',false)
 ), chain AS (
  SELECT w.*,ARRAY[w.request_id] AS visited,
   pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('request_id',w.request_id,'claim_id',w.claim_id,
    'release_sha',w.release_sha,'deployment',w.deployment,'alias_observed_at',w.provider_alias_observed_at,
    'worker_run_id',w.worker_run_id,'worker_receipt_sha256',w.release_receipt_sha256,
    'completed_at',w.finished_at,'event_id',w.event_id,'event_receipt_sha256',w.source_receipt_sha256)) AS lineage
  FROM witnessed w
  WHERE w.previous_release_sha=a.previous_release_sha AND w.previous_release_ref=a.previous_release_ref
   AND w.previous_deployment=a.runtime_scope->>'rollback_previous_deployment_id'
  UNION ALL
  SELECT w.*,c.visited||w.request_id,c.lineage||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
   'request_id',w.request_id,'claim_id',w.claim_id,'release_sha',w.release_sha,'deployment',w.deployment,
   'alias_observed_at',w.provider_alias_observed_at,'worker_run_id',w.worker_run_id,
   'worker_receipt_sha256',w.release_receipt_sha256,'completed_at',w.finished_at,
   'event_id',w.event_id,'event_receipt_sha256',w.source_receipt_sha256))
  FROM chain c JOIN witnessed w ON w.previous_release_sha=c.release_sha AND w.previous_release_ref=c.release_ref
   AND w.previous_deployment=c.deployment AND w.prepared_at>=c.provider_alias_observed_at
   AND w.provider_alias_observed_at>c.provider_alias_observed_at
  WHERE NOT w.request_id=ANY(c.visited) AND pg_catalog.cardinality(c.visited)<32
 ), exact_current AS (
  SELECT c.* FROM chain c
  WHERE c.provider_alias_observed_at>a.expires_at+interval '2 minutes'
   AND c.finished_at>=c.provider_alias_observed_at
   AND (p_expected_current_sha IS NULL OR c.release_sha=p_expected_current_sha)
   AND (p_expected_current_deployment IS NULL OR c.deployment=p_expected_current_deployment)
   -- An exact historical anchor may be re-read after its successor activates.
   -- Null arguments retain latest-completed semantics for new historical receipts.
   AND ((p_expected_current_sha IS NOT NULL AND p_expected_current_deployment IS NOT NULL)
    OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>c.provider_alias_observed_at))
 )
 SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'schema','reality-diagnostic-operational-supersession-v1',
  'status','HISTORICAL_OUTCOME_UNKNOWN_CURRENT_RELEASE_CHAIN_VERIFIED',
  'prior_request_id',a.request_id,'prior_claim_id',a.claim_id,'prior_release_sha',a.release_sha,
  'prior_network_request_id',a.activation_dispatch->>'network_request_id','prior_expired_at',a.expires_at,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
  'source_ref',a.runtime_scope->>'source_ref','diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'current_release_sha',c.release_sha,'current_deployment',c.deployment,'release_lineage',c.lineage,
  'historical_outcome_verified',false,'prior_effect_absence_verified',false,'historical_record_preserved',true,
  'replay_authorized',false,'new_authority_granted',false,'execution_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false))->0
 INTO n,proof FROM exact_current c;
 IF n<>1 THEN RETURN NULL;END IF;
 RETURN proof||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(
  pg_catalog.sha256(pg_catalog.convert_to(proof::text,'UTF8')),'hex'));
END $supersession$;
REVOKE ALL ON FUNCTION reality_internal.read_diagnostic_activation_supersession_v1(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;

-- Past is immutable evidence. Present is independently observed activation.
-- Future worker completion is a separate proof obligation, never a precondition
-- for the first eligible wake. No new grant or settlement is derived here.
CREATE OR REPLACE FUNCTION reality_internal.read_diagnostic_activation_present_eligibility_v1(
 p_prior_request_id uuid,p_expected_current_sha text DEFAULT NULL,p_expected_current_deployment text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $present_eligibility$
DECLARE a record; h jsonb; anchored jsonb; result jsonb; n integer;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 old
 WHERE old.request_id=p_prior_request_id;
 IF NOT FOUND THEN RETURN NULL;END IF;
 h:=a.activation_dispatch->'operational_supersession';
 IF h IS NULL THEN
  h:=reality_internal.read_diagnostic_activation_supersession_v1(p_prior_request_id,NULL,NULL);
 END IF;
 IF NOT coalesce(h @> pg_catalog.jsonb_build_object(
  'schema','reality-diagnostic-operational-supersession-v1',
  'status','HISTORICAL_OUTCOME_UNKNOWN_CURRENT_RELEASE_CHAIN_VERIFIED',
  'prior_request_id',a.request_id,'prior_claim_id',a.claim_id,'prior_release_sha',a.release_sha,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
  'source_ref',a.runtime_scope->>'source_ref','diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'historical_outcome_verified',false,'prior_effect_absence_verified',false,'historical_record_preserved',true,
  'replay_authorized',false,'new_authority_granted',false,'execution_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false),false)
 OR h->>'current_release_sha' IS NULL OR h->>'current_deployment' IS NULL
 OR h->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to((h-'receipt_sha256'::text)::text,'UTF8')),'hex')
 THEN RETURN NULL;END IF;
 anchored:=reality_internal.read_diagnostic_activation_supersession_v1(a.request_id,h->>'current_release_sha',h->>'current_deployment');
 IF anchored IS DISTINCT FROM h THEN RETURN NULL;END IF;
 -- Extend only the exact independently observed release chain, not a model
 -- guess, pending packet, transport success, or unobserved alias.
 WITH RECURSIVE qualified AS MATERIALIZED (
  SELECT b.request_id,b.claim_id,b.release_sha,b.release_ref,b.previous_release_sha,b.previous_release_ref,
   b.runtime_scope->>'target_deployment_id' deployment,b.runtime_scope->>'rollback_previous_deployment_id' previous_deployment,
   b.prepared_at,b.claimed_at,b.provider_alias_observed_at,b.runtime_scope,b.activation_dispatch
  FROM reality_internal.governed_worker_release_approvals_v1 b
  WHERE b.owner_id=a.owner_id AND b.shift_id=a.shift_id AND b.scheduled_alias=a.scheduled_alias
   AND b.capability_key=a.capability_key AND b.state='CLAIMED_ONCE' AND b.claim_id IS NOT NULL
   AND b.claimed_at>=b.prepared_at AND b.provider_alias_observed_at>=b.claimed_at
   AND b.provider_alias_observed_deployment_id=b.runtime_scope->>'target_deployment_id'
   AND b.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","runtime_same_shift_verified":true,"independent_qualification_branch_verified":true,"independent_gateway_ci_verified":true,"independent_diagnostic_ci_verified":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND b.runtime_scope->>'original_work_id'=a.runtime_scope->>'original_work_id'
   AND b.runtime_scope->>'source_ref'=a.runtime_scope->>'source_ref'
   AND b.runtime_scope->>'continuity_root_id'=a.runtime_scope->>'continuity_root_id'
   AND b.runtime_scope->>'continuity_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
   AND b.runtime_scope->>'continuity_revision'=a.runtime_scope->>'continuity_revision'
   AND b.runtime_scope->>'plan_fingerprint'=a.runtime_scope->>'plan_fingerprint'
   AND b.independent_ci_run_id>0
   AND b.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.provider_release_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.runtime_scope->>'provider_release_proof_sha256'=b.provider_release_proof_sha256
   AND b.runtime_scope->>'independent_isolation_proof_sha256'=b.independent_isolation_proof_sha256
   AND NOT coalesce(b.activation_authority ? 'rollback_claim_id',false)
 ), chain AS (
  SELECT q.*,ARRAY[q.request_id] visited FROM qualified q
   WHERE q.release_sha=h->>'current_release_sha' AND q.deployment=h->>'current_deployment'
   AND q.request_id::text=h->'release_lineage'->-1->>'request_id'
  UNION ALL
  SELECT q.*,c.visited||q.request_id FROM chain c JOIN qualified q
   ON q.previous_release_sha=c.release_sha AND q.previous_release_ref=c.release_ref
   AND q.previous_deployment=c.deployment AND q.prepared_at>=c.provider_alias_observed_at
   AND q.provider_alias_observed_at>c.provider_alias_observed_at
   AND (
    (q.runtime_scope->>'diagnostic_incident_id'=c.runtime_scope->>'diagnostic_incident_id'
     AND q.runtime_scope->>'diagnostic_evidence_sha256'=c.runtime_scope->>'diagnostic_evidence_sha256')
    OR EXISTS(
     SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
     JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id::text=i.source_evidence->'interrupted_operation_receipt'->>'run_id'
      AND r.status='FAILED' AND r.finished_at IS NOT NULL
      AND r.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
     JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
      AND w.owner_id=i.owner_id AND w.shift_id=i.shift_id AND w.release_claim_id=c.claim_id
      AND w.running_release_sha=c.release_sha AND w.release_receipt_sha256=r.interrupted_evidence_failure_v1->>'release_receipt_sha256'
     WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
      AND i.incident_id::text=q.runtime_scope->>'diagnostic_incident_id'
      AND i.evidence_sha256=q.runtime_scope->>'diagnostic_evidence_sha256'
      AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
      AND i.source_evidence @> '{"blocker_code":"LEASE_EXPIRED_UNSETTLED","investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","replay_authorized":false,"execution_authorized":false}'::jsonb
      AND r.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((r.interrupted_evidence_failure_v1-'receipt_sha256'::text)::text,'UTF8')),'hex')
      AND r.interrupted_evidence_failure_v1->>'release_claim_id'=c.claim_id::text
      AND i.source_evidence->>'original_work_id'=q.runtime_scope->>'original_work_id'
      AND i.source_evidence->>'source_ref'=q.runtime_scope->>'source_ref'
      AND c.activation_dispatch->'interruption_preparation' @> pg_catalog.jsonb_build_object(
       'state','QUEUED','preparation_kind','INTERRUPTED_DIAGNOSTIC_SUCCESSOR','target_commit',q.release_sha,
       'target_deployment',q.deployment,'diagnostic_incident_id',i.incident_id,'diagnostic_evidence_sha256',i.evidence_sha256,
       'interruption_receipt_sha256',r.interrupted_evidence_failure_v1->>'receipt_sha256','execution_authorized',false,'production_changed',false)
      AND c.activation_dispatch->'interruption_preparation'->>'authenticated_at' IS NOT NULL
      AND (c.activation_dispatch->'interruption_preparation'->>'authenticated_at')::timestamptz<=q.prepared_at
    ))
  WHERE NOT q.request_id=ANY(c.visited) AND pg_catalog.cardinality(c.visited)<32
 )
 SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'schema','reality-diagnostic-present-eligibility-v1','status','PAST_PROOF_PRESENT_ACTIVATION_VERIFIED',
  'historical_receipt_sha256',h->>'receipt_sha256','prior_request_id',a.request_id,
  'current_request_id',c.request_id,'current_release_sha',c.release_sha,'current_deployment',c.deployment,
  'current_alias_observed_at',c.provider_alias_observed_at,'observed_release_chain',c.visited,
  'future_completion_required_for_settlement',true,'worker_completion_verified_by_this_receipt',false,
  'historical_outcome_verified',false,'replay_authorized',false,'new_authority_granted',false,
  'execution_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false))->0
 INTO n,result FROM chain c
 WHERE (p_expected_current_sha IS NULL OR c.release_sha=p_expected_current_sha)
  AND (p_expected_current_deployment IS NULL OR c.deployment=p_expected_current_deployment)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>c.provider_alias_observed_at);
 IF n<>1 THEN RETURN NULL;END IF;
 RETURN result||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(
  pg_catalog.sha256(pg_catalog.convert_to(result::text,'UTF8')),'hex'));
END $present_eligibility$;
REVOKE ALL ON FUNCTION reality_internal.read_diagnostic_activation_present_eligibility_v1(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;


-- Preserve the first durable supersession receipt without changing the old
-- delivery state or asserting that its effect never happened. The gate still
-- checks the live durable lineage on every new release.
CREATE OR REPLACE FUNCTION reality_internal.record_diagnostic_activation_supersessions_v1(p_shift_id uuid DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $record_supersession$
DECLARE a record; proof jsonb; n integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'SUPERSESSION_OBSERVER_POSTGRES_REQUIRED';END IF;
 FOR a IN SELECT r.request_id FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE (p_shift_id IS NULL OR r.shift_id=p_shift_id) AND r.state='CLAIMED_ONCE'
   AND r.provider_alias_observed_at IS NULL AND r.activation_dispatch->>'state'='QUEUED'
   AND NOT coalesce(r.activation_dispatch ? 'operational_supersession',false)
  ORDER BY r.prepared_at LIMIT 50 FOR UPDATE SKIP LOCKED
 LOOP
  proof:=reality_internal.read_diagnostic_activation_supersession_v1(a.request_id,NULL,NULL);
  IF proof IS NULL THEN CONTINUE;END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||
   pg_catalog.jsonb_build_object('operational_supersession',proof)
  WHERE request_id=a.request_id AND NOT coalesce(activation_dispatch ? 'operational_supersession',false);
  IF FOUND THEN n:=n+1;END IF;
 END LOOP;
 RETURN n;
END $record_supersession$;
REVOKE ALL ON FUNCTION reality_internal.record_diagnostic_activation_supersessions_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.notify_qualified_benchmark_activation_v1(p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $event$
DECLARE a record; w record; g jsonb; h text; tok text; bypass text; req bigint; stamp timestamptz:=pg_catalog.clock_timestamp(); marker jsonb; issued bigint; signature text; failed_retry_current boolean:=false; prior_marker jsonb; restart_evidence jsonb; restart_digest text; activation_history jsonb:='[]'::jsonb;
BEGIN
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND state='PREPARED' AND expires_at>stamp
 AND approval_receipt_sha256 IS NULL AND claim_id IS NULL AND provider_alias_observed_at IS NULL
 AND (activation_dispatch IS NULL OR (activation_dispatch->>'state'='QUEUED' AND NOT(activation_dispatch ? 'authenticated_at') AND NOT(activation_dispatch ? 'return_observation') AND NOT(activation_dispatch ? 'preauthentication_restart_history')))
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
 prior_marker:=a.activation_dispatch;
 -- An unlogged transport can disappear on a database restart. Under the
 -- same locked packet, prove authentication never committed, the old
 -- signature expired, and the queue/response are absent. This is a fresh
 -- transport for the unchanged qualified packet, not an effect replay.
 IF prior_marker IS NOT NULL THEN
  IF NOT coalesce(prior_marker @> pg_catalog.jsonb_build_object('state','QUEUED','request_id',a.request_id,
    'proposal_fingerprint',a.proposal_fingerprint,'release_sha',a.release_sha,'target_commit',a.release_sha,
    'target_deployment',a.runtime_scope->>'target_deployment_id','production_changed',false,
    'activation_proven',false,'worker_dispatched_proven',false),false)
   OR coalesce(prior_marker->>'issued_at','') !~ '^[0-9]{1,18}$'
   OR coalesce(prior_marker->>'network_request_id','') !~ '^[1-9][0-9]{0,17}$'
   OR prior_marker->>'queued_at' IS NULL
   OR extract(epoch FROM stamp)<=(prior_marker->>'issued_at')::bigint+120
   OR pg_catalog.pg_postmaster_start_time()<=(prior_marker->>'queued_at')::timestamptz
   OR EXISTS(SELECT 1 FROM net.http_request_queue x WHERE x.id=(prior_marker->>'network_request_id')::bigint)
   OR EXISTS(SELECT 1 FROM net._http_response x WHERE x.id=(prior_marker->>'network_request_id')::bigint AND x.created>=(prior_marker->>'queued_at')::timestamptz)
  THEN RETURN pg_catalog.jsonb_build_object('state','NO_CURRENT_UNDISPATCHED_QUALIFIED_PACKET');END IF;
 END IF;
 -- Serialise competing release events for the same stable alias. A prior
 -- unresolved provider delivery must be reconciled, not overtaken.
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
 OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 prior
  WHERE prior.scheduled_alias=a.scheduled_alias AND prior.request_id<>a.request_id
   AND prior.activation_dispatch->>'state' IN ('CLAIMED_FOR_QUEUE','QUEUED','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY')
   AND prior.provider_alias_observed_at IS NULL
   AND reality_internal.read_diagnostic_activation_present_eligibility_v1(prior.request_id,a.previous_release_sha,a.runtime_scope->>'rollback_previous_deployment_id') IS NULL
   -- A terminal, earlier diagnostic request with a later independently
   -- observed same-original alias is no longer the current alias fence.
   -- Never rewrite its historical outcome or permit replay.
   AND NOT (prior.state='CLAIMED_ONCE' AND prior.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
    AND prior.runtime_scope->>'diagnostic_only'='true'
    AND EXISTS(SELECT 1 FROM net._http_response hret
     JOIN reality_internal.governed_worker_release_approvals_v1 observed
      ON observed.scheduled_alias=prior.scheduled_alias AND observed.owner_id=prior.owner_id AND observed.shift_id=prior.shift_id
       AND observed.capability_key=prior.capability_key AND observed.state='CLAIMED_ONCE'
       AND observed.runtime_scope->>'diagnostic_only'='true'
       AND observed.runtime_scope->>'original_work_id'=prior.runtime_scope->>'original_work_id'
       AND observed.runtime_scope->>'source_ref'=prior.runtime_scope->>'source_ref'
       AND observed.runtime_scope->>'diagnostic_evidence_sha256'=prior.runtime_scope->>'diagnostic_evidence_sha256'
       AND observed.provider_alias_observed_at>hret.created AND observed.prepared_at>hret.created
       AND observed.provider_alias_observed_at>=observed.claimed_at
       AND observed.provider_alias_observed_deployment_id=observed.runtime_scope->>'target_deployment_id'
       AND observed.release_sha=a.previous_release_sha AND observed.release_ref=a.previous_release_ref
       AND observed.runtime_scope->>'target_deployment_id'=a.runtime_scope->>'rollback_previous_deployment_id'
     WHERE hret.id::text=prior.activation_dispatch->>'network_request_id' AND hret.status_code=503
      AND hret.timed_out IS FALSE AND hret.error_msg IS NULL
      AND CASE WHEN hret.content IS JSON THEN hret.content::jsonb->>'status'='GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED' ELSE false END)))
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
 IF a.runtime_scope->>'diagnostic_review_continuation_v1'='true'
  AND a.runtime_scope->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
  AND a.runtime_scope->>'diagnostic_review_receipt_sha256' IS NULL
  AND pg_catalog.to_regprocedure('reality_internal.read_failed_qualifier_diagnostic_retry_v1(uuid)') IS NOT NULL THEN
  SELECT EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
   WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id
    AND i.incident_id::text=a.runtime_scope->>'diagnostic_incident_id'
    AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256' AND i.phase='BLOCKED_NEEDS_EVIDENCE'
    AND EXISTS(
   SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 prior
   CROSS JOIN LATERAL (SELECT reality_internal.read_failed_qualifier_diagnostic_retry_v1(prior.claim_id) AS proof) p
   WHERE prior.owner_id=a.owner_id AND prior.shift_id=a.shift_id AND prior.scheduled_alias=a.scheduled_alias
    AND prior.state='CLAIMED_ONCE' AND prior.capability_key=a.capability_key
    AND prior.release_sha=a.previous_release_sha AND prior.release_ref=a.previous_release_ref
    AND prior.provider_alias_observed_at IS NOT NULL
    AND prior.provider_alias_observed_deployment_id=a.runtime_scope->>'rollback_previous_deployment_id'
    AND prior.release_sha<>a.release_sha AND prior.runtime_scope->>'target_deployment_id'<>a.runtime_scope->>'target_deployment_id'
    AND p.proof->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
    AND p.proof->>'diagnostic_incident_id'=i.incident_id::text
    AND p.proof->>'diagnostic_evidence_sha256'=i.evidence_sha256
    AND p.proof->>'original_work_id'=a.runtime_scope->>'original_work_id'
    AND p.proof->>'source_ref'=a.runtime_scope->>'source_ref'
    AND p.proof->>'continuity_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
    AND p.proof->>'continuity_revision'=a.runtime_scope->>'continuity_revision'
    AND p.proof @> '{"diagnostic_only":true,"execution_authorized":false,"replay_authorized":false,"new_attempt_authorized":false,"production_changed":false}'::jsonb
    AND prior.activation_dispatch->'diagnostic_retry_preparation' @> pg_catalog.jsonb_build_object(
     'state','QUEUED','preparation_kind','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY','target_commit',a.release_sha,
     'target_deployment',a.runtime_scope->>'target_deployment_id','diagnostic_incident_id',i.incident_id,
     'diagnostic_evidence_sha256',i.evidence_sha256,'retry_receipt_sha256',p.proof->>'receipt_sha256',
     'grant_receipt_sha256',g->>'grant_receipt_sha256','execution_authorized',false,'production_changed',false)
    AND (prior.activation_dispatch->'diagnostic_retry_preparation'->>'authenticated_at')::timestamptz<=a.prepared_at
    AND a.prepared_at>(p.proof->'last_investigation_failure'->>'failed_at')::timestamptz
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=prior.scheduled_alias AND newer.provider_alias_observed_at>prior.provider_alias_observed_at)
  )) INTO failed_retry_current;
 END IF;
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
 AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256'
 AND (i.phase='DETECTED' OR (i.phase='BLOCKED_NEEDS_EVIDENCE' AND failed_retry_current) OR (i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  AND a.runtime_scope->>'diagnostic_review_continuation_v1'='true'
  AND reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
   a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
   a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint)->>'evidence_kind'='QUALIFIER_ARCHITECTURE_DIAGNOSTIC')))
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
 IF prior_marker IS NOT NULL THEN
  -- Retain the existing verifier's source qualification and the exact
  -- standing grant; do not label a provider outcome verified.
  IF prior_marker->>'grant_id' IS DISTINCT FROM g->>'grant_id' THEN
   RETURN pg_catalog.jsonb_build_object('state','ACTIVATION_RESTART_GRANT_MISMATCH');END IF;
  restart_evidence:=pg_catalog.jsonb_build_object('schema','reality-activation-preauthentication-restart-v1',
   'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
   'source_ref',a.runtime_scope->>'source_ref','continuity_root_id',a.runtime_scope->>'continuity_root_id',
   'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
   'request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'release_sha',a.release_sha,
   'target_deployment',a.runtime_scope->>'target_deployment_id','grant_receipt_sha256',g->>'grant_receipt_sha256',
   'network_request_id',prior_marker->>'network_request_id','prior_issued_at',prior_marker->>'issued_at',
   'queued_at',prior_marker->>'queued_at','database_started_at',pg_catalog.pg_postmaster_start_time(),
   'observed_at',stamp,'authentication_commit_observed_absent',true,'previous_signature_expired',true,
   'activation_proven',false,'provider_outcome_verified',false,'investigation_only',true,
   'root_cause_verified',false,'replay_authorized',false,'execution_authorized',false,
   'installation_authorized',false,'production_changed',false,'original_job_completed',false,
   'next_governed_action','FRESH_EXACT_ACTIVATION_TRANSPORT');
  restart_digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(restart_evidence::text,'UTF8')),'hex');
  INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,kind,evidence_key,error_summary,evidence_sha256,source_evidence)
   VALUES(a.owner_id,a.shift_id,'ELIGIBLE_WORK_NO_DISPATCH',pg_catalog.substr(restart_digest,8),
    'Activation transport interrupted before authentication; exact packet preserved and fresh transport qualified without replay.',restart_digest,restart_evidence)
   ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING;
  activation_history:=pg_catalog.jsonb_build_array(prior_marker||pg_catalog.jsonb_build_object('restart_observation',
   restart_evidence||pg_catalog.jsonb_build_object('receipt_sha256',restart_digest)));
 END IF;
 issued:=floor(extract(epoch FROM pg_catalog.clock_timestamp()))::bigint;
 signature:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',
  'SWITCH_EXACT_APPROVED_RELEASE',a.request_id::text,a.proposal_fingerprint,a.release_sha,a.runtime_scope->>'target_deployment_id',issued::text),'UTF8'),
  pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
 marker:=pg_catalog.jsonb_build_object('issued_at',issued,'target_commit',a.release_sha,'target_deployment',a.runtime_scope->>'target_deployment_id','state','CLAIMED_FOR_QUEUE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
 'grant_id',g->>'grant_id','release_sha',a.release_sha,'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
 'claimed_at',stamp,'production_changed',false,'activation_proven',false,'worker_dispatched_proven',false);
 IF prior_marker IS NOT NULL THEN marker:=marker||pg_catalog.jsonb_build_object('preauthentication_restart_history',activation_history,'preauthentication_restart_receipt_sha256',restart_digest);END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=marker WHERE request_id=a.request_id AND state='PREPARED' AND activation_dispatch IS NOT DISTINCT FROM prior_marker;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('state','ACTIVATION_TRANSPORT_ALREADY_CLAIMED');END IF;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:=pg_catalog.jsonb_build_object('intent','SWITCH_EXACT_APPROVED_RELEASE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',signature),
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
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
DECLARE req uuid; predecessor record; current_marker jsonb;
BEGIN
 IF TG_TABLE_NAME='governed_worker_release_approvals_v1' THEN
  -- A previously authenticated controller can return late after a database
  -- restart. Serialize exact reviewed preparation against the same locked
  -- predecessor used by the notifier; do not allow an old or unrelated
  -- target to create a successor packet or cause an activation wake.
  IF NEW.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN
   FOR predecessor IN SELECT a.* FROM reality_internal.governed_worker_release_approvals_v1 a
    WHERE a.request_id<>NEW.request_id AND a.owner_id=NEW.owner_id AND a.shift_id=NEW.shift_id
     AND a.scheduled_alias=NEW.scheduled_alias AND a.state='CLAIMED_ONCE'
     AND a.runtime_scope->>'original_work_id'=NEW.runtime_scope->>'original_work_id'
     AND a.runtime_scope->>'source_ref'=NEW.runtime_scope->>'source_ref'
     AND a.activation_dispatch->'review_preparation'->>'diagnostic_review_receipt_sha256'=NEW.runtime_scope->>'diagnostic_review_receipt_sha256'
     AND (a.activation_dispatch->'review_preparation' ? 'restart_gap_observation'
       OR a.activation_dispatch->'review_preparation' ? 'restart_reconciliation_receipt_sha256')
    FOR UPDATE OF a
   LOOP
    current_marker:=predecessor.activation_dispatch->'review_preparation';
    IF coalesce(current_marker->>'restart_reconciliation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
     OR current_marker->>'state' IS DISTINCT FROM 'QUEUED'
     OR current_marker->>'authenticated_at' IS NULL
     OR current_marker->>'target_commit' IS DISTINCT FROM NEW.release_sha
     OR current_marker->>'target_deployment' IS DISTINCT FROM NEW.runtime_scope->>'target_deployment_id'
     OR predecessor.release_sha IS DISTINCT FROM NEW.previous_release_sha
     OR predecessor.release_ref IS DISTINCT FROM NEW.previous_release_ref
     OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(predecessor.activation_dispatch->'review_preparation_history','[]'::jsonb)) AS prior_marker
       WHERE prior_marker->'restart_gap_observation'->>'receipt_sha256'=current_marker->>'restart_reconciliation_receipt_sha256'
        AND prior_marker->'return_observation'->>'status'='FRESH_PREPARATION_ONLY_FENCED'
        AND prior_marker->'return_observation'->>'restart_receipt_sha256'=current_marker->>'restart_reconciliation_receipt_sha256')
     OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 other
       WHERE other.request_id<>NEW.request_id AND other.owner_id=NEW.owner_id AND other.shift_id=NEW.shift_id
        AND other.scheduled_alias=NEW.scheduled_alias AND other.state<>'EXPIRED_UNAPPROVED'
        AND other.runtime_scope->>'diagnostic_test_preparation_v1'='true'
        AND other.runtime_scope->>'original_work_id'=NEW.runtime_scope->>'original_work_id'
        AND other.runtime_scope->>'source_ref'=NEW.runtime_scope->>'source_ref'
        AND other.runtime_scope->>'diagnostic_review_receipt_sha256'=NEW.runtime_scope->>'diagnostic_review_receipt_sha256')
    THEN RAISE EXCEPTION 'DIAGNOSTIC_RESTART_PREPARATION_FRONTIER_FENCE';END IF;
   END LOOP;
  END IF;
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

   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.release_claim_id=r.claim_id)
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
    WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.claimed_at)
   ORDER BY r.expires_at LIMIT 50 FOR UPDATE OF r SKIP LOCKED
 LOOP
  evidence:=pg_catalog.jsonb_build_object('schema','reality-claimed-activation-continuity-gap-v1',
   'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
   'source_ref',a.runtime_scope->>'source_ref','continuity_root_id',a.runtime_scope->>'continuity_root_id',
   'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
   'request_id',a.request_id,'claim_id',a.claim_id,'approval_receipt_sha256',a.approval_receipt_sha256,
   'proposal_fingerprint',a.proposal_fingerprint,'release_sha',a.release_sha,
   'target_deployment',a.runtime_scope->>'target_deployment_id','previous_release_sha',a.previous_release_sha,
   'network_request_id',a.activation_dispatch->>'network_request_id',
   'authenticated_at',a.activation_dispatch->>'authenticated_at','claimed_at',a.claimed_at,'expires_at',a.expires_at,
   'database_started_at',pg_catalog.pg_postmaster_start_time(),'observed_at',pg_catalog.clock_timestamp(),
   'blocker_code','CLAIMED_ACTIVATION_TERMINAL_OBSERVATION_MISSING',
   'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
   'provider_outcome_verified',false,'provider_nonexecution_verified',false,
   'investigation_only',true,'root_cause_verified',false,'replay_authorized',false,
   'execution_authorized',false,'installation_authorized',false,'production_changed',false,
   'original_job_completed',false,'activation_proven',false);
  digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
  INSERT INTO reality_internal.owner_shift_continuity_incidents_v1
   (owner_id,shift_id,kind,evidence_key,error_summary,evidence_sha256,source_evidence)
   VALUES(a.owner_id,a.shift_id,'ELIGIBLE_WORK_NO_DISPATCH',
    pg_catalog.substr(digest,8),'Claimed activation lost its terminal observation after database restart. Independently reconcile the exact provider effect without replay.',digest,evidence)
   ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||
   pg_catalog.jsonb_build_object('claimed_activation_gap_observation',evidence||pg_catalog.jsonb_build_object('receipt_sha256',digest))
   WHERE request_id=a.request_id AND NOT (activation_dispatch ? 'claimed_activation_gap_observation');
  observed:=observed+1;
 END LOOP;
 RETURN observed;
END $return$;
REVOKE ALL ON FUNCTION reality_internal.observe_qualified_benchmark_activation_returns_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Existing Recovery Qualifier's independent control-plane diagnostic adapter.
-- An observation does not need a worker lease to be classified, and does not
-- confer an execution, credential mutation, alias write or replay permission.
CREATE OR REPLACE FUNCTION reality_internal.qualify_operational_activation_recovery_v1(p_shift_id uuid DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $qualify_return$
DECLARE a record; ev jsonb; q jsonb; kind text; action text; token_configured boolean; n integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'OPERATIONAL_RECOVERY_QUALIFIER_POSTGRES_REQUIRED';END IF;
 FOR a IN SELECT r.*,i.incident_id,i.source_evidence AS incident_evidence,i.evidence_sha256 AS incident_digest
  FROM reality_internal.governed_worker_release_approvals_v1 r
  JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=r.owner_id AND i.shift_id=r.shift_id
   AND i.evidence_sha256=r.activation_dispatch->'return_observation'->>'evidence_sha256'
  JOIN reality_internal.governed_employee_shifts_v1 s ON s.owner_id=r.owner_id AND s.shift_id=r.shift_id
  JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.owner_id=r.owner_id AND w.shift_id=r.shift_id
    AND w.plan_fingerprint=s.plan_fingerprint AND w.plan_fingerprint=r.runtime_scope->>'plan_fingerprint'
  WHERE (p_shift_id IS NULL OR r.shift_id=p_shift_id)
   AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
   AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
   AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) item WHERE item->>'source_ref'=r.runtime_scope->>'source_ref')
   AND i.phase IN ('DETECTED','BLOCKED_NEEDS_EVIDENCE')
   AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND r.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND r.activation_dispatch->>'state'='QUEUED'
   AND r.activation_dispatch ? 'return_observation' AND NOT(r.activation_dispatch ? 'recovery_qualification')
   AND r.claim_id IS NULL AND r.approval_receipt_sha256 IS NULL AND r.provider_alias_observed_at IS NULL
   AND i.source_evidence @> '{"schema":"reality-operational-provider-return-v1","investigation_only":true,"root_cause_verified":false,"replay_authorized":false,"execution_authorized":false,"installation_authorized":false,"production_changed":false,"original_job_completed":false,"activation_proven":false}'::jsonb
   AND i.source_evidence->>'owner_id'=r.owner_id::text AND i.source_evidence->>'shift_id'=r.shift_id::text
   AND i.source_evidence->>'original_work_id'=r.runtime_scope->>'original_work_id'
   AND i.source_evidence->>'source_ref'=r.runtime_scope->>'source_ref'
   AND i.source_evidence->>'request_id'=r.request_id::text
   AND i.source_evidence->>'proposal_fingerprint'=r.proposal_fingerprint
   AND i.source_evidence->>'release_sha'=r.release_sha
   AND i.source_evidence->>'network_request_id'=r.activation_dispatch->>'network_request_id'
   AND i.source_evidence=((r.activation_dispatch->'return_observation')-'evidence_sha256'::text)
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
  ORDER BY r.expires_at LIMIT 50 FOR UPDATE OF r SKIP LOCKED
 LOOP
  ev:=a.incident_evidence;
  -- Classify the existing immutable evidence, including legacy observations.
  -- Only bounded fixed codes leave this adapter; raw transport text and
  -- credentials never enter the qualifier, employee context or user projection.
  kind:=CASE WHEN ev->>'blocker_code'='GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED' THEN 'AUTHENTICATION_REJECTED'
    WHEN ev->>'failure_classification' IN ('AUTHENTICATION_REJECTED','ACCESS_DENIED','RATE_LIMITED','TRANSPORT_TIMEOUT','TRANSPORT_FAILURE','PROVIDER_UNAVAILABLE','PROVIDER_REQUEST_REJECTED')
     THEN ev->>'failure_classification' ELSE 'INDETERMINATE' END;
  action:=CASE kind WHEN 'AUTHENTICATION_REJECTED' THEN 'VERIFY_BOUND_PROVIDER_CREDENTIAL'
    WHEN 'ACCESS_DENIED' THEN 'VERIFY_PROVIDER_TOKEN_SCOPE_AND_RESOURCE_ACCESS'
    WHEN 'RATE_LIMITED' THEN 'READ_PROVIDER_RATE_LIMIT_AND_RECONCILE_NO_REPLAY'
    ELSE 'RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY' END;
  token_configured:=NULL;
  IF kind='AUTHENTICATION_REJECTED' THEN
   SELECT count(*)=1 AND coalesce(pg_catalog.bool_and(decrypted_secret~'^[a-f0-9]{64}$'),false)
    INTO token_configured FROM vault.decrypted_secrets WHERE name='reality_final_loop_release_operator_token_v1';
  END IF;
  q:=pg_catalog.jsonb_build_object('schema','reality-operational-recovery-qualification-v1',
   'status','QUALIFIED_INDEPENDENT_CONTROL_PLANE_INVESTIGATION','owner_id',a.owner_id,'shift_id',a.shift_id,
   'original_work_id',ev->>'original_work_id','source_ref',ev->>'source_ref','incident_id',a.incident_id,
   'request_id',a.request_id,'source_evidence_sha256',a.incident_digest,
   'classification',kind,'next_governed_action',action,
   'existing_diagnostic_boundary','INDEPENDENT_RELEASE_CONTROL_PLANE',
   'source_credential_configured',token_configured,'target_credential_binding_verified',false,
   'investigation_worker_required',false,'provider_effect_verified',false,
   'root_cause_verified',false,'replay_authorized',false,'execution_authorized',false,
   'installation_authorized',false,'production_changed',false,'original_job_completed',false);
  q:=q||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(q::text,'UTF8')),'hex'),'qualified_at',pg_catalog.clock_timestamp());
  UPDATE reality_internal.governed_worker_release_approvals_v1
   SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_qualification',q)
   WHERE request_id=a.request_id AND NOT(activation_dispatch ? 'recovery_qualification');
  n:=n+1;
 END LOOP;
 RETURN n;
END $qualify_return$;
REVOKE ALL ON FUNCTION reality_internal.qualify_operational_activation_recovery_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Reuse the existing Vault-bound operator credential without copying it to
-- Vercel or exposing it to the model. The signed transport is purpose-bound
-- to one exact durable packet, immutable deployment and fresh delivery.
CREATE OR REPLACE FUNCTION reality_internal.verify_benchmark_release_transport_v1(p_message text,p_signature text)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path='' AS $transport_verify$
 SELECT count(*)=1 AND coalesce(pg_catalog.bool_and(
  decrypted_secret~'^[a-f0-9]{64}$' AND p_signature~'^[a-f0-9]{64}$' AND
  pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(p_message,'UTF8'),pg_catalog.convert_to(decrypted_secret,'UTF8'),'sha256'),'hex')=p_signature),false)
 FROM vault.decrypted_secrets WHERE name='reality_final_loop_release_operator_token_v1';
$transport_verify$;
REVOKE ALL ON FUNCTION reality_internal.verify_benchmark_release_transport_v1(text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.verify_benchmark_release_transport_v1(text,text) TO service_role;

-- The standing owner grant is a scope boundary, not a permission to replay
-- the old packet. Recovery does not require the old qualification to remain
-- fresh: the successor must independently qualify again before any effect.
CREATE OR REPLACE FUNCTION reality_internal.benchmark_rejected_delivery_current_v1(p_request_id uuid)
RETURNS boolean LANGUAGE sql SET search_path='' AS $rejected_current$
 SELECT EXISTS(
  SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=a.shift_id AND s.owner_id=a.owner_id
  JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id AND w.plan_fingerprint=s.plan_fingerprint
  JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=a.owner_id AND i.shift_id=a.shift_id
   AND i.evidence_sha256=a.activation_dispatch->'return_observation'->>'evidence_sha256'
  CROSS JOIN LATERAL (SELECT w.benchmark_activation_delegation_history->-1 AS g) gr
  WHERE a.request_id=p_request_id AND a.state IN ('PREPARED','EXPIRED_UNAPPROVED')
   AND a.claim_id IS NULL AND a.approval_receipt_sha256 IS NULL AND a.provider_alias_observed_at IS NULL
   AND a.expires_at<=pg_catalog.clock_timestamp()
   AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND a.activation_dispatch->>'state'='QUEUED'
   AND a.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND a.runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
   AND i.phase IN ('DETECTED','BLOCKED_NEEDS_EVIDENCE')
   AND i.source_evidence=((a.activation_dispatch->'return_observation')-'evidence_sha256'::text)
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND i.source_evidence->>'blocker_code'='GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED'
   AND i.source_evidence->>'request_id'=a.request_id::text
   AND i.source_evidence->>'original_work_id'=a.runtime_scope->>'original_work_id'
   AND i.source_evidence->>'source_ref'=a.runtime_scope->>'source_ref'
   AND i.source_evidence->>'proposal_fingerprint'=a.proposal_fingerprint
   AND i.source_evidence->>'release_sha'=a.release_sha
   AND a.activation_dispatch->'recovery_qualification'->>'status'='QUALIFIED_INDEPENDENT_CONTROL_PLANE_INVESTIGATION'
   AND a.activation_dispatch->'recovery_qualification'->>'source_evidence_sha256'=i.evidence_sha256
   AND a.activation_dispatch->'recovery_qualification'->>'incident_id'=i.incident_id::text
   AND a.activation_dispatch->'recovery_qualification'->>'receipt_sha256'=
    'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(((a.activation_dispatch->'recovery_qualification')-'receipt_sha256'::text-'qualified_at'::text)::text,'UTF8')),'hex')
   AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
   AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   AND gr.g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
     'owner_id',a.owner_id,'shift_id',a.shift_id,'plan_fingerprint',w.plan_fingerprint,
     'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
     'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false)
   AND (gr.g->>'expires_at')::timestamptz>pg_catalog.clock_timestamp()
   AND gr.g->>'grant_receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((gr.g-'grant_receipt_sha256')::text,'UTF8')),'hex')
   AND gr.g->>'source_scope_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=a.runtime_scope->>'source_ref')
   AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 consent WHERE consent.request_id::text=gr.g->>'consent_request_id'
     AND consent.owner_id=a.owner_id AND consent.shift_id=a.shift_id AND consent.proposal_fingerprint=gr.g->>'consent_proposal_fingerprint')
 );
$rejected_current$;
REVOKE ALL ON FUNCTION reality_internal.benchmark_rejected_delivery_current_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.benchmark_rejected_delivery_current_v1(uuid) TO service_role;

-- The existing watchdog can initiate the independent controller even when
-- the signed worker is unavailable. Pin selection is separately verified,
-- benchmark-only configuration, never a model-provided URL or authority.
CREATE OR REPLACE FUNCTION reality_internal.notify_qualified_benchmark_recovery_v1()
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $recover_notify$
DECLARE a record; h record; pin jsonb; marker jsonb; body jsonb; observation jsonb; history jsonb; prior_target text; pre_effect boolean; tok text; bypass text; issued bigint; signature text; req bigint; n integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'RECOVERY_TRANSPORT_POSTGRES_REQUIRED';END IF;
 FOR a IN SELECT r.* FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE r.activation_dispatch ? 'recovery_target'
   AND reality_internal.benchmark_rejected_delivery_current_v1(r.request_id)
  ORDER BY r.prepared_at LIMIT 10 FOR UPDATE OF r SKIP LOCKED
 LOOP
  pin:=a.activation_dispatch->'recovery_target';
  IF NOT coalesce(pin @> '{"benchmark_only":true,"independent_ci_verified":true,"ready_preview_verified":true}'::jsonb,false)
   OR coalesce(pin->>'host','')!~'^reality-[a-z0-9]+-maloney2323-5310s-projects[.]vercel[.]app$'
   OR coalesce(pin->>'deployment_id','')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
   OR coalesce(pin->>'commit','')!~'^[a-f0-9]{40}$'
   OR pin->>'branch' IS DISTINCT FROM a.release_ref OR pin->>'host'=a.scheduled_alias
   OR pin->>'deployment_id'=a.runtime_scope->>'target_deployment_id'
   OR NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
   OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
     AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp())
  THEN CONTINUE;END IF;
  -- Every terminal transport return is part of the same original recovery.
  -- Preserve the previous attempt and the exact returned facts, rather than
  -- leaving an authenticated but rejected diagnostic indefinitely queued.
  marker:=a.activation_dispatch->'recovery_transport';
  history:=coalesce(a.activation_dispatch->'recovery_transport_history','[]'::jsonb);
  IF marker IS NOT NULL THEN
   IF marker->>'state'<>'QUEUED' OR coalesce(marker->>'network_request_id','')!~'^[0-9]{1,18}$'
     OR marker->>'queued_at' IS NULL THEN CONTINUE;END IF;
   SELECT * INTO h FROM net._http_response WHERE id=(marker->>'network_request_id')::bigint
    AND created>=(marker->>'queued_at')::timestamptz
    AND created<=(marker->>'queued_at')::timestamptz+interval '3 minutes';
   IF NOT FOUND THEN CONTINUE;END IF;
   BEGIN body:=h.content::jsonb; EXCEPTION WHEN invalid_text_representation THEN body:=NULL;END;
   pre_effect:=coalesce(h.status_code=409 AND h.timed_out IS FALSE AND h.error_msg IS NULL
    AND marker->>'authenticated_at' IS NOT NULL
    AND body @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb
    AND coalesce(body->>'qualification_status','')~'^[A-Z][A-Z0-9_]{3,110}$',false);
   observation:=pg_catalog.jsonb_build_object('schema','reality-operational-recovery-return-v1','request_id',a.request_id,
    'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
    'recovery_qualification_sha256',a.activation_dispatch->'recovery_qualification'->>'receipt_sha256',
    'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
    'network_request_id',h.id,'observed_at',h.created,'provider_http_status',h.status_code,
    'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(coalesce(h.content,''),'UTF8')),'hex'),
    'status',CASE WHEN pre_effect THEN 'QUALIFICATION_REJECTED_BEFORE_RELEASE_EFFECT' ELSE 'RECOVERY_RETURN_EFFECT_UNVERIFIED' END,
    'qualification_status',CASE WHEN pre_effect THEN body->>'qualification_status' ELSE NULL END,
    'next_governed_action',CASE WHEN pre_effect THEN 'REQUALIFY_CORRECTED_EXISTING_PROVIDER_PATH' ELSE 'RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY' END,
    'prior_diagnostic_delivery_effect_verified_absent',pre_effect,'execution_authorized',false,'replay_authorized',false,'production_changed',false,'original_job_completed',false);
   observation:=observation||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(observation::text,'UTF8')),'hex'));
   IF NOT(marker ? 'return_observation') THEN
    marker:=marker||pg_catalog.jsonb_build_object('return_observation',observation);
    UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker)
     WHERE request_id=a.request_id;
   ELSIF marker->'return_observation' IS DISTINCT FROM observation THEN CONTINUE;END IF;
   -- A different independently qualified preview is a fresh diagnostic
   -- continuation, not replay of the rejected controller delivery.
   -- The unresolved original activation fence remains intact. No mutation
   -- can be attempted if the previous transport's effect is uncertain.
   IF NOT pre_effect OR pin->>'commit'=marker->>'target_commit' OR pin->>'deployment_id'=marker->>'target_deployment'
    OR coalesce(pin->>'verified_at','')='' OR (pin->>'verified_at')::timestamptz<=h.created
    OR pg_catalog.jsonb_typeof(history)<>'array' OR pg_catalog.jsonb_array_length(history)>=2
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) item WHERE item->>'target_commit'=pin->>'commit' OR item->>'target_deployment'=pin->>'deployment_id')
   THEN CONTINUE;END IF;
   history:=history||pg_catalog.jsonb_build_array(marker);
   UPDATE reality_internal.governed_worker_release_approvals_v1
    SET activation_dispatch=(activation_dispatch-'recovery_transport'::text)||pg_catalog.jsonb_build_object('recovery_transport_history',history)
    WHERE request_id=a.request_id AND activation_dispatch->'recovery_transport'=marker;
   IF NOT FOUND THEN CONTINUE;END IF;
  END IF;
  SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
         max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
   INTO tok,bypass FROM vault.decrypted_secrets WHERE name IN ('reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
  IF coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN CONTINUE;END IF;
  issued:=floor(extract(epoch FROM pg_catalog.clock_timestamp()))::bigint;
  signature:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',
   'RECOVER_REJECTED_DIAGNOSTIC_RELEASE',a.request_id::text,a.proposal_fingerprint,pin->>'commit',pin->>'deployment_id',issued::text),'UTF8'),
   pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
  marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','issued_at',issued,'target_commit',pin->>'commit','target_deployment',pin->>'deployment_id',
    'replay_authorized',false,'execution_authorized',false,'production_changed',false);
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker)
   WHERE request_id=a.request_id AND NOT(activation_dispatch ? 'recovery_transport');
  IF NOT FOUND THEN CONTINUE;END IF;
  BEGIN
   req:=net.http_post(url:='https://'||(pin->>'host')||'/api/reality/governed-worker-release-control-plane',
    body:=pg_catalog.jsonb_build_object('intent','RECOVER_REJECTED_DIAGNOSTIC_RELEASE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',signature),
    headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
      CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
    timeout_milliseconds:=65000);
   IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'RECOVERY_QUEUE_UNVERIFIED';END IF;
   marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',pg_catalog.clock_timestamp());
  EXCEPTION WHEN OTHERS THEN marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');END;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker)
   WHERE request_id=a.request_id;
  n:=n+1;
 END LOOP;
 -- Reconcile only a still-current exact prepared packet. The existing
 -- notifier owns the locked no-authentication proof and grant checks.
 FOR a IN SELECT r.request_id FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE r.state='PREPARED' AND r.expires_at>pg_catalog.clock_timestamp()
   AND r.claim_id IS NULL AND r.approval_receipt_sha256 IS NULL AND r.provider_alias_observed_at IS NULL
   AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND r.runtime_scope->>'diagnostic_only'='true'
   AND r.activation_dispatch->>'state'='QUEUED'
   AND NOT(r.activation_dispatch ? 'authenticated_at')
   AND NOT(r.activation_dispatch ? 'preauthentication_restart_history')
   AND r.activation_dispatch->>'queued_at' IS NOT NULL
   AND (r.activation_dispatch->>'queued_at')::timestamptz<pg_catalog.pg_postmaster_start_time()
  ORDER BY r.prepared_at LIMIT 10
 LOOP
  BEGIN
   IF reality_internal.notify_qualified_benchmark_activation_v1(a.request_id)->>'state'='QUEUED' THEN n:=n+1;END IF;
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'ACTIVATION_RESTART_RECONCILIATION_PENDING SQLSTATE=%',SQLSTATE;END;
 END LOOP;
 -- The existing watchdog is also the missed-preparation recovery boundary.
 -- Reuse the latest independently observed diagnostic release and its
 -- immutable receipt; the preparation adapter owns all exact grant checks.
 IF pg_catalog.to_regprocedure('reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid)') IS NOT NULL THEN
  FOR a IN SELECT r.request_id FROM reality_internal.governed_worker_release_approvals_v1 r
   WHERE r.state='CLAIMED_ONCE' AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
    AND r.runtime_scope->>'diagnostic_only'='true'
    -- A failed test-preparation worker can also have a new diagnostic incident.
    -- The preparation reader, not the prior capability type, qualifies it.
    AND r.provider_alias_observed_at IS NOT NULL
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
      WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.provider_alias_observed_at)
   ORDER BY r.provider_alias_observed_at DESC LIMIT 10
  LOOP
   BEGIN
    IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(a.request_id) IS NOT NULL THEN n:=n+1;END IF;
   EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'DIAGNOSTIC_REVIEW_PREPARATION_PENDING_DURABLE_EVIDENCE_RETAINED SQLSTATE=%',SQLSTATE;
   END;
  END LOOP;
 END IF;
 RETURN n;
END $recover_notify$;
REVOKE ALL ON FUNCTION reality_internal.notify_qualified_benchmark_recovery_v1() FROM PUBLIC,anon,authenticated,service_role;


-- Preparation-only continuation of a completed diagnostic on the existing
-- release ledger. The standing grant, signed run, current evidence and
-- exact original are independently checked. No new authority is created.
CREATE OR REPLACE FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $review_prepare_read$
DECLARE a record; w record; g jsonb; evidence jsonb; d jsonb; interruption jsonb; failed_retry jsonb;
BEGIN
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_request_id AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL
  AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND r.provider_alias_observed_at IS NOT NULL
  AND r.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND r.runtime_scope->>'target_deployment_id'~'^dpl_[A-Za-z0-9_-]{8,75}$'
  AND r.release_sha~'^[a-f0-9]{40}$' AND r.release_ref~'^[A-Za-z0-9][A-Za-z0-9/_-]{3,145}$'
  AND r.runtime_scope->>'owner_id'=r.owner_id::text AND r.runtime_scope->>'shift_id'=r.shift_id::text
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE x.shift_id=a.shift_id AND x.owner_id=a.owner_id AND x.state='ACTIVE'
  AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
  AND x.plan_fingerprint=a.runtime_scope->>'plan_fingerprint'
  AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL AND s.planned_start_at<=clock_timestamp() AND s.planned_end_at>clock_timestamp();
 IF NOT FOUND THEN RETURN NULL;END IF;
 g:=w.benchmark_activation_delegation_history->-1;
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
  'owner_id',a.owner_id,'shift_id',a.shift_id,'plan_fingerprint',w.plan_fingerprint,
  'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
  'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false),false)
  OR (g->>'expires_at')::timestamptz<=clock_timestamp()
  OR g->>'grant_receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((g-'grant_receipt_sha256')::text,'UTF8')),'hex')
  OR g->>'source_scope_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=a.runtime_scope->>'source_ref')
  OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 c
   WHERE c.request_id::text=g->>'consent_request_id' AND c.owner_id=a.owner_id AND c.shift_id=a.shift_id
    AND c.proposal_fingerprint=g->>'consent_proposal_fingerprint' AND a.prepared_at>=c.prepared_at)
  THEN RETURN NULL;END IF;

 -- A fresh interruption is a new exact preparation demand, not a completed investigation.
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true' THEN
  SELECT i.source_evidence->'interrupted_operation_receipt' INTO interruption
  FROM reality_internal.owner_shift_continuity_incidents_v1 i
  JOIN reality_internal.signed_worker_actual_runs_v1 run
   ON run.run_id::text=i.source_evidence->'interrupted_operation_receipt'->>'run_id'
   AND run.status='FAILED' AND run.finished_at IS NOT NULL
   AND run.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
   AND wake.owner_id=i.owner_id AND wake.shift_id=i.shift_id AND wake.release_claim_id=a.claim_id
   AND wake.running_release_sha=a.release_sha AND wake.release_receipt_sha256=run.interrupted_evidence_failure_v1->>'release_receipt_sha256'
  WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.incident_id::text=d->>'diagnostic_incident_id'
   AND i.phase='DETECTED' AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
   AND i.evidence_sha256=d->>'diagnostic_evidence_sha256'
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND i.source_evidence @> '{"blocker_code":"LEASE_EXPIRED_UNSETTLED","investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","provider_outcome_verified":false,"provider_nonexecution_verified":false,"replay_authorized":false,"execution_authorized":false,"installation_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb
   AND i.source_evidence->>'original_work_id'=d->>'original_work_id' AND i.source_evidence->>'source_ref'=d->>'source_ref'
   AND run.interrupted_evidence_failure_v1->>'release_claim_id'=a.claim_id::text
   AND run.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((run.interrupted_evidence_failure_v1-'receipt_sha256'::text)::text,'UTF8')),'hex');
  IF interruption IS NOT NULL AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
   WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
    AND p.capability_key=a.capability_key AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
    AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
    AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','INTERRUPTED_DIAGNOSTIC_SUCCESSOR',
    'interruption_receipt_sha256',interruption->>'receipt_sha256','grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
  RETURN NULL;
 END IF;
 -- A failed claimed investigation is neither a fresh interruption nor a
 -- successful review. Reuse the existing preparation transport with its
 -- own receipt and one-use marker, without resetting the attempt budget.
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
  'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
 AND pg_catalog.to_regprocedure('reality_internal.read_failed_qualifier_diagnostic_retry_v1(uuid)') IS NOT NULL THEN
  failed_retry:=reality_internal.read_failed_qualifier_diagnostic_retry_v1(a.claim_id);
  IF failed_retry->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.capability_key=a.capability_key AND p.request_id<>a.request_id AND p.prepared_at>a.prepared_at
     AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
     AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY',
    'retry_receipt_sha256',failed_retry->>'receipt_sha256',
    'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
 END IF;
 IF a.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN RETURN NULL;END IF;
 IF a.runtime_scope->>'diagnostic_review_continuation_v1'='true' THEN
  IF pg_catalog.to_regprocedure('reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text)') IS NULL THEN RETURN NULL;END IF;
  evidence:=reality_internal.read_qualified_diagnostic_test_scope_v1(a.shift_id,a.runtime_scope->>'original_work_id',NULL);
  d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
  IF NOT coalesce(d @> pg_catalog.jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY',
    'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref',
    'original_work_id',a.runtime_scope->>'original_work_id','diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
    'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256','continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
    'continuity_revision',a.runtime_scope->'continuity_revision','diagnostic_test_preparation_v1',true,
    'diagnostic_review_receipt_sha256',evidence->>'review_receipt_sha256'),false)
   OR evidence->>'status' IS DISTINCT FROM 'EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED'
   OR evidence->>'grant_receipt_sha256' IS DISTINCT FROM g->>'grant_receipt_sha256'
   OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.runtime_scope->>'diagnostic_test_preparation_v1'='true'
     AND p.runtime_scope->>'diagnostic_review_receipt_sha256'=evidence->>'review_receipt_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
   THEN RETURN NULL;END IF;
  RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
   'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
   'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
 END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
  a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
  a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint);
 IF evidence->>'evidence_kind' IS DISTINCT FROM 'QUALIFIER_ARCHITECTURE_DIAGNOSTIC'
  OR evidence->>'incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
  OR evidence->>'review_predecessor_receipt_sha256' IS DISTINCT FROM a.runtime_scope->>'diagnostic_evidence_sha256'
  OR coalesce(evidence->>'investigation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 i WHERE i.incident_id=(evidence->>'incident_id')::uuid)
  THEN RETURN NULL;END IF;
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF d->>'status' IS DISTINCT FROM 'EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY'
  OR d->>'owner_id' IS DISTINCT FROM a.owner_id::text OR d->>'shift_id' IS DISTINCT FROM a.shift_id::text
  OR d->>'original_work_id' IS DISTINCT FROM a.runtime_scope->>'original_work_id'
  OR d->>'source_ref' IS DISTINCT FROM a.runtime_scope->>'source_ref'
  OR d->>'diagnostic_incident_id' IS DISTINCT FROM evidence->>'incident_id'
  OR d->>'diagnostic_evidence_sha256' IS DISTINCT FROM evidence->>'review_predecessor_receipt_sha256'
  OR d->>'qualifier_receipt_sha256' IS DISTINCT FROM evidence->>'qualifier_receipt_sha256'
  OR d->>'continuity_head_sha256' IS DISTINCT FROM a.runtime_scope->>'continuity_head_sha256'
  OR d->>'continuity_revision' IS DISTINCT FROM a.runtime_scope->>'continuity_revision'
  OR NOT coalesce(d @> '{"diagnostic_only":true,"read_only":true,"execution_authorized":false,"installation_authorized":false,"replay_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb,false)
  THEN RETURN NULL;END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.capability_key=a.capability_key AND p.runtime_scope->>'original_work_id'=d->>'original_work_id'
   AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
   AND p.runtime_scope->>'diagnostic_review_continuation_v1'='true'
   AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
  THEN RETURN NULL;END IF;
 RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
  'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
  'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
END $review_prepare_read$;
REVOKE ALL ON FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(uuid) TO service_role;

-- The branch-managed preview is a discovery address for PREPARATION ONLY.
-- It can never receive the activation/alias-write transport. The controller
-- independently verifies its immutable deployment, CI and standing grant
-- before the existing exact-packet trigger initiates activation.
CREATE OR REPLACE FUNCTION reality_internal.notify_benchmark_diagnostic_review_preparation_v1(p_request_id uuid)
RETURNS bigint LANGUAGE plpgsql SET search_path='' AS $review_prepare_notify$
DECLARE a record; d jsonb; h text; tok text; bypass text; marker jsonb; history jsonb; hret record; b jsonb; stamp timestamptz:=clock_timestamp(); issued bigint; sig text; req bigint; marker_key text; history_key text; evidence_key text; domain text; preauth_timeout boolean:=false; returned jsonb; restart_receipt jsonb; restart_binding text;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=p_request_id FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL;END IF;
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
  OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at>stamp) THEN RETURN NULL;END IF;
 d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
 IF d IS NULL THEN RETURN NULL;END IF;
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_preparation_preview_host_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
 INTO h,tok,bypass FROM vault.decrypted_secrets WHERE name IN
  ('reality_final_loop_release_preparation_preview_host_v1','reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
 IF coalesce(h,'')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
  OR h=a.scheduled_alias OR coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN RETURN NULL;END IF;
 marker_key:=CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' ELSE 'review_preparation' END;
 evidence_key:=CASE marker_key WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
 history_key:=marker_key||'_history';
 marker:=a.activation_dispatch->marker_key;
 history:=coalesce(a.activation_dispatch->history_key,'[]'::jsonb);
 IF marker IS NOT NULL THEN
  -- A consumed receipt is never reused. A later, independently observed
  -- database restart may reconcile a distinct authenticated interruption
  -- within the existing history limit and the same preparation-only scope.
  -- A terminal authentication timeout may be reconciled before a fresh
  -- preparation-only delivery if the locked marker proves no committed auth.
  IF marker->>'state'<>'QUEUED' OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR (marker->>'queued_at')::timestamptz>stamp-interval '5 minutes'
   OR pg_catalog.jsonb_typeof(history)<>'array' OR pg_catalog.jsonb_array_length(history)>=2 THEN RETURN NULL;END IF;
  SELECT * INTO hret FROM net._http_response WHERE id=(marker->>'network_request_id')::bigint
   AND status_code IN (403,409,503) AND timed_out IS FALSE AND error_msg IS NULL
   AND created>=(marker->>'queued_at')::timestamptz AND created<=(marker->>'queued_at')::timestamptz+interval '2 minutes';
  IF NOT FOUND THEN
   -- A missing unlogged transport return after a restart is an observed
   -- continuity gap, not proof that the authenticated operation did not run.
   -- Preserve the qualified frontier and exact evidence for reconciliation.
   IF marker->>'authenticated_at' IS NOT NULL
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND marker->>'issued_at'~'^[0-9]{1,18}$'
    AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
    AND pg_catalog.pg_postmaster_start_time()>(marker->>'authenticated_at')::timestamptz
    AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
    AND NOT EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    AND NOT EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    AND NOT (marker ? 'restart_gap_observation') THEN
    returned:=pg_catalog.jsonb_build_object(
     'schema','reality-preparation-restart-gap-observation-v1',
     'status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
     'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
     'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
     'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
     'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
     'investigation_receipt_sha256',marker->>'investigation_receipt_sha256',
     'diagnostic_review_receipt_sha256',marker->>'diagnostic_review_receipt_sha256',
     'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
     'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
     'database_started_at',pg_catalog.pg_postmaster_start_time(),'observed_at',stamp,
     'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
     'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
     'replay_authorized',false,'original_job_completed',false,'production_changed',false);
    returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
    UPDATE reality_internal.governed_worker_release_approvals_v1
     SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker||pg_catalog.jsonb_build_object('restart_gap_observation',returned))
     WHERE request_id=a.request_id AND activation_dispatch->marker_key=marker;
   END IF;
   -- Only the exact frozen-test preparation lane can consume a restart
   -- observation. A new preparation is not a replay of the old worker or
   -- an assertion that its provider outcome is known. The existing insert
   -- trigger fences late controller writes to the newly authenticated target.
   restart_receipt:=marker->'restart_gap_observation';
   IF marker_key<>'review_preparation' OR d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
    OR restart_receipt IS NULL
    OR restart_receipt->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=restart_receipt->>'receipt_sha256' OR prior->>'restart_reconciliation_receipt_sha256'=restart_receipt->>'receipt_sha256')
    OR (marker ? 'restart_reconciliation_receipt_sha256' AND NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256' AND prior->'return_observation'->>'status'='FRESH_PREPARATION_ONLY_FENCED' AND prior->'return_observation'->>'restart_receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'))
    OR NOT coalesce(restart_receipt @> pg_catalog.jsonb_build_object(
      'schema','reality-preparation-restart-gap-observation-v1','status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
      'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
      'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
      'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
      'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
      'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
      'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256',
      'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
      'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
      'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
      'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
      'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
    OR restart_receipt->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((restart_receipt-'receipt_sha256')::text,'UTF8')),'hex')
    OR (restart_receipt->>'database_started_at')::timestamptz<=(marker->>'authenticated_at')::timestamptz
    OR (restart_receipt->>'database_started_at')::timestamptz>pg_catalog.pg_postmaster_start_time()
    OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
    OR EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    OR EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
      WHERE successor.request_id<>a.request_id AND successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
       AND successor.scheduled_alias=a.scheduled_alias AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
       AND successor.runtime_scope->>'source_ref'=d->>'source_ref'
       AND successor.runtime_scope->>'diagnostic_review_receipt_sha256'=d->>'diagnostic_review_receipt_sha256')
   THEN RETURN NULL;END IF;
   restart_binding:=restart_receipt->>'receipt_sha256';
   returned:=pg_catalog.jsonb_build_object('schema','reality-preparation-restart-reconciliation-v1',
    'restart_receipt_sha256',restart_binding,'status','FRESH_PREPARATION_ONLY_FENCED',
    'request_id',a.request_id,'reconciled_at',stamp,'successor_packet_observed_absent',true,
    'previous_signature_expired',true,'provider_outcome_verified',false,
    'preparation_only',true,'execution_authorized',false,'installation_authorized',false,
    'replay_authorized',false,'original_job_completed',false,'production_changed',false);
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
  ELSE
  -- A recovered preparation can only advance again on new restart evidence,
  -- not on a potentially reused transient HTTP identity.
  IF marker ? 'restart_reconciliation_receipt_sha256' THEN RETURN NULL;END IF;
  BEGIN b:=hret.content::jsonb; EXCEPTION WHEN invalid_text_representation THEN RETURN NULL;END;
  preauth_timeout:=coalesce(hret.status_code=503
   AND NOT (marker ? 'authenticated_at') AND NOT (marker ? 'target_commit') AND NOT (marker ? 'target_deployment')
   AND marker->>'issued_at'~'^[0-9]{1,18}$'
   AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
   AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
   AND b @> '{"status":"GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED","provider_failure":{"provider":"SUPABASE","operation":"reality_authenticate_benchmark_release_transport_v1","classification":"TIMEOUT","automatic_replay_permitted":false,"effect_reconciliation_required":true},"next_governed_action":"RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
     WHERE successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
      AND successor.scheduled_alias=a.scheduled_alias AND successor.request_id<>a.request_id
      AND successor.prepared_at>=(marker->>'queued_at')::timestamptz
      AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
      AND successor.runtime_scope->>'source_ref'=d->>'source_ref'),false);
  -- The row lock and expired signature fence delayed authentication.
  -- No effect is inferred and no execution is replayed.
  IF NOT preauth_timeout THEN
   IF marker->>'authenticated_at' IS NULL THEN RETURN NULL;END IF;
  IF NOT (
   (hret.status_code=409 AND coalesce(b @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
   OR (hret.status_code=403 AND marker_key='diagnostic_retry_preparation'
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND coalesce(b @> '{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
  ) THEN RETURN NULL;END IF;
  END IF;
  returned:=pg_catalog.jsonb_build_object('http_status',hret.status_code,'observed_at',hret.created,
    'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(hret.content,'UTF8')),'hex'),
    'qualification_status',b->>'qualification_status','release_switch_attempted',false,'execution_authorized',false);
  IF preauth_timeout THEN
   returned:=returned||pg_catalog.jsonb_build_object('schema','reality-preparation-authentication-timeout-reconciliation-v1',
    'request_id',a.request_id,'previous_network_request_id',(marker->>'network_request_id')::bigint,
    'previous_issued_at',(marker->>'issued_at')::bigint,'reconciled_at',stamp,
    'authentication_commit_observed_absent',true,'successor_packet_observed_absent',true,'previous_signature_expired',true,
    'preparation_only',true,'provider_outcome_verified',false,'replay_authorized',false,
    'original_job_completed',false,'production_changed',false);
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
  END IF;
  END IF; -- retained response or independently bound restart observation
  history:=history||pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('return_observation',returned));
 END IF;
 issued:=floor(extract(epoch FROM stamp))::bigint;
 sig:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|',domain,
  'PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR',a.request_id::text,a.proposal_fingerprint,a.release_ref,h,
  d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_evidence_sha256' END,restart_binding,issued::text),'UTF8'),pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
 marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','issued_at',issued,'controller_host',h,'release_ref',a.release_ref,
  evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','grant_receipt_sha256',d->>'grant_receipt_sha256',
  'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END;
 IF restart_binding IS NOT NULL THEN marker:=marker||pg_catalog.jsonb_build_object('restart_reconciliation_receipt_sha256',restart_binding);END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=coalesce(activation_dispatch,'{}'::jsonb)||pg_catalog.jsonb_build_object(marker_key,marker,history_key,history)
 WHERE request_id=a.request_id;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:=pg_catalog.jsonb_build_object('intent','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR','request_id',a.request_id,
    'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',sig),
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
    CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
   timeout_milliseconds:=65000);
  IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'REVIEW_PREPARATION_QUEUE_UNVERIFIED';END IF;
  marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',clock_timestamp());
 EXCEPTION WHEN OTHERS THEN marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');req:=NULL;END;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker)
 WHERE request_id=a.request_id;
 RETURN req;
END $review_prepare_notify$;
REVOKE ALL ON FUNCTION reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_authenticate_benchmark_release_transport_v1(p_request_id uuid,p_proposal_fingerprint text,p_intent text,p_issued_at bigint,p_signature text,p_target_commit text,p_target_deployment text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $authenticate_transport$
DECLARE a record; marker jsonb; is_recovery boolean; msg text; d jsonb; marker_key text; evidence_key text; domain text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RELEASE_TRANSPORT_SERVICE_ONLY';END IF;
 IF p_intent NOT IN ('SWITCH_EXACT_APPROVED_RELEASE','RECOVER_REJECTED_DIAGNOSTIC_RELEASE','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR')
  OR p_request_id IS NULL OR p_issued_at IS NULL OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
  OR coalesce(p_signature,'')!~'^[a-f0-9]{64}$' OR coalesce(p_target_commit,'')!~'^[a-f0-9]{40}$'
  OR coalesce(p_target_deployment,'')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;

 -- A preparation request is bound to the previously observed exact
 -- diagnostic and a fresh one-use signature. It cannot enter switch logic.
 IF p_intent='PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR' THEN
  SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
  WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint AND state='CLAIMED_ONCE' FOR UPDATE;
  IF NOT FOUND OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR a.release_sha=p_target_commit OR a.runtime_scope->>'target_deployment_id'=p_target_deployment
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
  marker_key:=CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' ELSE 'review_preparation' END;
 evidence_key:=CASE marker_key WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
  marker:=a.activation_dispatch->marker_key;
  IF d IS NULL OR marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
   OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text OR marker->>'release_ref' IS DISTINCT FROM a.release_ref
   OR coalesce(marker->>'controller_host','')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR marker->>'grant_receipt_sha256' IS DISTINCT FROM d->>'grant_receipt_sha256'
   OR (marker_key='review_preparation' AND marker ? 'restart_reconciliation_receipt_sha256' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'review_preparation_history','[]'::jsonb)) prior
    WHERE prior ? 'restart_gap_observation'
     AND (prior->>'target_commit'=p_target_commit OR prior->>'target_deployment'=p_target_deployment)))
   OR (marker_key='diagnostic_retry_preparation' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'diagnostic_retry_preparation_history','[]'::jsonb)) old
    WHERE old->'return_observation'->>'http_status'='403'
     AND (old->>'target_commit'=p_target_commit OR old->>'target_deployment'=p_target_deployment)))
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  msg:=pg_catalog.concat_ws('|',domain,p_intent,a.request_id::text,a.proposal_fingerprint,
   a.release_ref,marker->>'controller_host',d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN d->>'diagnostic_evidence_sha256' END,marker->>'restart_reconciliation_receipt_sha256',p_issued_at::text);
  IF abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',clock_timestamp(),'target_commit',p_target_commit,'target_deployment',p_target_deployment);
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker) WHERE request_id=a.request_id;
  RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
   'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',d->>'source_ref','original_work_id',d->>'original_work_id',
   'target_commit',p_target_commit,'target_deployment',p_target_deployment,'target_release_ref',a.release_ref,'intent',p_intent,
   evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','preparation_only',true,'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END;
 END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint
  AND claim_id IS NULL AND approval_receipt_sha256 IS NULL AND provider_alias_observed_at IS NULL
  AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' FOR UPDATE;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 is_recovery:=p_intent='RECOVER_REJECTED_DIAGNOSTIC_RELEASE';
 IF is_recovery THEN
  IF NOT reality_internal.benchmark_rejected_delivery_current_v1(a.request_id) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch->'recovery_transport';
 ELSE
  IF a.state<>'PREPARED' OR a.expires_at<=pg_catalog.clock_timestamp()
   OR p_target_commit<>a.release_sha OR p_target_deployment IS DISTINCT FROM a.runtime_scope->>'target_deployment_id'
   OR reality_internal.benchmark_activation_grant_current_v1(a.owner_id,a.shift_id,a.runtime_scope) IS NULL
  THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch;
 END IF;
 IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
  OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text
  OR marker->>'target_commit' IS DISTINCT FROM p_target_commit
  OR marker->>'target_deployment' IS DISTINCT FROM p_target_deployment
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 msg:=pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',p_intent,a.request_id::text,a.proposal_fingerprint,p_target_commit,p_target_deployment,p_issued_at::text);
 IF NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',pg_catalog.clock_timestamp());
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=CASE WHEN is_recovery
  THEN activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker) ELSE marker END
 WHERE request_id=a.request_id;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
  'target_commit',p_target_commit,'target_deployment',p_target_deployment,'intent',p_intent,'execution_authorized',false,'production_changed',false);
END $authenticate_transport$;
REVOKE ALL ON FUNCTION public.reality_authenticate_benchmark_release_transport_v1(uuid,text,text,bigint,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_authenticate_benchmark_release_transport_v1(uuid,text,text,bigint,text,text,text) TO service_role;

-- The previous delivery may be reconciled only on exact pre-effect rejection,
-- durable response digest and independent provider readback of the previous
-- alias. Never manufacture a successful alias observation or permit replay.
CREATE OR REPLACE FUNCTION public.reality_reconcile_rejected_benchmark_release_v1(p_request_id uuid,p_proposal_fingerprint text,p_observation jsonb,p_target_commit text,p_target_deployment text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $reconcile_rejection$
DECLARE a record; h record; evidence jsonb; receipt text; marker jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RELEASE_RECONCILIATION_SERVICE_ONLY';END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint FOR UPDATE;
 IF NOT FOUND OR NOT reality_internal.benchmark_rejected_delivery_current_v1(p_request_id)
 THEN RETURN pg_catalog.jsonb_build_object('status','REJECTED_RELEASE_RECONCILIATION_UNVERIFIED');END IF;
 marker:=a.activation_dispatch->'recovery_transport';
 IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker->>'target_commit' IS DISTINCT FROM p_target_commit
  OR marker->>'target_deployment' IS DISTINCT FROM p_target_deployment
  OR marker->>'authenticated_at' IS NULL OR (marker->>'authenticated_at')::timestamptz<pg_catalog.clock_timestamp()-interval '2 minutes'
  OR NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
  OR NOT coalesce(p_observation @> pg_catalog.jsonb_build_object('provider','VERCEL','independently_observed',true,'project_verified',true,'preview_only',true,
    'alias',a.scheduled_alias,'deployment_id',a.runtime_scope->>'rollback_previous_deployment_id',
    'resolved_release_sha',a.previous_release_sha,'resolved_branch',a.previous_release_ref),false)
  OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp())
 THEN RETURN pg_catalog.jsonb_build_object('status','REJECTED_RELEASE_RECONCILIATION_UNVERIFIED');END IF;
 SELECT * INTO h FROM net._http_response WHERE id=(a.activation_dispatch->>'network_request_id')::bigint
 AND status_code=403 AND timed_out=false AND error_msg IS NULL
 AND created=(a.activation_dispatch->'return_observation'->>'observed_at')::timestamptz
 AND 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(content,'UTF8')),'hex')=a.activation_dispatch->'return_observation'->>'response_sha256';
 IF NOT FOUND OR h.content::jsonb IS DISTINCT FROM '{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","production_changed":false,"original_job_completed":false,"owner_approval_granted_by_controller":false,"new_shift_started":false}'::jsonb
 THEN RETURN pg_catalog.jsonb_build_object('status','REJECTED_RELEASE_RECONCILIATION_UNVERIFIED');END IF;
 evidence:=pg_catalog.jsonb_build_object('schema','reality-pre-effect-release-rejection-reconciliation-v1','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'response_sha256',a.activation_dispatch->'return_observation'->>'response_sha256','qualification_receipt_sha256',a.activation_dispatch->'recovery_qualification'->>'receipt_sha256',
  'independent_alias_observation',p_observation,'credential_transport_authenticated',true,'old_request_replay_permitted',false,
  'old_release_effect_verified_absent',true,'original_job_completed',false,'execution_authorized',false,'production_changed',false,'observed_at',pg_catalog.clock_timestamp());
 receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET state='EXPIRED_UNAPPROVED',
  activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object('state','RECONCILED_PRE_EFFECT_REJECTION','recovery_reconciliation',evidence||pg_catalog.jsonb_build_object('receipt_sha256',receipt))
 WHERE request_id=a.request_id;
 RETURN pg_catalog.jsonb_build_object('status','PRE_EFFECT_REJECTION_INDEPENDENTLY_RECONCILED','receipt_sha256',receipt,'old_request_replay_permitted',false,'fresh_qualification_required',true,'production_changed',false);
END $reconcile_rejection$;
REVOKE ALL ON FUNCTION public.reality_reconcile_rejected_benchmark_release_v1(uuid,text,jsonb,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_reconcile_rejected_benchmark_release_v1(uuid,text,jsonb,text,text) TO service_role;


-- Retrieve durable, exact release lineage. A historical delivery can remain
-- outcome-unknown while its operational fence is independently superseded.
-- Never infer that the old provider effect did not occur.
CREATE OR REPLACE FUNCTION reality_internal.read_diagnostic_activation_supersession_v1(
 p_prior_request_id uuid,p_expected_current_sha text DEFAULT NULL,p_expected_current_deployment text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $supersession$
DECLARE a record; proof jsonb; n integer;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 old
 WHERE old.request_id=p_prior_request_id AND old.state='CLAIMED_ONCE' AND old.claim_id IS NOT NULL
  AND old.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND old.provider_alias_observed_at IS NULL AND old.provider_alias_observed_deployment_id IS NULL
  AND old.expires_at<clock_timestamp()-interval '2 minutes'
  AND old.claimed_at IS NOT NULL AND old.claimed_at<old.expires_at
  AND old.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND old.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND old.runtime_scope->>'original_work_id'~'^work:[a-f0-9]{32}$'
  AND old.runtime_scope->>'diagnostic_evidence_sha256'~'^sha256:[a-f0-9]{64}$'
  AND old.runtime_scope->>'continuity_head_sha256'~'^sha256:[a-f0-9]{64}$'
  AND old.activation_dispatch->>'state'='QUEUED'
  AND old.activation_dispatch->>'request_id'=old.request_id::text
  AND old.activation_dispatch->>'proposal_fingerprint'=old.proposal_fingerprint
  AND old.activation_dispatch->>'release_sha'=old.release_sha
  AND old.activation_dispatch->>'network_request_id'~'^[1-9][0-9]{0,17}$'
  AND old.activation_dispatch->>'authenticated_at' IS NOT NULL
  AND (old.activation_dispatch->>'authenticated_at')::timestamptz<=old.claimed_at
  AND NOT coalesce(old.activation_authority ? 'rollback_claim_id',false)
  AND NOT EXISTS(SELECT 1 FROM net.http_request_queue h WHERE h.id::text=old.activation_dispatch->>'network_request_id')
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.release_claim_id=old.claim_id);
 IF NOT FOUND THEN RETURN NULL;END IF;
 WITH RECURSIVE witnessed AS MATERIALIZED (
  SELECT b.request_id,b.release_sha,b.release_ref,b.previous_release_sha,b.previous_release_ref,
   b.runtime_scope->>'target_deployment_id' AS deployment,
   b.runtime_scope->>'rollback_previous_deployment_id' AS previous_deployment,
   b.provider_alias_observed_at,b.prepared_at,b.claimed_at,b.claim_id,
   w.worker_run_id,w.release_receipt_sha256,r.finished_at,
   ev.event_id,ev.source_receipt_sha256
  FROM reality_internal.governed_worker_release_approvals_v1 b
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.release_claim_id=b.claim_id
   AND w.owner_id=b.owner_id AND w.shift_id=b.shift_id AND w.running_release_sha=b.release_sha
   AND w.running_release_ref=b.release_ref AND w.operating_lane='NORMAL_SIGNED_SHIFT'
   AND b.capability_key=ANY(w.registered_capabilities)
   AND w.release_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    pg_catalog.concat_ws('|',w.worker_run_id::text,w.owner_id::text,w.shift_id::text,w.running_release_sha,
     w.running_release_ref,w.release_claim_id::text,pg_catalog.array_to_string(w.registered_capabilities,',')),'UTF8')),'hex')
  JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=w.worker_run_id
   AND r.status='COMPLETED' AND r.started_at>=b.provider_alias_observed_at AND r.finished_at>=w.recorded_at
  JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.governed_wake_worker_run_id=w.worker_run_id
   AND ev.release_continuation_claim_id=b.claim_id AND ev.owner_id=b.owner_id AND ev.shift_id=b.shift_id
   AND ev.original_work_id=b.runtime_scope->>'original_work_id' AND ev.source_ref=b.runtime_scope->>'source_ref'
   AND ev.continuity_head_sha256=b.runtime_scope->>'continuity_head_sha256'
   AND ev.continuity_revision::text=b.runtime_scope->>'continuity_revision' AND ev.state='SHADOW_OBSERVED'
   AND ev.source_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND ((ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND r.worker_stage='DIAGNOSTIC_INVESTIGATION_RESPONSE_PUBLICATION')
     OR (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND r.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION')
     OR (ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND r.worker_stage='DIAGNOSTIC_TEST_PREPARATION_RESPONSE_PUBLICATION'))
  WHERE b.owner_id=a.owner_id AND b.shift_id=a.shift_id AND b.scheduled_alias=a.scheduled_alias
   AND b.capability_key=a.capability_key AND b.state='CLAIMED_ONCE' AND b.release_sha<>a.release_sha
   AND b.runtime_scope->>'target_deployment_id'<>a.runtime_scope->>'target_deployment_id'
   AND b.prepared_at>a.claimed_at AND b.provider_alias_observed_at>=b.claimed_at
   AND b.provider_alias_observed_deployment_id=b.runtime_scope->>'target_deployment_id'
   AND b.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","runtime_same_shift_verified":true,"independent_qualification_branch_verified":true,"independent_gateway_ci_verified":true,"independent_diagnostic_ci_verified":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND b.runtime_scope->>'original_work_id'=a.runtime_scope->>'original_work_id'
   AND b.runtime_scope->>'source_ref'=a.runtime_scope->>'source_ref'
   AND b.runtime_scope->>'diagnostic_evidence_sha256'=a.runtime_scope->>'diagnostic_evidence_sha256'
   AND b.runtime_scope->>'diagnostic_incident_id'=a.runtime_scope->>'diagnostic_incident_id'
   AND b.runtime_scope->>'continuity_root_id'=a.runtime_scope->>'continuity_root_id'
   AND b.runtime_scope->>'continuity_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
   AND b.runtime_scope->>'continuity_revision'=a.runtime_scope->>'continuity_revision'
   AND b.runtime_scope->>'plan_fingerprint'=a.runtime_scope->>'plan_fingerprint'
   AND b.independent_ci_run_id>0 AND b.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.provider_release_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.runtime_scope->>'provider_release_proof_sha256'=b.provider_release_proof_sha256
   AND b.runtime_scope->>'independent_isolation_proof_sha256'=b.independent_isolation_proof_sha256
   AND b.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND NOT coalesce(b.activation_authority ? 'rollback_claim_id',false)
 ), chain AS (
  SELECT w.*,ARRAY[w.request_id] AS visited,
   pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('request_id',w.request_id,'claim_id',w.claim_id,
    'release_sha',w.release_sha,'deployment',w.deployment,'alias_observed_at',w.provider_alias_observed_at,
    'worker_run_id',w.worker_run_id,'worker_receipt_sha256',w.release_receipt_sha256,
    'completed_at',w.finished_at,'event_id',w.event_id,'event_receipt_sha256',w.source_receipt_sha256)) AS lineage
  FROM witnessed w
  WHERE w.previous_release_sha=a.previous_release_sha AND w.previous_release_ref=a.previous_release_ref
   AND w.previous_deployment=a.runtime_scope->>'rollback_previous_deployment_id'
  UNION ALL
  SELECT w.*,c.visited||w.request_id,c.lineage||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
   'request_id',w.request_id,'claim_id',w.claim_id,'release_sha',w.release_sha,'deployment',w.deployment,
   'alias_observed_at',w.provider_alias_observed_at,'worker_run_id',w.worker_run_id,
   'worker_receipt_sha256',w.release_receipt_sha256,'completed_at',w.finished_at,
   'event_id',w.event_id,'event_receipt_sha256',w.source_receipt_sha256))
  FROM chain c JOIN witnessed w ON w.previous_release_sha=c.release_sha AND w.previous_release_ref=c.release_ref
   AND w.previous_deployment=c.deployment AND w.prepared_at>=c.provider_alias_observed_at
   AND w.provider_alias_observed_at>c.provider_alias_observed_at
  WHERE NOT w.request_id=ANY(c.visited) AND pg_catalog.cardinality(c.visited)<32
 ), exact_current AS (
  SELECT c.* FROM chain c
  WHERE c.provider_alias_observed_at>a.expires_at+interval '2 minutes'
   AND c.finished_at>=c.provider_alias_observed_at
   AND (p_expected_current_sha IS NULL OR c.release_sha=p_expected_current_sha)
   AND (p_expected_current_deployment IS NULL OR c.deployment=p_expected_current_deployment)
   -- An exact historical anchor may be re-read after its successor activates.
   -- Null arguments retain latest-completed semantics for new historical receipts.
   AND ((p_expected_current_sha IS NOT NULL AND p_expected_current_deployment IS NOT NULL)
    OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>c.provider_alias_observed_at))
 )
 SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'schema','reality-diagnostic-operational-supersession-v1',
  'status','HISTORICAL_OUTCOME_UNKNOWN_CURRENT_RELEASE_CHAIN_VERIFIED',
  'prior_request_id',a.request_id,'prior_claim_id',a.claim_id,'prior_release_sha',a.release_sha,
  'prior_network_request_id',a.activation_dispatch->>'network_request_id','prior_expired_at',a.expires_at,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
  'source_ref',a.runtime_scope->>'source_ref','diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'current_release_sha',c.release_sha,'current_deployment',c.deployment,'release_lineage',c.lineage,
  'historical_outcome_verified',false,'prior_effect_absence_verified',false,'historical_record_preserved',true,
  'replay_authorized',false,'new_authority_granted',false,'execution_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false))->0
 INTO n,proof FROM exact_current c;
 IF n<>1 THEN RETURN NULL;END IF;
 RETURN proof||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(
  pg_catalog.sha256(pg_catalog.convert_to(proof::text,'UTF8')),'hex'));
END $supersession$;
REVOKE ALL ON FUNCTION reality_internal.read_diagnostic_activation_supersession_v1(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;

-- Past is immutable evidence. Present is independently observed activation.
-- Future worker completion is a separate proof obligation, never a precondition
-- for the first eligible wake. No new grant or settlement is derived here.
CREATE OR REPLACE FUNCTION reality_internal.read_diagnostic_activation_present_eligibility_v1(
 p_prior_request_id uuid,p_expected_current_sha text DEFAULT NULL,p_expected_current_deployment text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $present_eligibility$
DECLARE a record; h jsonb; anchored jsonb; result jsonb; n integer;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 old
 WHERE old.request_id=p_prior_request_id;
 IF NOT FOUND THEN RETURN NULL;END IF;
 h:=a.activation_dispatch->'operational_supersession';
 IF h IS NULL THEN
  h:=reality_internal.read_diagnostic_activation_supersession_v1(p_prior_request_id,NULL,NULL);
 END IF;
 IF NOT coalesce(h @> pg_catalog.jsonb_build_object(
  'schema','reality-diagnostic-operational-supersession-v1',
  'status','HISTORICAL_OUTCOME_UNKNOWN_CURRENT_RELEASE_CHAIN_VERIFIED',
  'prior_request_id',a.request_id,'prior_claim_id',a.claim_id,'prior_release_sha',a.release_sha,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
  'source_ref',a.runtime_scope->>'source_ref','diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'historical_outcome_verified',false,'prior_effect_absence_verified',false,'historical_record_preserved',true,
  'replay_authorized',false,'new_authority_granted',false,'execution_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false),false)
 OR h->>'current_release_sha' IS NULL OR h->>'current_deployment' IS NULL
 OR h->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to((h-'receipt_sha256'::text)::text,'UTF8')),'hex')
 THEN RETURN NULL;END IF;
 anchored:=reality_internal.read_diagnostic_activation_supersession_v1(a.request_id,h->>'current_release_sha',h->>'current_deployment');
 IF anchored IS DISTINCT FROM h THEN RETURN NULL;END IF;
 -- Extend only the exact independently observed release chain, not a model
 -- guess, pending packet, transport success, or unobserved alias.
 WITH RECURSIVE qualified AS MATERIALIZED (
  SELECT b.request_id,b.claim_id,b.release_sha,b.release_ref,b.previous_release_sha,b.previous_release_ref,
   b.runtime_scope->>'target_deployment_id' deployment,b.runtime_scope->>'rollback_previous_deployment_id' previous_deployment,
   b.prepared_at,b.claimed_at,b.provider_alias_observed_at,b.runtime_scope,b.activation_dispatch
  FROM reality_internal.governed_worker_release_approvals_v1 b
  WHERE b.owner_id=a.owner_id AND b.shift_id=a.shift_id AND b.scheduled_alias=a.scheduled_alias
   AND b.capability_key=a.capability_key AND b.state='CLAIMED_ONCE' AND b.claim_id IS NOT NULL
   AND b.claimed_at>=b.prepared_at AND b.provider_alias_observed_at>=b.claimed_at
   AND b.provider_alias_observed_deployment_id=b.runtime_scope->>'target_deployment_id'
   AND b.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","runtime_same_shift_verified":true,"independent_qualification_branch_verified":true,"independent_gateway_ci_verified":true,"independent_diagnostic_ci_verified":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   AND b.runtime_scope->>'original_work_id'=a.runtime_scope->>'original_work_id'
   AND b.runtime_scope->>'source_ref'=a.runtime_scope->>'source_ref'
   AND b.runtime_scope->>'continuity_root_id'=a.runtime_scope->>'continuity_root_id'
   AND b.runtime_scope->>'continuity_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
   AND b.runtime_scope->>'continuity_revision'=a.runtime_scope->>'continuity_revision'
   AND b.runtime_scope->>'plan_fingerprint'=a.runtime_scope->>'plan_fingerprint'
   AND b.independent_ci_run_id>0
   AND b.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.provider_release_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.runtime_scope->>'provider_release_proof_sha256'=b.provider_release_proof_sha256
   AND b.runtime_scope->>'independent_isolation_proof_sha256'=b.independent_isolation_proof_sha256
   AND NOT coalesce(b.activation_authority ? 'rollback_claim_id',false)
 ), chain AS (
  SELECT q.*,ARRAY[q.request_id] visited FROM qualified q
   WHERE q.release_sha=h->>'current_release_sha' AND q.deployment=h->>'current_deployment'
   AND q.request_id::text=h->'release_lineage'->-1->>'request_id'
  UNION ALL
  SELECT q.*,c.visited||q.request_id FROM chain c JOIN qualified q
   ON q.previous_release_sha=c.release_sha AND q.previous_release_ref=c.release_ref
   AND q.previous_deployment=c.deployment AND q.prepared_at>=c.provider_alias_observed_at
   AND q.provider_alias_observed_at>c.provider_alias_observed_at
   AND (
    (q.runtime_scope->>'diagnostic_incident_id'=c.runtime_scope->>'diagnostic_incident_id'
     AND q.runtime_scope->>'diagnostic_evidence_sha256'=c.runtime_scope->>'diagnostic_evidence_sha256')
    OR EXISTS(
     SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
     JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id::text=i.source_evidence->'interrupted_operation_receipt'->>'run_id'
      AND r.status='FAILED' AND r.finished_at IS NOT NULL
      AND r.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
     JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
      AND w.owner_id=i.owner_id AND w.shift_id=i.shift_id AND w.release_claim_id=c.claim_id
      AND w.running_release_sha=c.release_sha AND w.release_receipt_sha256=r.interrupted_evidence_failure_v1->>'release_receipt_sha256'
     WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
      AND i.incident_id::text=q.runtime_scope->>'diagnostic_incident_id'
      AND i.evidence_sha256=q.runtime_scope->>'diagnostic_evidence_sha256'
      AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
      AND i.source_evidence @> '{"blocker_code":"LEASE_EXPIRED_UNSETTLED","investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","replay_authorized":false,"execution_authorized":false}'::jsonb
      AND r.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((r.interrupted_evidence_failure_v1-'receipt_sha256'::text)::text,'UTF8')),'hex')
      AND r.interrupted_evidence_failure_v1->>'release_claim_id'=c.claim_id::text
      AND i.source_evidence->>'original_work_id'=q.runtime_scope->>'original_work_id'
      AND i.source_evidence->>'source_ref'=q.runtime_scope->>'source_ref'
      AND c.activation_dispatch->'interruption_preparation' @> pg_catalog.jsonb_build_object(
       'state','QUEUED','preparation_kind','INTERRUPTED_DIAGNOSTIC_SUCCESSOR','target_commit',q.release_sha,
       'target_deployment',q.deployment,'diagnostic_incident_id',i.incident_id,'diagnostic_evidence_sha256',i.evidence_sha256,
       'interruption_receipt_sha256',r.interrupted_evidence_failure_v1->>'receipt_sha256','execution_authorized',false,'production_changed',false)
      AND c.activation_dispatch->'interruption_preparation'->>'authenticated_at' IS NOT NULL
      AND (c.activation_dispatch->'interruption_preparation'->>'authenticated_at')::timestamptz<=q.prepared_at
    ))
  WHERE NOT q.request_id=ANY(c.visited) AND pg_catalog.cardinality(c.visited)<32
 )
 SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'schema','reality-diagnostic-present-eligibility-v1','status','PAST_PROOF_PRESENT_ACTIVATION_VERIFIED',
  'historical_receipt_sha256',h->>'receipt_sha256','prior_request_id',a.request_id,
  'current_request_id',c.request_id,'current_release_sha',c.release_sha,'current_deployment',c.deployment,
  'current_alias_observed_at',c.provider_alias_observed_at,'observed_release_chain',c.visited,
  'future_completion_required_for_settlement',true,'worker_completion_verified_by_this_receipt',false,
  'historical_outcome_verified',false,'replay_authorized',false,'new_authority_granted',false,
  'execution_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false))->0
 INTO n,result FROM chain c
 WHERE (p_expected_current_sha IS NULL OR c.release_sha=p_expected_current_sha)
  AND (p_expected_current_deployment IS NULL OR c.deployment=p_expected_current_deployment)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>c.provider_alias_observed_at);
 IF n<>1 THEN RETURN NULL;END IF;
 RETURN result||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(
  pg_catalog.sha256(pg_catalog.convert_to(result::text,'UTF8')),'hex'));
END $present_eligibility$;
REVOKE ALL ON FUNCTION reality_internal.read_diagnostic_activation_present_eligibility_v1(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;


-- Preserve the first durable supersession receipt without changing the old
-- delivery state or asserting that its effect never happened. The gate still
-- checks the live durable lineage on every new release.
CREATE OR REPLACE FUNCTION reality_internal.record_diagnostic_activation_supersessions_v1(p_shift_id uuid DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $record_supersession$
DECLARE a record; proof jsonb; n integer:=0;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'SUPERSESSION_OBSERVER_POSTGRES_REQUIRED';END IF;
 FOR a IN SELECT r.request_id FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE (p_shift_id IS NULL OR r.shift_id=p_shift_id) AND r.state='CLAIMED_ONCE'
   AND r.provider_alias_observed_at IS NULL AND r.activation_dispatch->>'state'='QUEUED'
   AND NOT coalesce(r.activation_dispatch ? 'operational_supersession',false)
  ORDER BY r.prepared_at LIMIT 50 FOR UPDATE SKIP LOCKED
 LOOP
  proof:=reality_internal.read_diagnostic_activation_supersession_v1(a.request_id,NULL,NULL);
  IF proof IS NULL THEN CONTINUE;END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||
   pg_catalog.jsonb_build_object('operational_supersession',proof)
  WHERE request_id=a.request_id AND NOT coalesce(activation_dispatch ? 'operational_supersession',false);
  IF FOUND THEN n:=n+1;END IF;
 END LOOP;
 RETURN n;
END $record_supersession$;
REVOKE ALL ON FUNCTION reality_internal.record_diagnostic_activation_supersessions_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.notify_qualified_benchmark_activation_v1(p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $event$
DECLARE a record; w record; g jsonb; h text; tok text; bypass text; req bigint; stamp timestamptz:=pg_catalog.clock_timestamp(); marker jsonb; issued bigint; signature text; failed_retry_current boolean:=false; prior_marker jsonb; restart_evidence jsonb; restart_digest text; activation_history jsonb:='[]'::jsonb;
BEGIN
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND state='PREPARED' AND expires_at>stamp
 AND approval_receipt_sha256 IS NULL AND claim_id IS NULL AND provider_alias_observed_at IS NULL
 AND (activation_dispatch IS NULL OR (activation_dispatch->>'state'='QUEUED' AND NOT(activation_dispatch ? 'authenticated_at') AND NOT(activation_dispatch ? 'return_observation') AND NOT(activation_dispatch ? 'preauthentication_restart_history')))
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
 prior_marker:=a.activation_dispatch;
 -- An unlogged transport can disappear on a database restart. Under the
 -- same locked packet, prove authentication never committed, the old
 -- signature expired, and the queue/response are absent. This is a fresh
 -- transport for the unchanged qualified packet, not an effect replay.
 IF prior_marker IS NOT NULL THEN
  IF NOT coalesce(prior_marker @> pg_catalog.jsonb_build_object('state','QUEUED','request_id',a.request_id,
    'proposal_fingerprint',a.proposal_fingerprint,'release_sha',a.release_sha,'target_commit',a.release_sha,
    'target_deployment',a.runtime_scope->>'target_deployment_id','production_changed',false,
    'activation_proven',false,'worker_dispatched_proven',false),false)
   OR coalesce(prior_marker->>'issued_at','') !~ '^[0-9]{1,18}$'
   OR coalesce(prior_marker->>'network_request_id','') !~ '^[1-9][0-9]{0,17}$'
   OR prior_marker->>'queued_at' IS NULL
   OR extract(epoch FROM stamp)<=(prior_marker->>'issued_at')::bigint+120
   OR pg_catalog.pg_postmaster_start_time()<=(prior_marker->>'queued_at')::timestamptz
   OR EXISTS(SELECT 1 FROM net.http_request_queue x WHERE x.id=(prior_marker->>'network_request_id')::bigint)
   OR EXISTS(SELECT 1 FROM net._http_response x WHERE x.id=(prior_marker->>'network_request_id')::bigint AND x.created>=(prior_marker->>'queued_at')::timestamptz)
  THEN RETURN pg_catalog.jsonb_build_object('state','NO_CURRENT_UNDISPATCHED_QUALIFIED_PACKET');END IF;
 END IF;
 -- Serialise competing release events for the same stable alias. A prior
 -- unresolved provider delivery must be reconciled, not overtaken.
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
 OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 prior
  WHERE prior.scheduled_alias=a.scheduled_alias AND prior.request_id<>a.request_id
   AND prior.activation_dispatch->>'state' IN ('CLAIMED_FOR_QUEUE','QUEUED','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY')
   AND prior.provider_alias_observed_at IS NULL
   AND reality_internal.read_diagnostic_activation_present_eligibility_v1(prior.request_id,a.previous_release_sha,a.runtime_scope->>'rollback_previous_deployment_id') IS NULL
   -- A terminal, earlier diagnostic request with a later independently
   -- observed same-original alias is no longer the current alias fence.
   -- Never rewrite its historical outcome or permit replay.
   AND NOT (prior.state='CLAIMED_ONCE' AND prior.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
    AND prior.runtime_scope->>'diagnostic_only'='true'
    AND EXISTS(SELECT 1 FROM net._http_response hret
     JOIN reality_internal.governed_worker_release_approvals_v1 observed
      ON observed.scheduled_alias=prior.scheduled_alias AND observed.owner_id=prior.owner_id AND observed.shift_id=prior.shift_id
       AND observed.capability_key=prior.capability_key AND observed.state='CLAIMED_ONCE'
       AND observed.runtime_scope->>'diagnostic_only'='true'
       AND observed.runtime_scope->>'original_work_id'=prior.runtime_scope->>'original_work_id'
       AND observed.runtime_scope->>'source_ref'=prior.runtime_scope->>'source_ref'
       AND observed.runtime_scope->>'diagnostic_evidence_sha256'=prior.runtime_scope->>'diagnostic_evidence_sha256'
       AND observed.provider_alias_observed_at>hret.created AND observed.prepared_at>hret.created
       AND observed.provider_alias_observed_at>=observed.claimed_at
       AND observed.provider_alias_observed_deployment_id=observed.runtime_scope->>'target_deployment_id'
       AND observed.release_sha=a.previous_release_sha AND observed.release_ref=a.previous_release_ref
       AND observed.runtime_scope->>'target_deployment_id'=a.runtime_scope->>'rollback_previous_deployment_id'
     WHERE hret.id::text=prior.activation_dispatch->>'network_request_id' AND hret.status_code=503
      AND hret.timed_out IS FALSE AND hret.error_msg IS NULL
      AND CASE WHEN hret.content IS JSON THEN hret.content::jsonb->>'status'='GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED' ELSE false END)))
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
 IF a.runtime_scope->>'diagnostic_review_continuation_v1'='true'
  AND a.runtime_scope->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
  AND a.runtime_scope->>'diagnostic_review_receipt_sha256' IS NULL
  AND pg_catalog.to_regprocedure('reality_internal.read_failed_qualifier_diagnostic_retry_v1(uuid)') IS NOT NULL THEN
  SELECT EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
   WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id
    AND i.incident_id::text=a.runtime_scope->>'diagnostic_incident_id'
    AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256' AND i.phase='BLOCKED_NEEDS_EVIDENCE'
    AND EXISTS(
   SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 prior
   CROSS JOIN LATERAL (SELECT reality_internal.read_failed_qualifier_diagnostic_retry_v1(prior.claim_id) AS proof) p
   WHERE prior.owner_id=a.owner_id AND prior.shift_id=a.shift_id AND prior.scheduled_alias=a.scheduled_alias
    AND prior.state='CLAIMED_ONCE' AND prior.capability_key=a.capability_key
    AND prior.release_sha=a.previous_release_sha AND prior.release_ref=a.previous_release_ref
    AND prior.provider_alias_observed_at IS NOT NULL
    AND prior.provider_alias_observed_deployment_id=a.runtime_scope->>'rollback_previous_deployment_id'
    AND prior.release_sha<>a.release_sha AND prior.runtime_scope->>'target_deployment_id'<>a.runtime_scope->>'target_deployment_id'
    AND p.proof->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
    AND p.proof->>'diagnostic_incident_id'=i.incident_id::text
    AND p.proof->>'diagnostic_evidence_sha256'=i.evidence_sha256
    AND p.proof->>'original_work_id'=a.runtime_scope->>'original_work_id'
    AND p.proof->>'source_ref'=a.runtime_scope->>'source_ref'
    AND p.proof->>'continuity_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
    AND p.proof->>'continuity_revision'=a.runtime_scope->>'continuity_revision'
    AND p.proof @> '{"diagnostic_only":true,"execution_authorized":false,"replay_authorized":false,"new_attempt_authorized":false,"production_changed":false}'::jsonb
    AND prior.activation_dispatch->'diagnostic_retry_preparation' @> pg_catalog.jsonb_build_object(
     'state','QUEUED','preparation_kind','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY','target_commit',a.release_sha,
     'target_deployment',a.runtime_scope->>'target_deployment_id','diagnostic_incident_id',i.incident_id,
     'diagnostic_evidence_sha256',i.evidence_sha256,'retry_receipt_sha256',p.proof->>'receipt_sha256',
     'grant_receipt_sha256',g->>'grant_receipt_sha256','execution_authorized',false,'production_changed',false)
    AND (prior.activation_dispatch->'diagnostic_retry_preparation'->>'authenticated_at')::timestamptz<=a.prepared_at
    AND a.prepared_at>(p.proof->'last_investigation_failure'->>'failed_at')::timestamptz
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=prior.scheduled_alias AND newer.provider_alias_observed_at>prior.provider_alias_observed_at)
  )) INTO failed_retry_current;
 END IF;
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
 AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256'
 AND (i.phase='DETECTED' OR (i.phase='BLOCKED_NEEDS_EVIDENCE' AND failed_retry_current) OR (i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  AND a.runtime_scope->>'diagnostic_review_continuation_v1'='true'
  AND reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
   a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
   a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint)->>'evidence_kind'='QUALIFIER_ARCHITECTURE_DIAGNOSTIC')))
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
 IF prior_marker IS NOT NULL THEN
  -- Retain the existing verifier's source qualification and the exact
  -- standing grant; do not label a provider outcome verified.
  IF prior_marker->>'grant_id' IS DISTINCT FROM g->>'grant_id' THEN
   RETURN pg_catalog.jsonb_build_object('state','ACTIVATION_RESTART_GRANT_MISMATCH');END IF;
  restart_evidence:=pg_catalog.jsonb_build_object('schema','reality-activation-preauthentication-restart-v1',
   'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
   'source_ref',a.runtime_scope->>'source_ref','continuity_root_id',a.runtime_scope->>'continuity_root_id',
   'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
   'request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'release_sha',a.release_sha,
   'target_deployment',a.runtime_scope->>'target_deployment_id','grant_receipt_sha256',g->>'grant_receipt_sha256',
   'network_request_id',prior_marker->>'network_request_id','prior_issued_at',prior_marker->>'issued_at',
   'queued_at',prior_marker->>'queued_at','database_started_at',pg_catalog.pg_postmaster_start_time(),
   'observed_at',stamp,'authentication_commit_observed_absent',true,'previous_signature_expired',true,
   'activation_proven',false,'provider_outcome_verified',false,'investigation_only',true,
   'root_cause_verified',false,'replay_authorized',false,'execution_authorized',false,
   'installation_authorized',false,'production_changed',false,'original_job_completed',false,
   'next_governed_action','FRESH_EXACT_ACTIVATION_TRANSPORT');
  restart_digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(restart_evidence::text,'UTF8')),'hex');
  INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,kind,evidence_key,error_summary,evidence_sha256,source_evidence)
   VALUES(a.owner_id,a.shift_id,'ELIGIBLE_WORK_NO_DISPATCH',pg_catalog.substr(restart_digest,8),
    'Activation transport interrupted before authentication; exact packet preserved and fresh transport qualified without replay.',restart_digest,restart_evidence)
   ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING;
  activation_history:=pg_catalog.jsonb_build_array(prior_marker||pg_catalog.jsonb_build_object('restart_observation',
   restart_evidence||pg_catalog.jsonb_build_object('receipt_sha256',restart_digest)));
 END IF;
 issued:=floor(extract(epoch FROM pg_catalog.clock_timestamp()))::bigint;
 signature:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',
  'SWITCH_EXACT_APPROVED_RELEASE',a.request_id::text,a.proposal_fingerprint,a.release_sha,a.runtime_scope->>'target_deployment_id',issued::text),'UTF8'),
  pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
 marker:=pg_catalog.jsonb_build_object('issued_at',issued,'target_commit',a.release_sha,'target_deployment',a.runtime_scope->>'target_deployment_id','state','CLAIMED_FOR_QUEUE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
 'grant_id',g->>'grant_id','release_sha',a.release_sha,'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
 'claimed_at',stamp,'production_changed',false,'activation_proven',false,'worker_dispatched_proven',false);
 IF prior_marker IS NOT NULL THEN marker:=marker||pg_catalog.jsonb_build_object('preauthentication_restart_history',activation_history,'preauthentication_restart_receipt_sha256',restart_digest);END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=marker WHERE request_id=a.request_id AND state='PREPARED' AND activation_dispatch IS NOT DISTINCT FROM prior_marker;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('state','ACTIVATION_TRANSPORT_ALREADY_CLAIMED');END IF;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:=pg_catalog.jsonb_build_object('intent','SWITCH_EXACT_APPROVED_RELEASE','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',signature),
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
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
DECLARE req uuid; predecessor record; current_marker jsonb;
BEGIN
 IF TG_TABLE_NAME='governed_worker_release_approvals_v1' THEN
  -- A previously authenticated controller can return late after a database
  -- restart. Serialize exact reviewed preparation against the same locked
  -- predecessor used by the notifier; do not allow an old or unrelated
  -- target to create a successor packet or cause an activation wake.
  IF NEW.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN
   FOR predecessor IN SELECT a.* FROM reality_internal.governed_worker_release_approvals_v1 a
    WHERE a.request_id<>NEW.request_id AND a.owner_id=NEW.owner_id AND a.shift_id=NEW.shift_id
     AND a.scheduled_alias=NEW.scheduled_alias AND a.state='CLAIMED_ONCE'
     AND a.runtime_scope->>'original_work_id'=NEW.runtime_scope->>'original_work_id'
     AND a.runtime_scope->>'source_ref'=NEW.runtime_scope->>'source_ref'
     AND a.activation_dispatch->'review_preparation'->>'diagnostic_review_receipt_sha256'=NEW.runtime_scope->>'diagnostic_review_receipt_sha256'
     AND (a.activation_dispatch->'review_preparation' ? 'restart_gap_observation'
       OR a.activation_dispatch->'review_preparation' ? 'restart_reconciliation_receipt_sha256')
    FOR UPDATE OF a
   LOOP
    current_marker:=predecessor.activation_dispatch->'review_preparation';
    IF coalesce(current_marker->>'restart_reconciliation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
     OR current_marker->>'state' IS DISTINCT FROM 'QUEUED'
     OR current_marker->>'authenticated_at' IS NULL
     OR current_marker->>'target_commit' IS DISTINCT FROM NEW.release_sha
     OR current_marker->>'target_deployment' IS DISTINCT FROM NEW.runtime_scope->>'target_deployment_id'
     OR predecessor.release_sha IS DISTINCT FROM NEW.previous_release_sha
     OR predecessor.release_ref IS DISTINCT FROM NEW.previous_release_ref
     OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(predecessor.activation_dispatch->'review_preparation_history','[]'::jsonb)) AS prior_marker
       WHERE prior_marker->'restart_gap_observation'->>'receipt_sha256'=current_marker->>'restart_reconciliation_receipt_sha256'
        AND prior_marker->'return_observation'->>'status'='FRESH_PREPARATION_ONLY_FENCED'
        AND prior_marker->'return_observation'->>'restart_receipt_sha256'=current_marker->>'restart_reconciliation_receipt_sha256')
     OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 other
       WHERE other.request_id<>NEW.request_id AND other.owner_id=NEW.owner_id AND other.shift_id=NEW.shift_id
        AND other.scheduled_alias=NEW.scheduled_alias AND other.state<>'EXPIRED_UNAPPROVED'
        AND other.runtime_scope->>'diagnostic_test_preparation_v1'='true'
        AND other.runtime_scope->>'original_work_id'=NEW.runtime_scope->>'original_work_id'
        AND other.runtime_scope->>'source_ref'=NEW.runtime_scope->>'source_ref'
        AND other.runtime_scope->>'diagnostic_review_receipt_sha256'=NEW.runtime_scope->>'diagnostic_review_receipt_sha256')
    THEN RAISE EXCEPTION 'DIAGNOSTIC_RESTART_PREPARATION_FRONTIER_FENCE';END IF;
   END LOOP;
  END IF;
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
