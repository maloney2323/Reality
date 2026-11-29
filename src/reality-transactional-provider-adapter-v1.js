// Isolated provider protocol transport. This module carries a *single*
// provider operation; it neither chooses a recovery path nor creates a warrant.
// The live signed capability registry must supply the canonical claim and
// separately configured credentials. This candidate is not registered live.
import {providerDigest,validProviderOutcomeScope} from './reality-final-loop-provider-outcome-proof-v1.js';
const UUID=/^[a-f0-9]{8}-[a-f0-9]{4}-[1-8][a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/;
const OPS=new Set(['execute','inspect','fence','register']);
const fail=code=>{throw Error('TRANSACTIONAL_PROVIDER_TRANSPORT_'+code)};
// This adapter is intentionally limited to the qualified local fixture.
// Do not make a model-supplied endpoint, bearer token or provider key valid.
export function createIsolatedTransactionalProviderTransport({
 endpoint,operation,credential,fetchImpl=fetch
}={}){
 const url=new URL(endpoint);
 if(url.protocol!=='http:'||url.hostname!=='127.0.0.1'||!url.port||
  url.username||url.password||url.pathname!=='/'||url.search||url.hash||
  !OPS.has(operation)||typeof credential!=='string'||!/^[a-f0-9]{64}$/.test(credential)||
  typeof fetchImpl!=='function')fail('PINNED_ISOLATED_ROLE_REQUIRED');
 return async function send({scope,challenge,payload,successorNonce}={}){
  if(!validProviderOutcomeScope(scope))fail('EXACT_SCOPE_REQUIRED');
  let body={nonce:scope.attempt_nonce};
  if(operation==='inspect'){
   if(!UUID.test(challenge||'')||payload!==undefined||successorNonce!==undefined)fail('READ_ONLY_SCOPE_REQUIRED');
   body.challenge=challenge;
  }else if(operation==='execute'){
   if(typeof payload!=='string'||providerDigest(payload)!==scope.payload_sha256||
    challenge!==undefined||successorNonce!==undefined)fail('FROZEN_PAYLOAD_REQUIRED');
   body.payload=payload;
  }else if(operation==='register'){
   if(!UUID.test(successorNonce||'')||successorNonce===scope.attempt_nonce||
    challenge!==undefined||payload!==undefined)fail('EXACT_SUCCESSOR_NONCE_REQUIRED');
   body.successor_nonce=successorNonce;
  }else if(challenge!==undefined||payload!==undefined||successorNonce!==undefined)fail('EXACT_FENCE_SCOPE_REQUIRED');
  // No automatic retries. Only inspect can return signed provider facts.
  // A transport status is never a verified outcome or new authority.
  const res=await fetchImpl(url.origin+'/'+operation,{method:'POST',redirect:'error',
   headers:{authorization:'Bearer '+credential,'content-type':'application/json'},
   body:JSON.stringify(body),signal:AbortSignal.timeout(3000)});
  if(operation==='inspect'){
   if(res.status!==200)fail('INDEPENDENT_READ_UNAVAILABLE');
   return res.json();
  }
  return Object.freeze({status:'PROVIDER_TRANSPORT_RESPONSE_OBSERVED',http_status:res.status,
   operation,provider_outcome_verified:false,execution_authorized:false,replay_authorized:false,
   new_attempt_authorized:false,original_job_completed:false,production_changed:false});
 };
}
