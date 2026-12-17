import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFileSync} from 'node:fs';
const from=path=>readFileSync(new URL(path,import.meta.url),'utf8');
const owner='11111111-1111-4111-8111-111111111111';
const binding=createHash('sha256').update('reality:rlt-01:scope-owner:v1|'+owner).digest('hex');
const imported=from('../src/reality-isolated-rehearsal-review-v1.js').replace(
 /const scopeOwnerBinding='[a-f0-9]{64}'/,"const scopeOwnerBinding='"+binding+"'");
const helperUrl='data:text/javascript,'+encodeURIComponent(imported);
const {requestRlt01Intake:request}=await import('data:text/javascript,'+encodeURIComponent(
 from('../src/reality-rlt01-qualification-intake-v1.js').replace(
 /'\.\/reality-isolated-rehearsal-review-v1\.js'/,JSON.stringify(helperUrl))));
const ref='txqgqqievsttobujcsli',url='https://'+ref+'.supabase.co';
const base={session:{user_id:owner,config:{url}},env:{
 VERCEL_ENV:'preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:ref},
 db:{url,project:ref,strictSecrets:true,secretKey:'fixture'}};
const fp='sha256:'+'a'.repeat(64);
const ready='RLT01_EXACT_SCOPE_READY_TO_REGISTER';
const registered='RLT01_CANDIDATE_REGISTERED_AWAITING_QUALIFICATION';
const proof=(status=registered)=>({
 status,owner_id:owner,job_id:'RLT-01',scope_fingerprint:fp,
 gate:'QUALIFY_EXISTING_SIGNED_WORKER_AND_INDEPENDENT_VERIFIER_BEFORE_APPROVAL',
 owner_approval_ready:false,new_original_admitted:false,shift_started:false,
 execution_authorized:false,installation_authorized:false,production_changed:false});
const submit={...base,mode:'register',fingerprint:fp};

test('read calls only the exact non-writing inbox branch',async()=>{
 const x=await request({...base,call:async(db,rpc,args)=>{
  assert.equal(rpc,'reality_read_stage_rlt01_qualification_intake_v1');
  assert.deepEqual(args,{p_owner_id:owner,p_expected_scope:null});
  return proof(ready);
 }});
 assert.equal(x.status,ready);
 assert.equal(x.owner_id,undefined);
});
test('registration requires a fresh independent matching read and cannot grant authority',async()=>{
 const calls=[];
 const x=await request({...submit,call:async(db,rpc,args)=>{
  calls.push(args.p_expected_scope);return proof();
 }});
 assert.deepEqual(calls,[fp,null]);assert.equal(x.status,registered);
 assert.equal(x.new_original_admitted,false);assert.equal(x.owner_approval_ready,false);
});
test('an uncertain write is not replayed',async()=>{
 let calls=0;
 await assert.rejects(request({...submit,call:async()=>{
  ++calls;throw Error('reply lost');
 }}),/reply lost/);
 assert.equal(calls,1);
});
test('wrong owner, project, preview or unpinned request never touches the database',async()=>{
 const call=async()=>assert.fail('database called before scope check');
 for(const p of [{session:{...base.session,user_id:'22222222-2222-4222-8222-222222222222'}},
  {db:{...base.db,project:'another'}},{env:{...base.env,VERCEL_ENV:'production'}},
  {fingerprint:null}])await assert.rejects(request({...submit,...p,call}));
});
test('mismatched readbacks and unexpected authority fail closed',async()=>{
 for(const next of [proof(ready),{...proof(),execution_authorized:true},
  {...proof(),scope_fingerprint:'sha256:'+'b'.repeat(64)},{...proof(),owner_id:'different'}]){
  let n=0;
  await assert.rejects(request({...submit,call:async()=>++n===1?proof():next}));
 }
});
test('migration targets existing qualification only, with collision and role fences',()=>{
 const sql=from('../supabase/migrations/20261217201100_rlt01_existing_qualification_intake_v1.sql');
 assert.match(sql,/current_user<>'service_role'/);
 assert.match(sql,/p_expected_scope is distinct from fingerprint/);
 assert.match(sql,/on conflict\(owner_id,intake_family,intake_key\) do nothing/);
 assert.match(sql,/RLT01_EXISTING_INBOX_SCOPE_CHANGED_NO_REPLAY/);
 assert.deepEqual([...sql.matchAll(/\binsert into\s+([\w.]+)/gi)].map(m=>m[1]),
 ['reality_internal.owner_continuous_qualification_inbox_v1']);
 assert.doesNotMatch(sql,/\b(update|delete from)\s+reality_internal\./i);
});
test('RLT-01 uses the real allowlisted transport for both exact requests',async()=>{
 const {shiftRpc}=await import('../src/reality-governed-shift-boundary-v1.js');
 const seen=[];
 const call=(db,rpc,payload,options)=>shiftRpc(db,rpc,payload,{...options,fetchImpl:async(target,request)=>{
  assert.equal(target,url+'/rest/v1/rpc/reality_read_stage_rlt01_qualification_intake_v1');
  assert.equal(request.method,'POST');
  const body=JSON.parse(request.body);
  assert.equal(body.p_owner_id,owner);
  seen.push(body.p_expected_scope);
  return {ok:true,json:async()=>proof()};
 }});
 assert.equal((await request({...submit,call})).status,registered);
 assert.deepEqual(seen,[fp,null]);
 await assert.rejects(shiftRpc(base.db,'reality_unregistered_rpc_v1',{},{
  fetchImpl:async()=>assert.fail('unknown database call reached transport')
 }),/SHIFT_RPC_NOT_ALLOWLISTED/);
});
