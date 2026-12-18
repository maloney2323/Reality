import test from 'node:test';
import assert from 'node:assert/strict';
import {createTrustedSignedWorkerReleaseControlPlaneAdapters}
 from '../src/reality-governed-signed-worker-control-plane-adapters-v1.js';

const db={strictSecrets:true,secretKey:'fixture-only-no-real-credential',
 project:'abcdefghijklmnopqrst',url:'https://abcdefghijklmnopqrst.supabase.co'};
const pinned={
 VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
 REALITY_RELEASE_CONTROL_DB_PROJECT_REF:db.project,REALITY_VERIFIED_GITHUB_REPOSITORY:'maloney2323/Reality',
 REALITY_VERIFIED_VERCEL_PROJECT_ID:'prj_fixtureProject',REALITY_VERIFIED_VERCEL_TEAM_ID:'team_fixtureTeam',
 REALITY_VERIFIED_VERCEL_RELEASE_API_TOKEN:'fixture-only-no-real-provider-token',REALITY_SIGNED_WORKER_CRON_JOB_ID:'1',
 REALITY_SIGNED_WORKER_STABLE_ALIAS:'reality-signed-worker-fixture.vercel.app',
 REALITY_GOVERNED_RELEASE_SWITCH_TRIGGER_ENABLED:'true',REALITY_SIGNED_CAPABILITY_DELIVERY_ENABLED:'true',
 REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID:'dpl_fixtureDeployment',REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA:'b'.repeat(40),
 REALITY_SIGNED_WORKER_TARGET_RELEASE_REF:'fixture-release',
 REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH',
 REALITY_SIGNED_WORKER_RELEASE_OWNER_ID:'00000000-0000-4000-8000-000000000001',
 REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID:'00000000-0000-4000-8000-000000000002'
};
function fixture({revision=pinned.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA,env=pinned,inspectionOnly=false}={}){
 const calls=[];
 const adapters=createTrustedSignedWorkerReleaseControlPlaneAdapters({db,env,inspectionOnly,fetchImpl:async (input,init)=>{
  const u=new URL(input);calls.push([init.method,u.pathname]);
  if(init.method==='GET'&&u.hostname==='api.vercel.com'&&u.pathname.startsWith('/v4/aliases/'))
   return Response.json({alias:pinned.REALITY_SIGNED_WORKER_STABLE_ALIAS,projectId:pinned.REALITY_VERIFIED_VERCEL_PROJECT_ID,
    deploymentId:pinned.REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID});
  if(init.method==='GET'&&u.hostname==='api.vercel.com'&&u.pathname.startsWith('/v13/deployments/'))
   return Response.json({id:pinned.REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID,projectId:pinned.REALITY_VERIFIED_VERCEL_PROJECT_ID,
    readyState:'READY',target:'preview',meta:{githubOrg:'maloney2323',githubRepo:'Reality',
     githubCommitSha:revision,githubCommitRef:pinned.REALITY_SIGNED_WORKER_TARGET_RELEASE_REF}});
  assert.equal(init.method,'POST');
  assert.equal(u.origin,db.url);
  assert.equal(u.pathname,'/rest/v1/rpc/reality_record_review_release_alias_observation_v1');
  assert.deepEqual(JSON.parse(init.body),{
   p_owner_id:pinned.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID,p_shift_id:pinned.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID,
   p_release_sha:revision,p_release_ref:pinned.REALITY_SIGNED_WORKER_TARGET_RELEASE_REF,
   p_scheduled_alias:pinned.REALITY_SIGNED_WORKER_STABLE_ALIAS,p_deployment_id:pinned.REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID
  });
  return Response.json({status:'EXACT_BUSINESS_EFFECT_ALIAS_OBSERVED',wake_queued:true,execution_authorized:false});
 }});
 assert.equal(adapters.ready,true);
 return {adapters,calls};
}
test('exact read-only lane records provider readback only after independently resolving the alias and deployment',async()=>{
 const {adapters,calls}=fixture();
 assert.deepEqual(await adapters.recordObservedReviewDelivery(),{
  status:'EXACT_BUSINESS_EFFECT_ALIAS_OBSERVED',wake_queued:true,execution_authorized:false
 });
 assert.deepEqual(calls.map(c=>c[0]),['GET','GET','POST']);
});
test('a different revision, inspection mode and a different capability cannot write the observation',async()=>{
 const drift=fixture({revision:'a'.repeat(40)});
 await assert.rejects(drift.adapters.recordObservedReviewDelivery(),/REVIEW_RELEASE_ALIAS_DRIFT_NO_REPLAY/);
 assert.deepEqual(drift.calls.map(c=>c[0]),['GET','GET']);
 for(const f of [fixture({inspectionOnly:true}),fixture({env:{...pinned,REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'PREPARE_FINAL_LOOP_CHILD_OWNER_PACKET'}})]){
  await assert.rejects(f.adapters.recordObservedReviewDelivery(),/REVIEW_RELEASE_OBSERVATION_SCOPE_UNVERIFIED/);
  assert.deepEqual(f.calls,[]);
 }
});
