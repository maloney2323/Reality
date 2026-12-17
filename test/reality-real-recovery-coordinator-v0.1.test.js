import test from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {readFileSync} from 'node:fs';
import './reality-original-job-recovery-diagnosis-v0.1.test.js';
import {personalGoalScope} from '../src/reality-personal-goal-readback-v0.1.js';
import {createContinuitySpine} from '../src/reality-continuity-spine-v2.0.js';
import {
 projectOriginalJobRecoveryLoop,inspectAuthenticatedOriginalJobRecoveryLoop,
} from '../src/reality-real-recovery-coordinator-v0.1.js';
const owner=randomUUID(),conversationId=randomUUID();
const session={user_id:owner,config:{url:'https://example.supabase.co'}};
const work='work:24cda9611404e9bcb47909976067605c';
const scope=personalGoalScope({userId:owner,conversationId});
const spine=createContinuitySpine({
 continuityRootId:scope.root,worldlineId:scope.worldline,subjectId:owner,
});
const verifiedEvidence=Object.freeze({
 original_work_id:work,
 recovery_receipt_id:'e54ec3ff-4a8e-5a15-b69d-9e5c592fbc23',
 original_job_completed:false,
 external_action_performed:false,
 execution_authorized:false,
 status:'LATER_SUCCESSFUL_CI_RUN_INDEPENDENTLY_OBSERVED',
 later_success:{run_url:'https://github.com/maloney2323/Reality/actions/runs/40605639502'},
 historical_run_urls:[
  'https://github.com/maloney2323/Reality/actions/runs/40591283500',
 ],
});
const goal={principal_id:owner,conversation_id:conversationId,scope,
 state:{continuity_root_id:spine.continuity_root_id,
  world_id:scope.world,active_goal_id:'goal:real',
  active_goal:{goal_id:'goal:real',status:'ACTIVE',user_confirmed:true}},
};
test('live original-job coordinator calls actual v1 capability cognition with same original identity',async()=>{
 let calls=0;
 const report=await inspectAuthenticatedOriginalJobRecoveryLoop({
  session,conversationId,workId:work,
  env:{VERCEL_ENV:'preview'},
  inspectEvidence:async params=>{
   assert.equal(params.workId,work);assert.equal(params.conversationId,conversationId);
   calls++;return verifiedEvidence;
  },
  readGoal:async()=>goal,
 });
 assert.equal(calls,1);
 assert.equal(report.original_work_id,work);
 assert.equal(report.recovery_receipt_id,verifiedEvidence.recovery_receipt_id);
 assert.equal(report.capability_engine_state,'NO_CAPABILITY_GAP');
 assert.equal(report.current_decision,'RECHECK_ACCEPTANCE_NO_UPGRADE_NEEDED');
 assert.equal(report.provider_passing_run,verifiedEvidence.later_success.run_url);
 assert.equal(report.timeline.length,7);
 assert.equal(report.total_stages,7);
 assert.equal(report.real_original_job_restored,true);
 assert.equal(report.real_provider_observation,true);
 assert.equal(report.real_new_upgrade_executed,false);
 assert.equal(report.original_job_resumed,false);
 assert.equal(report.original_job_completed,false);
 assert.equal(report.action_authorized,false);
 assert.equal(report.external_action_performed,false);
});
test('absence of later success blocks upgrade rather than imagining a missing capability',async()=>{
 const report=await inspectAuthenticatedOriginalJobRecoveryLoop({
  session,conversationId,workId:work,env:{VERCEL_ENV:'preview'},
  inspectEvidence:async()=>({
   ...verifiedEvidence,
   status:'NO_LATER_VERIFIED_SUCCESS_IN_BOUNDED_PROVIDER_WINDOW',
   later_success:null,
  }),
  readGoal:async()=>goal,
 });
 assert.equal(report.current_decision,'BLOCKED_REQUIRES_ROOT_CAUSE_DIAGNOSIS');
 assert.equal(report.timeline[3].state,'NOT_PROVEN');
 assert.equal(report.timeline[4].state,'BLOCKED_UNPROVEN_GAP');
 assert.equal(report.original_job_completed,false);
});
test('foreign session, changed goal and forged completion are rejected',async()=>{
 await assert.rejects(inspectAuthenticatedOriginalJobRecoveryLoop({
  session:{user_id:'outside'},conversationId,workId:work,
 }),/LIVE_LOOP_AUTHENTICATED_SCOPE_REQUIRED/);
 await assert.rejects(inspectAuthenticatedOriginalJobRecoveryLoop({
  session,conversationId,workId:work,env:{VERCEL_ENV:'preview'},
  inspectEvidence:async()=>verifiedEvidence,
  readGoal:async()=>({...goal,state:{...goal.state,active_goal:{...goal.state.active_goal,status:'CANCELLED'}}}),
 }),/LIVE_LOOP_ORIGINAL_USER_GOAL_UNVERIFIED/);
 assert.throws(()=>projectOriginalJobRecoveryLoop({
  originalWorkId:work,conversationId,
  evidence:{...verifiedEvidence,original_job_completed:true},
  cognitionState:{state:'NO_CAPABILITY_GAP'},goalId:'goal:real',
 }),/LIVE_LOOP_ORIGINAL_WORK_EVIDENCE_REQUIRED/);
});
test('verified later run cannot be substituted from another repository or trust a claimed missing capability',()=>{
 assert.throws(()=>projectOriginalJobRecoveryLoop({
  originalWorkId:work,conversationId,
  evidence:{...verifiedEvidence,later_success:{run_url:'https://github.com/evil/else/actions/runs/1'}},
  cognitionState:{state:'NO_CAPABILITY_GAP'},goalId:'goal:real',
 }),/LIVE_LOOP_PROVIDER_SUCCESS_REF_MISSING/);
 assert.throws(()=>projectOriginalJobRecoveryLoop({
  originalWorkId:work,conversationId,
  evidence:verifiedEvidence,cognitionState:{state:'REACTIVATION_READY'},goalId:'goal:real',
 }),/LIVE_LOOP_UNPROVEN_CAPABILITY_CLASSIFICATION/);
});
test('live endpoint permits only exact authenticated read-only request',()=>{
 const api=readFileSync(new URL('../api/reality/personal-recovery-loop.js',import.meta.url),'utf8');
 assert.match(api,/!\['GET','POST'\]\.includes\(req\.method\)/);
 assert.match(api,/assertSameOrigin/);
 assert.match(api,/recordAuthenticatedRecoveryDiagnosis/);
 assert.match(api,/authenticatedChatSession/);
 assert.match(api,/inspectAuthenticatedOriginalJobRecoveryLoop/);
 assert.doesNotMatch(api,/method:'POST'|githubWrite|executeSelfBuild|issueBoundExecutionApproval/);
});
test('user interface runs same original job without approval inference or false completion',()=>{
 const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
 const script=html.match(/<script\b[^>]*>([\s\S]*?)<\/script>/i)?.[1];
 assert.ok(script);assert.doesNotThrow(()=>new Function(script));
 assert.match(script,/Run recovery loop · Save findings/);
 assert.match(script,/RUN_AND_RECORD_RECOVERY_DIAGNOSIS/);
 assert.match(script,/info\.diagnosis_saved!==true/);
 assert.match(script,/\/api\/reality\/personal-recovery-loop/);
 assert.match(script,/original_job_completed!==false/);
 assert.match(script,/external_action_performed!==false/);
 assert.match(script,/Original job remains unfinished/);
 assert.match(script,/current_decision/);
});

test('original repair acceptance module exposes evidence classifier',async()=>{
 const module=await import('../src/reality-original-job-acceptance-v0.1.js');
 assert.equal(typeof module.classifyOriginalRepairAcceptance,'function');
 assert.equal(typeof module.saveAuthenticatedOriginalRepairAssessment,'function');
});

test('actual historical Git source and current source classify corrected assertion without claiming job closure',async()=>{
 const {execFileSync}=await import('node:child_process');
 const {classifyOriginalRepairAcceptance}=await import('../src/reality-original-job-acceptance-v0.1.js');
 const sourcePath='test/reality-personal-discovered-work-handoff-v0.1.test.js';
 // Keep a byte-exact witness for CI checkouts that cannot resolve the source
 // path at the merge. Do not treat another branch's current source as history.
 const {createHash}=await import('node:crypto');
 let pinned;
 try{
  pinned=execFileSync('git',['show','c8f0b861e1fac6cda7826aed9f36a2666d124eda:'+sourcePath],{stdio:['ignore','pipe','pipe']});
 }catch(error){
  if(error.status!==128)throw error;
  pinned=readFileSync(new URL('./fixtures/reality-personal-discovered-work-handoff-c8f0b86.txt',import.meta.url));
 }
 const gitBlob=createHash('sha1').update('blob '+pinned.length+'\0').update(pinned).digest('hex');
 assert.equal(gitBlob,'aa5255dc668d3f5c739c85820703b0eeefb315aa','pinned historical source blob changed');
 const historical=pinned.toString('utf8');
 const current=readFileSync(new URL('../'+sourcePath,import.meta.url),'utf8');
 const report={
  original_work_id:'work:24cda9611404e9bcb47909976067605c',
  original_job_completed:false,action_authorized:false,
  external_action_performed:false,current_decision:'RECHECK_ACCEPTANCE_NO_UPGRADE_NEEDED',
  provider_status:'LATER_SUCCESSFUL_CI_RUN_INDEPENDENTLY_OBSERVED',
  provider_passing_run:'https://github.com/maloney2323/Reality/actions/runs/40605639502',
 };
 const issue={number:143,state:'open',title:'Reality recurring work: repair repeated Reality Governed Execution Engine v0.1 failures'};
 const accepted=classifyOriginalRepairAcceptance({
  report,oldSource:historical,newSource:current,issue,
 });
 assert.equal(accepted.source_correction_verified,true);
 assert.equal(accepted.full_original_job_completed,false);
 assert.equal(accepted.owner_authorized_issue_closure,false);
 assert.throws(()=>classifyOriginalRepairAcceptance({
  report,oldSource:current,newSource:current,issue,
 }),/ACCEPTANCE_HISTORICAL_TEST_CAUSE_OR_FIX_NOT_CONFIRMED/);
});

test('owner repair-source verification is same-work and never closes the issue',()=>{
 const api=readFileSync(new URL('../api/reality/personal-repair-acceptance.js',import.meta.url),'utf8');
 const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
 const script=html.match(/<script\b[^>]*>([\s\S]*?)<\/script>/i)?.[1];
 assert.ok(script);assert.doesNotThrow(()=>new Function(script));
 assert.match(api,/authenticatedChatSession/);
 assert.match(api,/assertSameOrigin/);
 assert.match(api,/saveAuthenticatedOriginalRepairAssessment/);
 assert.match(api,/VERIFY_ORIGINAL_REPAIR_CAUSE/);
 assert.match(html,/Verify original repair · Save evidence/);
 assert.match(script,/p\.assessment_saved!==true/);
 assert.match(script,/p\.full_original_job_completed!==false/);
 assert.match(script,/p\.original_issue_closed!==false/);
 assert.doesNotMatch(api,/githubWrite|close_issue|executeSelfBuild|method:'PATCH'/);
});


test('authenticated recovery coordinator returns discovered work without scope or authority escalation',async()=>{
 const urls=['https://github.com/maloney2323/Reality/actions/runs/40591283500',
  'https://github.com/maloney2323/Reality/actions/runs/40591264324'];
 const operational={
  schema:'reality-verified-original-recovery-observations-v1',original_work_id:work,original_goal_id:'goal:real',
  checkpoint_receipt_id:verifiedEvidence.recovery_receipt_id,workflow_id:63,
  existing_work_keys:[],execution_authorized:false,
  failures:urls.map((receipt_ref,i)=>({
   receipt_ref,run_id:Number(receipt_ref.split('/').at(-1)),
   operational_event_id:'github-actions-run:'+receipt_ref.split('/').at(-1),
   observed_at:new Date(Date.now()-(i+1)*86400000).toISOString(),
  })),
 };
 const run=patch=>inspectAuthenticatedOriginalJobRecoveryLoop({
  session,conversationId,workId:work,env:{VERCEL_ENV:'preview'},readGoal:async()=>goal,
  inspectEvidence:async()=>({...verifiedEvidence,historical_run_urls:urls,operational_evidence:{...operational,...patch}}),
 });
 const report=await run();
 const [candidate]=report.work_discovery;
 assert.equal(candidate.state,'PROPOSED');
 assert.deepEqual([...candidate.evidence_refs].sort(),[...urls].sort());
 assert.equal(candidate.recurrence_count,2);
 assert.equal(candidate.execution_authorized,false);
 assert.equal(candidate.external_effects_permitted,false);
 assert.equal(candidate.independent_qualification_verified,false);
 assert.equal(report.original_job_completed,false);
 assert.deepEqual((await run({existing_work_keys:[candidate.work_key]})).work_discovery,[]);
 for(const bad of [{original_goal_id:'goal:foreign'},{original_work_id:'work:'+'f'.repeat(32)},
  {checkpoint_receipt_id:'different'},{execution_authorized:true},
  {failures:[operational.failures[0],operational.failures[0]]}])
  await assert.rejects(run(bad),/LIVE_LOOP_DISCOVERY_EVIDENCE_SCOPE_UNVERIFIED/);
});

test('authenticated recovery coordinator binds conditional Work Discovery priority to the current provider check',async()=>{
 const urls=[40591283500,40591264324,40591212500].map(id=>'https://github.com/maloney2323/Reality/actions/runs/'+id);
 const checkedAt=Date.now();
 const input={
  schema:'reality-verified-original-recovery-observations-v1',original_work_id:work,original_goal_id:'goal:real',
  checkpoint_receipt_id:verifiedEvidence.recovery_receipt_id,workflow_id:63,existing_work_keys:[],
  execution_authorized:false, source_success:null,source_checked_at:new Date(checkedAt).toISOString(),
  failures:urls.map((receipt_ref,i)=>({
   receipt_ref,run_id:Number(receipt_ref.split('/').at(-1)),
   operational_event_id:'github-actions-run:'+receipt_ref.split('/').at(-1),
   observed_at:new Date(checkedAt-(1+2*i)*86400000).toISOString(),
  })),
 };
 const run=overrides=>inspectAuthenticatedOriginalJobRecoveryLoop({
  session,conversationId,workId:work,env:{VERCEL_ENV:'preview'},readGoal:async()=>goal,
  inspectEvidence:async()=>({...verifiedEvidence,historical_run_urls:urls,operational_evidence:input,
   status:'NO_LATER_VERIFIED_SUCCESS_IN_BOUNDED_PROVIDER_WINDOW',later_success:null,...overrides}),
 });
 const report=await run();
 assert.equal(report.work_discovery.length,1);
 assert.ok(report.work_discovery[0].conditional_priority.evidence_refs.includes(verifiedEvidence.recovery_receipt_id));
 assert.equal(report.work_discovery[0].independent_qualification_verified,false);
 assert.equal(report.action_authorized,false);
 const newer=await run({status:verifiedEvidence.status,later_success:verifiedEvidence.later_success,
  operational_evidence:{...input,source_success:verifiedEvidence.later_success}});
 assert.equal(newer.work_discovery[0].conditional_priority,undefined);
 assert.equal(newer.action_authorized,false);
});

test('authenticated coordinator compares two tool-free advisories on identical evidence and rejects drift',async()=>{
 const {createRealityGovernedOpenAIGateway}=await import('../src/reality-governed-openai-gateway-v1.js');
 const urls=['https://github.com/maloney2323/Reality/actions/runs/40591283500',
  'https://github.com/maloney2323/Reality/actions/runs/40591264324'];
 const pass={run_url:verifiedEvidence.later_success.run_url,
  run_id:40605639502,head_sha:'a'.repeat(40)};
 const observed={...verifiedEvidence,historical_run_urls:urls,later_success:pass,operational_evidence:{
  schema:'reality-verified-original-recovery-observations-v1',original_work_id:work,
  original_goal_id:'goal:real',checkpoint_receipt_id:verifiedEvidence.recovery_receipt_id,
  workflow_id:63,source_success:pass,existing_work_keys:[],execution_authorized:false,
  failures:urls.map((receipt_ref,i)=>({
   receipt_ref,run_id:Number(receipt_ref.split('/').at(-1)),
   operational_event_id:'github-actions-run:'+receipt_ref.split('/').at(-1),
   observed_at:new Date(Date.now()-(i+1)*86400000).toISOString(),
  })),
 }};
 let reads=0;
 const bodies=[];
 const run=({changed=false,ungrounded=false,disabled=false}={})=>{
  reads=0; bodies.length=0;
  return inspectAuthenticatedOriginalJobRecoveryLoop({
   session,conversationId,workId:work,readGoal:async()=>goal,comparePPF:true,
   env:{VERCEL_ENV:'preview',REALITY_RECOVERY_PPF_COMPARISON_ENABLED:disabled?'false':'true',
    REALITY_STANDALONE_OPENAI_API_KEY:'fixture-key-not-real',REALITY_OPENAI_MODEL:'gpt-4.1-mini'},
   inspectEvidence:async()=>++reads===2&&changed?{...observed,
    later_success:{...pass,head_sha:'b'.repeat(40)},
    operational_evidence:{...observed.operational_evidence,source_success:{...pass,head_sha:'b'.repeat(40)}},
   }:observed,
   createGateway:cfg=>createRealityGovernedOpenAIGateway({...cfg,fetchImpl:async(url,options)=>{
    assert.equal(url,'https://api.openai.com/v1/responses');
    const body=JSON.parse(options.body);bodies.push(body);
    const p=JSON.parse(body.input[1].content).projection;
    return {ok:true,json:async()=>({status:'completed',id:p?'resp_universe':'resp_baseline',model:cfg.model,
     output:[{type:'message',content:[{type:'output_text',text:JSON.stringify({
      decision:p?'RECHECK_EXISTING_ACCEPTANCE':'INVESTIGATE_EXISTING_HANDOFF',
      evidence_refs:ungrounded?['invented']:[p?pass.run_url:urls[0]],
      consequence:'Verify the existing acceptance evidence before repeating repair work.',
     })}]}]})};
   }}),
  });
 };
 const result=await run();
 assert.equal(reads,2);
 assert.equal(bodies.length,2);
 const [control,upgrade]=bodies.map(x=>JSON.parse(x.input[1].content));
 assert.deepEqual(control.evidence,upgrade.evidence);
 assert.equal(control.projection,null);
 assert.ok(upgrade.projection.present.candidates.length);
 assert.ok(bodies.every(x=>x.model===bodies[0].model&&x.store===false&&x.tool_choice==='none'&&!Object.hasOwn(x,'tools')));
 assert.equal(result.ppf_comparison.evidence_gate_agreement.baseline,false);
 assert.equal(result.ppf_comparison.evidence_gate_agreement.universe,true);
 assert.equal(result.ppf_comparison.independent_operational_improvement_verified,false);
 assert.equal(result.ppf_comparison.execution_authorized,false);
 await assert.rejects(run({changed:true}),/RECOVERY_ADVISORY_COMPARISON_DRIFT/);
 await assert.rejects(run({ungrounded:true}),/RECOVERY_ADVISORY_RESPONSE_UNGROUNDED/);
 await assert.rejects(run({disabled:true}),/LIVE_LOOP_PPF_COMPARISON_NOT_ENABLED_OR_UNSCOPED/);
 assert.equal(bodies.length,0);
});
