import test from 'node:test';
import assert from 'node:assert/strict';
const project='hvkfreoagbrphwghjajw'; // Existing broker's canonical runtime pin, not a live call.
const url='https://'+project+'.supabase.co';
const service='fixture-service-key-not-a-secret';
const github='fixture-github-token-not-a-secret';
const h=x=>'sha256:'+x.repeat(64);
const scope={mode:'release_ci',owner_id:'11111111-1111-4111-8111-111111111111',
 shift_id:'22222222-2222-4222-8222-222222222222',continuity_root_id:'33333333-3333-4333-8333-333333333333',
 original_work_id:'work:'+'4'.repeat(32),source_ref:'https://github.com/maloney2323/Reality/pull/1',
 continuity_revision:3,continuity_head_sha256:h('a'),plan_fingerprint:h('b'),qualifier_receipt_sha256:h('c'),
 release_sha:'d'.repeat(40),release_ref:'feature/broker-fixture',lifecycle_run_id:100,gateway_run_id:101};
const exact={owner_id:scope.owner_id,shift_id:scope.shift_id,continuity_root_id:scope.continuity_root_id,
 continuity_head_sha256:scope.continuity_head_sha256,revision:scope.continuity_revision};
const original={original_work_id:scope.original_work_id,source_ref:scope.source_ref,independent_source_proof_verified:true};
let handler;
globalThis.Deno={env:{get:k=>({SUPABASE_URL:url,SUPABASE_SERVICE_ROLE_KEY:service,REALITY_GITHUB_BROKER_TOKEN:github})[k]},
 serve:fn=>{handler=fn}};
await import('../supabase/functions/reality-signed-maintenance-repair-source-broker-v1/index.ts');
assert.equal(typeof handler,'function');
const nativeFetch=globalThis.fetch;
const reply=(status,value)=>new Response(JSON.stringify(value),{status,headers:{'content-type':'application/json'}});
async function run({body=scope,authorized=true,stale=false,changedAfter=false,foreignRepo=false,providerDenied=false}={}){
 const calls=[];
 globalThis.fetch=async (target,init)=>{
  calls.push({target:String(target),method:init.method});
  if(String(target).startsWith(url+'/rest/v1/rpc/')){
   assert.equal(init.method,'POST');assert.equal(init.headers.authorization,'Bearer '+service);
   assert.deepEqual(JSON.parse(init.body),{p_shift_id:scope.shift_id});
   const changed=stale||(changedAfter&&calls.filter(x=>x.target.includes('/actions/runs/')).length===2);
   const identity=changed?{...exact,revision:4}:exact;
   if(String(target).endsWith('/reality_read_current_final_loop_proof_envelope_v1'))
    return reply(200,{...identity,status:'FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING',
     read_only:true,independent_owner_scope_verified:true,plan_fingerprint:scope.plan_fingerprint,jobs:[original]});
   if(String(target).endsWith('/reality_read_final_loop_shared_continuity_guard_v1'))
    return reply(200,{...identity,status:'FINAL_LOOP_SHARED_CONTINUITY_CHECKED',obligations:[{...original,
     qualifier_digest_verified:true,continuity_identity_verified:true,independent_original_outcome_verified:false,
     qualifier_receipt_sha256:scope.qualifier_receipt_sha256}]});
  }
  const prefix='https://api.github.com/repos/maloney2323/Reality/actions/runs/';
  assert.ok(String(target).startsWith(prefix),'no arbitrary provider requests');
  assert.equal(init.method,'GET');assert.equal(init.headers.authorization,'Bearer '+github);
  const id=Number(String(target).slice(prefix.length));assert.ok([100,101].includes(id));
  if(providerDenied)return reply(401,{message:'synthetic provider rejection'});
  return reply(200,{id,head_sha:scope.release_sha,head_branch:scope.release_ref,
   repository:{full_name:foreignRepo?'example/foreign':'maloney2323/Reality'},
   name:id===100?'Reality Final Loop Engine lifecycle acceptance':'Reality — Isolated governed OpenAI gateway proof',
   path:id===100?'.github/workflows/reality-final-loop-engine-v1-ci.yml':'.github/workflows/reality-governed-openai-gateway-isolated-20261108.yml',
   status:'completed',conclusion:'success',event:'push',sensitive_unused_field:'synthetic-not-returned'});
 };
 try{
  const req=new Request(url+'/functions/v1/reality-signed-maintenance-repair-source-broker-v1',{
   method:'POST',headers:{apikey:authorized?service:'wrong',authorization:'Bearer '+service,'content-type':'application/json'},
   body:JSON.stringify(body)});
  const res=await handler(req);const value=await res.json();
  assert.equal(value.installation_authorized,false);assert.equal(value.original_job_completed,false);
  assert.equal(value.production_changed,false);assert.ok(!JSON.stringify(value).includes(github));
  assert.ok(!JSON.stringify(value).includes(service));assert.ok(!JSON.stringify(value).includes('synthetic-not-returned'));
  return {status:res.status,value,calls};
 }finally{globalThis.fetch=nativeFetch}
}
test('actual broker handler rejects unauthenticated and arbitrary scope without reaching provider',async()=>{
 let r=await run({authorized:false});assert.equal(r.status,403);assert.equal(r.calls.length,0);
 r=await run({body:{...scope,target_url:'https://example.invalid'}});assert.equal(r.status,400);assert.equal(r.calls.length,0);
 r=await run({stale:true});assert.equal(r.status,409);assert.equal(r.calls.filter(x=>x.target.includes('/actions/runs/')).length,0);
});
test('actual broker reads only two exact CI runs and rechecks original revision before returning bounded evidence',async()=>{
 const r=await run();assert.equal(r.status,200);assert.equal(r.value.status,'RELEASE_CI_BROKER_EXACT_READBACK');
 assert.deepEqual(r.value.scope,scope);assert.equal(r.value.lifecycle.id,100);assert.equal(r.value.gateway.id,101);
 assert.equal(r.calls.filter(x=>x.target.includes('/actions/runs/')).length,2);
 assert.equal(r.calls.filter(x=>x.target.includes('/rest/v1/rpc/')).length,4);
});
test('actual broker rejects provider denial, wrong repository and continuity drift after read',async()=>{
 let r=await run({providerDenied:true});assert.equal(r.status,503);
 assert.equal(r.calls.filter(x=>x.target.includes('/actions/runs/')).length,1);
 r=await run({foreignRepo:true});assert.equal(r.status,409);
 r=await run({changedAfter:true});assert.equal(r.status,409);assert.equal(r.value.status,'RELEASE_CI_BROKER_CONTINUITY_CHANGED');
 assert.equal(r.value.lifecycle,undefined);
});

test('source admission reads the real source_phase contract and rejects an invented phase alias',async()=>{
 const body={...scope,original_work_id:null,source_plan_id:'55555555-5555-4555-8555-555555555555',
  source_head_sha:'e'.repeat(40),source_proof_sha256:h('1'),source_manifest_sha256:h('2'),
  source_plan_digest_sha256:h('3'),admission_run_id:102};
 delete body.qualifier_receipt_sha256;
 const calls=[];
 const base={...exact,read_only:true,execution_authorized:false,production_changed:false};
 const source={original_work_id:null,source_ref:body.source_ref,independent_source_proof_verified:true,source_proof_sha256:body.source_proof_sha256};
 const plan={plan_id:body.source_plan_id,source_ref:body.source_ref,parent_original_work_id:null,parent_source_phase:'NOT_ADMITTED',
  source_head_sha:body.source_head_sha,source_manifest_sha256:body.source_manifest_sha256,
  source_plan_digest_sha256:body.source_plan_digest_sha256,state:'PROPOSED_SOURCE_PLAN_AWAITING_INDEPENDENT_ADMISSION'};
 let field='source_phase';
 globalThis.fetch=async(target,init)=>{
  calls.push(String(target));
  if(String(target).endsWith('/reality_read_current_final_loop_proof_envelope_v1'))
   return reply(200,{...base,status:'FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING',
    independent_owner_scope_verified:true,plan_fingerprint:body.plan_fingerprint,jobs:[{...source,[field]:'NOT_ADMITTED'}]});
  if(String(target).endsWith('/reality_read_final_loop_shared_continuity_guard_v1'))
   return reply(200,{...base,status:'FINAL_LOOP_SHARED_CONTINUITY_CHECKED',first_signal_anchor_verified:true,
    worldline_parent_links_verified:true,shift_scope_authority_event_present:true,unverified_handoffs:0,
    obligations:[{original_work_id:null,source_ref:body.source_ref,status:'SOURCE_NOT_ADMITTED',
     source_proof_verified:true,continuity_identity_verified:true,execution_permitted_by_handoff:false}]});
  if(String(target).endsWith('/reality_read_final_loop_pr_source_plans_v1'))
   return reply(200,{...base,status:'FINAL_LOOP_PROPOSED_SOURCE_PLANS_NOT_EXECUTABLE',plan_fingerprint:body.plan_fingerprint,plans:[plan]});
  const id=Number(String(target).split('/').at(-1));
  const names={100:'Reality Final Loop Engine lifecycle acceptance',101:'Reality — Isolated governed OpenAI gateway proof',102:'Reality shared Continuity and independent verifier handoff acceptance'};
  const paths={100:'reality-final-loop-engine-v1-ci.yml',101:'reality-governed-openai-gateway-isolated-20261108.yml',102:'reality-shared-continuity-verifier-handoff-v1.yml'};
  assert.ok(names[id]);assert.equal(init.method,'GET');
  return reply(200,{id,head_sha:body.release_sha,head_branch:body.release_ref,repository:{full_name:'maloney2323/Reality'},
   name:names[id],path:'.github/workflows/'+paths[id],status:'completed',conclusion:'success',event:'pull_request'});
 };
 const invoke=()=>handler(new Request(url+'/functions/v1/reality-signed-maintenance-repair-source-broker-v1',{
  method:'POST',headers:{apikey:service,authorization:'Bearer '+service,'content-type':'application/json'},body:JSON.stringify(body)}));
 try{
  let r=await invoke();assert.equal(r.status,200);const value=await r.json();
  assert.equal(value.status,'RELEASE_CI_BROKER_EXACT_READBACK');assert.equal(value.admission.id,102);
  assert.equal(value.installation_authorized,false);assert.equal(value.production_changed,false);
  assert.equal(calls.filter(x=>x.includes('/actions/runs/')).length,3);
  field='phase';calls.length=0;r=await invoke();assert.equal(r.status,409);
  assert.equal((await r.json()).status,'RELEASE_CI_BROKER_CURRENT_AUTHORITY_UNVERIFIED');
  assert.equal(calls.filter(x=>x.includes('/actions/runs/')).length,0);
 }finally{globalThis.fetch=nativeFetch}
});

test('diagnostic broker discovers all exact workflows without supplied run IDs and fails closed on incomplete or foreign evidence',async()=>{
 const body={...scope,diagnostic_only:true,diagnostic_incident_id:'44444444-4444-4444-8444-444444444444',
  diagnostic_evidence_sha256:h('d'),lifecycle_run_id:null,gateway_run_id:null,diagnostic_run_id:null};
 const common={...exact,read_only:true,execution_authorized:false,installation_authorized:false,production_changed:false};
 const names=['Reality Final Loop Engine lifecycle acceptance','Reality — Isolated governed OpenAI gateway proof','Reality shared Continuity and independent verifier handoff acceptance'];
 const paths=['reality-final-loop-engine-v1-ci.yml','reality-governed-openai-gateway-isolated-20261108.yml','reality-shared-continuity-verifier-handoff-v1.yml'];
 const all=Array.from({length:44},(_,i)=>({id:100+i,head_sha:body.release_sha,head_branch:body.release_ref,
  repository:{full_name:'maloney2323/Reality',id:12345,private:false},name:names[i]??'Fixture workflow '+i,path:'.github/workflows/'+(paths[i]??'fixture-'+i+'.yml'),
  status:'completed',conclusion:'success',event:'push'}));
 let fault='',listingReads=0;
 globalThis.fetch=async(target,init)=>{
  const u=String(target);
  if(u.endsWith('/reality_read_current_final_loop_proof_envelope_v1'))
   return reply(200,{...common,status:'FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING',
    independent_owner_scope_verified:true,plan_fingerprint:body.plan_fingerprint,jobs:[{...original,source_phase:'BLOCKED'}]});
  if(u.endsWith('/reality_read_final_loop_shared_continuity_guard_v1'))
   return reply(200,{...common,status:'FINAL_LOOP_SHARED_CONTINUITY_HANDOFF_PROOF_GAP',obligations:[{...original,source_proof_verified:true}]});
  if(u.endsWith('/reality_read_qualifier_architecture_diagnostic_v1'))
   return reply(200,{...common,status:'EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY',...body,diagnostic_only:true,
    signal_integrity_state:'INDETERMINATE_MISSING_EVIDENCE',replay_authorized:false,original_job_completed:false});
  assert.equal(init.method,'GET');assert.equal(init.headers.authorization,undefined);
  if(u==='https://api.github.com/repos/maloney2323/Reality')
   return fault==='public-denied'?reply(403,{message:'synthetic denied'}):reply(200,{full_name:'maloney2323/Reality',id:12345,private:fault==='private',visibility:fault==='private'?'private':'public'});
  if(u.includes('/actions/runs?')){
   listingReads++;assert.ok(u.includes('head_sha='+body.release_sha));
   const rows=all.map(r=>({...r}));
   if(fault==='failed')rows[43].conclusion='failure';
   if(fault==='foreign')rows[43].head_sha='e'.repeat(40);
   if(fault==='foreign-repository')rows[43].repository={full_name:'maloney2323/Reality',id:54321,private:false};
   if(fault==='duplicate')rows[43].path=rows[42].path;
   if(fault==='missing')rows.pop();
   if(['dual-event','dual-event-failed','dual-event-name-conflict','dual-event-missing-workflow'].includes(fault)){
    if(fault==='dual-event-missing-workflow')rows.pop();
    rows.push({...rows[0],id:900,event:'pull_request',
     conclusion:fault==='dual-event-failed'?'failure':'success',name:fault==='dual-event-name-conflict'?'Conflicting name':rows[0].name});
   }
   return reply(200,{total_count:fault==='truncated'?45:rows.length,workflow_runs:rows});
  }
  if(u.endsWith('/102/artifacts?per_page=100'))return reply(200,{artifacts:[{name:'reality-qualified-release-source-bundle',expired:false,id:501,digest:h('e'),workflow_run:{id:102,head_sha:body.release_sha}}]});
  const id=Number(u.split('/').at(-1));assert.ok([100,101,102,900].includes(id));return reply(200,id===900?{...all[0],id:900,event:'pull_request'}:all[id-100]);
 };
 const invoke=async()=>{const r=await handler(new Request(url+'/functions/v1/reality-signed-maintenance-repair-source-broker-v1',{
  method:'POST',headers:{apikey:service,authorization:'Bearer '+service,'content-type':'application/json'},body:JSON.stringify(body)}));
  return {status:r.status,value:await r.json()};};
 try{
  const ok=await invoke();assert.equal(ok.status,200);assert.equal(ok.value.qualification_set.workflow_count,44);
  assert.equal(ok.value.diagnostic.id,102);assert.equal(ok.value.activation_artifact.run_id,102);
  assert.equal(ok.value.installation_authorized,false);
  assert.equal(ok.value.public_repository_independently_verified,true);
  assert.equal(ok.value.ci_read_policy,'PUBLIC_DIAGNOSTIC_EXACT_READ_ONLY');
  fault='private';const priv=await invoke();assert.equal(priv.status,409);assert.equal(priv.value.status,'RELEASE_CI_BROKER_PUBLIC_REPOSITORY_IDENTITY_UNVERIFIED');
  fault='public-denied';const denied=await invoke();assert.equal(denied.status,503);assert.equal(denied.value.provider_http_status,403);
  fault='dual-event';const dual=await invoke();assert.equal(dual.status,200);assert.equal(dual.value.qualification_set.workflow_count,44);assert.equal(dual.value.lifecycle.id,900);
  for(const f of ['failed','foreign','foreign-repository','duplicate','missing','truncated','dual-event-failed','dual-event-name-conflict','dual-event-missing-workflow']){fault=f;const blocked=await invoke();assert.equal(blocked.status,409);assert.equal(blocked.value.status,'RELEASE_CI_BROKER_QUALIFICATION_SET_NOT_PASSED');}
  assert.equal(listingReads,11);
 }finally{globalThis.fetch=nativeFetch;}
});
