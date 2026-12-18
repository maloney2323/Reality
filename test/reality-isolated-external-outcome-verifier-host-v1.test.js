import test from 'node:test';
import assert from 'node:assert/strict';
import {configureIsolatedIndependentOutcomeVerifier,EXTERNAL_OUTCOME_TOPIC} from '../src/reality-isolated-external-outcome-verifier-host-v1.js';

const project='txqgqqievsttobujcsli', dbUrl='https://'+project+'.supabase.co';
const now=Date.parse('2026-12-17T15:00:00Z'), digest=c=>'sha256:'+c.repeat(64);
const configA=Object.freeze({
 owner:'00000000-0000-4000-8000-000000000001',
 target:'00000000-0000-4000-8000-000000000002',
 receipt:digest('a'),
 allowance:'00000000-0000-4000-8000-000000000003',
 source_system:'business-outcomes',source_ref:'provider:business-outcomes:a',
 attestation:'a'.repeat(64),proof_url:'https://outcomes.test/a',access_token:'a-token',
 expires_at:'2026-12-17T16:00:00Z'
});
const configB=Object.freeze({...configA,target:'00000000-0000-4000-8000-000000000004',receipt:digest('b'),
 allowance:'00000000-0000-4000-8000-000000000005',source_ref:'provider:business-outcomes:b',
 attestation:'b'.repeat(64),proof_url:'https://outcomes.test/b',access_token:'b-token'});
function fixture(configured){
 const hits=[];
 const notice=c=>({owner_id:c.owner,target_observation_id:c.target,target_receipt_sha256:c.receipt});
 const basis=c=>({...notice(c),source_grant_id:c.allowance,source_system:c.source_system,source_ref:c.source_ref,
  target_claim_sha256:digest('c'),read_only:true,execution_authorized:false});
 const settings={
  env:{VERCEL_ENV:'preview',VERCEL_DEPLOYMENT_ID:'test-isolate',
   VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
   REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,REALITY_PERSONAL_CHAT_SUPABASE_URL:dbUrl,
   REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_test',REALITY_CHAT_RECEIPT_HMAC_KEY:'test-receipt-seal-value',
   REALITY_ISOLATE_INDEPENDENT_OUTCOME_VERIFIER:JSON.stringify(configured)},
  now:()=>now,readDatabase:()=>({url:dbUrl,project,secretKey:'test-db-key',strictSecrets:true}),
  makeQueue:()=>({handleNodeCallback:fn=>fn}),
  async fetchImpl(url,{headers,body}){
   const p=body&&JSON.parse(body);
   const c=[configA,configB].find(x=>p?p.p_target===x.target:x.proof_url===url);
   assert.ok(c);
   hits.push([c.target,p?.p_phase??'provider']);
   if(!p){
    assert.equal(headers.authorization,'Bearer '+c.access_token);
    return Response.json({...basis(c),schema:'reality-independent-outcome-source-readback-v1',
     source_read_authorized:true,source_receipt_sha256:digest('d'),
     verified_at:'2026-12-17T14:30:00Z',outcome_check:'MATCH'});
   }
   assert.equal(p.p_capability,c.attestation);
   assert.equal(p.p_owner,c.owner);
   assert.equal(p.p_receipt,c.receipt);
   if(p.p_phase==='target')return Response.json({...basis(c),status:'EXACT_EXTERNAL_VERIFICATION_TARGET_CURRENT',
    target_source_system:'google-calendar',target_source_ref:'provider:google-calendar:observation',target_known_at:'2026-12-17T14:00:00Z'});
   if(p.p_phase==='allowance')return Response.json({...basis(c),status:'CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE',
    source_read_authorized:true,expires_at:c.expires_at});
   if(p.p_phase==='replay')return Response.json({...basis(c),status:'EXTERNAL_OUTCOME_NO_RECORDED_VERIFICATION'});
   assert.equal(p.p_phase,'record');
   assert.equal(p.p_payload.allowance.source_grant_id,c.allowance);
   return Response.json({...p.p_payload.proof,schema:'reality-independent-external-outcome-readback-v1',
    standing:'CURRENT_VERIFIED',disposition:'CONFIRMED',verification_id:c.target,receipt_sha256:digest('e')});
  }
 };
 return {settings,hits,notice,metadata:{topicName:EXTERNAL_OUTCOME_TOPIC}};
}

test('same hosted consumer routes exact cases to separate prebound readback and allowance without selecting on notice data',async()=>{
 const {settings,hits,notice,metadata}=fixture([configA,configB]);
 const {callback}=await configureIsolatedIndependentOutcomeVerifier(settings);
 for(const bad of [{...notice(configB),target_receipt_sha256:configA.receipt},
                   {...notice(configA),owner_id:configB.target}]){
  assert.equal((await callback(bad,metadata)).status,'EXTERNAL_OUTCOME_NOTICE_NOT_ADMITTED');
 }
 assert.equal((await callback(notice(configA),{topicName:'other-topic'})).execution_authorized,false);
 assert.deepEqual(hits,[]);
 for(const c of [configA,configB]){
  const recorded=await callback(notice(c),metadata);
  assert.equal(recorded.status,'EXTERNAL_OUTCOME_VERIFICATION_RECORDED');
  assert.equal(recorded.verification_id,c.target);
  assert.equal(recorded.execution_authorized,false);
 }
 assert.deepEqual(hits,[configA,configB].flatMap(c=>['target','allowance','replay','provider','record'].map(p=>[c.target,p])));
});

test('expired bindings do not block another target, and duplicate bindings fail closed',async()=>{
 const {settings,notice,metadata,hits}=fixture([{...configA,expires_at:'2026-12-17T14:00:00Z'},configB]);
 const {callback}=await configureIsolatedIndependentOutcomeVerifier(settings);
 assert.equal((await callback(notice(configA),metadata)).status,'EXTERNAL_OUTCOME_NOTICE_NOT_ADMITTED');
 assert.equal(hits.length,0);
 assert.equal((await callback(notice(configB),metadata)).status,'EXTERNAL_OUTCOME_VERIFICATION_RECORDED');
 const duplicate=fixture([configA,{...configA,receipt:configB.receipt}]);
 await assert.rejects(configureIsolatedIndependentOutcomeVerifier(duplicate.settings),/NOT_CONFIGURED/);
});

test('existing single exact binding still verifies',async()=>{
 const {settings,notice,metadata}=fixture(configA);
 const {callback}=await configureIsolatedIndependentOutcomeVerifier(settings);
 assert.equal((await callback(notice(configA),metadata)).status,'EXTERNAL_OUTCOME_VERIFICATION_RECORDED');
});

test('a durable scored outcome can redeliver only the exact prepared recheck using the existing dedupe key',async()=>{
 const {settings,notice,metadata}=fixture({...configA,publish_forecast_rechecks:true});
 const originals=settings.fetchImpl;
 const queued=[], phases=[];
 const trigger='00000000-0000-4000-8000-000000000030';
 let recovered=false,wrongOwner=false;
 settings.makeQueue=()=>({handleNodeCallback:fn=>fn,send:async(topic,wake,{idempotencyKey})=>{
  queued.push([topic,wake,idempotencyKey]);return {messageId:'existing-key'};
 }});
 settings.fetchImpl=async(url,req)=>{
  const p=req.body&&JSON.parse(req.body);phases.push(p?.p_phase??'provider');
  if(p?.p_phase==='forecast_recheck_ready'){
   assert.deepEqual(p.p_payload,{receipt_sha256:digest('e')});
   return Response.json({status:'VERIFIER_FOLLOWUP_READY',execution_authorized:false,notice:{
    kind:'VERIFIER_RECHECK_CANDIDATE',owner_id:wrongOwner?configB.target:configA.owner,event_id:trigger,
    source_ref:'provider:business-outcomes:opaque',evidence_receipt_sha256:digest('d'),verdict_receipt_sha256:digest('e')
   }});
  }
  if(recovered&&p?.p_phase==='replay')return Response.json({...p.p_payload,status:'EXTERNAL_OUTCOME_PREVIOUSLY_VERIFIED',
   verification_id:configA.target,receipt_sha256:digest('e')});
  return originals(url,req);
 };
 const {callback}=await configureIsolatedIndependentOutcomeVerifier(settings);
 await callback(notice(configA),metadata);
 recovered=true;
 await callback(notice(configA),metadata);
 assert.equal(phases.filter(x=>x==='provider').length,1);
 assert.equal(queued.length,2);
 assert.deepEqual(queued[1],queued[0]);
 assert.equal(queued[0][2],'verifier-recheck:'+trigger+':'+digest('e'));
 wrongOwner=true;
 await assert.rejects(callback(notice(configA),metadata),/VERIFIER_FOLLOWUP_SCOPE_UNCONFIRMED/);
 assert.equal(queued.length,2);
});
