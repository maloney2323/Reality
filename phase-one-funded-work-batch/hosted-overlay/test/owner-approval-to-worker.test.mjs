import assert from 'node:assert/strict';
import test from 'node:test';
import {exactFundedBacklogBatchConsent} from '../src/reality-isolate-work-backlog-batch-consent-v1.js';
import {bindIsolatedApprovedWorkBatchQueue} from '../src/reality-isolated-approved-work-batch-queue-v1.js';

const hash=c=>'sha256:'+c.repeat(64);
const owner='00000000-0000-4000-8000-000000000001',trial='00000000-0000-4000-8000-000000000002';
const project='txqgqqievsttobujcsli',preview='dpl_0000000000',inventory=hash('a'),approval=hash('b'),fingerprint=hash('c');
const meta={topicName:'reality-universe-external-evidence-v1'};
const env={VERCEL_ENV:'preview',VERCEL_DEPLOYMENT_ID:preview,VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,REALITY_ISOLATE_FUNDED_WORK_BATCH:'1',REALITY_ISOLATE_WORK_BATCH_CAPABILITY:'f'.repeat(64)};
const context={user_id:owner,access_token:'x.'+Buffer.from(JSON.stringify({sub:owner,session_id:trial})).toString('base64url')+'.x'};
const db={strictSecrets:true,project,url:'https://'+project+'.supabase.co',secretKey:'fixture'};
const expires_at=new Date(Date.now()+60000).toISOString();
function fixture(){
 let invoked=[],committed=false,seen=false,sent=[];
 const host=bindIsolatedApprovedWorkBatchQueue({owner,preview,
  queue:{send:async(topic,w)=>{sent.push(w);return {messageId:'fixture'};}},
  prepareApprovedArchive:async w=>{invoked.push('archive');assert.equal(w.approval_receipt_sha256,approval);
   return {status:'ARCHIVE_SIGNED_DISPATCH_PREPARED',archive_receipt_sha256:hash('d'),dispatch_receipt_sha256:hash('e'),execution_authorized:false};},
  readNotices:async()=>{invoked.push('notices');return [];},
  publishOriginal:async()=>assert.fail('no fixture evidence'),
  funded:{
   resolve:async w=>committed&&[w.approval_receipt_sha256,w.approval_fingerprint].some(x=>x===approval||x===fingerprint)?
    {trial_id:trial,approval_receipt_sha256:approval,execution_authorized:false}:null,
   investigate:async w=>{assert.equal(w.trial_id,trial);invoked.push(seen?'recover':'reason');seen=true;
    return {status:'COLLECTIVE_INDEX_ADVISORY_UNVERIFIED',resolved_originals:0,execution_authorized:false,job_readiness_verified:false};},
   save:async()=>{invoked.push('save');return {status:'COLLECTIVE_ADVISORY_DURABLY_SAVED'};}
  }
 });
 const call=async(_db,rpc,p)=>{
  assert.equal(rpc,'reality_isolate_work_batch_funded_consent_v1');
  assert.equal(p.p_owner,owner);
  assert.match(p.p_session,/^sha256:[a-f0-9]{64}$/);
  assert.equal(Object.values(p).includes(env.REALITY_ISOLATE_WORK_BATCH_CAPABILITY),false);
  assert.equal(p.p_cap_cents,241);
  if(p.p_action==='prepare')return {status:'WORK_BATCH_FUNDED_REVIEW_READY',cap_cents:241,expires_at,currency:'USD',
   approval_fingerprint:fingerprint,finding_count:128,inventory_sha256:inventory,manifest_sha256:hash('0'),
   model_spend_authorized:false,execution_authorized:false};
  if(p.p_fingerprint!==fingerprint)return null;
  committed=true;
  return {status:'WORK_BATCH_FUNDED_CONSENT_RECORDED',cap_cents:241,expires_at,trial_id:trial,
   approval_receipt_sha256:approval,model_spend_authorized:true,execution_authorized:false};
 };
 return {host,invoked,sent,withdraw:()=>{committed=false;},request:opts=>exactFundedBacklogBatchConsent({session:context,db,env,capCents:241,call,...opts})};
}

test('owner-selected cap review cannot start; prearmed same wake recovers after actual consent commits',async()=>{
 const f=fixture(),r=await f.request({action:'prepare'});
 assert.equal(r.cap_cents,241);assert.equal(r.model_spend_authorized,false);
 assert.equal(f.sent.length,0);
 await f.host.armFunded({owner_id:owner,inventory_sha256:inventory,approval_fingerprint:r.approval_fingerprint});
 assert.equal(f.sent.length,1);
 await assert.rejects(()=>f.host.deliverFundedObservation(f.sent[0],meta),/NOT_COMMITTED/);
 assert.deepEqual(f.invoked,[]);
 await f.request({action:'approve',fingerprint:r.approval_fingerprint});
 await f.host.deliverFundedObservation(f.sent[0],meta); // no post-approval publish
 await f.host.deliverFundedObservation(f.sent[0],meta);
 assert.deepEqual(f.invoked,['archive','reason','save','notices','archive','recover','save','notices']);
 f.withdraw();f.invoked.length=0;
 await assert.rejects(()=>f.host.deliverFundedObservation(f.sent[0],meta),/NOT_COMMITTED/);
 assert.deepEqual(f.invoked,[]);
});

test('wrong session, deployment, cap and missing consent do not enter worker',async()=>{
 const f=fixture();
 assert.equal(await f.request({action:'prepare',capCents:0}),null);
 assert.equal(await f.request({action:'prepare',env:{...env,VERCEL_ENV:'production'}}),null);
 assert.equal(await f.request({action:'prepare',session:{...context,user_id:trial}}),null);
 assert.equal(await f.request({action:'approve',fingerprint:hash('1')}),null);
 assert.equal(await f.host.armFunded({owner_id:trial,inventory_sha256:inventory,approval_fingerprint:fingerprint}),null);
 await f.host.armFunded({owner_id:owner,inventory_sha256:inventory,approval_fingerprint:fingerprint});
 assert.equal((await f.host.deliverFundedObservation({...f.sent[0],observe_until:0},meta)).status,'EXACT_WORK_BATCH_WAKE_NOT_ADMITTED');
 assert.equal((await f.host.deliverFundedObservation(f.sent[0],{topicName:'other'})).status,'EXACT_WORK_BATCH_WAKE_NOT_ADMITTED');
 assert.deepEqual(f.invoked,[]);
});
