import {shiftRpc} from './reality-governed-shift-boundary-v1.js';
import {generateExactSignedEmployeeTemporalInquiry} from './reality-dynamic-employee-inquiry-worker-v1.js';

const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const invariant=value=>value?.execution_authorized===false&&value.installation_authorized===false&&
 value.external_actions_authorized===false&&value.production_changed===false;
const denied=()=>Object.freeze({status:'EXACT_EMPLOYEE_INQUIRY_DELIVERY_WITHHELD',
 execution_authorized:false,installation_authorized:false,external_actions_authorized:false,production_changed:false});
export async function deliverSignedEmployeeInquiry({
 db,delivery,workerRunId,workerLeaseId,call=shiftRpc,review
}={}){
 if(delivery?.kind!=='EMPLOYEE_INQUIRY'||!UUID.test(workerRunId||'')||!UUID.test(workerLeaseId||'')||
    !['event_id','shift_id','owner_id','nonce'].every(k=>UUID.test(delivery[k]||''))||
    !/^[a-f0-9]{40}$/.test(delivery.release_sha||'')||
    !/^sha256:[a-f0-9]{64}$/.test(delivery.plan_fingerprint||''))return denied();
 const req=Object.freeze({p_owner_id:delivery.owner_id,p_shift_id:delivery.shift_id,
  p_event_id:delivery.event_id,p_nonce:delivery.nonce,p_release_sha:delivery.release_sha,
  p_plan_fingerprint:delivery.plan_fingerprint,p_worker_run_id:workerRunId,p_lease_id:workerLeaseId});
 const rpc=(p_phase,fields={})=>call(db,'reality_deliver_exact_employee_inquiry_v1',{...req,p_phase,...fields},{timeoutMs:9000});
 let claim;
 try{claim=await rpc('claim');}catch{return denied();}
 if(!invariant(claim)||claim.owner_id!==req.p_owner_id||claim.shift_id!==req.p_shift_id||
    claim.event_id!==req.p_event_id||claim.worker_run_id!==req.p_worker_run_id||
    !['EXACT_EMPLOYEE_INQUIRY_LEASED','EXACT_EMPLOYEE_INQUIRY_LEDGER_READBACK'].includes(claim.status))
  return denied();
 return generateExactSignedEmployeeTemporalInquiry({
  scope:claim,claimExact:async()=>claim,
  readExact:input=>rpc('read',{p_claim_id:input.claim_id}),
  recordExact:input=>rpc('record',{p_claim_id:input.claim_id,p_basis_sha256:input.basis_sha256,
   p_decision_text:JSON.stringify(input.decision)}),review
 });
}
