import test from 'node:test';
import assert from 'node:assert/strict';
import {bindApprovedWorkHistoricalReceipts} from '../src/bind-approved-work-historical-receipts.mjs';
const s=c=>'sha256:'+c.repeat(64),t=1800000000000;
const scope={owner_id:'11111111-1111-1111-1111-111111111111',inventory_sha256:s('a'),
 deployment_id:'dpl_ExactHistoryFixture',approval_receipt_sha256:s('b'),archive_receipt_sha256:s('c'),manifest_sha256:s('d')};
const path='https://hvkfreoagbrphwghjajw.supabase.co/rest/v1/rpc/reality_work_verifier_receipt_v1';
const result={status:'HISTORICAL_RECEIPT_HOLD',source_receipt_sha256:s('e'),job_readiness_verified:false,
 execution_authorized:false,replay_authorized:false};
function fixture({beforeConsent=false,tamper=false,existing=false}={}){
 const seen=[];const response=v=>new Response(JSON.stringify(v),{headers:{'content-type':'application/json'}});
 const run=bindApprovedWorkHistoricalReceipts({db:{strictSecrets:true,project:'txqgqqievsttobujcsli',
  url:'https://txqgqqievsttobujcsli.supabase.co',secretKey:'isolate-only'},publishableKey:'sb_publishable_fixture_source',
  now:()=>t,fetchImpl:async(url,options)=>{
   const b=JSON.parse(options.body);seen.push([url,b]);
   if(url===path){
    assert.equal(options.headers.authorization,undefined);
    assert.equal(b.p_phase,'resolve'); assert.equal(b.p_original,null);assert.equal(b.p_receipt,null);
    return response({signed:'fixture'});
   }
   if(url.endsWith('reality_read_exact_work_historical_members_v1'))
    return response(beforeConsent?null:{...scope,status:'HISTORICAL_MEMBER_SCOPES_CURRENT',
     execution_authorized:false,replay_authorized:false,members:[s('1'),s('2'),s('3')]});
   if(b.p_action==='accept')return response(result);
   if(existing)return response(result);
   const {p_action,p_response,...p}=b;
   return response({status:'EXACT_HISTORICAL_RECEIPT_REQUEST_READY',endpoint:path,rpc_args:{...p,
    p_phase:'resolve',p_manifest:scope.manifest_sha256,p_key_id:'22222222-2222-2222-2222-222222222222',
    p_nonce:'33333333-3333-3333-3333-333333333333',p_expires:t/1000+30,p_original:tamper?'arbitrary':null,p_receipt:null,
    p_mac:'e'.repeat(64)}});
 }});
 return {run,seen};
}
test('no current approved archived list means no source read',async()=>{
 const {run,seen}=fixture({beforeConsent:true});await assert.rejects(run(scope),/SCOPE_UNCONFIRMED/);assert.equal(seen.length,1);
});
test('only native hash-only receipts transfer under exact approval, including signed HOLD',async()=>{
 const {run,seen}=fixture();assert.deepEqual(await run(scope),{historical_member_count:3,execution_authorized:false});
 assert.equal(seen.filter(([url])=>url===path).length,3);
 assert.equal(seen.filter(([,b])=>b.p_action==='accept').length,3);
});
test('tampered selector never reaches Benchmark and retry on existing signed history makes no new read',async()=>{
 const bad=fixture({tamper:true});await assert.rejects(bad.run(scope),/SCOPE_UNCONFIRMED/);
 assert.equal(bad.seen.some(([url])=>url===path),false);
 const prior=fixture({existing:true});assert.equal((await prior.run(scope)).historical_member_count,3);
 assert.equal(prior.seen.some(([url])=>url===path),false);
});
