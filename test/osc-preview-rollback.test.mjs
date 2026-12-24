import {test} from 'node:test';
import assert from 'node:assert/strict';
import {bindOscPreviewRollback} from '../src/bind-osc-preview-rollback.mjs';
const H=x=>'sha256:'+x.repeat(64);
function fixture(){
 const p={candidateDeployment:'dpl_candidateABC',previousDeployment:'dpl_previousDEF',
  candidateRevision:'a'.repeat(40),previousRevision:'b'.repeat(40),artifact:H('1'),authorization:H('2')};
 const common={vercelProject:'prj_5A3b0WG9IuvzyEUBw9tD9v8jcha8',databaseProject:'txqgqqievsttobujcsli'};
 const scope={...p,...common,status:'EXACT_PASSIVE_OSC_ROLLBACK_AUTHORIZED',sharedAliasChangeAllowed:false,modelSpendAllowed:false};
 const state={...common,independent:true,previewOnly:true,sharedAliasChanged:false,baselineProtected:true,baselineReady:true,
  baselineDeployment:p.previousDeployment,baselineRevision:p.previousRevision,candidateDeployment:p.candidateDeployment,
  candidateRevision:p.candidateRevision,artifact:p.artifact,databasePrivilegesWithdrawn:true,candidateTrafficQuiesced:true,
  candidateAdmission:'QUIESCED',expectedState:H('3'),receipt:H('4')};
 const writes=[];let claimed=false;
 const ports={readAuthorizedScope:async()=>scope,readIndependentState:async()=>({...state}),
  claimWithdrawalOnce:async q=>{if(claimed)return {status:"ALREADY_CLAIMED"};claimed=true;return {...q,status:"ROLLBACK_CLAIM_CREATED_ONCE",receipt:H("5")};},
  withdrawCandidate:async q=>{writes.push(q);state.candidateAdmission='WITHDRAWN';}};
 return {p,scope,state,ports,writes};
}
test('exact isolated candidate withdraws without alias move and preserves the immutable baseline',async()=>{
 const f=fixture();const go=bindOscPreviewRollback(f.ports);
 assert.equal((await go(f.p)).status,'OSC_PREVIEW_ROLLBACK_INDEPENDENTLY_OBSERVED');
 assert.equal((await go(f.p)).status,'OSC_PREVIEW_ROLLBACK_ALREADY_OBSERVED');
 assert.equal(f.writes.length,1);assert.equal(f.writes[0].expectedState,H('3'));
 assert.equal(f.writes[0].sharedAliasChangeAllowed,false);
});
test('baseline drift, unquiesced candidate, or active runtime access prevents any provider write',async()=>{
 for(const edit of [x=>x.state.baselineRevision='c'.repeat(40),x=>x.state.candidateTrafficQuiesced=false,
  x=>x.state.databasePrivilegesWithdrawn=false,x=>x.state.sharedAliasChanged=true,x=>x.scope.modelSpendAllowed=true]){
  const f=fixture();edit(f);await bindOscPreviewRollback(f.ports)(f.p);assert.equal(f.writes.length,0);
 }
});
test('lost response uses only independent readback and never writes twice in the same call',async()=>{
 for(const committed of [true,false]){
  const f=fixture();f.ports.withdrawCandidate=async q=>{f.writes.push(q);if(committed)f.state.candidateAdmission='WITHDRAWN';
   throw Error('no response');};
  const r=await bindOscPreviewRollback(f.ports)(f.p);
  assert.equal(r.status,committed?'OSC_PREVIEW_ROLLBACK_INDEPENDENTLY_OBSERVED':'OSC_PREVIEW_ROLLBACK_UNCONFIRMED_READBACK_ONLY');
  const retry=await bindOscPreviewRollback(f.ports)(f.p);
  assert.equal(retry.status,committed?"OSC_PREVIEW_ROLLBACK_ALREADY_OBSERVED":"OSC_PREVIEW_ROLLBACK_UNCONFIRMED_READBACK_ONLY");
  assert.equal(f.writes.length,1);
 }
});
