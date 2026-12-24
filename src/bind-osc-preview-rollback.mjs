// Existing release-controller adapters must enforce provider-side expected
// state. This module never switches a shared alias or calls a database writer.
const vercel='prj_5A3b0WG9IuvzyEUBw9tD9v8jcha8';
const database='txqgqqievsttobujcsli';
const git=/^[a-f0-9]{40}$/;
const dpl=/^dpl_[A-Za-z0-9]{8,96}$/;
const hash=/^sha256:[a-f0-9]{64}$/;
const out=status=>Object.freeze({status,execution_authorized:false,production_changed:false});
const same=(a,b,k)=>k.every(x=>a?.[x]===b?.[x]);
const ids=['candidateDeployment','previousDeployment','candidateRevision','previousRevision','artifact','authorization'];
export function bindOscPreviewRollback({readAuthorizedScope,readIndependentState,claimWithdrawalOnce,withdrawCandidate}={}){
 if(![readAuthorizedScope,readIndependentState,claimWithdrawalOnce,withdrawCandidate].every(x=>typeof x==='function'))
   throw Error('OSC_EXISTING_PROVIDER_AND_INDEPENDENT_ROLLBACK_PORTS_REQUIRED');
 return async request=>{
  if(!request||Object.keys(request).length!==ids.length||!ids.every(k=>Object.hasOwn(request,k))||
     ![request.candidateDeployment,request.previousDeployment].every(v=>dpl.test(v??''))||
     ![request.candidateRevision,request.previousRevision].every(v=>git.test(v??''))||
     ![request.artifact,request.authorization].every(v=>hash.test(v??''))||
     request.candidateDeployment===request.previousDeployment||request.candidateRevision===request.previousRevision)
   return out('OSC_EXACT_PREVIEW_ROLLBACK_REQUIRED');
  const pin=Object.freeze({...request});
  const permission=await readAuthorizedScope(pin);
  if(!same(permission,pin,ids)||permission?.status!=='EXACT_PASSIVE_OSC_ROLLBACK_AUTHORIZED'||
      permission.vercelProject!==vercel||permission.databaseProject!==database||
      permission.sharedAliasChangeAllowed!==false||permission.modelSpendAllowed!==false)
   return out('OSC_PREVIEW_ROLLBACK_AUTHORITY_UNVERIFIED');
  const base=r=>r?.independent===true&&r.vercelProject===vercel&&r.databaseProject===database&&
    r.previewOnly===true&&r.sharedAliasChanged===false&&r.baselineProtected===true&&
    r.baselineReady===true&&r.baselineDeployment===pin.previousDeployment&&r.baselineRevision===pin.previousRevision&&
    r.candidateDeployment===pin.candidateDeployment&&r.candidateRevision===pin.candidateRevision&&r.artifact===pin.artifact;
  const before=await readIndependentState(pin);
  if(!base(before)||before.databasePrivilegesWithdrawn!==true||before.candidateTrafficQuiesced!==true)
    return out('OSC_PREVIEW_ROLLBACK_BASELINE_OR_QUIESCENCE_UNVERIFIED');
  if(before.candidateAdmission==='WITHDRAWN')return out('OSC_PREVIEW_ROLLBACK_ALREADY_OBSERVED');
  if(before.candidateAdmission!=='QUIESCED'||!hash.test(before.expectedState??''))
    return out('OSC_PREVIEW_WRITE_PRECONDITION_UNVERIFIED');
  const expected=Object.freeze({...pin,expectedState:before.expectedState});
  let claim;
  try{claim=await claimWithdrawalOnce(expected);}catch{return out('OSC_PREVIEW_ROLLBACK_UNCONFIRMED_READBACK_ONLY');}
  if(claim?.status==='ALREADY_CLAIMED')return out('OSC_PREVIEW_ROLLBACK_UNCONFIRMED_READBACK_ONLY');
  if(claim?.status!=='ROLLBACK_CLAIM_CREATED_ONCE'||!same(claim,expected,[...ids,'expectedState'])||
     !hash.test(claim.receipt??''))return out('OSC_PREVIEW_ROLLBACK_UNCONFIRMED_READBACK_ONLY');
  const current=await readAuthorizedScope(pin);
  if(!same(current,permission,[...ids,'status','sharedAliasChangeAllowed','modelSpendAllowed','vercelProject','databaseProject']))
   return out('OSC_PREVIEW_ROLLBACK_AUTHORITY_UNVERIFIED');
  try{
   await withdrawCandidate(Object.freeze({...expected,claimReceipt:claim.receipt,
     effect:'WITHDRAW_EXACT_IMMUTABLE_PREVIEW_ADMISSION',sharedAliasChangeAllowed:false}));
  }catch{/* A lost write response is readback-only, never a reason to retry */}
  const after=await readIndependentState(pin);
  if(!base(after)||after.databasePrivilegesWithdrawn!==true||after.candidateTrafficQuiesced!==true||
    after.candidateAdmission!=='WITHDRAWN'||!hash.test(after.receipt??''))
   return out('OSC_PREVIEW_ROLLBACK_UNCONFIRMED_READBACK_ONLY');
  return out('OSC_PREVIEW_ROLLBACK_INDEPENDENTLY_OBSERVED');
 };
}
