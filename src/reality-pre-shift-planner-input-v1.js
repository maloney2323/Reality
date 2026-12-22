import {createHash} from 'node:crypto';
// Only independently qualified native ACT records feed the automatic backlog
// planner. No provider list fetch is needed when this boundary holds.
export function classifyPreShiftPlannerSources(readback,ownerId){
 const source=/^https:\/\/github\.com\/maloney2323\/Reality\/issues\/[1-9]\d*$/;
 const hash=/^sha256:[a-f0-9]{64}$/;
 if(typeof ownerId!=='string'||!(/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i).test(ownerId)||
    readback?.status!=='OWNER_PRE_SHIFT_QUALIFIED_ACTS_READ_ONLY'||readback.owner_id!==ownerId||
    readback.read_only!==true||readback.execution_authorized!==false||readback.installation_authorized!==false||
    !Array.isArray(readback.items)||readback.items.length>20)return null;
 const chosen=new Map();
 for(const item of readback.items){
  if(typeof item?.source_ref!=='string'||typeof item.qualification_receipt_sha256!=='string'||!source.test(item?.source_ref??'')||!hash.test(item?.qualification_receipt_sha256??'')||
     item.execution_authorized!==false||chosen.has(item.source_ref))return null;
  chosen.set(item.source_ref,item.qualification_receipt_sha256);
 }
 return chosen;
}

// The catalogue and prior-original reads are asynchronous. Re-read the selected
// ACTs after those reads. This snapshot cannot substitute for the start transaction.
export async function bindCurrentPlannerReceipts({ownerId,acts,combined,fingerprint,readCurrent}){
 if(!(acts instanceof Map)||!Array.isArray(combined?.tasks)||!combined.tasks.length||
    combined.tasks.length>4||combined.task_count!==combined.tasks.length||
    combined.plan_fingerprint!==fingerprint||combined.execution_started!==false||
    combined.installation_authorized!==false||typeof fingerprint!=='string'||
    !/^sha256:[a-f0-9]{64}$/.test(fingerprint))return null;
 const current=classifyPreShiftPlannerSources(await readCurrent(),ownerId);
 if(!current)return null;
 const seen=new Set(),receipts=[];
 for(const task of combined.tasks){
  const ref=task?.source_ref,hash=current.get(ref);
  if(!hash||acts.get(ref)!==hash||seen.has(ref)||seen.has(hash))return null;
  seen.add(ref);seen.add(hash);
  receipts.push(Object.freeze({source_ref:ref,receipt_sha256:hash}));
 }
 const basis=JSON.stringify(['pre-shift-review-v1',ownerId,fingerprint,receipts]);
 return Object.freeze({qualification_receipts:Object.freeze(receipts),
  qualification_basis_sha256:'sha256:'+createHash('sha256').update(basis).digest('hex')});
}
