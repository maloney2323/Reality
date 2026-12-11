import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {createFoundationalBuildTicket,validateFoundationalCandidate,
 createSandboxEvidenceCandidate,independentlyVerifySandbox}
 from '../src/reality-foundational-build-loop-v1.0.js';
import {createIsolatedVercelSandbox,stageExactPreparedCiArtifact,executeClaimedPreparedCi,exactPrivateCorrectiveRetestIdentity,bindPreparedCiRunner}
 from '../src/reality-foundational-vercel-sandbox-adapter-v1.0.js';
const sha=x=>createHash('sha256').update(x).digest('hex');
const commit='a'.repeat(40);
const manifest=JSON.stringify({manifest_ref:'ci-constitutional-v1',
 tests:['test/reality-governed-self-improvement-spine-v1.0.test.js']});
const ticket=createFoundationalBuildTicket({
 owner_id:'owner:test',goal_id:'goal:verified',goal_evidence_ref:'continuity:user:verified',
 goal_transition_receipt_ref:'continuity:goal:verified',
 original_work_id:'work:'+'c'.repeat(32),
 continuity_root_id:'root:verified',worldline_id:'worldline:verified',
 confirmed_gap_receipt_ref:'provider:missing-capability',
 confirmed_gap_evidence_hash:'sha256:provider-gap',
 confirmed_gap_source:'INDEPENDENT_PROVIDER_READBACK',
 frozen_regression_manifest_ref:'ci-constitutional-v1',
 frozen_regression_sha256:sha(manifest),repository_base_sha:commit,
 environment:'ISOLATED_PREVIEW',max_attempts:2,
 allowed_source_roots:['src/reality-extensions/','test/reality-extensions/'],
});
const model={ticket_hash:ticket.ticket_hash,original_work_id:ticket.original_work_id,
 rationale:'Source-linked actual missing instrument',
 files:[
  {path:'src/reality-extensions/fixed-capability.mjs',
   content:'export function useful(){return true}'},
  {path:'test/reality-extensions/fixed-capability.test.js',
   content:'import test from "node:test";test("real",()=>{})'},
 ]};
const candidate=validateFoundationalCandidate(ticket,model);
function fake({badSha=false,secret=false,providerLie=false,failed=false}={}){
 const calls=[],commands=new Map();let sequence=0,stopped=false,network='allow-all';
 const sandbox={
  currentSession:()=>({sessionId:'sbx_verified_123'}),
  update:async({networkPolicy})=>{calls.push('deny:'+networkPolicy);network=networkPolicy},
  async runCommand(opts){
   calls.push(opts.cmd+' '+opts.args[0]);
   const id='cmd_'+ ++sequence;
   const isSha=opts.cmd==='git';
   const isEnv=opts.cmd==='node'&&opts.args[0]==='-e'&&
    opts.args[1].includes('Object.keys(process.env)');
   const isTest=opts.cmd==='node'&&opts.args[0]==='--test';
   if(isTest)assert.equal(network,'deny-all');
   const code=isEnv&&secret?45:isTest&&failed?1:0;
   const output=isSha?(badSha?'b'.repeat(40):commit):
    isTest?'# tests 2\n# pass '+(failed?1:2)+'\n# fail '+(failed?1:0):'';
   const cmd={cmdId:id,exitCode:code,stdout:async()=>output,stderr:async()=>''};
   commands.set(id,{cmdId:id,exitCode:code});
   return cmd;
  },
  async readFileToBuffer({path}){
   assert.equal(network,'deny-all');
   assert.match(path,/ci-constitutional-v1\.json$/);
   return Buffer.from(manifest);
  },
  async writeFiles(files){
   calls.push('write');
   assert.equal(network,'deny-all');
   assert.equal(files.length,2);
   assert.ok(files.every(x=>x.path.startsWith('/vercel/Reality/')));
  },
  async getCommand(id){
   calls.push('getCommand:'+id);
   const c=commands.get(id);
   return c&&providerLie?{...c,exitCode:41}:c;
  },
  async stop(){stopped=true;calls.push('stop')},
 };
 const Client={async create(options){
  calls.push('create');
  assert.equal(options.persistent,false);
  assert.equal(options.networkPolicy,'allow-all');
  assert.equal(options.source.revision,commit);
  assert.equal(options.resources.vcpus,1);
  assert.equal(Object.prototype.hasOwnProperty.call(options,'env'),false);
  return sandbox;
 }};
 return {Client,calls,commands,get stopped(){return stopped}};
}
async function run(h){
 const adapter=createIsolatedVercelSandbox({SandboxClient:h.Client});
 const report=await adapter.isolatedSandbox({ticket,candidate,attempt:1,
  frozen_suite_ref:ticket.frozen_regression_manifest_ref,
  network_permitted:false,secrets_permitted:false});
 const preliminary=createSandboxEvidenceCandidate(ticket,candidate,report);
 return {report,adapter,preliminary};
}
test('real Vercel microVM adapter closes egress BEFORE any model bytes are written',async()=>{
 const h=fake(),{report,adapter,preliminary}=await run(h);
 assert.equal(report.exit_code,0);
 assert.equal(report.network_disabled,true);
 assert.equal(report.secrets_mounted,false);
 assert.equal(report.governance_tests_passed,true);
 const verified=await independentlyVerifySandbox(ticket,candidate,preliminary,{
  readback:adapter.independentReadback});
 assert.equal(verified.independently_verified,true);
 assert.match(verified.attestation_ref,/vercel:provider-verified:sbx_verified_123/);
 assert.equal(h.stopped,true);
 assert.ok(h.calls.indexOf('deny:deny-all')<h.calls.indexOf('write'));
 assert.equal(h.calls.filter(x=>x.startsWith('getCommand:')).length,2);
});
test('sandbox v3 command IDs are cmdId, not id; missing provider cmdId fails closed',async()=>{
 const h=fake();
 const originalCreate=h.Client.create;
 h.Client.create=async(...args)=>{
  const sbx=await originalCreate(...args);
  const origRun=sbx.runCommand;
  let index=0;
  sbx.runCommand=async opts=>{
   const cmd=await origRun(opts);
   if(opts.cmd==='node'&&opts.args[0]==='--test'&&++index===2)
    return {exitCode:cmd.exitCode,stdout:cmd.stdout,stderr:cmd.stderr};
   return cmd;
  };
  return sbx;
 };
 const a=createIsolatedVercelSandbox({SandboxClient:h.Client});
 await assert.rejects(a.isolatedSandbox({ticket,candidate,attempt:1,
  frozen_suite_ref:ticket.frozen_regression_manifest_ref,
  network_permitted:false,secrets_permitted:false}),
  /FOUNDATION_SANDBOX_PROVIDER_COMMAND_ID_REQUIRED/);
 assert.equal(h.stopped,true);
});
test('preexisting source SHA mismatch is blocked, and sandbox is stopped',async()=>{
 const h=fake({badSha:true});
 await assert.rejects(run(h),/FOUNDATION_SANDBOX_REPOSITORY_SHA_MISMATCH/);
 assert.equal(h.stopped,true);
 assert.equal(h.calls.includes('write'),false);
});
test('VM with any bearer credential is rejected before model bytes',async()=>{
 const h=fake({secret:true});
 await assert.rejects(run(h),/FOUNDATION_SANDBOX_ENVIRONMENT_CREDENTIAL_PRESENT/);
 assert.equal(h.stopped,true);
 assert.equal(h.calls.includes('write'),false);
});
test('provider readback cannot be replaced by model assertions',async()=>{
 const h=fake({providerLie:true}),{adapter,preliminary}=await run(h);
 await assert.rejects(independentlyVerifySandbox(ticket,candidate,preliminary,{
  readback:adapter.independentReadback}),
 /FOUNDATION_SANDBOX_PROVIDER_COMMAND_READBACK_MISMATCH/);
 assert.equal(h.stopped,true);
});
test('a genuine failed test stays failed and cannot install',async()=>{
 const h=fake({failed:true}),{report,adapter,preliminary}=await run(h);
 assert.equal(report.exit_code,1);
 const p=await independentlyVerifySandbox(ticket,candidate,preliminary,{
  readback:adapter.independentReadback});
 assert.equal(p.passed,false);
 assert.equal(h.stopped,true);
});
test('unauthorized network, foreign scope, and stale attempts fail before sandbox creation',async()=>{
 const h=fake(),a=createIsolatedVercelSandbox({SandboxClient:h.Client});
 for(const change of [{network_permitted:true},{secrets_permitted:true},{attempt:3}]){
  await assert.rejects(a.isolatedSandbox({ticket,candidate,attempt:1,
   frozen_suite_ref:ticket.frozen_regression_manifest_ref,
   network_permitted:false,secrets_permitted:false,...change}),
  /FOUNDATION_VERCEL_SANDBOX_SCOPE_NOT_AUTHORIZED/);
 }
 assert.deepEqual(h.calls,[]);
});

test('GitHub worker passes scoped external API auth only to Sandbox.create, never VM env',async()=>{
 const h=fake();
 const create=h.Client.create;
 const auth={token:'example-scoped-external-ci-token-123456',
  teamId:'team_123456789012345',projectId:'prj_5A3b0WG9IuvzyEUBw9tD9v8jcha8'};
 h.Client.create=async opts=>{
  assert.equal(opts.token,auth.token);
  assert.equal(opts.teamId,auth.teamId);
  assert.equal(opts.projectId,auth.projectId);
  assert.ok(!('env' in opts));
  return create(opts);
 };
 const adapter=createIsolatedVercelSandbox({SandboxClient:h.Client,providerAuth:auth});
 const report=await adapter.isolatedSandbox({ticket,candidate,attempt:1,
  frozen_suite_ref:ticket.frozen_regression_manifest_ref,
  network_permitted:false,secrets_permitted:false});
 const pre=createSandboxEvidenceCandidate(ticket,candidate,report);
 const verified=await independentlyVerifySandbox(ticket,candidate,pre,
  {readback:adapter.independentReadback});
 assert.equal(verified.independently_verified,true);
 assert.ok(h.calls.includes('deny:deny-all'));
 assert.equal(h.stopped,true);
});
test('invalid external CI auth must fail before creating a sandbox',()=>{
 const h=fake();
 assert.throws(()=>createIsolatedVercelSandbox({
  SandboxClient:h.Client,
  providerAuth:{token:'short',teamId:'team_fake',projectId:'prj_bad'},
 }),/FOUNDATION_EXTERNAL_SANDBOX_AUTH_INVALID/);
 assert.equal(h.calls.length,0);
});

test('source-backed original frozen test and governance suite run in sealed sandbox without a manifest',async()=>{
 const originalPath='test/reality-frozen-regressions/owner-job-original.test.js';
 const frozenBytes=Buffer.from('import test from "node:test";test("original proof",()=>{});\n');
 const {ticket_hash,version,...plain}=ticket;
 const direct=createFoundationalBuildTicket({
  ...plain,
  frozen_regression_contract_kind:'PINNED_SINGLE_TEST',
  frozen_test_path:originalPath,
  frozen_regression_manifest_ref:'owner-job-original',
  frozen_regression_sha256:sha(frozenBytes),
  source_entrypoint:'src/reality-extensions/business-verified.mjs',
 });
 const model={
  ticket_hash:direct.ticket_hash,original_work_id:direct.original_work_id,
  rationale:'Verified source-backed original repair proposal',
  files:[
   {path:direct.source_entrypoint,content:'export const fixed=true;'},
   {path:'test/reality-extensions/business-verified.test.js',
    content:'import test from "node:test";test("valid",()=>{});'},
  ],
 };
 const candidate=validateFoundationalCandidate(direct,model);
 const h=fake(),oldCreate=h.Client.create;
 let frozenRun=null,observedPaths=[];
 h.Client.create=async opts=>{
  const sbx=await oldCreate(opts);
  sbx.readFileToBuffer=async ({path})=>{
   observedPaths.push(path);
   assert.equal(path,'/vercel/Reality/'+originalPath);
   return frozenBytes;
  };
  const run=sbx.runCommand;
  sbx.runCommand=async args=>{
   if(args.args[0]==='--test'&&args.args.includes(originalPath))
    frozenRun=args.args;
   return run(args);
  };
  return sbx;
 };
 const adapter=createIsolatedVercelSandbox({SandboxClient:h.Client});
 const report=await adapter.isolatedSandbox({
  ticket:direct,candidate,attempt:1,
  frozen_suite_ref:direct.frozen_regression_manifest_ref,
  network_permitted:false,secrets_permitted:false,
 });
 assert.equal(report.frozen_suite_sha256,sha(frozenBytes));
 assert.ok(frozenRun.includes(originalPath));
 assert.ok(frozenRun.includes('test/reality-governed-self-improvement-spine-v1.0.test.js'));
 assert.equal(observedPaths.length,1);
 assert.ok(h.calls.indexOf('deny:deny-all')<h.calls.indexOf('write'));
 await independentlyVerifySandbox(direct,candidate,
  createSandboxEvidenceCandidate(direct,candidate,report),
  {readback:adapter.independentReadback});
 assert.equal(h.stopped,true);
});
test('isolated sandbox refuses changed original frozen test bytes before model source is written',async()=>{
 const originalPath='test/reality-frozen-regressions/owner-job-original.test.js';
 const {ticket_hash,version,...plain}=ticket;
 const direct=createFoundationalBuildTicket({
  ...plain,frozen_regression_contract_kind:'PINNED_SINGLE_TEST',
  frozen_test_path:originalPath,
  frozen_regression_manifest_ref:'owner-job-original',
  frozen_regression_sha256:'f'.repeat(64),
 });
 const h=fake(),oldCreate=h.Client.create;
 h.Client.create=async opts=>{
  const sbx=await oldCreate(opts);
  sbx.readFileToBuffer=async()=>Buffer.from('wrong source');
  return sbx;
 };
 const adapter=createIsolatedVercelSandbox({SandboxClient:h.Client});
 await assert.rejects(adapter.isolatedSandbox({
  ticket:direct,candidate:validateFoundationalCandidate(direct,{
   ticket_hash:direct.ticket_hash,original_work_id:direct.original_work_id,
   rationale:'Proposal only',files:[
    {path:'src/reality-extensions/example.mjs',content:'export const a=1'},
    {path:'test/reality-extensions/example.test.js',content:'import test from "node:test";test("test",()=>{})'},
   ],
  }),attempt:1,frozen_suite_ref:direct.frozen_regression_manifest_ref,
  network_permitted:false,secrets_permitted:false,
 }),/FOUNDATION_SANDBOX_SOURCE_BACKED_FROZEN_BYTES_CHANGED/);
 assert.equal(h.calls.includes('write'),false);
 assert.equal(h.stopped,true);
});

test('exact frozen test stages only in the isolated VM and never executes or overwrites',async()=>{
 const testBytes='private frozen test bytes only\n'.repeat(6);
 const target=Buffer.from('export const mustStay = true;\n');
 const owner='11111111-1111-4111-8111-111111111111',shift='22222222-2222-4222-8222-222222222222';
 const hex=x=>'sha256:'+sha(x);
 const db={project:'controlprojectonly01',strictSecrets:true};
 const h={maintenance_id:'33333333-3333-4333-8333-333333333333',preparation_receipt_sha256:hex('saved'),
  source_head_sha:commit,source_proof_sha256:hex('source'),frozen_test_source_sha256:hex(testBytes),
  target_source_path:'src/fixture.js',
  target_source_blob_sha:createHash('sha1').update('blob '+target.length+'\0').update(target).digest('hex')};
 const scope={owner_id:owner,shift_id:shift,original_work_id:'work:'+'a'.repeat(32),
  source_ref:'https://github.com/maloney2323/Reality/pull/7',
  continuity_root_id:'44444444-4444-4444-8444-444444444444',continuity_head_sha256:hex('continuity'),continuity_revision:8};
 const direction={...scope,read_only:true,authoritative_database:db.project,prepared_frozen_ci_admission:h,
  next_qualified_action:'INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'};
 const env={VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_EXACT_PREPARED_CI_STAGE_ENABLED:'true',REALITY_RELEASE_CONTROL_DB_PROJECT_REF:db.project,
  REALITY_SIGNED_WORKER_RELEASE_OWNER_ID:owner,REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID:shift,
  REALITY_EXACT_PREPARED_CI_SANDBOX_PROJECT_ID:'prj_IsolatedTestOnly',REALITY_VERIFIED_VERCEL_PROJECT_ID:'prj_ControllerOnly',
  REALITY_VERIFIED_VERCEL_TEAM_ID:'team_TestRealm001',REALITY_EXACT_PREPARED_CI_SANDBOX_STAGE_TOKEN:'fixture-stage-token-only-long',
  REALITY_EXACT_PREPARED_CI_SANDBOX_READ_TOKEN:'fixture-read-token-only-long'};
 const dest='/vercel/sandbox/test/reality-prepared-maintenance-frozen.test.mjs';
 const retest={attempt_id:'55555555-5555-4555-8555-555555555555',attempt_number:2,proposed_sha256:hex('export const mustStay = false;\n'),
  retest_scope_sha256:hex('retest-only'),model_response_id:'resp_fixture_retest'};
 async function run(kind){
  let creates=0,writes=0;
  const corrective=kind.startsWith('retest');
  const status=await stageExactPreparedCiArtifact({db,direction:corrective?{...direction,private_corrective_retest:retest}:direction,env,
   call:async(_db,rpc,args)=>{
    if(rpc==='reality_read_exact_same_original_recovery_ci_candidate_v2'){
     assert.equal(corrective,true);assert.equal(args.p_expected.require_private_stage,true);
     return {...args.p_expected,status:'SAME_ORIGINAL_PRIVATE_CORRECTION_READY_FOR_RETEST_QUALIFICATION',read_only:true,
      ...h,source_ref:scope.source_ref,source_path:h.target_source_path,source_blob_sha:h.target_source_blob_sha,
      private_stage_scope_verified:kind!=='retest-no-stage',source_file_sha256:hex(target),retest_scope_sha256:kind==='retest-unauthorized'?hex('wrong'):retest.retest_scope_sha256,
      find:'true',replace:kind==='retest-incorrect'?'null':'false',
      dispatch_authorized:false,installation_authorized:false,original_job_completed:false,production_changed:false};
    }
    assert.equal(rpc,'reality_read_exact_prepared_maintenance_ci_stage_input_v1');
    assert.equal(args.p_preparation_receipt_sha256,h.preparation_receipt_sha256);
    return {...scope,...h,status:'EXACT_PRIVATE_FROZEN_CI_STAGE_INPUT_VERIFIED',private_staging_only:true,
     private_test_bytes:kind==='changed'?testBytes+'!':testBytes,read_only:true,
     ci_provider_dispatch_authorized:false,external_publication_authorized:false,execution_authorized:false,
     installation_authorized:false,production_changed:false};
   },client:{
    get:async({resume,name})=>{
     assert.equal(resume,false);
     if(corrective)assert.match(name,/^reality-retest-[a-f0-9]{40}$/);
     else assert.equal(name,'reality-prepared-ci-'+h.preparation_receipt_sha256.slice(7,47));
     if(kind==='exists'||kind==='retest-exists')return {name};
     throw Object.assign(Error('fixture'),{statusCode:kind==='ambiguous'?503:404});
    },
    create:async options=>{
     creates++;assert.equal(options.source.revision,commit);assert.deepEqual(options.ports,[]);
     assert.equal(options.networkPolicy,'deny-all');assert.equal(options.persistent,false);
     return {name:options.name,status:'running',persistent:false,networkPolicy:'deny-all',mounts:[],
      currentSession:()=>({sessionId:'sbx_fixture001',networkPolicy:'deny-all'}),
      readFileToBuffer:async({path})=>path===dest?(kind==='occupied'?Buffer.from('do not replace'):null):
       path.endsWith('.git/HEAD')?Buffer.from(commit+'\n'):target,
      writeFiles:async files=>{
       writes++;assert.deepEqual(files,[{path:dest,content:Buffer.from(testBytes),mode:0o400},
        ...(corrective?[{path:'/vercel/sandbox/src/fixture.js',content:Buffer.from('export const mustStay = false;\n'),mode:0o400}]:[])]);
      },
      runCommand:()=>{throw Error('STAGING_MUST_NEVER_EXECUTE');}
     };
    }
   }});
  return {status,creates,writes};
 }
 const yes=await run('fresh');
 assert.equal(yes.status.status,'EXACT_PREPARED_CI_PRIVATE_STAGE_WRITTEN_AWAITING_INDEPENDENT_VERIFICATION');
 assert.equal(yes.status.approval_issued,false);
 assert.equal(yes.status.test_executed,false);
 assert.equal(yes.writes,1);
 const again=await run('retest');
 assert.equal(again.status.status,'EXACT_PRIVATE_CORRECTIVE_RETEST_STAGED_AWAITING_INDEPENDENT_VERIFICATION');
 assert.equal(again.status.test_executed,false);
 assert.equal(again.writes,1);
 const existing=await run('retest-exists');
 assert.equal(existing.status.status,'EXACT_PRIVATE_CORRECTIVE_RETEST_EXISTING_STAGE_REQUIRES_INDEPENDENT_READ');
 assert.equal(existing.creates+existing.writes,0);
 for(const kind of ['retest-unauthorized','retest-incorrect','retest-no-stage'])assert.equal((await run(kind)).writes,0,kind);
 assert.doesNotMatch(JSON.stringify(yes.status),/private frozen test bytes only|fixture-stage-token/);
 for(const k of ['exists','ambiguous','changed','occupied']){
  const bad=await run(k);assert.equal(bad.writes,0,k);
  assert.equal(bad.creates,k==='occupied'?1:0,k);
 }
});

for(const corrective of [false,true])test((corrective?'corrective':'original')+
 ' dispatch spends the claim before the fixed frozen test and never retries ambiguity',async()=>{
 const uuid=n=>'00000000-0000-4000-8000-00000000000'+n;
 const action='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY';
 const hash='sha256:'+'a'.repeat(64),sessionId='sbx_dispatch_fixture';
 const db={project:'fixture',strictSecrets:true,url:'https://db.fixture.invalid',secretKey:'fixture-not-a-credential'};
 const caseScope={maintenance_id:uuid(1),preparation_receipt_sha256:hash,source_head_sha:commit,
  source_proof_sha256:hash,frozen_test_source_sha256:hash,target_source_path:'src/fixture.js',target_source_blob_sha:commit};
 const scope={owner_id:uuid(2),shift_id:uuid(3),original_work_id:'work:'+'a'.repeat(32),source_ref:'issue:fixture',
  continuity_root_id:uuid(4),continuity_head_sha256:hash,continuity_revision:1};
 const direction={...scope,event_id:uuid(5),next_qualified_action:action,prepared_frozen_ci_admission:caseScope,
  corrective_retest_required:corrective};
 const retest={attempt_id:uuid(2),attempt_number:2,retest_scope_sha256:'sha256:'+'c'.repeat(64),
  proposed_sha256:'sha256:'+'b'.repeat(64),model_response_id:'resp_test_case'};
 const identity=corrective?exactPrivateCorrectiveRetestIdentity({...scope,...caseScope,...retest}):hash;
 const retestPacket=corrective?{private_corrective_retest:retest,execution_identity_sha256:identity}:{};
 const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_SHA:commit,
  REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',REALITY_RELEASE_CONTROL_DB_PROJECT_REF:db.project,
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:action,REALITY_EXACT_PREPARED_CI_DISPATCH_ENABLED:'true',
  REALITY_SIGNED_WORKER_RELEASE_OWNER_ID:scope.owner_id,REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID:scope.shift_id,
  REALITY_EXACT_PREPARED_CI_SANDBOX_PROJECT_ID:'prj_privatefixture',REALITY_VERIFIED_VERCEL_TEAM_ID:'team_privatefixture',
  REALITY_EXACT_PREPARED_CI_SANDBOX_DISPATCH_TOKEN:'fixture dispatch not a credential',
  REALITY_EXACT_PREPARED_CI_SANDBOX_READ_TOKEN:'fixture read not a credential',
  REALITY_EXACT_PREPARED_CI_SANDBOX_STAGE_TOKEN:'fixture stage not a credential'};
 const artifact={...scope,...caseScope,
  prepared_ci_sandbox_name:(corrective?'reality-retest-':'reality-prepared-ci-')+identity.slice(7,47),
  ...(corrective?{retest_identity_sha256:identity}:{}),
  approved_runnable_commit_sha:commit,approved_runnable_artifact_sha256:hash,
  prepared_ci_sandbox_session_id:sessionId,prepared_ci_runner_proof_sha256:hash};
 const admitted={...artifact,...retestPacket,status:'EXACT_PREPARED_FROZEN_CI_INDEPENDENT_ADMISSION_VERIFIED',
  approval_request_id:uuid(6),approval_receipt_sha256:hash,independent_admission_verified:true,
  dispatch_claim_required:true,ci_provider_dispatch_authorized:false,installation_authorized:false,
  original_job_completed:false,production_changed:false};
 const workerRunId=uuid(7),leaseId=uuid(8),dispatchClaimId=uuid(9),cmdId='cmd_dispatch_fixture';
 const trace=[];
 let spent=false,loseResponse=false,swapForOriginal=false;
 const invoke=()=>executeClaimedPreparedCi({db,direction,workerRunId,leaseId,env,
  verifyRunner:async ({direction:bound})=>{
   trace.push('verify');assert.deepEqual(bound.private_corrective_retest,corrective?retest:undefined);return artifact;
  },
  openSandbox:async opts=>{
   assert.equal(opts.resume,false);
   assert.equal(opts.token,env.REALITY_EXACT_PREPARED_CI_SANDBOX_DISPATCH_TOKEN);
   return {name:artifact.prepared_ci_sandbox_name,status:'running',persistent:false,networkPolicy:'deny-all',mounts:[],
    currentSession:()=>({sessionId,networkPolicy:'deny-all',runCommand:async opts=>{
     trace.push('run');
     assert.equal(opts.detached,true);assert.equal(opts.sudo,false);assert.equal(opts.env,undefined);
     assert.equal(opts.cmd,'node');
     assert.deepEqual(opts.args,['--test','--test-reporter=tap','/vercel/sandbox/test/reality-prepared-maintenance-frozen.test.mjs']);
     if(loseResponse)throw Error('simulated unknown response');
     return {cmdId};
    }})};
  },
  // Exercise the production PostgREST client and the exact RPC allowlist;
  // only remote responses and the sandbox SDK are simulated.
  fetchImpl:async(url,request)=>{
   assert.equal(request.method,'POST');assert.equal(request.redirect,'error');
   assert.equal(request.headers.authorization,'Bearer '+db.secretKey);
   assert.ok(url.startsWith(db.url+'/rest/v1/rpc/'));
   const rpc=url.slice((db.url+'/rest/v1/rpc/').length),args=JSON.parse(request.body);
   const respond=result=>new Response(JSON.stringify(result),{status:200});

   if(rpc.startsWith('reality_resolve')){
    trace.push('admission');assert.equal(args.p_event_id,direction.event_id);
    return respond(spent?null:swapForOriginal?{...admitted,private_corrective_retest:null,execution_identity_sha256:hash}:admitted);
   }
   if(rpc.startsWith('reality_claim')){
    trace.push('claim');assert.equal(args.p_runner_session_id,sessionId);assert.equal(args.p_lease_id,leaseId);
    spent=true;
    return respond({...admitted,status:'EXACT_PREPARED_FROZEN_CI_DISPATCH_AUTHORITY_CLAIMED_ONCE',
     dispatch_claim_id:dispatchClaimId,dispatch_worker_run_id:workerRunId,
     ci_provider_dispatch_authorized:true,dispatch_attempted:false,execution_authorized:false});
   }
   assert.equal(rpc,'reality_pin_exact_prepared_ci_provider_run_v1');
   trace.push('pin');assert.equal(args.p_command_id,cmdId);assert.equal(args.p_claim_id,dispatchClaimId);
   return respond({...scope,...caseScope,...retestPacket,status:'EXACT_PREPARED_CI_PROVIDER_RUN_PINNED_AWAITING_INDEPENDENT_VERIFICATION',
    approval_request_id:uuid(6),dispatch_claim_id:dispatchClaimId,runner_session_id:sessionId,
    provider_command_id:cmdId,independent_ci_verified:false,installation_authorized:false,replay_authorized:false});
  }});
 if(corrective){
  swapForOriginal=true;
  assert.equal((await invoke()).status,'EXACT_PREPARED_CI_APPROVAL_SCOPE_MISMATCH');
  assert.deepEqual(trace,['admission']);
  swapForOriginal=false;trace.length=0;
  assert.equal(bindPreparedCiRunner(direction,{...admitted,execution_identity_sha256:hash}),null);
 }
 assert.equal((await invoke()).provider_command_pinned,true);
 assert.deepEqual(trace,['admission','verify','claim','run','pin']);
 assert.equal((await invoke()).status,'EXACT_PREPARED_CI_APPROVAL_MISSING_OR_ALREADY_CLAIMED');
 assert.deepEqual(trace,['admission','verify','claim','run','pin','admission']);
 spent=false;loseResponse=true;trace.length=0;
 assert.equal((await invoke()).status,'EXACT_PREPARED_CI_OUTCOME_UNCERTAIN_NO_REPLAY');
 assert.equal((await invoke()).status,'EXACT_PREPARED_CI_APPROVAL_MISSING_OR_ALREADY_CLAIMED');
 assert.deepEqual(trace,['admission','verify','claim','run','admission']);
});

test('corrective retest identity retains evidence and is independent of grant or runner renewal',()=>{
 const id=n=>'00000000-0000-4000-8000-00000000000'+n;
 const digest=n=>'sha256:'+n.repeat(64);
 const x={owner_id:id(1),shift_id:id(2),original_work_id:'work:'+'a'.repeat(32),
  maintenance_id:id(3),attempt_id:id(4),preparation_receipt_sha256:digest('b'),
  frozen_test_source_sha256:digest('c'),proposed_sha256:digest('d')};
 const stable=exactPrivateCorrectiveRetestIdentity(x);
 assert.match(stable,/^sha256:[a-f0-9]{64}$/);
 assert.notEqual(stable,x.preparation_receipt_sha256);
 assert.equal(exactPrivateCorrectiveRetestIdentity({...x,retest_scope_sha256:digest('e'),sandbox_session_id:'different'}),stable);
 for(const y of [{attempt_id:id(5)},{proposed_sha256:digest('f')},{owner_id:id(6)},
  {frozen_test_source_sha256:digest('e')},{shift_id:id(7)},{preparation_receipt_sha256:digest('0')}])
  assert.notEqual(exactPrivateCorrectiveRetestIdentity({...x,...y}),stable);
 assert.equal(exactPrivateCorrectiveRetestIdentity({...x,attempt_id:null}),null);
});
