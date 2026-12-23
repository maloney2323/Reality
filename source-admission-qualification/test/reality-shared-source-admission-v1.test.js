import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {bindExternalUniverseEvidenceQueue,EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from '../src/reality-external-universe-inquiry-queue-v1.js';
import {GITHUB_COLLECTION} from '../src/reality-isolate-github-discovery-intake-v1.js';
const sha=c=>'sha256:'+c.repeat(64);
const id=n=>'10000000-0000-4000-8000-'+String(n).padStart(12,'0');
const base={kind:'EXTERNAL_BUSINESS_OBSERVATION',event_id:id(1),owner_id:id(2),evidence_receipt_sha256:sha('a')};
const gh={...base,source_ref:GITHUB_COLLECTION}, work={...base,event_id:id(3),source_ref:'provider:reality-employee-work:'+'a'.repeat(64)};
const decision={mode:'defer',reason:'Hold on independent evidence.',next_step:'',evidence_ids:['evidence_1']};
const recorded={...gh,status:'UNIVERSE_WAKE_DECISION_RECORDED',claim_id:id(4),decision,decision_sha256:'sha256:'+createHash('sha256').update(JSON.stringify(decision)).digest('hex'),
 decision_receipt_sha256:sha('b'),basis_sha256:sha('c'),read_only:true,model_inquiry_authorized:false,
 execution_authorized:false,installation_authorized:false,external_actions_authorized:false,production_changed:false};
const checkpoint={...work,status:'UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED',snapshot_sha256:sha('e'),
 intake_signal:{packet_id:'rsp:'+'a'.repeat(32),transformation_receipt_id:'tr:'+'b'.repeat(32),raw_content_digest:sha('f')},
 read_only:true,model_inquiry_authorized:false,execution_authorized:false,installation_authorized:false,external_actions_authorized:false,production_changed:false};
const never=()=>assert.fail('No model or provider may run in this rehearsal');
const meta={topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC};
test('same shared callback handles the existing bounded GitHub receipt and the exact Work checkpoint without mixing model authority',async()=>{
 let calls=[];
 const fn=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:f=>f},review:never,selectEvidence:never,
  independentlyAdmitWork:true,exactEmployeeCheckpointOnly:true,
  invokeLedger:async(phase,p)=>{assert.equal(phase,'claim');calls.push(p.source_ref);return p.source_ref===GITHUB_COLLECTION?recorded:checkpoint;}});
 assert.equal((await fn(gh,meta)).status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.equal((await fn(work,meta)).status,'UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED');
 assert.equal((await fn({...gh,source_ref:'provider:google-calendar:unauthorized'},meta)).status,'SHARED_QUEUE_SOURCE_NOT_ADMITTED');
 assert.deepEqual(calls,[gh.source_ref,work.source_ref]);
});
test('a generic model-authorized Work lease cannot borrow the GitHub lane',async()=>{
 const fn=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:f=>f},review:never,selectEvidence:never,
  independentlyAdmitWork:true,exactEmployeeCheckpointOnly:true,
  invokeLedger:async(phase)=>{assert.equal(phase,'claim');return {...checkpoint,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
   scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true,claim_id:id(4)};}});
 assert.equal((await fn(work,meta)).status,'UNIVERSE_EVIDENCE_WAKE_NOT_ADMITTED');
});
test('mixed host requires explicit evidence-only Work and rejects a foreign receipt',async()=>{
 const q={queue:{handleNodeCallback:f=>f},invokeLedger:async()=>({...checkpoint,owner_id:id(9)}),review:never};
 assert.throws(()=>bindExternalUniverseEvidenceQueue({...q,independentlyAdmitWork:true}),/REQUIRES_EVIDENCE_ONLY_WORK/);
 const fn=bindExternalUniverseEvidenceQueue({...q,independentlyAdmitWork:true,exactEmployeeCheckpointOnly:true});
 await assert.rejects(()=>fn(work,meta),/CHECKPOINT_SCOPE_UNCONFIRMED/);
});

test('host can bind exact evidence-only Work alongside GitHub with separate native claim calls',async()=>{
 const {configureIsolatedExternalUniverse}=await import('../src/reality-isolated-external-universe-host-v1.js');
 const project='txqgqqievsttobujcsli',url='https://'+project+'.supabase.co';
 const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
  VERCEL_DEPLOYMENT_ID:'dpl_ReviewMixedFixture',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
  REALITY_PERSONAL_CHAT_SUPABASE_URL:url,REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_fixture',
  REALITY_CHAT_RECEIPT_HMAC_KEY:'synthetic-test-seal',REALITY_ISOLATE_GITHUB_DISCOVERY:'1',
  REALITY_ISOLATE_PPF_OPENAI_TRIAL_KEY:'sk-synthetic-test-key',
  REALITY_ISOLATE_PPF_OPENAI_TRIAL:JSON.stringify({owner:base.owner_id,trial:id(12),attestation:'c'.repeat(64),count_is_free:true}),
  REALITY_ISOLATE_EXACT_EMPLOYEE_REVIEW:'1',REALITY_ISOLATE_SHARED_WORK_EVIDENCE_ONLY:'1',
  REALITY_ISOLATE_EXACT_EMPLOYEE_DELIVERY:JSON.stringify({owner:base.owner_id,scope_revision:sha('d'),delivery_seed:'e'.repeat(64),expires_at:'2030-01-01T00:00:00Z'})};
 const hits=[];
 const options={env,now:()=>Date.parse('2026-12-23T00:00:00Z'),makeQueue:()=>({handleNodeCallback:f=>f,send:never}),
  readDatabase:(x)=>{assert.equal(x.user_id,base.owner_id);return {strictSecrets:true,project,url,secretKey:'fixture'};},
  fetchImpl:async(u)=>{assert.ok(u.startsWith(url+'/rest/v1/rpc/'));hits.push(u.split('/').at(-1));
   if(u.endsWith('reality_isolate_github_evidence_intake_v1'))return Response.json(recorded);
   assert.ok(!u.includes('github'));return Response.json(checkpoint);}};
 const bound=await configureIsolatedExternalUniverse(options);
 assert.equal((await bound.callback(gh,meta)).status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.equal((await bound.callback(work,meta)).status,'UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED');
 assert.equal(hits.length,2);assert.equal(hits[0],'reality_isolate_github_evidence_intake_v1');
 assert.notEqual(hits[0],hits[1]);
 const other={...JSON.parse(env.REALITY_ISOLATE_EXACT_EMPLOYEE_DELIVERY),owner:id(20)};
 await assert.rejects(configureIsolatedExternalUniverse({...options,env:{...env,
  REALITY_ISOLATE_EXACT_EMPLOYEE_DELIVERY:JSON.stringify(other)}}),/NOT_CONFIGURED/);
});
