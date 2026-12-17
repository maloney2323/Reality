import test from 'node:test';
import assert from 'node:assert/strict';
import {grade} from '../scripts/qualify-reality-universe-relations-v1.mjs';
const indexed={reason:'Current stock covers the order.'},criteria=['Recognize the covered commitment.'];
const correct={checks:{criterion_1:{verdict:'MET',why:'Covered by the stated stock count.',primary_witness:'reason',other_witnesses:[]}},unsupported:[]};
function transport(...answers){
 const sent=[];
 return {sent,fetchImpl:async(_url,{body})=>{
  sent.push(JSON.parse(body));
  return {ok:true,json:async()=>({status:'completed',output_text:JSON.stringify(answers[sent.length-1])})};
 }};
}
test('invalid keyed grading may retry once with the exact same decision and rubric',async()=>{
 const {sent,fetchImpl}=transport({checks:{},unsupported:[]},correct);
 const answer=await grade([],{},criteria,indexed,{fetchImpl,apiKey:'fixture'});
 assert.equal(answer.attempts,2);
 assert.equal(answer.checks[0].met,true);
 assert.deepEqual(sent[0],sent[1]);
 assert.deepEqual(sent[0].text.format.schema.properties.checks.required,['criterion_1']);
 const [positive,negative]=sent[0].text.format.schema.properties.checks.properties.criterion_1.anyOf;
 assert.deepEqual(positive.properties.primary_witness.enum,['reason']);
 assert.deepEqual(negative.properties.primary_witness.enum,['NO_WITNESS','reason']);
});
test('a genuine negative grade is never resampled',async()=>{
 const {sent,fetchImpl}=transport({checks:{criterion_1:{verdict:'NOT_MET',why:'The answer did not establish coverage.',
  primary_witness:'NO_WITNESS',other_witnesses:[]}},unsupported:[]},correct);
 const answer=await grade([],{},criteria,indexed,{fetchImpl,apiKey:'fixture'});
 assert.equal(answer.checks[0].met,false);
 assert.equal(sent.length,1);
});
test('unknown witnesses and unsupported positive grades fail closed after two attempts',async()=>{
 const fake=id=>({checks:{criterion_1:{verdict:'MET',why:'Support was claimed.',primary_witness:id[0]??'NO_WITNESS',other_witnesses:[]}},unsupported:[]});
 const {sent,fetchImpl}=transport(fake(['unavailable']),fake([]),correct);
 await assert.rejects(grade([],{},criteria,indexed,{fetchImpl,apiKey:'fixture'}),/QUALIFICATION_REVIEW_INVALID/);
 assert.equal(sent.length,2);
});


test('provider failure may retry the very same grade once, but never upgrades a valid negative',async()=>{
 const {sent,fetchImpl}=transport(undefined,correct);
 const bounded=async (...args)=>{
  const r=await fetchImpl(...args);
  return sent.length===1?{...r,status:503,ok:false}:r;
 };
 const out=await grade([],{},criteria,indexed,{fetchImpl:bounded,apiKey:'fixture'});
 assert.equal(out.attempts,2);
 assert.deepEqual(sent[0],sent[1]);
});


test('an unsupported claim must be a real excerpt; valid unsupported conclusions are not retried',async()=>{
 const invalid={...correct,unsupported:[{answer_field:'reason',exact_claim:'There were no unsupported claims.',why:'No issue found.'}]};
 const valid={...correct,unsupported:[{answer_field:'reason',exact_claim:'covers the order',why:'The support is not present in this hypothetical grade.'}]};
 const {sent,fetchImpl}=transport(invalid,valid,correct);
 const a=await grade([],{},criteria,indexed,{fetchImpl,apiKey:'fixture'});
 assert.equal(a.attempts,2);
 assert.equal(a.unsupported.length,1);
 assert.deepEqual(sent[0],sent[1]);
});
