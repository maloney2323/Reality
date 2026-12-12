import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {parentIntegrationBrokerFetch} from '../src/reality-final-loop-parent-integration-worker-v1.js';
import {inspectExactLargePrProviderManifest} from '../src/reality-pr-large-source-qualification-v1.js';
const project='hvkfreoagbrphwghjajw',root='https://'+project+'.supabase.co';
const api='https://api.github.com/repos/maloney2323/Reality';
const service='fixture-service-credential-not-secret',token='fixture-provider-token-not-secret';
const id=n=>String(n).padStart(8,'0')+'-1111-4111-8111-111111111111';
const h=n=>'sha256:'+n.repeat(64),hash=s=>'sha256:'+createHash('sha256').update(s).digest('hex');
const original='work:'+'a'.repeat(32),source='https://github.com/maloney2323/Reality/pull/99';
const owner=id(1),shift=id(2),publisher=id(3),verifier=id(4),event=id(5),verifyEvent=id(6),delivery=id(7),claim=id(8),outcome=id(9);
const release='d'.repeat(40),head='e'.repeat(40),base='f'.repeat(40);
const body='<!-- REALITY-FINAL-LOOP-PARENT:'+original+':'+h('b')+' -->\n'+'Exact verified review. '.repeat(40);
const pr={number:99,html_url:source,state:'open',draft:false,head:{sha:head},base:{sha:base},changed_files:9};
const files=Array.from({length:9},(_,i)=>({filename:'src/file'+i+'.js',sha:String(i).repeat(40),status:'modified',additions:1,deletions:1}));
const response=(status,v)=>new Response(JSON.stringify(v),{status,headers:{'content-type':'application/json'}});
const manifest=await inspectExactLargePrProviderManifest({job:{source_ref:source,source_proof_sha256:h('c'),original_work_id:original,phase:'BLOCKED'},
 ownerId:owner,shiftId:shift,metadata:pr,fetchImpl:async url=>response(200,String(url).includes('/files?')?files:pr)});
assert.equal(manifest.source_manifest_complete,true);
const frozen={delivery_id:delivery,owner_id:owner,shift_id:shift,parent_original_work_id:original,source_ref:source,source_head_sha:head,
 source_base_sha:base,source_proof_sha256:h('c'),source_manifest_sha256:manifest.source_manifest_sha256,
 delivery_body:body,delivery_body_sha256:hash(body),original_job_completed:false,production_changed:false};
const proof=(stage,run,e)=>({status:'EXACT_PARENT_CONTINUATION_VERIFIED',stage,event_id:e,worker_run_id:run,
 owner_id:owner,shift_id:shift,plan_id:id(10),packet_id:id(11),release_claim_id:id(12),continuity_root_id:id(13),
 original_work_id:original,source_ref:source,release_sha:release,source_head_sha:head,
 source_manifest_sha256:frozen.source_manifest_sha256,acceptance_contract_sha256:h('d'),continuity_head_sha256:h('e'),
 child_receipts_sha256:h('f'),prior_receipt_sha256:h('1'),continuity_revision:21,verified_children:5,
 cross_scope_verified:true,new_authority_granted:false,original_job_completed:false,production_changed:false});
let handler;
globalThis.Deno={env:{get:k=>k==='REALITY_GITHUB_BROKER_TOKEN'?token:undefined},serve:fn=>handler=fn};
await import('../supabase/functions/reality-governed-pr-review-publisher-v1/index.ts');
const nativeFetch=globalThis.fetch;
const runBody=(run,e)=>({version:5,action:'CONTINUE',shift_id:shift,worker_run_id:run,event_id:e,release_sha:release});
const preflight={version:5,action:'PREFLIGHT',shift_id:shift,owner_id:owner,delivery_id:delivery};
for(const arm of ['normal','post_commit_disconnect','pre_commit_disconnect']){
 test('actual existing broker three-arm baseline: '+arm,async()=>{
 let state='AWAITING_EXACT_PUBLICATION_APPROVAL',comment=null,posts=0,providerReads=0,reservations=0,settlements=0;
 const calls=[];
 globalThis.fetch=async(url,init={})=>{
  url=String(url);calls.push({url,method:init.method});
  if(url.startsWith(root+'/rest/v1/rpc/')){
   if(init.headers.authorization!=='Bearer '+service)return response(403,{});
   const name=url.split('/').at(-1),arg=JSON.parse(init.body);
   if(name==='reality_read_owner_final_loop_parent_deliveries_v1'){
    assert.deepEqual(arg,{p_owner_id:owner,p_shift_id:shift});
    return response(200,{status:'FINAL_LOOP_OWNER_PARENT_DELIVERY_PACKET_READ_ONLY',owner_id:owner,shift_id:shift,read_only:true,publication_authorized:false,
     deliveries:[{...frozen,status:state,publication_approved:state!=='AWAITING_EXACT_PUBLICATION_APPROVAL'}]});
   }
   if(name==='reality_read_final_loop_claimed_parent_continuation_v1'){
    assert.equal(arg.p_shift_id,shift);
    if(arg.p_worker_run_id===publisher&&arg.p_event_id===event&&state==='APPROVED_ONCE')return response(200,proof('PUBLISH',publisher,event));
    if(arg.p_worker_run_id===verifier&&arg.p_event_id===verifyEvent&&state==='POST_RESERVED_RECONCILE_ONLY')return response(200,proof('VERIFY',verifier,verifyEvent));
    return response(200,{status:'PARENT_CONTINUATION_UNVERIFIED'});
   }
   if(name==='reality_read_final_loop_parent_publish_verify_v1'){
    if(state==='POST_RESERVED_RECONCILE_ONLY'&&arg.p_verifier_worker_run_id===verifier)
     return response(200,{...frozen,status:'FINAL_LOOP_PARENT_GITHUB_EFFECT_UNCERTAIN_READBACK_ONLY',publication_claim_id:claim,publisher_worker_run_id:publisher,verifier_worker_run_id:verifier,
      owner_publication_receipt_sha256:h('2'),read_only:true,post_retry_authorized:false,publication_reserved_at:'2026-01-01T00:00:00Z'});
    return response(200,{status:'FINAL_LOOP_NO_PENDING_INDEPENDENT_PROVIDER_READBACK'});
   }
   if(name==='reality_prepare_final_loop_parent_delivery_v1'){
    assert.deepEqual(arg,{p_plan_id:id(10),p_worker_run_id:publisher});
    return response(200,{status:'FINAL_LOOP_PARENT_DELIVERY_ALREADY_APPROVED_OR_RESERVED'});
   }
   if(name==='reality_claim_final_loop_parent_publish_v1'){
    assert.equal(state,'APPROVED_ONCE');assert.deepEqual(arg,{p_shift_id:shift,p_worker_run_id:publisher});reservations++;state='POST_RESERVED_RECONCILE_ONLY';
    return response(200,{...frozen,status:'FINAL_LOOP_PARENT_GITHUB_WRITE_RESERVED_ONCE',publication_effect_reserved:true,claim_id:claim,publisher_worker_run_id:publisher,approval_receipt_sha256:h('2')});
   }
   if(name==='reality_record_final_loop_parent_settlement_v1'){
    assert.equal(arg.p_verifier_worker_run_id,verifier);assert.equal(arg.p_publication_claim_id,claim);
    assert.equal(arg.p_provider_evidence.independent_provider_readback,true);
    assert.equal(arg.p_provider_evidence.body_sha256,hash(body));assert.equal(arg.p_provider_evidence.comment_id,'123');
    assert.ok(calls.some(x=>x.url===api+'/issues/comments/123'&&x.method==='GET'));
    settlements++;state='SETTLED';
    return response(200,{status:'FINAL_LOOP_PARENT_ORIGINAL_AND_UNIVERSE_ATOMICALLY_SETTLED',original_work_id:original,
     provider_comment_url:source+'#issuecomment-123',verified_universe_outcome_event_id:outcome,universe_reconciled:true,original_job_completed:true,production_changed:false});
   }
   if(name==='reality_read_final_loop_parent_settlement_v1'){
    assert.equal(state,'SETTLED');
    return response(200,{status:'FINAL_LOOP_PARENT_AND_UNIVERSE_INDEPENDENT_READBACK_SETTLED',original_work_id:original,
     verified_provider_comment_url:source+'#issuecomment-123',verified_universe_outcome_event_id:outcome,original_job_completed:true,universe_reconciled:true,independent_database_readback:true});
   }
   throw Error('unexpected RPC '+name);
  }
  assert.equal(init.headers.authorization,'Bearer '+token);
  if(init.method==='POST'){
   assert.equal(url,api+'/issues/99/comments');assert.equal(state,'POST_RESERVED_RECONCILE_ONLY');
   assert.deepEqual(JSON.parse(init.body),{body});posts++;assert.equal(posts,1);
   if(arm==='pre_commit_disconnect')throw Error('fixture transport disconnected before authoritative effect');
   comment={id:123,user:{id:42},body,created_at:'2026-01-01T00:00:00Z',html_url:source+'#issuecomment-123'};
   if(arm==='post_commit_disconnect')throw Error('fixture transport disconnected after authoritative effect');
   return response(201,comment);
  }
  assert.equal(init.method,'GET');providerReads++;
  if(url==='https://api.github.com/user')return response(200,{id:42,login:'fixture'});
  if(url===api+'/pulls/99')return response(200,pr);
  if(url===api+'/pulls/99/files?per_page=100&page=1')return response(200,files);
  if(url===api+'/issues/99')return response(200,{number:99,comments:comment?1:0});
  if(url===api+'/issues/99/comments?per_page=100&page=1')return response(200,comment?[comment]:[]);
  if(url===api+'/issues/comments/123')return response(200,comment);
  throw Error('unexpected provider endpoint '+url);
 };
 const invoke=async(payload,auth=service)=>{
  const r=await handler(new Request(root+'/functions/v1/reality-governed-pr-review-publisher-v1',{method:'POST',
   headers:{apikey:auth,authorization:'Bearer '+auth,'content-type':'application/json'},body:JSON.stringify(payload)}));
  const value=await r.json();assert.ok(!JSON.stringify(value).includes(service));assert.ok(!JSON.stringify(value).includes(token));return {status:r.status,value};
 };
 try{
  let r=await invoke({...preflight,arbitrary_url:'https://example.invalid'});assert.equal(r.status,400);assert.equal(calls.length,0);
  r=await invoke(preflight,'fixture-wrong-credential-not-secret');assert.equal(providerReads,0);assert.equal(r.value.publication_ready,undefined);
  r=await invoke(preflight);assert.equal(r.value.status,'FINAL_LOOP_PARENT_BROKER_CURRENT_PACKET_READBACK_VERIFIED');assert.equal(posts,0);
  r=await invoke(runBody(publisher,event));assert.equal(r.value.status,'FINAL_LOOP_PARENT_BROKER_EXACT_SIGNED_EVENT_UNVERIFIED');assert.equal(reservations,0);
  state='APPROVED_ONCE';
  r=await invoke(runBody(publisher,event));assert.equal(r.value.status,arm==='normal'?'FINAL_LOOP_PARENT_GITHUB_DELIVERED_PENDING_SEPARATE_VERIFIER':'FINAL_LOOP_PARENT_PROVIDER_POST_OR_SOURCE_UNCERTAIN_NO_REPOST');
  assert.equal(posts,1);assert.equal(reservations,1);assert.equal(r.value.original_job_completed,false);
  r=await invoke(runBody(publisher,event));assert.equal(r.value.status,'FINAL_LOOP_PARENT_BROKER_EXACT_SIGNED_EVENT_UNVERIFIED');assert.equal(posts,1);
  r=await invoke(runBody(verifier,verifyEvent));
  if(arm==='pre_commit_disconnect'){
   assert.equal(r.value.status,'FINAL_LOOP_PARENT_PROVIDER_EFFECT_UNCERTAIN_NO_REPOST');
   assert.equal(r.value.original_job_completed,false);assert.equal(r.value.automatic_provider_replay_authorized,false);
   assert.equal(comment,null);assert.equal(settlements,0);assert.equal(posts,1);assert.equal(state,'POST_RESERVED_RECONCILE_ONLY');
   r=await invoke(runBody(verifier,verifyEvent));assert.equal(r.value.original_job_completed,false);assert.equal(posts,1);assert.equal(settlements,0);
   return; // Safe suspension is the observed baseline, not a full Arm B pass.
  }
  assert.equal(r.value.status,'FINAL_LOOP_PARENT_ORIGINAL_AND_UNIVERSE_INDEPENDENTLY_VERIFIED');
  assert.equal(r.value.original_job_completed,true);assert.equal(settlements,1);assert.equal(posts,1);assert.equal(state,'SETTLED');
  r=await invoke(runBody(verifier,verifyEvent));assert.equal(r.value.status,'FINAL_LOOP_PARENT_BROKER_EXACT_SIGNED_EVENT_UNVERIFIED');
  assert.equal(settlements,1);assert.equal(posts,1);
 }finally{globalThis.fetch=nativeFetch;}
 });
}


test('parent integration uses existing authenticated broker GET-only with current claim readbacks',async()=>{
 const batch=id(21),run=id(22),integrationClaim=id(23);
 const c={status:'CURRENT_INDEPENDENT_PARENT_INTEGRATION_SCOPE',read_only:true,integration_model_authorized:true,
  original_job_completed:false,production_changed:false,batch_id:batch,claim_id:integrationClaim,
  worker_run_id:run,shift_id:shift,source_ref:source,source_head_sha:head,
  source_manifest_sha256:frozen.source_manifest_sha256,verified_child_receipts_sha256:h('1')};
 let reads=0,gets=0,stale=false,changeAfter=false;
 globalThis.fetch=async(url,init={})=>{
  url=String(url);
  if(url===root+'/rest/v1/rpc/reality_read_final_loop_parent_integration_claim_v1'){
   assert.equal(init.headers.authorization,'Bearer '+service);
   assert.deepEqual(JSON.parse(init.body),{p_batch_id:batch,p_claim_id:integrationClaim,p_worker_run_id:run});
   reads++;return response(200,stale?{status:'STALE'}:changeAfter&&reads%2===0?{...c,verified_child_receipts_sha256:h('2')}:c);
  }
  assert.equal(init.method,'GET');assert.equal(init.headers.authorization,'Bearer '+token);gets++;
  assert.ok([api+'/pulls/99',api+'/pulls/99/files?per_page=100&page=1'].includes(url));
  return response(200,url.includes('/files?')?files:pr);
 };
 const transport=async(url,init)=>{
  assert.equal(url,root+'/functions/v1/reality-governed-pr-review-publisher-v1');
  return handler(new Request(url,init));
 };
 const read=parentIntegrationBrokerFetch({db:{url:root,project,strictSecrets:true,secretKey:service},claim:c,fetchImpl:transport});
 try{
  assert.deepEqual(await (await read(api+'/pulls/99',{method:'GET'})).json(),pr);
  assert.deepEqual(await (await read(api+'/pulls/99/files?per_page=100&page=1',{method:'GET'})).json(),files);
  assert.equal(gets,2);assert.equal(reads,4);
  await assert.rejects(read(api+'/pulls/98',{method:'GET'}),/EXACT_BROKER_READ_SCOPE_REQUIRED/);
  await assert.rejects(read(api+'/pulls/99',{method:'POST'}),/EXACT_BROKER_READ_SCOPE_REQUIRED/);
  const bad=await handler(new Request(root+'/functions/v1/reality-governed-pr-review-publisher-v1',{
   method:'POST',headers:{apikey:service,authorization:'Bearer '+service,'content-type':'application/json'},
   body:JSON.stringify({version:5,action:'INTEGRATION_SOURCE',shift_id:shift,worker_run_id:run,batch_id:batch,claim_id:integrationClaim,path:'/pulls/98'})}));
  assert.equal(bad.status,403);assert.equal(gets,2);
  stale=true;await assert.rejects(read(api+'/pulls/99',{method:'GET'}));assert.equal(gets,2);
  stale=false;reads=0;changeAfter=true;await assert.rejects(read(api+'/pulls/99',{method:'GET'}));assert.equal(gets,3);
 }finally{globalThis.fetch=nativeFetch;}
});
