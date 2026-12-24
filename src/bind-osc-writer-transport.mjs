// Inside the dedicated bootstrap writer only. Provider authentication is an
// injected server-side port; neither Dot nor the workflow sees a credential.
const repo='maloney2323/Reality';
const appId=6380299; // owner-reported pin; must still be independently verified
const env='osc-bootstrap-once';
const url='https://api.github.com/repos/'+repo+'/git/refs';
const git=/^[a-f0-9]{40}$/;
const hash=/^sha256:[a-f0-9]{64}$/;
const exactRef=/^refs\/heads\/osc-bootstrap-lock\/[a-f0-9]{64}$/;
const status=x=>Object.freeze({status:x});
export function bindOscWriterTransport({readVerifiedWriterPermit,postUsingConfinedApp,now=Date.now}={}){
 if(typeof readVerifiedWriterPermit!=='function'||typeof postUsingConfinedApp!=='function')
  throw Error('OSC_CONFIRMED_APP_WRITER_PORTS_REQUIRED');
 const attempted=new Set();
 return async input=>{
  if(!input||Object.keys(input).sort().join(',')!=='ref,repository,sha'||
     input.repository!==repo||!exactRef.test(input.ref??'')||!git.test(input.sha??''))
   return status('WRITER_REQUEST_OUTSIDE_SCOPE');
  const request=Object.freeze({...input});
  let p;
  try{p=await readVerifiedWriterPermit(request);}catch{return status('WRITER_PERMIT_UNCONFIRMED');}
  if(p?.status!=='CURRENT_INDEPENDENTLY_VERIFIED_BOOTSTRAP_WRITER_PERMIT'||
     p.appId!==appId||!Number.isSafeInteger(p.installationId)||p.installationId<1||
     p.repository!==repo||p.ref!==request.ref||p.marker!==request.sha||
     p.environment!==env||!Number.isSafeInteger(p.runId)||p.runId<1||p.attempt!==1||
     !hash.test(p.ownerDecision??'')||!hash.test(p.independentReview??'')||
     !Number.isSafeInteger(p.expiresAt)||p.expiresAt<=now()||
     p.revoked!==false||p.productionWrite!==false||p.operationalAuthorization!==false)
   return status('WRITER_PERMIT_UNCONFIRMED');
  if(attempted.has(request.ref))return status('WRITER_ALREADY_ATTEMPTED_READBACK_ONLY');
  // Process-local suppression is supplemental. Github's protected create-only
  // reference remains the durable arbiter across workers/restarts.
  attempted.add(request.ref);
  try{
   const result=await postUsingConfinedApp(Object.freeze({url,method:'POST',redirect:'error',
    expectedAppId:appId,expectedInstallationId:p.installationId,runId:p.runId,permitExpiresAt:p.expiresAt,
    body:JSON.stringify({ref:request.ref,sha:request.sha})}));
   if(result?.status===422)return {status:422};
   if(result?.status===201&&result.ref===request.ref&&result.sha===request.sha)
    return {status:201,ref:result.ref,sha:result.sha};
  }catch{/* ambiguous provider outcomes are never retried */}
  return status('WRITER_OUTCOME_UNCONFIRMED_READBACK_ONLY');
 };
}
