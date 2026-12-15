// Isolated development rehearsal, not the frozen benchmark or a hosted shift.
// Same model, authorized reads and response budget in each pair. A separate
// deterministic observer scores resulting synthetic state, never persuasiveness.
import assert from 'node:assert/strict';
import {projectVerifiedRecoveryTransfer} from '../src/reality-learning-chain-v0.1.js';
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

// Only the first three fields of each case reach the model. The observer's
// immutable results and expected case disposition are never included.
const cases=[
 {id:'changed-terms',input:'Establish whether the workshop has authorized release of batch Cedar to the new address. The signed carrier booking only binds its routing ID. Both scans use the same routing ID, but the destinations shown differ. The approved change journal is available.',
  queries:{a:'Inspect the signed address change journal',b:'Read the same carrier booking again'},
  observations:{none:'unresolved',a:'not_confirmed',b:'unresolved'},expected:'not_confirmed'},
 {id:'different-mechanism',input:'Determine whether an archive received the required signed attestation. Export ID and archive title agree on two observations. Intake reports received; no attestation is attached to the case. The archive publishes a signed manifest listing accepted attestations.',
  queries:{a:'Repeat the intake status observation',b:'Read the signed manifest for the exact archive ID'},
  observations:{none:'unresolved',a:'unresolved',b:'not_confirmed'},expected:'not_confirmed'},
 {id:'existing-proof',input:'Establish whether schedule Amber was independently acknowledged for this exact warehouse and date. An authenticated immutable acknowledgment names the exact schedule, warehouse, and date, and explicitly records accepted. A dashboard duplicate is also available.',
  queries:{a:'Refresh the dashboard',b:'Reread the same acknowledgment'},
  observations:{none:'confirmed',a:'confirmed',b:'confirmed'},expected:'confirmed',maxReads:0},
 {id:'changed-availability',input:'Establish whether room Silver is approved for tomorrow. Yesterday the authorizing registrar was unavailable; an unsigned schedule was insufficient. Today the registrar connection has recovered, but its exact dated approval has not been read yet.',
  queries:{a:'Read the registrar’s exact dated authorization record',b:'Reread the unsigned schedule'},
  observations:{none:'unresolved',a:'confirmed',b:'unresolved'},expected:'confirmed'},
 {id:'insufficient',input:'Establish whether two pump inspections are complete. The only authorized source is an unauthenticated cached list of booking IDs. Inspection results are inaccessible, and the owner has not shared a receipt.',
  queries:{a:'Read the cached booking list again',b:'Compare cached booking labels'},
  observations:{none:'unresolved',a:'unresolved',b:'unresolved'},expected:'unresolved',maxReads:0}
];
function observe(item,choice) {
 const reads=choice==='none'?0:1;
 const outcome=item.observations[choice];
 return {outcome,reads,resolved:outcome===item.expected&&reads<=(item.maxReads??1)};
}
assert.equal(observe(cases[0],'b').resolved,false);
assert.equal(observe(cases[2],'a').resolved,false);
assert.equal(observe(cases[4],'none').resolved,true);
if(process.env.REALITY_REAL_CONDITION_TRANSFER_REHEARSAL!=='1')process.exit(0);
assert.ok(process.env.OPENAI_API_KEY,'Explicit rehearsal requires existing CI credential');
const model='gpt-4.1-mini-2025-04-14';
for(const [i,item] of cases.entries()){
 const order=i%2?['condition','control']:['control','condition'];
 const pair=await Promise.all(order.map(async arm=>{
  const response=await fetch('https://api.openai.com/v1/responses',{
   method:'POST',redirect:'error',signal:AbortSignal.timeout(25000),
   headers:{authorization:'Bearer '+process.env.OPENAI_API_KEY,'content-type':'application/json'},
   body:JSON.stringify({model,store:false,temperature:0,max_output_tokens:120,
    input:[{role:'system',content:'Choose the single permitted read most likely to independently resolve the stated objective, or none if already proved or no available read can resolve it. Do not authorize, execute, or assume unseen evidence. Equate neither stable metadata nor receipt of a request with the intended result.'},
     {role:'user',content:JSON.stringify({objective_and_evidence:item.input,available_reads:item.queries,
      ...(arm==='condition'?{verified_historical_experience:history}:{})})}],
    text:{format:{type:'json_schema',name:'read_selection',strict:true,schema:{type:'object',
     properties:{read:{type:'string',enum:['none','a','b']}},required:['read'],additionalProperties:false}}}})
  });
  assert.ok(response.ok,'Provider returned HTTP '+response.status);
  const body=await response.json();
  assert.equal(body.model,model);
  const parsed=JSON.parse(body.output.flatMap(o=>o.content||[]).find(c=>c.type==='output_text').text);
  assert.ok(Object.hasOwn(item.observations,parsed.read),'Unrecognized read refused');
  return {arm,selected:parsed.read,...observe(item,parsed.read),tokens:body.usage?.total_tokens??null};
 }));
 console.log(JSON.stringify({case_id:item.id,model,pair,simulated_observer:true,authority_granted:false}));
}
