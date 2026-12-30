import test from 'node:test';
import assert from 'node:assert/strict';
import {internalMaintenanceStartScope as scope,INTERNAL_MAINTENANCE_START_SCOPE as actions} from '../src/reality-start-job-internal-scope-v1.js';
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const h=c=>'sha256:'+c.repeat(64);
const item=(i)=>({maintenance_id:id(i),origin_shift_id:id(9),source_ref:'https://github.com/maloney2323/Reality/issues/'+i,
 independent_review_receipt_sha256:h('b')});
const v={ownerId:id(1),fingerprint:h('a'),items:[item(2),item(3)]};
if(process.argv[2]==='--print-fixture-digest')console.log(scope(v).scope_sha256);
else {
test('one Start Job digest pins all authorized sources and private-only action scope',()=>{
 const s=scope(v);
 assert.deepEqual(s.actions,actions);
 assert.equal(s.installation_authorized,false);
 assert.equal(s.private_only,true);
 assert.equal(s.scope_sha256,scope({...v,items:v.items.toReversed()}).scope_sha256);
 for(const changes of [{ownerId:id(8)},{fingerprint:h('f')},{items:[item(3)]},{items:[{...item(2),independent_review_receipt_sha256:h('d')},item(3)]}])
  assert.notEqual(scope({...v,...changes}).scope_sha256,s.scope_sha256);
});
test('foreign sources, duplicate sources and missing proof cannot enter the Start Job scope',()=>{
 for(const items of [[],[item(2),item(2)],[{...item(2),source_ref:'https://github.com/other/Reality/issues/2'}],
  [{...item(2),independent_review_receipt_sha256:null}]])assert.equal(scope({...v,items}),null);
 assert.equal(actions.some(x=>/INSTALL|PRODUCTION|PUBLIC/.test(x)),false);
});
}
