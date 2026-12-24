// Bootstrap-only adapter for the existing release control plane. This module has
// no provider credentials or write transport. Never mount it in Reality Chat.
import {createHash} from 'node:crypto';

export const BOOTSTRAP_ENVIRONMENT='osc-bootstrap-once';
const repo='maloney2323/Reality';
const target={vercelProject:'prj_5A3b0WG9IuvzyEUBw9tD9v8jcha8',databaseProject:'txqgqqievsttobujcsli',
  mode:'IMMUTABLE_PROTECTED_PREVIEW',moveAlias:false};
const gates=['intelligence_advancement','intelligence_preservation','governance','security','continuity','verified_learning'];
const sha=/^sha256:[0-9a-f]{64}$/;
const git=/^[0-9a-f]{40}$/;
const dpl=/^dpl_[A-Za-z0-9]{8,96}$/;
const exact=(o,keys)=>o && typeof o==='object' && !Array.isArray(o) &&
 Object.keys(o).sort().join('|')===[...keys].sort().join('|');
const canonical=v=>JSON.stringify(v,(_k,x)=>x&&typeof x==='object'&&!Array.isArray(x)?
 Object.fromEntries(Object.keys(x).sort().map(k=>[k,x[k]])):x);
const seal=v=>'sha256:'+createHash('sha256').update(canonical(v)).digest('hex');
const digest=v=>typeof v==='string'&&sha.test(v);
const fresh=(x,now)=>Number.isSafeInteger(x)&&x>now&&x<=now+30*60_000;
const deny=status=>Object.freeze({status,authorized:false,model_spend_authorized:false,execution_authorized:false});
const unknown=()=>deny('OSC_BOOTSTRAP_OUTCOME_UNKNOWN_READBACK_ONLY');

export function validateOscBootstrapManifest(m){
 if(!exact(m,['format','revision','appBuild','migrations','target','rollback','policy'])||
    m.format!=='OSC_BOOTSTRAP_MANIFEST_V1'||!git.test(m.revision??'')||!digest(m.appBuild)||
    !Array.isArray(m.migrations)||m.migrations.length===0||m.migrations.length>25||
    new Set(m.migrations.map(x=>x?.path)).size!==m.migrations.length||
    m.migrations.some((x,i)=>!exact(x,['order','path','digest'])||x.order!==i+1||
      !/^sql\/[a-z0-9-]+\.sql$/.test(x.path??'')||!digest(x.digest))||
    !exact(m.target,Object.keys(target))||canonical(m.target)!==canonical(target)||
    !exact(m.rollback,['deployment','revision','databaseState','procedure','drillReceipt'])||
    !dpl.test(m.rollback.deployment??'')||!git.test(m.rollback.revision??'')||m.rollback.revision===m.revision||
    ![m.rollback.databaseState,m.rollback.procedure,m.rollback.drillReceipt].every(digest)||
    !exact(m.policy,['effect','activation','openAISpend','execution','newSourceAccess'])||
    m.policy.effect!=='PASSIVE_INSTALL_ONLY'||['activation','openAISpend','execution','newSourceAccess'].some(k=>m.policy[k]!==false))
   return null;
 return seal(m);
}

// Call inside the protected writer, after loading the immutable artifacts
// and before any migration or Vercel API call. The writer must use these same
// byte buffers after checking, not fetch them again by a mutable name.
export function verifyOscBootstrapBytes({manifest,artifact,app,migrations}={}){
 if(!digest(artifact)||validateOscBootstrapManifest(manifest)!==artifact||
    !(app instanceof Uint8Array)||app.length===0||!Array.isArray(migrations)||
    migrations.length!==manifest.migrations.length)return false;
 const hash=bytes=>'sha256:'+createHash('sha256').update(bytes).digest('hex');
 return hash(app)===manifest.appBuild&&migrations.every((f,i)=>
  f?.path===manifest.migrations[i].path&&f.bytes instanceof Uint8Array&&f.bytes.length>0&&
  hash(f.bytes)===manifest.migrations[i].digest);
}

export function bindOscOneTimeBootstrap({readReview,readEligibility,readBaseline,claimOnce,submitPassive,now=Date.now}={}){
 if(![readReview,readEligibility,readBaseline,claimOnce,submitPassive,now].every(f=>typeof f==='function'))
   throw Error('OSC_PROTECTED_INSTALL_AND_SEPARATE_READBACK_PORTS_REQUIRED');
 return async ({manifest,run}={})=>{
  const artifact=validateOscBootstrapManifest(manifest);
  if(!artifact||!exact(run,['repository','id','attempt','environment','revision'])||
     run.repository!==repo||run.environment!==BOOTSTRAP_ENVIRONMENT||run.attempt!==1||
     !Number.isSafeInteger(run.id)||run.id<1||run.revision!==manifest.revision)
    return deny('OSC_BOOTSTRAP_INVALID_SCOPE');
  // Snapshot the exact package so callers cannot change it through async ports.
  const packageBytes=canonical(manifest);
  const boundRun=Object.freeze({...run});
  const locator=Object.freeze({artifact,run:boundRun,revision:run.revision});
  const snapshot=JSON.parse(packageBytes);
  const initial=now();
  let review,gate,baseline;
  try{
   [review,gate,baseline]=await Promise.all([readReview(locator),readEligibility(locator),readBaseline(locator)]);
  }catch{return deny('OSC_BOOTSTRAP_PREREQUISITE_READBACK_UNAVAILABLE');}
  if(review?.status!=='INDEPENDENT_PASSIVE_PACKAGE_VERIFIED'||
     review.phase!=='PREINSTALL_NO_SPEND'||review.liveAcceptance!=='PENDING_AFTER_INSTALL_AND_SEPARATE_CHAT_APPROVAL'||
     review.artifact!==artifact||review.revision!==locator.revision||
     review.rollbackReceipt!==snapshot.rollback.drillReceipt||!digest(review.receipt)||
     !fresh(review.expiresAt,initial)||!exact(review.gates,gates)||
     gates.some(k=>review.gates[k]?.phase!=='PREINSTALL_NO_SPEND'||
        review.gates[k]?.verdict!=='PASSED'||!digest(review.gates[k]?.receipt)))
    return deny('OSC_BOOTSTRAP_INDEPENDENT_GATES_UNVERIFIED');
  const approved=r=>r?.status==='APPROVED_BY_OWNER'&&r.artifact===artifact&&
    r.repository===repo&&r.runId===boundRun.id&&r.attempt===1&&r.environment===BOOTSTRAP_ENVIRONMENT&&
    r.revision===locator.revision&&r.reviewReceipt===review.receipt&&
    r.requiredReview===true&&r.selfReviewAllowed===false&&r.adminBypassAllowed===false&&
    r.currentReviewerIsOwner===true&&r.revoked===false&&fresh(r.expiresAt,now())&&digest(r.decisionReceipt);
  if(!approved(gate))return deny('OSC_BOOTSTRAP_EXACT_PROTECTED_OWNER_APPROVAL_REQUIRED');
  const current=b=>b?.status==='ISOLATED_PROTECTED_BASELINE_VERIFIED'&&
    canonical(b.target)===canonical(target)&&b.previousDeployment===snapshot.rollback.deployment&&
    b.previousRevision===snapshot.rollback.revision&&b.databaseState===snapshot.rollback.databaseState;
  if(!current(baseline))return deny('OSC_BOOTSTRAP_BASELINE_CHANGED');
  // The consume key is stable for the isolated target, not the run or digest.
  // Neither re-dispatch nor replacing the artifact restores bootstrap authority.
  // claimOnce must be create-only, durable,
  // and backed by provider-side atomic uniqueness. A pre-read is not a claim.
  const key=seal({target,repository:repo,scope:'OSC_PASSIVE_BOOTSTRAP_V1'});
  const decision=gate.decisionReceipt;
  const claimRequest=Object.freeze({...locator,key,decision,review:review.receipt});
  let claim;
  try{claim=await claimOnce(claimRequest);}
  catch{return unknown();}
  if(claim?.status==='ALREADY_CLAIMED')return deny('OSC_BOOTSTRAP_ALREADY_CLAIMED_READBACK_ONLY');
  if(claim?.status!=='CREATED_ONCE'||claim.key!==key||claim.artifact!==artifact||
    claim.runId!==boundRun.id||claim.decision!==decision||!digest(claim.receipt))return unknown();
  let reconfirm,rebaseline;
  try{[reconfirm,rebaseline]=await Promise.all([readEligibility(locator),readBaseline(locator)]);}
  catch{return unknown();}
  if(now()>=review.expiresAt||!approved(reconfirm)||reconfirm.decisionReceipt!==decision||!current(rebaseline))
   return deny('OSC_BOOTSTRAP_CLAIMED_BUT_AUTHORITY_OR_BASELINE_CHANGED');
  try{
   await submitPassive(Object.freeze({packageBytes,artifact,run:boundRun,claimReceipt:claim.receipt,
     ownerDecision:decision,independentReview:review.receipt,
     expiresAt:Math.min(review.expiresAt,reconfirm.expiresAt)}));
  }catch{return unknown();}
  return deny('OSC_BOOTSTRAP_SUBMITTED_AWAIT_INDEPENDENT_READBACK');
 };
}
