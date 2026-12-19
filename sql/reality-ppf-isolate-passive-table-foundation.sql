-- Passive table foundation for the consolidated PPF isolate candidate.
-- Source: ae04ff306418c5080367a79cdf2312e656603e3a.
-- Stage with the complete rollout, in one controlled migration transaction.
-- Deliberately fail on existing names; do not silently accept incompatible schemas.
-- No data changes, triggers, schedulers, grants, public RPCs, or work activation.

-- 20261102_verified_candidate_receipt_release_v1.sql
CREATE TABLE reality_internal.verified_capability_receipt_releases_v1 (
  receipt_id text primary key check(receipt_id ~ '^candidate-receipt:[a-f0-9]{32}$'),
  source_issue integer not null check(source_issue>0),
  provider_run_id bigint not null check(provider_run_id>0),
  provider_repository_sha text not null check(provider_repository_sha ~ '^[a-f0-9]{40}$'),
  source_sha256 text not null check(source_sha256 ~ '^[a-f0-9]{64}$'),
  verifier_archive_sha256 text not null check(verifier_archive_sha256 ~ '^[a-f0-9]{64}$'),
  proposal_archive_sha256 text not null check(proposal_archive_sha256 ~ '^[a-f0-9]{64}$'),
  verifier_report_sha256 text not null check(verifier_report_sha256 ~ '^[a-f0-9]{64}$'),
  independent_job_id bigint not null check(independent_job_id>0),
  verified_checks integer not null check(verified_checks>0),
  frozen_test_sha256 text not null check(frozen_test_sha256 ~ '^[a-f0-9]{64}$'),
  report jsonb not null,
  provider_proof jsonb not null,
  released_at timestamptz not null default clock_timestamp(),
  unique(provider_run_id,source_sha256,verifier_archive_sha256)
);

-- 20261103_owner_scoped_market_intelligence_v1.sql
CREATE TABLE reality_internal.market_research_receipts_v1 (
 receipt_id uuid primary key default pg_catalog.gen_random_uuid(),
 owner_id uuid not null,
 report_sha256 text not null check (report_sha256 ~ '^[a-f0-9]{64}$'),
 source_commit_sha text not null check (source_commit_sha ~ '^[a-f0-9]{40}$'),
 report jsonb not null,
 candidate_count integer not null check (candidate_count between 0 and 4),
 created_at timestamptz not null default pg_catalog.now(),
 unique(owner_id,report_sha256)
);

-- 20261103_market_stage_autonomous_recovery_v1.sql
CREATE TABLE reality_internal.market_stage_investigations_v1(
 owner_id uuid not null,
 receipt_id uuid not null references reality_internal.market_research_receipts_v1(receipt_id),
 finding_fingerprint text not null check (finding_fingerprint ~ '^[a-f0-9]{64}$'),
 report_sha256 text not null check (report_sha256 ~ '^[a-f0-9]{64}$'),
 source_commit_sha text not null check (source_commit_sha ~ '^[a-f0-9]{40}$'),
 finding_title text not null check (length(finding_title) between 1 and 150),
 phase text not null check(phase in
  ('EVIDENCE_INSPECTED_INDEPENDENT_TEST_REQUIRED','INVESTIGATION_ADMITTED_READ_ONLY')),
 diagnosis_code text not null check(diagnosis_code in
  ('RESEARCH_TO_INVESTIGATION_HANDOFF_MISSING',
   'INDEPENDENT_FROZEN_FAILURE_PROOF_MISSING')),
 next_action text not null default 'REQUIRE_INDEPENDENT_FROZEN_FAILURE_REPRODUCTION'
  check(next_action='REQUIRE_INDEPENDENT_FROZEN_FAILURE_REPRODUCTION'),
 source_urls jsonb not null check(jsonb_typeof(source_urls)='array'),
 independent_test_required text not null,
 stage_repair_verified boolean not null default false check(stage_repair_verified=true),
 verified_missing_capability boolean not null default false check(verified_missing_capability=false),
 executable_job_created boolean not null default false check(executable_job_created=false),
 owner_install_authorized boolean not null default false check(owner_install_authorized=false),
 production_changed boolean not null default false check(production_changed=false),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 primary key(owner_id,receipt_id,finding_fingerprint)
);

-- 20261103_autonomous_prehome_market_assessment_v1.sql
CREATE TABLE reality_internal.market_finding_assessments_v1(
  owner_id uuid not null,
  receipt_id uuid not null,
  finding_fingerprint text not null check(finding_fingerprint ~ '^[a-f0-9]{64}$'),
  report_sha256 text not null check(report_sha256 ~ '^[a-f0-9]{64}$'),
  source_commit_sha text not null check(source_commit_sha ~ '^[a-f0-9]{40}$'),
  assessment jsonb not null check(pg_catalog.jsonb_typeof(assessment)='object'),
  assessment_sha256 text not null check(assessment_sha256 ~ '^[a-f0-9]{64}$'),
  assessed_at timestamptz not null default pg_catalog.now(),
  primary key(owner_id,receipt_id,finding_fingerprint),
  foreign key(owner_id,receipt_id,finding_fingerprint)
   references reality_internal.market_stage_investigations_v1
    (owner_id,receipt_id,finding_fingerprint)
);

-- 20261103_capability_discovery_audit_history_v1.sql
CREATE TABLE reality_internal.capability_discovery_audit_sightings_v1 (
 owner_id uuid not null,
 fingerprint text not null check (fingerprint ~ '^[a-f0-9]{64}$'),
 kind text not null check (kind in ('SOURCE_VERIFIED_GAP','REPEATED_CI_FAILURE')),
 evidence_url text not null,
 original_work_id text,
 first_seen_at timestamptz not null default now(),
 last_seen_at timestamptz not null default now(),
 observation_count integer not null default 1,
 primary key (owner_id,fingerprint)
);

-- 20261103_verified_candidate_scoped_handoff_v1.sql
CREATE TABLE reality_internal.verified_candidate_handoffs_v1 (
 handoff_id text primary key,
 owner_id uuid not null,
 conversation_id uuid not null,
 historical_original_work_id text not null,
 historical_original_work_event_id uuid not null,
 goal_id text not null,
 receipt_id text not null references reality_internal.verified_capability_receipt_releases_v1(receipt_id),
 source_issue integer not null,
 candidate_sha256 text not null check(candidate_sha256 ~ '^[0-9a-f]{64}$'),
 execution_generation integer not null default 1 check(execution_generation>0),
 phase text not null default 'AWAITING_FRESH_OWNER_WORK_BINDING'
   check(phase='AWAITING_FRESH_OWNER_WORK_BINDING'),
 owner_install_authorized boolean not null default false check(owner_install_authorized=false),
 original_job_completed boolean not null default false check(original_job_completed=false),
 production_changed boolean not null default false check(production_changed=false),
 created_at timestamptz not null default now(),
 unique(historical_original_work_id,candidate_sha256,execution_generation),
 unique(receipt_id,execution_generation)
);

-- 20261117_standing_routine_discovery_delegation_v1.sql
CREATE TABLE reality_internal.owner_routine_delegation_events_v1(
 event_id uuid primary key default gen_random_uuid(),
 owner_id uuid not null,
 enabled boolean not null,
 scope text not null,
 recorded_at timestamptz not null default clock_timestamp()
);

CREATE TABLE reality_internal.external_outcome_verdict_correction_v1(
 correction_id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
 owner_id uuid NOT NULL,
 target_event_id uuid NOT NULL REFERENCES reality_internal.external_universe_verified_readback_v1(target_event_id),
 source_grant_id uuid NOT NULL UNIQUE REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id),
 prior_verifier_receipt_sha256 text NOT NULL,
 receipt_sha256 text NOT NULL UNIQUE,
 proof jsonb NOT NULL,
 known_at timestamptz NOT NULL,
 UNIQUE(target_event_id,prior_verifier_receipt_sha256)
);

CREATE TABLE reality_internal.external_verifier_recheck_candidate_v1(
  trigger_event_id uuid NOT NULL REFERENCES reality_internal.external_observation_source_scope_v1(event_id),
  previous_event_id uuid NOT NULL REFERENCES reality_internal.external_universe_verified_readback_v1(target_event_id),
  owner_id uuid NOT NULL,
  source_scope_id uuid NOT NULL,
  source_scope_revision text NOT NULL,
  grant_activated_at timestamptz NOT NULL,
  new_evidence_receipt_sha256 text NOT NULL,
  verdict_receipt_sha256 text NOT NULL,
  known_at timestamptz NOT NULL,
  PRIMARY KEY(trigger_event_id,verdict_receipt_sha256),
  CHECK(trigger_event_id<>previous_event_id)
);

CREATE TABLE reality_internal.external_verifier_source_challenge_v1(
  correction_id uuid PRIMARY KEY REFERENCES reality_internal.external_outcome_verdict_correction_v1(correction_id),
  owner_id uuid NOT NULL,
  scope_id uuid NOT NULL,
  scope_revision text NOT NULL,
  grant_activated_at timestamptz NOT NULL,
  verifier_source_system text NOT NULL,
  verifier_source_ref text NOT NULL,
  target_claim_sha256 text NOT NULL,
  correction_evidence_sha256 text NOT NULL,
  prior_distinct_correction_id uuid REFERENCES reality_internal.external_outcome_verdict_correction_v1(correction_id),
  known_at timestamptz NOT NULL
);

CREATE TABLE reality_internal.external_verifier_recheck_judgment_v1(
  allowance_id uuid PRIMARY KEY,
  trigger_event_id uuid NOT NULL,
  verdict_receipt_sha256 text NOT NULL,
  check_source_grant_id uuid NOT NULL REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id),
  expires_at timestamptz NOT NULL,
  revoked_at timestamptz,
  check_cost_units int NOT NULL CHECK(check_cost_units>=0),
  read_budget_units int NOT NULL CHECK(read_budget_units>=0),
  check_duration_ms int NOT NULL CHECK(check_duration_ms>=0),
  useful_until timestamptz NOT NULL,
  lease_id uuid,
  lease_until timestamptz,
  receipt jsonb,
  UNIQUE(trigger_event_id,verdict_receipt_sha256),
  FOREIGN KEY(trigger_event_id,verdict_receipt_sha256)
    REFERENCES reality_internal.external_verifier_recheck_candidate_v1(trigger_event_id,verdict_receipt_sha256),
  CHECK ((lease_id IS NULL)=(lease_until IS NULL)),
  CHECK (receipt IS NULL OR lease_id IS NOT NULL)
);

CREATE TABLE reality_internal.external_verifier_evidence_origin_v1(
 owner_id uuid NOT NULL,
 target_event_id uuid NOT NULL REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 source_scope_revision text NOT NULL CHECK(source_scope_revision ~ '^sha256:[0-9a-f]{64}$'),
 grant_activated_at timestamptz NOT NULL,
 evidence_receipt_sha256 text NOT NULL CHECK(evidence_receipt_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 upstream_receipt_sha256 text CHECK(upstream_receipt_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 primary_origin boolean NOT NULL,
 provenance_attestation_sha256 text NOT NULL CHECK(provenance_attestation_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 learned_at timestamptz NOT NULL,
 revoked_at timestamptz,
 PRIMARY KEY(owner_id,target_event_id,source_scope_revision,grant_activated_at,evidence_receipt_sha256),
 CHECK(primary_origin=(upstream_receipt_sha256 IS NULL)),
 CHECK(upstream_receipt_sha256 IS DISTINCT FROM evidence_receipt_sha256)
);

CREATE TABLE reality_internal.external_verifier_dependency_evidence_v1(
 successor_allowance_id uuid PRIMARY KEY REFERENCES reality_internal.external_verifier_recheck_judgment_v1(allowance_id),
 hypothesis_sha256 text NOT NULL CHECK(hypothesis_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 mechanism_event_id uuid NOT NULL REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 mechanism_verdict_sha256 text NOT NULL CHECK(mechanism_verdict_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 mechanism_source_grant_id uuid NOT NULL REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id),
 linked_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 revoked_at timestamptz
);

CREATE TABLE reality_internal.external_universe_verdict_reconsideration_v1(
 correction_id uuid NOT NULL REFERENCES reality_internal.external_outcome_verdict_correction_v1(correction_id),
 decision_event_id uuid NOT NULL REFERENCES reality_internal.external_universe_inquiry_v1(event_id),
 decision_receipt_sha256 text NOT NULL,
 source_scope_id uuid NOT NULL,
 source_scope_revision text NOT NULL,
 grant_activated_at timestamptz NOT NULL,
 PRIMARY KEY(correction_id,decision_event_id)
);

CREATE TABLE reality_internal.ppf_exact_forecast_v1(
 forecast_id uuid PRIMARY KEY,
 owner_id uuid NOT NULL,
 target_event_id uuid NOT NULL REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 target_receipt_sha256 text NOT NULL,
 target_claim_sha256 text NOT NULL,
 source_grant_id uuid NOT NULL REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id),
 scope_revision text NOT NULL,
 grant_activated_at timestamptz NOT NULL,
 previous_forecast_id uuid UNIQUE REFERENCES reality_internal.ppf_exact_forecast_v1(forecast_id),
 issued_at timestamptz NOT NULL,
 evidence_known_as_of timestamptz NOT NULL CHECK(evidence_known_as_of<=issued_at),
 expected_from timestamptz NOT NULL CHECK(expected_from>issued_at),
 expected_by timestamptz NOT NULL CHECK(expected_by>=expected_from),
 success_probability numeric NOT NULL CHECK(success_probability BETWEEN 0 AND 1),
 basis jsonb NOT NULL
);

CREATE TABLE reality_internal.ppf_exact_forecast_evaluation_v1(
 forecast_id uuid PRIMARY KEY REFERENCES reality_internal.ppf_exact_forecast_v1(forecast_id),
 outcome_receipt_sha256 text NOT NULL,
 evaluation jsonb NOT NULL
);

CREATE INDEX IF NOT EXISTS external_verifier_source_challenge_basis_v1
 ON reality_internal.external_verifier_source_challenge_v1(
  owner_id,scope_id,scope_revision,grant_activated_at,verifier_source_system,verifier_source_ref,known_at DESC);

ALTER TABLE reality_internal.external_verifier_recheck_judgment_v1
 ADD COLUMN IF NOT EXISTS previous_check_allowance_id uuid UNIQUE
  REFERENCES reality_internal.external_verifier_recheck_judgment_v1(allowance_id)
  CHECK (previous_check_allowance_id<>allowance_id),
 ADD COLUMN IF NOT EXISTS signal_checkpoint jsonb,
 ADD COLUMN IF NOT EXISTS check_lease_id uuid,
 ADD COLUMN IF NOT EXISTS check_lease_until timestamptz,
 ADD COLUMN IF NOT EXISTS check_started_at timestamptz,
 ADD COLUMN IF NOT EXISTS check_receipt jsonb;

ALTER TABLE reality_internal.external_verifier_recheck_judgment_v1
 ADD COLUMN IF NOT EXISTS mechanism_check_kind text CHECK(mechanism_check_kind IN ('SOURCE','ASSUMPTION','METHOD','MODEL','CAUSAL'));

CREATE UNIQUE INDEX IF NOT EXISTS external_verifier_mechanism_allowance_once_v1
 ON reality_internal.external_verifier_recheck_judgment_v1(check_source_grant_id) WHERE mechanism_check_kind IS NOT NULL;

ALTER TABLE reality_internal.external_universe_verdict_reconsideration_v1
 ADD COLUMN IF NOT EXISTS wake_id uuid NOT NULL DEFAULT pg_catalog.gen_random_uuid(),
 ADD COLUMN IF NOT EXISTS claim_id uuid,
 ADD COLUMN IF NOT EXISTS claim_until timestamptz,
 ADD COLUMN IF NOT EXISTS receipt jsonb;

CREATE UNIQUE INDEX IF NOT EXISTS external_universe_verdict_wake_id_v1
 ON reality_internal.external_universe_verdict_reconsideration_v1(wake_id);

ALTER TABLE reality_internal.external_universe_verdict_reconsideration_v1
 ADD COLUMN IF NOT EXISTS published_at timestamptz;

CREATE UNIQUE INDEX IF NOT EXISTS external_verifier_recheck_source_once_v1
 ON reality_internal.external_verifier_recheck_judgment_v1(check_source_grant_id);

CREATE UNIQUE INDEX IF NOT EXISTS ppf_exact_forecast_initial_v1 ON reality_internal.ppf_exact_forecast_v1(source_grant_id)
 WHERE previous_forecast_id IS NULL;

ALTER TABLE reality_internal.verified_capability_receipt_releases_v1 ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE reality_internal.verified_capability_receipt_releases_v1 FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE reality_internal.market_research_receipts_v1 ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE reality_internal.market_research_receipts_v1 FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE reality_internal.market_stage_investigations_v1 ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE reality_internal.market_stage_investigations_v1 FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE reality_internal.market_finding_assessments_v1 ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE reality_internal.market_finding_assessments_v1 FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE reality_internal.capability_discovery_audit_sightings_v1 ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE reality_internal.capability_discovery_audit_sightings_v1 FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE reality_internal.verified_candidate_handoffs_v1 ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE reality_internal.verified_candidate_handoffs_v1 FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE reality_internal.owner_routine_delegation_events_v1 ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE reality_internal.owner_routine_delegation_events_v1 FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE reality_internal.external_outcome_verdict_correction_v1 ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE reality_internal.external_outcome_verdict_correction_v1 FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE reality_internal.external_verifier_recheck_candidate_v1 ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE reality_internal.external_verifier_recheck_candidate_v1 FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE reality_internal.external_verifier_source_challenge_v1 ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE reality_internal.external_verifier_source_challenge_v1 FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE reality_internal.external_verifier_recheck_judgment_v1 ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE reality_internal.external_verifier_recheck_judgment_v1 FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE reality_internal.external_verifier_evidence_origin_v1 ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE reality_internal.external_verifier_evidence_origin_v1 FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE reality_internal.external_verifier_dependency_evidence_v1 ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE reality_internal.external_verifier_dependency_evidence_v1 FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE reality_internal.external_universe_verdict_reconsideration_v1 ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE reality_internal.external_universe_verdict_reconsideration_v1 FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE reality_internal.ppf_exact_forecast_v1 ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE reality_internal.ppf_exact_forecast_v1 FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE reality_internal.ppf_exact_forecast_evaluation_v1 ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE reality_internal.ppf_exact_forecast_evaluation_v1 FROM PUBLIC, anon, authenticated, service_role;
