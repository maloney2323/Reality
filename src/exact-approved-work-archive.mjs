import {createHash} from 'node:crypto';

const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const deployment=/^dpl_[A-Za-z0-9]{8,96}$/;
const active=new Set(['NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED']);
const quiet=new Set(['SOURCE_NO_LONGER_CURRENT','SETTLED_NO_REPLAY']);
const hash=value=>'sha256:'+createHash('sha256').update(value).digest('hex');
const strict=(x,keys)=>x&&typeof x==='object'&&!Array.isArray(x)&&Object.keys(x).length===keys.length&&
 keys.every(k=>Object.hasOwn(x,k));
const isInstant=x=>typeof x==='string'&&/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{6}Z$/.test(x)&&Number.isFinite(Date.parse(x));
const idKeys=['owner_id','inventory_sha256','deployment_id','approval_receipt_sha256'];
const fields=['source_identity','evidence_sha256','source_family','disposition','first_discovered_at','source_observed_at','source_ref','employee','title'];
const pinned=['member_sha256','evidence_sha256','source_family','disposition','first_discovered_at'];
const nonBlank=(x,n)=>typeof x==='string'&&x.trim().length>0&&x.length<=n&&!/[\x00-\x1f\x7f]/.test(x);
const result=(status,count=0)=>({status,staged_count:count,execution_authorized:false,
 provider_fresh_read_authorized:false,model_spend_authorized:false,shift_authorized:false});

const noEffect=x=>x?.execution_authorized===false&&x.provider_fresh_read_authorized===false&&
 x.model_spend_authorized===false&&x.shift_authorized===false;
const exactLocator=x=>strict(x,idKeys)&&uuid.test(x.owner_id??'')&&sha.test(x.inventory_sha256??'')&&
 deployment.test(x.deployment_id??'')&&sha.test(x.approval_receipt_sha256??'');
const agrees=(x,l)=>idKeys.every(k=>x[k]===l[k]);
const matches=(x,p)=>strict(x,fields)&&hash(x.source_identity)===p.member_sha256&&
 nonBlank(x.source_identity,512)&&x.evidence_sha256===p.evidence_sha256&&
 x.source_family===p.source_family&&x.disposition===p.disposition&&x.first_discovered_at===p.first_discovered_at&&
 isInstant(x.source_observed_at)&&nonBlank(x.source_ref,1024)&&nonBlank(x.employee,64)&&nonBlank(x.title,512);

// One exact owner approval covers the private archive metadata transfer.
// The source port must accept only the exact approved archived member set;
// do not implement it by fetching every owner item then filtering in Preview.
// The destination port must verify signed donor provenance and recheck
// consent and exact members in its own write transaction.
export function bindExactApprovedWorkArchive({
 readCurrentArchivePlan,readExactOriginalMetadata,stageExactOriginalMetadata,now=Date.now
}={}){
 if([readCurrentArchivePlan,readExactOriginalMetadata,stageExactOriginalMetadata].some(x=>typeof x!=='function'))return null;
 return async locator=>{
  if(!exactLocator(locator))return result('ARCHIVE_LOCATOR_NOT_ADMITTED');
  const scope=await readCurrentArchivePlan(locator);
  const until=Date.parse(scope?.expires_at);
  if(!noEffect(scope)||scope.status!=='CURRENT_SIGNED_ARCHIVE_PREPARATION'||!agrees(scope,locator)||
   !sha.test(scope.manifest_sha256??'')||!sha.test(scope.source_scope_sha256??'')||!Number.isFinite(until)||
   until<=now()||!Array.isArray(scope.members)||scope.members.length<1||scope.members.length>128)
   return result('ARCHIVE_OWNER_SCOPE_NOT_CURRENT');

  const byMember=new Map();
  for(const x of scope.members){
   if(!strict(x,pinned)||!sha.test(x.member_sha256??'')||!sha.test(x.evidence_sha256??'')||
    !nonBlank(x.source_family,64)||(!active.has(x.disposition)&&!quiet.has(x.disposition))||
    !isInstant(x.first_discovered_at)||byMember.has(x.member_sha256))return result('ARCHIVE_PINNED_MEMBERS_INVALID');
   byMember.set(x.member_sha256,x);
  }
  const originals=[...byMember.values()];
  const workEligible=originals.filter(x=>active.has(x.disposition)).length;
  const pin={...locator,manifest_sha256:scope.manifest_sha256,source_scope_sha256:scope.source_scope_sha256};
  const original=await readExactOriginalMetadata({...pin,members:originals});
  if(!original||!agrees(original,locator)||original.status!=='EXACT_APPROVED_ORIGINAL_ARCHIVE_READ'||
   original.manifest_sha256!==pin.manifest_sha256||original.source_scope_sha256!==pin.source_scope_sha256||
   !sha.test(original.donor_receipt_sha256??'')||typeof original.donor_attestation!=='string'||
   original.donor_attestation.length<16||original.donor_attestation.length>1024||
   !noEffect(original)||!Array.isArray(original.members)||original.members.length!==originals.length||
   until<=now())return result('ARCHIVE_SOURCE_PROOF_NOT_ESTABLISHED');
  const uniq=new Set();
  for(const item of original.members){
   if(!item||typeof item.source_identity!=='string')return result('ARCHIVE_ORIGINAL_METADATA_NOT_EXACT');
   const id=hash(item.source_identity),candidate=byMember.get(id);
   if(!candidate||!matches(item,candidate)||uniq.has(id))
    return result('ARCHIVE_ORIGINAL_METADATA_NOT_EXACT');
   uniq.add(id);
  }
  const staged=await stageExactOriginalMetadata({...pin, donor_receipt_sha256:original.donor_receipt_sha256,
   donor_attestation:original.donor_attestation,members:original.members});
  if(!noEffect(staged)||!agrees(staged,locator)||staged.manifest_sha256!==pin.manifest_sha256||
   staged.donor_receipt_sha256!==original.donor_receipt_sha256||!sha.test(staged.archive_receipt_sha256??'')||
   staged.staged_count!==originals.length||staged.work_eligible_count!==workEligible||
   !['ARCHIVE_EXACT_METADATA_STAGED','ARCHIVE_EXACT_METADATA_ALREADY_STAGED'].includes(staged.status))
   return result('ARCHIVE_NATIVE_STAGE_UNCONFIRMED');
  return {...result(staged.status,staged.staged_count),work_eligible_count:workEligible,
   archive_receipt_sha256:staged.archive_receipt_sha256};
 };
}

const queueTopic='reality-universe-external-evidence-v1';
const wakeKind='APPROVED_EXACT_WORK_BATCH_WAKE';
const stageStates=new Set(['ARCHIVE_PREPARATION_PENDING','ARCHIVE_METADATA_STAGED','ARCHIVE_DISPATCH_PREPARED','ARCHIVE_EXACT_SNAPSHOT_HOLD']);

// First page of the *same* signed batch wake. A missing native owner approval
// produces no source read and no stale dispatch. The durable staging/readback
// port is exclusive to the underlying database receipt, not an in-memory flag.
// The dispatch port atomically rechecks exact archive/authority, then prepares
// the native per-member signed wakes (it must be idempotent by archive receipt).
export function bindExactApprovedWorkArchiveWake({
 owner,preview,readCurrentDispatchState,prepareArchive,prepareSignedDispatch,now=Date.now
}={}){
 if(!uuid.test(owner??'')||!deployment.test(preview??'')||
  [readCurrentDispatchState,prepareArchive,prepareSignedDispatch].some(f=>typeof f!=='function'))return null;
 return async(wake,metadata)=>{
  if(metadata?.topicName!==queueTopic||!strict(wake,['kind',...idKeys,'after_event'])||
   wake.kind!==wakeKind||wake.owner_id!==owner||wake.deployment_id!==preview||
   !(wake.after_event===null||uuid.test(wake.after_event??'')))
   return result('ARCHIVE_WAKE_NOT_ADMITTED');
  const locator=Object.fromEntries(idKeys.map(k=>[k,wake[k]]));
  if(!exactLocator(locator))return result('ARCHIVE_WAKE_NOT_ADMITTED');
  const current=x=>noEffect(x)&&agrees(x,locator)&&stageStates.has(x.status)&&
   sha.test(x.manifest_sha256??'')&&Number.isFinite(Date.parse(x.expires_at))&&Date.parse(x.expires_at)>now();
  let x=await readCurrentDispatchState(locator);
  if(!current(x))return result('ARCHIVE_WAKE_NOT_ADMITTED');
  const manifest=x.manifest_sha256;
  if(x.status==='ARCHIVE_EXACT_SNAPSHOT_HOLD')return result('ARCHIVE_EXACT_SNAPSHOT_HOLD');
  if(x.status==='ARCHIVE_PREPARATION_PENDING'){
   // Pagination never has authority to open a first archive transfer.
   if(wake.after_event!==null)return result('ARCHIVE_WAKE_NOT_ADMITTED');
   const prep=await prepareArchive(locator);
   if(prep?.status==='ARCHIVE_EXACT_SNAPSHOT_HOLD'){
    x=await readCurrentDispatchState(locator);
    if(!current(x)||x.manifest_sha256!==manifest||x.status!=='ARCHIVE_EXACT_SNAPSHOT_HOLD')
     throw Error('EXACT_ARCHIVE_HOLD_NOT_DURABLE');
    return result('ARCHIVE_EXACT_SNAPSHOT_HOLD');
   }
   if(!noEffect(prep)||!['ARCHIVE_EXACT_METADATA_STAGED','ARCHIVE_EXACT_METADATA_ALREADY_STAGED'].includes(prep.status)||
    !sha.test(prep.archive_receipt_sha256??''))throw Error('EXACT_ARCHIVE_PREPARATION_RETRY_REQUIRED');
   x=await readCurrentDispatchState(locator);
   if(!current(x))return result('ARCHIVE_WAKE_NOT_ADMITTED');
   if(x.manifest_sha256!==manifest||x.archive_receipt_sha256!==prep.archive_receipt_sha256||
    x.status==='ARCHIVE_PREPARATION_PENDING')
    throw Error('EXACT_ARCHIVE_NATIVE_PREPARATION_NOT_CONFIRMED');
  }
  if(!sha.test(x.archive_receipt_sha256??''))throw Error('EXACT_ARCHIVE_NATIVE_PREPARATION_NOT_CONFIRMED');
  const pending={...locator,archive_receipt_sha256:x.archive_receipt_sha256,manifest_sha256:manifest};
  if(x.status==='ARCHIVE_DISPATCH_PREPARED'){
   if(!sha.test(x.dispatch_receipt_sha256??''))throw Error('EXACT_ARCHIVE_NATIVE_DISPATCH_NOT_CONFIRMED');
   return {...result('ARCHIVE_SIGNED_DISPATCH_RECOVERED'),archive_receipt_sha256:x.archive_receipt_sha256,
    dispatch_receipt_sha256:x.dispatch_receipt_sha256};
  }
  if(wake.after_event!==null)return result('ARCHIVE_WAKE_NOT_ADMITTED');
  const d=await prepareSignedDispatch(pending);
  if(!noEffect(d)||!agrees(d,locator)||d.archive_receipt_sha256!==x.archive_receipt_sha256||
   d.manifest_sha256!==manifest||!sha.test(d.dispatch_receipt_sha256??'')||
   !['ARCHIVE_SIGNED_DISPATCH_PREPARED','ARCHIVE_SIGNED_DISPATCH_ALREADY_PREPARED'].includes(d.status))
   throw Error('EXACT_ARCHIVE_NATIVE_DISPATCH_NOT_CONFIRMED');
  return {...result(d.status),archive_receipt_sha256:x.archive_receipt_sha256,
   dispatch_receipt_sha256:d.dispatch_receipt_sha256};
 };
}
