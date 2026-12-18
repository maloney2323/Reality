// Treat a completed worker pulse as an independently persisted checkpoint.
// A later presentation/serialization error must not erase this checkpoint.
// This does not verify original work, install an upgrade, or create authority.
const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
export function isDurablyCompletedShiftWorkerPulse(pulse,expectedShiftId){
 return UUID.test(expectedShiftId||'')&&
  pulse?.status==='SHIFT_WORKER_PULSE_DURABLY_RECORDED'&&
  pulse.shift_id===expectedShiftId&&
  pulse.worker_status==='WAKE_COMPLETED'&&
  pulse.job_started_by_pulse===false&&
  pulse.original_job_completed===false&&
  pulse.installation_authorized===false&&
  pulse.production_changed===false;
}

export function mayAcknowledgeCompletedShiftWake(pulse,shiftId,workerAttested,leaseReleased){
 return isDurablyCompletedShiftWorkerPulse(pulse,shiftId)&&workerAttested===true&&leaseReleased===true;
}

// The closeout reader can consider only the signed settlement's exact shift
// after the completing worker attested and released its lease. A transport
// failure or a mismatched report cannot become completion evidence.
export async function readExactCompletedShiftCloseout({
 enabled,safeResult,pulse,ownerId,shiftId,workerRunId,workerAttested,leaseReleased,read
}={}){
 if(enabled!==true||safeResult!=='PROVIDER_ORIGINAL_SETTLEMENT_COMMITTED_AWAITING_INDEPENDENT_READBACK'||
  !UUID.test(ownerId||'')||!UUID.test(workerRunId||'')||
  !mayAcknowledgeCompletedShiftWake(pulse,shiftId,workerAttested,leaseReleased)||typeof read!=='function')return null;
 try{
  const c=await read({p_owner_id:ownerId,p_shift_id:shiftId,p_worker_run_id:workerRunId});
  if(c?.shift_id!==shiftId||
   !['COMPLETION_WAITING_FOR_SOURCE_VALIDATION','COMPLETION_WAITING_FOR_FINAL_JOB_RECEIPTS','EMPLOYEE_SHIFT_EVIDENCE_REPORT'].includes(c.status)||
   (c.status==='EMPLOYEE_SHIFT_EVIDENCE_REPORT'&&(c.completion_bound!==true||
    !Number.isSafeInteger(c.authorized_source_job_count)||c.authorized_source_job_count<1||
    c.original_jobs_independently_settled_in_this_shift!==c.authorized_source_job_count||
    c.production_changed!==false||c.fully_unattended_shift_verified!==false)))
   return {status:'EXACT_SHIFT_CLOSEOUT_READBACK_UNVERIFIED'};
  return c;
 }catch{return {status:'EXACT_SHIFT_CLOSEOUT_READBACK_UNAVAILABLE'};}
}
