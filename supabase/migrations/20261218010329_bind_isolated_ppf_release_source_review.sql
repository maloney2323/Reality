-- A release source seen during approval preparation is historical evidence,
-- not an admitted observation, authorization, verification result, or wake.
CREATE TABLE IF NOT EXISTS reality_internal.isolate_ppf_release_source_review_v1 (
 review_id text PRIMARY KEY CHECK (review_id = 'PPF-RELEASE-01'),
 owner_binding_sha256 text NOT NULL CHECK (owner_binding_sha256 ~ '^[a-f0-9]{64}$'),
 deployment_id text NOT NULL CHECK (deployment_id ~ '^dpl_[A-Za-z0-9]{16,48}$'),
 revision text NOT NULL CHECK (revision ~ '^[a-f0-9]{40}$'),
 ready_at timestamptz NOT NULL,
 read_at timestamptz NOT NULL CHECK (read_at >= ready_at),
 run_id text NOT NULL CHECK (run_id ~ '^[1-9][0-9]{0,14}$'),
 run_attempt integer NOT NULL CHECK (run_attempt BETWEEN 1 AND 100000),
 job_id text NOT NULL CHECK (job_id ~ '^[1-9][0-9]{0,14}$')
);
ALTER TABLE reality_internal.isolate_ppf_release_source_review_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_ppf_release_source_review_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_read_isolate_ppf_release_source_review_v1(p_owner uuid,p_review text)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $review$
 SELECT jsonb_build_object(
  'status','PPF_RELEASE_SOURCE_RECORD_PENDING_APPROVAL_WIRING',
  'review_id',s.review_id,'source_system','vercel-deployment','deployment_id',s.deployment_id,
  'revision',s.revision,'provider_state','READY','ready_at',s.ready_at,'read_at',s.read_at,
  'verifier_source_system','github-actions','repository','maloney2323/Reality',
  'run_id',s.run_id,'run_attempt',s.run_attempt,'job_id',s.job_id,
  'scope_fingerprint','sha256:'||encode(sha256(convert_to(jsonb_build_array(
   'ppf-release-source-review-v1',s.review_id,s.owner_binding_sha256,s.deployment_id,s.revision,
   extract(epoch from s.ready_at),extract(epoch from s.read_at),'maloney2323/Reality',
   s.run_id,s.run_attempt,s.job_id)::text,'UTF8')),'hex'),
  'read_only',true,'source_read_authorized',false,'owner_approval_ready',false,
  'shift_started',false,'model_inquiry_authorized',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false)
 FROM reality_internal.isolate_ppf_release_source_review_v1 s
 WHERE s.review_id=p_review AND s.read_at<=statement_timestamp()
  AND s.owner_binding_sha256=encode(sha256(convert_to('reality:rlt-01:scope-owner:v1|'||p_owner::text,'UTF8')),'hex')
$review$;
REVOKE ALL ON FUNCTION public.reality_read_isolate_ppf_release_source_review_v1(uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_isolate_ppf_release_source_review_v1(uuid,text) TO service_role;
