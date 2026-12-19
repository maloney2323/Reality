import {createHash} from 'node:crypto';
// This one rehearsal binds a verified saved row, not wording or approval.
const fingerprint='b0dd359e90079c7d8fae3874f18f56e61ee0f42ec3415f6ad5603e9703060076';
// Bound to the previously verified owner account; not a secret or a grant.
const scopeOwnerBinding='5e49fa57af8e123c0e5609ee51651eec0f98980574d05d3199711e5279353421';
const project='txqgqqievsttobujcsli';
const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
function rehearsalEnvironment({session,env}){
 return env.VERCEL_ENV==='preview'&&env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF===project&&
   session?.config?.url==='https://'+project+'.supabase.co'&&uuid.test(session?.user_id||'');
}
export function isolatedRehearsalReview({session,conversationId,messages,env=process.env}){
 if(!rehearsalEnvironment({session,env})||
    !uuid.test(conversationId||'')||!Array.isArray(messages))return null;
 const prefix='supabase:reality_chat_messages:';
 const matched=messages.filter(m=>m?.role==='user'&&uuid.test(m.request_id||'')&&
   m.source_ref?.startsWith(prefix)&&uuid.test(m.source_ref.slice(prefix.length))&&
   typeof m.text==='string'&&m.text.length<=6000&&createHash('sha256').update(
    [session.user_id,conversationId,m.request_id,m.source_ref,m.text].join('|')).digest('hex')===fingerprint);
 if(matched.length!==1)return null;
 return Object.freeze({...pinnedScope(),request_id:matched[0].request_id,source_ref:matched[0].source_ref});
}
export function directIsolatedRehearsalScope({session,env=process.env}){
 if(!rehearsalEnvironment({session,env})||createHash('sha256')
    .update('reality:rlt-01:scope-owner:v1|'+session.user_id).digest('hex')!==scopeOwnerBinding)return null;
 return pinnedScope();
}
function pinnedScope(){
 return Object.freeze({status:'ISOLATED_REHEARSAL_SCOPE_REVIEW_ONLY',job_id:'RLT-01',
   plan_url:'https://github.com/maloney2323/Reality/blob/31507c66c3593638b75aeddc0d93cefcda064b50/docs/reality-isolated-same-shift-rehearsal-v1.md',
   scope:'Proposed exception: one RLT-01 test shift, one original release-readiness job, and one existing signed worker lane in the current isolate. The only interruption is a lost acknowledgement in the disposable test adapter. The worker must recover the saved receipt without replay and resume the same original on the same shift.',
   finish:'Require a separately verified final Ledger receipt for the original and its outcome returned to Universe, without an operator nudge. A readiness result may be HOLD; a passing test by itself does not close the original. Duplicate delivery must not add a claim, dispatch or receipt. Stop if the exact authority expires or is revoked. No standing permission, install, live #308, production change, release promotion, provider credits or CEO activation. Execution requires a separate exact approval in Reality Chat.',
   shift_started:false,execution_authorized:false,installation_authorized:false,signed_approval_ready:false});
}

const ppfReleaseHead='98ad939d63ac8ae4fd7a2f6695ece13ff93f33d5';
export function projectIsolatedPpfReleaseEvidenceScope(){
 return Object.freeze({
  status:'ISOLATED_PPF_RELEASE_EVIDENCE_REVIEW_ONLY',review_id:'PPF-RELEASE-01',
  preview:Object.freeze({id:'dpl_DnUyWSRoxYJ5T4Tt1gL8V9VBCK8h',revision:ppfReleaseHead}),
  verifier:Object.freeze({
   repository:'maloney2323/Reality',run_id:'50180424580',attempt:1,job_id:'154751544021',
   revision:ppfReleaseHead,result_field:'conclusion'
  }),
  scope:'Read one existing isolated preview’s deployment state and one GitHub Actions job result for the same code revision. A ready preview is not an independently accepted release.',
  hold:'The hosted approval writer and a trusted release observation receipt are not yet verified. There is no action to approve on this card.',
  owner_approval_ready:false,provider_read_authorized:false,execution_authorized:false,
  installation_authorized:false,shift_started:false,model_inquiry_authorized:false,production_changed:false
 });
}
export function directIsolatedPpfReleaseEvidenceScope({session,env=process.env}={}){
 if(env.VERCEL_GIT_COMMIT_REF!=='reality/isolated-openai-governance-gateway-20261108'||
    !env.VERCEL_DEPLOYMENT_ID||!directIsolatedRehearsalScope({session,env}))return null;
 return projectIsolatedPpfReleaseEvidenceScope();
}

export function attachPpfReleaseSourceRecord(scope,record,{now=Date.now()}={}){
 const created=Date.parse(record?.ready_at),read=Date.parse(record?.read_at);
 if(scope?.status!=='ISOLATED_PPF_RELEASE_EVIDENCE_REVIEW_ONLY'||
    record?.status!=='PPF_RELEASE_SOURCE_RECORD_PENDING_APPROVAL_WIRING'||record.review_id!==scope.review_id||
    record.source_system!=='vercel-deployment'||record.provider_state!=='READY'||
    record.deployment_id!==scope.preview.id||record.revision!==scope.preview.revision||
    record.verifier_source_system!=='github-actions'||record.repository!==scope.verifier.repository||
    record.run_id!==scope.verifier.run_id||record.run_attempt!==scope.verifier.attempt||record.job_id!==scope.verifier.job_id||
    !/^sha256:[a-f0-9]{64}$/.test(record.scope_fingerprint||'')||
    !Number.isFinite(created)||!Number.isFinite(read)||!Number.isFinite(now)||created>read||read>now||
    record.read_only!==true||
    ['owner_approval_ready','source_read_authorized','model_inquiry_authorized','execution_authorized',
     'installation_authorized','shift_started','production_changed'].some(key=>record[key]!==false))return null;
 return Object.freeze({...scope,release_record:Object.freeze({
  deployment_id:record.deployment_id,revision:record.revision,provider_state:record.provider_state,
  ready_at:record.ready_at,read_at:record.read_at,scope_fingerprint:record.scope_fingerprint
 }),hold:'The exact read is pinned to this saved release record. The hosted approval and verifier handoff are not ready. Nothing can be approved on this card.'});
}

export async function readIsolatedPpfReleaseEvidenceScope({session,db,call,env=process.env}={}){
 const scope=directIsolatedPpfReleaseEvidenceScope({session,env});
 if(!scope||db?.strictSecrets!==true||db.project!==project||db.url!==session.config.url||!db.secretKey||
    typeof call!=='function')return null;
 const record=await call(db,'reality_read_isolate_ppf_release_source_review_v1',{
  p_owner:session.user_id,p_review:scope.review_id
 },{timeoutMs:4000});
 return attachPpfReleaseSourceRecord(scope,record);
}

const historicalReviewId='PPF-SOURCES';
const refSha=/^[a-f0-9]{40}$/;
const proofSha=/^sha256:[a-f0-9]{64}$/;
const exactWork=/^work:[a-f0-9]{32}$/;
const repositoryName=/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/;
const numericProviderId=/^[1-9][0-9]{0,19}$/;
const historicalHold=Object.freeze({
 status:'EXACT_HISTORICAL_PPF_SOURCE_TRANSPORT_UNAVAILABLE',
 owner_approval_ready:false,provider_read_authorized:false,source_read_authorized:false,
 model_inquiry_authorized:false,execution_authorized:false,installation_authorized:false,
 shift_started:false,production_changed:false,approval_recorded:false
});

// A private, server-staged review manifest describes an exact source pair.
// It grants nothing. The review remains held because this isolate has no
// approved transport for a historical obligation in the separate benchmark.
export function readIsolatedPpfHistoricalSourceReview({session,env=process.env,now=Date.now}={}){
 if(!rehearsalEnvironment({session,env})||
    env.VERCEL_GIT_COMMIT_REF!=='reality/isolated-openai-governance-gateway-20261108'||
    !env.VERCEL_DEPLOYMENT_ID||!refSha.test(env.VERCEL_GIT_COMMIT_SHA??'')||
    env.REALITY_ISOLATE_CEO_REVIEW_REHEARSAL)return null;
 let m;
 try{
  const raw=env.REALITY_ISOLATE_PPF_HISTORICAL_SOURCE_REVIEW;
  if(typeof raw!=='string'||raw.length>4096)return null;
  m=JSON.parse(raw);
 }catch{return null;}
 const ledger=m?.ledger,git=m?.outcome;
 const staged=Date.parse(m?.staged_at),expires=Date.parse(m?.review_expires_at),
  obligation=Date.parse(ledger?.obligation_recorded_at),review=Date.parse(ledger?.source_review_recorded_at),
  outcome=Date.parse(git?.earliest_outcome_at),stamp=now();
 if(m?.schema!=='reality-ppf-historical-source-review-v1'||m.owner_id!==session.user_id||
  m.preview_revision!==env.VERCEL_GIT_COMMIT_SHA||m.preview_deployment_id!==env.VERCEL_DEPLOYMENT_ID||
  ![staged,expires,obligation,review,outcome,stamp].every(Number.isFinite)||
  obligation>review||review>=outcome||outcome>staged||staged>stamp||expires<=stamp||
  expires-staged>48*60*60*1000||ledger?.source_system!=='reality-continuity-ledger'||
  ledger.project!=='continuity-benchmark'||!exactWork.test(ledger.original_work_id??'')||
  !uuid.test(ledger.source_review_attempt_id??'')||!proofSha.test(ledger.source_proof_sha256??'')||
  git?.source_system!=='github-actions'||!repositoryName.test(git.repository??'')||
  typeof ledger.source_ref!=='string'||ledger.source_ref.length>300||
  !ledger.source_ref.startsWith('https://github.com/'+git.repository+'/issues/')||
  !numericProviderId.test(ledger.source_ref.slice(('https://github.com/'+git.repository+'/issues/').length))||
  typeof git.run_id!=='string'||typeof git.job_id!=='string'||
  !numericProviderId.test(git.run_id)||!numericProviderId.test(git.job_id)||
  !Number.isSafeInteger(git.run_attempt)||git.run_attempt<1||
  !refSha.test(git.revision??''))return null;
 const ledgerScope=Object.freeze({
  source_system:'reality-continuity-ledger',operation:'READ_PRE_OUTCOME_OBLIGATION_AND_SOURCE_REVIEW',
  original_work_id:ledger.original_work_id,source_review_attempt_id:ledger.source_review_attempt_id,
  source_proof_sha256:ledger.source_proof_sha256,source_ref:ledger.source_ref,
  obligation_recorded_at:ledger.obligation_recorded_at,source_review_recorded_at:ledger.source_review_recorded_at,
  may_read_settlement_as_original:false,may_replay_original:false
 });
 const outcomeScope=Object.freeze({
  source_system:'github-actions',operation:'READ_EXACT_JOB_ACCEPTANCE',settlement_verified:false,repository:git.repository,
  run_id:git.run_id,run_attempt:git.run_attempt,job_id:git.job_id,revision:git.revision
 });
 const scope_fingerprint='sha256:'+createHash('sha256').update(JSON.stringify([
  'reality-ppf-historical-source-review-v1',historicalReviewId,session.user_id,
  m.preview_revision,m.preview_deployment_id,m.staged_at,m.review_expires_at,ledgerScope,outcomeScope
 ])).digest('hex');
 return Object.freeze({...historicalHold,review_id:historicalReviewId,scope_fingerprint,
  ledger_scope:ledgerScope,outcome_scope:outcomeScope,review_expires_at:m.review_expires_at});
}

export function holdIsolatedPpfHistoricalSourceConsent({session,body,env=process.env,now=Date.now}={}){
 if(!body||Object.keys(body).sort().join(',')!=='action,scope_fingerprint'||
  !['inspect','approve','read','revoke'].includes(body.action))return null;
 const scope=readIsolatedPpfHistoricalSourceReview({session,env,now});
 if(!scope||body.scope_fingerprint!==scope.scope_fingerprint)return null;
 // Do not write a grant, dispatch either reader, or convert an attempted
 // approval to a recorded authorization with incomplete source transport.
 return Object.freeze({...historicalHold,review_id:scope.review_id,scope_fingerprint:scope.scope_fingerprint});
}
