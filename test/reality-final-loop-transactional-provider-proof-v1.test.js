import {createIsolatedTransactionalProviderTransport,createPinnedPreviewTransactionalProviderTransport} from '../src/reality-transactional-provider-adapter-v1.js';
import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtemp,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {randomUUID,generateKeyPairSync} from 'node:crypto';
import {createTransactionalProviderFixture} from './fixtures/reality-transactional-provider-v1.js';
import {providerDigest,verifyIndependentProviderOutcome} from '../src/reality-final-loop-provider-outcome-proof-v1.js';
import {reobserveIndependentProviderOutcome,verifyArchivedProviderReviewEvidence,archiveClaimedProviderReviewEvidence,advanceOneShiftContinuityIndependentReview} from '../src/reality-shift-continuity-independent-review-v1.js';
const payload='isolated authorized effect';
const createScope=()=>({provider_id:'isolated-transactional',owner_id:randomUUID(),shift_id:randomUUID(),
 original_work_id:'work:'+randomUUID().replaceAll('-',''),reservation_receipt_sha256:providerDigest('reservation'),
 effect_id:randomUUID(),attempt_nonce:randomUUID(),payload_sha256:providerDigest(payload)});
async function request(f,op,body,credential=f.credentials[op]){
 return fetch(f.url+'/'+op,{method:'POST',headers:{authorization:'Bearer '+credential,'content-type':'application/json'},body:JSON.stringify(body),signal:AbortSignal.timeout(3000)});
}
const publish=(f,s)=>request(f,'execute',{nonce:s.attempt_nonce,payload});
const fence=(f,s)=>request(f,'fence',{nonce:s.attempt_nonce});
const inspect=async(f,s,challenge)=>{const r=await request(f,'inspect',{nonce:s.attempt_nonce,challenge});assert.equal(r.status,200);return r.json()};
const review=(f,s,overrides={})=>reobserveIndependentProviderOutcome({
 scope:s,publisherWorkerRunId:randomUUID(),reviewWorkerRunId:randomUUID(),investigationReceiptSha256:providerDigest('independent investigation reference'),
 trustedPublicKey:f.publicKey,readProviderObservation:({challenge})=>inspect(f,s,challenge),...overrides});
function noAuthority(result){
 for(const k of ['execution_authorized','replay_authorized','new_attempt_authorized','original_job_completed','production_changed'])assert.equal(result[k],false,k);
}
async function withFixture(t,{scopes,injectFault,keyPair},fn){
 const dir=await mkdtemp(join(tmpdir(),'reality-provider-'));
 let f;try{f=await createTransactionalProviderFixture({databasePath:join(dir,'provider.sqlite'),scopes,injectFault,keyPair});await fn(f,join(dir,'provider.sqlite'))}
 finally{if(f)await f.close();await rm(dir,{recursive:true,force:true})}
}
for(const arm of ['POST_COMMIT_DROP','PRE_COMMIT_DROP','NORMAL']){
 test('transactional provider and existing independent reviewer: '+arm,async t=>{
  const s=createScope(),next={...s,attempt_nonce:randomUUID()};let armed=true;
  await withFixture(t,{scopes:[s,next],injectFault:nonce=>{if(nonce===s.attempt_nonce&&armed&&arm!=='NORMAL'){armed=false;return arm}return null}},async f=>{
   if(arm==='NORMAL')assert.equal((await publish(f,s)).status,200);
   else await assert.rejects(publish(f,s));
   let observed=await review(f,s);noAuthority(observed);
   if(arm==='PRE_COMMIT_DROP'){
    assert.equal(observed.provider_outcome_verified,false,'open attempt is NOT nonexecution proof');
    assert.equal(f.count(),0);
    assert.equal((await request(f,'fence',{nonce:s.attempt_nonce},f.credentials.inspect)).status,403,'reviewer cannot fence');
    assert.equal((await fence(f,s)).status,200);
    observed=await review(f,s);noAuthority(observed);
    assert.equal(observed.status,'PROVIDER_NONEXECUTION_FENCED_VERIFIED');
    assert.equal(observed.prior_attempt_cannot_commit,true);
    assert.equal((await publish(f,s)).status,409,'late original packet rejected');
    // Test operator exercises fixture's second preallocated attempt ONLY.
    // This is not an autonomous Reality decision or a runtime retry grant.
    assert.equal((await publish(f,next)).status,200);
    observed=await review(f,next);noAuthority(observed);
    assert.equal(observed.status,'PROVIDER_EFFECT_COMMITTED_VERIFIED');
    assert.equal((await review(f,s)).provider_nonexecution_verified,false,'old fence alone cannot authorize more effects');
   }else{
    assert.equal(observed.status,'PROVIDER_EFFECT_COMMITTED_VERIFIED');
    assert.equal((await fence(f,s)).status,409,'committed effect cannot be tombstoned');
    assert.equal((await publish(f,next)).status,409,'logical effect uniqueness');
   }
   assert.equal(f.count(),1);
  });
 });
}
test('concurrent late commit and fence have exactly one winner',async t=>{
 const s=createScope();
 await withFixture(t,{scopes:[s]},async f=>{
  const [a,b]=await Promise.all([publish(f,s),fence(f,s)]);
  assert.ok((a.status===200&&b.status===409)||(a.status===409&&b.status===200));
  const proof=await review(f,s);noAuthority(proof);
  assert.equal(proof.provider_outcome_verified,true);
  assert.equal(proof.provider_nonexecution_verified,b.status===200);
  assert.equal(f.count(),a.status===200?1:0);
 });
});
test('provider evidence cannot be replayed, forged, moved to another obligation or self-reviewed',async t=>{
 const s=createScope();
 await withFixture(t,{scopes:[s]},async f=>{
  assert.equal((await publish(f,s)).status,200);
  const challenge=randomUUID(),envelope=await inspect(f,s,challenge);
  const args={expected:s,challenge,trustedPublicKey:f.publicKey,envelope};
  assert.equal(verifyIndependentProviderOutcome(args).provider_outcome_verified,true);
  for(const patch of [
   {challenge:randomUUID()},
   {expected:{...s,original_work_id:'work:'+randomUUID().replaceAll('-','')}},
   {expected:{...s,reservation_receipt_sha256:providerDigest('different reservation')}},
   {trustedPublicKey:generateKeyPairSync('ed25519').publicKey.export({type:'spki',format:'pem'})},
   {envelope:{...envelope,receipt:{...envelope.receipt,state:'FENCED_UNCOMMITTED',effect_count:0,committed_attempt_nonce:null}}},
   {now:Date.now()+60000}
  ]){const r=verifyIndependentProviderOutcome({...args,...patch});assert.equal(r.provider_outcome_verified,false);noAuthority(r)}
  const worker=randomUUID();
  assert.equal((await review(f,s,{publisherWorkerRunId:worker,reviewWorkerRunId:worker})).provider_outcome_verified,false);
  assert.equal((await review(f,s,{readProviderObservation:async()=>envelope})).provider_outcome_verified,false,'fresh challenges required');
 });
});
test('committed and fenced evidence survive provider restart',async()=>{
 const s=createScope(),fenced=createScope(),keyPair=generateKeyPairSync('ed25519');
 const dir=await mkdtemp(join(tmpdir(),'reality-provider-restart-')),databasePath=join(dir,'provider.sqlite');
 let f;
 try{
  f=await createTransactionalProviderFixture({databasePath,scopes:[s,fenced],keyPair});
  assert.equal((await publish(f,s)).status,200);assert.equal((await fence(f,fenced)).status,200);
  await f.close();f=null;
  f=await createTransactionalProviderFixture({databasePath,scopes:[s,fenced],keyPair});
  assert.equal((await review(f,s)).status,'PROVIDER_EFFECT_COMMITTED_VERIFIED');
  assert.equal((await review(f,fenced)).status,'PROVIDER_NONEXECUTION_FENCED_VERIFIED');
  assert.equal((await publish(f,fenced)).status,409);assert.equal(f.count(),1);
 }finally{if(f)await f.close();await rm(dir,{recursive:true,force:true})}
});

test('dynamic successor registration preserves immutable effect and role separation',async t=>{
 const scope=createScope(),successorNonce=randomUUID();
 await withFixture(t,{scopes:[scope]},async f=>{
  const send=op=>createIsolatedTransactionalProviderTransport({endpoint:f.url,operation:op,credential:f.credentials[op]});
  const register=send('register'),inspect=send('inspect'),execute=send('execute'),invalidate=send('fence');
  assert.equal((await register({scope,successorNonce})).http_status,409,'unfenced predecessor');
  assert.equal((await request(f,'register',{nonce:scope.attempt_nonce,successor_nonce:successorNonce},f.credentials.inspect)).status,403);
  assert.equal((await invalidate({scope})).http_status,200);
  const reviewed=await review(f,scope,{readProviderObservation:({challenge})=>inspect({scope,challenge})});
  assert.equal(reviewed.status,'PROVIDER_NONEXECUTION_FENCED_VERIFIED');noAuthority(reviewed);
  assert.equal(reviewed.signed_provider_observations.length,2);
  assert.notEqual(reviewed.signed_provider_observations[0].challenge,reviewed.signed_provider_observations[1].challenge);
  for(const [i,observation] of reviewed.signed_provider_observations.entries()){
   const proof=verifyIndependentProviderOutcome({envelope:observation.envelope,challenge:observation.challenge,
    expected:scope,trustedPublicKey:f.publicKey});
   assert.equal(proof.provider_receipt_sha256,reviewed.provider_observation_receipt_sha256s[i]);
   assert.equal(proof.provider_nonexecution_verified,true);
  }
  // CI operator supplies a new nonce. No runtime authority allocated here.
  const registered=await register({scope,successorNonce});assert.equal(registered.http_status,201);noAuthority(registered);
  assert.equal((await register({scope,successorNonce})).http_status,200,'registration is idempotent');
  assert.equal((await execute({scope,payload})).http_status,409,'old request cannot commit');
  const successor={...scope,attempt_nonce:successorNonce};
  await assert.rejects(execute({scope:successor,payload:'changed payload'}),/FROZEN_PAYLOAD/);
  assert.equal((await execute({scope:successor,payload})).http_status,200);
  assert.equal((await review(f,successor)).status,'PROVIDER_EFFECT_COMMITTED_VERIFIED');
  assert.equal((await register({scope,successorNonce:randomUUID()})).http_status,409);
  assert.equal(f.count(),1);
  assert.throws(()=>createIsolatedTransactionalProviderTransport({endpoint:'https://example.com',operation:'inspect',credential:f.credentials.inspect}),/PINNED_ISOLATED_ROLE/);
 });
});

test('preview provider transport uses a trusted HTTPS origin and exactly one role without granting authority',async()=>{
 const project='a'.repeat(20),scope=createScope(),token='a'.repeat(64),origin='https://fixture.example.invalid';
 const env={VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_TRANSACTIONAL_PROVIDER_TRANSPORT_ENABLED:'true',REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:project,
  REALITY_RELEASE_CONTROL_DB_PROJECT_REF:project,REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
  REALITY_TRANSACTIONAL_PROVIDER_ORIGIN:origin,REALITY_TRANSACTIONAL_PROVIDER_EXECUTE_TOKEN:token};
 let calls=0;
 const fetchImpl=async(url,options)=>{
  calls++;assert.equal(url,origin+'/execute');assert.equal(options.redirect,'error');
  assert.equal(options.headers.authorization,'Bearer '+token);
  assert.deepEqual(JSON.parse(options.body),{nonce:scope.attempt_nonce,payload});
  return {status:200};
 };
 const send=createPinnedPreviewTransactionalProviderTransport({env,dbProject:project,operation:'execute',fetchImpl});
 const result=await send({scope,payload});noAuthority(result);assert.equal(result.provider_outcome_verified,false);assert.equal(calls,1);
 for(const patch of [{VERCEL_ENV:'production'},{REALITY_TRANSACTIONAL_PROVIDER_TRANSPORT_ENABLED:'false'},
  {REALITY_TRANSACTIONAL_PROVIDER_INSPECT_TOKEN:'b'.repeat(64)},
  {REALITY_TRANSACTIONAL_PROVIDER_ORIGIN:'http://fixture.example.invalid'},
  {REALITY_TRANSACTIONAL_PROVIDER_ORIGIN:'https://127.0.0.1'},
  {REALITY_TRANSACTIONAL_PROVIDER_ORIGIN:origin+'/untrusted'}]){
  assert.throws(()=>createPinnedPreviewTransactionalProviderTransport({env:{...env,...patch},dbProject:project,operation:'execute',fetchImpl}),/TRANSACTIONAL_PROVIDER_TRANSPORT_/);
 }
 assert.throws(()=>createPinnedPreviewTransactionalProviderTransport({env,dbProject:'b'.repeat(20),operation:'execute',fetchImpl}),/TRANSACTIONAL_PROVIDER_TRANSPORT_/);
 assert.equal(calls,1);
});
test('archived complete signed evidence survives JSON persistence and rejects tampering without fresh authority',async t=>{
 const scope=createScope();
 await withFixture(t,{scopes:[scope]},async f=>{
  assert.equal((await publish(f,scope)).status,200);
  const reviewed=await review(f,scope);
  assert.equal(reviewed.status,'PROVIDER_EFFECT_COMMITTED_VERIFIED');
  const stored=JSON.parse(JSON.stringify(reviewed));
  const args={scope,observations:stored.signed_provider_observations,trustedPublicKey:f.publicKey,
   expectedKeySha256:reviewed.provider_key_sha256,expectedReceiptSha256s:reviewed.provider_observation_receipt_sha256s};
  const proof=verifyArchivedProviderReviewEvidence(args);
  assert.equal(proof.status,'ARCHIVED_PROVIDER_REVIEW_SIGNATURES_VERIFIED');
  assert.equal(proof.historical_provider_signatures_verified,true);
  assert.equal(proof.current_provider_observation_verified,false);
  assert.equal(proof.provider_outcome_verified,false);noAuthority(proof);
  const tampered=JSON.parse(JSON.stringify(args.observations));tampered[0].envelope.receipt.effect_count=0;
  for(const patch of [{observations:tampered},{expectedKeySha256:providerDigest('wrong key')},
    {expectedReceiptSha256s:[providerDigest('wrong receipt'),args.expectedReceiptSha256s[1]]},
    {observations:[args.observations[0],args.observations[0]]},
    {scope:{...scope,original_work_id:'work:'+randomUUID().replaceAll('-','')}}]){
   const r=verifyArchivedProviderReviewEvidence({...args,...patch});
   assert.equal(r.status,'ARCHIVED_PROVIDER_REVIEW_EVIDENCE_UNVERIFIED');noAuthority(r);
  }
 });
});
test('stable hosted role credentials and key survive provider restart',async()=>{
 const scope=createScope(),keyPair=generateKeyPairSync('ed25519');
 const roleCredentials={execute:'a'.repeat(64),inspect:'b'.repeat(64),fence:'c'.repeat(64),register:'d'.repeat(64)};
 const dir=await mkdtemp(join(tmpdir(),'reality-provider-host-')),databasePath=join(dir,'provider.sqlite');let f;
 try{
  f=await createTransactionalProviderFixture({databasePath,scopes:[scope],keyPair,roleCredentials});
  assert.equal((await publish(f,scope)).status,200);const key=f.publicKey,port=Number(new URL(f.url).port);
  await f.close();f=null;
  f=await createTransactionalProviderFixture({databasePath,scopes:[scope],keyPair,roleCredentials,port});
  assert.deepEqual(f.credentials,roleCredentials);assert.equal(f.publicKey,key);
  assert.equal((await review(f,scope)).status,'PROVIDER_EFFECT_COMMITTED_VERIFIED');assert.equal(f.count(),1);
  await assert.rejects(createTransactionalProviderFixture({databasePath,scopes:[scope],keyPair,roleCredentials:{...roleCredentials,fence:roleCredentials.inspect}}),/FIXTURE_STABLE_ROLE_CONFIGURATION_INVALID/);
 }finally{if(f)await f.close();await rm(dir,{recursive:true,force:true})}
});

test('existing reviewer archives signed evidence only against exact typed claim and refuses tampered bytes',async t=>{
 const scope=createScope(),project='a'.repeat(20),publisherWorkerRunId=randomUUID(),reviewWorkerRunId=randomUUID(),
  investigationReceiptSha256=providerDigest('recorded investigation');
 await withFixture(t,{scopes:[scope]},async f=>{
  assert.equal((await publish(f,scope)).status,200);
  const observed=await review(f,scope,{publisherWorkerRunId,reviewWorkerRunId,investigationReceiptSha256});
  const claim={status:'SIGNED_CONTINUITY_PROVIDER_REVIEW_CLAIMED',incident_id:randomUUID(),claim_id:randomUUID(),
   event_id:randomUUID(),owner_id:scope.owner_id,shift_id:scope.shift_id,original_work_id:scope.original_work_id,
   publisher_worker_run_id:publisherWorkerRunId,worker_run_id:reviewWorkerRunId,
   investigation_receipt_sha256:investigationReceiptSha256,provider_key_sha256:observed.provider_key_sha256,
   execution_authorized:false,original_job_completed:false,production_changed:false};
  let calls=0;
  const args={db:{strictSecrets:true,secretKey:'fixture-not-live',project},
   env:{VERCEL_ENV:'preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project},
   claim,review:observed,scope,trustedPublicKey:f.publicKey,
   call:async(_db,name,p)=>{
    calls++;assert.equal(name,'reality_record_claimed_provider_review_evidence_v1');
    assert.equal(p.p_claim_id,claim.claim_id);assert.equal(p.p_event_id,claim.event_id);
    assert.deepEqual(p.p_evidence.signed_provider_observations,observed.signed_provider_observations);
    return {status:'SIGNED_PROVIDER_EVIDENCE_ARCHIVED_NOT_QUALIFIED',
     incident_id:p.p_incident_id,claim_id:p.p_claim_id,event_id:p.p_event_id,worker_run_id:p.p_worker_run_id,
     provider_observation_evidence_sha256:providerDigest(JSON.stringify(p.p_evidence)),provider_observation_evidence:p.p_evidence,
     provider_outcome_verified:false,provider_nonexecution_verified:false,execution_authorized:false,
     replay_authorized:false,new_attempt_authorized:false,original_job_completed:false,installation_authorized:false,production_changed:false};
   }};
  const result=await archiveClaimedProviderReviewEvidence(args);
  assert.equal(result.status,'SIGNED_PROVIDER_EVIDENCE_ARCHIVED_NOT_QUALIFIED');noAuthority(result);
  assert.equal(result.provider_outcome_verified,false);
  const forged=JSON.parse(JSON.stringify(observed));forged.signed_provider_observations[0].envelope.receipt.effect_count=0;
  for(const patch of [{review:forged},{claim:{...claim,worker_run_id:publisherWorkerRunId}},{claim:{...claim,provider_key_sha256:providerDigest('wrong key')}}]){
   const blocked=await archiveClaimedProviderReviewEvidence({...args,...patch});
   assert.equal(blocked.status,'SIGNED_PROVIDER_REVIEW_ARCHIVE_UNVERIFIED');noAuthority(blocked);
  }
  assert.equal(calls,1);
 });
});

test('existing signed reviewer selects provider readback from typed claim without GitHub or execution',async t=>{
 const scope=createScope(),project='a'.repeat(20),publisherWorkerRunId=randomUUID(),reviewWorkerRunId=randomUUID(),
  investigationReceiptSha256=providerDigest('recorded investigation');
 await withFixture(t,{scopes:[scope]},async f=>{
  assert.equal((await publish(f,scope)).status,200);
  const known=await review(f,scope);
  const claim={status:'SIGNED_CONTINUITY_PROVIDER_REVIEW_CLAIMED',incident_id:randomUUID(),claim_id:randomUUID(),
   event_id:randomUUID(),owner_id:scope.owner_id,shift_id:scope.shift_id,original_work_id:scope.original_work_id,
   publisher_worker_run_id:publisherWorkerRunId,worker_run_id:reviewWorkerRunId,
   reviewer:'Independent',reviewer_function_id:'independent',provider_scope:scope,
   source_ref:'connector:'+scope.provider_id+':'+scope.effect_id,continuity_head_sha256:providerDigest('head'),continuity_revision:7,
   investigation_receipt_sha256:investigationReceiptSha256,provider_key_sha256:known.provider_key_sha256,
   execution_authorized:false,replay_authorized:false,new_attempt_authorized:false,
   installation_authorized:false,original_job_completed:false,production_changed:false};
  const origin='https://fixture.example.invalid';
  const env={VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
   REALITY_TRANSACTIONAL_PROVIDER_TRANSPORT_ENABLED:'true',REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:project,
   REALITY_RELEASE_CONTROL_DB_PROJECT_REF:project,REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
   REALITY_TRANSACTIONAL_PROVIDER_ID:scope.provider_id,REALITY_TRANSACTIONAL_PROVIDER_PUBLIC_KEY_PEM:f.publicKey,
   REALITY_TRANSACTIONAL_PROVIDER_ORIGIN:origin,REALITY_TRANSACTIONAL_PROVIDER_INSPECT_TOKEN:f.credentials.inspect};
  let reads=0,archives=0,stored;
  const args={db:{strictSecrets:true,secretKey:'fixture-not-live',project},env,shiftId:scope.shift_id,
   workerRunId:reviewWorkerRunId,reviewEventId:claim.event_id,
   rolesBuilder:()=>({roles:[{employee_name:'Independent',function_id:'independent'}]}),
   readSource:async()=>{throw Error('NO_GITHUB_PATH_PERMITTED')},
   fetchImpl:async(url,options)=>{
    reads++;assert.equal(url,origin+'/inspect');assert.equal(options.redirect,'error');
    return fetch(f.url+'/inspect',options);
   },
   call:async(_db,name,p)=>{
    if(name==='reality_claim_shift_continuity_independent_review_v1'){
     assert.equal(p.p_event_id,claim.event_id);return claim;
    }
    if(name==='reality_read_claimed_provider_decision_evidence_v1'){
     assert.equal(p.p_claim_id,claim.claim_id);
     return {status:'EXACT_ARCHIVED_PROVIDER_DECISION_EVIDENCE_READ_BACK',read_only:true,
      incident_id:claim.incident_id,claim_id:claim.claim_id,worker_run_id:claim.worker_run_id,event_id:claim.event_id,
      publisher_worker_run_id:claim.publisher_worker_run_id,investigation_receipt_sha256:claim.investigation_receipt_sha256,
      provider_key_sha256:claim.provider_key_sha256,provider_scope:claim.provider_scope,
      continuity_head_sha256:claim.continuity_head_sha256,continuity_revision:claim.continuity_revision,
      ppf_frozen_effect_expectation:{schema:'reality-frozen-provider-effect-expectation-v1',
       expected_state:'COMMITTED',expected_effect_count:1,condition:'EXACT_RESERVED_EFFECT_ON_APPROVED_PAYLOAD',
       not_a_model_forecast:true},ppf_reserved_at:'2000-01-01T00:00:00Z',
      provider_observation_evidence_sha256:providerDigest(JSON.stringify(stored)),provider_observation_evidence:stored,
      provider_outcome_verified:false,execution_authorized:false,replay_authorized:false,new_attempt_authorized:false,
      original_job_completed:false,production_changed:false};
    }
    if(name==='reality_record_claimed_provider_decision_evidence_v1')return decisionArchiveResponse(p,claim);
    if(name==='reality_prepare_claimed_provider_transition_v1')return transitionPreparationResponse(p,claim,'COMMITTED',true);
    assert.equal(name,'reality_record_claimed_provider_review_evidence_v1');archives++;
    assert.equal(p.p_claim_id,claim.claim_id);stored=p.p_evidence;
    return {status:'SIGNED_PROVIDER_EVIDENCE_ARCHIVED_NOT_QUALIFIED',
     incident_id:p.p_incident_id,claim_id:p.p_claim_id,event_id:p.p_event_id,worker_run_id:p.p_worker_run_id,
     provider_observation_evidence_sha256:providerDigest(JSON.stringify(p.p_evidence)),provider_observation_evidence:p.p_evidence,
     provider_outcome_verified:false,provider_nonexecution_verified:false,execution_authorized:false,
     replay_authorized:false,new_attempt_authorized:false,original_job_completed:false,installation_authorized:false,production_changed:false};
   }};
  const result=await advanceOneShiftContinuityIndependentReview(args);
  assert.equal(result.status,'SIGNED_PROVIDER_EVIDENCE_ARCHIVED_NOT_QUALIFIED');noAuthority(result);
  assert.equal(result.provider_outcome_verified,false);assert.equal(reads,4);assert.equal(archives,1);
  assert.equal(result.provider_decision.status,'PROVIDER_COMMITTED_SETTLEMENT_QUALIFICATION_REQUIRED');noAuthority(result.provider_decision);
  assert.equal(result.provider_decision.transition_evidence.observed_post_state,'COMMITTED');
  assert.equal(result.provider_decision.transition_evidence.settlement_disposition,'SETTLEMENT_PENDING_VERIFICATION');
  assert.equal(result.provider_decision.transition_evidence.settlement_receipt_issued,false);
  assert.equal(result.provider_decision.transition_evidence.verified_learning_eligible,false);
  assert.equal(result.provider_decision.ppf_effect_comparison.status,'FROZEN_EFFECT_EXPECTATION_MATCHED_INDEPENDENT_OBSERVATION');
  assert.equal(result.provider_decision.ppf_effect_comparison.expectation_ref,claim.provider_scope.reservation_receipt_sha256);
  assert.equal(result.provider_decision.ppf_effect_comparison.not_a_model_forecast,true);
  assert.equal(result.provider_decision.ppf_effect_comparison.execution_authorized,false);
  assert.equal(result.provider_decision.final_loop_transition.next_qualified_action,'QUALIFY_PROVIDER_NEUTRAL_ORIGINAL_SETTLEMENT');
  assert.equal(result.next_action,'QUALIFY_PROVIDER_NEUTRAL_ORIGINAL_SETTLEMENT');
  assert.equal(result.provider_decision.final_loop_transition.execution_authorized,false);
  assert.match(result.provider_decision.final_loop_transition.durable_transition_preparation_sha256,/^sha256:[a-f0-9]{64}$/);
  const wrong=await advanceOneShiftContinuityIndependentReview({...args,env:{...env,REALITY_TRANSACTIONAL_PROVIDER_PUBLIC_KEY_PEM:generateKeyPairSync('ed25519').publicKey.export({type:'spki',format:'pem'})}});
  assert.equal(wrong.status,'SIGNED_PROVIDER_REVIEW_OBSERVATION_UNAVAILABLE');assert.equal(reads,4);assert.equal(archives,1);
  const missing=await advanceOneShiftContinuityIndependentReview({...args,fetchImpl:async()=>{throw Error('TRANSPORT_DROP')}});
  assert.equal(missing.status,'SIGNED_PROVIDER_REVIEW_OUTCOME_UNRESOLVED');
  assert.equal(missing.replay_authorized,false);assert.equal(archives,1);
 });
});

test('read-only HTTPS boundary harness verifies three distinct signed states without mutations or retries',async t=>{
 const {qualifyReadOnlyPreviewProvider}=await import('./fixtures/reality-transactional-provider-https-qualification-v1.js');
 const {createPublicKey}=await import('node:crypto');
 const scopes=[createScope(),createScope(),createScope()],project='a'.repeat(20);
 await withFixture(t,{scopes},async f=>{
  assert.equal((await publish(f,scopes[0])).status,200);
  assert.equal((await fence(f,scopes[1])).status,200);
  const scenarios=scopes.map((scope,i)=>({scope,expected_state:['COMMITTED','FENCED_UNCOMMITTED','IN_FLIGHT_UNCERTAIN'][i]}));
  const origin='https://isolated-provider.example.invalid';
  const env={VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
   REALITY_TRANSACTIONAL_PROVIDER_TRANSPORT_ENABLED:'true',REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:project,
   REALITY_RELEASE_CONTROL_DB_PROJECT_REF:project,REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
   REALITY_TRANSACTIONAL_PROVIDER_ID:scopes[0].provider_id,REALITY_TRANSACTIONAL_PROVIDER_PUBLIC_KEY_PEM:f.publicKey,
   REALITY_TRANSACTIONAL_PROVIDER_ORIGIN:origin,REALITY_TRANSACTIONAL_PROVIDER_INSPECT_TOKEN:f.credentials.inspect};
  let calls=0;
  const args={env,dbProject:project,scenarios,
   expectedKeySha256:providerDigest(createPublicKey(f.publicKey).export({format:'der',type:'spki'})),
   fetchImpl:async(url,options)=>{
    calls++;assert.equal(url,origin+'/inspect');assert.equal(options.redirect,'error');
    return fetch(f.url+'/inspect',options);
   }};
  const result=await qualifyReadOnlyPreviewProvider(args);
  assert.equal(result.status,'READ_ONLY_HTTPS_PROVIDER_BOUNDARY_QUALIFIED');
  assert.equal(result.inspection_calls,6);assert.equal(calls,6);noAuthority(result);
  assert.deepEqual(result.observed.map(x=>x.terminal_outcome_observed),[true,true,false]);
  assert.equal(f.count(),1);
  const wrongKey=await qualifyReadOnlyPreviewProvider({...args,expectedKeySha256:providerDigest('wrong key')});
  assert.equal(wrongKey.status,'LIVE_PROVIDER_BOUNDARY_UNQUALIFIED');assert.equal(calls,6);
  let drops=0;
  const unavailable=await qualifyReadOnlyPreviewProvider({...args,fetchImpl:async()=>{drops++;throw Error('NETWORK_UNAVAILABLE')}});
  assert.equal(unavailable.status,'LIVE_PROVIDER_BOUNDARY_UNQUALIFIED');assert.equal(drops,1);noAuthority(unavailable);
  const wrongState=await qualifyReadOnlyPreviewProvider({...args,scenarios:[{scope:scopes[0],expected_state:'IN_FLIGHT_UNCERTAIN'},{scope:scopes[1],expected_state:'FENCED_UNCOMMITTED'},{scope:scopes[2],expected_state:'COMMITTED'}]});
  assert.equal(wrongState.status,'LIVE_PROVIDER_BOUNDARY_UNQUALIFIED');noAuthority(wrongState);assert.equal(calls,7);
  assert.equal(f.count(),1);
 });
});

test('decision qualification uses canonical archive plus fresh independent evidence, never a successor warrant',async t=>{
 const {qualifyClaimedProviderDecision}=await import('../src/reality-shift-continuity-independent-review-v1.js');
 const scope=createScope(),next={...scope,attempt_nonce:randomUUID()},publisherWorkerRunId=randomUUID(),reviewWorkerRunId=randomUUID(),
 investigationReceiptSha256=providerDigest('recorded investigation');
 await withFixture(t,{scopes:[scope,next]},async f=>{
  assert.equal((await fence(f,scope)).status,200);
  const observed=await review(f,scope,{publisherWorkerRunId,reviewWorkerRunId,investigationReceiptSha256});
  const claim={status:'SIGNED_CONTINUITY_PROVIDER_REVIEW_CLAIMED',incident_id:randomUUID(),claim_id:randomUUID(),
   event_id:randomUUID(),owner_id:scope.owner_id,shift_id:scope.shift_id,original_work_id:scope.original_work_id,
   source_ref:'connector:'+scope.provider_id+':'+scope.effect_id,
   provider_scope:scope,publisher_worker_run_id:publisherWorkerRunId,worker_run_id:reviewWorkerRunId,
   investigation_receipt_sha256:investigationReceiptSha256,provider_key_sha256:observed.provider_key_sha256,
   continuity_head_sha256:providerDigest('head'),continuity_revision:7,
   execution_authorized:false,replay_authorized:false,new_attempt_authorized:false};
  const evidence={schema:'reality-archived-provider-review-evidence-v1',provider_scope:scope,
   publisher_worker_run_id:publisherWorkerRunId,review_worker_run_id:reviewWorkerRunId,
   investigation_receipt_sha256:investigationReceiptSha256,provider_key_sha256:observed.provider_key_sha256,
   signed_provider_observations:observed.signed_provider_observations,
   provider_observation_receipt_sha256s:observed.provider_observation_receipt_sha256s};
  const archiveDigest=providerDigest(JSON.stringify(evidence));
  const row={status:'EXACT_ARCHIVED_PROVIDER_DECISION_EVIDENCE_READ_BACK',read_only:true,
   incident_id:claim.incident_id,claim_id:claim.claim_id,worker_run_id:reviewWorkerRunId,event_id:claim.event_id,
   publisher_worker_run_id:publisherWorkerRunId,investigation_receipt_sha256:investigationReceiptSha256,
   provider_key_sha256:claim.provider_key_sha256,provider_scope:scope,continuity_head_sha256:claim.continuity_head_sha256,
   continuity_revision:7,provider_observation_evidence_sha256:archiveDigest,provider_observation_evidence:evidence,
   provider_outcome_verified:false,execution_authorized:false,replay_authorized:false,new_attempt_authorized:false,
   original_job_completed:false,production_changed:false};
  let reads=0;const args={claim,archiveDigest,trustedPublicKey:f.publicKey,
   call:async(_db,name,p)=>name==='reality_record_claimed_provider_decision_evidence_v1'?decisionArchiveResponse(p,claim):name==='reality_prepare_claimed_provider_transition_v1'?transitionPreparationResponse(p,claim,'FENCED_UNCOMMITTED'):row,readProviderObservation:({challenge})=>{reads++;return inspect(f,scope,challenge)}};
  const result=await qualifyClaimedProviderDecision(args);
  assert.equal(result.status,'PROVIDER_FENCED_SUCCESSOR_QUALIFICATION_REQUIRED');
  assert.equal(result.successor_allocation_permitted,false);noAuthority(result);assert.equal(reads,2);
  const t=result.transition_evidence;
  assert.equal(t.operation_key,scope.effect_id);assert.equal(t.attempt_nonce,scope.attempt_nonce);
  assert.equal(t.observed_post_state,'FENCED_UNCOMMITTED');assert.equal(t.atomic_successor_claim_required,true);
  assert.equal(t.recovery_grant_issued,false);assert.equal(t.reexecution_grant_required,true);
  assert.equal(t.verified_learning_eligible,false);
  assert.equal(result.final_loop_transition.next_qualified_action,'QUALIFY_BOUNDED_ATOMIC_SUCCESSOR_AUTHORITY');
  const {Universe}=await import('../src/reality-universe-interface-v1.js');
  const preparation=transitionPreparationResponse({p_decision_sha256:t.proof_sha256,p_incident_id:claim.incident_id,p_claim_id:claim.claim_id,p_worker_run_id:claim.worker_run_id,p_event_id:claim.event_id},claim,'FENCED_UNCOMMITTED');
  assert.equal(Universe.projectFinalLoopProviderReviewTransition({claim,evidence:t,preparation}).status,'PROVIDER_FENCED_SUCCESSOR_QUALIFICATION_REQUIRED');
  assert.equal(Universe.projectFinalLoopProviderReviewTransition({claim,evidence:t}).status,'PROVIDER_DECISION_UNCERTAIN');
  assert.equal(Universe.projectFinalLoopProviderReviewTransition({claim,evidence:t,preparation:{...preparation,preparation:{...preparation.preparation,required_transition:'QUALIFY_PROVIDER_NEUTRAL_ORIGINAL_SETTLEMENT'}}}).status,'PROVIDER_DECISION_UNCERTAIN');
  for(const patch of [{attempt_nonce:claim.event_id},{continuity_revision:0},{execution_authorized:true},{observed_post_state:'COMMITTED'},{provider_observation_receipt_sha256s:[t.proof_sha256,t.proof_sha256]}]){
   const denied=Universe.projectFinalLoopProviderReviewTransition({claim,evidence:{...t,...patch},preparation});
   assert.equal(denied.status,'PROVIDER_DECISION_UNCERTAIN');assert.equal(denied.execution_authorized,false);assert.equal(denied.verified_learning_eligible,false);
  }
  const forged=structuredClone(row);forged.provider_observation_evidence.signed_provider_observations[0].envelope.receipt.effect_count=1;
  for(const patch of [{call:async()=>forged},{call:async()=>({...row,continuity_revision:8})},{archiveDigest:providerDigest('wrong archive')}]){
   const blocked=await qualifyClaimedProviderDecision({...args,...patch});assert.equal(blocked.status,'PROVIDER_DECISION_UNCERTAIN');noAuthority(blocked);
  }
  assert.equal(reads,2);
  const unpersisted=await qualifyClaimedProviderDecision({...args,call:async(_db,name)=>name==='reality_record_claimed_provider_decision_evidence_v1'?null:row});
  assert.equal(unpersisted.status,'PROVIDER_DECISION_UNCERTAIN');noAuthority(unpersisted);
  const unavailable=await qualifyClaimedProviderDecision({...args,readProviderObservation:async()=>{throw Error('NETWORK_UNAVAILABLE')}});
  assert.equal(unavailable.status,'PROVIDER_DECISION_UNCERTAIN');noAuthority(unavailable);
  let calls=0;
  const drift=await qualifyClaimedProviderDecision({...args,call:async()=>++calls===1?row:{...row,continuity_revision:8}});
  assert.equal(drift.status,'PROVIDER_DECISION_UNCERTAIN');noAuthority(drift);
  assert.equal((await publish(f,next)).status,200); // fixture-only mutation
  const stale=await qualifyClaimedProviderDecision(args);
  assert.equal(stale.status,'PROVIDER_DECISION_UNCERTAIN');assert.equal(stale.successor_allocation_permitted,false);noAuthority(stale);
  assert.equal(f.count(),1);
 });
});

function decisionArchiveResponse(p,claim){
 const body={schema:'reality-provider-decision-evidence-v1',archive_sha256:p.p_archive_sha256,
  provider_scope:claim.provider_scope,provider_key_sha256:claim.provider_key_sha256,
  continuity_head_sha256:claim.continuity_head_sha256,continuity_revision:claim.continuity_revision,
  incident_id:p.p_incident_id,claim_id:p.p_claim_id,worker_run_id:p.p_worker_run_id,event_id:p.p_event_id,
  signed_provider_observations:p.p_observations,provider_observation_receipt_sha256s:p.p_receipts};
 return {status:'PROVIDER_DECISION_EVIDENCE_ARCHIVED_NOT_AUTHORIZED',incident_id:p.p_incident_id,claim_id:p.p_claim_id,
  worker_run_id:p.p_worker_run_id,event_id:p.p_event_id,provider_decision_evidence:body,
  provider_decision_evidence_sha256:providerDigest(JSON.stringify(body)),execution_authorized:false,replay_authorized:false,
  new_attempt_authorized:false,original_job_completed:false,production_changed:false};
}

function transitionPreparationResponse(p,claim,state,hasExpectation=false){
 const scope=claim.provider_scope,committed=state==='COMMITTED';
 const body={schema:'reality-provider-transition-preparation-v1',decision_evidence_sha256:p.p_decision_sha256,
 owner_id:scope.owner_id,shift_id:scope.shift_id,original_work_id:scope.original_work_id,source_ref:claim.source_ref,
 provider_scope:scope,continuity_head_sha256:claim.continuity_head_sha256,continuity_revision:claim.continuity_revision,
 incident_id:claim.incident_id,claim_id:claim.claim_id,worker_run_id:claim.worker_run_id,event_id:claim.event_id,
 archived_post_state:state,required_transition:committed?'QUALIFY_PROVIDER_NEUTRAL_ORIGINAL_SETTLEMENT':'QUALIFY_BOUNDED_ATOMIC_SUCCESSOR_AUTHORITY',
 additional_exact_recovery_authority_required:!committed,independent_original_acceptance_required:committed,
 provider_signature_reverification_required_before_transition:true,initial_approval_preserved:true,
 original_obligation_remains_open:true,execution_authorized:false,replay_authorized:false,new_attempt_authorized:false,
 recovery_grant_issued:false,settlement_receipt_issued:false,verified_learning_eligible:false,original_job_completed:false,production_changed:false};
 if(hasExpectation)body.ppf_effect_comparison={
  status:committed?'FROZEN_EFFECT_EXPECTATION_MATCHED_INDEPENDENT_OBSERVATION':'FROZEN_EFFECT_EXPECTATION_NOT_REALIZED',
  expectation_ref:scope.reservation_receipt_sha256,decision_evidence_ref:p.p_decision_sha256,
  expected_state:'COMMITTED',observed_state:state,expected_effect_count:1,observed_effect_count:committed?1:0,
  not_a_model_forecast:true,causal_influence_verified:false,execution_authorized:false};
 return {status:'PROVIDER_TRANSITION_PREPARATION_DURABLY_RECORDED',preparation:body,
 preparation_sha256:providerDigest(JSON.stringify(body)),execution_authorized:false,original_job_completed:false};
}
