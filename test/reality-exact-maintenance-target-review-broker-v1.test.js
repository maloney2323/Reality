import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {exactMaintenanceTargetArtifact,matchesExactMaintenanceTargetArtifact}
 from '../supabase/functions/_shared/reality-exact-maintenance-target-artifact-v1.mjs';
const source=readFileSync(new URL('../supabase/functions/reality-signed-maintenance-repair-source-broker-v1/index.ts',import.meta.url),'utf8');
const code=stripTypeScriptTypes(source.slice(source.indexOf('async function verifiedReleaseCi('),source.indexOf('async function terminalTechnicalCi(')));
const repo='maloney2323/Reality',sha='a'.repeat(40),branch='fixture/exact-target-review';
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0'),h=x=>'sha256:'+x.repeat(64);
const artifact={owner_id:id(1),shift_id:id(2),maintenance_id:id(3),source_ref:'https://github.com/maloney2323/Reality/pull/201',
 candidate_commit_sha:'b'.repeat(40),candidate_source_blob_sha:'c'.repeat(40),case_ci_receipt_sha256:h('d'),artifact_receipt_sha256:h('e'),github_artifact_digest:h('f')};
const inScope={mode:'release_ci',owner_id:id(1),shift_id:id(2),original_work_id:'work:'+'1'.repeat(32),source_ref:artifact.source_ref,
 continuity_root_id:id(4),continuity_head_sha256:h('1'),continuity_revision:9,plan_fingerprint:h('2'),qualifier_receipt_sha256:h('3'),
 exact_target_review_artifact:artifact,target_review_run_id:1003,release_sha:sha,release_ref:branch,lifecycle_run_id:1001,gateway_run_id:1002};
const node={original_work_id:inScope.original_work_id,source_ref:artifact.source_ref,independent_source_proof_verified:true,
 qualifier_digest_verified:true,continuity_identity_verified:true,independent_original_outcome_verified:false,
 qualifier_receipt_sha256:h('3'),internal_maintenance_independent_frozen_ci_verified:true,
 internal_maintenance_verifier_receipt_sha256:artifact.case_ci_receipt_sha256};
const authority={owner_id:id(1),shift_id:id(2),plan_fingerprint:h('2'),continuity_root_id:id(4),continuity_head_sha256:h('1'),revision:9,
 read_only:true,execution_authorized:false,installation_authorized:false,production_changed:false,independent_owner_scope_verified:true};
const defs=[
 ['Reality Final Loop Engine lifecycle acceptance','reality-final-loop-engine-v1-ci'],
 ['Reality — Isolated governed OpenAI gateway proof','reality-governed-openai-gateway-isolated-20261108'],
 ['Reality shared Continuity and independent verifier handoff acceptance','reality-shared-continuity-verifier-handoff-v1'],
 ...Array.from({length:44},(_,i)=>['Fixture release check '+i,'fixture-'+i])
];
function fixture({mismatch=false,red=false,short=false,duplicateTrigger=false,drift=false}={}){
 const all=defs.map(([name,path],i)=>({id:1001+i,name,path:'.github/workflows/'+path+'.yml',head_sha:sha,head_branch:branch,
  event:'pull_request',status:'completed',conclusion:red&&i===12?'failure':'success',repository:{full_name:repo}}));
 if(short)all.pop();
 if(duplicateTrigger)all.push({...all[0],id:2000,event:'push'});
 const reads=[];let ArtifactReads=0;
 const native=async(_c,fn,args)=>{
  if(fn==='reality_read_current_final_loop_proof_envelope_v1')
   return {...authority,status:'FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING',jobs:[node]};
  if(fn==='reality_read_final_loop_shared_continuity_guard_v1')
   return {...authority,status:'FINAL_LOOP_SHARED_CONTINUITY_CHECKED',obligations:[node]};
  assert.equal(fn,'reality_read_owner_maintenance_verified_artifacts_v1');
  assert.deepEqual(args,{p_owner_id:artifact.owner_id});
  ArtifactReads++;
  return {status:'OWNER_VERIFIED_MAINTENANCE_ARTIFACTS_READ_ONLY',owner_id:artifact.owner_id,production_changed:false,
   installation_authorized:false,count:1,items:[{...artifact,review_receipt_sha256:mismatch||drift&&ArtifactReads>1?h('0'):artifact.artifact_receipt_sha256,
    install_target_verified:false,repair_installed:false,installation_authorized:false,owner_approval_ready:false,original_job_completed:false}]};
 };
 const read=async(_c,path)=>{
  reads.push(path);
  if(path.startsWith('/actions/runs?'))return {total_count:all.length,workflow_runs:all};
  assert.match(path,/^\/actions\/runs\/\d+$/);
  return all.find(r=>r.id===Number(path.split('/').at(-1)));
 };
 const run=Function('exactMaintenanceTargetArtifact','matchesExactMaintenanceTargetArtifact','UUID','SHA','HASH','REPO',
  'rpc','github','publicReleaseCiRead','response',code+'\nreturn verifiedReleaseCi;')(
  exactMaintenanceTargetArtifact,matchesExactMaintenanceTargetArtifact,/^[a-f0-9-]{36}$/,/^[a-f0-9]{40}$/,/^sha256:[a-f0-9]{64}$/,
  'https://api.github.com/repos/'+repo,native,read,()=>assert.fail('must use authenticated read'),
  (http,status,fields={})=>({http,status,...fields}));
 return {run:()=>run({},inScope),reads};
}
test('broker independently verifies the exact reviewer scope and all 47 workflows for its pinned commit',async()=>{
 const f=fixture(),r=await f.run();
 assert.equal(r.status,'RELEASE_CI_BROKER_EXACT_READBACK');
 assert.deepEqual(r.scope.exact_target_review_artifact,artifact);
 assert.equal(r.admission.id,1003);
 assert.deepEqual(r.qualification_set,{release_sha:sha,release_ref:branch,workflow_count:47,passed_count:47,complete:true});
 assert.deepEqual(f.reads,['/actions/runs?head_sha='+sha+'&per_page=100','/actions/runs/1001','/actions/runs/1002','/actions/runs/1003']);
});
test('broker rejects foreign artifacts before provider reads and refuses failed, incomplete or drifted qualification',async()=>{
 const bad=fixture({mismatch:true});assert.equal((await bad.run()).status,'RELEASE_CI_BROKER_CURRENT_AUTHORITY_UNVERIFIED');assert.deepEqual(bad.reads,[]);
 for(const opt of [{red:true},{short:true},{short:true,duplicateTrigger:true}])assert.equal((await fixture(opt).run()).status,'RELEASE_CI_BROKER_QUALIFICATION_SET_NOT_PASSED');
 assert.equal((await fixture({drift:true}).run()).status,'RELEASE_CI_BROKER_CONTINUITY_CHANGED');
});
