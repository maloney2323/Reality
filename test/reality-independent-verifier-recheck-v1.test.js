import test from 'node:test';
import assert from 'node:assert/strict';
import {assessIndependentVerifierRecheck} from '../src/reality-independent-verifier-recheck-v1.js';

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
