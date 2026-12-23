import test from 'node:test';
import assert from 'node:assert/strict';
import {Universe} from '../src/reality-universe-interface-v1.js';
const planUniverseOriginalAdmission=Universe.planOriginalAdmission;
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const h=n=>'sha256:'+String(n).padStart(64,'0');
const now=1780000000000;
const base={status:'CANONICAL_UNIVERSE_ADMISSION_READBACK',owner_id:id(1),shift_id:id(2),
 continuity_root_id:id(3),continuity_head_sha256:h(4),continuity_revision:12,observed_at_ms:now-1};
const keys=['REPAIR_SOURCE','REVIEW_RECORD','RECONCILE_INVOICE'];
function candidate(n,key=keys[0]){
 const c={owner_id:base.owner_id,shift_id:base.shift_id,continuity_root_id:base.continuity_root_id,
 continuity_head_sha256:base.continuity_head_sha256,continuity_revision:12,
 source_event_id:id(n),source_ref:'https://example.org/obligation/'+n,
 source_epoch_sha256:h(n),current_source_epoch_sha256:h(n),objective_sha256:h(n+100),
 scope_sha256:h(n+200),qualification_receipt_sha256:h(n+300),
 original_state:'NOT_ADMITTED',qualification_state:'INDEPENDENTLY_QUALIFIED',
 capability_key:key,capability_qualification_sha256:h(n+400),required_budget_units:5,budget_unit:'credits'};
 c.warrant={state:'ACTIVE',warrant_id:id(n+500),policy_or_approval_sha256:h(n+500),
 owner_id:c.owner_id,shift_id:c.shift_id,source_event_id:c.source_event_id,
 objective_sha256:c.objective_sha256,scope_sha256:c.scope_sha256,
 source_epoch_sha256:c.source_epoch_sha256,continuity_root_id:c.continuity_root_id,
 continuity_head_sha256:c.continuity_head_sha256,continuity_revision:12,capability_key:key,
 starts_at_ms:now-1000,expires_at_ms:now+1000,remaining_budget_units:10,budget_unit:'credits'};
 return c;
}
function run(obligations,opts={}){
 const r=planUniverseOriginalAdmission({readback:{...base,obligations,...opts},registeredActionKeys:keys,nowMs:now});
 assert.equal(r.execution_authorized,false);assert.equal(r.original_job_admitted,false);
 assert.equal(r.warrant_granted,false);assert.equal(r.production_changed,false);
 return r;
}
test('three distinct source-backed candidates, different capability types, no admission or execution',()=>{
 const r=run(keys.map((k,i)=>candidate(i+10,k)));
 assert.equal(r.decisions.length,3);
 for(const d of r.decisions)assert.equal(d.decision,'CANDIDATE_REQUIRES_ATOMIC_ADMISSION_RECHECK');
});
const cases=[
 ['expired authority',c=>c.warrant.expires_at_ms=now,'EXACT_BOUNDED_WARRANT_REQUIRED'],
 ['missing warrant',c=>delete c.warrant,'EXACT_BOUNDED_WARRANT_REQUIRED'],
 ['revoked authority',c=>c.warrant.state='REVOKED','EXACT_BOUNDED_WARRANT_REQUIRED'],
 ['settled',c=>c.original_state='INDEPENDENTLY_SETTLED','SETTLED_NO_REPLAY'],
 ['already admitted',c=>c.original_state='ALREADY_ADMITTED','EXISTING_ORIGINAL_RECONCILE_NO_NEW_ADMISSION'],
 ['changed source',c=>c.current_source_epoch_sha256=h(999),'SOURCE_CHANGED_REQUALIFY'],
 ['insufficient budget',c=>c.warrant.remaining_budget_units=4,'BUDGET_RECHECK_REQUIRED'],
 ['wrong budget unit',c=>c.warrant.budget_unit='seconds','BUDGET_RECHECK_REQUIRED'],
 ['unknown capability',c=>c.capability_key='UNKNOWN_CAPABILITY','QUALIFIED_REGISTERED_CAPABILITY_REQUIRED'],
 ['changed scope',c=>c.scope_sha256=h(999),'EXACT_BOUNDED_WARRANT_REQUIRED'],
 ['cross-owner source',c=>c.owner_id=id(99),'SOURCE_OR_CONTINUITY_BINDING_UNVERIFIED'],
 ['stale Continuity head',c=>c.continuity_head_sha256=h(99),'SOURCE_OR_CONTINUITY_BINDING_UNVERIFIED'],
 ['unqualified source',c=>c.qualification_state='PENDING','INDEPENDENT_QUALIFICATION_REQUIRED'],
 ['unbounded shift',c=>c.warrant.expires_at_ms=Infinity,'EXACT_BOUNDED_WARRANT_REQUIRED'],
 ['excessive warrant window',c=>c.warrant.expires_at_ms=now+9*60*60*1000,'EXACT_BOUNDED_WARRANT_REQUIRED']
];
for(const [name,mutate,expected] of cases)test(name,()=>{
 const c=candidate(10);mutate(c);assert.equal(run([c]).decisions[0].decision,expected);
});
test('duplicate source event is denied for both candidates',()=>{
 const c=candidate(10);assert.ok(run([c,{...c}]).decisions.every(d=>d.decision==='SOURCE_OR_CONTINUITY_BINDING_UNVERIFIED'));
});
test('stale canonical readback cannot provide candidates',()=>{
 assert.deepEqual(run([candidate(10)],{observed_at_ms:now-60001}).decisions,[]);
});
