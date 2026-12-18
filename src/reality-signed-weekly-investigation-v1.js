import {shiftRpc} from './reality-governed-shift-boundary-v1.js';
import {runExactCurrentShiftWeeklyInvestigation} from './reality-active-weekly-source-investigator-v1.js';

const withheld=Object.freeze({status:'SIGNED_WEEKLY_INVESTIGATION_WITHHELD',
 execution_authorized:false,installation_authorized:false,production_changed:false});
const readName='reality_read_exact_shift_weekly_investigation_v1';
const recordName='reality_record_exact_shift_weekly_investigation_v1';

export async function deliverSignedWeeklyInvestigation({db,delivery,workerRunId,workerLeaseId,
 callRpc=shiftRpc,fetchImpl=fetch}={}){
 if(!db||delivery?.kind!=='WEEKLY_SOURCE_INVESTIGATION'||!workerRunId||!workerLeaseId)
  return withheld;
 const envelope={p_owner_id:delivery.owner_id,p_shift_id:delivery.shift_id,
  p_plan_fingerprint:delivery.plan_fingerprint,p_event_id:delivery.event_id,
  p_nonce:delivery.nonce,p_release_sha:delivery.release_sha,
  p_worker_run_id:workerRunId,p_lease_id:workerLeaseId};
 const invoke=(phase,evidence=null)=>callRpc(db,'reality_deliver_exact_weekly_investigation_v1',
  {...envelope,p_phase:phase,p_evidence:evidence});
 const scope=await invoke('claim');
 if(scope?.status!=='SIGNED_WEEKLY_INVESTIGATION_CLAIMED'||scope.event_id!==delivery.event_id||
    scope.worker_run_id!==workerRunId||scope.owner_id!==delivery.owner_id||
    scope.shift_id!==delivery.shift_id||scope.plan_fingerprint!==delivery.plan_fingerprint||
    scope.execution_authorized!==false||scope.installation_authorized!==false||
    scope.production_changed!==false) return withheld;
 const graph={status:'UNIFIED_OWNER_JOB_CONTROL_READY',owner_id:scope.owner_id,shift_id:scope.shift_id,
  plan_fingerprint:scope.plan_fingerprint};
 const intake={...graph,status:'CURRENT_WARRANT_AND_EXISTING_WORK_INVENTORY_RECONCILED_READ_ONLY',
  current_shift_scope_extended:false,original_jobs_created:false,
  installation_authorized:false,production_changed:false,week_source_sha256:scope.snapshot_sha256,
  weekly_sources:[{source_url:scope.source_ref,investigation_employee:scope.employee,
   upstream_qualification_status:scope.qualification_status,source_provider_checked_upstream:true,
   scope_status:'INSIDE_CURRENT_WARRANT_QUALIFICATION_REQUIRED',is_executable_original:false,
   installation_authorized:false}]};
 return await runExactCurrentShiftWeeklyInvestigation({db,graph,intake,
  exactAssignment:{owner_id:scope.owner_id,shift_id:scope.shift_id,
   plan_fingerprint:scope.plan_fingerprint,snapshot_sha256:scope.snapshot_sha256,
   source_ref:scope.source_ref,employee:scope.employee},
  // This worker never contacts an external write endpoint and never
  // takes the assignment from request headers. Before each provider read,
  // the DB rechecks the same lease, warrant and authoritative snapshot.
  fetchImpl:async (...args)=>{
   const allowed=await invoke('read');
   if(allowed?.status!=='CURRENT_SIGNED_WEEKLY_INVESTIGATION_READBACK'||
      allowed.owner_id!==scope.owner_id||allowed.shift_id!==scope.shift_id||
      allowed.snapshot_sha256!==scope.snapshot_sha256||allowed.execution_authorized!==false)
    throw Error('SIGNED_WEEKLY_INVESTIGATION_PROVIDER_READ_WITHHELD');
   return await fetchImpl(...args);
  },
  callRpc:(_db,name,args)=>{
   if(name===readName)return invoke('read');
   if(name===recordName)return invoke('record',{
    issue_number:args.p_issue_number,issue_updated_at:args.p_issue_updated_at,
    issue_body_sha256:args.p_issue_body_sha256,provider_evidence_sha256:args.p_provider_evidence_sha256,
    evidence_run_id:args.p_evidence_run_id,evidence_run_conclusion:args.p_evidence_run_conclusion,
    investigation_status:args.p_investigation_status
   });
   throw Error('SIGNED_WEEKLY_INVESTIGATION_RPC_WITHHELD');
  }
 });
}
