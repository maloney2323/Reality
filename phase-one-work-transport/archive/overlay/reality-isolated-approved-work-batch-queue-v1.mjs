import {createHash} from 'node:crypto';

const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const deployment=/^dpl_[A-Za-z0-9]{8,96}$/;
const exactSource=/^provider:reality-employee-work:[a-f0-9]{64}$/;
export const APPROVED_WORK_BATCH_WAKE_KIND='APPROVED_EXACT_WORK_BATCH_WAKE';
const topic='reality-universe-external-evidence-v1';
const route=['kind','owner_id','inventory_sha256','deployment_id','approval_receipt_sha256','after_event'];
const notAdmitted=()=>({status:'EXACT_WORK_BATCH_WAKE_NOT_ADMITTED',execution_authorized:false});

export function bindIsolatedApprovedWorkBatchQueue({owner,preview,queue,readNotices,publishOriginal,prepareApprovedArchive}={}){
 if(!uuid.test(owner??'')||!deployment.test(preview??'')||typeof queue?.send!=='function'||
  typeof readNotices!=='function'||typeof publishOriginal!=='function'||
  typeof prepareApprovedArchive!=='function')return null;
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
 const deliverAuthenticated=async (wake,metadata)=>{
  if(metadata?.topicName!==topic||!exact(wake))return notAdmitted();
  // The same current approved wake must first reach native archived evidence
  // and the exact idempotent dispatch receipt. A pending archive is not work.
  const prepared=await prepareApprovedArchive(wake,metadata);
  if(prepared?.status==='ARCHIVE_WAKE_NOT_ADMITTED')return notAdmitted();
  if(!['ARCHIVE_SIGNED_DISPATCH_PREPARED','ARCHIVE_SIGNED_DISPATCH_ALREADY_PREPARED','ARCHIVE_SIGNED_DISPATCH_RECOVERED'].includes(prepared?.status)||
   prepared.execution_authorized!==false||!sha.test(prepared.archive_receipt_sha256??'')||
   !sha.test(prepared.dispatch_receipt_sha256??''))
   throw Error('EXACT_WORK_BATCH_ARCHIVE_DISPATCH_RECEIPT_REQUIRED');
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
 return {enqueueApproved,deliverAuthenticated};
}
