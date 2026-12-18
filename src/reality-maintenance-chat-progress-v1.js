// Read-only projection of the existing maintenance warrant, worker receipts
// and owner incident ledger. Neither a user turn nor a model can author it.
const UUID=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;
const date=x=>typeof x==='string'&&Number.isFinite(Date.parse(x));
const bound=(a,owner)=>a?.owner_id===owner&&a.read_only===true&&a.production_changed===false;
const step=(label,detail)=>({label,detail});
const openPhases=new Set(['DETECTED','INVESTIGATION_CLAIMED','INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF','BLOCKED_NEEDS_EVIDENCE']);
const openStatuses=new Set(['QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK']);
export function projectMaintenanceChatProgress({owner,maintenance,health,incidents}={}){
 if(!UUID.test(owner||'')||!bound(maintenance,owner)||
    maintenance.status!=='OWNER_VERIFIED_INTERNAL_MAINTENANCE_READ_ONLY'||
    maintenance.shift_started_by_read!==false||maintenance.owner_authority_granted_by_read!==false)
  throw Error('MAINTENANCE_CHAT_WARRANT_READ_UNVERIFIED');
 const warrant=maintenance.active_maintenance_warrant;
 if(warrant===null)return null;
 if(warrant?.status!=='VERIFIED_ACTIVE_OWNER_MAINTENANCE_WARRANT_SCOPE'||
    warrant.mode!=='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'||
    warrant.state!=='ACTIVE'||!UUID.test(warrant.shift_id||''))
  throw Error('MAINTENANCE_CHAT_WARRANT_SCOPE_UNVERIFIED');
 const current=bound(health,owner)&&health.status==='SIGNED_OWNER_SHIFT_HANDOFF_HEALTH_READ_ONLY'&&
  health.shift_id===warrant.shift_id&&openStatuses.has(health.shift_status)&&
  health.installation_authorized===false&&health.new_shift_started===false;
 const verifiedIncidents=bound(incidents,owner)&&
  incidents.status==='OWNER_SHIFT_CONTINUITY_INCIDENTS_READ_ONLY'&&
  incidents.owner_scope_verified===true&&incidents.execution_authorized===false&&
  incidents.installation_authorized===false&&Array.isArray(incidents.items)&&
  incidents.count===incidents.items.length&&incidents.count<=8;
 const blocker=verifiedIncidents?incidents.items.filter(item=>
  item.shift_id===warrant.shift_id&&UUID.test(item.incident_id||'')&&
  openPhases.has(item.phase)&&date(item.last_observed_at)&&item.repair_executed===false&&
  item.installation_authorized===false&&item.production_changed===false&&
  typeof item.error_summary==='string'&&item.error_summary.length>0&&item.error_summary.length<=280
 ).sort((a,b)=>Date.parse(b.last_observed_at)-Date.parse(a.last_observed_at))[0]:null;
 const reviewed=current&&date(health.last_worker_completed_at)&&
  health.worker_safe_result==='INDEPENDENT_INVESTIGATION_REVIEW_RECORDED_ORIGINAL_OPEN';
 const steps=[step('Shift authorized','Your existing maintenance shift is still open. You do not need to approve the shift again.')];
 let recoveryDecision=current&&verifiedIncidents?'CHECK_EXACT_RECOVERY_DECISION':'RECOVERY_EVIDENCE_UNAVAILABLE';
 if(reviewed)steps.push(step('Last verified progress','The worker recorded an independent review of the investigation. The original job was still open at that step.'));
 else if(current&&date(health.last_worker_completed_at))
  steps.push(step('Last verified progress','A worker step finished. That receipt does not confirm the original job is done.'));
 else steps.push(step('Last verified progress','I cannot verify the last completed worker step from this read.'));
 if(blocker){
  const handoffStalled=blocker.kind==='ELIGIBLE_WORK_NO_DISPATCH';
  const missingReceipt=handoffStalled&&blocker.activation_outcome_posture==='CLAIMED_EFFECT_UNVERIFIED';
  if(missingReceipt)recoveryDecision='RECONCILE_PREVIOUS_REQUEST_FIRST';
  else if(handoffStalled)recoveryDecision='RECOVERY_EVIDENCE_UNAVAILABLE';
  const why=missingReceipt?
   'A continuation request was claimed, but its final receipt is missing. I cannot tell whether that request ran.':
   handoffStalled?'A handoff stalled. The available records do not establish whether a request was claimed or ran.':
   blocker.error_summary;
  steps.push(step('Where I stopped',why));
  const facing=blocker.phase==='DETECTED'?
   (blocker.investigation_attempts===0&&blocker.investigation_receipt_sha256===null?
    'I detected this blocker. No investigation has picked it up in the records I can verify.':
    'I detected this blocker, but I cannot verify an investigation is underway.'):
   blocker.phase==='INVESTIGATION_CLAIMED'?
   'An investigation was claimed. I do not have a verified result yet.':
   blocker.phase==='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'?
   'An investigation is recorded, but its findings still need an independent check.':
   'The investigation is waiting on evidence. I have no verified correction yet.';
  steps.push(step('What I’m doing about it',facing));
  steps.push(step('Next step',missingReceipt?
   'Verify what that exact request did before trying again on the same shift. Don’t start another shift or resend the request.':
   handoffStalled?'Check the exact handoff evidence before advancing. Don’t restart the shift or resend the request.':
   'Check the original evidence before advancing this same shift. Don’t restart it.'));
 }else{
  steps.push(step('Where I am now',current&&health.shift_status==='AWAITING_EXACT_ORIGINAL_WORK'?
   'The shift is waiting for its next job to be verified. I cannot confirm the exact blocker from this read.':
   'I cannot confirm a current blocker or a completed recovery from the available records.'));
 }
 return {status:'OWNER_MAINTENANCE_CHAT_PROGRESS_VERIFIED',owner_id:owner,owner_scope_verified:true,
  shift_id:warrant.shift_id,incident_id:blocker?.incident_id??null,recovery_decision:recoveryDecision,
  observed_at:blocker?.last_observed_at??(current&&date(health.checked_at)?health.checked_at:null),
  read_only:true,shift_started:false,installation_authorized:false,production_changed:false,steps};
}
export async function readMaintenanceChatProgress({session,db,call}){
 const owner=session?.user_id;
 if(!UUID.test(owner||'')||db?.strictSecrets!==true||db.url!==session.config?.url||
    db.project!==process.env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF)
  throw Error('MAINTENANCE_CHAT_OWNER_DATABASE_UNVERIFIED');
 const query=name=>call(db,name,{p_owner_id:owner},{timeoutMs:6500});
 const [maintenance,health,incidents]=await Promise.all([
  query('reality_read_owner_internal_maintenance_v1'),
  query('reality_read_owner_shift_handoff_health_v1').catch(()=>null),
  query('reality_read_owner_shift_continuity_incidents_v1').catch(()=>null)
 ]);
 return projectMaintenanceChatProgress({owner,maintenance,health,incidents});
}
