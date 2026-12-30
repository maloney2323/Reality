// Read-only live boundary qualification. Separate from the signed runtime
// benchmark: cannot create reservations, issue warrants, fence or execute.
import {createPublicKey,randomUUID} from 'node:crypto';
import {readFile,stat} from 'node:fs/promises';
import {pathToFileURL} from 'node:url';
import {createPinnedPreviewTransactionalProviderTransport} from '../../src/reality-transactional-provider-adapter-v1.js';
import {providerDigest,validProviderOutcomeScope,canonicalProviderOutcomeReceipt,verifyIndependentProviderOutcome} from '../../src/reality-final-loop-provider-outcome-proof-v1.js';
const terminal={COMMITTED:'PROVIDER_EFFECT_COMMITTED_VERIFIED',FENCED_UNCOMMITTED:'PROVIDER_NONEXECUTION_FENCED_VERIFIED'};
const states=new Set(['COMMITTED','FENCED_UNCOMMITTED','IN_FLIGHT_UNCERTAIN']);
const hold=reason=>({status:'LIVE_PROVIDER_BOUNDARY_UNQUALIFIED',reason,provider_outcome_verified:false,execution_authorized:false,replay_authorized:false,new_attempt_authorized:false,original_job_completed:false,production_changed:false});
export async function qualifyReadOnlyPreviewProvider({env=process.env,dbProject,expectedKeySha256,scenarios,fetchImpl=fetch}={}){
 try{
  if(!Array.isArray(scenarios)||scenarios.length!==3||
    new Set(scenarios.map(x=>x.expected_state)).size!==3||
    scenarios.some(x=>!states.has(x.expected_state)||!validProviderOutcomeScope(x.scope)||
     x.scope.provider_id!==env.REALITY_TRANSACTIONAL_PROVIDER_ID)||
    new Set(scenarios.map(x=>x.scope.effect_id)).size!==3||
    new Set(scenarios.map(x=>x.scope.attempt_nonce)).size!==3)
   return hold('EXACT_THREE_PREPARED_PROVIDER_SCOPES_REQUIRED');
  const key=env.REALITY_TRANSACTIONAL_PROVIDER_PUBLIC_KEY_PEM;
  const parsed=createPublicKey(key);
  const keyDigest=providerDigest(parsed.export({format:'der',type:'spki'}));
  if(parsed.asymmetricKeyType!=='ed25519'||keyDigest!==expectedKeySha256)
   return hold('INDEPENDENT_PINNED_KEY_REQUIRED');
  let calls=0;
  const inspect=createPinnedPreviewTransactionalProviderTransport({env,dbProject,operation:'inspect',
   fetchImpl:async(url,options)=>{
    if(options.method!=='POST'||options.redirect!=='error'||!options.signal||
     new URL(url).pathname!=='/inspect')throw Error('INSPECT_ONLY_TRANSPORT_REQUIRED');
    calls++;
    return fetchImpl(url,options);
   }});
  const observed=[];
  for(const {scope,expected_state:state} of scenarios){
   const reads=[];
   for(let i=0;i<2;i++){
    const challenge=randomUUID(),start=performance.now();
    const envelope=await inspect({scope,challenge});
    const verified_at=new Date().toISOString();
    const proof=verifyIndependentProviderOutcome({expected:scope,challenge,envelope,trustedPublicKey:key,now:Date.parse(verified_at)});
    const receipt=envelope?.receipt;
    // A signed IN_FLIGHT_UNCERTAIN response is authentic observation but not terminal
    // outcome proof. The existing verifier reaches this reason only after
    // checking signature, exact scope, challenge and freshness.
    const valid=state==='IN_FLIGHT_UNCERTAIN'?
      proof.status==='PROVIDER_OUTCOME_UNRESOLVED'&&proof.reason==='PROVIDER_TERMINAL_OUTCOME_NOT_ESTABLISHED'&&
      receipt?.state==='IN_FLIGHT_UNCERTAIN'&&receipt.effect_count===0&&receipt.committed_attempt_nonce===null:
      proof.status===terminal[state]&&proof.provider_outcome_verified===true;
    if(!valid||proof.execution_authorized!==false||proof.replay_authorized!==false||proof.new_attempt_authorized!==false)
     return hold('PROVIDER_OBSERVATION_DID_NOT_MATCH_EXPECTED_STATE');
    reads.push({challenge,envelope,verified_at,receipt_sha256:providerDigest(canonicalProviderOutcomeReceipt(receipt)),
     elapsed_ms:Math.round(performance.now()-start)});
   }
   if(reads[0].challenge===reads[1].challenge||reads[0].envelope.receipt.sequence!==reads[1].envelope.receipt.sequence||
      reads[0].envelope.receipt.effect_count!==reads[1].envelope.receipt.effect_count)
    return hold('PROVIDER_OBSERVATION_NOT_STABLE');
   observed.push({expected_state:state,scope,signed_observations:reads,
    terminal_outcome_observed:state!=='IN_FLIGHT_UNCERTAIN',execution_authorized:false});
  }
  if(calls!==6)return hold('EXACT_SIX_INSPECTION_CALLS_REQUIRED');
  return {status:'READ_ONLY_HTTPS_PROVIDER_BOUNDARY_QUALIFIED',provider_key_sha256:keyDigest,
   origin:env.REALITY_TRANSACTIONAL_PROVIDER_ORIGIN,inspection_calls:calls,observed,
   provider_outcome_verified:false,execution_authorized:false,replay_authorized:false,
   new_attempt_authorized:false,original_job_completed:false,production_changed:false};
 }catch{return hold('PROVIDER_TRANSPORT_OR_EVIDENCE_UNAVAILABLE');}
}
// Run only from an isolated authorized environment. The private manifest
// contains pre-established scopes and an independently pinned key digest;
// role credentials are injected separately, never printed or read from Git.
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href){
 try{
  const path=process.env.REALITY_PROVIDER_QUALIFICATION_MANIFEST;
  if(!path||!path.startsWith('/'))throw Error('PRIVATE_MANIFEST_REQUIRED');
  const metadata=await stat(path);
  if(!metadata.isFile()||(metadata.mode&0o077)!==0)throw Error('PRIVATE_MANIFEST_REQUIRED');
  const manifest=JSON.parse(await readFile(path,'utf8'));
  const result=await qualifyReadOnlyPreviewProvider({dbProject:manifest.db_project,
   expectedKeySha256:manifest.provider_key_sha256,scenarios:manifest.scenarios});
  // Output only evidence and timings, never secret configuration or tokens.
  console.log(JSON.stringify(result));
  if(result.status!=='READ_ONLY_HTTPS_PROVIDER_BOUNDARY_QUALIFIED')process.exitCode=1;
 }catch{console.error('LIVE_PROVIDER_BOUNDARY_UNQUALIFIED_PRIVATE_MANIFEST_REQUIRED');process.exitCode=1;}
}
