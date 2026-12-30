// Trusted signed-in owner readback of independently settled native/pr original
// receipts and their separately sourced economic observations. Never a mutation.
import {projectRealityShiftFinalValueReceipts}
 from './reality-shift-final-value-evidence-v1.js';
const UUID=/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i;
export async function readOwnerShiftFinalValueReceipts({
 session,db,env=process.env,fetchImpl=fetch}={}){
 if(env.VERCEL_ENV!=='preview'||!UUID.test(session?.user_id||'')||
  !db?.strictSecrets||!db.secretKey||
  db.url!==session.config?.url||
  db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF)
  throw Error('SHIFT_FINAL_VALUE_OWNER_PREVIEW_SCOPE_UNVERIFIED');
 const response=await fetchImpl(db.url+
  '/rest/v1/rpc/reality_read_owner_shift_final_value_receipts_v1',{
  method:'POST',cache:'no-store',redirect:'error',
  headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,
   'content-type':'application/json',accept:'application/json'},
  body:JSON.stringify({p_owner_id:session.user_id}),
  signal:AbortSignal.timeout(13000)
 });
 if(!response?.ok)throw Error('SHIFT_FINAL_VALUE_PROVIDER_READ_UNAVAILABLE');
 const raw=await response.json();
 return projectRealityShiftFinalValueReceipts(raw);
}

const DIGEST=/^sha256:[a-f0-9]{64}$/;
const FINAL_REF=/^supabase:(?:riley_native_independent_final_receipts_v1|riley_pr_review_originals_v1):[a-f0-9-]{36}$/i;
const SOURCE=/^https:\/\/github\.com\/maloney2323\/Reality\/(?:issues|pull)\/[1-9]\d*$/;

// A short general-conversation summary of already-admitted final receipts.
// Do not send line items, customer identifiers or source-reported amounts.
export function projectOwnerEconomicEvidenceForChat(read){
 if(read?.status!=='OWNER_FINAL_RECEIPTS_WITH_ECONOMIC_ACCOUNTABILITY'||
  read.owner_scope_verified!==true||read.read_only!==true||read.new_work_authorized!==false||
  read.financial_roi_verified!==false||read.verified_net_savings_usd!==null||
  !Array.isArray(read.receipts)||read.receipts.length>12||read.independent_originals!==read.receipts.length)return [];
 return read.receipts.slice(0,2).flatMap(row=>{
  if(row.independent_verification!==true||row.final_outcome!=='SUCCEEDED'||
    row.verified_financial_roi!==false||row.verified_net_savings_usd!==null||row.verified_roi_percent!==null||
    !DIGEST.test(row.final_receipt_sha256??'')||!FINAL_REF.test(row.final_receipt_ref??'')||
    !SOURCE.test(row.source_ref??'')||!Number.isFinite(Date.parse(row.settled_at??'')))return [];
  const recorded=(row.economic_observations?.length??0)>0||row.model_output_tokens_recorded!=null;
  return [Object.freeze({
   entry_id:'owner:value-evidence:'+row.final_receipt_sha256,
   event_kind:'owner_scoped_original_job_economic_evidence',
   source_kind:'SERVICE_VERIFIED_OWNER_SCOPED_FINAL_VALUE_RECEIPT',
   source_ref:row.final_receipt_ref,assertion_time:row.settled_at,
   source_work_ref:row.source_ref,receipt_sha256:row.final_receipt_sha256,
   epistemic_status:'INDEPENDENT_ORIGINAL_JOB_SETTLEMENT_VERIFIED',
   independently_verified_completion:true,
   partial_source_measurements_recorded:recorded,
   verified_cash_savings_usd:null,verified_human_hours_saved:null,verified_roi_percent:null,
   financial_roi_verified:false,production_changed:false,execution_authorized:false,installation_authorized:false,
   summary:'Independent settlement verifies this original work outcome. '+(recorded?
    'Partial economic inputs exist, but their presence does not establish verified cost, cash savings, labor savings or return on investment.':
    'Comparable financial inputs are not independently available; cost, savings and return on investment remain unknown.')
  })];
 });
}
