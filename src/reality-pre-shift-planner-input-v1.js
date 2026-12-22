// Only independently qualified native ACT records feed the automatic backlog
// planner. No provider list fetch is needed when this boundary holds.
export function classifyPreShiftPlannerSources(readback,ownerId){
 const source=/^https:\/\/github\.com\/maloney2323\/Reality\/issues\/[1-9]\d*$/;
 const hash=/^sha256:[a-f0-9]{64}$/;
 if(readback?.status!=='OWNER_PRE_SHIFT_QUALIFIED_ACTS_READ_ONLY'||readback.owner_id!==ownerId||
    readback.read_only!==true||readback.execution_authorized!==false||readback.installation_authorized!==false||
    !Array.isArray(readback.items)||readback.items.length>20)return null;
 const chosen=new Map();
 for(const item of readback.items){
  if(!source.test(item?.source_ref??'')||!hash.test(item?.qualification_receipt_sha256??'')||
     item.execution_authorized!==false||chosen.has(item.source_ref))return null;
  chosen.set(item.source_ref,item.qualification_receipt_sha256);
 }
 return chosen;
}
