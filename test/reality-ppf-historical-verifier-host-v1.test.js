import test from 'node:test';
import assert from 'node:assert/strict';
import {configureIsolatedIndependentOutcomeVerifier,EXTERNAL_OUTCOME_TOPIC} from '../src/reality-isolated-external-outcome-verifier-host-v1.js';
import {readIsolatedPpfHistoricalSourceReview} from '../src/reality-isolated-rehearsal-review-v1.js';
import {bindExternalUniverseEvidenceQueue,EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from '../src/reality-external-universe-inquiry-queue-v1.js';

const owner='a0000000-0000-4000-8000-000000000001';
const target='a0000000-0000-4000-8000-000000000002';
const receiptGrant='a0000000-0000-4000-8000-000000000003';
const consent='a0000000-0000-4000-8000-000000000004';
const verificationId='a0000000-0000-4000-8000-000000000005';
const h=c=>'sha256:'+c.repeat(64);
const project='txqgqqievsttobujcsli',url='https://'+project+'.supabase.co';
const deploy='dpl_HistoricalScopeFixture',revision='c'.repeat(40);
const github='https://api.github.com/repos/maloney2323/Reality/actions';
const sourceRef='provider:github-actions:maloney2323/Reality:1234:1:5678:'+'b'.repeat(40);
const at=Date.parse('2026-12-18T22:00:00Z'),now=()=>at,date=z=>new Date(at+z).toISOString();
function fixture(){
 const m={
  schema:'reality-ppf-historical-source-review-v1',owner_id:owner,preview_revision:revision,
  preview_deployment_id:deploy,staged_at:date(-15000),review_expires_at:date(900000),
  ledger:{source_system:'reality-continuity-ledger',project:'continuity-benchmark',original_work_id:'work:'+'e'.repeat(32),
   source_review_attempt_id:target,source_proof_sha256:h('a'),source_ref:'https://github.com/maloney2323/Reality/issues/114',
   obligation_recorded_at:date(-60000),source_review_recorded_at:date(-45000)},
  outcome:{source_system:'github-actions',repository:'maloney2323/Reality',run_id:'1234',run_attempt:1,
   job_id:'5678',revision:'b'.repeat(40),earliest_outcome_at:date(-30000)}
 };
 const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
  VERCEL_GIT_COMMIT_SHA:revision,VERCEL_DEPLOYMENT_ID:deploy,
  REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,REALITY_PERSONAL_CHAT_SUPABASE_URL:url,
  REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_fixture',REALITY_CHAT_RECEIPT_HMAC_KEY:'long-lived-disposable-test-only',
  REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF:project,REALITY_RELIABILITY_BENCHMARK_PROJECT_REF:project,
  REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL:url,REALITY_UNIVERSE_PERSISTENCE_KEY:'mock-only-isolate-service',
  REALITY_ISOLATE_PPF_HISTORICAL_SOURCE_REVIEW:JSON.stringify(m)
 };
 const scope=readIsolatedPpfHistoricalSourceReview({env,session:{config:{url},user_id:owner},now});
 const fp=scope.outcome_scope.scope_fingerprint;
 env.REALITY_ISOLATE_PPF_HISTORICAL_SOURCE_ACCESS=JSON.stringify({
  qualification_deployment_id:deploy,qualification_revision:revision,
  acceptance:{scope_fingerprint:fp,existing_independent_verifier_only:true}});
 const link={owner,target,receipt:h('b'),allowance:receiptGrant,source_system:'github-actions',
  source_ref:sourceRef,attestation:'d'.repeat(64),expires_at:date(600000),
  access_token:'fixture-github-read',github_expected_conclusion:'success',historical_ppf_acceptance:true};
 env.REALITY_ISOLATE_INDEPENDENT_OUTCOME_VERIFIER=JSON.stringify(link);
 const notice={owner_id:owner,target_observation_id:target,target_receipt_sha256:link.receipt};
 const noAuthority={read_only:true,performed_source_read:false,execution_authorized:false,
  installation_authorized:false,original_reopened:false,production_changed:false};
 let historicalGrant='AVAILABLE',targetExists=false,revokeOnProof=false,providerReads=0,saves=0,saved;
 const phases=[];
 const targetSource='provider:reality-continuity-ledger:fixture-pre-outcome';
 const allowance={...notice,read_only:true,execution_authorized:false,source_read_authorized:true,
  status:'CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE',source_grant_id:receiptGrant,
  target_claim_sha256:h('9'),source_system:'github-actions',source_ref:sourceRef,expires_at:date(500000)};
 const args={env,now,makeQueue:()=>({handleNodeCallback:f=>f,send:()=>assert.fail('historical acceptance must not dispatch a wake')}),
  readDatabase:()=>({strictSecrets:true,project,url,secretKey:'mock-only-isolate-service'}),
  fetchImpl:async(u,o)=>{
   if(u===github+'/jobs/5678'){
    providerReads++;
    assert.equal(o.method,'GET');
    if(revokeOnProof)historicalGrant='REVOKED';
    return Response.json({id:5678,run_id:1234,run_attempt:1,run_url:github+'/runs/1234',
     head_sha:'b'.repeat(40),name:'independent-original-acceptance',status:'completed',conclusion:'success',
     started_at:date(-35000),completed_at:date(-30000)});
   }
   if(u===url+'/rest/v1/rpc/reality_isolate_ppf_historical_source_grant_v1'){
    const r=JSON.parse(o.body);
    assert.equal(r.p_scope,fp);assert.equal(r.p_kind,'acceptance');assert.equal(r.p_action,'read');
    return Response.json({...noAuthority,status:historicalGrant,owner_id:owner,review_fingerprint:scope.scope_fingerprint,
     scope_fingerprint:fp,qualification_deployment_id:deploy,qualification_revision:revision,source_kind:'acceptance',
     grant_id:historicalGrant==='CURRENT'?consent:null,expires_at:date(400000)});
   }
   assert.equal(u,url+'/rest/v1/rpc/reality_isolate_ppf_historical_outcome_v1','historical verifier must not fall back to the unfenced RPC');
   const a=JSON.parse(o.body);
   assert.equal(a.p_scope,fp);assert.equal(a.p_grant,consent);
   assert.equal(a.p_target,target);assert.equal(a.p_receipt,link.receipt);
   phases.push(a.p_phase);
   if(historicalGrant!=='CURRENT'||!targetExists)return Response.json(null);
   if(a.p_phase==='target')return Response.json({...notice,read_only:true,execution_authorized:false,
    status:'EXACT_EXTERNAL_VERIFICATION_TARGET_CURRENT',target_claim_sha256:h('9'),
    target_source_system:'reality-continuity-ledger',target_source_ref:targetSource,target_known_at:date(-50000)});
   if(a.p_phase==='allowance')return Response.json(allowance);
   if(a.p_phase==='replay')return Response.json({...allowance,
    status:saved?'EXTERNAL_OUTCOME_PREVIOUSLY_VERIFIED':'EXTERNAL_OUTCOME_NO_RECORDED_VERIFICATION',
    ...(saved?{verification_id:verificationId,receipt_sha256:h('8')}:{})});
   assert.equal(a.p_phase,'record');
   assert.deepEqual(a.p_payload.allowance,allowance);
   assert.equal(a.p_payload.proof.outcome_check,'MATCH');
   saves++;saved=true;
   return Response.json({...a.p_payload.proof,standing:'CURRENT_VERIFIED',disposition:'CONFIRMED',
    schema:'reality-independent-external-outcome-readback-v1',verification_id:verificationId,receipt_sha256:h('8')});
  }};
 return {args,notice,link,env,phases,counters:()=>[providerReads,saves],
  approve:()=>{historicalGrant='CURRENT';},revoke:()=>{historicalGrant='REVOKED';},
  supplySyntheticAdmittedClaim:()=>{targetExists=true;},revokeDuringProof:()=>{revokeOnProof=true;}};
}
const meta={topicName:EXTERNAL_OUTCOME_TOPIC};
test('actual verifier host requires the separate historical grant and an eligible native target; no chronology becomes a claim',async()=>{
 const f=fixture();
 const host=await configureIsolatedIndependentOutcomeVerifier(f.args);
 assert.equal((await host.callback(f.notice,meta)).status,'EXTERNAL_OUTCOME_TARGET_UNVERIFIED');
 assert.deepEqual(f.phases,[]);
 f.approve();
 assert.equal((await host.callback(f.notice,meta)).status,'EXTERNAL_OUTCOME_TARGET_UNVERIFIED');
 assert.deepEqual(f.phases,['target']);
 assert.deepEqual(f.counters(),[0,0]);
});
test('actual host routes every historical verifier phase through the current independent grant and recovers only one receipt',async()=>{
 const f=fixture();
 f.approve();
 // Explicit synthetic fixture claim, not a substitute for an actual
 // historical business proposition or a measured transfer result.
 f.supplySyntheticAdmittedClaim();
 const host=await configureIsolatedIndependentOutcomeVerifier(f.args);
 const done=await host.callback(f.notice,meta);
 assert.equal(done.status,'EXTERNAL_OUTCOME_VERIFICATION_RECORDED');
 assert.equal(done.receipt_sha256,h('8'));
 assert.equal((await host.callback(f.notice,meta)).recovered,true);
 assert.deepEqual(f.counters(),[1,1]);
 assert.ok(f.phases.includes('record'));
 f.revoke();
 assert.equal((await host.callback(f.notice,meta)).status,'EXTERNAL_OUTCOME_TARGET_UNVERIFIED');
 assert.deepEqual(f.counters(),[1,1]);
});
test('actual host withholds a provider reply when the acceptance grant is revoked during the read',async()=>{
 const f=fixture();f.approve();f.supplySyntheticAdmittedClaim();f.revokeDuringProof();
 const host=await configureIsolatedIndependentOutcomeVerifier(f.args);
 assert.equal((await host.callback(f.notice,meta)).status,'EXTERNAL_OUTCOME_NOT_ESTABLISHED');
 assert.deepEqual(f.counters(),[1,0]);
 assert.ok(!f.phases.includes('record'));
});
test('actual host denies misrouting an exact historical job into its general independent verifier or wake paths',async()=>{
 const f=fixture();
 for(const override of [{historical_ppf_acceptance:false},{publish_forecast_rechecks:true},
  {publish_correction_wakes:true},{publish_adaptive_followup:true}]){
  f.env.REALITY_ISOLATE_INDEPENDENT_OUTCOME_VERIFIER=JSON.stringify({...f.link,...override});
  await assert.rejects(configureIsolatedIndependentOutcomeVerifier(f.args),/NOT_CONFIGURED/);
 }
 assert.deepEqual(f.counters(),[0,0]);
});
test('an identity-only historical receipt cannot itself become an external Universe or standing-inquiry notice',async()=>{
 const handle=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:f=>f,
   send:()=>assert.fail('historical identity cannot publish a wake')},
  invokeLedger:()=>assert.fail('historical identity cannot become an admitted observation'),
  review:()=>assert.fail('historical identity cannot start a model inquire')});
 const result=await handle({status:'EXACT_HISTORICAL_PPF_LEDGER_READ',
  evidence_receipt_sha256:h('b'),owner_id:owner,epistemic_status:'PRE_OUTCOME_RECORD_IDENTITY_ONLY',
  causal_judgment:'NOT_ESTABLISHED',eligible_learning:false},{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC});
 assert.equal(result.status,'UNIVERSE_EXTERNAL_EVIDENCE_TOPIC_REJECTED');
});
