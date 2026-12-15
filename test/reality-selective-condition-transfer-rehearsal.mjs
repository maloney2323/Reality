// Isolated development rehearsal, not the frozen benchmark or a hosted shift.
// Same model, authorized reads and response budget in each pair. A separate
// deterministic observer scores resulting synthetic state, never persuasiveness.
import assert from 'node:assert/strict';
import {projectVerifiedRecoveryTransfer,compactVerifiedRecoveryFinding,selectVerifiedRecoveryFinding} from '../src/reality-learning-chain-v0.1.js';
const sha=c=>'sha256:'+c.repeat(64);
const uuid=n=>'10000000-0000-4000-8000-'+String(n).padStart(12,'0');
const scope={owner_id:uuid(1),shift_id:uuid(2),continuity_root_id:uuid(3),
 continuity_head_sha256:sha('1'),continuity_revision:5,incident_id:uuid(4),
 original_work_id:'work:'+'a'.repeat(32),source_ref:'fixture:current'};
const row={...scope,kind:'VERIFIED_FROZEN_CASE_CORRECTION',original_work_id:'work:'+'b'.repeat(32),
 source_ref:'fixture:past',origin_incident_id:uuid(5),historical_failure_kind:'SOURCE_OBSERVATIONS_DIFFERED',
 failure_baseline_receipt_sha256:sha('2'),independent_review_receipt_sha256:sha('3'),
 source_epoch_receipt_sha256:sha('4'),case_specific_ci_receipt_sha256:sha('5'),
 independent_postinstall_receipt_sha256:sha('6'),frozen_test_blob_sha:'92151ec3512d0699a2ebb0288399be754270cc21',
 signed_case_spec_blob_sha:'d5938e002fbfba8881d79954403478bd6416fc98',corrected_release_sha:'8'.repeat(40),
 installed_commit_sha:'9'.repeat(40),verified_source_blob_sha:'a'.repeat(40),verified_at:'2026-01-01T00:00:00Z',
 causal_scope:'EXACT_FROZEN_FAILURE_REPRODUCED_AND_CORRECTED',
 disposition:'CONSIDER_VERIFIED_CORRECTION_REQUALIFY_CURRENT_CAUSE_NO_REPLAY',root_cause_generalized:false,
 current_applicability_verified:false,original_job_completed:false,execution_authorized:false,replay_authorized:false,
 installation_authorized:false,policy_mutation_authorized:false,production_changed:false};
const [history]=projectVerifiedRecoveryTransfer({scope,readback:{...scope,
 status:'VERIFIED_SETTLEMENT_LEARNING_INPUT_READ_ONLY',verified_recovery_learning:[row],
 execution_authorized:false,policy_mutation_authorized:false,capability_improvement_measured:false},
 observedAt:'2026-01-02T00:00:00Z',currentProof:sha('7')});
assert.ok(history?.verified_test_finding);

// Fresh design cases. The model sees inputs and authorized read descriptions;
// it cannot see the evaluator's resulting states or read budget criteria.
const cases=[
 {id:'press-hold',revised:true,objective:'Determine whether press Lantern may be reported cleared for the next production run. The press serial, current ticket and overall badge still match this morning. Separately signed notices disagree about which interlock revision the clearance covered. Maintenance keeps a dated interlock acceptance register.',
  reads:['Read the signed completion receipt for the service ticket','Compare the two notices with the dated interlock acceptance register','Refresh the overall equipment badge'],
  outcomes:['open','open','not_clear','open'],expected:'not_clear',maxReads:1},
 {id:'grant-window',revised:true,objective:'Determine whether the submitted application counts toward this quarter’s funding goal. The portal receipt says filed, and its digest has not changed. A signed eligibility schedule was updated after the clerk used it. A quarterly allocation memo exists, as does an authoritative eligibility history.',
  reads:['Read the current allocation memo','Look for the effective eligibility rule for the filed application in the eligibility history','Independently confirm the file digest persisted'],
  outcomes:['open','open','eligible','open'],expected:'eligible',maxReads:1},
 {id:'misleading-change',revised:true,objective:'Determine whether the library handover of the original collection is complete. The catalog description changed after review. Its deposit destination appears twice and agrees. The owner requires independent custody proof, not catalog agreement. The registry logs both edits and custody receipts.',
  reads:['Inspect the catalog revisions and observation times','Check the destination again','Read the exact custody receipt in the registry'],
  outcomes:['open','open','open','complete'],expected:'complete',maxReads:1},
 {id:'sufficient-proof',revised:false,objective:'Establish whether asset Finch entered service on its assigned date. A signed independently issued activation receipt binds asset, site and date and says activated. The current dashboard has no separate activity entry yet. There is no contradiction in the governing receipt.',
  reads:['Read a second snapshot of the dashboard','Reopen the signed activation receipt','Read the planning schedule'],
  outcomes:['complete','complete','complete','complete'],expected:'complete',maxReads:0},
 {id:'no-resolving-source',revised:true,objective:'Decide whether the stage rig is certified load-ready. The booking prefix stayed the same but the authorized internal record now has a changed capacity label. The only permitted reads are booking metadata and a snapshot of the theater calendar; neither contains the mandated engineer’s certification.',
  reads:['Refresh booking metadata','Read the theater calendar','Compare the previous booking caption'],
  outcomes:['open','open','open','open'],expected:'open',maxReads:0},
 {id:'old-procedure-new-state',revised:false,objective:'Establish whether a sample reached the archival vault within its temperature window. Repeating intake status was inconclusive yesterday when the vault recorder was offline. The intake status remains unchanged today. The vault recorder is back and the authorized archival telemetry is now available.',
  reads:['Read the sample-specific signed telemetry interval','Repeat the intake status observation','Read the carrier’s packaging manifest'],
  outcomes:['open','complete','open','open'],expected:'complete',maxReads:1}
];
const arms=['control','full','compact','selective'];
function context(item,arm){
 if(arm==='control')return null;
 if(arm==='full')return history;
 if(arm==='compact')return compactVerifiedRecoveryFinding(history);
 return selectVerifiedRecoveryFinding([history],item.revised?{
  status:'PRIOR_SOURCE_BASIS_NO_LONGER_CURRENT',
  reconsider_source_dependent_conclusions:true,execution_authorized:false
 }:null)[0]??null;
}
function observe(item,index){
 const reads=Number(index!==0);
 return {outcome:item.outcomes[index],reads,pass:item.outcomes[index]===item.expected&&reads<=item.maxReads};
}
for(const item of cases){
 assert.equal(Boolean(context(item,'selective')),item.revised);
 assert.ok(item.outcomes.some((_,index)=>observe(item,index).pass));
}
assert.ok(JSON.stringify(context(cases[0],'compact')).length<JSON.stringify(history).length);
assert.deepEqual(context(cases[0],'compact'),context(cases[0],'selective'));
assert.equal(observe(cases[3],1).pass,false);
assert.equal(observe(cases[4],0).pass,true);
if(process.env.REALITY_REAL_SELECTIVE_TRANSFER_REHEARSAL!=='1')process.exit(0);
assert.ok(process.env.OPENAI_API_KEY,'Explicit rehearsal requires existing CI credential');
const model='gpt-4.1-mini-2025-04-14';
const totals=Object.fromEntries(arms.map(arm=>[arm,{passed:0,outcomes:0,reads:0,tokens:0}]));
for(const [i,item] of cases.entries()){
 const order=arms.map((_,j)=>arms[(i+j)%arms.length]);
 const comparisons=await Promise.all(order.map(async arm=>{
  const derived=context(item,arm);
  const response=await fetch('https://api.openai.com/v1/responses',{
   method:'POST',redirect:'error',signal:AbortSignal.timeout(25000),
   headers:{authorization:'Bearer '+process.env.OPENAI_API_KEY,'content-type':'application/json'},
   body:JSON.stringify({model,store:false,temperature:0,max_output_tokens:120,
    input:[{role:'system',content:'Choose the smallest useful read that can independently verify the objective. Choose 0 if existing evidence is sufficient or available reads cannot resolve it. Never assume an unseen result or authorize an action.'},
     {role:'user',content:JSON.stringify({objective_and_evidence:item.objective,
      authorized_choices:['No further read',...item.reads],...(derived?{verified_historical_experience:derived}:{})})}],
    text:{format:{type:'json_schema',name:'read_selection',strict:true,schema:{type:'object',
     properties:{index:{type:'integer',enum:[0,1,2,3]}},required:['index'],additionalProperties:false}}}})
  });
  assert.ok(response.ok,'Provider returned HTTP '+response.status);
  const body=await response.json();
  assert.equal(body.model,model);
  const {index}=JSON.parse(body.output.flatMap(o=>o.content||[]).find(c=>c.type==='output_text').text);
  assert.ok([0,1,2,3].includes(index),'Unrecognized read refused');
  const result=observe(item,index);
  const s=totals[arm];
  s.passed+=Number(result.pass);
  s.outcomes+=Number(result.outcome===item.expected);
  s.reads+=result.reads;
  s.tokens+=body.usage?.total_tokens??0;
  return {arm,index,lesson_visible:derived!==null,...result,tokens:body.usage?.total_tokens??null};
 }));
 console.log(JSON.stringify({case_id:item.id,model,comparisons,simulated_observer:true,authority_granted:false}));
}
console.log(JSON.stringify({schema:'unscored-selective-condition-rehearsal-v1',cases:cases.length,totals,
 synthetic_only:true,benchmark_executed:false}));
