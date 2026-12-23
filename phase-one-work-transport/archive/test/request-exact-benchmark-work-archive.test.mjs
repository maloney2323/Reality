import test from 'node:test';
import assert from 'node:assert/strict';
import {bindBenchmarkWorkArchiveRead} from '../src/request-exact-benchmark-work-archive.mjs';
const hash=c=>'sha256:'+c.repeat(64);
const owner='11111111-1111-1111-1111-111111111111';
const preview='dpl_ArchiveFixture';
const now=1800000000000;
const address='https://hvkfreoagbrphwghjajw.supabase.co/rest/v1/rpc/reality_work_archive_export_v1';
const scope={owner_id:owner,inventory_sha256:hash('a'),deployment_id:preview,approval_receipt_sha256:hash('b')};
const args={p_phase:'export',p_owner:owner,p_inventory:scope.inventory_sha256,p_deployment:preview,p_approval:scope.approval_receipt_sha256,
 p_manifest:hash('c'),p_key_id:'22222222-2222-2222-2222-222222222222',p_nonce:'33333333-3333-3333-3333-333333333333',
 p_expires:now/1000+30,p_mac:'d'.repeat(64)};
const receipt={status:'ARCHIVE_EXACT_METADATA_STAGED',archive_receipt_sha256:hash('e'),staged_count:128};
const reply=(x,status=200)=>new Response(JSON.stringify(x),{status,headers:{'content-type':'application/json'}});
function t({permit={status:'EXACT_WORK_ARCHIVE_EXPORT_REQUEST_READY',endpoint:address,rpc_args:args},donor={payload:{},receipt_sha256:hash('f'),mac:'a'.repeat(64)},badOrigin=false}={}){
 const calls=[];
 const run=bindBenchmarkWorkArchiveRead({
  db:{url:badOrigin?'https://wrong.example':'https://txqgqqievsttobujcsli.supabase.co',project:'txqgqqievsttobujcsli',strictSecrets:true,secretKey:'isolate-only-test-secret'},
  preview,publishableKey:'sb_publishable_transport_test_fixture',now:()=>now,
  nativeStage:(rpc,p)=>{calls.push({rpc,p});return receipt;},
  fetchImpl:async(url,init)=>{
   calls.push({url,init});
   return url===address?reply(donor):reply(permit);
  }
 });
 return {run,calls};
}
test('source only receives exact native export credentials; the isolate key never crosses the boundary',async()=>{
 const f=t();
 assert.deepEqual(await f.run(scope),receipt);
 assert.equal(f.calls.length,3);
 const [mint,read,stage]=f.calls;
 assert.match(mint.url,/reality_mint_exact_work_archive_export_request_v1$/);
 assert.equal(read.url,address);
 assert.equal(read.init.redirect,'error');
 assert.equal(read.init.headers.authorization,undefined);
 assert.equal(read.init.headers.apikey,'sb_publishable_transport_test_fixture');
 assert.deepEqual(JSON.parse(read.init.body),args);
 assert.equal(stage.rpc,'reality_stage_exact_work_archive_response_v1');
 assert.equal(stage.p.p_response.receipt_sha256,hash('f'));
});
test('no current native approval, a source redirect, wrong identity, challenge or expired scope does not send export',async()=>{
 for(const permit of [null,
  {status:'EXACT_WORK_ARCHIVE_EXPORT_REQUEST_READY',endpoint:'https://foreign.example',rpc_args:args},
  {status:'EXACT_WORK_ARCHIVE_EXPORT_REQUEST_READY',endpoint:address,rpc_args:{...args,p_phase:'challenge'}},
  {status:'EXACT_WORK_ARCHIVE_EXPORT_REQUEST_READY',endpoint:address,rpc_args:{...args,p_expires:now/1000+46}},
  {status:'EXACT_WORK_ARCHIVE_EXPORT_REQUEST_READY',endpoint:address,rpc_args:{...args,p_approval:hash('9')}}]){
  const f=t({permit}); assert.equal(await f.run(scope),null);assert.equal(f.calls.length,1);
 }
 const invalid=t();assert.equal(await invalid.run({...scope,deployment_id:'dpl_NotTheSamePreview'}),null);
 assert.equal(invalid.calls.length,0);assert.equal(t({badOrigin:true}).run,null);
});
test('oversized donor reply never reaches the isolate writer',async()=>{
 const f=t({donor:{payload:'x'.repeat(524288)}});
 await assert.rejects(()=>f.run(scope),/WORK_ARCHIVE_RESPONSE_OVERSIZED/);assert.equal(f.calls.length,2);
});
