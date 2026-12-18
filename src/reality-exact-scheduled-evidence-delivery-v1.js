import {shiftRpc} from './reality-governed-shift-boundary-v1.js';
import {advanceExactQualifiedEmployeeEvidenceJob} from './reality-automatic-qualified-evidence-worker-v1.js';

export const EXACT_SCHEDULED_EVIDENCE='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY';
const withheld=Object.freeze({status:'EXACT_SCHEDULED_EVIDENCE_WITHHELD',
 execution_authorized:false,installation_authorized:false,production_changed:false});
export async function deliverCanonicalExactScheduledEvidence({
 db,delivery,claim,workerRunId,workerLeaseId,env=process.env,call=shiftRpc,readSource,fetchImpl
}={}){
 if(env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!==EXACT_SCHEDULED_EVIDENCE||
   delivery?.kind!=='RESUME'||delivery.event_id===delivery.shift_id||
   claim?.status!=='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'||
   claim.event_id!==delivery.event_id||
   claim.shift_id!==delivery.shift_id||claim.worker_run_id!==workerRunId||
   claim.execution_authorized!==false||claim.original_job_completed!==false||
   claim.production_changed!==false||claim.parent_continuation_stage!=null||
   claim.ledger_return_only===true)return withheld;
 const envelope=Object.freeze({
  p_owner_id:delivery.owner_id,p_shift_id:delivery.shift_id,p_event_id:delivery.event_id,
  p_nonce:delivery.nonce,p_release_sha:delivery.release_sha,p_plan_fingerprint:delivery.plan_fingerprint,
  p_worker_run_id:workerRunId,p_lease_id:workerLeaseId
 });
 const invoke=(phase,extra={})=>call(db,'reality_deliver_exact_scheduled_evidence_v1',
  {...envelope,p_phase:phase,...extra},{timeoutMs:8000,fetchImpl});
 const bound=await invoke('describe');
 if(bound?.status!=='EXACT_SCHEDULED_EVIDENCE_DELIVERY_BOUND'||
   bound.owner_id!==delivery.owner_id||bound.shift_id!==delivery.shift_id||
   bound.event_id!==delivery.event_id||bound.worker_run_id!==workerRunId||
   bound.lease_id!==workerLeaseId||bound.authorized_evidence_only!==true||
   bound.installation_authorized!==false||bound.production_changed!==false||
   bound.original_customer_job_completed!==false)return withheld;
 return advanceExactQualifiedEmployeeEvidenceJob({
  db,env,assignment:bound,workerRunId,leaseId:workerLeaseId,readSource,fetchImpl,
  broker:(phase,scope,proof)=>invoke(phase,{
   p_execution_claim_id:scope.execution_claim_id??null,p_evidence:proof??null})
 });
}
