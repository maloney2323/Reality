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
