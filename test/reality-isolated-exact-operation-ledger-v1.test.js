import test from 'node:test';
import assert from 'node:assert/strict';
import {bindIsolatedExactOperationLedger} from '../src/reality-isolated-exact-operation-ledger-v1.js';

const project='txqgqqievsttobujcsli';
const url='https://'+project+'.supabase.co';
const owner='20000000-0000-0000-0000-000000000001';
const event='20000000-0000-0000-0000-000000000002';
const hash=x=>'sha256:'+x.repeat(64);
const epoch=Date.parse('2026-12-17T18:00:00Z');
const config={owner,event,source_ref:'provider:reality-release:rehearsal',receipt:hash('a'),
 scope_revision:hash('b'),attestation:'e'.repeat(64),expires_at:new Date(epoch+1000).toISOString()};
const notice={owner_id:owner,event_id:event,source_ref:config.source_ref,evidence_receipt_sha256:config.receipt,
 kind:'EXTERNAL_BUSINESS_OBSERVATION'};
function fixture(){
 const calls=[];let at=epoch;
 const args={config,auth:{url},db:{url,project,secretKey:'synthetic',strictSecrets:true},now:()=>at,
  fetchImpl:async(request,options)=>{
   calls.push([request,options.method,options.redirect,JSON.parse(options.body)]);
   return Response.json({read_only:true,execution_authorized:false});
  }};
 return {args,calls,expire:()=>{at=epoch+1001}};
}
test('release delivery reaches only the exact existing Ledger inquiry and never requests write authority',async()=>{
 const {args,calls}=fixture();
 const call=bindIsolatedExactOperationLedger(args);
 for(const phase of ['claim','read','record']){
  assert.deepEqual(await call(phase,notice),{read_only:true,execution_authorized:false});
  assert.deepEqual(calls.at(-1),[url+'/rest/v1/rpc/reality_isolate_exact_release_observation_v1',
   'POST','error',{p_capability:config.attestation,p_scope_revision:config.scope_revision,p_phase:phase,p_payload:notice}]);
 }
});
test('a changed receipt, release, owner, or provider cannot call the Ledger; expiry stops an in-flight inquiry',async()=>{
 const {args,calls,expire}=fixture();
 const call=bindIsolatedExactOperationLedger(args);
 for(const payload of [null,{...notice,evidence_receipt_sha256:hash('c')},
  {...notice,event_id:owner},{...notice,owner_id:event},{...notice,source_ref:'provider:github-actions:unexpected'},
  {...notice,kind:'SIGNED_SHIFT_WAKE'}]){
  assert.equal(await call('claim',payload),null);
 }
 assert.equal(await call('fresh_reserve',notice),null);
 expire();
 assert.equal(await call('record',notice),null);
 assert.deepEqual(calls,[]);
});
test('a production endpoint or non-release observation cannot serve this isolated qualification',()=>{
 const {args}=fixture();
 assert.equal(bindIsolatedExactOperationLedger({...args,db:{...args.db,project:'other'}}),null);
 assert.equal(bindIsolatedExactOperationLedger({...args,config:{...config,source_ref:'provider:google-calendar:123'}}),null);
 assert.equal(bindIsolatedExactOperationLedger({...args,auth:{url:'https://other.supabase.co'}}),null);
});
