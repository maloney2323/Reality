-- Draft, isolate-only. Run after the qualified foundation and GitHub intake.
-- No allowance rows, privileges to insert them, configuration or model calls.
BEGIN;
CREATE TABLE reality_internal.ppf_draft_reconsideration_allowances_v1 (
 event_id uuid PRIMARY KEY REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 owner_id uuid NOT NULL,
 source_ref text NOT NULL CHECK (source_ref='provider:github-work:maloney2323/Reality'),
 source_receipt_sha256 text NOT NULL CHECK(source_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 scope_id uuid NOT NULL,
 scope_revision text NOT NULL CHECK(scope_revision ~ '^sha256:[a-f0-9]{64}$'),
 grant_activated_at timestamptz NOT NULL,
 approved_at timestamptz NOT NULL,
 expires_at timestamptz NOT NULL CHECK(expires_at>approved_at AND expires_at<=approved_at+interval '30 minutes'),
 revoked_at timestamptz,
 claim_id uuid,
 snapshot_sha256 text,
 basis_sha256 text,
 draft_sha256 text,
 objection_sha256 text,
 reconsideration_receipt_sha256 text,
 consumed_at timestamptz,
 finalized_decision_sha256 text,
 finalized_at timestamptz,
 CHECK(revoked_at IS NULL OR revoked_at>=approved_at),
 CHECK ((claim_id IS NULL)=(consumed_at IS NULL) AND (consumed_at IS NULL)=
  (snapshot_sha256 IS NULL AND basis_sha256 IS NULL AND draft_sha256 IS NULL AND objection_sha256 IS NULL AND reconsideration_receipt_sha256 IS NULL)),
 CHECK ((finalized_at IS NULL)=(finalized_decision_sha256 IS NULL))
);
ALTER TABLE reality_internal.ppf_draft_reconsideration_allowances_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.ppf_draft_reconsideration_allowances_v1 FROM PUBLIC,anon,authenticated,service_role;

-- Only the existing worker, already holding the exact inquiry row and the
-- source/owner checks, invokes this private function. Presence of a review
-- phase or app configuration is never authorization.
CREATE FUNCTION reality_internal.ppf_draft_reconsideration_step_v1(
 p_phase text,p jsonb,
 p_event uuid,p_owner uuid,p_source_ref text,p_source_receipt text,
 p_scope uuid,p_revision text,p_delegated_at timestamptz,
 p_claim uuid,p_snapshot text,p_claim_until timestamptz,p_scope_until timestamptz
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER VOLATILE SET search_path='' AS $step$
DECLARE a reality_internal.ppf_draft_reconsideration_allowances_v1%rowtype;
 stamp timestamptz; lease_end timestamptz; proof text;
BEGIN
 IF p_phase NOT IN ('claim','current','record','finalize','ready') THEN RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.ppf_draft_reconsideration_allowances_v1 WHERE event_id=p_event FOR UPDATE;
 IF p_phase='record' AND (NOT FOUND OR a.consumed_at IS NULL) AND NOT (p?'draft_reconsideration') THEN
  RETURN '{"status":"PPF_ORIGINAL_RECORD_PERMITTED"}'::jsonb;
 END IF;
 IF a.event_id IS NULL OR a.owner_id IS DISTINCT FROM p_owner OR a.source_ref IS DISTINCT FROM p_source_ref
  OR a.source_receipt_sha256 IS DISTINCT FROM p_source_receipt OR a.scope_id IS DISTINCT FROM p_scope
  OR a.scope_revision IS DISTINCT FROM p_revision OR a.grant_activated_at IS DISTINCT FROM p_delegated_at
  OR a.revoked_at IS NOT NULL OR a.finalized_at IS NOT NULL
  OR coalesce(p_snapshot,'') !~ '^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 stamp:=clock_timestamp();
 lease_end:=least(a.expires_at,p_claim_until,p_scope_until);
 IF a.approved_at>stamp OR lease_end<=stamp THEN RETURN NULL; END IF;
 IF p_phase='ready' THEN
  IF coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
   OR (a.consumed_at IS NOT NULL AND (a.claim_id IS DISTINCT FROM p_claim OR
    a.snapshot_sha256 IS DISTINCT FROM p_snapshot OR a.basis_sha256 IS DISTINCT FROM p->>'basis_sha256'))
   THEN RETURN NULL; END IF;
  RETURN jsonb_build_object('status','UNIVERSE_DRAFT_REVIEW_CURRENT','claim_id',p_claim,
   'basis_sha256',p->>'basis_sha256','expires_at',to_char(lease_end AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'));
 END IF;
 IF p_phase='claim' THEN
  IF a.consumed_at IS NOT NULL OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
   OR coalesce(p->>'rejection_sha256','') !~ '^sha256:[a-f0-9]{64}$'
   OR coalesce(p->>'objection_sha256','') !~ '^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
  proof:='sha256:'||encode(sha256(convert_to(jsonb_build_array('ppf-draft-reconsideration-v1',
   p_event,p_owner,p_source_receipt,p_scope,p_revision,p_delegated_at,p_claim,p_snapshot,
   p->>'basis_sha256',p->>'rejection_sha256',p->>'objection_sha256',stamp)::text,'UTF8')),'hex');
  UPDATE reality_internal.ppf_draft_reconsideration_allowances_v1
   SET claim_id=p_claim,snapshot_sha256=p_snapshot,basis_sha256=p->>'basis_sha256',
    draft_sha256=p->>'rejection_sha256',objection_sha256=p->>'objection_sha256',
    reconsideration_receipt_sha256=proof,consumed_at=stamp WHERE event_id=p_event
   RETURNING * INTO a;
 ELSE
  IF a.consumed_at IS NULL OR a.claim_id IS DISTINCT FROM p_claim OR a.snapshot_sha256 IS DISTINCT FROM p_snapshot
    OR a.basis_sha256 IS DISTINCT FROM p->>'basis_sha256' THEN RETURN NULL; END IF;
  IF p_phase='current' THEN
   IF a.draft_sha256 IS DISTINCT FROM p->>'rejection_sha256'
    OR a.objection_sha256 IS DISTINCT FROM p->>'objection_sha256'
    OR a.reconsideration_receipt_sha256 IS DISTINCT FROM p->>'reconsideration_receipt_sha256' THEN RETURN NULL; END IF;
  ELSE
   IF p->'draft_reconsideration' IS DISTINCT FROM jsonb_build_object(
      'receipt_sha256',a.reconsideration_receipt_sha256,'draft_sha256',a.draft_sha256,'objection_sha256',a.objection_sha256)
    OR coalesce(p->>'decision_sha256','') !~ '^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
   IF p_phase='finalize' THEN
    UPDATE reality_internal.ppf_draft_reconsideration_allowances_v1 SET
      finalized_decision_sha256=p->>'decision_sha256',finalized_at=stamp WHERE event_id=p_event;
   END IF;
  END IF;
 END IF;
 RETURN jsonb_build_object('status',CASE p_phase WHEN 'claim' THEN 'UNIVERSE_RECONSIDERATION_CLAIMED'
   WHEN 'current' THEN 'UNIVERSE_RECONSIDERATION_CURRENT' ELSE 'PPF_REVISED_RECORD_PERMITTED' END,
  'claim_id',a.claim_id,'basis_sha256',a.basis_sha256,'rejection_sha256',a.draft_sha256,
  'objection_sha256',a.objection_sha256,'reconsideration_receipt_sha256',a.reconsideration_receipt_sha256,
  'model_inquiry_authorized',p_phase IN ('claim','current'),
  'expires_at',to_char(lease_end AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'));
END $step$;
REVOKE ALL ON FUNCTION reality_internal.ppf_draft_reconsideration_step_v1(text,jsonb,uuid,uuid,text,text,uuid,text,timestamptz,uuid,text,timestamptz,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;

-- Upgrade exactly the installed routine fingerprints. No old text is removed
-- other than constant exact replacements; catalog mismatch rolls back all.
DO $patch$
DECLARE s text; oid_ oid;
BEGIN
 oid_:='reality_internal.external_universe_inquiry_v1(text,jsonb)'::regprocedure;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=oid_) IS DISTINCT FROM '0331db6a157b37f08ba3db35273a1f7d'
 THEN RAISE EXCEPTION 'PPF_DRAFT_REVIEW_EXPECTED_INQUIRY_BODY'; END IF;
 s:=pg_get_functiondef(oid_);
 s:=replace(s,'common jsonb; snapshot jsonb;', 'common jsonb; draft_review jsonb; draft_delegation_expires timestamptz; snapshot jsonb;');
 s:=replace(s,'INTO remaining FROM reality_internal.owner_routine_delegations_v1 g',
  ',g.expires_at INTO remaining,draft_delegation_expires FROM reality_internal.owner_routine_delegations_v1 g');
 s:=replace(s,'''fresh_access'',''fresh_commit'') OR jsonb_typeof', '''fresh_access'',''fresh_commit'',''reconsider_claim'',''reconsider_current'',''reconsider_ready'') OR jsonb_typeof');
 s:=replace(s,$old$ IF p_phase IN ('fresh_reserve','fresh_current','fresh_access','fresh_commit') THEN$old$,$new$
 IF p_phase IN ('reconsider_claim','reconsider_current','reconsider_ready') THEN
  IF anchor.source_provider<>'github-work' OR review.snapshot_sha256 IS DISTINCT FROM fingerprint THEN RETURN NULL; END IF;
  draft_review:=reality_internal.ppf_draft_reconsideration_step_v1(
   substring(p_phase from 12),p,id,anchor.owner_id,anchor.source_ref,anchor.evidence_receipt_sha256,
   w.scope_id,w.scope_revision,w.grant_activated_at,review.claim_id,fingerprint,review.claim_until,least(w.expires_at,draft_delegation_expires));
  IF draft_review IS NULL THEN RETURN NULL; END IF;
  RETURN common||draft_review;
 END IF;
 IF p_phase IN ('fresh_reserve','fresh_current','fresh_access','fresh_commit') THEN$new$);
 s:=replace(s,$old$ decision:=decision_text::jsonb;
 IF jsonb_typeof(decision)$old$,$new$ draft_review:=reality_internal.ppf_draft_reconsideration_step_v1(
  'record',p,id,anchor.owner_id,anchor.source_ref,anchor.evidence_receipt_sha256,
  w.scope_id,w.scope_revision,w.grant_activated_at,review.claim_id,fingerprint,review.claim_until,least(w.expires_at,draft_delegation_expires));
 IF draft_review IS NULL THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision)$new$);
 s:=replace(s,$old$ UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common,$old$,$new$
 IF draft_review->>'status'='PPF_REVISED_RECORD_PERMITTED' THEN
  draft_review:=reality_internal.ppf_draft_reconsideration_step_v1(
   'finalize',p,id,anchor.owner_id,anchor.source_ref,anchor.evidence_receipt_sha256,
   w.scope_id,w.scope_revision,w.grant_activated_at,review.claim_id,fingerprint,review.claim_until,least(w.expires_at,draft_delegation_expires));
  IF draft_review IS NULL THEN RAISE EXCEPTION 'PPF_RECONSIDERATION_AUTHORITY_CHANGED_DURING_RECORD'; END IF;
  common:=common||jsonb_build_object('reconsideration_receipt_sha256',draft_review->>'reconsideration_receipt_sha256');
 END IF;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common,$new$);
 IF s NOT LIKE '%reconsider_current%' OR s NOT LIKE '%PPF_RECONSIDERATION_AUTHORITY_CHANGED_DURING_RECORD%' OR s NOT LIKE '%draft_review jsonb;%'
 THEN RAISE EXCEPTION 'PPF_DRAFT_REVIEW_INQUIRY_PATCH_NOT_APPLIED'; END IF;
 EXECUTE s;

 oid_:='public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb)'::regprocedure;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=oid_) IS DISTINCT FROM 'db194ef5d274b9b8e36b93e9e006a96a'
 THEN RAISE EXCEPTION 'PPF_DRAFT_REVIEW_EXPECTED_BROKER_BODY'; END IF;
 s:=replace(pg_get_functiondef(oid_),'''recheck_check_ready'',''standing_recover'')','''recheck_check_ready'',''standing_recover'',''reconsider_claim'',''reconsider_current'',''reconsider_ready'')');
 s:=replace(s,$old$ RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');$old$,$new$
 IF p_phase IN ('reconsider_claim','reconsider_current','reconsider_ready') AND
   (p_payload->>'source_ref' IS DISTINCT FROM 'provider:github-work:maloney2323/Reality'
    OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION') THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');$new$);
 IF s NOT LIKE '%provider:github-work:maloney2323/Reality%' OR s NOT LIKE '%''standing_recover'',''reconsider_claim'',''reconsider_current'',''reconsider_ready''%'
 THEN RAISE EXCEPTION 'PPF_DRAFT_REVIEW_BROKER_PATCH_NOT_APPLIED'; END IF;
 EXECUTE s;

 oid_:='public.reality_isolate_github_evidence_intake_v1(text,uuid,uuid,text,text,jsonb)'::regprocedure;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=oid_) IS DISTINCT FROM '745285f8985c41c0ab8c4ab2326c427c'
 THEN RAISE EXCEPTION 'PPF_DRAFT_REVIEW_EXPECTED_GITHUB_BODY'; END IF;
 s:=replace(pg_get_functiondef(oid_),'''claim'',''read'',''record'')','''claim'',''read'',''record'',''reconsider_claim'',''reconsider_current'',''reconsider_ready'')');
 IF s NOT LIKE '%p_phase IN (''claim'',''read'',''record'',''reconsider_claim'',''reconsider_current'',''reconsider_ready'')%'
 THEN RAISE EXCEPTION 'PPF_DRAFT_REVIEW_GITHUB_PATCH_NOT_APPLIED'; END IF;
 EXECUTE s;
END $patch$;
COMMIT;
