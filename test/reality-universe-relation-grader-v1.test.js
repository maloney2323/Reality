import test from 'node:test';
import assert from 'node:assert/strict';
import {grade} from '../scripts/qualify-reality-universe-relations-v1.mjs';
const indexed={reason:'Current stock covers the order.'},criteria=['Recognize the covered commitment.'];
const correct={checks:{criterion_1:{met:true,why:'Covered by the stated stock count.',witness_ids:['reason']}},unsupported:[]};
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
});
test('a genuine negative grade is never resampled',async()=>{
 const {sent,fetchImpl}=transport({checks:{criterion_1:{met:false,why:'The answer did not establish coverage.',
  witness_ids:[]}},unsupported:[]},correct);
 const answer=await grade([],{},criteria,indexed,{fetchImpl,apiKey:'fixture'});
 assert.equal(answer.checks[0].met,false);
 assert.equal(sent.length,1);
});
test('unknown witnesses and unsupported positive grades fail closed after two attempts',async()=>{
 const fake=id=>({checks:{criterion_1:{met:true,why:'Support was claimed.',witness_ids:id}},unsupported:[]});
 const {sent,fetchImpl}=transport(fake(['unavailable']),fake([]),correct);
 await assert.rejects(grade([],{},criteria,indexed,{fetchImpl,apiKey:'fixture'}),/QUALIFICATION_REVIEW_INVALID/);
 assert.equal(sent.length,2);
});
