const sha=/^sha256:[0-9a-f]{64}$/;
export function readWorkCapCents(raw){
 if(typeof raw!=='string'||!/^(?:0|[1-9]\d{0,2})(?:\.\d{1,2})?$/.test(raw))return null;
 const [d,c='']=raw.split('.');
 const cents=Number(d)*100+Number(c.padEnd(2,'0'));
 return cents>=1&&cents<=10000?cents:null;
}
export function renderWorkCapUSD(cents){
 if(!Number.isSafeInteger(cents)||cents<1||cents>10000)return null;
 return 'US$'+Math.floor(cents/100)+'.'+String(cents%100).padStart(2,'0');
}
// A page letting the owner choose an amount isn't an approval. The reviewed
// amount/error survives only within the exact live card generation.
export function acceptFundedWorkReview(record,enteredCents,now=Date.now()){
 if(record?.status!=='WORK_BATCH_FUNDED_REVIEW_READY'||renderWorkCapUSD(enteredCents)===null||
    record.cap_cents!==enteredCents||record.finding_count!==128||record.currency!=='USD'||
    ![record.inventory_sha256,record.manifest_sha256,record.approval_fingerprint].every(x=>sha.test(x??''))||
    record.model_spend_authorized!==false||record.execution_authorized!==false||
    !Number.isFinite(Date.parse(record.expires_at))||Date.parse(record.expires_at)<=now)return null;
 return Object.freeze({cap_cents:record.cap_cents,cap_label:renderWorkCapUSD(record.cap_cents),
  inventory_sha256:record.inventory_sha256,manifest_sha256:record.manifest_sha256,approval_fingerprint:record.approval_fingerprint,
  expires_at:record.expires_at,finding_count:record.finding_count});
}
export function ownerFundedApproveBody(review,currentText,now=Date.now()){
 if(!review||readWorkCapCents(currentText)!==review.cap_cents||
    Date.parse(review.expires_at)<=now||!sha.test(review.approval_fingerprint??''))return null;
 return {action:'approve',cap_cents:review.cap_cents,scope_fingerprint:review.approval_fingerprint};
}
