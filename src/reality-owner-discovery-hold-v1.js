const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const isolate='txqgqqievsttobujcsli';
const repo='provider:github-work:maloney2323/Reality';
export async function readOwnerDiscoveryHolds({session,db,call,now=Date.now}={}){
 const owner=session?.user_id;
 if(!uuid.test(owner??'')||db?.strictSecrets!==true||db.project!==isolate||
    db.url!=='https://'+isolate+'.supabase.co'||!db.secretKey||typeof call!=='function')return null;
 try {
  const result=await call(db,'reality_read_owner_github_discovery_holds_v1',{p_owner_id:owner},{timeoutMs:2000});
  if(result?.owner_id!==owner||!Array.isArray(result.holds)||result.holds.length>5)return null;
  return result.holds.flatMap(h=>{
   if(!['NO_SUPPORTED_FINDING','DRAFT_WITHHELD'].includes(h?.disposition)||
    h.review_status!=='UNCERTAIN'||h.source_ref!==repo||!sha.test(h.evidence_receipt_sha256??'')||
    !Number.isFinite(Date.parse(h.reviewed_at))||Date.parse(h.reviewed_at)>now()||
    h.additional_evidence!=='NO_AUTHORIZED_READ_OPTION'||h.execution_authorized!==false||
    h.independently_verified!==false||h.learning_recorded!==false)return [];
   // Reconstruct the exact safe presentation shape; never forward raw model text.
   return [{disposition:h.disposition,review_status:h.review_status,source_ref:h.source_ref,
    evidence_receipt_sha256:h.evidence_receipt_sha256,reviewed_at:h.reviewed_at,
    additional_evidence:h.additional_evidence,execution_authorized:false,
    independently_verified:false,learning_recorded:false}];
  });
 }catch{return null;}
}
