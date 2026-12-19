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
