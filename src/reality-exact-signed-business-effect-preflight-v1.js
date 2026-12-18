import {shiftRpc} from './reality-governed-shift-boundary-v1.js';

export const EXACT_BUSINESS_EFFECT_PREFLIGHT='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH';
const uuid=/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const hold='EXACT_APPROVED_BUSINESS_EFFECT_REGISTERED_HANDLER_REQUIRED';
const blocked=()=>Object.freeze({status:'EXACT_BUSINESS_EFFECT_HANDOFF_UNVERIFIED',
 read_only:true,effect_reserved:false,execution_authorized:false,original_job_completed:false,
 installation_authorized:false,production_changed:false,new_shift_started:false});

export async function readExactSignedBusinessEffectPreflight({
 db,delivery,claim,workerRunId,workerLeaseId,call=shiftRpc
}={}){
 if(delivery?.kind!=='RESUME'||!['owner_id','shift_id','event_id','nonce'].every(k=>uuid.test(delivery[k]??''))||
    delivery.event_id===delivery.shift_id||!uuid.test(workerRunId??'')||!uuid.test(workerLeaseId??'')||
    !sha.test(delivery.plan_fingerprint??'')||!(/^[a-f0-9]{40}$/).test(delivery.release_sha??'')||
    claim?.status!=='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'||claim.event_id!==delivery.event_id||
    claim.shift_id!==delivery.shift_id||claim.worker_run_id!==workerRunId||
    claim.execution_authorized!==false||claim.original_job_completed!==false||claim.production_changed!==false||
    claim.parent_continuation_stage!=null||claim.ledger_return_only===true)return blocked();
 const r=await call(db,'reality_read_exact_signed_business_effect_preflight_v1',{
   p_owner_id:delivery.owner_id,p_shift_id:delivery.shift_id,p_event_id:delivery.event_id,
   p_nonce:delivery.nonce,p_release_sha:delivery.release_sha,p_plan_fingerprint:delivery.plan_fingerprint,
   p_worker_run_id:workerRunId,p_lease_id:workerLeaseId
 },{timeoutMs:8000});
 if(r?.status!==hold||r.owner_id!==delivery.owner_id||r.shift_id!==delivery.shift_id||
    r.event_id!==delivery.event_id||r.worker_run_id!==workerRunId||r.release_sha!==delivery.release_sha||
    !uuid.test(r.packet_id??'')||!(/^work:[a-f0-9]{32}$/).test(r.original_work_id??'')||
    !sha.test(r.approval_receipt_sha256??'')||r.owner_exact_one_use_approval_verified!==true||
    r.read_only!==true||r.handler_installed_and_verified_by_read!==false||
    r.execution_authorized_by_read!==false||r.effect_reserved!==false||
    r.original_job_completed!==false||r.production_changed!==false)return blocked();
 return Object.freeze({...blocked(),status:hold,event_id:r.event_id,packet_id:r.packet_id,
  original_work_id:r.original_work_id,approval_receipt_sha256:r.approval_receipt_sha256});
}
