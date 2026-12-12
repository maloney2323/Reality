// Direct trusted Vercel Sandbox adapter for Reality's EXISTING foundational
// model -> sandbox -> independent provider readback contract.
// This replaces the need for a second GitHub worker dispatch credential.
// No generated source is ever evaluated in the Vercel Function process.
import {createHash} from 'node:crypto';
import {shiftRpc} from './reality-governed-shift-boundary-v1.js';
import {validateFoundationalCandidate} from './reality-foundational-build-loop-v1.0.js';
export const VERCEL_SANDBOX_UPGRADE_ADAPTER_VERSION='reality-vercel-isolated-upgrade-v1';
const hash=x=>createHash('sha256').update(x).digest('hex');
const canonical=x=>x===null||typeof x!=='object'?x:Array.isArray(x)?x.map(canonical):
 Object.fromEntries(Object.keys(x).sort().map(k=>[k,canonical(x[k])]));
const digest=x=>hash(JSON.stringify(canonical(x)));
const die=why=>{throw Error(why)};
const asString=x=>typeof x==='string'?x:'';
const counts=output=>{
 const found=key=>{const m=[...String(output).matchAll(
  new RegExp('^# '+key+' (\\d+)$','gm'))].at(-1);return m?Number(m[1]):0};
 return {tests:found('tests'),pass:found('pass'),fail:found('fail')};
};
// Provider-command output is untrusted diagnostic DATA. Preserve independent
// failing assertions, their expected/actual values and stack before any tail.
export function extractSandboxFailureEvidence(frozenOutput,modelOutput,max=8000){
 const sections=[];
 for(const [kind,raw] of [['FROZEN',frozenOutput],['MODEL_CANDIDATE',modelOutput]]){
  const lines=String(raw||'').split(/\r?\n/);
  const failing=[];
  for(let i=0;i<lines.length;i++){
   if(!/^not ok\s+\d+\s+-\s+/.test(lines[i].trim()))continue;
   const group=[lines[i]];
   let count=0;
   for(let j=i+1;j<lines.length&&count<45;j++){
    if(/^\s*(?:ok|not ok)\s+\d+\s+-\s+/.test(lines[j]))break;
    if(/^\s*# (?:Subtest:|tests |pass |fail |duration_ms )/.test(lines[j]))break;
    group.push(lines[j]);count++;
    if(/^\s*\.\.\.\s*$/.test(lines[j]))break;
   }
   failing.push(group.join('\n'));
   if(failing.length===8)break;
  }
  const counts=lines.filter(x=>/^# (?:tests|pass|fail) \d+/.test(x)).slice(-3);
  const reason=failing.length?failing.join('\n'):
   lines.filter(x=>/SyntaxError|ReferenceError|ERR_ASSERTION|ERR_MODULE_NOT_FOUND|Error:/i.test(x)).slice(0,14).join('\n');
  sections.push('['+kind+' independent sandbox diagnostics]\n'+
   (reason||'No per-test failure block in returned command output')+
   '\n'+counts.join('\n'));
 }
 const all=sections.join('\n');
 // Preserve early failing tests instead of truncating the first assertion.
 return all.slice(0,Math.max(500,Math.min(12000,max)));
}
const GITHUB='https://github.com/maloney2323/Reality';
const BASE='/vercel/Reality';
const secureManifest=({raw,ticket})=>{
 if(hash(raw)!==ticket.frozen_regression_sha256)
  die('FOUNDATION_SANDBOX_FROZEN_SUITE_CHANGED');
 let manifest;try{manifest=JSON.parse(raw)}catch{die('FOUNDATION_SANDBOX_MANIFEST_INVALID')}
 if(manifest?.manifest_ref!==ticket.frozen_regression_manifest_ref||
  !Array.isArray(manifest.tests)||manifest.tests.length<1||
  manifest.tests.length>25||new Set(manifest.tests).size!==manifest.tests.length||
  !manifest.tests.includes('test/reality-governed-self-improvement-spine-v1.0.test.js')||
  manifest.tests.some(p=>typeof p!=='string'||
   !/^test\/[A-Za-z0-9._\/-]+\.test\.js$/.test(p)||
   p.split('/').includes('..')||p.split('/').includes('.')))
  die('FOUNDATION_SANDBOX_FROZEN_TESTS_INVALID');
 return manifest;
};
// SDK is injected for hermetic contract tests; production supplies the
// published @vercel/sandbox Sandbox client through the existing Vercel OIDC.
// The VM is created with no environment secrets and network is shut off before
// model files are uploaded, tests imported, or any model source runs.
export function createIsolatedVercelSandbox({SandboxClient,timeout=180000,
 providerAuth=null}={}){
 if(!SandboxClient||typeof SandboxClient.create!=='function')
  die('FOUNDATION_VERCEL_SANDBOX_CLIENT_REQUIRED');
 if(providerAuth!==null&&(
   typeof providerAuth.token!=='string'||providerAuth.token.length<25||
   !/^[A-Za-z0-9_-]{10,160}$/.test(providerAuth.teamId||'')||
   !/^prj_[A-Za-z0-9]{10,64}$/.test(providerAuth.projectId||'')))
  die('FOUNDATION_EXTERNAL_SANDBOX_AUTH_INVALID');
 if(!Number.isInteger(timeout)||timeout<60000||timeout>300000)
  die('FOUNDATION_VERCEL_SANDBOX_TIMEOUT_INVALID');
 const pending=new Map();
 const isolatedSandbox=async({ticket,candidate,attempt,frozen_suite_ref,
  network_permitted,secrets_permitted})=>{
  if(ticket?.environment!=='ISOLATED_PREVIEW'||network_permitted!==false||
     secrets_permitted!==false||frozen_suite_ref!==ticket?.frozen_regression_manifest_ref||
     !Number.isInteger(attempt)||attempt<1||attempt>ticket.max_attempts||
     !/^[a-f0-9]{40}$/.test(ticket.repository_base_sha))
   die('FOUNDATION_VERCEL_SANDBOX_SCOPE_NOT_AUTHORIZED');
  const valid=validateFoundationalCandidate(ticket,candidate);
  if(valid.artifact_sha256!==candidate.artifact_sha256)
   die('FOUNDATION_VERCEL_SANDBOX_MODEL_BYTES_CHANGED');
  let sandbox;
  try{
   sandbox=await SandboxClient.create({
    persistent:false,timeout,resources:{vcpus:1},
    ...(providerAuth?{token:providerAuth.token,
     teamId:providerAuth.teamId,projectId:providerAuth.projectId}:{}),
    networkPolicy:'allow-all',
    source:{type:'git',url:GITHUB,depth:1,revision:ticket.repository_base_sha},
   });
   // This is a built-in Vercel microVM. It may fetch only the pinned,
   // publicly available BASE source during provisioning, before model code
   // is uploaded. No API keys, model prompts or owner data enter the VM.
   await sandbox.update({networkPolicy:'deny-all'});
   const sha=await sandbox.runCommand({cmd:'git',args:['rev-parse','HEAD'],cwd:BASE});
   if(sha.exitCode!==0||(await sha.stdout()).trim()!==ticket.repository_base_sha)
    die('FOUNDATION_SANDBOX_REPOSITORY_SHA_MISMATCH');
   const env=await sandbox.runCommand({cmd:'node',cwd:BASE,args:['-e',
    'const keys=Object.keys(process.env).filter(k=>/OPENAI|SUPABASE|GITHUB_TOKEN|VERCEL_OIDC_TOKEN|VERCEL_TOKEN|SECRET_KEY/.test(k));if(keys.length){process.exit(45)}']});
   if(env.exitCode!==0)die('FOUNDATION_SANDBOX_ENVIRONMENT_CREDENTIAL_PRESENT');
   // Preserve original-job frozen acceptance directly when the owner-sourced
   // contract is a hash-pinned test rather than a separate manifest. Run the
   // foundational governance regression alongside it in the same sealed VM.
   let frozenTests;
   if(ticket.frozen_regression_contract_kind==='PINNED_SINGLE_TEST'){
    const path=ticket.frozen_test_path;
    if(typeof path!=='string'||
      !/^test\/reality-frozen-regressions\/[A-Za-z0-9._-]+\.test\.js$/.test(path))
     die('FOUNDATION_SANDBOX_SOURCE_BACKED_FROZEN_PATH_INVALID');
    const bytes=await sandbox.readFileToBuffer({path:BASE+'/'+path});
    if(!bytes||hash(bytes)!==ticket.frozen_regression_sha256)
     die('FOUNDATION_SANDBOX_SOURCE_BACKED_FROZEN_BYTES_CHANGED');
    frozenTests=[path,'test/reality-governed-self-improvement-spine-v1.0.test.js'];
   }else{
    const mf=await sandbox.readFileToBuffer({path:BASE+'/test/reality-frozen-regressions/'+
     ticket.frozen_regression_manifest_ref+'.json'});
    if(!mf)die('FOUNDATION_SANDBOX_FROZEN_MANIFEST_MISSING');
    const manifest=secureManifest({raw:mf.toString('utf8'),ticket});
    frozenTests=manifest.tests;
   }
   const written=candidate.files.filter(f=>!f.path.startsWith('docs/'));
   if(written.length<2)die('FOUNDATION_SANDBOX_SOURCE_AND_TEST_REQUIRED');
   // Check BEFORE writing; models cannot override base, policy, or fixtures.
   const check=await sandbox.runCommand({cmd:'node',cwd:BASE,
    args:['-e',
     'const fs=require("node:fs");const p=require("node:path");const xs=JSON.parse(process.argv[1]);if(xs.some(x=>fs.existsSync(p.join(process.cwd(),x))))process.exit(39)',
     JSON.stringify(written.map(f=>f.path))]});
   if(check.exitCode!==0)die('FOUNDATION_SANDBOX_BASE_FILE_OVERWRITE_DENIED');
   await sandbox.writeFiles(written.map(f=>({
    path:BASE+'/'+f.path,content:Buffer.from(f.content,'utf8'),
   })));
   const tests=candidate.files.filter(f=>f.path.startsWith('test/')).map(f=>f.path);
   const run=async paths=>{
    const cmd=await sandbox.runCommand({cmd:'node',cwd:BASE,
     args:['--test','--test-reporter=tap',...paths]});
    const output=(asString(await cmd.stdout())+'\n'+asString(await cmd.stderr())).slice(-12000);
    return {cmd,output,counts:counts(output)};
   };
   const frozen=await run(frozenTests);
   const model=await run(tests);
   const session=sandbox.currentSession?.();
   const sessionId=session?.sessionId||session?.id;
   // @vercel/sandbox v3 returns CommandFinished.cmdId (not .id).
   // Do not synthesize IDs from model output or fabricate provider receipts.
   const frozenId=frozen.cmd?.cmdId,modelId=model.cmd?.cmdId;
   if(typeof sessionId!=='string'||!sessionId.startsWith('sbx_')||
      typeof frozenId!=='string'||!frozenId.startsWith('cmd_')||
      typeof modelId!=='string'||!modelId.startsWith('cmd_')||
      frozenId===modelId)
    die('FOUNDATION_SANDBOX_PROVIDER_COMMAND_ID_REQUIRED');
   const report={
    ticket_hash:ticket.ticket_hash,artifact_sha256:candidate.artifact_sha256,
    environment:'ISOLATED_NO_SECRET_CONTAINER',
    network_disabled:true,secrets_mounted:false,production_write_permitted:false,
    frozen_suite_sha256:ticket.frozen_regression_sha256,
    frozen_test_manifest_ref:ticket.frozen_regression_manifest_ref,
    frozen_test_count:frozen.counts.tests,frozen_test_pass_count:frozen.counts.pass,
    governance_tests_passed:frozen.cmd.exitCode===0&&frozen.counts.tests>0&&
     frozen.counts.fail===0,
    exit_code:frozen.cmd.exitCode===0&&model.cmd.exitCode===0?0:1,
    test_results:[
     {kind:'FROZEN',passed:frozen.cmd.exitCode===0&&
       frozen.counts.tests>0&&frozen.counts.fail===0},
     {kind:'MODEL_CANDIDATE',passed:model.cmd.exitCode===0&&
       model.counts.tests>0&&model.counts.fail===0},
    ],
    log_excerpt:extractSandboxFailureEvidence(frozen.output,model.output),
    runner_receipt_ref:'vercel-sandbox:'+sessionId+':'+modelId+':'+attempt,
   };
   const reportHash=digest(report);
   pending.set(reportHash,{sandbox,report,sessionId,
    commands:[frozenId,modelId],artifact_hash:candidate.artifact_sha256});
   return report;
  }catch(error){
   if(sandbox)await sandbox.stop().catch(()=>{});
   throw error;
  }
 };
 const independentReadback=async request=>{
  const ref=pending.get(request.report_hash);
  if(!ref||ref.artifact_hash!==request.artifact_sha256||
     ref.report.ticket_hash!==request.ticket_hash||
     ref.report.runner_receipt_ref!==request.runner_receipt_ref||
     ref.report.frozen_suite_sha256!==request.frozen_suite_sha256)
   die('FOUNDATION_SANDBOX_PROVIDER_REPORT_UNKNOWN');
  pending.delete(request.report_hash);
  try{
   // Re-read command exit codes from Vercel's provider API, not the model's
   // stdout assertion. Every sandbox run is an independently identified command.
   const [frozen,model]=await Promise.all(
    ref.commands.map(id=>ref.sandbox.getCommand(id)));
   const expected=ref.report.test_results;
   if(!frozen||!model||
      frozen.cmdId!==ref.commands[0]||model.cmdId!==ref.commands[1]||
      (frozen.exitCode===0)!==expected[0].passed||
      (model.exitCode===0)!==expected[1].passed)
    die('FOUNDATION_SANDBOX_PROVIDER_COMMAND_READBACK_MISMATCH');
   return Object.freeze({
    independent_provider_readback:true,
    report_hash:request.report_hash,runner_receipt_ref:request.runner_receipt_ref,
    artifact_sha256:request.artifact_sha256,ticket_hash:request.ticket_hash,
    attestation_ref:'vercel:provider-verified:'+ref.sessionId+':'+ref.commands.join(':'),
   });
  }finally{await ref.sandbox.stop().catch(()=>{})}
 };
 return Object.freeze({isolatedSandbox,independentReadback});
}

// This key names the logical retest, not a sandbox session or approval.
// Reissued authority and provider retries cannot manufacture another key.
export function exactPrivateCorrectiveRetestIdentity({owner_id,shift_id,original_work_id,maintenance_id,attempt_id,
 preparation_receipt_sha256,frozen_test_source_sha256,proposed_sha256}={}){
 const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
 const digest=/^sha256:[0-9a-f]{64}$/;
 if(![owner_id,shift_id,maintenance_id,attempt_id].every(x=>typeof x==='string'&&uuid.test(x))||
  typeof original_work_id!=='string'||!/^work:[0-9a-f]{32}$/.test(original_work_id)||
  ![preparation_receipt_sha256,frozen_test_source_sha256,proposed_sha256].every(x=>typeof x==='string'&&digest.test(x)))
  return null;
 return 'sha256:'+hash(['exact-private-corrective-retest-v1',owner_id,shift_id,original_work_id,maintenance_id,attempt_id,
  preparation_receipt_sha256,frozen_test_source_sha256,proposed_sha256].join('|'));
}

// Use the existing isolated Vercel provider to stage, never execute, one
// exact frozen test. Only the independently credentialed controller read
// path can turn the resulting provider bytes into qualification evidence.
// Existing Ledger approval/pin, not request input, chooses the runner.
export function bindPreparedCiRunner(direction,readback){
 const h=direction?.prepared_frozen_ci_admission;
 const parent=h?.preparation_receipt_sha256;
 if(!/^sha256:[0-9a-f]{64}$/.test(parent||''))return null;
 const retest=readback?.private_corrective_retest;
 const identity=readback?.execution_identity_sha256;
 if(retest==null){
  if(direction.private_corrective_retest!=null||direction.corrective_retest_required===true||
   (identity!=null&&identity!==parent))return null;
  return {direction,identity:parent,name:'reality-prepared-ci-'+parent.slice(7,47),corrective:false};
 }
 if(!Number.isSafeInteger(retest.attempt_number)||retest.attempt_number<2||
  !/^resp_[A-Za-z0-9_-]{4,160}$/.test(retest.model_response_id||'')||
  !/^sha256:[0-9a-f]{64}$/.test(retest.retest_scope_sha256||''))return null;
 const fixed=exactPrivateCorrectiveRetestIdentity({
  owner_id:direction.owner_id,shift_id:direction.shift_id,original_work_id:direction.original_work_id,
  maintenance_id:h.maintenance_id,attempt_id:retest.attempt_id,preparation_receipt_sha256:parent,
  frozen_test_source_sha256:h.frozen_test_source_sha256,proposed_sha256:retest.proposed_sha256
 });
 if(!fixed||fixed!==identity||
  (direction.private_corrective_retest!=null&&Object.keys(retest).some(k=>retest[k]!==direction.private_corrective_retest[k])))
  return null;
 return {direction:{...direction,private_corrective_retest:retest},identity:fixed,
  name:'reality-retest-'+fixed.slice(7,47),corrective:true};
}

export async function stageExactPreparedCiArtifact({db,direction,env=process.env,
 fetchImpl=fetch,call=shiftRpc,client=null}={}){
 const out=status=>Object.freeze({status,execution_authorized:false,approval_issued:false,
  test_executed:false,external_publication_authorized:false,installation_authorized:false,
  original_job_completed:false,production_changed:false});
 const h=direction?.prepared_frozen_ci_admission;
 const retest=direction?.private_corrective_retest;
 const uuid=/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
 const fingerprint=/^sha256:[0-9a-f]{64}$/;
 const git=/^[0-9a-f]{40}$/;
 const project=env.REALITY_EXACT_PREPARED_CI_SANDBOX_PROJECT_ID;
 const team=env.REALITY_VERIFIED_VERCEL_TEAM_ID;
 const token=env.REALITY_EXACT_PREPARED_CI_SANDBOX_STAGE_TOKEN;
 if(env.VERCEL_ENV!=='preview'||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
  env.REALITY_EXACT_PREPARED_CI_STAGE_ENABLED!=='true'||
  db?.strictSecrets!==true||db.project!==env.REALITY_RELEASE_CONTROL_DB_PROJECT_REF||
  direction?.authoritative_database!==db.project||direction.read_only!==true||
  direction.next_qualified_action!=='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'||
  direction.owner_id!==env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID||
  direction.shift_id!==env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID||
  !h||!uuid.test(h.maintenance_id||'')||!fingerprint.test(h.preparation_receipt_sha256||'')||
  !/^work:[0-9a-f]{32}$/.test(direction.original_work_id||'')||
  !/^prj_[A-Za-z0-9]{10,64}$/.test(project||'')||project===env.REALITY_VERIFIED_VERCEL_PROJECT_ID||
  !/^team_[A-Za-z0-9]{8,64}$/.test(team||'')||typeof token!=='string'||token.length<20||
  typeof env.REALITY_EXACT_PREPARED_CI_SANDBOX_READ_TOKEN!=='string'||
  env.REALITY_EXACT_PREPARED_CI_SANDBOX_READ_TOKEN.length<20||token===env.REALITY_EXACT_PREPARED_CI_SANDBOX_READ_TOKEN)
  return out('EXACT_PREPARED_CI_PRIVATE_STAGE_NOT_AUTHORIZED');
 try{
  const p=await call(db,'reality_read_exact_prepared_maintenance_ci_stage_input_v1',{
   p_owner_id:direction.owner_id,p_shift_id:direction.shift_id,p_maintenance_id:h.maintenance_id,
   p_original_work_id:direction.original_work_id,p_preparation_receipt_sha256:h.preparation_receipt_sha256
  },{fetchImpl,timeoutMs:5000});
  if(p?.status!=='EXACT_PRIVATE_FROZEN_CI_STAGE_INPUT_VERIFIED'||p.private_staging_only!==true||p.read_only!==true||
   ['ci_provider_dispatch_authorized','external_publication_authorized','execution_authorized',
    'installation_authorized','production_changed'].some(k=>p[k]!==false)||
   ['owner_id','shift_id','original_work_id','source_ref','continuity_root_id',
    'continuity_head_sha256','continuity_revision'].some(k=>p[k]==null||p[k]!==direction[k])||
   ['maintenance_id','preparation_receipt_sha256','source_head_sha','source_proof_sha256',
    'frozen_test_source_sha256','target_source_path','target_source_blob_sha'].some(k=>p[k]==null||p[k]!==h[k])||
   !git.test(p.source_head_sha||'')||!git.test(p.target_source_blob_sha||'')||
   !/^src\/[A-Za-z0-9_./-]+[.]js$/.test(p.target_source_path||'')||p.target_source_path.includes('..')||
   typeof p.private_test_bytes!=='string')return out('EXACT_PREPARED_CI_PRIVATE_STAGE_SCOPE_UNVERIFIED');
  const bytes=Buffer.from(p.private_test_bytes,'utf8');
  if(bytes.length<100||bytes.length>64000||'sha256:'+hash(bytes)!==p.frozen_test_source_sha256)
   return out('EXACT_PREPARED_CI_PRIVATE_STAGE_BYTES_MISMATCH');
  let correction=null;
  if(retest!=null){
   if(!uuid.test(retest.attempt_id||'')||!Number.isSafeInteger(retest.attempt_number)||retest.attempt_number<2||
    !fingerprint.test(retest.proposed_sha256||'')||!fingerprint.test(retest.retest_scope_sha256||'')||
    !/^resp_[A-Za-z0-9_-]{4,160}$/.test(retest.model_response_id||''))
    return out('EXACT_PRIVATE_CORRECTIVE_RETEST_SCOPE_UNVERIFIED');
   const expected={provider:'PRIVATE_FROZEN_CI',require_private_stage:true,attempt_id:retest.attempt_id,attempt_number:retest.attempt_number,
    owner_id:direction.owner_id,shift_id:direction.shift_id,original_work_id:direction.original_work_id,
    source_commit_sha:p.source_head_sha,proposed_sha256:retest.proposed_sha256,model_response_id:retest.model_response_id};
   correction=await call(db,'reality_read_exact_same_original_recovery_ci_candidate_v2',
    {p_expected:expected},{fetchImpl,timeoutMs:5000});
   if(correction?.status!=='SAME_ORIGINAL_PRIVATE_CORRECTION_READY_FOR_RETEST_QUALIFICATION'||
    correction.read_only!==true||['dispatch_authorized','installation_authorized','original_job_completed','production_changed'].some(k=>correction[k]!==false)||
    correction.private_stage_scope_verified!==true||
    Object.entries(expected).some(([k,v])=>!['provider','require_private_stage'].includes(k)&&correction[k]!==v)||
    correction.source_ref!==p.source_ref||correction.maintenance_id!==p.maintenance_id||
    correction.source_path!==p.target_source_path||correction.source_blob_sha!==p.target_source_blob_sha||
    correction.preparation_receipt_sha256!==p.preparation_receipt_sha256||correction.frozen_test_source_sha256!==p.frozen_test_source_sha256||
    correction.retest_scope_sha256!==retest.retest_scope_sha256||!fingerprint.test(correction.source_file_sha256||'')||
    typeof correction.find!=='string'||correction.find.length<1||correction.find.length>16000||
    typeof correction.replace!=='string'||correction.replace.length>16000||correction.find===correction.replace)
    return out('EXACT_PRIVATE_CORRECTIVE_RETEST_SCOPE_UNVERIFIED');
  }
  const SandboxClient=client??(await import('@vercel/sandbox')).Sandbox;
  // A correction may never replace or execute in the original runner.
  const retestIdentity=correction?exactPrivateCorrectiveRetestIdentity(correction):null;
  if(correction&&retestIdentity===null)return out('EXACT_PRIVATE_CORRECTIVE_RETEST_IDENTITY_UNVERIFIED');
  const name=correction?'reality-retest-'+retestIdentity.slice(7,47):
   'reality-prepared-ci-'+p.preparation_receipt_sha256.slice(7,47);
  const provider={name,projectId:project,teamId:team,token};
  try{
   const current=await SandboxClient.get({...provider,resume:false,signal:AbortSignal.timeout(4500)});
   if(current)return out(correction?'EXACT_PRIVATE_CORRECTIVE_RETEST_EXISTING_STAGE_REQUIRES_INDEPENDENT_READ':
    'EXACT_PREPARED_CI_EXISTING_PRIVATE_STAGE_REQUIRES_INDEPENDENT_READ');
   return out('EXACT_PREPARED_CI_PRIVATE_STAGE_LOOKUP_UNVERIFIED_NO_REPLAY');
  }catch(error){
   // On ambiguity never create or overwrite another session.
   if((error?.statusCode??error?.status??error?.response?.status)!==404)
    return out('EXACT_PREPARED_CI_PRIVATE_STAGE_LOOKUP_UNVERIFIED_NO_REPLAY');
  }
  const sandbox=await SandboxClient.create({...provider,signal:AbortSignal.timeout(25000),
   persistent:false,timeout:300000,ports:[],networkPolicy:'deny-all',resources:{vcpus:1},
   source:{type:'git',url:GITHUB,depth:1,revision:p.source_head_sha}});
  const session=sandbox.currentSession?.();
  if(sandbox.name!==name||sandbox.status!=='running'||sandbox.persistent!==false||
   sandbox.networkPolicy!=='deny-all'||session?.networkPolicy!=='deny-all'||
   !Array.isArray(sandbox.mounts)||sandbox.mounts.length!==0||
   !/^sbx_[A-Za-z0-9_-]{8,110}$/.test(session.sessionId||''))
   return out('EXACT_PREPARED_CI_PRIVATE_RUNNER_ISOLATION_UNVERIFIED');
  const root='/vercel/sandbox';
  const destination=root+'/test/reality-prepared-maintenance-frozen.test.mjs';
  const read=path=>sandbox.readFileToBuffer({path,signal:AbortSignal.timeout(4500)});
  const [head,target,occupied]=await Promise.all([read(root+'/.git/HEAD'),
   read(root+'/'+p.target_source_path),read(destination)]);
  if(!Buffer.isBuffer(head)||head.toString('utf8')!==p.source_head_sha+'\n'||
   !Buffer.isBuffer(target)||target.length<1||target.length>2000000||occupied!==null||
   createHash('sha1').update('blob '+target.length+'\0').update(target).digest('hex')!==p.target_source_blob_sha)
   return out('EXACT_PREPARED_CI_PRIVATE_STAGE_TARGET_UNVERIFIED');
  const files=[{path:destination,content:bytes,mode:0o400}];
  if(correction){
   const source=target.toString('utf8');
   const index=source.indexOf(correction.find);
   if(!Buffer.from(source,'utf8').equals(target)||'sha256:'+hash(target)!==correction.source_file_sha256||
    index<0||source.indexOf(correction.find,index+1)!==-1)
    return out('EXACT_PRIVATE_CORRECTIVE_RETEST_BASE_UNVERIFIED');
   const edited=Buffer.from(source.slice(0,index)+correction.replace+source.slice(index+correction.find.length),'utf8');
   if(edited.length<1||edited.length>2000000||edited.equals(target)||'sha256:'+hash(edited)!==correction.proposed_sha256)
    return out('EXACT_PRIVATE_CORRECTIVE_RETEST_CORRECTION_UNVERIFIED');
   files.push({path:root+'/'+p.target_source_path,content:edited,mode:0o400});
  }
  await sandbox.writeFiles(files,{signal:AbortSignal.timeout(4500)});
  return out(correction?'EXACT_PRIVATE_CORRECTIVE_RETEST_STAGED_AWAITING_INDEPENDENT_VERIFICATION':
   'EXACT_PREPARED_CI_PRIVATE_STAGE_WRITTEN_AWAITING_INDEPENDENT_VERIFICATION');
 }catch{return out('EXACT_PREPARED_CI_PRIVATE_STAGE_OUTCOME_UNVERIFIED_NO_REPLAY');}
}

// Only the canonical signed maintenance lane calls this adapter. The Ledger
// decides whether the already-approved, independently reread artifact may run.
// Nothing supplied by the model becomes a command, argument, or credential.
export async function executeClaimedPreparedCi({db,direction,workerRunId,leaseId,
 env=process.env,fetchImpl=fetch,call=shiftRpc,verifyRunner,openSandbox}={}){
 const hold=status=>Object.freeze({status,execution_authorized:false,independent_ci_verified:false,
  installation_authorized:false,replay_authorized:false,original_job_completed:false,production_changed:false});
 const action='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY';
 const uuid=/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
 const fingerprint=/^sha256:[0-9a-f]{64}$/;
 const release=env.VERCEL_GIT_COMMIT_SHA;
 const h=direction?.prepared_frozen_ci_admission;
 const project=env.REALITY_EXACT_PREPARED_CI_SANDBOX_PROJECT_ID;
 const team=env.REALITY_VERIFIED_VERCEL_TEAM_ID;
 const token=env.REALITY_EXACT_PREPARED_CI_SANDBOX_DISPATCH_TOKEN;
 const tokens=[token,env.REALITY_EXACT_PREPARED_CI_SANDBOX_STAGE_TOKEN,env.REALITY_EXACT_PREPARED_CI_SANDBOX_READ_TOKEN];
 if(env.VERCEL_ENV!=='preview'||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
  env.REALITY_EXACT_PREPARED_CI_DISPATCH_ENABLED!=='true'||
  db?.strictSecrets!==true||db.project!==env.REALITY_RELEASE_CONTROL_DB_PROJECT_REF||
  env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!==action||
  direction?.next_qualified_action!==action||direction.owner_id!==env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID||
  direction.shift_id!==env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID||
  [workerRunId,leaseId,h?.maintenance_id,direction?.owner_id,direction?.shift_id].some(x=>!uuid.test(x||''))||
  !uuid.test(direction?.event_id||'')||!fingerprint.test(h?.preparation_receipt_sha256||'')||!/^[0-9a-f]{40}$/.test(release||'')||
  !/^prj_[A-Za-z0-9]{10,64}$/.test(project||'')||project===env.REALITY_VERIFIED_VERCEL_PROJECT_ID||
  !/^team_[A-Za-z0-9]{8,64}$/.test(team||'')||tokens.some(x=>typeof x!=='string'||x.length<20)||
  new Set(tokens).size!==3)
  return hold('EXACT_PREPARED_CI_DISPATCH_SCOPE_UNVERIFIED');
 let claimAttempted=false;
 try{
  const options={fetchImpl,timeoutMs:5000};
  const exact={p_shift_id:direction.shift_id,p_maintenance_id:h.maintenance_id,
   p_original_work_id:direction.original_work_id,p_preparation_receipt_sha256:h.preparation_receipt_sha256};
  const admitted=await call(db,'reality_resolve_prepared_ci_approval_for_release_v1',{
   ...exact,p_release_sha:release,p_event_id:direction.event_id,p_worker_run_id:workerRunId},options);
  if(!admitted)return hold('EXACT_PREPARED_CI_APPROVAL_MISSING_OR_ALREADY_CLAIMED');
  const keys=['owner_id','shift_id','original_work_id','source_ref','continuity_root_id',
   'continuity_head_sha256','continuity_revision'];
  const caseKeys=['maintenance_id','preparation_receipt_sha256','source_head_sha','source_proof_sha256',
   'frozen_test_source_sha256','target_source_path','target_source_blob_sha'];
  const matching=value=>keys.every(k=>value?.[k]!=null&&value[k]===direction[k])&&
   caseKeys.every(k=>value?.[k]!=null&&value[k]===h[k]);
  if(admitted.status!=='EXACT_PREPARED_FROZEN_CI_INDEPENDENT_ADMISSION_VERIFIED'||
   !matching(admitted)||!uuid.test(admitted.approval_request_id||'')||
   !fingerprint.test(admitted.approval_receipt_sha256||'')||
   admitted.independent_admission_verified!==true||admitted.dispatch_claim_required!==true||
   admitted.ci_provider_dispatch_authorized!==false||admitted.installation_authorized!==false||
   admitted.original_job_completed!==false||admitted.production_changed!==false)
   return hold('EXACT_PREPARED_CI_APPROVAL_SCOPE_MISMATCH');
  const verify=verifyRunner??(await import('./reality-governed-release-independent-qualification-v1.js')).verifyPrivatePreparedCiRunner;
  const binding=bindPreparedCiRunner(direction,admitted);
  if(!binding)return hold('EXACT_PREPARED_CI_APPROVAL_SCOPE_MISMATCH');
  const artifact=await verify({db,dbProject:db.project,direction:binding.direction,env,fetchImpl});
  const expectedName=binding.name;
  const sameRunner=['approved_runnable_commit_sha','approved_runnable_artifact_sha256',
   'prepared_ci_sandbox_session_id','prepared_ci_runner_proof_sha256'];
  if(!matching(artifact)||sameRunner.some(k=>artifact[k]==null||artifact[k]!==admitted[k])||
   (binding.corrective&&artifact.retest_identity_sha256!==binding.identity)||
   artifact.prepared_ci_sandbox_name!==expectedName||
   !/^sbx_[A-Za-z0-9_-]{8,110}$/.test(artifact.prepared_ci_sandbox_session_id))
   return hold('EXACT_PREPARED_CI_APPROVED_RUNNER_CHANGED_NO_REPLAY');
  const get=openSandbox??(async a=>(await import('@vercel/sandbox')).Sandbox.get(a));
  const sandbox=await get({name:expectedName,resume:false,projectId:project,teamId:team,token,
   signal:AbortSignal.timeout(5000)});
  const session=sandbox?.currentSession?.();
  const sameSession=()=>sandbox?.name===expectedName&&sandbox.status==='running'&&sandbox.persistent===false&&
   sandbox.networkPolicy==='deny-all'&&Array.isArray(sandbox.mounts)&&sandbox.mounts.length===0&&
   session?.sessionId===artifact.prepared_ci_sandbox_session_id&&session?.networkPolicy==='deny-all'&&
   sandbox.currentSession()?.sessionId===session.sessionId&&typeof session.runCommand==='function';
  if(!sameSession())return hold('EXACT_PREPARED_CI_EXECUTOR_SESSION_UNVERIFIED');
  const requestId=admitted.approval_request_id;
  claimAttempted=true;
  const claim=await call(db,'reality_claim_exact_prepared_maintenance_ci_admission_v1',{
   ...exact,p_request_id:requestId,p_worker_run_id:workerRunId,p_lease_id:leaseId,
   p_runnable_commit_sha:artifact.approved_runnable_commit_sha,
   p_runnable_artifact_sha256:artifact.approved_runnable_artifact_sha256,
   p_runner_session_id:session.sessionId,p_runner_proof_sha256:artifact.prepared_ci_runner_proof_sha256
  },options);
  if(!claim)return hold('EXACT_PREPARED_CI_NOT_CLAIMED_NO_REPLAY');
  if(claim.status!=='EXACT_PREPARED_FROZEN_CI_DISPATCH_AUTHORITY_CLAIMED_ONCE'||!matching(claim)||
   !uuid.test(claim.dispatch_claim_id||'')||claim.dispatch_worker_run_id!==workerRunId||
   claim.approval_request_id!==requestId||claim.approval_receipt_sha256!==admitted.approval_receipt_sha256||
   sameRunner.some(k=>claim[k]!==artifact[k])||
   (binding.corrective&&claim.execution_identity_sha256!==binding.identity)||
   claim.ci_provider_dispatch_authorized!==true||claim.dispatch_attempted!==false||
   claim.execution_authorized!==false||claim.installation_authorized!==false||
   claim.original_job_completed!==false||claim.production_changed!==false||!sameSession())
   return hold('EXACT_PREPARED_CI_CLAIM_UNVERIFIED_NO_REPLAY');
  const command=await session.runCommand({cmd:'node',cwd:'/vercel/sandbox',
   args:['--test','--test-reporter=tap','/vercel/sandbox/test/reality-prepared-maintenance-frozen.test.mjs'],
   sudo:false,detached:true,timeoutMs:20000,signal:AbortSignal.timeout(6000)});
  if(!/^cmd_[A-Za-z0-9_-]{8,110}$/.test(command?.cmdId||''))
   return hold('EXACT_PREPARED_CI_OUTCOME_UNCERTAIN_NO_REPLAY');
  const pin=await call(db,'reality_pin_exact_prepared_ci_provider_run_v1',{
   p_request_id:requestId,p_claim_id:claim.dispatch_claim_id,p_worker_run_id:workerRunId,
   p_lease_id:leaseId,p_session_id:session.sessionId,p_command_id:command.cmdId
  },options);
  if(pin?.status!=='EXACT_PREPARED_CI_PROVIDER_RUN_PINNED_AWAITING_INDEPENDENT_VERIFICATION'||
   pin.provider_command_id!==command.cmdId||pin.approval_request_id!==requestId||
   pin.dispatch_claim_id!==claim.dispatch_claim_id||pin.runner_session_id!==session.sessionId||
   pin.preparation_receipt_sha256!==h.preparation_receipt_sha256||pin.original_work_id!==direction.original_work_id||
   (binding.corrective&&pin.execution_identity_sha256!==binding.identity)||
   pin.shift_id!==direction.shift_id||pin.maintenance_id!==h.maintenance_id||
   pin.independent_ci_verified!==false||pin.installation_authorized!==false||pin.replay_authorized!==false)
   return hold('EXACT_PREPARED_CI_OUTCOME_UNCERTAIN_NO_REPLAY');
  return Object.freeze({...hold(pin.status),approval_request_id:requestId,
   original_work_id:direction.original_work_id,shift_id:direction.shift_id,
   maintenance_id:h.maintenance_id,preparation_receipt_sha256:h.preparation_receipt_sha256,
   provider_command_pinned:true});
 }catch{return hold(claimAttempted?'EXACT_PREPARED_CI_OUTCOME_UNCERTAIN_NO_REPLAY':
  'EXACT_PREPARED_CI_READBACK_UNAVAILABLE');}
}
