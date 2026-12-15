import test from 'node:test';
import assert from 'node:assert/strict';
import {authorizedReleaseOperator,validBenchmarkReleaseTransport,validOwnerReleaseIntent,ownerReleaseScopeMatches,resolveCanonicalReleaseDeployment,describeQualifiedReleaseAuthorityGap,buildPresentWorkerObservation,matchesPinnedDiagnosticReviewPreparation,default as handler}
 from '../api/reality/governed-worker-release-control-plane.js';
import {readFileSync} from 'node:fs';
import {qualifySavedBuilderTriageProof} from '../src/reality-governed-release-independent-qualification-v1.js';

import {readVerifiedIndependentWorkerForChat} from '../src/reality-independent-worker-chat-context-v1.js';

function res(){
 const out={statusCode:200,headers:{},body:null};
 return {out,setHeader(k,v){out.headers[k]=v;return this},
  status(n){out.statusCode=n;return this},
  json(b){out.body=b;return this}};
}
test('independent control plane uses fixed timing-safe operator token',()=>{
 const secret='a'.repeat(64);
 assert.equal(authorizedReleaseOperator('Bearer '+secret,secret),true);
 assert.equal(authorizedReleaseOperator('Bearer '+'b'.repeat(64),secret),false);
 assert.equal(authorizedReleaseOperator('Bearer '+secret,undefined),false);
 assert.equal(authorizedReleaseOperator('Basic '+secret,secret),false);
});
test('bound transport shape is restricted to exact preview recovery or delegated activation',()=>{
 const env={VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'REQUALIFY_EXISTING_CONTINUITY_SOURCE'};
 const body={intent:'RECOVER_REJECTED_DIAGNOSTIC_RELEASE',request_id:'aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa',
  proposal_fingerprint:'sha256:'+'b'.repeat(64),issued_at:Math.floor(Date.now()/1000),signature:'c'.repeat(64)};
 const r={body,query:{}};
 assert.equal(validBenchmarkReleaseTransport(r,env),true);
 assert.equal(validBenchmarkReleaseTransport({...r,body:{...body,intent:'SWITCH_EXACT_APPROVED_RELEASE'}},env),true);
 for(const changed of [{...body,signature:'invalid'},{...body,issued_at:body.issued_at-300},
  {...body,owner_id:'untrusted'},{...body,target:'arbitrary'},{...body,intent:'OWNER_APPROVE_EXACT_RELEASE'}])
  assert.equal(validBenchmarkReleaseTransport({...r,body:changed},env),false);
 assert.equal(validBenchmarkReleaseTransport(r,{...env,VERCEL_ENV:'production'}),false);
 assert.equal(validBenchmarkReleaseTransport(r,{...env,REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL'}),false);
 const source=readFileSync(new URL('../api/reality/governed-worker-release-control-plane.js',import.meta.url),'utf8');
 assert.ok(source.indexOf('await adapters.authenticateBenchmarkTransport(')<source.indexOf('await adapters.readSchedule()'));
 assert.ok(source.indexOf('await qualifyCurrentIsolatedSignedWorkerRelease(')<source.indexOf('await adapters.reconcileRejectedBenchmarkTransport('));
 assert.ok(source.indexOf('await adapters.reconcileRejectedBenchmarkTransport(')<source.indexOf('await adapters.prepareExactRelease('));
 assert.match(source,/BENCHMARK_RELEASE_TRANSPORT_PACKET_CHANGED_NO_REPLAY/);
});
test('external GET and unauthorized POST cannot inspect or switch',async()=>{
 let r=res();
 await handler({method:'GET'},r);
 assert.equal(r.out.statusCode,405);
 r=res();
 await handler({method:'POST',headers:{authorization:'Bearer '+'a'.repeat(64)},
  body:{intent:'SWITCH_EXACT_APPROVED_RELEASE'}},r);
 assert.equal(r.out.statusCode,403);
 assert.equal(r.out.body.original_job_completed,false);
 assert.equal(r.out.body.production_changed,false);
});
test('a real signed operator cannot submit arbitrary deployment or approval inputs',async()=>{
 const oldEnv=process.env.VERCEL_ENV,oldToken=process.env.REALITY_RELEASE_CONTROL_OPERATOR_TOKEN;
 process.env.VERCEL_ENV='preview';
 process.env.REALITY_RELEASE_CONTROL_OPERATOR_TOKEN='f'.repeat(64);
 try{
  const r=res();
  await handler({method:'POST',
   headers:{authorization:'Bearer '+'f'.repeat(64)},query:{},
   body:{intent:'SWITCH_EXACT_APPROVED_RELEASE',target:'attacker.vercel.app'}},r);
  assert.equal(r.out.statusCode,400);
  assert.equal(r.out.body.status,'GOVERNED_RELEASE_CONTROL_INTENT_INVALID');
 }finally{
  if(oldEnv===undefined)delete process.env.VERCEL_ENV;
  else process.env.VERCEL_ENV=oldEnv;
  if(oldToken===undefined)delete process.env.REALITY_RELEASE_CONTROL_OPERATOR_TOKEN;
  else process.env.REALITY_RELEASE_CONTROL_OPERATOR_TOKEN=oldToken;
 }
});
test('endpoint only reaches one-use governed switch after independent provider reads',()=>{
 const s=readFileSync(new URL('../api/reality/governed-worker-release-control-plane.js',import.meta.url),'utf8');
 assert.match(s,/await adapters\.readSchedule\(\)/);
 assert.match(s,/qualifyCurrentIsolatedSignedWorkerRelease\(/);
 assert.match(s,/adapters\.readApprovedRelease\(/);
 assert.match(s,/triggerOneGovernedSignedWorkerReleaseSwitch\(/);
 assert.match(s,/schedule\.dedicated_stable_release_alias!==true/);
 assert.match(s,/release_switch_attempted:false/);
 assert.doesNotMatch(s,/req\.body\.release_sha/);
 assert.doesNotMatch(s,/req\.body\.scheduled_alias/);
});

test('qualified missing approval routes through existing durable preparation before any switch',()=>{
 const s=readFileSync(new URL('../api/reality/governed-worker-release-control-plane.js',import.meta.url),'utf8');
 const prepare=s.indexOf('await adapters.prepareExactRelease(');
 const qualification=s.indexOf('await qualifyCurrentIsolatedSignedWorkerRelease(');
 const switchIndex=s.indexOf('await triggerOneGovernedSignedWorkerReleaseSwitch(');
 assert.ok(qualification>0&&prepare>qualification&&switchIndex>prepare);
 assert.match(s,/if\(req.body.intent==='PREPARE_EXACT_RELEASE'\|\|req.body.intent==='OWNER_PREPARE_EXACT_RELEASE'\)/);
 assert.match(s,/PRESENT_EXACT_OWNER_RELEASE_PACKET/);
});

const exactRequest='aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa';
const owner='bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb';
const shift='cccccccc-cccc-4ccc-accc-cccccccccccc';
const project='abcdefghijklmnopqrst';
const browserHeaders={host:'test-preview.vercel.app',origin:'https://test-preview.vercel.app','content-type':'application/json','sec-fetch-site':'same-origin'};
const request=body=>({method:'POST',headers:browserHeaders,query:{},body});
const exactBody={intent:'OWNER_APPROVE_EXACT_RELEASE',request_id:exactRequest,proposal_fingerprint:'sha256:'+'a'.repeat(64)};
test('owner release accepts only same-origin exact explicit request, never arbitrary targets or identities',()=>{
 assert.equal(validOwnerReleaseIntent(request({intent:'OWNER_PREPARE_EXACT_RELEASE'})),true);
 assert.equal(validOwnerReleaseIntent(request(exactBody)),true);
 const admission={...exactBody,intent:'OWNER_APPROVE_EXACT_SOURCE_ADMISSION_RELEASE'};
 assert.equal(validOwnerReleaseIntent(request(admission)),true);
 for(const b of [{...admission,source_ref:'https://github.com/example/repo/pull/1'},{...admission,additional_source_authority_minutes:481},{...admission,owner_id:owner},{...admission,proposal_fingerprint:'wrong'}])assert.equal(validOwnerReleaseIntent(request(b)),false);
 assert.equal(validOwnerReleaseIntent({...request(admission),headers:{...browserHeaders,origin:'https://foreign.example'}}),false);
 for(const body of [{...exactBody,release_sha:'a'.repeat(40)},{...exactBody,owner_id:owner},
  {...exactBody,proposal_fingerprint:'wrong'},{...exactBody,request_id:'wrong'},
  {intent:'OWNER_APPROVE_EXACT_RELEASE'},{intent:'SWITCH_EXACT_APPROVED_RELEASE'},
  {intent:'OWNER_PREPARE_EXACT_RELEASE',token:'x'},null,[]]){
  assert.equal(validOwnerReleaseIntent(request(body)),false);
 }
 for(const headers of [{...browserHeaders,origin:'https://foreign.example'},
  {...browserHeaders,origin:undefined},{...browserHeaders,'content-type':'text/plain'},
  {...browserHeaders,'sec-fetch-site':'cross-site'}]){
  assert.equal(validOwnerReleaseIntent({...request(exactBody),headers}),false);
 }
 assert.equal(validOwnerReleaseIntent({...request(exactBody),query:{target:'x'}}),false);
});
test('owner release is feature-gated to exact authenticated owner and canonical Preview database',()=>{
 const env={VERCEL_ENV:'preview',REALITY_RELEASE_CHAT_OWNER_ENABLED:'true',
  REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_SIGNED_WORKER_RELEASE_OWNER_ID:owner,REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID:shift,
  REALITY_RELEASE_CONTROL_DB_PROJECT_REF:project,REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
  REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:project};
 const db={strictSecrets:true,project,url:'https://'+project+'.supabase.co'};
 const session={user_id:owner,config:{url:db.url}};
 assert.equal(ownerReleaseScopeMatches(session,db,env),true);
 for(const e of [{VERCEL_ENV:'production'},{REALITY_RELEASE_CHAT_OWNER_ENABLED:'false'},
  {REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'ISOLATED_PREVIEW'},
  {REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID:undefined},{REALITY_RELEASE_CONTROL_DB_PROJECT_REF:'wrong'}]){
  assert.equal(ownerReleaseScopeMatches(session,db,{...env,...e}),false);
 }
 assert.equal(ownerReleaseScopeMatches(null,db,env),false);
 assert.equal(ownerReleaseScopeMatches({...session,user_id:shift},db,env),false);
 assert.equal(ownerReleaseScopeMatches(session,{...db,strictSecrets:false},env),false);
 assert.equal(ownerReleaseScopeMatches(session,{...db,url:'https://wrong.supabase.co'},env),false);
});
test('owner prepare without verified session cannot qualify, and wrong origin is refused',async()=>{
 const changes={VERCEL_ENV:'preview',REALITY_RELEASE_CHAT_OWNER_ENABLED:'true',
  REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
  REALITY_PERSONAL_CHAT_SUPABASE_URL:'https://'+project+'.supabase.co',
  REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_test',
  REALITY_CHAT_RECEIPT_HMAC_KEY:'a'.repeat(32)};
 const old=Object.fromEntries(Object.keys(changes).map(k=>[k,process.env[k]]));
 Object.assign(process.env,changes);
 try{
  const r=res();await handler(request({intent:'OWNER_PREPARE_EXACT_RELEASE'}),r);
  assert.equal(r.out.statusCode,401);
  assert.equal(r.out.body.status,'GOVERNED_RELEASE_CHAT_SIGN_IN_REQUIRED');
  const bad=res();await handler({...request(exactBody),headers:{...browserHeaders,origin:'https://foreign.example'}},bad);
  assert.equal(bad.out.statusCode,403);
  assert.equal(bad.out.body.status,'GOVERNED_RELEASE_CHAT_EXACT_OWNER_ACTION_REQUIRED');
  process.env.REALITY_RELEASE_CHAT_OWNER_ENABLED='false';
  const disabled=res();await handler(request(exactBody),disabled);
  assert.equal(disabled.out.statusCode,403);
  assert.equal(disabled.out.body.status,'GOVERNED_RELEASE_CHAT_NOT_ENABLED');
 }finally{for(const [k,v] of Object.entries(old)){if(v===undefined)delete process.env[k];else process.env[k]=v;}}
});
test('Chat consent requalifies and reads exact approval back before original fenced release switch',()=>{
 const s=readFileSync(new URL('../api/reality/governed-worker-release-control-plane.js',import.meta.url),'utf8');
 const qualify=s.indexOf('await qualifyCurrentIsolatedSignedWorkerRelease(');
 const prepare=s.indexOf('await adapters.prepareExactRelease(');
 const compare=s.indexOf('packet.proposal_fingerprint!==req.body.proposal_fingerprint');
 const intent=s.indexOf('if(sourceAdmissionApproval!==marked)');
 const approve=s.indexOf('await approveOwnerPacket(session,packet,sourceAdmissionApproval)');
 const verify=s.indexOf('approval?.receipt_sha256!==approved.receipt_sha256');
 const deliver=s.indexOf('await triggerOneGovernedSignedWorkerReleaseSwitch(');
 assert.ok(qualify>=0&&qualify<prepare&&prepare<compare&&compare<intent&&intent<approve&&approve<verify&&verify<deliver);
 assert.match(s,/p_authority_intent:'APPROVE_EXACT_SOURCE_ADMISSION_RELEASE'/);
 assert.match(s,/additional_source_authority_minutes===480/);
 assert.match(s,/Authorization:'Bearer '\+session.access_token/);
 assert.match(s,/GOVERNED_RELEASE_CHAT_EXISTING_APPROVAL_RECONCILE_NO_REPLAY/);
 const ui=readFileSync(new URL('../reality-chat-governed-release-v1.js',import.meta.url),'utf8');
 const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
 assert.ok(html.includes('/reality-chat-governed-release-v1.js'));
 assert.match(ui,/request\(\{intent:'OWNER_PREPARE_EXACT_RELEASE'\}\)/);
 assert.match(ui,/intent:'OWNER_APPROVE_EXACT_RELEASE',request_id:p.request_id/);
 assert.match(ui,/intent:'OWNER_APPROVE_EXACT_SOURCE_ADMISSION_RELEASE',request_id:p.request_id/);
 assert.match(ui,/await request\(decision\)/);
 assert.match(ui,/Source admission only, for at most 8 hours/);
 assert.match(ui,/if\(!signed\(\)\|\|busy\|\|uncertain/);
 assert.doesNotMatch(ui,/setInterval|localStorage|OPERATOR_TOKEN/);
});

test('idle Chat has no main-dashboard timers; detailed reads are on demand',()=>{
 const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
 const workspace=readFileSync(new URL('../reality-chat-workspace-v1.js',import.meta.url),'utf8');
 assert.match(html,/onRoute\('work','shifts'\)&&!wcEasyRepairBusy/);
 assert.match(html,/onRoute\('home','value'\)\)void realityBusinessRefresh/);
 assert.doesNotMatch(html,/setInterval\(\(\)=>\{if\(homeOwnerSignedIn\(\)\)void realityChatRefreshEvents/);
 assert.match(html,/window.addEventListener\('reality:chat-work-opened',async/);
 assert.match(workspace,/next==='work'\)window.dispatchEvent\(new CustomEvent\('reality:chat-work-opened'\)\)/);
 const detail=readFileSync(new URL('../reality-chat-continuous-qualification-v1.js',import.meta.url),'utf8');
 assert.match(detail,/reality:chat-work-opened/);
 assert.doesNotMatch(detail,/setInterval\(/);
 const release=readFileSync(new URL('../reality-chat-governed-release-v1.js',import.meta.url),'utf8');
 assert.match(release,/document.getElementById\('privateTranscript'\)/);
 assert.match(release,/thread.append\(card\)/);
 assert.match(release,/!thread.contains\(card\)/);
 assert.doesNotMatch(release,/realityChatPanelWork|setInterval|setTimeout/);
});

test('release explanation separates verified delivery from completion and preserves conversational choice',()=>{
 const ui=readFileSync(new URL('../reality-chat-governed-release-v1.js',import.meta.url),'utf8');
 assert.match(ui,/evidenceDetails.open=false/);
 assert.match(ui,/whether the worker actually runs and whether the original job passes independent verification/);
 assert.match(ui,/You do not need to approve this release again/);
 assert.match(ui,/Ask Reality what happens next/);
 const followup=ui.slice(ui.indexOf("discuss.addEventListener('click'"),ui.indexOf('const valid='));
 assert.match(followup,/prompt.value=/);
 assert.doesNotMatch(followup,/fetch\(|\.click\(|request\(/);
 const chat=readFileSync(new URL('../api/reality/personal-chat.js',import.meta.url),'utf8');
 assert.match(chat,/id:'worker_wake',read:\(\)=>readVerifiedIndependentWorkerForChat/);
 assert.match(chat,/employee_shift:employeeShiftObservations,worker_wake:workerWakeObservations/);
 assert.match(chat,/\.\.\.workerWakeObservations/);
 const reader=readFileSync(new URL('../src/reality-independent-worker-chat-context-v1.js',import.meta.url),'utf8');
 assert.match(chat,/includeEvidence:domain\('INDEPENDENT_WORKER'\)/);
 assert.match(reader,/db\.url!==session\?\.config\?\.url/);
 assert.match(reader,/execution_authorized_by_read!==false/);
});


test('canonical admission binds the actual provider deployment, never an old pin or caller identity',()=>{
 const base=Object.freeze({VERCEL_ENV:'preview',VERCEL_DEPLOYMENT_ID:'dpl_current12345',
  REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL',
  REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA:'a'.repeat(40),
  REALITY_SIGNED_WORKER_TARGET_RELEASE_REF:'feature/exact-admission',
  REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID:'dpl_previous12345'});
 const actual=resolveCanonicalReleaseDeployment(base);
 assert.equal(actual.REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID,base.VERCEL_DEPLOYMENT_ID);
 assert.equal(actual.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA,base.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA);
 assert.equal(actual.REALITY_SIGNED_WORKER_TARGET_RELEASE_REF,base.REALITY_SIGNED_WORKER_TARGET_RELEASE_REF);
 assert.equal(base.REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID,'dpl_previous12345');
 assert.equal(resolveCanonicalReleaseDeployment({...base,VERCEL_DEPLOYMENT_ID:undefined}).REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID,undefined);
 for(const other of [{VERCEL_ENV:'production'},{REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'ISOLATED_PREVIEW'},
  {REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'PREPARE_FINAL_LOOP_CHILD_OWNER_PACKET'}]){
  const input={...base,...other};assert.equal(resolveCanonicalReleaseDeployment(input),input);
 }
 const review={...base,REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'};
 assert.equal(resolveCanonicalReleaseDeployment(review).REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID,base.VERCEL_DEPLOYMENT_ID);
 const diagnostic={...base,REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'REQUALIFY_EXISTING_CONTINUITY_SOURCE'};
 assert.equal(resolveCanonicalReleaseDeployment(diagnostic).REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID,base.VERCEL_DEPLOYMENT_ID);
 const discover={...diagnostic,REALITY_RELEASE_GITHUB_CI_READ_MODE:'EXISTING_GOVERNED_BROKER',
  VERCEL_GIT_COMMIT_SHA:'b'.repeat(40),VERCEL_GIT_COMMIT_REF:base.REALITY_SIGNED_WORKER_TARGET_RELEASE_REF};
 assert.equal(resolveCanonicalReleaseDeployment(discover).REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA,'b'.repeat(40));
 assert.equal(resolveCanonicalReleaseDeployment({...discover,VERCEL_GIT_COMMIT_REF:'feature/foreign'}).REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA,undefined);
 assert.equal(resolveCanonicalReleaseDeployment({...discover,VERCEL_GIT_COMMIT_SHA:undefined}).REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA,undefined);
 for(const bad of [{VERCEL_ENV:'production'},{REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'ISOLATED_PREVIEW'}]){
  const input={...diagnostic,...bad};assert.equal(resolveCanonicalReleaseDeployment(input),input);
 }
});


test('operational decisions remain in the existing approval flow; only qualified pending release decisions enter Chat',()=>{
 const workspace=readFileSync(new URL('../reality-chat-workspace-v1.js',import.meta.url),'utf8');
 const release=readFileSync(new URL('../reality-chat-governed-release-v1.js',import.meta.url),'utf8');
 const review=readFileSync(new URL('../reality-chat-final-loop-child-approval-v1.js',import.meta.url),'utf8');
 assert.match(workspace,/realityChatInlineDecisions/);
 assert.match(workspace,/panels\.approvals\.append\(decisions\)/);
 assert.doesNotMatch(workspace,/composerControls\.append\(decisions\)/);
 assert.match(release,/dismissed=true,epoch=0/);
 assert.match(release,/reality:chat-release-requested/);
 assert.match(review,/reality:chat-review-requested/);
 for(const ui of [release,review]){
  assert.match(ui,/card\.remove\(\)/);
  assert.match(ui,/thread\.append\(card\)/);
 }
});

test('qualified authority gap preserves exact evidence and never authorizes activation',()=>{
 const sha='a'.repeat(40),hash='sha256:'+'b'.repeat(64),alias='stable-benchmark.vercel.app';
 const s={owner_id:owner,shift_id:shift,release_sha:sha,scheduled_alias:alias,
  capability_key:'REQUALIFY_EXISTING_CONTINUITY_SOURCE',target_environment:'CANONICAL_BENCHMARK_PREVIEW',
  source_ref:'https://github.com/example/repo/pull/9',original_work_id:'work:'+'c'.repeat(32),
  continuity_root_id:exactRequest,continuity_revision:22,qualifier_receipt_sha256:hash,
  diagnostic_only:true,child_execution_enabled:false,parent_delivery_enabled:false,production_changed:false};
 const q={status:'QUALIFIED_EXACT_CANONICAL_SIGNED_WORKER_RELEASE_READ_ONLY',read_only:true,production_changed:false,
  candidate:{sha,shift_id:shift,scheduled_alias:alias,capability_key:s.capability_key,preview_only:true,
   production_changed:false,runtime_scope:s},
  ci:{status:'INDEPENDENT_FROZEN_CI_PASSED',release_sha:sha,independently_verified:true,test_source_pinned:true,run_id:12},
  provider_release_proof_sha256:hash,independent_isolation_proof_sha256:hash};
 const p={status:'SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED',owner_id:owner,shift_id:shift,
  release_sha:sha,capability_key:s.capability_key,request_id:exactRequest,proposal_fingerprint:hash,
  owner_approval_granted:false,release_changed:false};
 const gap=describeQualifiedReleaseAuthorityGap({qualification:q,packet:p});
 assert.equal(gap.boundary,'BENCHMARK_ACTIVATION_DELEGATION_NOT_ESTABLISHED');
 assert.equal(gap.qualification_evidence.independent_ci_run_id,12);
 assert.equal(gap.exact_existing_packet.proposal_fingerprint,hash);
 assert.equal(gap.origin_packet_id,null);
 assert.equal(gap.origin_identity_verified,false);
 assert.equal(gap.requested_warrant_delta.activation_window_seconds,60);
 assert.equal(gap.requested_warrant_delta.artifact_sha256_required,true);
 assert.equal(gap.requested_warrant_delta.rollback_rights_required,true);
 assert.equal(gap.requested_warrant_delta.production_permitted,false);
 assert.equal(gap.activation_authorized,false);
 assert.equal(gap.continuity_persisted,false);
 for(const bad of [{target_environment:'production'},{child_execution_enabled:true},{parent_delivery_enabled:true},{release_sha:'d'.repeat(40)}]){
  assert.equal(describeQualifiedReleaseAuthorityGap({qualification:{...q,candidate:{...q.candidate,runtime_scope:{...s,...bad}}},packet:p}),null);
 }
 assert.equal(describeQualifiedReleaseAuthorityGap({qualification:q,packet:{...p,owner_id:shift}}),null);
 assert.equal(describeQualifiedReleaseAuthorityGap({qualification:{...q,ci:{...q.ci,independently_verified:false}},packet:p}),null);
});

 test('existing authenticated controller can explicitly delegate diagnostic benchmark activation without arbitrary inputs',()=>{
 const b={...exactBody,intent:'OWNER_DELEGATE_DIAGNOSTIC_BENCHMARK_ACTIVATION'};
 assert.equal(validOwnerReleaseIntent(request(b)),true);
 assert.equal(validOwnerReleaseIntent(request({...b,owner_id:owner})),false);
 assert.equal(validOwnerReleaseIntent(request({...b,production:true})),false);
 const s=readFileSync(new URL('../api/reality/governed-worker-release-control-plane.js',import.meta.url),'utf8');
 assert.match(s,/await adapters\.deriveBenchmarkActivation\(packet\)/);
 assert.match(s,/await delegateDiagnosticActivation\(session,packet\)/);
 assert.match(s,/AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_UNTIL_WARRANT_COMPLETE/);
 assert.match(s,/OWNER_STANDING_BENCHMARK_DELEGATION/);
 const sql=readFileSync(new URL('../sql/reality-governed-benchmark-activation-delegation-v1.sql',import.meta.url),'utf8');
 assert.match(sql,/auth\.uid\(\)/);
 assert.match(sql,/AND a\.state='APPROVED_ONCE'/);
 assert.match(sql,/interval '60 seconds'/);
 assert.match(sql,/RESTORE_VERIFIED_PREVIOUS_PREVIEW_AFTER_INDEPENDENT_FAILURE_ONLY/);
});


for(const scenario of ['prepared','isolated','isolated-replay','blocked','sign-in','unavailable','existing']) {
test('signed-in Chat automatically prepares only and truthfully presents '+scenario,async()=>{
 const vm=await import('node:vm');
 class Node{
  constructor(){this.children=[];this.style={};this.hidden=false;this.disabled=false;this.events={};this.textContent='';}
  append(...children){for(const n of children){n.remove();this.children.push(n);n.parent=this;}}
  remove(){if(this.parent){this.parent.children=this.parent.children.filter(n=>n!==this);this.parent=null;}}
  contains(n){return this.children.includes(n);}
  setAttribute(){}
  addEventListener(k,f){this.events[k]=f;}
  scrollIntoView(){throw Error('automatic scroll forbidden');}
 }
 const ready=new Node(),thread=new Node();ready.style.display='block';
 const calls=[],counts=[],events={};
 const shift='22222222-2222-4222-8222-222222222222',id='33333333-3333-4333-8333-333333333333',sha='a'.repeat(40),hash='sha256:'+'b'.repeat(64);
 const packet={status:'SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED',request_id:id,shift_id:shift,release_sha:sha,proposal_fingerprint:hash,capability_key:'REQUALIFY_EXISTING_CONTINUITY_SOURCE',scheduled_alias:'reality-worker.vercel.app',release_ref:'fix/qualified',target_environment:'CANONICAL_BENCHMARK_PREVIEW',owner_approval_granted:false,release_changed:false,original_job_completed:false,runtime_scope:{shift_id:shift,release_sha:sha,child_execution_enabled:false,parent_delivery_enabled:false,production_changed:false,diagnostic_only:true,activation_artifact:{artifact_sha256:hash}}};
 if(scenario.startsWith('isolated')){
  Object.assign(packet,{target_environment:'ISOLATED_PREVIEW',execution_authorized:false,
   runtime_scope:{shift_id:shift,release_sha:sha,production_changed:false,authority_lane:'ISOLATED_HISTORICAL_CHECKPOINT',
    runtime_database_project_ref:'a'.repeat(20),archived_evidence_event_id:shift,event_id:id,
    verified_export_sha256:hash,execution_wake_claimed:false,replay_authorized:scenario==='isolated-replay',
    installation_authorized:false}});
 }
 vm.runInNewContext(readFileSync(new URL('../reality-chat-governed-release-v1.js',import.meta.url),'utf8'),{
  location:{pathname:'/chat'},document:{getElementById:k=>k==='privateReady'?ready:k==='privateTranscript'?thread:null,createElement:()=>new Node()},
  window:{addEventListener(k,f){events[k]=f;},dispatchEvent(e){if(e.type==='reality:pending-decisions-readback')counts.push(e.detail.count);}},
  CustomEvent:class{constructor(type,options){this.type=type;this.detail=options?.detail;}},
  MutationObserver:class{constructor(f){this.f=f;}observe(n){n.observe=this.f;}},AbortSignal,
  fetch:async(_url,o)=>{
   calls.push(JSON.parse(o.body));
   if(calls.at(-1).intent==='OWNER_APPROVE_EXACT_RELEASE')
    return {status:200,json:async()=>({status:'ISOLATED_CHECKPOINT_OWNER_APPROVAL_RECORDED_AWAITING_SIGNED_WAKE',
     approval_receipt_sha256:hash,production_changed:false,original_job_completed:false,
     release_switch_attempted:false,dispatch_attempted:false})};
   if(scenario==='unavailable')throw Error('offline');
   const offersPacket=scenario==='prepared'||scenario.startsWith('isolated');
   const status=offersPacket?packet.status:scenario==='blocked'?'GOVERNED_RELEASE_STABLE_ALIAS_MIGRATION_REQUIRED':scenario==='sign-in'?'GOVERNED_RELEASE_CHAT_SIGN_IN_REQUIRED':'GOVERNED_RELEASE_EXISTING_EXACT_APPROVAL_READ';
   return {status:scenario==='sign-in'?401:409,json:async()=>({status,release_preparation:offersPacket?packet:null,production_changed:false,original_job_completed:false,release_switch_attempted:false})};
  }
 });
 await new Promise(r=>setImmediate(r));
 assert.deepEqual(calls,[{intent:'OWNER_PREPARE_EXACT_RELEASE'}]);
 const flat=n=>[n,...n.children.flatMap(flat)];
 const visible=flat(thread);
 const approval=visible.some(n=>n.textContent==='Authorize qualified diagnostic activation until warrant completion'&&!n.hidden&&!n.disabled);
 assert.equal(counts.at(-1),['prepared','isolated'].includes(scenario)?1:scenario==='existing'?0:null);
 assert.equal(approval,scenario==='prepared');
 if(scenario==='prepared')assert.ok(visible.some(n=>n.textContent.includes('I need your standing authorization')));
 else if(scenario==='isolated'){
  const button=visible.find(n=>n.textContent==='Approve one isolated checkpoint review');
  assert.ok(button&&!button.hidden&&!button.disabled);
  assert.ok(visible.some(n=>n.textContent.includes('One review only')));
  await button.events.click();
  await button.events.click();
  assert.deepEqual(calls.slice(1),[{intent:'OWNER_APPROVE_EXACT_RELEASE',request_id:id,proposal_fingerprint:hash}]);
  assert.ok(visible.some(n=>n.textContent==='Reality · One-time approval recorded'));
  assert.ok(visible.some(n=>n.textContent.includes('signed worker has not yet been verified')));
 }else if(scenario==='isolated-replay'){
  assert.ok(visible.some(n=>n.textContent==='Reality · no recovery approval yet'));
  assert.ok(!visible.some(n=>n.textContent==='Approve one isolated checkpoint review'&&!n.hidden));
 }
 else if(scenario==='existing')assert.equal(thread.children.length,0);
 else {
  assert.ok(visible.some(n=>n.textContent==='Reality · no recovery approval yet'));
  assert.ok(visible.some(n=>n.textContent==='Recheck release qualification'&&!n.disabled));
  assert.ok(visible.some(n=>n.textContent.includes(scenario==='sign-in'?'sign in again':scenario==='unavailable'?'Nothing was approved or restarted':'STABLE ALIAS MIGRATION REQUIRED')));
 }
 ready.observe();thread.observe();await new Promise(r=>setImmediate(r));
 assert.equal(calls.length,scenario==='isolated'?2:1,'rerenders never reprepare or approve');
});
}

test('current-worker handoff evidence binds exact signed preparation and never claims history or authority',()=>{
 const fid=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
 const h=c=>'sha256:'+c.repeat(64);
 const time=Date.UTC(2026,11,7,17,30), ref='fix/example', sha='a'.repeat(40), old='b'.repeat(40);
 const host='signed-worker.example.net', source='https://github.com/example/repo/pull/1';
 const original='work:'+'c'.repeat(32);
 const transport={status:'EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED',intent:'PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR',
  request_id:fid(1),proposal_fingerprint:h('a'),owner_id:fid(2),shift_id:fid(3),
  claimed_activation_recovery_receipt_sha256:h('b'),target_commit:sha,target_release_ref:ref,
  target_deployment:'dpl_newdeployment123',original_work_id:original,source_ref:source,
  diagnostic_review_receipt_sha256:h('c'),preparation_only:true,execution_authorized:false,production_changed:false};
 const packet={status:'SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED',request_id:fid(4),proposal_fingerprint:h('d'),
  owner_id:fid(2),shift_id:fid(3),scheduled_alias:host,release_sha:sha,release_ref:ref,
  capability_key:'REQUALIFY_EXISTING_CONTINUITY_SOURCE',owner_approval_granted:false,release_changed:false,original_job_completed:false,
  runtime_scope:{owner_id:fid(2),shift_id:fid(3),scheduled_alias:host,target_environment:'CANONICAL_BENCHMARK_PREVIEW',
   target_deployment_id:transport.target_deployment,original_work_id:original,source_ref:source,
   diagnostic_only:true,diagnostic_test_preparation_v1:true,child_execution_enabled:false,parent_delivery_enabled:false,
   production_changed:false,diagnostic_review_receipt_sha256:h('c'),continuity_root_id:fid(5),
   continuity_revision:2,continuity_head_sha256:h('e'),rollback_previous_deployment_id:'dpl_olddeployment123',
   rollback_previous_release_ref:ref,rollback_previous_release_sha:old}};
 const alias={provider:'VERCEL',independently_observed:true,project_verified:true,preview_only:true,alias:host,
  deployment_id:'dpl_olddeployment123',resolved_release_sha:old,resolved_branch:ref};
 const input={transport,packet,alias,observedAt:time-1000,now:time};
 const proof=buildPresentWorkerObservation(input);
 assert.equal(proof.status,'CURRENT_PREVIOUS_WORKER_INDEPENDENTLY_OBSERVED');
 assert.equal(proof.prepared_request_id,packet.request_id);
 assert.equal(proof.claimed_activation_recovery_receipt_sha256,h('b'));
 assert.equal(proof.observed_deployment_id,'dpl_olddeployment123');
 for(const key of ['historical_activation_outcome_verified','activation_authorized','execution_authorized','replay_authorized','production_changed'])
  assert.equal(proof[key],false);
 for(const rejection of [
  {...input,observedAt:time-31000},
  {...input,alias:{...alias,deployment_id:'dpl_unrelated123'}},
  {...input,alias:{...alias,project_verified:false}},
  {...input,transport:{...transport,claimed_activation_recovery_receipt_sha256:null}},
  {...input,packet:{...packet,shift_id:fid(6)}},
  {...input,packet:{...packet,runtime_scope:{...packet.runtime_scope,original_work_id:'work:'+'f'.repeat(32)}}},
  {...input,packet:{...packet,owner_approval_granted:true}},
 ]) assert.equal(buildPresentWorkerObservation(rejection),null);
});

test('saved-failure release proof needs exact broker CI evidence and stays distinct per original',()=>{
 const hash=x=>'sha256:'+x.repeat(64);
 const uid=n=>'aaaaaaaa-bbbb-4ccc-8ddd-'+String(n).padStart(12,'0');
 const releaseSha='d'.repeat(40),releaseRef='draft/generic-saved-failure';
 const diagnosticCI={id:31,head_sha:releaseSha,head_branch:releaseRef,conclusion:'success'};
 const observation={kind:'GITHUB_CI_SAVED_BUILDER_TRIAGE_ACCEPTANCE',run_id:31,job_id:45,
  artifact_id:52,artifact_sha256:hash('f'),release_sha:releaseSha};
 const first={builder_failure_triage_v1:true,saved_builder_failure_read_only_verified:true,
  builder_failure_incident_id:uid(7),builder_failure_receipt_sha256:hash('a'),builder_failure_authority_sha256:hash('b'),
  owner_id:uid(1),shift_id:uid(2),original_work_id:'work:'+'c'.repeat(32),source_ref:'https://github.com/example/ops/pull/17',
  continuity_head_sha256:hash('e'),continuity_revision:3};
 const second={...first,shift_id:uid(3),builder_failure_incident_id:uid(8),builder_failure_receipt_sha256:hash('c'),
  original_work_id:'work:'+'d'.repeat(32),source_ref:'https://github.com/example/ops/issues/920'};
 const q=(direction,overrides={})=>qualifySavedBuilderTriageProof({
  direction,releaseSha,releaseRef,diagnosticCI,observation,...overrides});
 const a=q(first),b=q(second);
 assert.match(a.builder_failure_triage_proof_sha256,/^sha256:[a-f0-9]{64}$/);
 assert.notEqual(a.builder_failure_triage_proof_sha256,b.builder_failure_triage_proof_sha256);
 assert.equal(b.builder_failure_receipt_sha256,second.builder_failure_receipt_sha256);
 assert.equal(q(first,{observation:null}),null);
 assert.equal(q(first,{observation:{...observation,run_id:12}}),null);
 assert.equal(q(first,{observation:{...observation,release_sha:'a'.repeat(40)}}),null);
 assert.equal(q(first,{observation:{...observation,artifact_sha256:'ready'}}),null);
 assert.equal(q(first,{diagnosticCI:{...diagnosticCI,conclusion:'failure'}}),null);
 assert.equal(q({...first,saved_builder_failure_read_only_verified:false}),null);
 assert.equal(q({...first,diagnostic_test_preparation_v1:true}),null);
});

test('pinned diagnostic release preparation only accepts the exact authenticated historical review',()=>{
 const event='aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa',digest='sha256:'+'a'.repeat(64);
 const scope={diagnostic_only:true,diagnostic_review_continuation_v1:true,
  pinned_builder_triage_event_id:event,pinned_builder_investigation_receipt_sha256:digest,diagnostic_evidence_sha256:digest};
 const transport={pinned_builder_triage_event_id:event,pinned_builder_investigation_receipt_sha256:digest,
  investigation_receipt_sha256:digest};
 assert.equal(matchesPinnedDiagnosticReviewPreparation(transport,scope),true);
 assert.equal(matchesPinnedDiagnosticReviewPreparation({},{}),true);
 for(const invalid of [{pinned_builder_triage_event_id:null},{investigation_receipt_sha256:'sha256:'+'b'.repeat(64)},
  {pinned_builder_investigation_receipt_sha256:null}])
  assert.equal(matchesPinnedDiagnosticReviewPreparation({...transport,...invalid},scope),false);
 for(const invalid of [{diagnostic_test_preparation_v1:true},{builder_failure_triage_v1:true},
  {diagnostic_review_continuation_v1:false},{diagnostic_only:false}])
  assert.equal(matchesPinnedDiagnosticReviewPreparation(transport,{...scope,...invalid}),false);
 assert.equal(matchesPinnedDiagnosticReviewPreparation({},scope),false);
 assert.equal(matchesPinnedDiagnosticReviewPreparation(transport,{}),false);
});

test('owner test delegation and revocation are distinct explicit same-origin Chat actions',()=>{
 const intent='OWNER_DELEGATE_ISOLATED_MAINTENANCE_TESTS',revocation='OWNER_REVOKE_ISOLATED_MAINTENANCE_TESTS';
 const headers={host:'reality.example',origin:'https://reality.example','content-type':'application/json','sec-fetch-site':'same-origin'};
 const req=body=>({method:'POST',headers,query:{},body});
 const body={intent,request_id:'11111111-1111-4111-8111-111111111111',proposal_fingerprint:'sha256:'+'e'.repeat(64)};
 assert.equal(validOwnerReleaseIntent(req(body)),true);
 assert.equal(validOwnerReleaseIntent(req({intent})),false);
 assert.equal(validOwnerReleaseIntent(req({...body,max_test_admissions:999})),false);
 assert.equal(validOwnerReleaseIntent({...req(body),headers:{...headers,origin:'https://foreign.example'}}),false);
 assert.equal(validOwnerReleaseIntent(req({intent:revocation})),true);
 assert.equal(validOwnerReleaseIntent(req({intent:revocation,owner_id:'other'})),false);
 assert.equal(validBenchmarkReleaseTransport(req(body),{VERCEL_ENV:'preview'}),false);
 const native=readFileSync(new URL('../sql/reality-governed-benchmark-activation-delegation-v1.sql',import.meta.url),'utf8');
 assert.match(native,/max_test_admissions',4/);
 assert.match(native,/LEAST\(w\.planned_end_at,now_at\+interval '4 hours'\)/);
 assert.match(native,/EXACT_ISOLATED_MAINTENANCE_TESTS_ONLY/);
});

test('the signed corrective stage transport is not an owner or activation channel',()=>{
 const base={VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW'};
 const env={...base,REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'};
 const body={intent:'PREPARE_EXACT_PRIVATE_CORRECTIVE_RETEST',request_id:'aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa',
  proposal_fingerprint:'sha256:'+'b'.repeat(64),issued_at:Math.floor(Date.now()/1000),signature:'c'.repeat(64)};
 assert.equal(validBenchmarkReleaseTransport({body,query:{}},env),true);
 assert.equal(validBenchmarkReleaseTransport({body,query:{}},{...base,REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'REQUALIFY_EXISTING_CONTINUITY_SOURCE'}),false);
 for(const changed of [{...body,attempt_id:body.request_id},{...body,intent:'SWITCH_EXACT_APPROVED_RELEASE'},
  {...body,signature:''},{...body,issued_at:body.issued_at-121}]){
  assert.equal(validBenchmarkReleaseTransport({body:changed,query:{}},env),false);
 }
});


test('independent evidence reads do not depend on wording and cannot leave the verified owner scope',async()=>{
 const project='hvkfreoagbrphwghjajw';
 const url='https://'+project+'.supabase.co';
 const user_id='11111111-2222-4333-8444-555555555555';
 let calls=0;
 const scope={message:'¿Por qué quedó así?',includeEvidence:true,
  session:{user_id,config:{url}},db:{project,url,secretKey:'fixture',strictSecrets:true},
  env:{VERCEL_ENV:'preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project},
  fetchImpl:async(target,request)=>{
   calls++;
   assert.equal(target,url+'/rest/v1/rpc/reality_read_owner_governed_wakes_v1');
   assert.deepEqual(JSON.parse(request.body),{p_owner_id:user_id});
   return Response.json({status:'OWNER_GOVERNED_WAKE_READBACK',read_only:true,
    production_changed:false,execution_authorized_by_read:true,wakes:[],watchdog:{}});
  }};
 assert.deepEqual(await readVerifiedIndependentWorkerForChat(scope),[]);
 assert.deepEqual(await readVerifiedIndependentWorkerForChat({...scope,message:'Why did the worker stop?'}),[]);
 assert.equal(calls,2,'Both phrasings read the same scope and reject a receipt claiming execution authority');
 for(const denied of [
  {...scope,includeEvidence:false,message:'Why did the worker stop?'},
  {...scope,env:{...scope.env,VERCEL_ENV:'production'}},
  {...scope,session:{...scope.session,user_id:null}},
  {...scope,session:{...scope.session,config:{url:'https://different.supabase.co'}}},
 ])assert.deepEqual(await readVerifiedIndependentWorkerForChat(denied),[]);
 assert.equal(calls,2,'Ineligible reads never reached the provider');
});

test('evidence-only employee inquiry controller rejects preparation and switch before any outbound request',async t=>{
 t.mock.method(globalThis,'fetch',async()=>{throw Error('unexpected provider call');});
 const env={VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_OPERATOR_TOKEN:'c'.repeat(64),
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'EMPLOYEE_INQUIRY_EVIDENCE_ONLY'};
 const prev=Object.fromEntries(Object.keys(env).map(key=>[key,process.env[key]]));
 Object.assign(process.env,env);
 try{
  for(const intent of ['PREPARE_EXACT_RELEASE','SWITCH_EXACT_APPROVED_RELEASE']){
   const response=res();
   await handler({method:'POST',headers:{authorization:'Bearer '+env.REALITY_RELEASE_CONTROL_OPERATOR_TOKEN},
    query:{},body:{intent}},response);
   assert.equal(response.out.statusCode,409);
   assert.equal(response.out.body.status,'EXACT_EMPLOYEE_INQUIRY_RELEASE_INSPECT_ONLY');
   assert.equal(response.out.body.dispatch_attempted,false);
   assert.equal(response.out.body.release_switch_attempted,false);
  }
  assert.equal(fetch.mock.callCount(),0);
 }finally{
  for(const [key,value] of Object.entries(prev))if(value===undefined)delete process.env[key];else process.env[key]=value;
 }
});
