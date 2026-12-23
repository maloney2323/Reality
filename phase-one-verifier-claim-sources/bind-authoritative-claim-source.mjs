import {createHash} from 'node:crypto';

// Private adapter for the existing verifier source-reader port. No grant,
// writes, deployment, or learning; and no whole-job qualification from
// a narrow technical fact. Connected services supply trusted read ports.
const hash=s=>'sha256:'+createHash('sha256').update(s,'utf8').digest('hex');
const sha=/^sha256:[a-f0-9]{64}$/;
const rev=/^[a-f0-9]{40}$/;
const uid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const token=/^[A-Za-z0-9_.:-]{1,160}$/;
const keys=['owner_id','target_observation_id','target_receipt_sha256','source_grant_id','source_system','source_ref','target_claim_sha256'];
const matches=(a,b,ks)=>ks.every(k=>a?.[k]===b?.[k]);
const shapes={
 GITHUB_FILE_BLOB:['repository','commit','path','blob'],
 SUPABASE_ROUTINE_EXISTS:['project','schema','routine','signature','exists'],
 VERCEL_PREVIEW_REVISION:['team','project','deployment','commit','state']
};

export function canonicalFactClaim(f){
 const kind=f?.kind, fields=shapes[kind];
 if(!Array.isArray(fields)||Object.keys(f).length!==fields.length+1||!fields.every(k=>Object.hasOwn(f,k)))return null;
 if(kind==='GITHUB_FILE_BLOB'&&(!/^[\w.-]+\/[\w.-]+$/.test(f.repository??'')||!rev.test(f.commit??'')||
  typeof f.path!=='string'||f.path.length>240||!f.path.split('/').every(p=>/^[\w.@+-]+$/.test(p)&&p!=='.'&&p!=='..')||
  !(f.blob===null||rev.test(f.blob))))return null;
 if(kind==='SUPABASE_ROUTINE_EXISTS'&&(!/^[a-z0-9]{20}$/.test(f.project??'')||
   ![f.schema,f.routine].every(x=>/^[a-z_][a-z_0-9]{0,62}$/.test(x??''))||
   typeof f.signature!=='string'||f.signature.length>170||
   (f.signature!==''&&!f.signature.split(',').every(x=>/^[a-z][a-z0-9_ ]{0,40}$/.test(x)))||typeof f.exists!=='boolean'))return null;
 if(kind==='VERCEL_PREVIEW_REVISION'&&(!token.test(f.team??'')||!/^prj_[a-zA-Z0-9]{8,96}$/.test(f.project??'')||
   !/^dpl_[a-zA-Z0-9]{8,96}$/.test(f.deployment??'')||!rev.test(f.commit??'')||f.state!=='READY'))return null;
 return JSON.stringify({kind,...Object.fromEntries(fields.map(k=>[k,f[k]]))});
}
const sourceKind={GITHUB_FILE_BLOB:'github',SUPABASE_ROUTINE_EXISTS:'supabase',VERCEL_PREVIEW_REVISION:'vercel'};
const referenceFields={GITHUB_FILE_BLOB:['repository','commit','path'],SUPABASE_ROUTINE_EXISTS:['project','schema','routine','signature'],
 VERCEL_PREVIEW_REVISION:['team','project','deployment']};
const supportedResult={GITHUB_FILE_BLOB:x=>x?.blob===null||rev.test(x?.blob??''),
 SUPABASE_ROUTINE_EXISTS:x=>typeof x?.exists==='boolean',
 VERCEL_PREVIEW_REVISION:x=>x?.environment==='preview'&&rev.test(x?.commit??'')&&['READY','ERROR','CANCELED'].includes(x?.state)};
const valueMatches={GITHUB_FILE_BLOB:(f,a)=>f.blob===a.blob,SUPABASE_ROUTINE_EXISTS:(f,a)=>f.exists===a.exists,
 VERCEL_PREVIEW_REVISION:(f,a)=>f.commit===a.commit&&f.state===a.state};

export function bindAuthoritativeClaimSource({readExactPolicy,readers,now=Date.now}={}){
 if(typeof readExactPolicy!=='function'||!(readers instanceof Map)||typeof now!=='function')return null;
 const ports=new Map(readers);
 return async scope=>{
  if(!scope||Object.keys(scope).length!==keys.length||
    ![scope.owner_id,scope.target_observation_id,scope.source_grant_id].every(x=>uid.test(x??''))||
    ![scope.target_receipt_sha256,scope.target_claim_sha256].every(x=>sha.test(x??''))||
    scope.source_system!=='reality-independent-work-review'||
    !/^provider:reality-independent-work-review:[a-f0-9]{64}$/.test(scope.source_ref??''))return null;
  const readPolicy=async()=>{
   const p=await readExactPolicy(scope);
   if(!matches(p,scope,keys)||p?.purpose!=='EXACT_TECHNICAL_FACT_ONLY'||p.exact_fact_scope_authorized!==true||
    p.read_only!==true||p.execution_authorized!==false||p.revoked!==false||!(Date.parse(p.expires_at)>now())||
    !uid.test(p.authoritative_credential_id??'')||!uid.test(p.universe_credential_id??'')||
    p.authoritative_credential_id===p.universe_credential_id||!Number.isFinite(Date.parse(p.claim_known_at))||
    Date.parse(p.claim_known_at)>now())return null;
   const claim=canonicalFactClaim(p.fact);
   // Ledger binds the complete textual factual assertion, not a loose URL.
   // Pre-shift qualification metadata cannot match this canonical claim.
   if(!claim||hash(JSON.stringify(claim))!==scope.target_claim_sha256||
    p.authoritative_system!==sourceKind[p.fact.kind])return null;
   return {p,claim};
  };
  const current=await readPolicy();if(!current)return null;
  const {p,claim}=current, f=p.fact, provider=p.authoritative_system;
  const read=ports.get(provider);
  if(typeof read!=='function')return null;
  const fields=referenceFields[f.kind];
  const ref=Object.freeze(Object.fromEntries(fields.map(k=>[k,f[k]])));
  // The exact reference comes from the native owner scope. These IDs are
  // not auth tokens, and no URL, SQL statement or model result is passed.
  let actual;
  try{actual=await read(ref,{credential_id:p.authoritative_credential_id})}
  catch(e){if(e?.code==='EXACT_SOURCE_UNAVAILABLE')actual=null;else throw e}
  const again=await readPolicy();
  if(!again||again.claim!==claim||!matches(again.p,p,['authoritative_credential_id','universe_credential_id','claim_known_at','expires_at']))return null;
  if(!actual||actual.scope_complete!==true||!matches(ref,actual,fields)||actual.credential_id!==p.authoritative_credential_id||
     actual.authoritative_system!==provider||!supportedResult[f.kind](actual)||!sha.test(actual.source_receipt_sha256??'')||
     actual.source_receipt_sha256===scope.target_receipt_sha256||
     !(Date.parse(actual.checked_at)>=Date.parse(p.claim_known_at))||Date.parse(actual.checked_at)>now()){
   return {...scope,schema:'reality-independent-source-assessment-v1',reason:'SOURCE_INCONCLUSIVE',
    assessed_at:new Date(now()).toISOString(),read_only:true,execution_authorized:false};
  }
  return {...scope,schema:'reality-independent-outcome-source-readback-v1',
   source_receipt_sha256:actual.source_receipt_sha256,verified_at:actual.checked_at,
   outcome_check:valueMatches[f.kind](f,actual)?'MATCH':'CONTRADICTS',read_only:true,source_read_authorized:true,execution_authorized:false};
 };
}
