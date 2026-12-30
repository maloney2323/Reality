import test from 'node:test';
import assert from 'node:assert/strict';
import health from '../api/health.js';
import {readPpfOpenAiTrial,bindPpfOpenAiTrial,PPF_TRIAL_MODEL} from '../src/reality-isolate-ppf-openai-trial-v1.js';
const owner='34567890-dcba-4000-8000-0123456789ab';
const former='12345678-abcd-4000-8000-0123456789ab';
const trial='45678901-dcba-4000-8000-0123456789ab';
const project='txqgqqievsttobujcsli';
const original={trial:former,owner,count_is_free:true,attestation:'a'.repeat(64),
 credential_source:'EXISTING_ISOLATED_PREVIEW',provider_project:'proj_fixture_project'};
const release={trial,owner,attestation:'e'.repeat(64)};
const staged='REALITY_ISOLATE_GITHUB_TRIAL_RELEASE';
const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
 VERCEL_DEPLOYMENT_ID:'dpl_ExactPreviewNext',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
 REALITY_ISOLATE_GITHUB_DISCOVERY:'1', REALITY_ISOLATE_PPF_DRAFT_REVIEW:'1',
 REALITY_STANDALONE_OPENAI_API_KEY:'sk-test_fixture_NOT_A_REAL_KEY',REALITY_ISOLATE_PPF_OPENAI_TRIAL:JSON.stringify(original),
 [staged]:JSON.stringify(release)};
test('new binding uses fresh identity and capability but preserves exact provider and existing owner',()=>{
 const t=readPpfOpenAiTrial(env);
 assert.equal(t.trial,trial);assert.equal(t.deployment,env.VERCEL_DEPLOYMENT_ID);
 assert.equal(t.owner,owner);assert.equal(t.attestation,release.attestation);
 assert.equal(t.key,env.REALITY_STANDALONE_OPENAI_API_KEY);
 assert.equal(t.providerProject,original.provider_project);
 assert.equal(readPpfOpenAiTrial({...env,[staged]:undefined}).trial,former);
});
test('mismatched, stale, or competing staged config fails closed without falling back',()=>{
 for(const patch of [{trial:former},{attestation:original.attestation},{owner:trial},
   {provider_project:'proj_other_project'},{attestation:'bad'}]){
   assert.throws(()=>readPpfOpenAiTrial({...env,[staged]:JSON.stringify({...release,...patch})}),/RELEASE_INVALID/);
 }
 for(const patch of [{VERCEL_ENV:'production'},{VERCEL_GIT_COMMIT_REF:'main'},
  {REALITY_ISOLATE_GITHUB_DISCOVERY:undefined},{REALITY_ISOLATE_CALENDAR_EXACT_ACCESS:'1'},
  {REALITY_STANDALONE_OPENAI_API_KEY:undefined}])assert.throws(()=>readPpfOpenAiTrial({...env,...patch}));
});
test('a staged configuration alone cannot count tokens or call the model',async()=>{
 const permitted=[];
 const t=readPpfOpenAiTrial(env);
 const binding=bindPpfOpenAiTrial({trial:t,owner,lane:'chat',db:{project,strictSecrets:true,secretKey:'fixture',
  url:'https://'+project+'.supabase.co'},fetchImpl:async(url,options)=>{
  permitted.push(url);
  const body=JSON.parse(options.body);
  assert.equal(body.p_trial,trial);assert.equal(body.p_deployment,env.VERCEL_DEPLOYMENT_ID);
  return Response.json(null);
 }});
 await assert.rejects(binding.fetchImpl('https://api.openai.com/v1/responses',{method:'POST',body:JSON.stringify({
  model:PPF_TRIAL_MODEL,input:[{role:'user',content:'fixture'}],max_output_tokens:400,store:false})}),/CAP_OR_AUTHORITY/);
 assert.equal(permitted.length,1);assert.ok(permitted[0].startsWith('https://'+project+'.supabase.co/rest/v1/rpc/'));
});
test('deployed health verifies only exact staged config; never reports secrets or authorization',()=>{
 const saved={}; for(const [k,v] of Object.entries(env)){saved[k]=process.env[k];process.env[k]=v;}
 try {
  function probe(id){return health({headers:{},method:'GET',query:{check_staged_github_trial:id}},
    {setHeader(){},status(n){assert.equal(n,200);return this;},json(data){return data;}});}
  const out=probe(trial);
  assert.equal(out.staged_github_trial_binding_matches,true);
  for(const secret of [env.REALITY_STANDALONE_OPENAI_API_KEY,release.attestation,trial,owner,original.provider_project])
   assert.equal(JSON.stringify(out).includes(secret),false);
  assert.equal(out.action_authorized,false);
  assert.equal(probe(former).staged_github_trial_binding_matches,false);
  assert.equal(probe(undefined).staged_github_trial_binding_matches,false);
  delete process.env.REALITY_ISOLATE_PPF_DRAFT_REVIEW;
  assert.equal(probe(trial).staged_github_trial_binding_matches,false);
 } finally {for(const [k,v] of Object.entries(saved))if(v===undefined)delete process.env[k];else process.env[k]=v;}
});
