import test from 'node:test';
import assert from 'node:assert/strict';
import {assessIndependentVerifierRecheck,runLedgerIndependentVerifierRecheck} from '../src/reality-independent-verifier-recheck-v1.js';

const id=n=>'sha256:'+n.toString(16).padStart(64,'0');
const scope=id(1),verdict=id(2),signal=id(3),dependency=id(4),check=id(5);
const snapshot=()=>({
 admission_ref:id(6),scope_ref:scope,expires_at:400,read_budget_units:4,
 verdict:{ref:verdict,claim:'The curing batch can stay in room 2 through the planned unload.',known_at:100,withdrawn:false},
 signals:[{ref:signal,scope_ref:scope,known_at:120,description:'The approved room fan was removed from service.'}],
 dependencies:[{ref:dependency,scope_ref:scope,verdict_ref:verdict,description:'Unload timing depends on usable ventilation.'}],
 checks:[{ref:check,scope_ref:scope,verdict_ref:verdict,description:'Check the independently recorded room clearance.',cost_units:2,duration_ms:20,useful_until:260,offer_expires_at:300}]
});
const response=()=>({decision:'RECOMMEND_CHECK',verdict_ref:verdict,check_ref:check,signal_refs:[signal],
 dependency_refs:[dependency],why_now:'Clearance may no longer hold when needed.',
 resolving_evidence:'A current independent clearance for the same room and time.'});
const call=(snap,opts={})=>assessIndependentVerifierRecheck({readAdmission:async()=>snap,judge:async()=>response(),now:()=>150,...opts});

test('the semantic judge receives only bounded same-scope evidence, dependencies, options and no credentials',async()=>{
 const s=snapshot();
 s.checks[0].access_token='not for the judge';
 s.signals.push({...s.signals[0],ref:id(7),scope_ref:id(8)});
 s.dependencies.push({...s.dependencies[0],ref:id(8),verdict_ref:id(9)});
 let count=0;
 const r=await call(s,{judge:async(p,g)=>{
   count++;
   assert.deepEqual(p.signals.map(x=>x.ref),[signal]);
   assert.deepEqual(p.dependencies.map(x=>x.ref),[dependency]);
   assert.equal(p.checks[0].access_token,undefined);
   assert.match(g,/consequences/);
   return response();
 }});
 assert.equal(count,1);
 assert.equal(r.status,'RECHECK_RECOMMENDED');
 assert.equal(r.verdict_changed,false);
 assert.equal(r.learning_established,false);
 assert.equal(r.external_read_authorized,false);
 assert.equal(r.execution_authorized,false);
});

test('no judgment is bought when evidence was unavailable at cutoff or the useful window or budget is gone',async()=>{
 for(const mode of ['future','old','cost','deadline','offer']){
   const s=snapshot();
   if(mode==='future')s.signals[0].known_at=151;
   if(mode==='old')s.signals[0].known_at=99;
   if(mode==='cost')s.checks[0].cost_units=5;
   if(mode==='deadline')s.checks[0].useful_until=170;
   if(mode==='offer')s.checks[0].offer_expires_at=170;
   let called=false;
   const r=await call(s,{judge:async()=>{called=true;}});
   assert.equal(r.status,'NO_USEFUL_ADMITTED_CHECK',mode);
   assert.equal(called,false,mode);
 }
});

test('the judge may abstain without writing a verified claim or scheduling a check',async()=>{
 const r=await call(snapshot(),{judge:async()=>({decision:'WAIT',why_now:'A spare fan listing does not establish a change to clearance.'})});
 assert.equal(r.status,'WAIT');
 assert.equal(r.check_ref,undefined);
 assert.equal(r.external_read_authorized,false);
});

test('revocation, changed scope, a better packet, or elapsed options fence a pending recommendation',async()=>{
 for(const mode of ['revoked','scope','budget','updated','elapsed']){
   const s=snapshot();
   let current=s,t=150;
   const r=await call(s,{readAdmission:async()=>current,now:()=>t,judge:async()=>{
     if(mode==='revoked')current=null;
     if(mode==='scope')s.admission_ref=id(7);
     if(mode==='budget')s.read_budget_units=8;
     if(mode==='updated')s.signals[0].description='Replacement fan cleared.';
     if(mode==='elapsed')t=250;
     return response();
   }});
   assert.equal(r.status,'ADMISSION_CHANGED',mode);
 }
});

test('unknown references, duplicate basis, and model assertions of authority are not returned as recommendations',async()=>{
 for(const bad of [{check_ref:id(99)},{verdict_ref:id(99)},{signal_refs:[id(99)]},
    {signal_refs:[signal,signal]},{dependency_refs:[id(99)]},{execution_authorized:true}]){
   const r=await call(snapshot(),{judge:async()=>({...response(),...bad})});
   assert.equal(r.status,'JUDGMENT_NOT_GROUNDED');
   assert.equal(r.execution_authorized,false);
 }
});

test('no fallback verdict for an unavailable reasoner or withdrawn verdict',async()=>{
 assert.equal((await call(snapshot(),{judge:undefined})).status,'JUDGMENT_UNAVAILABLE');
 assert.equal((await call(snapshot(),{judge:async()=>{throw new Error('offline');}})).status,'JUDGMENT_UNAVAILABLE');
 const s=snapshot(); s.verdict.withdrawn=true;
 assert.equal((await call(s)).status,'NOT_ADMITTED');
});

const candidate={owner_id:'11111111-1111-1111-1111-111111111111',
 trigger_event_id:'22222222-2222-2222-2222-222222222222',verdict_receipt_sha256:verdict};
const lease='33333333-3333-3333-3333-333333333333';

test('candidate delivery runs one admitted judgment and a lost reply recovers the recorded advisory',async()=>{
 let recorded=null,called=0;
 const phases=[];
 const ledger={async query(sql,args){
   const [phase,owner,trigger,prior,token,payload]=args;
   assert.match(sql,/reality_internal.external_verifier_recheck_judgment_v1/);
   assert.deepEqual([owner,trigger,prior],Object.values(candidate));
   phases.push(phase);
   if(phase!=='claim')assert.equal(token,lease);
   if(phase==='record')recorded={status:'JUDGMENT_RECORDED',receipt:JSON.parse(payload)};
   const value=phase==='claim'?(recorded??{status:'JUDGMENT_LEASED',lease_id:lease}):
    phase==='read'?snapshot():recorded;
   return {rows:[{value}]};
 }};
 const invoke=()=>runLedgerIndependentVerifierRecheck({ledger,candidate,now:()=>150,judge:async()=>{
   called++;
   return response();
 }});
 const first=await invoke();
 assert.equal(first.receipt.status,'RECHECK_RECOMMENDED');
 assert.deepEqual(await invoke(),first);
 assert.equal(called,1);
 assert.deepEqual(phases,['claim','read','read','record','claim']);
});

test('missing claim or lost admission cannot publish a candidate judgment',async()=>{
 for(const kind of ['no claim','revoked','publication race']){
  let reads=0,called=0;
  const ledger={async query(sql,[phase]){
   const value=phase==='claim'?(kind==='no claim'?null:{status:'JUDGMENT_LEASED',lease_id:lease}):
    phase==='read'?(++reads>1&&kind==='revoked'?null:snapshot()):null;
   return {rows:[{value}]};
  }};
  const r=await runLedgerIndependentVerifierRecheck({ledger,candidate,now:()=>150,
   judge:async()=>{called++;return response();}});
  assert.equal(r.status,kind==='no claim'?'NOT_ADMITTED':'ADMISSION_CHANGED');
  assert.equal(called,kind==='no claim'?0:1);
 }
});

test('both Cleaner checkpoints preserve contradictions without letting the judge change the original or confer authority',async()=>{
 const s=snapshot();
 s.signals[0].description='Dock desk: delivery is claimed complete.\nCarrier: delivery is NOT confirmed.';
 const extra={...s.signals[0],ref:id(9),known_at:125,description:'Carrier states the record is ambiguous.',
  source_receipt_sha256:id(10),evidence_origin_status:'COMMON_RECORDED_ORIGIN'};
 s.signals.push(extra);
 let checkpoint;
 const result=await call(s,{observeTransfer:value=>{checkpoint=value;},judge:async(packet)=>{
  assert.equal(packet.signals[0].description,s.signals[0].description);
  assert.equal(packet.signals[1].source_receipt_sha256,id(10));
  assert.equal(packet.signals[1].evidence_origin_status,'COMMON_RECORDED_ORIGIN');
  assert.equal(packet.signals[1].description,extra.description);
  packet.signals[0].description='Altered working copy';
  return {decision:'WAIT',why_now:'The disputed delivery is not established.'};
 }});
 assert.equal(result.status,'WAIT');
 assert.equal(s.signals[0].description,'Dock desk: delivery is claimed complete.\nCarrier: delivery is NOT confirmed.');
 assert.equal(checkpoint.output.parent_packet_id,checkpoint.input[0].packet_id);
 assert.equal(checkpoint.semantic_accuracy_verified,false);
 assert.equal(checkpoint.execution_authorized,false);
 assert.equal(checkpoint.output.interpretation_status,'CANDIDATE_NOT_VERIFIED');
 assert.notEqual(checkpoint.output.raw_content_digest,checkpoint.input[0].raw_content_digest);
 assert.equal(result.learning_established,false);
});

test('unlabeled parallel reports can produce a scoped hypothesis without certifying it or scheduling a read',async()=>{
 const snap=snapshot();
 snap.verdict.claim='East count found 40 items short. Four sealed cases of 10 were expected.';
 snap.verdict.reported_source_ref='provider:stock-count:east';
 snap.signals[0].description='West count also found 40 items short. Four sealed cases of 10 were expected.';
 snap.signals[0].reported_source_ref='provider:warehouse-count:west';
 snap.dependencies=[];
 const proposal={kind:'ASSUMPTION',verdict_ref:verdict,signal_refs:[signal],
  suspected_dependency:'Both counts may use the same incorrect case-to-item conversion.',
  competing_explanation:'The warehouses may each be short four real cases.',
  distinguishing_evidence:'A separately counted sealed case and an independently maintained pack specification.'};
 const input=JSON.stringify(snap);
 const {reviewVerifierRecheck}=await import('../src/reality-model-gateway-v0.1.js');
 let calls=0;
 const judge=(packet,guidance)=>reviewVerifierRecheck({packet,guidance,apiKey:'simulated-only',fetchImpl:async(_url,opts)=>{
  calls++;
  const request=JSON.parse(opts.body),source=JSON.parse(request.input[1].content);
  assert.equal(request.tools,undefined);
  assert.equal(request.max_output_tokens,550);
  assert.equal(source.verdict.reported_source_ref,snap.verdict.reported_source_ref);
  assert.equal(source.signals[0].reported_source_ref,snap.signals[0].reported_source_ref);
  assert.equal(source.dependency_hypothesis,undefined);
  assert.equal(source.signals[0].prior_hypothesis,undefined);
  assert.deepEqual(source.dependencies,[]);
  return {ok:true,json:async()=>({status:'completed',output_text:JSON.stringify({
   decision:'WAIT',verdict_ref:'',check_ref:'',signal_refs:[],dependency_refs:[],
   why_now:'The offered record does not distinguish the two explanations.',
   resolving_evidence:'',dependency_hypothesis:proposal
  })})};
 }});
 const result=await call(snap,{judge});
 assert.equal(calls,1);assert.equal(result.status,'WAIT');assert.equal(result.check_ref,undefined);
 assert.equal(result.verdict_changed,false);assert.equal(result.learning_established,false);
 assert.equal(result.external_read_authorized,false);assert.equal(result.execution_authorized,false);
 assert.deepEqual(result.dependency_hypothesis,{...proposal,standing:'UNVERIFIED_HYPOTHESIS'});
 assert.equal(JSON.stringify(snap),input);
 for(const bad of [{signal_refs:[id(99)]},{standing:'VERIFIED'},{execution_authorized:true},{competing_explanation:''}]){
  assert.equal((await call(snap,{judge:async()=>({
   decision:'WAIT',why_now:'The sources resolve nothing further.',dependency_hypothesis:{...proposal,...bad}
  })})).status,'JUDGMENT_NOT_GROUNDED');
 }
});

test('independently checked mechanism is distinct from the original verdict and from the hypothesis',async()=>{
 const s=snapshot();
 const h={kind:'METHOD',verdict_ref:verdict,signal_refs:[signal],suspected_dependency:'A normalization rule may be shared.',
  competing_explanation:'Independent systems could have used different methods.',
  distinguishing_evidence:'Compare their actual calculation records.',standing:'UNVERIFIED_HYPOTHESIS'};
 const mechanism={hypothesis_sha256:id(70),verdict_ref:id(71),source_receipt_sha256:id(72),
  claim:'Both calculations applied the same normalization.',claim_disposition:'DISPROVEN',known_at:s.signals[0].known_at};
 Object.assign(s.signals[0],{prior_hypothesis:h,dependency_evidence:mechanism});
 const judge=async packet=>{
  assert.deepEqual(packet.signals[0].dependency_evidence,mechanism);
  assert.equal(packet.signals[0].prior_hypothesis.standing,'UNVERIFIED_HYPOTHESIS');
  assert.equal(packet.verdict.ref,verdict);
  return {decision:'WAIT',why_now:'The separately verified calculation records disprove the exact mechanism claim.'};
 };
 const result=await call(s,{judge});
 assert.equal(result.status,'WAIT'); assert.equal(result.verdict_changed,false);assert.equal(result.learning_established,false);
 s.signals[0].dependency_evidence={...mechanism,known_at:Number.MAX_SAFE_INTEGER};
 assert.equal((await call(s,{judge:async packet=>{
  assert.equal(packet.signals[0].dependency_evidence,undefined);
  return {decision:'WAIT',why_now:'The mechanism has not been established.'};
 }})).status,'WAIT');
});
