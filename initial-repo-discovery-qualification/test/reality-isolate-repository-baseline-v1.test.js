import assert from 'node:assert/strict';
import test from 'node:test';
import {bindRepositoryBaselineIntake,REPOSITORY_BASELINE_KIND} from '../src/reality-isolate-repository-baseline-v1.js';

const id=n=>'10000000-0000-4000-8000-'+String(n).padStart(12,'0');
const digest=x=>'sha256:'+x.repeat(64);
const owner=id(1),capture=id(2),event=id(3),lease=id(4),rev='f'.repeat(40),tree='e'.repeat(40),grant=digest('a');
const repo='maloney2323/Reality',repoId=1388852445,base='https://api.github.com/repos/'+repo;
const pending={kind:'EXTERNAL_BUSINESS_OBSERVATION',owner_id:owner,event_id:event,
 source_ref:'provider:github-work:maloney2323/Reality:baseline',evidence_receipt_sha256:digest('b')};
const notice={kind:REPOSITORY_BASELINE_KIND,owner_id:owner,capture_id:capture};
const allow={read_only:true,model_authorized:false,execution_authorized:false,installation_authorized:false,external_actions_authorized:false};
const scope={...allow,owner_id:owner,capture_id:capture,repository_id:repoId,lease_id:lease,commit_sha:rev,grant_revision:grant};
const history=[{kind:'UNRESOLVED_BLOCKER',receipt_sha256:digest('c'),observed_at:'2026-11-20T12:00:00.000Z'}];
function setup({deny, failAck=false, order=false, trunc=false, overrideClaim, noChange=false, coverage='AVAILABLE', wrongCommit=false}={}){
 let saved=false,seenAck=false,writes=[],reads=[],delivered=[],calls=[];
 const get=async(url,opts)=>{reads.push(url);assert.equal(opts.method,'GET');assert.equal(opts.redirect,'error');
  if(url===base)return Response.json({id:repoId,full_name:repo,private:false,visibility:'public'});
  if(url===base+'/git/commits/'+rev)return Response.json({sha:wrongCommit?tree:rev,tree:{sha:tree}});
  const entries=[{path:'src',sha:rev,type:'tree',mode:'040000'},{path:'package.json',sha:tree,type:'blob',mode:'100644'}];
  if(url===base+'/git/trees/'+tree)return Response.json({sha:tree,truncated:trunc,tree:order?entries.reverse():entries});
  assert.fail('Unexpected GitHub operation '+url);
 };
 const invokeLedger=async(p,x)=>{
  calls.push([p,x.operation]);
  if(p==='reserve')return {...scope,cause:'INITIAL_SCOPE_ACTIVATED',
   status:seenAck?'REPOSITORY_BASELINE_PUBLISHED':saved?'REPOSITORY_BASELINE_PENDING_PUBLICATION':'REPOSITORY_BASELINE_LEASED',...overrideClaim};
  if(p==='access')return {...scope,operation:x.operation,status:deny===x.operation?'EXPIRED':'REPOSITORY_BASELINE_READ_CURRENT'};
  if(p==='read_context')return {...scope,status:'REPOSITORY_BASELINE_CONTEXT_CURRENT',context_coverage:coverage,references:coverage==='AVAILABLE'?history:[]};
  if(p==='commit'){writes.push(x);saved=true;return {...scope,status:noChange?'REPOSITORY_BASELINE_NO_CHANGE':'REPOSITORY_BASELINE_COMMITTED'};}
  if(p==='publish')return {...scope,status:'REPOSITORY_BASELINE_PENDING_PUBLICATION',delivery:pending};
  if(p==='ack'){if(failAck&&!seenAck){failAck=false;throw Error('lost reply');}seenAck=true;return {...scope,status:'REPOSITORY_BASELINE_PUBLISHED'};}
  assert.fail(p);
 };
 const queue={send:async(topic,w,options)=>{delivered.push([topic,w,options]);return {messageId:'fixture'};}};
 const intake=bindRepositoryBaselineIntake({owner,invokeLedger,queue,fetchImpl:get,now:()=>Date.parse('2026-12-22T21:00:00.000Z')});
 return {intake,invokeLedger,queue,writes,reads,delivered,calls};
}
test('existing baseline is captured on a signed initial scope event, without a goal, shift, model, or new change',async()=>{
 const x=setup();
 const r=await x.intake.capture(notice);
 assert.equal(r.status,'REPOSITORY_BASELINE_PUBLISHED');assert.equal(r.model_authorized,false);
 assert.deepEqual(x.reads,[base,base+'/git/commits/'+rev,base+'/git/trees/'+tree]);
 assert.equal(x.writes.length,1);
 const p=x.writes[0];assert.equal(p.material.tree_coverage,'PINNED_ROOT_TREE_ONLY');
 assert.deepEqual(p.material.references,history);
 assert.deepEqual(p.material.ordered_entries.map(x=>x.path),['package.json','src']);
 assert.ok(p.material_sha256.startsWith('sha256:'));
 assert.deepEqual(x.delivered[0],['reality-universe-external-evidence-v1',pending,{idempotencyKey:'external-universe-evidence:'+event,retentionSeconds:86400}]);
});
test('owner, scope and no widened permission gates fail before reads',async()=>{
 const x=setup({overrideClaim:{execution_authorized:true}});
 assert.equal((await x.intake.capture(notice)).status,'REPOSITORY_BASELINE_NOT_ADMITTED');
 assert.equal((await x.intake.capture({...notice,owner_id:id(45)})).status,'REPOSITORY_BASELINE_NOT_ADMITTED');
 assert.equal((await x.intake.capture({...notice,commit_sha:rev})).status,'REPOSITORY_BASELINE_NOT_ADMITTED');
 assert.deepEqual(x.reads,[]);assert.deepEqual(x.delivered,[]);
});
test('revocation before the commit neither stores nor publishes',async()=>{
 const x=setup({deny:'COMMIT_BASELINE'});
 await assert.rejects(()=>x.intake.capture(notice),/SCOPE_NOT_CURRENT/);
 assert.deepEqual(x.writes,[]);assert.deepEqual(x.delivered,[]);
});
test('replayed delivery after lost acknowledgement does not reread; same queue event is reused',async()=>{
 const x=setup({failAck:true});
 await assert.rejects(()=>x.intake.capture(notice),/lost reply/);
 assert.equal((await x.intake.capture(notice)).status,'REPOSITORY_BASELINE_PUBLISHED');
 assert.equal((await x.intake.capture(notice)).status,'REPOSITORY_BASELINE_PUBLISHED');
 assert.equal(x.reads.length,3);assert.equal(x.writes.length,1);
 assert.equal(x.delivered.length,2);assert.deepEqual(x.delivered[0],x.delivered[1]);
});
test('stale or truncated pinned source holds and never fabricates absence',async()=>{
 for(const [opts,error] of [[{trunc:true},/TREE_INCOMPLETE/],[{wrongCommit:true},/REVISION_MISMATCH/]]){
  const x=setup(opts);await assert.rejects(()=>x.intake.capture(notice),error);assert.deepEqual(x.delivered,[]);
 }
 const a=setup({coverage:'UNAVAILABLE'});await a.intake.capture(notice);
 assert.equal(a.writes[0].material.history_coverage,'UNAVAILABLE');
 assert.deepEqual(a.writes[0].material.references,[]);
});
test('material identity is stable under provider order and unchanged evidence sends no new wake',async()=>{
 const a=setup(),b=setup({order:true,noChange:true});
 await a.intake.capture(notice);const r=await b.intake.capture(notice);
 assert.equal(a.writes[0].material_sha256,b.writes[0].material_sha256);
 assert.equal(r.status,'REPOSITORY_BASELINE_NO_CHANGE');assert.equal(b.delivered.length,0);
});
