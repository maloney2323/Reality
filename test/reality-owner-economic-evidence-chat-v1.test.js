import test from 'node:test';
import assert from 'node:assert/strict';
import {readOwnerShiftFinalValueReceipts,projectOwnerEconomicEvidenceForChat}
 from '../src/reality-owner-shift-final-value-readback-v1.js';

test('general Chat reuses signed-in owner receipt projection without forwarding line items or verifying ROI',async()=>{
 const owner='123e4567-e89b-12d3-a456-426614174000';
 const url='https://test-project.supabase.co';
 const digest='sha256:'+'a'.repeat(64);
 const date='2026-12-01T00:00:00Z';
 const raw={status:'OWNER_SHIFT_FINAL_VALUE_RECEIPTS_READ_ONLY',owner_scope_verified:true,
  economic_calculation:'NO_UNSUPPORTED_SAVINGS_INFERRED',installation_authorized:false,
  new_shift_created:false,original_job_replayed:false,production_changed:false,receipts:[{
   status:'INDEPENDENTLY_SETTLED_SOURCE_NATIVE_ORIGINAL',kind:'PR_CODE_REVIEW',
   original_work_id:'work:'+'b'.repeat(32),shift_id:owner,source_ref:'https://github.com/maloney2323/Reality/pull/2',
   source_proof_sha256:digest,final_receipt_sha256:digest,
   final_receipt_ref:'supabase:riley_pr_review_originals_v1:'+owner,
   final_outcome:'SUCCEEDED',settled_at:date,independent_verification:true,production_changed:false,
   provider_proof_ref:'https://github.com/maloney2323/Reality/pull/2#issuecomment-3',
   economic_evidence_scope:'SOURCE_RECORDED_UNVERIFIED_NET_SAVINGS',model_cost_usd_verified:null,
   infrastructure_cost_usd_verified:null,human_baseline_minutes_verified:null,human_supervision_minutes_verified:null,
   verified_net_savings_usd:null,verified_roi_percent:null,installed_commit_sha:null,model_output_tokens_recorded:null,
   model_usage_scope:'PR_REVIEW_USAGE_NOT_RECORDED',economic_observations:[{
    metric_type:'HUMAN_BASELINE_MINUTES',source_class:'OWNER_REPORTED_UNVERIFIED',value:101.25,unit:'MINUTES',
    source_ref:'private-owner-only-raw-line',evidence_sha256:'f'.repeat(64),observed_at:date}]}]};
 const input={session:{user_id:owner,config:{url}},db:{url,project:'test-project',strictSecrets:true,secretKey:'fixture'},
  env:{VERCEL_ENV:'preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'test-project'}};
 const admitted=await readOwnerShiftFinalValueReceipts({...input,fetchImpl:async(endpoint,request)=>{
  assert.equal(endpoint,url+'/rest/v1/rpc/reality_read_owner_shift_final_value_receipts_v1');
  assert.deepEqual(JSON.parse(request.body),{p_owner_id:owner});
  return {ok:true,json:async()=>raw};
 }});
 const [summary]=projectOwnerEconomicEvidenceForChat(admitted);
 assert.equal(summary.receipt_sha256,digest);
 assert.equal(summary.source_ref,raw.receipts[0].final_receipt_ref);
 assert.equal(summary.independently_verified_completion,true);
 assert.equal(summary.partial_source_measurements_recorded,true);
 for(const field of ['verified_cash_savings_usd','verified_human_hours_saved','verified_roi_percent'])assert.equal(summary[field],null);
 assert.equal(summary.execution_authorized,false);
 assert.doesNotMatch(JSON.stringify(summary),/private-owner-only|101\.25|fixture/);
 assert.deepEqual(projectOwnerEconomicEvidenceForChat({...admitted,owner_scope_verified:false}),[]);
 await assert.rejects(readOwnerShiftFinalValueReceipts({...input,session:{config:{url}},
  fetchImpl:()=>assert.fail('Anonymous readback not allowed')}),/SCOPE_UNVERIFIED/);
});
