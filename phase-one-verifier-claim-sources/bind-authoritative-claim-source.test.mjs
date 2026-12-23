import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {bindAuthoritativeClaimSource as bind,canonicalFactClaim} from './bind-authoritative-claim-source.mjs';
const h=v=>'sha256:'+createHash('sha256').update(v).digest('hex');
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const t=Date.parse('2026-12-23T19:15:00Z'), date=offset=>new Date(t+offset).toISOString();
const probes=[
 [{kind:'GITHUB_FILE_BLOB',repository:'owner/Reality',commit:'a'.repeat(40),path:'vercel.json',blob:'b'.repeat(40)},'github','blob','e'.repeat(40)],
 [{kind:'SUPABASE_ROUTINE_EXISTS',project:'a'.repeat(20),schema:'public',routine:'reality_exact_scope',signature:'uuid,text',exists:true},'supabase','exists',false],
 [{kind:'VERCEL_PREVIEW_REVISION',team:'test-team',project:'prj_WorkFixture',deployment:'dpl_WorkFixture',commit:'c'.repeat(40),state:'READY'},'vercel','commit','d'.repeat(40)]
];
function fixture(fact,system,mutate=x=>x){
 const canonical=canonicalFactClaim(fact);
 const scope={owner_id:id(1),target_observation_id:id(2),target_receipt_sha256:h('target'),source_grant_id:id(3),
  source_system:'reality-independent-work-review',source_ref:'provider:reality-independent-work-review:'+'a'.repeat(64),
  target_claim_sha256:h(JSON.stringify(canonical))};
 const policy={...scope,exact_fact_scope_authorized:true,purpose:'EXACT_TECHNICAL_FACT_ONLY',read_only:true,execution_authorized:false,
  revoked:false,claim_known_at:date(-3000),expires_at:date(3000),authoritative_credential_id:id(4),universe_credential_id:id(5),
  authoritative_system:system,fact};
 let current=policy;const calls=[];
 const reader=key=>async(ref,{credential_id})=>{
  calls.push(key);assert.equal(key,system);assert.equal(credential_id,id(4));
  assert.equal(Object.hasOwn(ref,'claim'),false);
  assert.equal(Object.hasOwn(ref,'credential_id'),false);
  return mutate({...fact,...ref,credential_id,scope_complete:true,authoritative_system:key,checked_at:date(-1000),
   environment:'preview',source_receipt_sha256:h('provider receipt')});
 };
 const run=bind({now:()=>t,readExactPolicy:async()=>current,readers:new Map(['github','supabase','vercel'].map(k=>[k,reader(k)]))});
 return {run:()=>run(scope),calls,set:f=>current=f,policy};
}
test('each exact fact goes only to its separately credentialed system of record',async()=>{
 for(const [fact,system] of probes){
  const f=fixture(fact,system);const result=await f.run();
  assert.deepEqual(f.calls,[system]);assert.equal(result.outcome_check,'MATCH');
  assert.equal(result.execution_authorized,false);assert.equal(result.source_read_authorized,true);
 }
});
test('only a different complete exact record contradicts; partial or wrong records are inconclusive',async()=>{
 for(const [fact,system,field,wrong] of probes){
  assert.equal((await fixture(fact,system,x=>({...x,[field]:wrong})).run()).outcome_check,'CONTRADICTS');
  for(const change of [{scope_complete:false},{credential_id:id(5)},{checked_at:date(-7000)},{source_receipt_sha256:h('target')}])
   assert.equal((await fixture(fact,system,x=>({...x,...change})).run()).reason,'SOURCE_INCONCLUSIVE');
 }
});
test('pre-shift work proposals, provider swaps, self-verification and wrong claim bindings make no provider read',async()=>{
 const [fact,system]=probes[0];
 for(const delta of [{purpose:'PRE_SHIFT_JOB_READINESS'},{authoritative_system:'supabase'},
  {authoritative_credential_id:id(5)},{target_claim_sha256:h('different')}]) {
   const f=fixture(fact,system);f.set({...f.policy,...delta});assert.equal(await f.run(),null);assert.equal(f.calls.length,0);
 }
});
test('revocation during the exact provider read blocks the result',async()=>{
 const [fact,system]=probes[0];const f=fixture(fact,system,x=>{f.set({...f.policy,revoked:true});return x;});
 assert.equal(await f.run(),null);assert.deepEqual(f.calls,[system]);
});
test('path traversal, opaque job claims, and broad SQL are not fact locators',()=>{
 assert.equal(canonicalFactClaim({...probes[0][0],path:'src/../secrets.txt'}),null);
 assert.equal(canonicalFactClaim({kind:'PRE_SHIFT_JOB_READINESS',passed:true}),null);
 assert.equal(canonicalFactClaim({...probes[1][0],signature:'uuid);SELECT 1'}),null);
});
