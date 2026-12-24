import {test} from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {bindOscSharedConnectionProvider} from '../src/bind-osc-shared-connection-provider.mjs';
const project='txqgqqievsttobujcsli', deployment='dpl_IsolatedOSC1234', revision='a'.repeat(40);
const H=x=>'sha256:'+x.repeat(64);
function fixture(){
 const calls=[],opens=[];
 const e={project,deployment,revision,owner:randomUUID(),authorityReceipt:H('a'),status:'INDEPENDENT_OSC_CONNECTIONS_CURRENT',
  previewOnly:true,revoked:false,expiresAt:1200,execution_authorized:false,installation_authorized:false,separateProviderApprovalRequired:true,
  lanes:Object.fromEntries(Object.entries({trigger:'reality_osc_trigger_runtime',worker:'reality_osc_worker_runtime',
   issuer:'reality_osc_issuer_runtime',verifier:'reality_osc_verifier_runtime',chat:'REALITY_CHAT_AUTHENTICATED_OWNER'})
   .map(([k,role],i)=>[k,{identity:randomUUID(),role,connectionReceipt:H(''+(i+1)),separatelyAuthenticated:true,readOnlyProof:true}]))};
 const ops={
  trigger:['verifyTriggerDelivery','readScopedProjection','callWakeIntake'],
  worker:['callPrivateLedger','reasoningGateway','ensureExactQuote'],
  issuer:['callChatIssuer'],chat:['readConfirmedOwnerDecision']};
 const opts={revision,now:()=>1000,readIndependentRuntimeEvidence:async()=>e,
  openExistingScopedPorts:async x=>{
   opens.push(x.lane);
   return {...x.proof,legacyCredential:false,...(x.lane==='worker'?{model:'fixture-pinned'}:{}),
    ...Object.fromEntries(ops[x.lane].map(y=>[y,async(...args)=>{calls.push([x.lane,y,args]);return 'fixture';}]))};
  }};
 return {e,calls,opens,opts,where:{project,deployment}};
}
test('one shared provider returns scoped ports without opening an independent verifier credential or exposing a model key',async()=>{
 const f=fixture(),bind=bindOscSharedConnectionProvider(f.opts);
 const result=await bind(f.where);
 assert.equal(result.status,'CURRENT_INDEPENDENT_OSC_RUNTIME_PORTS');assert.equal(result.apiKey,undefined);
 assert.deepEqual(f.opens,['trigger','worker','issuer','chat']);
 await result.callWakeIntake('reality_osc_read_exact_approval_observation_v1',{});
 await result.callPrivateLedger('reality_osc_exact_advisory_ledger_v1',{p_phase:'scope'});
 await result.callChatIssuer('reality_osc_chat_exact_card_v1',{});
 await result.readConfirmedOwnerDecision({});
 assert.deepEqual(f.calls.map(a=>a[0]),['trigger','worker','issuer','chat']);
});
test('shared identity, wrong revision, inherited legacy credentials, and switched role cannot bind',async()=>{
 for(const change of [f=>f.e.lanes.issuer.identity=f.e.lanes.worker.identity,f=>f.e.revision='b'.repeat(40),
  f=>{const open=f.opts.openExistingScopedPorts;f.opts.openExistingScopedPorts=async x=>({...await open(x),legacyCredential:true});},
  f=>{const open=f.opts.openExistingScopedPorts;f.opts.openExistingScopedPorts=async x=>({...await open(x),role:'service_role'});}]){
  const f=fixture();change(f);assert.equal(await bindOscSharedConnectionProvider(f.opts)(f.where),null);assert.deepEqual(f.calls,[]);
 }
});
test('cross-lane RPC, revocation and deployment mismatch fail without reaching the connection',async()=>{
 const f=fixture(),bind=bindOscSharedConnectionProvider(f.opts),r=await bind(f.where);
 await assert.rejects(r.callPrivateLedger('reality_osc_chat_confirm_exact_cap_v1',{}),/NOT_ALLOWED/);
 await assert.rejects(r.callWakeIntake('reality_osc_exact_advisory_ledger_v1',{}),/NOT_ALLOWED/);
 assert.equal(await bind({...f.where,deployment:'dpl_wrongPreview123'}),null);
 f.e.revoked=true;
 await assert.rejects(r.workerGateway.readOnlyOperationalAdvisory({}),/NO_LONGER_CURRENT/);
 assert.deepEqual(f.calls,[]);
});
