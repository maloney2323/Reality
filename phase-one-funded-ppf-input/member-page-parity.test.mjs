import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const native=(rank,total)=>Math.floor((8*rank+total-1)/total);
test('draft uses bounded filtered rank, one exact target, and drift guards',()=>{
 const sql=readFileSync(new URL('isolate-funded-member-page-routing.draft.sql',import.meta.url),'utf8').split('after_clause constant text:=$new$')[1];
 for(const s of ['row_number() OVER (ORDER BY q.ord)','count(*) OVER () total',
  "q.x->>'disposition' IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')",
  "('sha256:'||encode(sha256(convert_to(u.x->>'source_identity','UTF8')),'hex'))=m->>'member_sha256'",
  'count(*)=1 AND max(total) BETWEEN 1 AND 128','((8*max(n)+max(total)-1)/max(total))',
  "FUNDED_CLAIM_SOURCE_DRIFT","ISOLATE_MEMBER_ROUTING_PASSIVE_INSTALL_REQUIRED"]) assert.ok(sql.includes(s),s);
});
test('for every supported length native rank belongs to the exact balanced packet slice',()=>{
 for(let total=1;total<=128;total++){
  const rows=Array.from({length:total},(_,i)=>i+1);
  for(let i=0;i<8;i++){
   for(const rank of rows.slice(Math.floor(i*total/8),Math.floor((i+1)*total/8))){
    assert.equal(native(rank,total),i+1,`rank ${rank} of ${total}`);
   }
  }
 }
});
test('interleaved settled or stale rows do not participate or shift unresolved rank',()=>{
 const isOpen=i=>i<20||(i>=22&&i<112&&i%2===0);
 const all=Array.from({length:128},(_,i)=>({i,open:isOpen(i)}));
 const open=all.filter(x=>x.open);
 assert.equal(open.length,65);
 const expected=new Map();
 for(let i=0;i<8;i++)for(const x of open.slice(Math.floor(i*65/8),Math.floor((i+1)*65/8)))expected.set(x.i,i+1);
 let rank=0,differences=0;
 for(const x of all){
  if(!x.open){assert.equal(expected.has(x.i),false);continue;}
  assert.equal(native(++rank,65),expected.get(x.i));
  if(Math.floor(x.i/16)+1!==native(rank,65))differences++;
 }
 assert.ok(differences>0);
 // Sparse case: the existing balanced packet has empty pages, not a
 // special first-page fallback.
 assert.equal(native(1,1),8);
});
