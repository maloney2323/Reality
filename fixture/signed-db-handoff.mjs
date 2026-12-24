import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash,generateKeyPairSync,sign} from 'node:crypto';
import {verifyIndependentWorkReviewTransport} from './reality-independent-work-review-transport-proof-v1.mjs';
import {bindExactWorkVerifierDispatch} from './reality-exact-work-verifier-dispatch-v1.mjs';

const row=JSON.parse(readFileSync(process.argv[2],'utf8').trim());
assert.equal(row.receipt.status,'UNIVERSE_WAKE_DECISION_RECORDED');
assert.equal(row.receipt.independently_verified,false);
assert.equal(row.receipt.execution_authorized,false);
assert.equal(row.receipt.event_id,row.original_event_id);
assert.match(row.receipt.decision_basis_archive_sha256,/^sha256:[0-9a-f]{64}$/);
assert.match(row.receipt.funded_question_basis_sha256,/^sha256:[0-9a-f]{64}$/);
assert.notEqual(row.target_observation_id,row.original_event_id);
const input=Object.fromEntries(['owner_id','original_event_id','target_observation_id','target_receipt_sha256'].map(k=>[k,row[k]]));
const hash=x=>'sha256:'+createHash('sha256').update(x).digest('hex');
const sha=c=>'sha256:'+c.repeat(64);
const {publicKey,privateKey}=generateKeyPairSync('ed25519');
const at=Date.now(), now=()=>at;
const profile={owner_id:row.owner_id,environment:'preview',region:'iad1',source_ref:'provider:reality-independent-work-review:'+'a'.repeat(64),
 work_deployment_id:'dpl_Rehearsal123',verifier_deployment_id:'dpl_SeparateVerifier123',
 inventory_sha256:sha('b'),manifest_sha256:sha('c'),readiness_sha256:sha('d'),
 proof_url:'https://verifier.example.invalid/identity',transport_probe_token:'fixture-only',
 probe_public_key:publicKey.export({type:'spki',format:'pem'}),expires_at:new Date(at+180000).toISOString()};
const expected={...profile,donor_origin:'https://archive.example.invalid',work_origin:'https://work.example.invalid',
 ledger_origin:'https://ledger.example.invalid',probe_key_sha256:hash(publicKey.export({type:'spki',format:'der'}))};
const noData=(url,r,{damage=false}={})=>{
 assert.equal(r.method,'HEAD');assert.ok(!r.body);
 const nonce=r.headers['x-reality-work-review-challenge'],ts=String(Math.floor(at/1000));
 const mode='independent-work-review-exact-read-v1';
 const packet=['reality-independent-work-review-transport-proof-v1',nonce,url,profile.source_ref,mode,ts,'no-record-read'].join('\n');
 const signature=sign(null,Buffer.from(packet),privateKey).toString('hex');
 const response=new Response(null,{status:204,headers:{
  'x-reality-work-review-capability':mode,'x-reality-work-review-challenge':nonce,'x-reality-work-review-source':profile.source_ref,
  'x-reality-work-review-no-record-read':'true','x-reality-work-review-issued-at':ts,
  'x-reality-work-review-signature':damage?'0'.repeat(128):signature}});
 Object.defineProperty(response,'url',{value:url});return response;
};
assert.equal(await verifyIndependentWorkReviewTransport({profile,expected,now,fetchImpl:(u,r)=>noData(u,r,{damage:true})}),null);
const signatureProof=await verifyIndependentWorkReviewTransport({profile,expected,now,fetchImpl:noData});
assert.equal(signatureProof.status,'EXACT_WORK_INDEPENDENT_REVIEW_TRANSPORT_VERIFIED');
assert.equal(signatureProof.verification_authorized,false);
let allow=true, seen=[];
const route=bindExactWorkVerifierDispatch({profile,verifiedTransport:signatureProof,now,
 invokeIssuer:async r=>{
  assert.deepEqual(r,{p_owner:row.owner_id,p_original:row.original_event_id,p_target:row.target_observation_id,
   p_target_receipt:row.target_receipt_sha256});
  if(!allow)return null;
  return {status:'EXACT_WORK_VERIFIER_SCOPE_RECORDED',owner_id:row.owner_id,target_observation_id:row.target_observation_id,
   target_receipt_sha256:row.target_receipt_sha256,source_ref:profile.source_ref,readiness_sha256:profile.readiness_sha256,
   probe_receipt_sha256:signatureProof.probe_receipt_sha256,source_grant_id:'66666666-6666-4666-8666-666666666666',
   read_only:true,execution_authorized:false,independently_qualified:false,expires_at:profile.expires_at};
 },
 getVercelOidcToken:async()=> 'fixture.header.signature',
 fetchImpl:async(url,r)=>{
  assert.equal(r.headers['Vqs-Deployment-Id'],profile.verifier_deployment_id);
  assert.deepEqual(JSON.parse(r.body),{owner_id:row.owner_id,target_observation_id:row.target_observation_id,target_receipt_sha256:row.target_receipt_sha256});
  seen.push(r.headers['Vqs-Idempotency-Key']);
  const out=new Response('{"messageId":"msg_fixtureaccepted"}',{status:201,headers:{'content-type':'application/json'}});
  Object.defineProperty(out,'url',{value:url});return out;
 }});
assert.equal((await route({...input,endpoint:'https://wrong.example.invalid'})).status,'WAITING_FOR_SEPARATE_SOURCE');
const first=await route(input);const replay=await route(input);
assert.equal(first.status,'EXACT_INDEPENDENT_WORK_REVIEW_ENQUEUED');
assert.equal(first.verification_received,false);
assert.equal(first.independently_verified,false);
assert.equal(first.execution_authorized,false);
assert.deepEqual(first,replay);
assert.equal(seen.length,2);
assert.equal(seen[0],seen[1]);
allow=false;
assert.equal((await route(input)).status,'WAITING_FOR_SEPARATE_SOURCE');
assert.equal(seen.length,2);
process.stdout.write('Native decision readback accepted by signed verifier dispatch fixture; no verdict or learning was produced.\n');
const {bindFundedWorkAdaptive}=await import('./funded-worker.after.mjs');
let entryCount=0;
const nativeRetry=bindFundedWorkAdaptive({
 discoveryOnly:false,apiKey:'test-only',now,
 readFundedClaim:async()=>({status:'FUNDED_DISCOVERY_RECOVERED',receipt:row.receipt}),
 stimulate:async ({claimExact})=>{
  const r=await claimExact();
  assert.equal(r.event_id,row.original_event_id);
  assert.match(r.decision_basis_archive_sha256,/^sha256:[a-f0-9]{64}$/);
  return {status:r.status,decision_receipt_sha256:r.decision_receipt_sha256,recovered:true,execution_authorized:false};
 },
 ledgerPorts:async()=>assert.fail('retry must not reopen reads'),
 selectExisting:async()=>assert.fail('retry must not restart model'),
 reviewExisting:async()=>assert.fail('retry must not restart model'),
 reviewDraftExisting:async()=>assert.fail('retry must not restart model'),
 invokePermit:async()=>assert.fail('retry must not reserve spending'),
 stagePreShiftTarget:async r=>{
  assert.deepEqual(r,{owner_id:row.owner_id,event_id:row.original_event_id});
  return {status:'EXACT_PRE_SHIFT_VERIFIER_TARGET_STAGED',event_id:row.original_event_id,target_event_id:row.target_observation_id,
   target_evidence_receipt_sha256:row.target_receipt_sha256,verification_pending:true,independently_qualified:false,execution_authorized:false};
 },
 requestExistingIndependentReview:async x=>{entryCount++;assert.deepEqual(x,input);return route(x);}
});
const delivery={owner_id:row.owner_id,event_id:row.original_event_id,evidence_receipt_sha256:row.receipt.evidence_receipt_sha256};
const scope={owner_id:row.owner_id,trial_id:'33333333-3333-4333-8333-333333333333',
 approval_receipt_sha256:row.receipt.funded_discovery_approval_sha256};
assert.equal((await nativeRetry({scope,delivery})).independent_verification,'WAITING_FOR_SEPARATE_SOURCE');
allow=true;
const next=await nativeRetry({scope,delivery});
assert.equal(next.independent_verification,'ENQUEUED_AWAITING_VERIFIER');
assert.equal(next.independently_verified,false);assert.equal(entryCount,2);assert.equal(seen.length,3);
assert.equal(seen[0],seen[2]);
console.log('Funded worker reused the committed decision and retried only the exact signed handoff.');
const {bindIndependentExternalOutcomeReadback}=await import('./reality-independent-external-outcome-readback-v1.js');
const notice={owner_id:row.owner_id,target_observation_id:row.target_observation_id,target_receipt_sha256:row.target_receipt_sha256};
const source={...notice,source_system:'reality-independent-work-review',source_ref:profile.source_ref,
 source_grant_id:'66666666-6666-4666-8666-666666666666',target_claim_sha256:sha('f'),
 read_only:true,execution_authorized:false};
const target={...notice,status:'EXACT_EXTERNAL_VERIFICATION_TARGET_CURRENT',read_only:true,execution_authorized:false,
 target_claim_sha256:sha('f'),target_source_system:'reality-qualification',
 target_source_ref:'provider:reality-qualification:synthetic',target_known_at:new Date(at-3000).toISOString()};
let revoked=false,sourceReads=0,changeDuringRead=false;
const verifier=bindIndependentExternalOutcomeReadback({now,
 ledger:{query:async (_sql,args)=>{assert.deepEqual(args,Object.values(notice));return {rows:[{value:target}]};}},
 readCurrentAllowance:async()=>revoked?null:{...source,status:'CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE',
 source_read_authorized:true,expires_at:new Date(at+30000).toISOString()},
 sourceReaders:new Map([[source.source_system,async packet=>{
  sourceReads++;assert.equal(packet.target_claim_sha256,source.target_claim_sha256);
  if(changeDuringRead)revoked=true;
  return {...source,schema:'reality-independent-source-assessment-v1',reason:'SOURCE_INCONCLUSIVE',assessed_at:new Date(at-1000).toISOString()};
 }]]),recordUnderAllowance:async()=>assert.fail('an inconclusive result or revoked source cannot write a result')});
assert.deepEqual(await verifier(notice),{status:'EXTERNAL_OUTCOME_NOT_ESTABLISHED',execution_authorized:false,reason:'SOURCE_INCONCLUSIVE'});
changeDuringRead=true;
assert.equal((await verifier(notice)).status,'EXTERNAL_OUTCOME_READ_BASIS_CHANGED');
assert.equal((await verifier(notice)).status,'EXTERNAL_OUTCOME_SOURCE_NOT_AUTHORIZED');
assert.equal(sourceReads,2);
console.log('Verifier receiver withheld inconclusive evidence and stopped after revocation; no verification receipt or learning was written.');
