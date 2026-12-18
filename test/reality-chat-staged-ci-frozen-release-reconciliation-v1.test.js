import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const edge=readFileSync(new URL('../supabase/functions/reality-chat-new-development-broker-v1/index.ts',import.meta.url),'utf8');
const worker=readFileSync(new URL('../src/reality-chat-new-development-publisher-v1.js',import.meta.url),'utf8');
test('recorded staged original may reconcile old frozen release CI, no new source writes',()=>{
 assert.match(edge,/if\(s\.phase!=='CANDIDATE_STAGED'&&\s*\(!SOURCE_STAGING_BRANCH\.test\(body\.base_branch\)\|\|\s*s\.release_sha!==body\.base_sha\)\)/);
 assert.match(edge,/if\(s\.phase==='CANDIDATE_STAGED'\)\s*return await verifyCI\(s,project\.origin,secret,token\)/);
 assert.match(edge,/return await stage\(s,project\.origin,secret,token,body\.base_branch\)/);
 assert.match(edge,/if\(!cleanScope\(s\)\)/);
 assert.doesNotMatch(edge,/if\(!cleanScope\(s\)\|\|s\.release_sha!==body\.base_sha\)/);
 assert.match(worker,/base_sha:env\.VERCEL_GIT_COMMIT_SHA/);
});
test('frozen staged CI candidate independently matches GitHub PR, origin release and syntax review',()=>{
 assert.match(edge,/prs\.data\?\.draft!==true/);
 assert.match(edge,/prs\.data\?\.head\?\.repo\?\.full_name!==REPO/);
 assert.match(edge,/prs\.data\?\.base\?\.repo\?\.full_name!==REPO/);
 assert.match(edge,/head\.data\?\.sha!==commit/);
 assert.match(edge,/head\.data\.parents\[0\]\?\.sha/);
 assert.match(edge,/sourceRead\.data\.parents\[0\]\?\.sha!==s\.release_sha/);
 assert.match(edge,/sourceRead\.data\.files\[0\]\?\.filename!==e\.target_path/);
 assert.match(edge,/proof\.data\?\.sha!==e\.artifact_blob_sha/);
 assert.match(edge,/frozen\.data\?\.sha!==e\.source_blob_sha/);
 assert.match(edge,/r\.head_sha===commit/);
 assert.match(edge,/r\.status==='completed'&&r\.conclusion==='success'/);
 assert.match(edge,/checked\?\.length!==1/);
 assert.match(edge,/reality_record_chat_new_development_ci_v1/);
 assert.match(edge,/ci_scope:receipt\.ci_scope/);
 assert.match(edge,/feature_acceptance_verified:false/);
});
test('staged reconciliation never invokes model generation, new admission, install or settlement',()=>{
 const ci=edge.slice(edge.indexOf('async function verifyCI('),edge.indexOf('\nDeno.serve(',edge.indexOf('async function verifyCI(')));
 assert.doesNotMatch(ci,/\b(?:PUT|PATCH|DELETE)\b|\/git\/refs|\/pulls','POST'|\/contents\/[^']+,'PUT'|reality_owner_approve|reality_admit_chat|reality_install|reality_settle/);
 // All CI readback statuses use the common no-effect response envelope.
 assert.match(edge,/status,source_installed:false,installation_authorized:false/);
 assert.match(edge,/original_job_completed:false,production_changed:false/);
 const stage=edge.slice(edge.indexOf('async function stage('),edge.indexOf('async function verifyCI('));
 assert.match(stage,/reality_fence_chat_new_development_publish_v1/);
 assert.match(stage,/gh\(token,'\/contents\/'\+target,'PUT'/);
});

test('stale-release broker performs only GitHub GETs and writes only the independent CI receipt',async()=>{
 const id=n=>'11111111-2222-4333-8444-'+String(n).padStart(12,'0');
 const sha=c=>c.repeat(40),release=sha('a'),current=sha('b'),sourceCommit=sha('c'),commit=sha('d');
 const message=id(1),original='work:'+'a'.repeat(32),repo='maloney2323/Reality';
 const target='src/calendar.js',artifact='evidence/reality-chat-development/'+message+'.json';
 const branch='reality/chat-development/'+message,pr=202,ci=12222;
 const evidence={candidate_sha256:'sha256:'+'7'.repeat(64),
  artifact_commit_sha:commit,artifact_blob_sha:sha('e'),source_blob_sha:sha('f'),
  target_path:target,artifact_branch:branch,pull_request_number:pr,pr_url:'https://github.com/'+repo+'/pull/'+pr};
 const base={status:'EXACT_SIGNED_CHAT_NEW_DEVELOPMENT_CANDIDATE',message_id:message,
  request_id:id(2),owner_id:id(3),conversation_id:id(4),source_sha256:'0'.repeat(64),
  original_work_id:original,release_sha:release,installation_authorized:false,
  original_job_completed:false,production_changed:false,new_shift_started:false,evidence};
 const draft={base_sha:release,target_path:target,source_blob_sha:evidence.source_blob_sha,
  find:'export function existing(){return 0;}',replace:'export function existing(){return 1;}',
  reason:'Improve the ordinary calendar widget.'};
 const run={name:'Reality signed Chat new development isolated source acceptance',event:'pull_request',
  path:'.github/workflows/reality-chat-new-development-candidate-v1.yml',
  head_sha:commit,head_branch:branch,status:'completed',conclusion:'success',id:ci};
 const steps=['Checkout exact PR candidate with no persisted credentials','Set up sandbox Node for parsing only',
  'Independently validate staged source candidate and syntax','Confirm no code execution or installation receipt from this candidate'];
 const exactScope={p_event:id(13),p_run:id(14),p_lease:id(15),p_sha:current};
 let handler,scenario,calls;
 const ok=x=>({ok:true,json:async()=>x});
 const dbOrigin='https://fixture-db.supabase.co',secret='fixture-service-credential-not-real';
 const Deno={serve:x=>{handler=x;},env:{get:k=>k==='SUPABASE_URL'?dbOrigin:'fixture-writer-credential-not-real'}};
 const fetch=async(url,req)=>{
  calls.push([url,req.method]);
  if(url===dbOrigin+'/rest/v1/rpc/reality_read_exact_saved_chat_candidate_ci_v1'){
   assert(scenario.exact);
   assert.deepEqual(JSON.parse(req.body),exactScope);
   return ok({...base,phase:scenario.phase,candidate:scenario.phase==='CANDIDATE_STAGED'?null:draft,
    verification_event_id:scenario.wrongEvent?id(99):exactScope.p_event});
  }
  if(url===dbOrigin+'/rest/v1/rpc/reality_record_exact_saved_chat_candidate_ci_v1'){
   assert(scenario.exact);
   assert.deepEqual(JSON.parse(req.body),{...exactScope,p_commit_sha:commit,p_run_id:ci});
   return ok({status:'CHAT_DEVELOPMENT_INDEPENDENT_SOURCE_SYNTAX_CI_VERIFIED',original_work_id:original,
    artifact_commit_sha:commit,ci_run_id:ci,ci_scope:'SYNTAX_AND_SOURCE_IDENTITY_ONLY',
    feature_acceptance_verified:false,installation_authorized:false,production_changed:false,
    verification_event_id:exactScope.p_event,owner_id:base.owner_id,durable_chat_goal_receipt_reobserved:true,
    execution_authorized:false,replay_authorized:false});
  }
  if(url===dbOrigin+'/rest/v1/rpc/reality_read_next_chat_new_development_candidate_v2'){
   assert.equal(scenario.exact,false);
   assert.deepEqual(JSON.parse(req.body),{});
   return ok({...base,phase:scenario.phase,candidate:scenario.phase==='CANDIDATE_STAGED'?null:draft});
  }
  if(url===dbOrigin+'/rest/v1/rpc/reality_record_chat_new_development_ci_v1'){
   assert.deepEqual(JSON.parse(req.body),{p_message_id:message,p_commit_sha:commit,p_run_id:ci});
   return ok({status:'CHAT_DEVELOPMENT_INDEPENDENT_SOURCE_SYNTAX_CI_VERIFIED',original_work_id:original,
    artifact_commit_sha:commit,ci_run_id:ci,ci_scope:'SYNTAX_AND_SOURCE_IDENTITY_ONLY',
    feature_acceptance_verified:false,installation_authorized:false,production_changed:false});
  }
  assert(url.startsWith('https://api.github.com/repos/'+repo));
  assert.equal(req.method,'GET','stale release must not write to GitHub');
  const path=url.slice(('https://api.github.com/repos/'+repo).length);
  if(path==='/pulls/'+pr)return ok({head:{sha:commit,ref:branch,repo:{full_name:repo}},
   base:{ref:'reality/earlier-signed-source-release',repo:{full_name:repo}},draft:true,merged:false});
  if(path==='/commits/'+commit)return ok({sha:commit,parents:[{sha:sourceCommit}],files:[{filename:artifact,status:'added'}]});
  if(path==='/commits/'+sourceCommit)return ok({sha:sourceCommit,parents:[{sha:scenario.tampered?current:release}],
   files:[{filename:target,status:'modified'}]});
  if(path==='/contents/'+artifact+'?ref='+commit)return ok({sha:evidence.artifact_blob_sha});
  if(path==='/contents/'+target+'?ref='+release)return ok({sha:evidence.source_blob_sha});
  if(path==='/actions/runs?head_sha='+commit+'&event=pull_request&per_page=100')return ok({workflow_runs:[run]});
  if(path==='/actions/runs/'+ci+'/jobs?per_page=100')return ok({jobs:[{name:'independent-new-chat-development-source',
   status:'completed',conclusion:'success',steps:steps.map(name=>({name,conclusion:'success'}))}]});
  assert.fail('Unexpected provider call: '+path);
 };
 new Function('Deno','fetch',edge)(Deno,fetch);
 const send=async(phase,base_branch,tampered=false,exact=false,wrongEvent=false)=>{
  scenario={phase,tampered,exact,wrongEvent};calls=[];
  return (await handler(new Request('https://fixture.invalid/',{method:'POST',
   headers:{'content-type':'application/json',apikey:secret,authorization:'Bearer '+secret},body:JSON.stringify({
    action:exact?'verify_exact_saved_chat_candidate_ci':'stage_or_verify_chat_new_development',base_branch,base_sha:current,
    ...(exact?{event_id:exactScope.p_event,worker_run_id:exactScope.p_run,lease_id:exactScope.p_lease}:{})})}))).json();
 };
 for(const phase of ['DRAFT_GENERATED','PUBLISH_FENCED'])for(const base of ['repair/isolated-stale-readback','reality/current-release-different-sha']){
  assert.equal((await send(phase,base)).status,'NEW_CHAT_DEVELOPMENT_SIGNED_SOURCE_DRIFT');
  assert.deepEqual(calls,[[dbOrigin+'/rest/v1/rpc/reality_read_next_chat_new_development_candidate_v2','POST']]);
 }
 const verified=await send('CANDIDATE_STAGED','repair/isolated-stale-readback');
 assert.equal(verified.status,'CHAT_DEVELOPMENT_INDEPENDENT_SOURCE_SYNTAX_CI_VERIFIED');
 assert.equal(verified.feature_acceptance_verified,false);
 assert.equal(verified.installation_authorized,false);
 assert.equal(verified.original_job_completed,false);
 assert.deepEqual(calls.filter(([,m])=>m!=='GET').map(([url])=>url.split('/').at(-1)),
  ['reality_read_next_chat_new_development_candidate_v2','reality_record_chat_new_development_ci_v1']);
 assert.equal((await send('CANDIDATE_STAGED','repair/isolated-stale-readback',true)).status,'CHAT_NEW_DEV_FROZEN_CANDIDATE_PARENT_DRIFT');
 assert.deepEqual(calls.filter(([,m])=>m!=='GET').map(([url])=>url.split('/').at(-1)),['reality_read_next_chat_new_development_candidate_v2']);

 const exact=await send('CANDIDATE_STAGED','repair/isolated-stale-readback',false,true);
 assert.equal(exact.status,'CHAT_DEVELOPMENT_INDEPENDENT_SOURCE_SYNTAX_CI_VERIFIED');
 assert.equal(exact.verification_event_id,exactScope.p_event);
 assert.equal(exact.installation_authorized,false);
 assert.deepEqual(calls.filter(([,m])=>m!=='GET').map(([url])=>url.split('/').at(-1)),
  ['reality_read_exact_saved_chat_candidate_ci_v1','reality_record_exact_saved_chat_candidate_ci_v1']);
 for(const [phase,wrongEvent] of [['CANDIDATE_STAGED',true],['DRAFT_GENERATED',false]]){
  assert.equal((await send(phase,'repair/isolated-stale-readback',false,true,wrongEvent)).status,
   'NEW_CHAT_DEVELOPMENT_SIGNED_SOURCE_DRIFT');
  assert.deepEqual(calls,[[dbOrigin+'/rest/v1/rpc/reality_read_exact_saved_chat_candidate_ci_v1','POST']]);
 }
});
