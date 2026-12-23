import test from 'node:test';
import assert from 'node:assert/strict';
import {classifyPreShiftPlannerSources} from '../src/reality-pre-shift-planner-input-v1.js';
const owner='10000000-0000-4000-8000-000000000001';
const item={source_ref:'https://github.com/maloney2323/Reality/issues/188',qualification_receipt_sha256:'sha256:'+'a'.repeat(64),execution_authorized:false};
const receipt={status:'OWNER_PRE_SHIFT_QUALIFIED_ACTS_READ_ONLY',owner_id:owner,read_only:true,execution_authorized:false,
 installation_authorized:false,items:[item]};
test('planner mapping requires exact current native ACT projection and never creates authority',()=>{
 assert.deepEqual([...classifyPreShiftPlannerSources(receipt,owner)],[[item.source_ref,item.qualification_receipt_sha256]]);
 assert.equal(classifyPreShiftPlannerSources({...receipt,items:[]},owner).size,0);
 for(const patch of [{execution_authorized:true},{items:[item,item]},{items:[{...item,execution_authorized:true}]},
   {status:'PRE_SHIFT_PENDING_VERIFICATION'},{items:[{...item,qualification_receipt_sha256:'pending'}]}]){
  assert.equal(classifyPreShiftPlannerSources({...receipt,...patch},owner),null);
 }
});