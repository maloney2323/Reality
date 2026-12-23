import {readFreshEmployeeInquirySource,validateStandaloneUniverseDecision} from './reality-dynamic-employee-inquiry-worker-v1.js';
import {bindFundedDiscoveryPorts} from './bind-funded-discovery-ports.mjs';
import {bindExactWorkVerifierDispatch} from './reality-exact-work-verifier-dispatch-v1.mjs';
import {bindFundedWorkAdaptive} from './bind-funded-work-adaptive.mjs';
import {bindCollectiveWorkPpf} from './run-collective-work-ppf.mjs';
import {exactWorkFundedCapability} from './reality-isolate-work-backlog-batch-consent-v1.js';
import {inspectSignalIntegrity} from './reality-governed-fragmented-signal-cleaner-v0.1.js';
import {bindIsolatedApprovedWorkBatchQueue} from './reality-isolated-approved-work-batch-queue-v1.js';
import {bindVerifiedWorkArchiveQueue} from './bind-verified-work-archive-queue.mjs';
import {bindIsolateWorkTransportProbe} from './reality-isolate-work-transport-probe-v1.mjs';
import {bindIsolatedEmployeeSaveContinuation} from './reality-isolated-employee-save-continuation-v1.js';
import {bindIsolatedExactEmployeeDelivery} from './reality-isolated-exact-employee-delivery-v1.js';
import {bindIsolateGitHubDiscoveryIntake,GITHUB_COLLECTION} from './reality-isolate-github-discovery-intake-v1.js';
import {bindPpfOpenAiTrial,readPpfOpenAiTrial,githubTrialSourceExclusive} from './reality-isolate-ppf-openai-trial-v1.js';
import {scheduleOneStandingCapability} from './reality-capability-role-schedule-worker-v1.js';
import {advanceExactStandingCapabilityInquiry} from './reality-standing-scheduled-capability-inquiry-v1.js';
import {shiftRpc} from './reality-governed-shift-boundary-v1.js';
import {dispatchGovernedStandingCapabilityInquiry,queueGovernedStandingScheduleCommit,stimulateStandaloneUniverse} from './reality-governed-auto-trigger-v1.0.js';
import {bindIsolatedExactOperationLedger} from './reality-isolated-exact-operation-ledger-v1.js';
import {privateChatConfig} from './reality-private-chat-auth-v0.1.js';
import {resolvePrivateConversationDatabase} from './reality-private-chat-store-v0.1.js';
import {bindCalendarEvidenceQueue,bindCalendarUniverseInquiry} from './reality-calendar-evidence-queue-binding-v1.js';
import {bindExternalUniverseEvidenceQueue,EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from './reality-external-universe-inquiry-queue-v1.js';
import {reviewExactEmployeeInquiry,selectStandaloneUniverseEvidence,reviewVerifierRecheck,reviewStandaloneUniverseDraft} from './reality-model-gateway-v0.1.js';

const isolate='txqgqqievsttobujcsli';
const branch='reality/isolated-openai-governance-gateway-20261108';
const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const calendarPhases=new Set(['read','enqueue','lease','access','commit','dispatch','ack','cursor_expired']);
const phases=new Set(['claim','read','record','fresh_reserve','fresh_current','fresh_access','fresh_commit']);


function bindCalendarIsolateLedger({env,fetchImpl,readDatabase,unavailable}){
 let config;
 try{config=JSON.parse(env.REALITY_ISOLATE_EXTERNAL_UNIVERSE_DELIVERY||'{}')}catch{throw unavailable()}
 const {owner,channel,attestation}=config??{};
 if(!uuid.test(owner??'')||!uuid.test(channel??'')||!(/^[0-9a-f]{64}$/).test(attestation??''))throw unavailable();
 const auth=privateChatConfig(env);
 const db=readDatabase({user_id:owner,config:auth},env);
 if(db?.strictSecrets!==true||db.project!==isolate||db.url!==auth.url||!db.secretKey)throw unavailable();
 const callLedger=async(path,phase,payload)=>{
  const response=await fetchImpl(auth.url+'/rest/v1/rpc/reality_isolate_external_universe_delivery_v1',{
   method:'POST',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(6500),
   headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
   body:JSON.stringify({p_capability:attestation,p_channel:channel,p_owner:owner,p_path:path,p_phase:phase,p_payload:payload})
  });
  if(!response?.ok)throw Error('ISOLATED_EXTERNAL_UNIVERSE_LEDGER_UNAVAILABLE');
  return response.json();
 };
 return {owner,channel,callLedger};
}
function boundCalendarUniverse({env,fetchImpl,now,readDatabase,unavailable,connection}){
 const {owner,channel,callLedger}=connection??bindCalendarIsolateLedger({env,fetchImpl,readDatabase,unavailable});

 // A dedicated, short-lived credential for this consented watch is optional.
 // Never fall back to a generic Google credential or a calendar selected by the model.
 let calendarAccess;
 try{calendarAccess=JSON.parse(env.REALITY_ISOLATE_CALENDAR_EXACT_ACCESS||'null')}catch{throw unavailable()}
 const readScopedProviderAccess=calendarAccess?.owner_id===owner&&calendarAccess.channel_id===channel&&
  uuid.test(calendarAccess.connection_id??'')&&/^sha256:[a-f0-9]{64}$/.test(calendarAccess.channel_revision??'')&&
  typeof calendarAccess.calendar_id==='string'&&calendarAccess.calendar_id.length>0&&calendarAccess.calendar_id.length<=512&&
  calendarAccess.calendar_id!=='primary'&&!/[/?#\\\x00-\x1f\x7f]/.test(calendarAccess.calendar_id)&&
  !['.','..'].includes(calendarAccess.calendar_id)&&typeof calendarAccess.access_token==='string'&&
  calendarAccess.access_token.length>0&&calendarAccess.access_token.length<=4096&&
  calendarAccess.scope==='https://www.googleapis.com/auth/calendar.events.readonly'&&
  Date.parse(calendarAccess.expires_at)>now()?async(op,provider_event_id)=>{
   if(op.owner_id!==owner||op.channel_id!==channel||op.connection_id!==calendarAccess.connection_id||
      op.channel_revision!==calendarAccess.channel_revision||Date.parse(calendarAccess.expires_at)<=now())return null;
   return {...op,status:'CURRENT_OWNER_CALENDAR_EXACT_READ_ACCESS',provider_event_id,
    calendar_id:calendarAccess.calendar_id,access_token:calendarAccess.access_token,scope:calendarAccess.scope,
    read_only:true,execution_authorized:false,external_actions_authorized:false,installation_authorized:false,production_changed:false};
  }:undefined;
 const invokeLedger=(phase,payload)=>{
  if(!phases.has(phase)||payload?.owner_id!==owner||!uuid.test(payload?.event_id??'')||
   !calendarSource(payload.source_ref))return null;
  return callLedger('universe',phase,payload);
 };
 return {...bindCalendarUniverseInquiry({invokeLedger,now,fetchImpl,readScopedProviderAccess}),owner};
}
const calendarSource=source=>typeof source==='string'&&/^provider:google-calendar:[a-f0-9]{64}$/.test(source);

// Isolate-only, pre-authorized transport. Ingress and readers have separate
// bindings; neither configures a watch, creates consent, or approves work.
export async function configureIsolatedExternalUniverse({
 mode='universe',env=process.env,fetchImpl=fetch,now=Date.now,makeQueue,draftReviewer,readDatabase=resolvePrivateConversationDatabase
}={}){
 const unavailable=()=>Error('ISOLATED_EXTERNAL_UNIVERSE_NOT_CONFIGURED');
 const calendarIngress=mode==='calendar';
 const githubConfigured=githubTrialSourceExclusive(env);
 if(githubConfigured&&calendarIngress)throw unavailable();
 const trial=calendarIngress?null:readPpfOpenAiTrial(env);
 if(githubConfigured&&!trial)throw unavailable();
 const exactEmployeeCheckpointOnly=env.REALITY_ISOLATE_EXACT_EMPLOYEE_REVIEW==='1';
 const independentlyAdmitWork=env.REALITY_ISOLATE_SHARED_WORK_EVIDENCE_ONLY==='1';
 if(env.REALITY_ISOLATE_SHARED_WORK_EVIDENCE_ONLY!==undefined&&
   (!independentlyAdmitWork||!exactEmployeeCheckpointOnly||!githubConfigured||!trial||calendarIngress))throw unavailable();
 if(exactEmployeeCheckpointOnly&&(calendarIngress||((githubConfigured||trial)&&!independentlyAdmitWork)||
  !env.REALITY_ISOLATE_EXACT_EMPLOYEE_DELIVERY||env.REALITY_ISOLATE_EXTERNAL_UNIVERSE_DELIVERY||
  env.REALITY_ISOLATE_EXACT_RELEASE_OBSERVATION||env.REALITY_ISOLATE_EXACT_BUSINESS_OBSERVATION))
  throw unavailable();
 if(env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!==branch||
    env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==isolate||!env.VERCEL_DEPLOYMENT_ID||
    (!calendarIngress&&(mode!=='universe'||(!exactEmployeeCheckpointOnly&&!trial&&!env.REALITY_STANDALONE_OPENAI_API_KEY)))||env.REALITY_ISOLATE_CEO_REVIEW_REHEARSAL)throw unavailable();
 const employeeRaw=calendarIngress?null:env.REALITY_ISOLATE_EXACT_EMPLOYEE_DELIVERY;
 // The first restricted GitHub run must not expose the employee lane.
 if(trial&&employeeRaw!=null&&!independentlyAdmitWork)throw unavailable();
 const trialCalls=trial?bindPpfOpenAiTrial({trial,owner:trial.owner,lane:'universe',fetchImpl,
  db:readDatabase({user_id:trial.owner,config:privateChatConfig(env)},env)}):null;
 const checkpointOnlyHost=exactEmployeeCheckpointOnly&&!independentlyAdmitWork;
 const modelCalls=checkpointOnlyHost?null:(trialCalls??{apiKey:env.REALITY_STANDALONE_OPENAI_API_KEY,fetchImpl});
 const createQueue=async()=>makeQueue?makeQueue():new (await import('@vercel/queue')).QueueClient();
 if(!calendarIngress&&(githubConfigured||employeeRaw!=null||env.REALITY_ISOLATE_EXACT_RELEASE_OBSERVATION!=null||
     env.REALITY_ISOLATE_EXACT_BUSINESS_OBSERVATION!=null)){
  // The single queue may serve two separately authorized source families.
  // A Calendar locator never enters an exact business/release broker, nor
  // can a business locator borrow a watch or its fresh-read credential.
  let calendar=null;
  if(env.REALITY_ISOLATE_EXTERNAL_UNIVERSE_DELIVERY){
   try{calendar=boundCalendarUniverse({env,fetchImpl,now,readDatabase,unavailable});
    if(trial&&calendar.owner!==trial.owner)calendar=null;}
   catch{ /* A broken watch does not authorize fallback or disable disjoint exact work. */ }
  }
  if(trial&&env.REALITY_ISOLATE_EXACT_RELEASE_OBSERVATION!=null)throw unavailable();
  const bindings=[];
  for(const [raw,business] of [[env.REALITY_ISOLATE_EXACT_RELEASE_OBSERVATION,false],
                              [env.REALITY_ISOLATE_EXACT_BUSINESS_OBSERVATION,true]]){
   if(raw==null)continue;
   let configured;
   try{configured=JSON.parse(raw)}catch{throw unavailable()}
   const entries=Array.isArray(configured)?configured:[configured];
   if(!entries.length)throw unavailable();
   for(const entry of entries){
    if(!entry||(business?
      typeof entry.source_system!=='string'||['reality-release','google-calendar'].includes(entry.source_system):
      entry.source_system!=null&&entry.source_system!=='reality-release'))throw unavailable();
    bindings.push(entry);
   }
  }
  if((!githubConfigured&&employeeRaw==null&&bindings.length===0)||bindings.length>16)throw unavailable();
  const auth=privateChatConfig(env);
  const queue=await createQueue();
  let employee=null,employeeSaveContinuation,approvedWorkBatch,workTransportProbe,runFundedDiscovery;
  if(employeeRaw!=null){
   let config;
   try{config=JSON.parse(employeeRaw)}catch{throw unavailable()}
   if(!uuid.test(config?.owner??'')||(independentlyAdmitWork&&config.owner!==trial.owner))throw unavailable();
   const employeeDb=readDatabase({user_id:config.owner,config:auth},env);
   employee=bindIsolatedExactEmployeeDelivery({config,auth,fetchImpl,now,queue,db:employeeDb});
   if(!employee)throw unavailable();
   if(env.REALITY_ISOLATE_SIGNED_WORK_BATCH_QUEUE==='1'){
    if(!exactEmployeeCheckpointOnly||!uuid.test(config.owner))throw unavailable();
    const prepareApprovedArchive=bindVerifiedWorkArchiveQueue({env,owner:config.owner,db:employeeDb,fetchImpl,now});
    const capability=exactWorkFundedCapability(env);
    // Releasing read-only discovery does not require a Work/shift or
    // independent verification binding. Never release a first-pass-only card.
    const fundedEnabled=env.REALITY_ISOLATE_FUNDED_WORK_ADAPTIVE_READY==='1';
    // Reuse the server-validated isolated trial credential binding, not its
    // fixed GitHub budget or a generic Preview project credential.
    const workKey=trial?.key,providerProject=trial?.providerProject??null;
    const fundedRpc=async(rpc,body)=>{
     const response=await fetchImpl(employeeDb.url+'/rest/v1/rpc/'+rpc,{
      method:'POST',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(4500),
      headers:{apikey:employeeDb.secretKey,authorization:'Bearer '+employeeDb.secretKey,'content-type':'application/json'},
      body:JSON.stringify(body)});
     if(!response?.ok)throw Error('EXACT_FUNDED_WORK_NATIVE_GATE_UNAVAILABLE');
     return response.json();
    };
    // Full Work is opt-in only after the separately controlled verifier
    // receiver and authoritative source are configured and qualified.
    const fullWork=env.REALITY_ISOLATE_FUNDED_WORK_QUALIFICATION_READY==='1';
    // These are deployment operator settings. Sources/targets from the
    // application cannot choose a remote deployment, origin, or authority.
    let verifierProfile=null;
    if(fullWork){
     try {
      const configured=JSON.parse(env.REALITY_ISOLATE_FUNDED_WORK_VERIFIER_DISPATCH_PROFILE??'null');
      if(configured?.environment==='preview'&&configured.owner_id===config.owner&&
       configured.work_deployment_id===env.VERCEL_DEPLOYMENT_ID&&
       configured.verifier_deployment_id!==env.VERCEL_DEPLOYMENT_ID&&
       env.VERCEL_OIDC_TOKEN&&env.VERCEL_URL)verifierProfile=Object.freeze({...configured,
        work_origin:'https://'+env.VERCEL_URL,ledger_origin:employeeDb.url});
     }catch{}
    }
    let certified=null;
    const resolveVerifier=async()=>{
     if(!verifierProfile)return null;
     if(certified?.until>now())return certified.bind;
     // Use the exact prerelease challenge already sealed into the signed
     // native source policy. A new nonce would produce a different receipt.
     const proof=verifierProfile.verified_transport;
     if(!proof)return null;
     const bind=bindExactWorkVerifierDispatch({profile:verifierProfile,verifiedTransport:proof,now,fetchImpl,
      getVercelOidcToken:()=>env.VERCEL_OIDC_TOKEN,
      invokeIssuer:p=>fundedRpc('reality_request_exact_work_verifier_scope_v1',p)});
     if(bind)certified={bind,until:Math.min(Date.parse(verifierProfile.expires_at),now()+60000)};
     return bind;
    };
    const requestExistingIndependentReview=verifierProfile?async request=>{
     const dispatch=await resolveVerifier();
     return dispatch?dispatch(request):{status:'WAITING_FOR_SEPARATE_SOURCE',execution_authorized:false,independently_verified:false};
    }:null;
    const checkOutputPolicy=async s=>{
     if(!fullWork)return true;
     if(!requestExistingIndependentReview||s.owner_id!==verifierProfile.owner_id||
      s.inventory_sha256!==verifierProfile.inventory_sha256||s.deployment_id!==verifierProfile.work_deployment_id)return false;
     const {p_capability_sha256,...locator}=workLocator(s);
     const p=await fundedRpc('reality_read_current_funded_work_output_policy_v1',locator);
     return p?.status==='FUNDED_WORK_OUTPUT_POLICY_CURRENT'&&p.source_ref===verifierProfile.source_ref&&
      p.receipt_sha256===verifierProfile.readiness_sha256&&
      p.execution_authorized===false&&p.independently_qualified===false&&Date.parse(p.expires_at)>now()&&
      Boolean(await resolveVerifier());
    };
    const workLocator=w=>({p_owner:w.owner_id,p_inventory:w.inventory_sha256,p_deployment:w.deployment_id,
     p_approval:w.approval_receipt_sha256??null,p_capability_sha256:capability.digest});
    const investigate=capability&&fundedEnabled&&(!fullWork||requestExistingIndependentReview)&&bindCollectiveWorkPpf({
     existingPpfReview:reviewExactEmployeeInquiry,inspect:inspectSignalIntegrity,validateDecision:validateStandaloneUniverseDecision,apiKey:workKey,providerProject,fetchImpl,
     readNativeSnapshot:s=>fundedRpc('reality_read_funded_work_collective_snapshot_v1',workLocator(s)),
     invokeRoutedPermit:p=>fundedRpc('reality_exact_routed_work_collective_permit_v1',p)
    });
    const funded=investigate?{
     resolve:async w=>{
      const scope=await fundedRpc('reality_read_current_funded_work_wake_v1',{
       ...workLocator(w),p_fingerprint:w.approval_fingerprint??null});
      if(scope?.status!=='CURRENT_FUNDED_WORK_WAKE'||scope.execution_authorized!==false||
         !uuid.test(scope.trial_id??'')||
         (w.approval_receipt_sha256!=null&&scope.approval_receipt_sha256!==w.approval_receipt_sha256))return null;
      if(!await checkOutputPolicy(scope))return null;
      return scope;
     },
     investigate:w=>investigate({...w,capability:capability.capability}),
     save:(w,result)=>fundedRpc('reality_record_collective_work_advisory_v1',{...workLocator(w),p_result:result})
    }:null;
    const discoveryPorts=funded&&bindFundedDiscoveryPorts({invokeNative:fundedRpc,now,
     readProvider:ref=>readFreshEmployeeInquirySource(ref,{fetchImpl})});
    const adaptive=discoveryPorts&&bindFundedWorkAdaptive({
     discoveryOnly:!fullWork,stagePreShiftTarget:employee.stagePreShiftTarget,requestExistingIndependentReview,
     stimulate:stimulateStandaloneUniverse,apiKey:workKey,providerProject,fetchImpl,now,
     readFundedClaim:(scope,delivery)=>discoveryPorts.readClaim(workLocator(scope),delivery),
     ledgerPorts:x=>discoveryPorts.ports({...x,locator:workLocator(x.scope)}),
     selectExisting:selectStandaloneUniverseEvidence,reviewExisting:reviewExactEmployeeInquiry,reviewDraftExisting:reviewStandaloneUniverseDraft,
     invokePermit:p=>fundedRpc('reality_exact_work_member_context_permit_v1',p)
    });
    // A missing funded binding disables this lane, not the queue itself.
    // Do not expose legacy batch dispatch while funded discovery is expected.
    const canRunFundedDiscovery=Boolean(adaptive&&prepareApprovedArchive);
    if(canRunFundedDiscovery)runFundedDiscovery=async delivery=>{
     const resolved=await fundedRpc('reality_read_funded_discovery_event_scope_v1',{
      p_owner:delivery.owner_id,p_event:delivery.event_id,p_evidence:delivery.evidence_receipt_sha256,
      p_deployment:env.VERCEL_DEPLOYMENT_ID,p_capability_sha256:capability.digest});
     if(resolved?.status!=='CURRENT_FUNDED_WORK_WAKE'||resolved.execution_authorized!==false||
      resolved.owner_id!==config.owner||resolved.owner_id!==delivery.owner_id||resolved.deployment_id!==env.VERCEL_DEPLOYMENT_ID)
      return null;
     if(!await checkOutputPolicy(resolved))return null;
     return adaptive({scope:{...resolved,capability:capability.capability},delivery});
    };

    if(prepareApprovedArchive&&(!fundedEnabled||canRunFundedDiscovery))approvedWorkBatch=bindIsolatedApprovedWorkBatchQueue({owner:config.owner,preview:env.VERCEL_DEPLOYMENT_ID,queue,
     prepareApprovedArchive,funded,publishOriginal:employee.publish,readNotices:async wake=>{
      const response=await fetchImpl(employeeDb.url+'/rest/v1/rpc/reality_read_approved_archived_work_notices_v1',{
       method:'POST',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(3500),
       headers:{apikey:employeeDb.secretKey,authorization:'Bearer '+employeeDb.secretKey,'content-type':'application/json'},
       body:JSON.stringify({p_owner:wake.owner_id,p_inventory:wake.inventory_sha256,p_deployment:wake.deployment_id,
        p_approval:wake.approval_receipt_sha256,p_after_event:wake.after_event})
      });
      if(!response?.ok)throw Error('EXACT_WORK_BATCH_NOTICE_PAGE_UNAVAILABLE');
      return response.json();
     }});
    if(!fundedEnabled&&env.REALITY_ISOLATE_EXACT_ARCHIVE_HANDOFF==='1'&&!approvedWorkBatch)throw unavailable();
    if(env.REALITY_ISOLATE_WORK_QUEUE_PROBE==='1')
     workTransportProbe=bindIsolateWorkTransportProbe({env,config,db:employeeDb,queue,fetchImpl,now})??undefined;
   }
   if(!exactEmployeeCheckpointOnly&&config.queue_first_save===true) employeeSaveContinuation=bindIsolatedEmployeeSaveContinuation({
    queue,invokeIntent:employee.invokeSave,publishExisting:employee.publish
   });
  }
  const byEvent=new Map();
  const standingByOwner=new Map();
  const standingByEvent=new Map();
  // A later observation can reuse verified experience without rotating the
  // first observation out of the host. No notice can add or widen a binding.
  for(const exact of bindings){
   if(exact?.source_ref===GITHUB_COLLECTION||!uuid.test(exact?.owner??'')||!uuid.test(exact?.event??'')||
      (trial&&(exact.owner!==trial.owner||exact.standing_capability_inquiry===true)))throw unavailable();
   const key=exact.owner+':'+exact.event;
   if(byEvent.has(key))throw unavailable();
   const db=readDatabase({user_id:exact.owner,config:auth},env);
   const bound=bindIsolatedExactOperationLedger({config:exact,auth,db,fetchImpl,now});
   if(!bound)throw unavailable();
   byEvent.set(key,bound);
   if(typeof exact.source_system==='string'&&exact.source_system!=='reality-release'&&exact.standing_capability_inquiry===true){
    const expires=Date.parse(exact.expires_at);
    standingByEvent.set(key,{db,expires,source_ref:exact.source_ref,receipt:exact.receipt,revision:exact.scope_revision});
    if(!standingByOwner.has(exact.owner)||standingByOwner.get(exact.owner).expires<expires)
     standingByOwner.set(exact.owner,{db,expires});
   }
  }
  const invokeLedger=(phase,payload)=>{
   if(!uuid.test(payload?.owner_id??'')||!uuid.test(payload?.event_id??''))return null;
   if(calendarSource(payload.source_ref))return calendar?calendar.invokeLedger(phase,payload):null;
   if(payload.source_ref===GITHUB_COLLECTION)return githubEvidenceIntake?.invokeLedger(phase,payload)??null;
   const locator=payload.kind==='VERIFIED_VERDICT_CORRECTION'?payload.affected_event_id:payload.event_id;
   if(!uuid.test(locator??''))return null;
   const bound=byEvent.get(payload.owner_id+':'+locator);
   return bound?bound(phase,payload):employee?.(phase,payload)??null;
  };
  const githubEvidenceIntake=githubConfigured?bindIsolateGitHubDiscoveryIntake({trial,queue,fetchImpl,now,
   db:readDatabase({user_id:trial.owner,config:auth},env)}):undefined;
  if(githubConfigured&&!githubEvidenceIntake)throw unavailable();
  // An opt-in reviewer uses the existing trial meter and can see only the
  // admitted inquiry. The exact native allowance is checked before any review.
  const hostedDraftReview=env.REALITY_ISOLATE_PPF_DRAFT_REVIEW==='1'&&Boolean(trialCalls);
  const reviewIsCurrent=async request=>{
   if(!hostedDraftReview)return false;
   const current=await githubEvidenceIntake.invokeLedger('reconsider_ready',request);
   return current?.status==='UNIVERSE_DRAFT_REVIEW_CURRENT'&&current.event_id===request.event_id&&
    current.owner_id===request.owner_id&&current.claim_id===request.claim_id&&
    current.basis_sha256===request.basis_sha256&&Date.parse(current.expires_at)>now();
  };
  const admitReasoning=githubEvidenceIntake?request=>
   request.source_ref!==GITHUB_COLLECTION||reviewIsCurrent(request):undefined;
  const draftReview=githubEvidenceIntake&&(hostedDraftReview||typeof draftReviewer==='function')?{
   review:async(input,request)=>{
    if(input.scope.source_ref!==GITHUB_COLLECTION)return {status:'RETAIN'};
    if(!hostedDraftReview)return draftReviewer(input);
    if(!await reviewIsCurrent(request))return {status:'UNCERTAIN'};
    return reviewStandaloneUniverseDraft({evidence:input.evidence,proposal:input.proposal,...trialCalls});
   },
   claim:request=>githubEvidenceIntake.invokeLedger('reconsider_claim',request),
   current:async request=>{
    const value=await githubEvidenceIntake.invokeLedger('reconsider_current',request);
    return value?.status==='UNIVERSE_RECONSIDERATION_CURRENT'&&value.owner_id===request.owner_id&&
     value.event_id===request.event_id&&value.claim_id===request.claim_id&&value.basis_sha256===request.basis_sha256&&
     value.rejection_sha256===request.rejection_sha256&&value.objection_sha256===request.objection_sha256&&
     value.reconsideration_receipt_sha256===request.reconsideration_receipt_sha256;
   }
  }:undefined;
  const lookupStandingDb=owner=>{
   const binding=standingByOwner.get(owner);
   return binding&&binding.expires>now()?binding.db:undefined;
  };
  const invokeIntent=async (phase,fields)=>{
   const db=lookupStandingDb(fields.owner_id);
   if(!db)return {status:'EXACT_STANDING_SCHEDULE_INTENT_HELD',original_job_created:false,
    verified_current_gap:false,execution_authorized:false,installation_authorized:false,production_changed:false};
   return shiftRpc(db,'reality_exact_standing_schedule_intent_v1',{p_operation:phase,p_request:fields},{fetchImpl});
  };
  const lookupStandingParent=parent=>{
   if(parent?.kind!=='EXTERNAL_BUSINESS_OBSERVATION'||Object.keys(parent).length!==5)return undefined;
   const binding=standingByEvent.get(parent.owner_id+':'+parent.event_id);
   if(!binding||binding.expires<=now()||binding.source_ref!==parent.source_ref||
      binding.receipt!==parent.evidence_receipt_sha256)return undefined;
   return binding;
  };
  const standingInquiry=standingByOwner.size?{
   admitsOwner:owner=>Boolean(lookupStandingDb(owner)),
   invokeIntent,
   readOriginalParent:delivery=>invokeLedger('standing_recover',delivery),
   async produceForOriginalParent(parent){
    const binding=lookupStandingParent(parent);
    if(!binding)return null;
    const result=await scheduleOneStandingCapability({db:binding.db,env,fetchImpl,
     claimRpc:'reality_exact_standing_schedule_intent_v1',
     call:async (db,rpc,args,options)=>{
      if(rpc!=='reality_exact_standing_schedule_intent_v1')return shiftRpc(db,rpc,args,options);
      if(Object.keys(args).length!==0)throw Error('EXACT_STANDING_PARENT_ARGUMENTS_REQUIRED');
      return shiftRpc(db,rpc,{p_operation:'reserve_parent',p_request:{
       ...parent,scope_revision:binding.revision
      }},options);
     },
     queueStandingSchedule:proposal=>queueStandingSchedule(proposal,{originalParent:parent})});
    if(result?.status==='STANDING_SCHEDULE_COMMIT_UNCONFIRMED')
     throw Error('STANDING_SCHEDULE_INTENT_PUBLICATION_UNCONFIRMED');
    return result;
   },
   publishInquiry:schedule=>publishStandingInquiry(schedule),
   async invokeLedger(phase,fields){
    const db=lookupStandingDb(fields.owner_id);
    if(!db)return {...fields,status:'EXACT_STANDING_INQUIRY_HELD',original_job_created:false,
     verified_current_gap:false,execution_authorized:false,installation_authorized:false,production_changed:false};
    return shiftRpc(db,'reality_exact_standing_capability_inquiry_v1',{p_operation:phase,p_payload:fields},{fetchImpl});
   },
   run({scope,broker}){
    return advanceExactStandingCapabilityInquiry({scope,broker,db:lookupStandingDb(scope.owner_id),env,fetchImpl});
   }
  }:undefined;
  const publishStandingInquiry=async schedule=>{
   const db=lookupStandingDb(schedule?.owner_id);
   if(!db)return {status:'STANDING_INQUIRY_NOT_ADMITTED',execution_authorized:false};
   return dispatchGovernedStandingCapabilityInquiry({schedule,
    readExactSchedule:locator=>shiftRpc(db,'reality_prepare_exact_standing_capability_inquiry_v1',{
     p_owner_id:locator.owner_id,p_claim_id:locator.claim_id,p_evidence_fingerprint:locator.evidence_fingerprint
    },{fetchImpl}),
    publish:(notice,options)=>queue.send(EXTERNAL_UNIVERSE_EVIDENCE_TOPIC,notice,options)
   });
  };
  const queueStandingSchedule=(proposal,{originalParent}={})=>queueGovernedStandingScheduleCommit({proposal,invokeIntent,
   ...(originalParent?{stageOriginalParent:async exactProposal=>{
    if(originalParent.owner_id!==exactProposal.p_owner_id)return null;
    const binding=lookupStandingParent(originalParent);
    if(!binding)return null;
    const bound=await shiftRpc(binding.db,'reality_exact_standing_schedule_intent_v1',{
     p_operation:'stage_bound',p_request:{...originalParent,proposal:exactProposal}
    },{fetchImpl});
    if(bound?.parent_event_id!==originalParent.event_id||
     bound?.parent_evidence_receipt_sha256!==originalParent.evidence_receipt_sha256)return null;
    return bound;
   }}:{}),
   publish:(notice,options)=>queue.send(EXTERNAL_UNIVERSE_EVIDENCE_TOPIC,notice,options)
  });
  const enqueueEmployeeSave=employeeSaveContinuation?async (input,cap)=>{
   const prepared=await employee.invokeSave('prepare',input,cap);
   if(!['EMPLOYEE_SAVE_PREPARED','EMPLOYEE_SAVE_COMMITTED'].includes(prepared?.status)||
     prepared.execution_authorized!==false||prepared.kind!==input.kind||
     ['owner_id','intent_id','source_ref'].some(k=>prepared[k]!==input[k]))
    return null;
   const {kind,owner_id,intent_id,source_ref,intent_receipt_sha256}=prepared;
   return employeeSaveContinuation.enqueuePrepared({kind,owner_id,intent_id,source_ref,intent_receipt_sha256});
  }:undefined;
  return {publishStandingInquiry,queueStandingSchedule,enqueueEmployeeSave,...(workTransportProbe?{runWorkTransportProbe:workTransportProbe.runOwner}:{}),...(approvedWorkBatch?{enqueueApprovedWorkBatch:approvedWorkBatch.enqueueApproved,...(approvedWorkBatch.armFunded?{armFundedWorkBatch:approvedWorkBatch.armFunded}:{})}:{}),...(employee?{publishEmployeeEvidence:employee.publish,enqueueEmployeeEvidence:employee.enqueue}:{}),...(githubEvidenceIntake?{enqueueGitHubCapture:githubEvidenceIntake.enqueueCapture}:{}),
   callback:bindExternalUniverseEvidenceQueue({queue,invokeLedger,readFreshEvidence:calendar?.readFreshEvidence,now,standingInquiry,githubEvidenceIntake,draftReview,admitReasoning,employeeSaveContinuation,exactEmployeeCheckpointOnly,independentlyAdmitWork,publishEmployeeEvidence:employee?.publish??undefined,stagePreShiftTarget:employee?.stagePreShiftTarget??undefined,approvedWorkBatch,workTransportProbe,runFundedDiscovery,
   judgeVerifierRecheck:bindings.some(x=>x.publish_verifier_rechecks===true)?
    (packet,guidance)=>reviewVerifierRecheck({packet,guidance,...modelCalls}):undefined,
   selectEvidence:checkpointOnlyHost?undefined:context=>selectStandaloneUniverseEvidence({...context,...modelCalls}),
   review:checkpointOnlyHost?undefined:context=>reviewExactEmployeeInquiry({...context,...modelCalls})})};
 }
 const {owner,channel,callLedger}=bindCalendarIsolateLedger({env,fetchImpl,readDatabase,unavailable});
 if(trial&&owner!==trial.owner)throw unavailable();
 if(calendarIngress){
  // A page grant is separate from the exact-event grant. Never fall back to
  // a different administrator, a broad credential, or a primary calendar.
  let access;
  try{access=JSON.parse(env.REALITY_ISOLATE_CALENDAR_PAGE_ACCESS||'null')}catch{throw unavailable()}
  const readonly='https://www.googleapis.com/auth/calendar.events.readonly';
  const current=()=>access?.owner_id===owner&&access.channel_id===channel&&
   uuid.test(access.connection_id??'')&&/^sha256:[a-f0-9]{64}$/.test(access.channel_revision??'')&&
   typeof access.calendar_id==='string'&&access.calendar_id.length>0&&access.calendar_id.length<=512&&
   access.calendar_id!=='primary'&&!/[/?#\\\x00-\x1f\x7f]/.test(access.calendar_id)&&!['.','..'].includes(access.calendar_id)&&
   typeof access.access_token==='string'&&access.access_token.length>0&&access.access_token.length<=4096&&
   access.scope===readonly&&Number.isFinite(Date.parse(access.expires_at))&&Date.parse(access.expires_at)>now();
  if(!current())throw unavailable();
  return bindCalendarEvidenceQueue({queue:await createQueue(),now,fetchImpl,
   invokeLedger:(phase,requestedChannel,payload)=>{
    if(!calendarPhases.has(phase)||requestedChannel!==channel||
       (phase!=='read'&&(payload?.owner_id!==owner||payload?.connection_id!==access.connection_id||
         payload?.channel_revision!==access.channel_revision)))return null;
    return callLedger('calendar',phase,payload);
   },
   readScopedProviderAccess:async op=>current()&&op.owner_id===owner&&op.channel_id===channel&&
    op.connection_id===access.connection_id&&op.channel_revision===access.channel_revision?{
     ...op,status:'CURRENT_OWNER_CALENDAR_READ_ACCESS',calendar_id:access.calendar_id,
     access_token:access.access_token,scope:readonly,read_only:true,execution_authorized:false,
     installation_authorized:false,external_actions_authorized:false,production_changed:false
    }:null});
 }

 const calendar=boundCalendarUniverse({env,fetchImpl,now,readDatabase,unavailable,connection:{owner,channel,callLedger}});
 const queue=await createQueue();
 return {callback:bindExternalUniverseEvidenceQueue({queue,...calendar,now,
  selectEvidence:context=>selectStandaloneUniverseEvidence({...context,...modelCalls}),
  review:context=>reviewExactEmployeeInquiry({...context,...modelCalls})})};
}
