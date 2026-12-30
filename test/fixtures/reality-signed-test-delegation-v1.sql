-- Local disposable database only. Grant scoped to the synthetic original,
-- before the first read. Does not authorize an external test or a repair.
INSERT INTO vault.decrypted_secrets VALUES
 ('reality_final_loop_release_preparation_preview_host_v1','reality-git-fixture-maloney2323-5310s-projects.vercel.app'),
 ('reality_final_loop_release_operator_token_v1',repeat('b',64));
INSERT INTO reality_internal.governed_worker_release_approvals_v1(request_id,owner_id,shift_id,proposal_fingerprint,prepared_at,state)
 VALUES(public.fid(8),public.fid(1),public.fid(2),public.fhash('8'),now()-interval '1 hour','EXPIRED');
WITH consent AS (
 SELECT w.shift_id,jsonb_build_object(
 'state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY','grant_id',public.fid(9),
 'owner_id',w.owner_id,'shift_id',w.shift_id,'plan_fingerprint',w.plan_fingerprint,
 'source_ref',p.source_ref,'original_work_id',p.parent_original_work_id,
 'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false,
 'expires_at',now()+interval '1 hour','consent_request_id',public.fid(8),'consent_proposal_fingerprint',public.fhash('8'),
 'source_scope_sha256','sha256:'||encode(sha256(convert_to(w.source_scope::text,'UTF8')),'hex')) AS binding
 FROM reality_internal.governed_employee_completion_warrants_v1 w
 JOIN reality_internal.final_loop_pr_source_plans_v1 p USING(shift_id,owner_id)
)
UPDATE reality_internal.governed_employee_completion_warrants_v1 w
 SET benchmark_activation_delegation_history=jsonb_build_array(binding||jsonb_build_object(
 'grant_receipt_sha256','sha256:'||encode(sha256(convert_to(binding::text,'UTF8')),'hex')))
 FROM consent WHERE w.shift_id=consent.shift_id;
