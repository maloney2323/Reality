import {test} from 'node:test';
import assert from 'node:assert/strict';
import {preflightPublicPpfGitHubJob,bindGitHubActionsTestOutcome,PUBLIC_PPF_RELEASE_JOB_REF}
 from '../src/reality-github-actions-test-outcome-v1.js';
const base='https://api.github.com/repos/maloney2323/Reality/actions/runs/50180424580';
const entry={id:154751544021,run_id:50180424580,run_attempt:1,run_url:base,
 head_sha:'98ad939d63ac8ae4fd7a2f6695ece13ff93f33d5',name:'independent-original-acceptance',
 conclusion:'failure',status:'completed',started_at:'2026-12-17T23:10:10Z',completed_at:'2026-12-17T23:10:49Z'};
const now=()=>Date.parse('2026-12-18T01:55:00Z');
const json=r=>r.json();
const fetchJob=(job=entry,total_count=1)=>async(url,request)=>{
 assert.equal(url,base+'/attempts/1/jobs?per_page=1');
 assert.equal(request.method,'GET');
 assert.equal(request.redirect,'error');
 assert.equal(Object.hasOwn(request.headers,'authorization'),false);
 return Response.json({jobs:[job],total_count});
};
test('isolated transport checks exact public job without a token or authority',async()=>{
 const v=await preflightPublicPpfGitHubJob({now,json,fetchImpl:fetchJob()});
 assert.deepEqual(v,{read_ok:true,repository:'maloney2323/Reality',run_id:'50180424580',run_attempt:1,
  job_id:'154751544021',revision:entry.head_sha,conclusion:'failure',receipt_written:false,approval_activated:false});
 const r=bindGitHubActionsTestOutcome({sourceRef:PUBLIC_PPF_RELEASE_JOB_REF,expectedConclusion:'success',
  fetchImpl:fetchJob(),now,json,publicPpf:true});
 assert.equal((await r({source_system:'github-actions',source_ref:PUBLIC_PPF_RELEASE_JOB_REF})).outcome_check,'CONTRADICTS');
 assert.equal(await r({source_system:'github-actions',source_ref:PUBLIC_PPF_RELEASE_JOB_REF+'0'}),null);
});
test('public route refuses an altered pin, other attempt, and ambiguous response',async()=>{
 const args={expectedConclusion:'success',now,json,fetchImpl:fetchJob(),publicPpf:true};
 assert.equal(bindGitHubActionsTestOutcome({...args,sourceRef:PUBLIC_PPF_RELEASE_JOB_REF+'0'}),null);
 assert.equal(bindGitHubActionsTestOutcome({...args,sourceRef:PUBLIC_PPF_RELEASE_JOB_REF,accessToken:'unexpected-token'}),null);
 for(const [job,count] of [[{...entry,run_attempt:2},1],[{...entry,run_attempt:undefined},1],
  [{...entry,name:'other job'},1],[entry,2]])
  assert.equal(await preflightPublicPpfGitHubJob({now,json,fetchImpl:fetchJob(job,count)}),null);
});

test('verifier callback passes a committed receipt through the Learning Chain and reads it back without repeating GitHub',async()=>{
 const {createHash}=await import('node:crypto');
 const {configureIsolatedIndependentOutcomeVerifier,EXTERNAL_OUTCOME_TOPIC}=await import('../src/reality-isolated-external-outcome-verifier-host-v1.js');
 const owner='00000000-0000-0000-0000-000000000001', target='00000000-0000-0000-0000-000000000200',
  grant='00000000-0000-0000-0000-000000000300', verificationId='00000000-0000-0000-0000-000000000400';
 const rc='sha256:'+'a'.repeat(64), vr='sha256:'+'b'.repeat(64);
 const project='txqgqqievsttobujcsli', url='https://'+project+'.supabase.co';
 const claim='GitHub Actions job 154751544021 in run 50180424580 attempt 1 passed for revision '+entry.head_sha+'.';
 const cs='sha256:'+createHash('sha256').update(JSON.stringify(claim)).digest('hex');
 const time='2026-12-18T01:54:00.000Z', expires='2026-12-18T02:24:00.000Z';
 const notice={owner_id:owner,target_observation_id:target,target_receipt_sha256:rc};
 const source='provider:reality-release:ppf-release-01:dpl_Example';
 const fence={read_only:true,execution_authorized:false};
 const allowance={...notice,...fence,status:'CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE',
  source_read_authorized:true,source_grant_id:grant,source_system:'github-actions',source_ref:PUBLIC_PPF_RELEASE_JOB_REF,
  target_claim_sha256:cs,expires_at:expires};
 const {status:ignored,expires_at:ignoredExpiry,...scope}=allowance;
 let saved=null,reads=0,records=0,revoked=false,failReadback=true,experienceReads=0;
 const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
  VERCEL_DEPLOYMENT_ID:'isolated-fixture',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
  REALITY_PERSONAL_CHAT_SUPABASE_URL:url,REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_fixture',
  REALITY_CHAT_RECEIPT_HMAC_KEY:'a'.repeat(32),
  REALITY_ISOLATE_INDEPENDENT_OUTCOME_VERIFIER:JSON.stringify({owner,target,receipt:rc,allowance:grant,
   source_system:'github-actions',source_ref:PUBLIC_PPF_RELEASE_JOB_REF,attestation:'b'.repeat(64),
   expires_at:expires,public_ppf_release_job:true,github_expected_conclusion:'success'})};
 const host=await configureIsolatedIndependentOutcomeVerifier({env,now,
  makeQueue:()=>({handleNodeCallback:f=>f}),readDatabase:()=>({strictSecrets:true,project,url,secretKey:'fixture-key'}),
  fetchImpl:async(u,opts)=>{
   if(u.startsWith(base)){reads++;return fetchJob()(u,opts);}
   assert.equal(u,url+'/rest/v1/rpc/reality_isolate_external_outcome_verifier_v1');
   const {p_phase,p_payload}=JSON.parse(opts.body);
   if(revoked)return Response.json(null);
   if(p_phase==='target')return Response.json({...fence,...notice,status:'EXACT_EXTERNAL_VERIFICATION_TARGET_CURRENT',
    target_source_system:'reality-release',target_source_ref:source,target_known_at:time,target_claim_sha256:cs});
   if(p_phase==='allowance')return Response.json(allowance);
   if(p_phase==='replay')return Response.json({...scope,status:saved?'EXTERNAL_OUTCOME_PREVIOUSLY_VERIFIED':'EXTERNAL_OUTCOME_NO_RECORDED_VERIFICATION',
    ...(saved?{verification_id:verificationId,receipt_sha256:vr}:{})});
   if(p_phase==='record'){
    records++;
    assert.equal(Date.parse(p_payload.proof.actual_event_at),Date.parse(entry.completed_at));
    saved={...scope,actual_event_at:p_payload.proof.actual_event_at,schema:'reality-independent-external-outcome-readback-v1',verification_id:verificationId,
     receipt_sha256:vr,source_receipt_sha256:p_payload.proof.source_receipt_sha256,verified_at:p_payload.proof.verified_at,
     known_at:new Date(now()).toISOString(),standing:'CURRENT_VERIFIED',disposition:'DISPROVEN'};
    // A malformed acknowledgement does not change the durable receipt.
    return Response.json({...saved,actual_event_at:undefined});
   }
   if(p_phase==='ppf_reconsideration'){
    assert.deepEqual(p_payload,{verification_id:verificationId,receipt_sha256:vr});
    return Response.json({status:'PPF_EXACT_RELEASE_HOLD_RECORDED',target_observation_id:target,
     target_receipt_sha256:rc,verification_id:verificationId,verification_receipt_sha256:vr,
     decision_receipt_sha256:'sha256:'+'9'.repeat(64),execution_authorized:false,
     installation_authorized:false,original_job_completed:false,production_changed:false});
   }
   assert.equal(p_phase,'ppf_experience');
   experienceReads++;
   assert.deepEqual(p_payload,{verification_id:verificationId,receipt_sha256:vr});
   if(failReadback){failReadback=false;return Response.json(null,{status:503});}
   return Response.json({verification:saved,observation:{owner_id:owner,source_ref:source,observation_id:target,
    receipt_sha256:rc,claim,known_at:time,source_read_authorized:true}});
  }});
 const metadata={topicName:EXTERNAL_OUTCOME_TOPIC};
 const malformed=await host.callback(notice,metadata);
 assert.equal(malformed.status,'EXTERNAL_OUTCOME_VERIFICATION_NOT_RECORDED');
 assert.equal(experienceReads,0);
 await assert.rejects(()=>host.callback(notice,metadata),/LEDGER_UNAVAILABLE/);
 const restored=await host.callback(notice,metadata);
 assert.equal(restored.ppf_experience,'EXACT_VERIFIED_RELEASE_EXPERIENCE_RETURNED');
 assert.equal(restored.ppf_disposition,'DISPROVEN');
 assert.equal(restored.ppf_reconsideration,'PPF_EXACT_RELEASE_HOLD_RECORDED');
 assert.equal(restored.execution_authorized,false);
 assert.equal(restored.recovered,true);
 revoked=true;
 assert.equal((await host.callback(notice,metadata)).status,'EXTERNAL_OUTCOME_TARGET_UNVERIFIED');
 assert.deepEqual([reads,records],[1,1]);
});
