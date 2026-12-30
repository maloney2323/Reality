import test from 'node:test';
import assert from 'node:assert/strict';
import {readBoundedGitHubDiscovery} from '../src/reality-github-discovery-source-v1.js';
const slug='maloney2323/Reality',api='https://api.github.com/repos/'+slug,web='https://github.com/'+slug;
const query='?state=all&sort=updated&direction=desc&per_page=20';
const now=()=>Date.parse('2026-12-19T12:00:00Z');
const repo={id:1388852445,full_name:slug,private:false,visibility:'public'};
const rec=(n,kind='issues',overrides={})=>({number:n,state:'open',title:'Fixture where operations can improve',
 body:'Fixture text and private-looking \u202e direction marks',repository_url:api,html_url:web+'/'+kind+'/'+n,
 base:{repo},created_at:'2026-10-11T12:00:00Z',updated_at:'2026-12-18T12:00:00Z',closed_at:null,
 labels:[{name:'enhancement'}],...overrides});
const reply=(repoData=repo,issues=[rec(1)],pulls=[rec(2,'pull')])=>[
 Response.json(repoData),Response.json(issues),Response.json(pulls)
];
async function run(results,stillAuthorized=()=>true) {
 const calls=[];
 try {
  const result=await readBoundedGitHubDiscovery({now,stillAuthorized,fetchImpl:async(u,o)=>{
   assert.equal(o.method,'GET');assert.equal(o.redirect,'error');
   assert.equal(o.cache,'no-store');assert.ok(!Object.keys(o.headers).some(k=>k.toLowerCase()==='authorization'));
   calls.push(u);
   return results.shift();
  }});
  return {result,calls};
 }catch(error){return {error,calls};}
}
test('both kinds and states form one bounded scope, never double count an issue listing a PR',async()=>{
 const closed=rec(3,'pull',{state:'closed',closed_at:'2026-12-18T13:00:00Z',merged_at:'2026-12-18T12:30:00Z'});
 const duplicate=rec(3,'issues',{pull_request:{url:api+'/pulls/3'}});
 const {result,calls}=await run(reply(repo,[rec(1),duplicate],[closed,rec(2,'pull',{draft:true})]));
 assert.deepEqual(calls,[api,api+'/issues'+query,api+'/pulls'+query]);
 assert.equal(result.collection_source_ref,'provider:github-work:'+slug);
 assert.equal(result.observed_at,new Date(now()).toISOString());
 assert.match(result.coverage,/BOUNDED/);
 assert.deepEqual(result.records.map(r=>r.number),[3,2,1]);
 assert.match(result.records[0].observation,/state merged/);
 assert.match(result.records[0].observation,/created 2026-10-11/);
 assert.equal(result.records[0].effective_at,'2026-12-18T12:30:00.000Z');
 assert.match(result.records[1].compact_observation,/open draft/);
 assert.equal(result.records[0].observation.includes('\u202e'),false);
 assert.ok(result.records.every(r=>r.observation.length<=500&&/^sha256:[a-f0-9]{64}$/.test(r.provider_revision_sha256)));
 assert.deepEqual(result.records.map(r=>r.source_ref),['provider:github-work:pull:3','provider:github-work:pull:2','provider:github-work:issue:1']);
});
test('missing, revoked before a read or revoked before recording is a hard stop',async()=>{
 const absent=await run(reply(),null);assert.equal(absent.calls.length,0);
 let checks=0;const revoked=await run(reply(),()=>++checks<3);assert.equal(revoked.calls.length,2);assert.ok(revoked.error);
 checks=0;const late=await run(reply(),()=>++checks<4);assert.equal(late.calls.length,3);assert.ok(late.error);assert.equal(late.result,undefined);
});
test('foreign, private, malformed, over-limit and rate-limited data cannot cross the evidence boundary',async()=>{
 for(const wire of [reply({...repo,private:true}),reply({...repo,id:43}),
  reply(repo,[rec(1,'issues',{html_url:'https://outside.example/issues/1'})]),
  reply(repo,[rec(1)], [rec(2,'pull',{base:{repo:{...repo,id:99}}})]),
  reply(repo,Array.from({length:21},(_,i)=>rec(i+1))),
  reply(repo,[rec(1),rec(1)]),reply(repo,[rec(1,'issues',{updated_at:'2099-12-18T12:00:00Z'})]),
  [Response.json(repo),new Response(null,{status:429})],
  [Response.json(repo),new Response('x'.repeat(1572865),{headers:{'content-type':'application/json'}})]]){
  const bad=await run(wire);assert.ok(bad.error);assert.equal(bad.result,undefined);
 }
});
test('empty bounded evidence stays empty and exact revised provider records change their digest',async()=>{
 const empty=await run(reply(repo,[],[]));assert.deepEqual(empty.result.records,[]);
 const a=await run(reply());const b=await run(reply(repo,[rec(1,'issues',{title:'Replacement text'})]));
 assert.notEqual(a.result.records.find(r=>r.number===1).provider_revision_sha256,
  b.result.records.find(r=>r.number===1).provider_revision_sha256);
});
