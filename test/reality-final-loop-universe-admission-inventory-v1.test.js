import test from 'node:test';
import assert from 'node:assert/strict';
import {validateUniverseAdmissionInventory,isUniverseAdmissionSourceRef,projectUniverseAdmissionObservations} from '../src/reality-evidence-driven-capability-router-v1.js';
const id='00000000-0000-4000-8000-000000000001';
const packet={status:'OWNER_UNIVERSE_ADMISSION_INVENTORY_READ_ONLY',owner_id:id,shift_id:null,
 observed_at_ms:1780000000000,read_only:true,original_job_admitted:false,owner_approval_granted:false,
 warrant_granted:false,execution_authorized:false,installation_authorized:false,production_changed:false,
 budget_reservation_verified:false,canonical_admission_contract_complete:false,route_count:1,
 unlinked_nonterminal_count:1,current_independent_source_review_count:0,exact_business_warrant_gap_count:0,
 linked_independent_settlement_count:0,active_shift_count:0,items:[{intake_family:'EMPLOYEE_DISCOVERY',
 intake_key:'test',next_admission_gate:'INDEPENDENT_CURRENT_SOURCE_REVIEW_REQUIRED',
 approval_ready:false,execution_authorized:false}]};
test('same owner projection exposes missing admission without granting authority',()=>{
 assert.equal(validateUniverseAdmissionInventory(packet,{ownerId:id}),packet);
 assert.throws(()=>validateUniverseAdmissionInventory(packet,{ownerId:'00000000-0000-4000-8000-000000000002'}));
});
test('signed worker scope and no inferred authority',()=>{
 assert.throws(()=>validateUniverseAdmissionInventory(packet,{workerRunId:id}));
 for(const key of ['original_job_admitted','warrant_granted','owner_approval_granted','execution_authorized',
  'budget_reservation_verified','canonical_admission_contract_complete']){
  assert.throws(()=>validateUniverseAdmissionInventory({...packet,[key]:true}));
 }
 assert.throws(()=>validateUniverseAdmissionInventory({...packet,items:[{...packet.items[0],approval_ready:true}]}));
});
test('connector and Chat identities are supported but not executable endpoints',()=>{
 assert.equal(isUniverseAdmissionSourceRef('connector:gmail:'+id),true);
 assert.equal(isUniverseAdmissionSourceRef('supabase:reality_chat_messages:'+id),true);
 assert.equal(isUniverseAdmissionSourceRef('https://github.com/example/repo/issues/42'),true);
 assert.equal(isUniverseAdmissionSourceRef('connector:gmail:bad'),false);
 assert.equal(isUniverseAdmissionSourceRef('http://example.org/work'),false);
});

test('current admission observation is owner-bound and cannot imply execution or verified settlement',()=>{
 const now=Date.now(),fresh={...packet,observed_at_ms:now};
 const records=projectUniverseAdmissionObservations(fresh,id);
 assert.equal(records.length,1);
 assert.equal(records[0].source_kind,'CANONICAL_OWNER_ADMISSION_INVENTORY_READBACK');
 assert.equal(records[0].original_job_completed,false);
 assert.equal(records[0].execution_authorized,false);
 assert.equal(records[0].installation_authorized,false);
 assert.match(records[0].summary,/Counts are records, not distinct jobs/);
 assert.deepEqual(projectUniverseAdmissionObservations({...fresh,observed_at_ms:now-61000},id),[]);
 assert.deepEqual(projectUniverseAdmissionObservations(fresh,'00000000-0000-4000-8000-000000000002'),[]);
 assert.deepEqual(projectUniverseAdmissionObservations({...fresh,warrant_granted:true},id),[]);
});
