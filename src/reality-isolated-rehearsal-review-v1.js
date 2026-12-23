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
