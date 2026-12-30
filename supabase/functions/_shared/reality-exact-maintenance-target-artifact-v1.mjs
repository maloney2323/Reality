// Identity carried from Universe's independent artifact readback into the
// existing review broker. Exact identity is evidence, not an approval.
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;
const sha=/^[a-f0-9]{40}$/;
const hash=/^sha256:[a-f0-9]{64}$/;
const source=/^https:\/\/github\.com\/maloney2323\/Reality\/pull\/[1-9][0-9]*$/;
const keys=['owner_id','shift_id','maintenance_id','source_ref','candidate_commit_sha',
 'candidate_source_blob_sha','case_ci_receipt_sha256','artifact_receipt_sha256','github_artifact_digest'];
export function exactMaintenanceTargetArtifact(x){
 if(!x||Array.isArray(x)||typeof x!=='object'||Object.keys(x).length!==keys.length||
  keys.some(k=>!Object.hasOwn(x,k))||
  ![x.owner_id,x.shift_id,x.maintenance_id].every(v=>uuid.test(v||''))||
  !source.test(x.source_ref||'')||
  ![x.candidate_commit_sha,x.candidate_source_blob_sha].every(v=>sha.test(v||''))||
  ![x.case_ci_receipt_sha256,x.artifact_receipt_sha256,x.github_artifact_digest].every(v=>hash.test(v||'')))return null;
 return Object.freeze(Object.fromEntries(keys.map(k=>[k,x[k]])));
}
export function matchesExactMaintenanceTargetArtifact(expected,observed){
 const scope=exactMaintenanceTargetArtifact(expected);
 return !!(scope&&observed&&keys.every(k=>scope[k]===observed[k]));
}

// Bind the pre-artifact recording request to the exact independently read CI
// receipt. This packet identifies evidence; the broker still checks the
// signed worker and database scope before any provider read or Ledger write.
export function exactMaintenanceArtifactCiScope(x){
 const fields=['owner_id','shift_id','maintenance_id','source_ref','case_ci_receipt_sha256','github_run_id'];
 if(!x||typeof x!=='object'||Array.isArray(x)||Object.keys(x).length!==fields.length||
  fields.some(k=>!Object.hasOwn(x,k))||![x.owner_id,x.shift_id,x.maintenance_id].every(v=>uuid.test(v||''))||
  !source.test(x.source_ref||'')||!hash.test(x.case_ci_receipt_sha256||'')||
  !Number.isSafeInteger(x.github_run_id)||x.github_run_id<=10000)return null;
 return Object.freeze(Object.fromEntries(fields.map(k=>[k,x[k]])));
}
