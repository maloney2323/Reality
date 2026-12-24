import test from 'node:test';
import assert from 'node:assert/strict';
import {exactFundedBacklogBatchConsent} from '../src/reality-isolate-work-backlog-batch-consent-v1.js';
const own='00000000-0000-4000-8000-000000000001', sid='00000000-0000-4000-8000-000000000002';
const project='txqgqqievsttobujcsli';
const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,VERCEL_DEPLOYMENT_ID:'dpl_WorkFixture',
 REALITY_ISOLATE_FUNDED_WORK_BATCH:'1',REALITY_ISOLATE_FUNDED_WORK_BATCH_CAPABILITY:'f'.repeat(64)};
const h=x=>'sha256:'+x.repeat(64);
const fixture=(optional_context)=>({session:{user_id:own,access_token:'h.'+Buffer.from(JSON.stringify({sub:own,session_id:sid})).toString('base64url')+'.s'},
 db:{strictSecrets:true,project,url:'https://'+project+'.supabase.co',secretKey:'fixture'},
 env,action:'prepare',capCents:100,now:()=>Date.parse('2030-01-01'),
 call:async()=>({status:'WORK_BATCH_FUNDED_REVIEW_READY',currency:'USD',cap_cents:100,finding_count:128,
  expires_at:'2030-01-02',model_spend_authorized:false,execution_authorized:false,approval_fingerprint:h('1'),
  inventory_sha256:h('2'),manifest_sha256:h('3'),optional_context})});
test('owner review renders exact source metadata but not content or credentials',async()=>{
 const item={kind:'HISTORICAL_JUDGMENT',source_ref:'work:reference',receipt:h('4'),
  private_source_contents:'must not propagate',scope_id:sid};
 const out=await exactFundedBacklogBatchConsent(fixture([item]));
 assert.deepEqual(out.optional_context,[{kind:item.kind,source_ref:item.source_ref,receipt:item.receipt}]);
 assert.equal(out.model_spend_authorized,false); assert.equal(out.execution_authorized,false);
});
test('missing context is not a blocker; evidence pack cannot masquerade as a lesson',async()=>{
 assert.deepEqual((await exactFundedBacklogBatchConsent(fixture(undefined))).optional_context,[]);
 assert.equal(await exactFundedBacklogBatchConsent(fixture([{kind:'EVIDENCE_PACK',source_ref:'work:378',receipt:h('4')}])) ,null);
});
test('existing owner isolation still guards the review',async()=>{
 const f=fixture([]); f.session.user_id=sid; let called=false;
 f.call=async()=>{called=true;return null};
 assert.equal(await exactFundedBacklogBatchConsent(f),null); assert.equal(called,false);
});
test('canonical settlement scope is summarized for consent without returning learning payload or grants',async()=>{
 const item={kind:'VERIFIED_SETTLEMENT_LESSON',source_ref:'https://github.com/maloney2323/Reality/pull/1',
  receipt:h('5'),settlement_receipt:sid,shift:own,learning:'do not expose',proof_url:'do not expose'};
 const result=await exactFundedBacklogBatchConsent(fixture([item]));
 assert.deepEqual(result.optional_context,[{kind:item.kind,source_ref:item.source_ref,receipt:item.receipt}]);
 assert.equal(await exactFundedBacklogBatchConsent(fixture([item,item])),null);
 assert.equal(await exactFundedBacklogBatchConsent(fixture([{...item,receipt:'not-exact'}])),null);
});
test('the one-button review displays context before approval and refuses a changed exact review',async()=>{
 const html=await import('node:fs/promises').then(fs=>fs.readFile(
  new URL('../reality-chat-operational-incident-briefing-v1.js',import.meta.url),'utf8'));
 const start=html.indexOf('async function showBacklogBatchReview()');
 assert.ok(start>0);
 const block=html.slice(start,html.indexOf('const update=async()=>',start));
 assert.match(block,/button\.disabled=true;[\s\S]*Checking the exact evidence scope/);
 assert.match(block,/contextNote\.textContent=options\.length\?[\s\S]*button\.disabled=false/);
 assert.match(block,/if\(!event\.isTrusted\|\|!current\(\)\|\|batchPending\|\|!displayedReview/);
 assert.match(block,/f\.approval_fingerprint!==displayedReview\.fingerprint\|\|[\s\S]*?JSON\.stringify\(f\.optional_context\?\?\[\]\)!==displayedReview\.context[\s\S]*?action:'approve'/);
});
