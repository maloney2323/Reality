// For the protected bootstrap job only. There is deliberately no update/delete
// port. Repo rules must independently prevent ref mutation and deletion and
// restrict creation to the bootstrap writer before this adapter is bound.
import {createHash} from 'node:crypto';
const sha=/^sha256:[a-f0-9]{64}$/;
const git=/^[a-f0-9]{40}$/;
const repo='maloney2323/Reality';
const environment='osc-bootstrap-once';
const namespace='refs/heads/osc-bootstrap-lock/';
const equal=(a,b,keys)=>keys.every(k=>a?.[k]===b?.[k]);
const valid=(x,re,field)=>typeof x?.[field]==='string'&&re.test(x[field]);
const unknown=()=>({status:'CLAIM_OUTCOME_UNCONFIRMED_READBACK_ONLY'});

export function bindOscGitHubCreateOnlyClaim({readVerifiedRefPolicy,readVerifiedMarker,createRef,readRef}={}){
 if(![readVerifiedRefPolicy,readVerifiedMarker,createRef,readRef].every(f=>typeof f==='function'))throw Error('OSC_CREATE_ONLY_PROVIDER_PORTS_REQUIRED');
 return async p=>{
  const run=p?.run;
  if(!['key','artifact','decision','review'].every(k=>valid(p,sha,k))||!valid(p,git,'revision')||
     run?.repository!==repo||run?.environment!==environment||run?.attempt!==1||
     !Number.isSafeInteger(run.id)||run.id<1||run.revision!==p.revision)return unknown();
  const ref=namespace+p.key.slice(7);
  const basis=Object.freeze({repository:repo,ref,key:p.key,artifact:p.artifact,decision:p.decision,
    review:p.review,revision:p.revision,runId:run.id});
  try{
   const policy=await readVerifiedRefPolicy({repository:repo,namespace});
   if(policy?.repository!==repo||policy.namespace!==namespace||policy.active!==true||
      policy.creationRestrictedToBootstrapWriter!==true||policy.updatesDeniedToWriter!==true||
      policy.deletionsDeniedToWriter!==true||policy.bypassAvailable!==false)return unknown();
   const marker=await readVerifiedMarker(basis);
   if(marker?.status!=='EXACT_INDEPENDENT_BOOTSTRAP_MARKER'||
     !equal(marker,basis,Object.keys(basis))||!valid(marker,git,'commit'))return unknown();
   // The provider is the arbiter. Never treat a pre-read of absence as a claim.
   const result=await createRef({repository:repo,ref,sha:marker.commit});
   if(result?.status!==201&&result?.status!==422)return unknown();
   const seen=await readRef({repository:repo,ref});
   if(seen?.repository!==repo||seen.ref!==ref||!valid(seen,git,'sha'))return unknown();
   if(result.status===422)return {status:'ALREADY_CLAIMED'};
   if(result.ref!==ref||result.sha!==marker.commit||seen.sha!==marker.commit)return unknown();
   const receipt='sha256:'+createHash('sha256').update(JSON.stringify({...basis,marker:marker.commit})).digest('hex');
   return {status:'CREATED_ONCE',key:basis.key,artifact:basis.artifact,runId:basis.runId,decision:basis.decision,receipt};
  }catch{
   // Even if an independent read later finds the marker, an ambiguous create
   // never authorizes this invocation to resume and write.
   return unknown();
  }
 };
}
