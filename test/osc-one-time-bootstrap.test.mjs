import {test} from 'node:test';
import {createHash} from 'node:crypto';
import assert from 'node:assert/strict';
import {bindOscOneTimeBootstrap,validateOscBootstrapManifest,verifyOscBootstrapBytes} from '../src/bind-osc-one-time-bootstrap.mjs';
const h=c=>'sha256:'+c.repeat(64);
const now=1750000000000;
const base=()=>({
 format:'OSC_BOOTSTRAP_MANIFEST_V1',revision:'a'.repeat(40),appBuild:h('1'),
 migrations:[{order:1,path:'sql/first.sql',digest:h('2')},{order:2,path:'sql/second.sql',digest:h('3')}],
 target:{vercelProject:'prj_5A3b0WG9IuvzyEUBw9tD9v8jcha8',databaseProject:'txqgqqievsttobujcsli',mode:'IMMUTABLE_PROTECTED_PREVIEW',moveAlias:false},
 rollback:{deployment:'dpl_Rollback1',revision:'b'.repeat(40),databaseState:h('4'),procedure:h('5'),drillReceipt:h('6')},
 policy:{effect:'PASSIVE_INSTALL_ONLY',activation:false,openAISpend:false,execution:false,newSourceAccess:false}
});
function fixture(){
 const manifest=base(), artifact=validateOscBootstrapManifest(manifest);
 const run={repository:'maloney2323/Reality',id:1,attempt:1,environment:'osc-bootstrap-once',revision:manifest.revision};
 const review={status:'INDEPENDENT_PASSIVE_PACKAGE_VERIFIED',phase:'PREINSTALL_NO_SPEND',
  liveAcceptance:'PENDING_AFTER_INSTALL_AND_SEPARATE_CHAT_APPROVAL',artifact,revision:manifest.revision,
  rollbackReceipt:h('6'),receipt:h('7'),expiresAt:now+2000,
  gates:Object.fromEntries(['intelligence_advancement','intelligence_preservation','governance','security','continuity','verified_learning']
   .map(k=>[k,{phase:'PREINSTALL_NO_SPEND',verdict:'PASSED',receipt:h('8')}]))};
 const approval={status:'APPROVED_BY_OWNER',artifact,repository:run.repository,runId:run.id,attempt:1,revision:run.revision,
  environment:run.environment,reviewReceipt:review.receipt,requiredReview:true,selfReviewAllowed:false,adminBypassAllowed:false,
  currentReviewerIsOwner:true,revoked:false,expiresAt:now+1000,decisionReceipt:h('9')};
 const baseline={status:'ISOLATED_PROTECTED_BASELINE_VERIFIED',target:structuredClone(manifest.target),
  previousDeployment:manifest.rollback.deployment,previousRevision:manifest.rollback.revision,databaseState:manifest.rollback.databaseState};
 const attempts=[],writes=[],keys=new Set();
 const opts={now:()=>now,readReview:async()=>review,readEligibility:async x=>({...approval,runId:x.run.id}),
  readBaseline:async()=>baseline,
  claimOnce:async x=>{
   attempts.push(x);
   if(keys.has(x.key))return {status:'ALREADY_CLAIMED'};
   keys.add(x.key);
   return {status:'CREATED_ONCE',key:x.key,artifact:x.artifact,runId:x.run.id,decision:x.decision,receipt:h('a')};
  },submitPassive:async x=>writes.push(x)};
 return {manifest,artifact,run,review,approval,baseline,attempts,writes,opts,input:{manifest,run}};
}
test('package digest binds exact build, ordered migrations, isolate and rollback; no scope expansion',()=>{
 for(const alter of [m=>m.appBuild=h('b'),m=>m.migrations[0].digest=h('c'),m=>m.rollback.procedure=h('d'),
  m=>m.target.moveAlias=true,m=>m.migrations.reverse(),m=>m.policy.openAISpend=true]){
  const m=base();alter(m);assert.notEqual(validateOscBootstrapManifest(m),validateOscBootstrapManifest(base()));
 }
});
test('missing one of six receipts or rollback evidence stops before claim',async()=>{
 for(const mutate of [x=>delete x.review.gates.verified_learning,x=>x.review.rollbackReceipt=h('d'),x=>x.baseline.databaseState=h('f')]){
  const x=fixture();mutate(x);
  assert.equal((await bindOscOneTimeBootstrap(x.opts)(x.input)).authorized,false);
  assert.equal(x.attempts.length,0);assert.equal(x.writes.length,0);
 }
});
test('re-runs, bypass, self-review, expired decision and tampered content cannot install',async()=>{
 for(const mutate of [x=>x.run.attempt=2,x=>x.approval.adminBypassAllowed=true,x=>x.approval.selfReviewAllowed=true,
  x=>x.approval.currentReviewerIsOwner=false,x=>x.approval.expiresAt=now,x=>x.manifest.appBuild=h('b')]){
  const x=fixture();mutate(x);await bindOscOneTimeBootstrap(x.opts)(x.input);
  assert.equal(x.attempts.length,0);assert.equal(x.writes.length,0);
 }
});
test('only one concurrent dispatch of the same digest proceeds and no result claims verified installation',async()=>{
 const x=fixture(),go=bindOscOneTimeBootstrap(x.opts);
 const out=await Promise.all([go(x.input),go({...x.input,run:{...x.run,id:2}})]);
 assert.equal(x.attempts.length,2);assert.equal(x.attempts[0].key,x.attempts[1].key);
 assert.equal(x.writes.length,1);
 assert.equal(x.writes[0].artifact,x.artifact);assert.equal(x.writes[0].expiresAt,x.approval.expiresAt);
 assert.deepEqual(new Set(out.map(q=>q.status)),new Set(['OSC_BOOTSTRAP_ALREADY_CLAIMED_READBACK_ONLY','OSC_BOOTSTRAP_SUBMITTED_AWAIT_INDEPENDENT_READBACK']));
});
test('revocation or baseline drift after the claim leaves writer closed',async()=>{
 for(const mutate of [x=>x.approval.revoked=true,x=>x.baseline.previousDeployment='dpl_Different123']){
  const x=fixture();const claim=x.opts.claimOnce;
  x.opts.claimOnce=async p=>{const r=await claim(p);mutate(x);return r;};
  assert.equal((await bindOscOneTimeBootstrap(x.opts)(x.input)).status,'OSC_BOOTSTRAP_CLAIMED_BUT_AUTHORITY_OR_BASELINE_CHANGED');
  assert.equal(x.writes.length,0);
 }
});
test('lost claim or writer reply gives observe-only; never retries the write',async()=>{
 for(const phase of ['claim','write']){
  const x=fixture();
  const call=phase==='claim'?'claimOnce':'submitPassive', prior=x.opts[call];
  x.opts[call]=async p=>{await prior(p);throw Error('fixture lost reply');};
  assert.equal((await bindOscOneTimeBootstrap(x.opts)(x.input)).status,'OSC_BOOTSTRAP_OUTCOME_UNKNOWN_READBACK_ONLY');
  assert.equal(x.attempts.length,1);assert.equal(x.writes.length,phase==='claim'?0:1);
 }
});
test('a different otherwise approved package cannot reclaim the same isolate',async()=>{
 const a=fixture(),b=fixture();
 b.manifest.appBuild=h('e');
 b.review.artifact=b.approval.artifact=validateOscBootstrapManifest(b.manifest);
 b.run.id=2;
 b.opts.claimOnce=a.opts.claimOnce;
 const one=await bindOscOneTimeBootstrap(a.opts)(a.input);
 const two=await bindOscOneTimeBootstrap(b.opts)(b.input);
 assert.equal(one.status,'OSC_BOOTSTRAP_SUBMITTED_AWAIT_INDEPENDENT_READBACK');
 assert.equal(two.status,'OSC_BOOTSTRAP_ALREADY_CLAIMED_READBACK_ONLY');
 assert.equal(b.writes.length,0);
 assert.equal(a.attempts[0].key,a.attempts[1].key);
 assert.notEqual(a.attempts[0].artifact,a.attempts[1].artifact);
});

test('writer rehash requires exact app and migration bytes in manifest order',()=>{
 const m=base(),app=Buffer.from('app'),migrations=m.migrations.map(f=>({path:f.path,bytes:Buffer.from(f.path)}));
 const hash=b=>'sha256:'+createHash('sha256').update(b).digest('hex');
 m.appBuild=hash(app);m.migrations.forEach((f,i)=>f.digest=hash(migrations[i].bytes));
 const artifact=validateOscBootstrapManifest(m);
 const inputs={manifest:m,artifact,app,migrations};
 assert.equal(verifyOscBootstrapBytes(inputs),true);
 assert.equal(verifyOscBootstrapBytes({...inputs,app:Buffer.from('changed')}),false);
 assert.equal(verifyOscBootstrapBytes({...inputs,migrations:[...migrations].reverse()}),false);
 assert.equal(verifyOscBootstrapBytes({...inputs,artifact:h('e')}),false);
});

test('passive installation evaluates all no-spend gate receipts without requiring live OSC acceptance',async()=>{
 const f=fixture();
 assert.equal((await bindOscOneTimeBootstrap(f.opts)(f.input)).status,'OSC_BOOTSTRAP_SUBMITTED_AWAIT_INDEPENDENT_READBACK');
 assert.equal(f.writes.length,1);
 for(const mutate of [g=>g.review.liveAcceptance='PASSED',
  g=>g.review.gates.intelligence_advancement.phase='LIVE_AFTER_INSTALL',
  g=>delete g.review.gates.verified_learning]){
  const g=fixture();mutate(g);
  assert.equal((await bindOscOneTimeBootstrap(g.opts)(g.input)).status,'OSC_BOOTSTRAP_INDEPENDENT_GATES_UNVERIFIED');
  assert.equal(g.writes.length,0);
 }
});
