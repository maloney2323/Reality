import test from 'node:test';
import assert from 'node:assert/strict';
import { AUTONOMOUS_CAPABILITY_LOOP_VERSION, detectCapabilityGap, confirmCapabilityGap, createSandboxExperiment, authorizeSandboxExperiment, validateSandboxResult } from '../src/reality-autonomous-capability-loop-v1.0.js';
import { discoverAutonomousWork, CAPABILITY_GAP_DETECTOR_VERSION } from '../src/reality-capability-gap-detector-v1.0.js';
import { AUTONOMOUS_CLOSURE_VERSION, runAutonomousClosurePass } from '../src/reality-autonomous-closure-orchestrator-v1.0.js';

test('v1.0 capability loop preserves governance', () => {
  // This module is v0.2.0 despite its historical -v1.0 path; assert its real contract.
  assert.equal(AUTONOMOUS_CAPABILITY_LOOP_VERSION, '0.2.0');
  const gap = detectCapabilityGap({ consequence: { gap: 'MISSING_CAPABILITY', subject: 'customer_follow_up' }, workItem: { id: 'work-1', work_key: 'follow-up' } });
  const confirmed = confirmCapabilityGap(gap, { historicalFailureRefs: ['failure-1'], verificationSuiteRef: 'suite-1' });
  const experiment = createSandboxExperiment({ confirmedGap: confirmed, primaryWorldlineId: 'worldline-1' });
  assert.equal(experiment.production_graph_write_permitted, false);
  const authorized = authorizeSandboxExperiment(experiment, { authorizationRef: 'auth-1', authorizedBy: 'human-1' });
  const verified = validateSandboxResult(authorized, { synthesizedCapability: { id: 'customer_follow_up' }, frozenRegression: { passed: true }, isolatedVerification: { verified: true }, capabilitySignature: 'sig-1' });
  assert.equal(verified.state, 'SANDBOX_VERIFIED');
});

test('v1.0 work discovery is economic but cannot invent revenue', () => {
  assert.equal(CAPABILITY_GAP_DETECTOR_VERSION, 'reality-capability-gap-detector-v1.0');
  const work = discoverAutonomousWork({
    observations: [
      { id: '1', work_key: 'follow-up', occurred_at: '2026-09-01T12:00:00Z', evidence_ref: 'e1', expected_revenue: 200 },
      { id: '2', work_key: 'follow-up', occurred_at: '2026-09-15T12:00:00Z', evidence_ref: 'e2', expected_revenue: 200 },
      { id: '3', work_key: 'follow-up', occurred_at: '2026-09-29T12:00:00Z', evidence_ref: 'e3', expected_revenue: 200 },
      { id: '4', work_key: 'ops', occurred_at: '2026-09-29T13:00:00Z', evidence_ref: 'e4' },
      { id: '5', work_key: 'ops', occurred_at: '2026-09-30T13:00:00Z', evidence_ref: 'e5' }
    ],
    minRevenue: 100
  });
  assert.equal(work.length, 2);
  assert.equal(work[0].expected_revenue, 200);
  assert.equal(work[1].expected_revenue, null);
});

test('v1.0 closure is explicitly versioned', () => {
  assert.equal(AUTONOMOUS_CLOSURE_VERSION, '1.0.0');
});


const currentObservation=(id,days=0)=>({
 id,kind:'OBSERVED',claim:'An inventory reconciliation was missed',
 continuity_root_id:'root-a',worldline_id:'worldline-a',
 work_key:'inventory-reconciliation',work_kind:'RECURRING_OPERATION',
 occurred_at:new Date(Date.now()-days*86400000).toISOString(),
 evidence_refs:['receipt:'+id],objective:'Reconcile inventory against the source of record'
});
const scopedUniverse=evidence=>({
 worldId:'world-a',continuityRootId:'root-a',worldlineId:'worldline-a',evidence
});
test('Universe and closure preserve recurring evidence as one unauthorized work proposal',async()=>{
 const first=currentObservation('a',7),second=currentObservation('b',1);
 const universe=scopedUniverse([first,second]);
 const result=await runAutonomousClosurePass({universe});
 assert.equal(result.state,'NO_CAPABILITY_GAP');
 assert.equal(result.work_discovery.length,1);
 const [candidate]=result.work_discovery;
 assert.equal(candidate.work_key,'inventory-reconciliation');
 assert.equal(candidate.kind,'RECURRING_OPERATION');
 assert.equal(candidate.recurrence_count,2);
 assert.deepEqual(candidate.evidence_refs,['receipt:a','receipt:b']);
 assert.equal(candidate.state,'PROPOSED');
 assert.equal(candidate.independent_qualification_verified,false);
 assert.equal(candidate.external_effects_permitted,false);
 assert.equal(candidate.execution_authorized,false);
 assert.equal(candidate.authorization_required,true);
 assert.equal(candidate.authority,'NONE_UNLESS_EXPLICITLY_ESTABLISHED');
 assert.equal(result.resumed_work_item_id,null);
 const reversed=await runAutonomousClosurePass({universe:scopedUniverse([second,first])});
 assert.equal(reversed.work_discovery[0].work_id,candidate.work_id);
 const alreadyKnown=await runAutonomousClosurePass({universe,existingWork:[candidate]});
 assert.deepEqual(alreadyKnown.work_discovery,[]);
 const foreign=await runAutonomousClosurePass({universe,existingWork:[{...candidate,worldline_id:'other'}]});
 assert.equal(foreign.work_discovery[0].work_id,candidate.work_id);
});

test('predictions, unscoped observations, duplicates and historical-only claims cannot create recurrence',async()=>{
 const a=currentObservation('a',3);
 const b=currentObservation('b',1);
 const scoped=scopedUniverse([a,a,{...b,kind:'HYPOTHESIS'},{...b,kind:'PREDICTION'},
  {...b,kind:'VERIFIED_OUTCOME'},{...b,worldline_id:'another'},{...b,continuity_root_id:null},
  {...b,evidence_window:'HISTORICAL_LINEAGE'},{...b,evidence_refs:[]},
  {...b,occurred_at:new Date(Date.now()+86400000).toISOString()}]);
 const result=await runAutonomousClosurePass({universe:scoped,
  reasoner:{reason:async()=>({decisions:[{...b,execution_authorized:true}],observations:[b]})}});
 assert.equal(result.work_discovery.length,1);
 assert.equal(result.work_discovery[0].recurrence_count,1);
 assert.equal(result.work_discovery[0].state,'EVIDENCE_NEEDED');
 assert.equal(result.work_discovery[0].execution_authorized,false);
 const conflict=await runAutonomousClosurePass({universe:scopedUniverse([a,{...a,work_key:'different'}])});
 assert.deepEqual(conflict.work_discovery,[]);
});


test('receipt aliases and operational-event aliases do not manufacture recurrence',async()=>{
 const a=currentObservation('a',3);
 const b=currentObservation('b',2);
 const alias={...b,evidence_refs:['receipt:a','receipt:b']};
 const c={...currentObservation('c',1),evidence_refs:['receipt:b']};
 const r=await runAutonomousClosurePass({universe:scopedUniverse([c,a,alias])});
 assert.equal(r.work_discovery[0].recurrence_count,1);
 assert.equal(r.work_discovery[0].state,'EVIDENCE_NEEDED');
 const sameEvent=await runAutonomousClosurePass({universe:scopedUniverse([
  {...a,operational_event_id:'source-event'}, {...b,operational_event_id:'source-event'}
 ])});
 assert.equal(sameEvent.work_discovery[0].recurrence_count,1);
});

test('contested and opposing source observations go to evidence resolution, not work discovery',async()=>{
 const a=currentObservation('a',3);
 const b=currentObservation('b',2);
 for(const conflict of [{...b,status:'CONTRADICTED'},{...b,claim:'Not '+a.claim}]){
  const r=await runAutonomousClosurePass({universe:scopedUniverse([a,conflict])});
  assert.deepEqual(r.work_discovery,[]);
  const [resolution]=r.work_discovery_evidence_resolution;
  assert.equal(resolution.status,'EVIDENCE_RESOLUTION_REQUIRED');
  assert.equal(resolution.execution_authorized,false);
  assert.ok(resolution.evidence_refs.includes('receipt:b'));
 }
});

test('the same scoped PPF evidence changes Work Discovery order without altering qualification',async()=>{
 const history=(key,days)=>days.map((day,i)=>({
  ...currentObservation(key+'-'+i,day),work_key:key,
 }));
 const present=(key,patch={})=>({
  id:'current:'+key,kind:'OBSERVED',claim:'A bounded current read did not find a later success.',
  continuity_root_id:'root-a',worldline_id:'worldline-a',
  evidence_type:'SCOPED_WORK_RECURRENCE_READBACK',status:'NO_LATER_SUCCESS_OBSERVED_IN_BOUNDED_READ',
  checked_at:new Date().toISOString(),objective_id:'confirmed-goal',work_key:key,
  evidence_refs:['current-receipt:'+key],execution_authorized:false,...patch,
 });
 const slow=history('longer-window',[19,11,3]);
 const urgent=history('nearer-window',[6,3.5,1]);
 // The existing score alone keeps the longer-window candidate first.
 assert.equal(discoverAutonomousWork({observations:[...slow,...urgent].map(o=>({...o,kind:o.work_kind}))})[0].work_key,'longer-window');
 const rows=[...slow,...urgent,present('longer-window'),present('nearer-window')];
 let reasonerContext;
 const run=(evidence,existingWork=[])=>runAutonomousClosurePass({
  universe:scopedUniverse(evidence),existingWork,
  reasoner:{reason:async context=>{reasonerContext=context;return {decisions:[{execution_authorized:true}]};}},
 });
 const r=await run(rows);
 assert.equal(r.work_discovery[0].work_key,'nearer-window');
 const p=r.work_discovery[0].conditional_priority;
 assert.equal(p.kind,'PREDICTION');
 assert.equal(p.status,'CONDITIONAL_NOT_VERIFIED');
 assert.equal(reasonerContext.work_discovery_consequences.find(x=>x.work_key==='nearer-window'),p);
 assert.equal(r.work_discovery[0].state,'PROPOSED');
 assert.equal(r.work_discovery[0].independent_qualification_verified,false);
 assert.equal(r.work_discovery[0].execution_authorized,false);

 for(const changed of [
  present('nearer-window',{status:'LATER_SUCCESS_INDEPENDENTLY_OBSERVED'}),
  present('nearer-window',{checked_at:new Date(Date.now()-6*60000).toISOString()}),
  present('nearer-window',{worldline_id:'other-worldline'}),
 ]){
  const updated=await run([...rows.slice(0,-1),changed]);
  assert.equal(updated.work_discovery[0].work_key,'longer-window');
  assert.equal(updated.work_discovery[1].conditional_priority,undefined);
 }
 const dedup=await run(rows,[{work_key:'nearer-window',continuity_root_id:'root-a',worldline_id:'worldline-a'}]);
 assert.equal(dedup.work_discovery.length,1);
 assert.equal(dedup.work_discovery[0].work_key,'longer-window');
});
