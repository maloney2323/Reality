import {createHash} from 'node:crypto';

const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const deployment=/^dpl_[A-Za-z0-9]{8,96}$/;
const exactSource=/^provider:reality-employee-work:[a-f0-9]{64}$/;
export const APPROVED_WORK_BATCH_WAKE_KIND='APPROVED_EXACT_WORK_BATCH_WAKE';
const topic='reality-universe-external-evidence-v1';
export const FUNDED_WORK_APPROVAL_OBSERVATION_KIND='FUNDED_EXACT_WORK_APPROVAL_OBSERVATION';
const fundedRoute=['kind','owner_id','inventory_sha256','deployment_id','approval_fingerprint','observe_until'];
const route=['kind','owner_id','inventory_sha256','deployment_id','approval_receipt_sha256','after_event'];
const notAdmitted=()=>({status:'EXACT_WORK_BATCH_WAKE_NOT_ADMITTED',execution_authorized:false});

export function bindIsolatedApprovedWorkBatchQueue({owner,preview,queue,readNotices,publishOriginal,prepareApprovedArchive,funded}={}){
 if(!uuid.test(owner??'')||!deployment.test(preview??'')||typeof queue?.send!=='function'||
  typeof readNotices!=='function'||typeof publishOriginal!=='function'||typeof prepareApprovedArchive!=='function')return null;
 const exact=l=>l&&Object.keys(l).length===route.length&&route.every(k=>Object.hasOwn(l,k))&&
  l.kind===APPROVED_WORK_BATCH_WAKE_KIND&&l.owner_id===owner&&l.deployment_id===preview&&
  sha.test(l.inventory_sha256??'')&&sha.test(l.approval_receipt_sha256??'')&&
  (l.after_event===null||uuid.test(l.after_event??''));
 const send=async wake=>{
  const identity=createHash('sha256').update(JSON.stringify(route.map(k=>wake[k]))).digest('hex');
  const published=await queue.send(topic,wake,{idempotencyKey:'approved-work-batch:'+identity,retentionSeconds:86400});
  if(typeof published?.messageId!=='string'||!published.messageId)throw Error('EXACT_WORK_BATCH_WAKE_NOT_CONFIRMED');
 };
 // Called only after the authenticated owner approval RPC confirms a current
 // exact consent. A user body never supplies these database receipt fields.
 const enqueueApproved=async({owner_id,inventory_sha256,approval_receipt_sha256}={})=>{
  const wake={kind:APPROVED_WORK_BATCH_WAKE_KIND,owner_id,inventory_sha256,deployment_id:preview,
   approval_receipt_sha256,after_event:null};
  if(!exact(wake))return null;
  await send(wake);
  return {status:'EXACT_WORK_BATCH_WAKE_SUBMITTED',execution_authorized:false};
 };
 const fundedSettings=funded&&['resolve','investigate','save'].every(k=>typeof funded[k]==='function')?funded:null;
 const fundedExact=l=>fundedSettings&&l&&Object.keys(l).length===fundedRoute.length&&
  fundedRoute.every(k=>Object.hasOwn(l,k))&&l.kind===FUNDED_WORK_APPROVAL_OBSERVATION_KIND&&l.owner_id===owner&&l.deployment_id===preview&&
  sha.test(l.inventory_sha256??'')&&sha.test(l.approval_fingerprint??'')&&Number.isSafeInteger(l.observe_until);
 const armFunded=async({owner_id,inventory_sha256,approval_fingerprint}={})=>{
  const packet={kind:FUNDED_WORK_APPROVAL_OBSERVATION_KIND,owner_id,inventory_sha256,deployment_id:preview,approval_fingerprint,
   observe_until:Math.floor(Date.now()/1000)+120};
  if(!fundedExact(packet))return null;
  const identity=createHash('sha256').update(JSON.stringify([...fundedRoute.slice(0,-1).map(k=>packet[k]),Math.floor(packet.observe_until/60)])).digest('hex');
  const sent=await queue.send(topic,packet,{idempotencyKey:'funded-work-approval:'+identity,retentionSeconds:300});
  if(typeof sent?.messageId!=='string'||!sent.messageId)return null;
  return {status:'EXACT_FUNDED_WORK_APPROVAL_OBSERVATION_ARMED',execution_authorized:false};
 };
 const deliverAuthenticated=async (wake,metadata)=>{
  if(metadata?.topicName!==topic||!exact(wake))return notAdmitted();
  const scope=fundedSettings&&await fundedSettings.resolve(wake);
  if(fundedSettings&&!scope)return notAdmitted();
  return deliverApproved(wake,metadata,scope);
 };
 const deliverFundedObservation=async(packet,metadata)=>{
  if(metadata?.topicName!==topic||!fundedExact(packet))return notAdmitted();
  const scope=await fundedSettings.resolve(packet);
  if(!scope){
   if(Math.floor(Date.now()/1000)<packet.observe_until)throw Error('FUNDED_WORK_APPROVAL_NOT_COMMITTED');
   return notAdmitted();
  }
  if(!sha.test(scope.approval_receipt_sha256??'')||scope.execution_authorized!==false)return notAdmitted();
  return deliverApproved({kind:APPROVED_WORK_BATCH_WAKE_KIND,owner_id:owner,inventory_sha256:packet.inventory_sha256,
   deployment_id:preview,approval_receipt_sha256:scope.approval_receipt_sha256,after_event:null},metadata,scope);
 };
 const deliverApproved=async (wake,metadata,scope)=>{
  if(metadata?.topicName!==topic||!exact(wake))return notAdmitted();
  const a=await prepareApprovedArchive(wake,metadata);
  if(a?.status==='ARCHIVE_WAKE_NOT_ADMITTED')return notAdmitted();
  if(a?.status==='ARCHIVE_EXACT_SNAPSHOT_HOLD'&&a.execution_authorized===false)
   return {status:'EXACT_WORK_BATCH_HELD_FOR_EVIDENCE_RECONCILIATION',execution_authorized:false};
  if(!['ARCHIVE_SIGNED_DISPATCH_PREPARED','ARCHIVE_SIGNED_DISPATCH_ALREADY_PREPARED','ARCHIVE_SIGNED_DISPATCH_RECOVERED'].includes(a?.status)||
   a.execution_authorized!==false||!sha.test(a.archive_receipt_sha256??'')||!sha.test(a.dispatch_receipt_sha256??''))
   throw Error('EXACT_WORK_BATCH_ARCHIVE_DISPATCH_RECEIPT_REQUIRED');
  if(scope&&wake.after_event===null){
   const result=await fundedSettings.investigate({...wake,trial_id:scope.trial_id});
   if(result?.status!=='COLLECTIVE_INDEX_ADVISORY_UNVERIFIED'||result.execution_authorized!==false||
      result.job_readiness_verified!==false||result.resolved_originals!==0||
      (await fundedSettings.save(wake,result))?.status!=='COLLECTIVE_ADVISORY_DURABLY_SAVED')
    throw Error('FUNDED_WORK_COLLECTIVE_ADVISORY_UNCONFIRMED');
  }
  const list=await readNotices(wake);
  if(!Array.isArray(list)||list.length>8)throw Error('EXACT_WORK_BATCH_NOTICE_PAGE_UNCONFIRMED');
  let last=wake.after_event??'';
  // Validate the whole page before any delivery. The database has already
  // rechecked membership, approval, exact source grant, and transport expiry.
  for(const event of list){
   if(event?.kind!=='EXTERNAL_BUSINESS_OBSERVATION'||Object.keys(event).length!==5||
    event.owner_id!==owner||!exactSource.test(event.source_ref??'')||!uuid.test(event.event_id??'')||
    event.event_id<=last||!sha.test(event.evidence_receipt_sha256??''))
    return notAdmitted();
   last=event.event_id;
  }
  for(const event of list){
   // Native publish and ack recheck the exact source at effect time, including
   // revocation after page read. Neither a queue notice nor approval suffices.
   const r=await publishOriginal(event);
   if(r?.status!=='EXACT_EMPLOYEE_EVENT_PUBLISHED'||r.execution_authorized!==false)
    throw Error('EXACT_WORK_BATCH_MEMBER_PUBLICATION_UNCONFIRMED');
  }
  if(list.length===8)await send({...wake,after_event:last});
  return {status:'EXACT_WORK_BATCH_EVIDENCE_PAGE_DISPATCHED',count:list.length,execution_authorized:false};
 };
 return {enqueueApproved,deliverAuthenticated,...(fundedSettings?{armFunded,deliverFundedObservation}:{})};
}
