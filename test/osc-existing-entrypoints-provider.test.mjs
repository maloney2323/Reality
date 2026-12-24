import {test} from 'node:test';
import assert from 'node:assert/strict';
import {generateKeyPairSync,sign,verify,randomUUID} from 'node:crypto';
import {configureIsolatedExternalUniverse} from '../src/reality-isolated-external-universe-host-v1.js';
import {bindOscSharedConnectionProvider} from '../src/bind-osc-shared-connection-provider.mjs';
import {oscDigest} from '../src/bind-osc-signed-worker.mjs';
const project='txqgqqievsttobujcsli',deployment='dpl_IsolatedOSC1234',topicName='reality-universe-external-evidence-v1';
const H=c=>'sha256:'+c.repeat(64);
function fixture(){
 const owner=randomUUID(),channelId=randomUUID(),root=randomUUID(),eventId=randomUUID(),deliveryNonce=randomUUID();
 const kind='REALITY_OSC_OBSERVATION_V1';
 const projection={owner,root,worldline:randomUUID(),obligation:'system:'+root,head:H('1'),revision:2,ledgerScope:H('2'),canonical:true};
 const trigger={...projection,kind,eventId,wake:eventId,deliveryNonce,authorityDoc:H('3'),grantId:randomUUID(),channelId,
  observedAt:'2026-12-24T16:30:00Z',expiresAt:'2026-12-24T16:45:00Z',subjectKind:'SYSTEM_SCOPE',obligationOpen:false,
  status:'VERIFIED_EXACT_TRIGGER_DELIVERY',effect:'READ_ONLY_OPERATIONAL_ADVISORY',deployment,
  projectionDigest:oscDigest(projection),deliveryReceipt:H('4'),execution_authorized:false,installation_authorized:false};
 const {publicKey,privateKey}=generateKeyPairSync('ed25519');
 const raw=JSON.stringify(trigger),signature=sign(null,Buffer.from(raw),privateKey).toString('base64');
 const notice={kind,eventId,deliveryNonce,signedEnvelope:{raw,signature}};
 const calls=[];
 const env={VERCEL_ENV:'preview',VERCEL_DEPLOYMENT_ID:deployment,VERCEL_URL:'isolated-fixture.vercel.app',
  REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,REALITY_UNIVERSE_OSC_ADVISORY_READY:'true',
  REALITY_UNIVERSE_OSC_CHAT_CONVERSATION_READY:'true',REALITY_UNIVERSE_OSC_PREVIEW_ONLY:'true'};
 const binding={project,deployment,owner,status:'CURRENT_INDEPENDENT_OSC_RUNTIME_PORTS',distinctAuthorityIdentities:true,
  execution_authorized:false,installation_authorized:false,model:'gpt-5.4-2026-03-05',workerGateway:{readOnlyOperationalAdvisory:async()=>assert.fail('provider not permitted')},ensureExactQuote:async()=>assert.fail('quote not permitted'),
  callChatIssuer:async (name,p)=>{calls.push(['issuer',name,p]);return [];},
  callWakeIntake:async (name,p)=>{calls.push(['trigger',name,p]);return true;},
  callPrivateLedger:async (name,p)=>{calls.push(['worker',name,p]);return null;},
  readConfirmedOwnerDecision:async()=>null,
  readScopedProjection:async()=>projection,
  verifyTriggerDelivery:async s=>s&&verify(null,Buffer.from(s.raw),publicKey,Buffer.from(s.signature,'base64'))?JSON.parse(s.raw):null};
 const args={env,now:()=>Date.parse('2026-12-24T16:32:00Z'),
  fetchImpl:async()=>assert.fail('unexpected network or provider operation'),
  makeQueue:()=>({send:async()=>assert.fail('unexpected publication'),handleNodeCallback:fn=>fn}),
  readOscRuntimeBinding:async x=>{assert.deepEqual(x,{project,deployment});return binding;}};
 const request={method:'GET',query:{osc_reasoning:'1',conversation_id:channelId},headers:{}};
 return {args,binding,owner,request,notice,calls};
}
test('existing host sends authenticated owner Chat and the existing signed queue into the same OSC composition',async()=>{
 const f=fixture();
 const chat=await configureIsolatedExternalUniverse({...f.args,mode:'osc-chat'});
 assert.equal((await chat.routeOwnerChat({request:f.request,authenticatedOwner:f.owner})).http,200);
 assert.equal(f.calls.filter(x=>x[0]==='issuer').length,2);
 const host=await configureIsolatedExternalUniverse({...f.args,mode:'universe'});
 const result=await host.callback(f.notice,{topicName});
 assert.equal(result.status,'OSC_CURRENT_READ_SCOPE_REQUIRED');
 assert.equal(f.calls.filter(x=>x[0]==='trigger').length,1);
 assert.equal(f.calls.filter(x=>x[0]==='worker').length,1);
 assert.deepEqual(f.calls.find(x=>x[0]==='worker')?.[2].p_phase,'scope');
});
test('forged wake, cross-topic delivery and legacy Work never enter an OSC-only Preview',async()=>{
 const f=fixture();
 const host=await configureIsolatedExternalUniverse({...f.args,mode:'universe'});
 assert.equal((await host.callback(f.notice,{topicName:'other'})).status,'OSC_QUEUE_DELIVERY_NOT_ADMITTED');
 const bad={...f.notice,signedEnvelope:{...f.notice.signedEnvelope,raw:f.notice.signedEnvelope.raw.replace('SYSTEM_SCOPE','OPEN_OBLIGATION')}};
 assert.equal((await host.callback(bad,{topicName})).status,'OSC_SIGNED_OBSERVATION_SCOPE_REJECTED');
 assert.equal((await host.callback({kind:'APPROVED_WORK_BATCH_WAKE'},{topicName})).status,'EXTERNAL_UNIVERSE_LEGACY_LANE_NOT_ADMITTED');
 assert.deepEqual(f.calls,[]);
});
test('missing binding, wrong isolate, and shared authority never mount OSC',async()=>{
 for(const change of [f=>delete f.args.readOscRuntimeBinding,f=>f.binding.project='wrong',
  f=>f.binding.callWakeIntake=f.binding.callPrivateLedger]){
  const f=fixture();change(f);
  await assert.rejects(configureIsolatedExternalUniverse({...f.args,mode:'osc-chat'}));
  assert.deepEqual(f.calls,[]);
 }
});

test('OSC-only Preview with unavailable scoped bindings never falls back to legacy sources',async()=>{
 const f=fixture();f.args.readOscRuntimeBinding=async()=>{throw Error('fixture unavailable');};
 f.args.env.VERCEL_GIT_COMMIT_REF='reality/isolated-openai-governance-gateway-20261108';
 f.args.env.REALITY_STANDALONE_OPENAI_API_KEY='fixture-legacy-never-use';
 f.args.readDatabase=()=>assert.fail('fallback must not read legacy credentials');
 await assert.rejects(configureIsolatedExternalUniverse({...f.args,mode:'universe'}),/NOT_CONFIGURED/);
 assert.deepEqual(f.calls,[]);
});

test('shared verified provider reaches both real host modes without giving Chat the worker key',async()=>{
 const f=fixture(), b=f.binding, revision='f'.repeat(40), owner=b.owner;
 const names={trigger:'reality_osc_trigger_runtime',worker:'reality_osc_worker_runtime',
  issuer:'reality_osc_issuer_runtime',verifier:'reality_osc_verifier_runtime',chat:'REALITY_CHAT_AUTHENTICATED_OWNER'};
 const lanes=Object.fromEntries(Object.entries(names).map(([lane,role],i)=>[lane,{role,identity:randomUUID(),
  connectionReceipt:H(''+(i+1)),separatelyAuthenticated:true,readOnlyProof:true}]));
 const e={status:'INDEPENDENT_OSC_CONNECTIONS_CURRENT',project,deployment,revision,owner,lanes,
  authorityReceipt:H('f'),previewOnly:true,revoked:false,expiresAt:Date.parse('2026-12-24T16:43:20Z'),
  execution_authorized:false,installation_authorized:false,separateProviderApprovalRequired:true};
 const ports={
  trigger:{verifyTriggerDelivery:b.verifyTriggerDelivery,readScopedProjection:b.readScopedProjection,callWakeIntake:b.callWakeIntake},
  worker:{callPrivateLedger:b.callPrivateLedger,model:b.model,reasoningGateway:b.workerGateway.readOnlyOperationalAdvisory,ensureExactQuote:b.ensureExactQuote},
  issuer:{callChatIssuer:b.callChatIssuer},chat:{readConfirmedOwnerDecision:b.readConfirmedOwnerDecision}};
 const opened=[];
 const readOscRuntimeBinding=bindOscSharedConnectionProvider({revision,now:f.args.now,readIndependentRuntimeEvidence:async()=>e,
  openExistingScopedPorts:async x=>{opened.push(x.lane);return {...x.proof,...ports[x.lane]};}});
 const opts={...f.args,readOscRuntimeBinding};
 const chat=await configureIsolatedExternalUniverse({...opts,mode:'osc-chat'});
 assert.equal((await chat.routeOwnerChat({request:f.request,authenticatedOwner:f.owner})).http,200);
 const queue=await configureIsolatedExternalUniverse({...opts,mode:'universe'});
 assert.equal((await queue.callback(f.notice,{topicName})).status,'OSC_CURRENT_READ_SCOPE_REQUIRED');
 assert.deepEqual(new Set(opened),new Set(['trigger','worker','issuer','chat']));
 assert.equal(f.calls.filter(x=>x[0]==='worker').length,1);
});
