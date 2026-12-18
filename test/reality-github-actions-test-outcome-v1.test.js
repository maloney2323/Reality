import test from 'node:test';
import assert from 'node:assert/strict';
import {bindGitHubActionsTestOutcome} from '../src/reality-github-actions-test-outcome-v1.js';
import {bindLedgerIndependentExternalOutcomeReadback} from '../src/reality-independent-external-outcome-readback-v1.js';

const head='a'.repeat(40);
const source_ref='provider:github-actions:maloney2323/Reality:12:2:45:'+head;
const now=()=>Date.parse('2026-12-17T18:00:00Z');
const run='https://api.github.com/repos/maloney2323/Reality/actions/runs/12';
const job={id:45,run_id:12,run_url:run,head_sha:head,status:'completed',conclusion:'success',
 started_at:'2026-12-17T17:40:00Z',completed_at:'2026-12-17T17:50:00Z'};
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const hash=x=>'sha256:'+x.repeat(64);
const notice={owner_id:id(1),target_observation_id:id(2),target_receipt_sha256:hash('1')};
const scope={...notice,source_ref,source_system:'github-actions',source_grant_id:id(3),target_claim_sha256:hash('2')};
function reader(jobs=[job],opts={}){
 const calls=[];
 const f=bindGitHubActionsTestOutcome({sourceRef:source_ref,expectedConclusion:'success',accessToken:'fake-local-only',
  fetchImpl:async(url,req)=>{calls.push([url,req.method,req.redirect]);return Response.json({jobs},{status:opts.http||200});},
  json:r=>r.json(),now,...opts.config});
 return {f,calls};
}
test('one GET reads the exact run attempt and distinguishes success from failure',async()=>{
 for(const [conclusion,check] of [['success','MATCH'],['failure','CONTRADICTS']]){
  const {f,calls}=reader([{...job,conclusion}]);
  const proof=await f(scope);
  assert.deepEqual(calls,[[run+'/attempts/2/jobs?per_page=100','GET','error']]);
  assert.equal(proof.outcome_check,check);
  assert.equal(proof.actual_event_at,'2026-12-17T17:50:00.000Z');
  assert.equal(proof.verified_at,'2026-12-17T18:00:00.000Z');
  assert.match(proof.source_receipt_sha256,/^sha256:[0-9a-f]{64}$/);
  assert.equal(proof.execution_authorized,false);
 }
});
test('unapproved source refs never reach the service',async()=>{
 assert.equal(reader([job],{config:{sourceRef:source_ref.replace('maloney2323/Reality','other/Repo')}}).f,null);
 assert.equal(reader([job],{config:{sourceRef:source_ref+'?alternative'}}).f,null);
 const {f,calls}=reader();
 assert.equal(await f({...scope,source_ref:source_ref.replace(':12:',':99:')}),null);
 assert.deepEqual(calls,[]);
});
test('unknown, stale, cancelled and foreign outcomes are not treated as contradictions or completion',async()=>{
 for(const patch of [
  {id:999},{run_id:999},{head_sha:'e'.repeat(40)},{run_attempt:1},
  {run_url:run.replace('Reality','Foreign')},{status:'unknown'},
  {completed_at:'2026-12-18T18:00:00Z'},{started_at:'2026-12-17T17:55:00Z'}
 ])assert.equal(await reader([{...job,...patch}]).f(scope),null);
 for(const [jobs,reason] of [
  [[{...job,status:'in_progress'}],'SOURCE_PENDING'],
  [[{...job,conclusion:'cancelled'}],'SOURCE_INCONCLUSIVE'],
  [[{...job,conclusion:'skipped'}],'SOURCE_INCONCLUSIVE'],
  [[job,job],'SOURCE_RECORD_AMBIGUOUS']
 ]){
  const assessment=await reader(jobs).f(scope);
  assert.equal(assessment.reason,reason);
  assert.equal(assessment.outcome_check,undefined);
  assert.equal(assessment.source_receipt_sha256,undefined);
  assert.equal(assessment.execution_authorized,false);
 }
 assert.equal(await reader([job],{http:403}).f(scope),null);
});
test('proof enters the existing independent Ledger writer only while its exact allowance is current',async()=>{
 const {f,calls}=reader();let writes=0;let current=true,terminal=null,superseded=false;
 const fence={read_only:true,execution_authorized:false};
 const row=value=>({rows:[{value}]});
 const ledger={async query(sql,args){
  assert.deepEqual(args.slice(0,2),[notice.owner_id,notice.target_observation_id]);
  if(sql.includes('read_external_outcome_verification_target'))return row({...notice,...fence,
   status:'EXACT_EXTERNAL_VERIFICATION_TARGET_CURRENT',target_claim_sha256:scope.target_claim_sha256,
   target_source_system:'google-calendar',target_source_ref:'provider:google-calendar:exact-test',
   target_known_at:'2026-12-17T17:00:00Z'});
  if(sql.includes('read_exact_external_outcome_allowance'))return row(current?{...scope,...fence,
   status:'CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE',source_read_authorized:true,
   expires_at:'2026-12-17T18:15:00Z'}:null);
  if(sql.includes('read_external_outcome_verifier_replay')&&superseded)return row({...scope,...fence,
   status:'EXTERNAL_OUTCOME_VERDICT_SUPERSEDED'});
  if(sql.includes('read_external_outcome_verifier_replay'))return row(terminal?{...scope,...fence,...terminal,
   status:'EXTERNAL_OUTCOME_PREVIOUSLY_VERIFIED'}:{...scope,...fence,status:'EXTERNAL_OUTCOME_NO_RECORDED_VERIFICATION'});
  assert.match(sql,/record_external_outcome_under_allowance/);
  assert.equal(JSON.parse(args[2]).source_ref,source_ref);
  assert.equal(JSON.parse(args[2]).actual_event_at,'2026-12-17T17:50:00.000Z');
  assert.equal(JSON.parse(args[3]).source_grant_id,scope.source_grant_id);
  writes++;
  if(!current)return row(null);
  terminal={verification_id:id(4),receipt_sha256:hash('3')};
  return row({...JSON.parse(args[2]),...terminal,schema:'reality-independent-external-outcome-readback-v1',
   standing:'CURRENT_VERIFIED',disposition:'CONFIRMED'});
 }};
 const invoke=bindLedgerIndependentExternalOutcomeReadback({ledger,sourceReaders:new Map([['github-actions',async exact=>{
  const result=await f(exact);
  if(calls.length===1)current=false;
  return result;
 }]]),now});
 assert.equal((await invoke(notice)).status,'EXTERNAL_OUTCOME_READ_BASIS_CHANGED');
 current=true;
 assert.equal((await invoke(notice)).status,'EXTERNAL_OUTCOME_VERIFICATION_RECORDED');
 assert.equal((await invoke(notice)).recovered,true);
 assert.equal(calls.length,2);
 superseded=true;
 assert.deepEqual(await invoke(notice),{status:'EXTERNAL_OUTCOME_VERDICT_SUPERSEDED',execution_authorized:false});
 assert.equal(calls.length,2);
 assert.equal(writes,2);
});

test('isolate queue host refuses alternate GitHub URLs and uses only the prebound source',async()=>{
 const {configureIsolatedIndependentOutcomeVerifier,EXTERNAL_OUTCOME_TOPIC}=await import('../src/reality-isolated-external-outcome-verifier-host-v1.js');
 const project='txqgqqievsttobujcsli',url='https://'+project+'.supabase.co';
 const config={owner:scope.owner_id,target:scope.target_observation_id,receipt:scope.target_receipt_sha256,
  allowance:scope.source_grant_id,source_system:'github-actions',source_ref,access_token:'local-only',
  github_expected_conclusion:'success',attestation:'a'.repeat(64),expires_at:'2026-12-17T18:15:00Z'};
 const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
  VERCEL_DEPLOYMENT_ID:'fixture',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
  REALITY_PERSONAL_CHAT_SUPABASE_URL:url,REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_test',
  REALITY_CHAT_RECEIPT_HMAC_KEY:'workspace-test-only'};
 const fence={read_only:true,execution_authorized:false};const hits=[];
 let providerJob={...job,conclusion:'cancelled'};
 const options=(data)=>({env:{...env,REALITY_ISOLATE_INDEPENDENT_OUTCOME_VERIFIER:JSON.stringify(data)},now,
  makeQueue:async()=>({handleNodeCallback:fn=>fn}),readDatabase:()=>({strictSecrets:true,project,url,secretKey:'synthetic'}),
  fetchImpl:async(request,opts)=>{
   hits.push([request,opts.method]);
   if(request===run+'/attempts/2/jobs?per_page=100')return Response.json({jobs:[providerJob]});
   assert.equal(request,url+'/rest/v1/rpc/reality_isolate_external_outcome_verifier_v1');
   const rpc=JSON.parse(opts.body);
   assert.equal(rpc.p_receipt,notice.target_receipt_sha256);
   if(rpc.p_phase==='target')return Response.json({...notice,...fence,status:'EXACT_EXTERNAL_VERIFICATION_TARGET_CURRENT',
    target_claim_sha256:scope.target_claim_sha256,target_source_system:'google-calendar',
    target_source_ref:'provider:google-calendar:test-event',target_known_at:'2026-12-17T17:00:00Z'});
   if(rpc.p_phase==='allowance')return Response.json({...scope,...fence,source_read_authorized:true,
    status:'CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE',expires_at:config.expires_at});
   if(rpc.p_phase==='replay')return Response.json({...scope,...fence,status:'EXTERNAL_OUTCOME_NO_RECORDED_VERIFICATION'});
   assert.equal(rpc.p_phase,'record');
   return Response.json({...rpc.p_payload.proof,verification_id:id(4),receipt_sha256:hash('3'),
    schema:'reality-independent-external-outcome-readback-v1',standing:'CURRENT_VERIFIED',disposition:'CONFIRMED'});
  }});
 await assert.rejects(configureIsolatedIndependentOutcomeVerifier(options({...config,proof_url:'https://example.invalid/'})),
  /ISOLATED_EXTERNAL_OUTCOME_VERIFIER_NOT_CONFIGURED/);
 const {callback}=await configureIsolatedIndependentOutcomeVerifier(options(config));
 assert.equal((await callback({...notice,target_receipt_sha256:hash('9')},{topicName:EXTERNAL_OUTCOME_TOPIC})).status,
  'EXTERNAL_OUTCOME_NOTICE_NOT_ADMITTED');
 assert.deepEqual(hits,[]);
 assert.deepEqual(await callback(notice,{topicName:EXTERNAL_OUTCOME_TOPIC}),{
  status:'EXTERNAL_OUTCOME_NOT_ESTABLISHED',reason:'SOURCE_INCONCLUSIVE',execution_authorized:false});
 assert.equal(hits.filter(([,method])=>method==='GET').length,1);
 assert.equal(hits.length,6); // target, allowance, replay, read, and two read-only scope rechecks
 hits.length=0;
 providerJob=job;
 const receipt=await callback(notice,{topicName:EXTERNAL_OUTCOME_TOPIC});
 assert.equal(receipt.status,'EXTERNAL_OUTCOME_VERIFICATION_RECORDED');
 assert.equal(receipt.execution_authorized,false);
 assert.deepEqual(hits.map(([,method])=>method),['POST','POST','POST','GET','POST']);
});


test('unresolved assessments can describe the gap but never write a verdict, and changed grants suppress details',async()=>{
 const row=value=>({rows:[{value}]});const fence={read_only:true,execution_authorized:false};
 let valid=true,everWrite=false,targetChanged=false, assessmentOverride={};
 const ledger={async query(sql){
  if(sql.includes('read_external_outcome_verification_target'))return row({...notice,...fence,
   status:'EXACT_EXTERNAL_VERIFICATION_TARGET_CURRENT',target_claim_sha256:scope.target_claim_sha256,
   target_source_system:'google-calendar',target_source_ref:'provider:google-calendar:'+ (targetChanged?'new':'old'),
   target_known_at:'2026-12-17T17:00:00Z'});
  if(sql.includes('read_exact_external_outcome_allowance'))return row(valid?{...scope,...fence,
   status:'CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE',source_read_authorized:true,
   expires_at:'2026-12-17T18:15:00Z'}:null);
  if(sql.includes('read_external_outcome_verifier_replay'))return row({...scope,...fence,
   status:'EXTERNAL_OUTCOME_NO_RECORDED_VERIFICATION'});
  everWrite=true; throw new Error('Assessment must not be persisted as verified truth');
 }};
 const {f}=reader([{...job,status:'in_progress'}]);
 let afterRead=()=>{};
 const invoke=bindLedgerIndependentExternalOutcomeReadback({ledger,sourceReaders:new Map([['github-actions',async exact=>{
  const result=await f(exact);afterRead();return {...result,...assessmentOverride};
 }]]),now});
 assert.deepEqual(await invoke(notice),{status:'EXTERNAL_OUTCOME_NOT_ESTABLISHED',
  execution_authorized:false,reason:'SOURCE_PENDING'});
 assessmentOverride={target_claim_sha256:hash('f')};
 assert.deepEqual(await invoke(notice),{status:'EXTERNAL_OUTCOME_NOT_ESTABLISHED',execution_authorized:false});
 assessmentOverride={};
 afterRead=()=>{valid=false;};
 assert.deepEqual(await invoke(notice),{status:'EXTERNAL_OUTCOME_READ_BASIS_CHANGED',execution_authorized:false});
 valid=true;
 afterRead=()=>{targetChanged=true;};
 assert.deepEqual(await invoke(notice),{status:'EXTERNAL_OUTCOME_READ_BASIS_CHANGED',execution_authorized:false});
 assert.equal(everWrite,false);
});


test('independent verifier publishes a persisted correction wake and recovers lost queue acknowledgment without rechecking',async()=>{
 const {configureIsolatedIndependentOutcomeVerifier,EXTERNAL_OUTCOME_TOPIC}=await import('../src/reality-isolated-external-outcome-verifier-host-v1.js');
 const project='txqgqqievsttobujcsli',url='https://'+project+'.supabase.co';
 const config={owner:scope.owner_id,target:scope.target_observation_id,receipt:scope.target_receipt_sha256,
  allowance:scope.source_grant_id,source_system:'github-actions',source_ref,access_token:'local-only',
  github_expected_conclusion:'success',publish_correction_wakes:true,attestation:'a'.repeat(64),expires_at:'2026-12-17T18:15:00Z'};
 const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
  VERCEL_DEPLOYMENT_ID:'fixture',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
  REALITY_PERSONAL_CHAT_SUPABASE_URL:url,REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_test',
  REALITY_CHAT_RECEIPT_HMAC_KEY:'workspace-test-only',REALITY_ISOLATE_INDEPENDENT_OUTCOME_VERIFIER:JSON.stringify(config)};
 const correction={verification_id:id(4),receipt_sha256:hash('3')};
 const wake={event_id:id(8),owner_id:scope.owner_id,kind:'VERIFIED_VERDICT_CORRECTION',
  source_ref:'provider:reality-release:fixture',evidence_receipt_sha256:correction.receipt_sha256,affected_event_id:id(9)};
 let recorded=false,reads=0,acked=false,loseAck=true;const sends=[];
 const fetchImpl=async(req,opts)=>{
  if(req===run+'/attempts/2/jobs?per_page=100'){reads++;return Response.json({jobs:[job]});}
  const {p_phase,p_payload}=JSON.parse(opts.body);
  const fence={read_only:true,execution_authorized:false};
  if(p_phase==='target')return Response.json({...notice,...fence,status:'EXACT_EXTERNAL_VERIFICATION_TARGET_CURRENT',
   target_claim_sha256:scope.target_claim_sha256,target_source_system:'google-calendar',
   target_source_ref:'provider:google-calendar:fixture-event',target_known_at:'2026-12-17T17:00:00Z'});
  if(p_phase==='allowance')return Response.json({...scope,...fence,source_read_authorized:true,
   status:'CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE',expires_at:config.expires_at});
  if(p_phase==='replay')return Response.json({...scope,...fence,...(recorded?correction:{}),
   status:recorded?'EXTERNAL_OUTCOME_PREVIOUSLY_VERIFIED':'EXTERNAL_OUTCOME_NO_RECORDED_VERIFICATION'});
  if(p_phase==='record'){
   recorded=true;return Response.json({...p_payload.proof,...correction,
    schema:'reality-independent-external-outcome-readback-v1',standing:'CURRENT_VERIFIED',disposition:'CONFIRMED'});
  }
  assert.equal(p_payload.receipt_sha256,correction.receipt_sha256);
  if(p_phase==='dispatch')return Response.json({status:'CORRECTION_WAKES_READY',execution_authorized:false,
   receipt_sha256:correction.receipt_sha256,wakes:acked?[]:[wake]});
  assert.equal(p_phase,'ack');assert.equal(p_payload.wake_id,wake.event_id);
  if(loseAck){loseAck=false;throw Error('ack transport interrupted');}
  acked=true;
  return Response.json({status:'CORRECTION_WAKE_PUBLISHED'});
 };
 const {callback}=await configureIsolatedIndependentOutcomeVerifier({env,now,
  makeQueue:async()=>({handleNodeCallback:fn=>fn,send:async(topic,msg,options)=>{
   assert.equal(topic,'reality-universe-external-evidence-v1');assert.deepEqual(msg,wake);
   sends.push(options.idempotencyKey);return {messageId:'fixture-delivery'};
  }}),readDatabase:()=>({strictSecrets:true,project,url,secretKey:'synthetic'}),fetchImpl});
 await assert.rejects(callback(notice,{topicName:EXTERNAL_OUTCOME_TOPIC}),/ack transport interrupted/);
 assert.equal((await callback(notice,{topicName:EXTERNAL_OUTCOME_TOPIC})).recovered,true);
 assert.equal((await callback(notice,{topicName:EXTERNAL_OUTCOME_TOPIC})).recovered,true);
 assert.deepEqual(sends,['verified-correction:'+wake.event_id,'verified-correction:'+wake.event_id]);
 assert.equal(reads,1);
});
