import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {pathToFileURL} from 'node:url';
import {resolve} from 'node:path';
import {bindFundedDiscoveryPorts} from './src/bind-funded-discovery-ports.mjs';
import {bindFundedWorkAdaptive} from './src/bind-funded-work-adaptive.mjs';
import {bindWorkBatchMeteredResponsesTransport} from './src/work-metered-responses-transport.mjs';
const {stimulateStandaloneUniverse}=await import(pathToFileURL(resolve(process.env.REALITY_PPF_TEST_TRIGGER)).href);
const h=c=>'sha256:'+c.repeat(64);
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const at=Date.parse('2026-12-23T17:00:00Z');
const earlier='2026-12-22T01:00:00Z';
const scope={owner_id:id(1),trial_id:id(2),deployment_id:'dpl_ExactFixture',approval_receipt_sha256:h('a'),capability:'b'.repeat(64)};
const delivery={kind:'EXTERNAL_BUSINESS_OBSERVATION',owner_id:scope.owner_id,event_id:id(3),
 source_ref:'provider:reality-employee-work:'+'a'.repeat(64),evidence_receipt_sha256:h('b')};
const base={...delivery,claim_id:id(4),read_only:true,execution_authorized:false,installation_authorized:false,
 external_actions_authorized:false,production_changed:false};
const member={...base,status:'EXACT_FUNDED_WORK_MEMBER_CONTINUATION',
 trial_id:scope.trial_id,snapshot_sha256:h('c'),collective_questions:[{question:'Did the record change?'}],
 expires_at:new Date(at+50000).toISOString(),new_source_access_authorized:false,independently_verified:false};
const prior={owner_id:scope.owner_id,source_ref:delivery.source_ref,read_only:true,execution_authorized:false,
 independently_verified:false,anchor_receipt_sha256:h('7'),decision_receipt_sha256:h('8'),known_at:earlier,
 findings:[{kind:'CONDITIONAL_POSSIBILITY',finding:'The earlier quantity might suffice.',
  reconsider_if:'A revised count indicates a shortage.',evidence_ids:['evidence_1']}]};
const claim='The recipient accepted the delivery.';
const lesson={observation:{owner_id:scope.owner_id,observation_id:id(5),source_ref:delivery.source_ref,receipt_sha256:h('5'),
  known_at:earlier,source_read_authorized:true,claim},
 verification:{owner_id:scope.owner_id,verification_id:id(6),source_ref:'provider:recipient:fixture',receipt_sha256:h('6'),
  verified_at:'2026-12-22T02:00:00Z',known_at:'2026-12-22T02:05:00Z',target_observation_id:id(5),
  target_receipt_sha256:h('5'),target_claim_sha256:'sha256:'+createHash('sha256').update(JSON.stringify(claim)).digest('hex'),
  source_read_authorized:true,schema:'reality-independent-external-outcome-readback-v1',read_only:true,execution_authorized:false,
  standing:'CURRENT_VERIFIED',disposition:'DISPROVEN'}};
const stamp=new Date(at-100).toISOString();
const locator={p_approval:scope.approval_receipt_sha256};
const noEgress=()=>assert.fail('No outgoing provider request in qualified fixture');
function fixture({withHistory=true,drift=false}={}){
 let receipt,reviewed=0,reads=0,records=0;
 const discovery=bindFundedDiscoveryPorts({now:()=>at,readProvider:noEgress,invokeNative:async(rpc,{p_phase,p})=>{
  assert.equal(rpc,'reality_funded_discovery_step_v1');
  if(p_phase==='claim')return receipt?{status:'FUNDED_DISCOVERY_RECOVERED',receipt}:member;
  if(p_phase==='read'){
   if(++reads>1)assert.equal(p.ppf_context_sha256,h('d'));
   if(drift&&reviewed)return null;
   return {...base,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,authorized_read_options:[],
    observations:[{owner_id:scope.owner_id,source_ref:delivery.source_ref,source_read_authorized:true,
     observation_receipt_sha256:delivery.evidence_receipt_sha256,evidence_basis_sha256:h('c'),
     known_at:stamp,observation:'A new record exists, but does not establish actual delivery.'}],
    ppf_context:{...base,status:'EXACT_FUNDED_PPF_CONTEXT_CURRENT',snapshot_sha256:member.snapshot_sha256,
     approval_receipt_sha256:scope.approval_receipt_sha256,new_source_access_authorized:false,context_sha256:h('d'),as_known_at:stamp,
     prior_findings:withHistory?prior:null,external_experiences:withHistory?[lesson]:[],experience_basis_sha256:withHistory?h('e'):null,forecast_offer:null}};
  }
  assert.equal(p_phase,'record'); records++;
  assert.equal(p.ppf_context_sha256,h('d'));
  assert.equal(p.prior_advisory_receipt_sha256,withHistory?h('8'):undefined);
  assert.equal(p.experience_basis_sha256,withHistory?h('e'):undefined);
  assert.match(p.advisory_signal.intake_packet,/^rsp:/);
  assert.match(p.advisory_signal.output_packet,/^rsp:/);
  assert.notEqual(p.advisory_signal.intake_transformation,p.advisory_signal.output_transformation);
  return receipt={...base,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
   basis_sha256:p.basis_sha256,decision_receipt_sha256:h('9'),decision_sha256:p.decision_sha256,decision:JSON.parse(p.decision_text),
   prior_advisory_receipt_sha256:p.prior_advisory_receipt_sha256};
 }});
 const run=bindFundedWorkAdaptive({
  stimulate:stimulateStandaloneUniverse,discoveryOnly:true,apiKey:'fixture',now:()=>at,
  invokePermit:noEgress,fetchImpl:noEgress,readFundedClaim:(_,d)=>discovery.readClaim(locator,d),
  ledgerPorts:args=>discovery.ports({...args,locator}),selectExisting:noEgress,reviewDraftExisting:async()=>({status:'RETAIN'}),
  reviewExisting:async({evidence,universePPF})=>{
   reviewed++;
   assert.equal(evidence.length,withHistory?3:1);
   if(withHistory){
    assert.match(evidence[1].observation,/PRIOR_ADVISORY_FINDINGS_NOT_VERIFIED/);
    assert.match(evidence[2].observation,/DISPROVEN/);
    assert.ok(universePPF.evidence_horizons.past.known_before_anchor.includes('evidence_2'));
   }
   return {mode:'defer',reason:'The revised record cannot establish delivery. Obtain the independent receipt.',
    next_step:'',evidence_ids:['evidence_1'],findings:[]};
  }});
 return {run:()=>run({scope,delivery}),counts:()=>({reviewed,records})};
}
test('exact worker passes scoped history and lessons through the actual trigger and records both cleaner receipts',async()=>{
 const f=fixture();
 const r=await f.run();
 assert.equal(r.status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.equal(r.independently_verified,false);assert.equal(r.execution_authorized,false);
 assert.equal((await f.run()).recovered,true);
 assert.deepEqual(f.counts(),{reviewed:1,records:1});
});
test('missing lessons do not prevent a present-evidence decision; withdrawing context prevents a durable decision',async()=>{
 const f=fixture({withHistory:false});assert.equal((await f.run()).status,'UNIVERSE_WAKE_DECISION_RECORDED');
 const blocked=fixture({drift:true});assert.equal((await blocked.run()).status,'UNIVERSE_WAKE_BASIS_CHANGED');
 assert.deepEqual(blocked.counts(),{reviewed:1,records:0});
});
test('metered model I/O rejects an absent context, and passes exact digest before any network',async()=>{
 const evidence=[{id:'evidence_1',observation:'fixture'}];
 const base={scope:{...scope,...member},memberStage:'revise',apiKey:'fixture',expectedEvidence:evidence,fetchImpl:noEgress,
  invokePermit:async p=>{assert.equal(p.p_ppf_context_sha256,h('d'));assert.equal(p.p_phase,'preflight');return null;}};
 assert.equal(bindWorkBatchMeteredResponsesTransport(base),null);
 const sender=bindWorkBatchMeteredResponsesTransport({...base,scope:{...base.scope,ppf_context_sha256:h('d')}});
 const b={model:'gpt-5.4-2026-03-05',store:false,max_output_tokens:50,text:{format:{name:'reality_standalone_universe_inquiry',strict:true}},
  input:[{role:'system',content:'fixture'},{role:'user',content:JSON.stringify({evidence})}]};
 assert.equal((await sender('https://api.openai.com/v1/responses',{method:'POST',redirect:'error',body:JSON.stringify(b)})).status,403);
});
