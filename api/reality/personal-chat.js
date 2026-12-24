import {exactBacklogBatchConsent,exactFundedBacklogBatchConsent} from '../../src/reality-isolate-work-backlog-batch-consent-v1.js';
import {ordinaryChatConsent,trialChatRoute} from '../../src/reality-isolate-ordinary-chat-v1.js';
import {readOwnerDiscoveryHolds} from '../../src/reality-owner-discovery-hold-v1.js';
import {githubOwnerTrialConsent,githubOwnerTrialFirstPublish,GITHUB_OWNER_TRIAL_SCOPE} from '../../src/reality-isolate-github-trial-owner-consent-v1.js';
import {bindPpfOpenAiTrial,readPpfOpenAiTrial} from '../../src/reality-isolate-ppf-openai-trial-v1.js';
import {prepareSavedWorkFollowUp} from '../../src/reality-chat-universe-cognitive-projection-v1.js';
import {readOwnerExternalUniverseAdvisories,readExactSelectedDiscovery,discoveryQuestionRequestId,isDiscoveryQuestionRequestId} from '../../src/reality-owner-external-universe-chat-v1.js';
import {checkIsolatedPublicPpfGitHubTransport,configureIsolatedIndependentOutcomeVerifier} from '../../src/reality-isolated-external-outcome-verifier-host-v1.js';
import {handoffIsolatedPpfReleaseEvidence} from '../../src/reality-isolated-ppf-release-handoff-v1.js';
import {requestRlt01Intake} from '../../src/reality-rlt01-qualification-intake-v1.js';
import {isolatedRehearsalReview,directIsolatedRehearsalScope,readIsolatedPpfReleaseEvidenceScope} from '../../src/reality-isolated-rehearsal-review-v1.js';
import {readChatOwnerUniverseTimeObservations,readSavedRequestUniverseAdvisories} from './personal-time-horizon.js';
import {chatVerifiedExperienceAvailable,bindSelectedDiscoveryFreshScope,readChatVerifiedExperienceChoices,readChatFreshEvidenceChoices,setChatVerifiedExperienceScope,setChatFreshEvidenceScope,bindChatFreshEvidence} from '../../src/reality-chat-verified-experience-approval-v1.js';
import {reviewSavedWorkInquiry} from '../../src/reality-model-gateway-v0.1.js';
// Isolated, authenticated Personal Reality conversation. No customer actions.
import {authenticatedChatSession,privateChatConfig,assertSameOrigin} from '../../src/reality-private-chat-auth-v0.1.js';
import {readPrivateChat,searchPrivateChatHistory,readPrivateChatRequest,recordPrivateMessage,publishPrivateAssistantAtomically,listPrivateConversations,validUuid,resolvePrivateConversationDatabase,publishPrivateConversationReply} from '../../src/reality-private-chat-store-v0.1.js';
import {isProportionalReadOnlyChat,generateProportionalReadOnlyReply,prepareExistingWorkContinuationReply,isRoutineSocialTurn,isArchitectureDesignDiscussion,isMaintenanceNextStepFollowUp}
 from '../../src/reality-chat-proportional-readonly-v1.js';
import {returnConfirmedEvidenceRead} from '../../src/reality-governed-auto-trigger-v1.0.js';
import {collectOptionalChatEvidence,incidentReadCheck} from '../../src/reality-chat-optional-evidence-v1.js';
import {readMaintenanceChatProgress} from '../../src/reality-maintenance-chat-progress-v1.js';
import {shiftRpc} from '../../src/reality-governed-shift-boundary-v1.js';
import {workSnapshot,inspectionContext} from '../../src/reality-chat-operational-context-v1.js';
import {readOperationalSelfVisibilityForChat,projectChatOperationalHorizon,
 needsRealityCapabilityInspection,reconcileOwnerOriginalStatesForChat}
 from '../../src/reality-chat-self-visibility-v1.js';
import {readOwnerRegisteredCapabilities} from '../../src/reality-general-preview-capability-registry-v1.0.js';
import {Universe} from '../../src/reality-universe-interface-v1.js';
const {forConversation:createUniverseInterface,projectOwnerCapabilityRegistry,
 projectUniverseAdmissionObservations}=Universe;
import {readChatOwnerTimeHorizonEvidence}
 from './personal-time-horizon.js';
import {resolveReliabilityBenchmarkDb} from '../../src/reality-reliability-db-boundary-v0.1.js';
import {readVerifiedMarketStageForChat}
 from '../../src/reality-market-stage-chat-context-v1.js';
import {readVerifiedResearchUpgradeForChat}
 from '../../src/reality-verified-repair-chat-context-v1.js';
import {readVerifiedEmployeeShiftForChat,readVerifiedRealityCompanyWorkforceForChat,readVerifiedRileySourceWorkForChat,readVerifiedWeeklyWorkloadForChat,requestsEmployeeOperatingPlan,readOwnerEmployeeOperatingPlanForChat}
 from '../../src/reality-employee-shift-chat-context-v1.js';
import {readVerifiedNative263TemporalForChat}
 from '../../src/reality-native263-temporal-chat-context-v1.js';
import {readVerifiedOwnerCompletedWorkForChat}
 from '../../src/reality-owner-completed-work-chat-context-v1.js';
import {readOwnerShiftFinalValueReceipts,projectOwnerEconomicEvidenceForChat}
 from '../../src/reality-owner-shift-final-value-readback-v1.js';
import {buildRealityProposedEmployeeRoleDiscussionContext}
 from '../../src/reality-employee-identity-roster-v1.js';
import {readVerifiedIndependentWorkerForChat}
 from '../../src/reality-independent-worker-chat-context-v1.js';
import {summarizeSavedChatReplyReadback} from '../../src/reality-saved-chat-reply-readback-v1.js';
import {readOwnerChatWorkHandoff} from '../../src/reality-private-chat-work-readback-v1.js';
import {readOwnerOperationalIncidentChatBriefing,incidentChatUniverseObservations}
 from '../../src/reality-owner-operational-incident-chat-v1.js';
import {readOwnerOriginalWorkForChat,originalWorkObservation,
 readOwnerWeeklyCandidateQueueForChat,weeklyQueueObservation,
 scopeOwnerOriginalWorkToShift}
 from '../../src/reality-owner-original-work-chat-readback-v1.js';
import {createHash} from 'node:crypto';
import {resolvePrivateChatContinuity} from '../../src/reality-private-chat-continuity-recovery-v1.js';
import {isPublicResearchRequest,isStandalonePublicResearchCandidate,publishedReferencesForChat} from '../../src/reality-chat-research-bridge-v1.js';
import {recordReadOnlyOutputClaimAssessment,requiresSourceRenderedOperationalReply}
 from '../../src/reality-final-chat-publication-proof-v0.1.js';
import {startContinuityRuntime} from '../../src/reality-continuity-spine-runtime-v0.1.js';
import {appendAuthenticatedUserGoalCommand,projectAuthoritativeUserGoals,
 compareAuthenticatedGoalSnapshots} from '../../src/reality-authoritative-user-goal-ledger-v0.1.js';
import {createUniversePostgresPersistence}
 from '../../src/reality-universe-postgres-persistence-v0.1.js';
import {createContinuitySpine}
 from '../../src/reality-continuity-spine-v2.0.js';
import {readFreshPersonalAccountMissionState}
 from '../../src/reality-personal-goal-readback-v0.1.js';
// Share one exact authenticated request read with the work inspector.
// This optional projection never calls a model or writes an operational record.
async function readSavedWorkUniverse({session,conversationId,source,requestId,advisory=false}){
   const db=resolvePrivateConversationDatabase(session);
   const sourceId=/^supabase:reality_chat_messages:([0-9a-f-]+)$/i.exec(source.source_ref??'')?.[1];
   const reads=await collectOptionalChatEvidence([
    {id:'handoff',read:()=>readOwnerChatWorkHandoff({session,conversationId,dbFactory:()=>db}),
     validate:v=>v?.source==='AUTHENTICATED_OWNER_SCOPED_SERVICE_READBACK',fallback:null},
    {id:'registry',read:()=>readOwnerRegisteredCapabilities({session,db}),
     validate:v=>v?.status==='OWNER_BOUND_CAPABILITY_REGISTRY_READBACK',fallback:null}
   ],{timeoutMs:2500});
 const handoff=reads.values.handoff;
 const evidence=Universe.projectSavedWorkEvidence({source,requestId,
  handoff,registry:reads.values.registry});
 if(!advisory||process.env.VERCEL_ENV!=='preview'||db?.strictSecrets!==true||
    db.project!==process.env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF||
    db.url!==session.config.url||process.env.REALITY_UNIVERSE_PERSISTENCE_ENABLED!=='true')
  return {evidence,memory:null};
 const scopedRoot='personal:chat:'+createHash('sha256').update(session.user_id+'|'+conversationId).digest('hex');
 const spine=createContinuitySpine({continuityRootId:scopedRoot,worldlineId:scopedRoot,subjectId:session.user_id});
 const knownAt=new Date().toISOString();
 const scope={rootId:spine.continuity_root_id,worldlineId:spine.worldline_id,knownAt};
 const matches=handoff?.items?.filter(x=>x.request_id===requestId&&x.source_ref===source.source_ref)??[];
 const exactShift=matches.length===1&&validUuid(matches[0].shift_id)?matches[0].shift_id:null;
 const bounded=AbortSignal.timeout(2200);
 const readAdvisories=validUuid(sourceId)?()=>readSavedRequestUniverseAdvisories({
  ownerId:session.user_id,sourceId,db
 }):null;
 const memory=await collectOptionalChatEvidence([
  ...(readAdvisories?[{id:'deadlineAdvice',read:readAdvisories,
   validate:v=>v?.status==='EXACT_SAVED_REQUEST_UNIVERSE_ADVISORIES',fallback:null}]:[]),
  {id:'deadline',read:()=>readChatOwnerUniverseTimeObservations({ownerId:session.user_id,db,
   now:Date.parse(knownAt),timeoutMs:2200}),
   validate:v=>v?.status==='OWNER_UNIVERSE_TIME_OBSERVATIONS_READ_ONLY',fallback:null},
  {id:'history',read:()=>createUniversePostgresPersistence({...db,
   fetchImpl:(url,options={})=>fetch(url,{...options,
    signal:options.signal?AbortSignal.any([options.signal,bounded]):bounded})
  }).reconstruct({continuityRootId:scope.rootId,worldlineId:scope.worldlineId,assertionTime:knownAt}),
   validate:Array.isArray,fallback:null},
  ...(!exactShift?[]:[{id:'outcomes',read:async()=>{
   const t=await readChatOwnerTimeHorizonEvidence({ownerId:session.user_id,db,budgetMs:2200,
    now:Date.parse(knownAt)});
   if(t?.owner_id!==session.user_id||t.read_only!==true||t.shift_started_by_read!==false||
      t.final_loop_universe_feedback?.shift_id!==exactShift)return null;
   return Universe.projectGuardedUniverseExperience({ownerId:session.user_id,
    feedback:t.final_loop_universe_feedback,guard:t.final_loop_shared_continuity_guard});
  },validate:v=>v?.status==='GUARDED_UNIVERSE_EXPERIENCE_READ_ONLY',fallback:null}])
 ],{timeoutMs:2300});
 return {evidence,memory:Universe.projectSavedWorkMemory({...scope,continuityHistory:memory.values.history,
  outcomes:memory.values.outcomes}),timeObservations:memory.values.deadline,
  deadlineAdvisories:memory.values.deadlineAdvice,
  rereadDeadlineAdvisories:readAdvisories};
}
export const maxDuration=90;
function fail(code,status){const e=new Error(code);e.status=status;throw e}
export function createPersonalChatHandler({readOscRuntimeBinding}={}){
return async function handler(req,res){
 res.setHeader('Cache-Control','no-store');
 const chatStartedAt=Date.now();
 let stage='AUTHENTICATION';
 let optionalContextWaitMs=null;
 let governedCognitionMs=null;
 let evidenceReturn=null;
 // Opt-in activity events use the original authenticated response transport.
 // They are observations of actual stages, not separate requests or authority.
 let live=null;
 const activity=(name)=>{
  if(!live||res.writableEnded||res.destroyed)return;
  res.write(JSON.stringify({type:'activity',...live,stage:name})+'\n');
 };
 // One shared reasoning entry for ordinary and explicitly scoped questions.
 const reasonAboutChat=async options=>{
  activity('DRAFTING_RESPONSE');
  const advisory=await generateProportionalReadOnlyReply(options);
  return advisory;
 };
 function localSalutation(text){
  const hit=/^(hello|hi|hey|good morning|good afternoon|good evening)(?:[, ]+reality)?[.!?… ]*$/i.exec(text.trim());
  return hit?hit[1][0].toUpperCase()+hit[1].slice(1).toLowerCase()+'!':null;
 }
 const finish=(status,body)=>{
  if(!live)return res.status(status).json(body);
  if(!res.writableEnded&&!res.destroyed)
   res.end(JSON.stringify({type:'result',...live,http_status:status,body})+'\n');
 };
 try{
  // The queue callback is private to Vercel Queue. This fixed, public-source
  // diagnostic performs no database, model, consent, or queue operation.
  if(req.method==='GET'&&req.query?.ppf_provider_preflight==='PPF-RELEASE-01'&&Object.keys(req.query).length===1){
   const check=await checkIsolatedPublicPpfGitHubTransport();
   let preview_binding_ready=false;
   if(check&&/^[a-f0-9]{64}$/.test(process.env.REALITY_ISOLATE_PPF_RELEASE_CHAT_ATTESTATION||'')){
    try{
     const bindings=JSON.parse(process.env.REALITY_ISOLATE_INDEPENDENT_OUTCOME_VERIFIER||'null');
     if(bindings?.public_ppf_release_job===true&&Date.parse(bindings.expires_at)>Date.now()+31*60*1000){
      const runtime=await configureIsolatedIndependentOutcomeVerifier();
      preview_binding_ready=typeof runtime?.callback==='function';
     }
    }catch{ /* Never report readiness from a partial binding. */ }
   }
   return res.status(check?200:404).json(check?{...check,preview_binding_ready}:{read_ok:false,receipt_written:false,approval_activated:false});
  }
  privateChatConfig();
  if(!['GET','POST'].includes(req.method))
   return res.status(405).setHeader('Allow','GET, POST').json({error:'METHOD_NOT_ALLOWED'});
  if(req.method==='POST')assertSameOrigin(req);
  const session=await authenticatedChatSession(req,res);
  if(!session)fail('CHAT_SIGN_IN_REQUIRED',401);
  if(req.query?.osc_install!==undefined){
   const {handleOscOwnerInstallChat}=await import('../../src/reality-osc-owner-install-chat.mjs');
   const result=await handleOscOwnerInstallChat({req,session});
   return res.status(result.http).json(result.body);
  }
  // Exact private trial consent cannot start a worker, grant model calls, or fall through.
  // Handle it before the selected-Chat-only gate so a bound trial can still be revoked.
  // Explicit owner launch of the exact private durable first capture. This path
  // cannot create an approval, configure a provider, or accept a queue locator.
  if(req.query?.github_trial_capture!==undefined){
   if(req.query.github_trial_capture!==GITHUB_OWNER_TRIAL_SCOPE||Object.keys(req.query).length!==1||
    req.method!=='POST'||!req.headers?.origin||req.headers?.['sec-fetch-site']==='cross-site'||
    !/^application\/json(?:;|$)/i.test(req.headers['content-type']??'')||
    Object.keys(req.body||{}).sort().join(',')!=='scope_fingerprint')
    fail('CHAT_GITHUB_FIRST_CAPTURE_UNAVAILABLE',404);
   const capture=await githubOwnerTrialFirstPublish({session,db:resolvePrivateConversationDatabase(session),
    fingerprint:req.body.scope_fingerprint,mode:'start',call:shiftRpc,
    configureHost:async options=>(await import('../../src/reality-isolated-external-universe-host-v1.js')).configureIsolatedExternalUniverse(options)});
   if(!capture)fail('CHAT_GITHUB_FIRST_CAPTURE_UNAVAILABLE',404);
   return res.status(capture.status==='QUEUED'?200:capture.status==='QUEUE_SEND_UNCONFIRMED'?503:409)
    .json({ok:capture.status==='QUEUED',capture});
  }
  if(req.query?.github_trial_review!==undefined||req.query?.github_trial_consent!==undefined){
   const isReview=req.query.github_trial_review===GITHUB_OWNER_TRIAL_SCOPE&&req.method==='GET';
   const isConsent=req.query.github_trial_consent===GITHUB_OWNER_TRIAL_SCOPE&&req.method==='POST'&&
    !!req.headers?.origin&&/^application\/json(?:;|$)/i.test(req.headers['content-type']??'')&&
    Object.keys(req.body||{}).sort().join(',')==='action,scope_fingerprint'&&
    ['approve','revoke'].includes(req.body.action);
   if(Object.keys(req.query).length!==1||(!isReview&&!isConsent))
    fail('CHAT_GITHUB_OWNER_TRIAL_CONSENT_UNAVAILABLE',404);
   const review=await githubOwnerTrialConsent({session,db:resolvePrivateConversationDatabase(session),
    action:isReview?'read':req.body.action,fingerprint:isReview?null:req.body.scope_fingerprint,call:shiftRpc});
   if(!review)fail('CHAT_GITHUB_OWNER_TRIAL_CONSENT_UNAVAILABLE',404);
   const capture=isReview&&review.state==='APPROVED'?await githubOwnerTrialFirstPublish({
    session,db:resolvePrivateConversationDatabase(session),fingerprint:review.scope_fingerprint,mode:'read',call:shiftRpc
   }).catch(()=>null):null;
   return res.status(200).json({ok:true,github_trial_review:review,github_first_capture:capture});
  }
  if(req.query?.work_transport_probe!==undefined){
   const origin=process.env.VERCEL_URL?'https://'+process.env.VERCEL_URL:null;
   const body=req.body;
   /* A verified owner may open this static diagnostic page from chat. The POST remains same-origin. */
   const page=req.method==='GET';
   const post=req.method==='POST'&&origin!==null&&req.headers?.origin===origin&&req.headers?.['sec-fetch-site']!=='cross-site'&&
    /^application\/json(?:;|$)/i.test(req.headers?.['content-type']??'')&&
    Object.keys(body??{}).sort().join(',')==='action,expires,nonce'&&['launch','read'].includes(body.action);
   if(req.query.work_transport_probe!=='1'||Object.keys(req.query).length!==1||(!page&&!post))
    fail('WORK_TRANSPORT_PROBE_UNAVAILABLE',404);
   const {configureIsolatedExternalUniverse}=await import('../../src/reality-isolated-external-universe-host-v1.js');
   const host=await configureIsolatedExternalUniverse().catch(()=>null);
   if(typeof host?.runWorkTransportProbe!=='function')fail('WORK_TRANSPORT_PROBE_HOST_NOT_READY',503);
   if(page){
    const {renderOwnerWorkProbePage}=await import('../../src/reality-isolate-work-transport-probe-v1.mjs');
    const {html,csp}=renderOwnerWorkProbePage();
    res.setHeader('Content-Security-Policy',csp);
    res.setHeader('Content-Type','text/html; charset=utf-8');
    return res.status(200).send(html);
   }
   const probe=await host.runWorkTransportProbe({
    owner:session.user_id,action:body.action,nonce:body.nonce,expires:body.expires});
   if(!probe||probe.status==='WORK_TRANSPORT_PROBE_NOT_ADMITTED')fail('WORK_TRANSPORT_PROBE_UNAVAILABLE',404);
   return res.status(200).json({ok:true,probe});
  }
  if(req.query?.osc_reasoning!==undefined){
   // Already inside the authenticated Preview Chat handler. The OSC binding
   // never accepts the owner from request parameters.
   if(process.env.REALITY_UNIVERSE_OSC_CHAT_CONVERSATION_READY!=='true')
    fail('OSC_CHAT_UNAVAILABLE',404);
   const {configureIsolatedExternalUniverse}=await import('../../src/reality-isolated-external-universe-host-v1.js');
   const host=await configureIsolatedExternalUniverse({mode:'osc-chat',readOscRuntimeBinding}).catch(()=>null);
   if(typeof host?.routeOwnerChat!=='function')fail('OSC_CHAT_UNAVAILABLE',404);
   const r=await host.routeOwnerChat({request:req,authenticatedOwner:session.user_id});
   return res.status(r.http).json(r.body);
  }
  if(req.query?.backlog_batch_consent!==undefined){
   const origin=process.env.VERCEL_URL?'https://'+process.env.VERCEL_URL:null;
   const same=req.headers?.['sec-fetch-site']!=='cross-site';
   const reading=req.method==='GET'&&same;
   const keys=Object.keys(req.body??{}).sort().join(',');
   const intent=req.body?.action;
   const post=req.method==='POST'&&same&&origin!==null&&req.headers?.origin===origin&&
     /^application\/json(?:;|$)/i.test(req.headers['content-type']??'')&&
     ((intent==='prepare'&&keys==='action,cap_cents')||
      (intent==='approve'&&keys==='action,cap_cents,scope_fingerprint')||
      (intent==='revoke'&&keys==='action,scope_fingerprint'));
   if(req.query.backlog_batch_consent!=='1'||Object.keys(req.query).length!==1||(!reading&&!post))
    fail('BACKLOG_BATCH_REVIEW_UNAVAILABLE',404);
   const db=resolvePrivateConversationDatabase(session);
   if(intent==='revoke'&&post){
    const batch=await exactBacklogBatchConsent({session,db,call:shiftRpc,action:'revoke',
     fingerprint:req.body.scope_fingerprint});
    if(!batch)fail('BACKLOG_BATCH_REVIEW_UNAVAILABLE',404);
    return res.status(200).json({ok:true,batch});
   }
   const batch=await exactBacklogBatchConsent({session,db,call:shiftRpc,action:'read'});
   if(!batch)fail('BACKLOG_BATCH_REVIEW_UNAVAILABLE',404);
   let host=null;
   if(batch.status!=='BACKLOG_REVIEW_WAITING_FOR_EVIDENCE_CONNECTION'&&
      process.env.REALITY_ISOLATE_FUNDED_WORK_BATCH==='1'){
    const {configureIsolatedExternalUniverse}=await import('../../src/reality-isolated-external-universe-host-v1.js');
    host=await configureIsolatedExternalUniverse().catch(()=>null);
   }
   const fundedConnected=typeof host?.armFundedWorkBatch==='function';
   if(reading)return res.status(200).json({ok:true,batch,funded_connected:fundedConnected});
   if(!fundedConnected)fail('BACKLOG_BATCH_FUNDED_WORKER_NOT_READY',409);
   if(!Number.isSafeInteger(req.body.cap_cents)||req.body.cap_cents<1||req.body.cap_cents>10000)
    fail('BACKLOG_BATCH_CAP_INVALID',400);
   if(intent==='approve'){
    if(!/^sha256:[a-f0-9]{64}$/.test(req.body.scope_fingerprint??''))fail('BACKLOG_BATCH_REVIEW_UNAVAILABLE',404);
    // Queue a durable observation before committing consent. The worker may
    // retry the receipt observation but can never create consent itself.
    const armed=await host.armFundedWorkBatch({owner_id:session.user_id,inventory_sha256:batch.inventory_sha256,
     approval_fingerprint:req.body.scope_fingerprint});
    if(armed?.status!=='EXACT_FUNDED_WORK_APPROVAL_OBSERVATION_ARMED'||armed.execution_authorized!==false)
     fail('BACKLOG_BATCH_SIGNED_TRANSPORT_NOT_READY',409);
   }
   const funded=await exactFundedBacklogBatchConsent({session,db,call:shiftRpc,action:intent,
    capCents:req.body.cap_cents,fingerprint:req.body.scope_fingerprint??null});
   if(!funded)fail('BACKLOG_BATCH_FUNDED_REVIEW_UNAVAILABLE',409);
   return res.status(200).json({ok:true,funded});
  }
  const ppfTrial=readPpfOpenAiTrial();
  const githubTrialOnly=process.env.REALITY_ISOLATE_GITHUB_DISCOVERY==='1';
  if(githubTrialOnly&&req.method==='POST'&&(!ppfTrial||
    ['saved_work_advisory','approved_fresh_read_id','universe_fresh_evidence_approval']
     .some(k=>Object.hasOwn(req.body??{},k))))
   fail('PPF_GITHUB_TRIAL_NO_OTHER_EVIDENCE',409);
  if(req.query?.ordinary_chat_consent!==undefined){
   if(req.query.ordinary_chat_consent!=='1'||req.headers?.['sec-fetch-site']==='cross-site'||
      !['GET','POST'].includes(req.method))fail('CHAT_ORDINARY_REASONING_APPROVAL_UNAVAILABLE',404);
   const post=req.method==='POST';
   const id=post?req.body:req.query;
   const okay=post?
    Object.keys(req.query).length===1&&Boolean(req.headers?.origin)&&
     /^application\/json(?:;|$)/i.test(req.headers?.['content-type']??'')&&
     Object.keys(id??{}).sort().join(',')==='conversation_id,request_id,scope_fingerprint':
    Object.keys(id).sort().join(',')==='conversation_id,ordinary_chat_consent,request_id';
   if(!okay||isDiscoveryQuestionRequestId(id?.request_id))fail('CHAT_ORDINARY_REASONING_APPROVAL_UNAVAILABLE',404);
   const consent=await ordinaryChatConsent({session,trial:ppfTrial,db:resolvePrivateConversationDatabase(session),
    call:shiftRpc,conversationId:id.conversation_id,requestId:id.request_id,
    action:post?'approve':'read',fingerprint:post?id.scope_fingerprint:null});
   if(!consent)fail('CHAT_ORDINARY_REASONING_APPROVAL_UNAVAILABLE',404);
   return finish(200,{ok:true,ordinary_chat_consent:consent});
  }
  const trialRoute=trialChatRoute({method:req.method,query:req.query,body:req.body,owner:session.user_id,
   trial:ppfTrial,isDiscovery:isDiscoveryQuestionRequestId(req.body?.request_id)});
  const exactOrdinary=trialRoute==='ordinary';
  if(req.headers?.['x-reality-reply']==='exact'&&!exactOrdinary)fail('CHAT_SCOPE_UNCONFIRMED',409);
  if(trialRoute==='denied'||(exactOrdinary&&process.env.REALITY_ISOLATE_ORDINARY_CHAT_REVIEW!=='1'))
   fail('PPF_OPENAI_TRIAL_SELECTED_DISCOVERY_ONLY',409);
  const selectedModel=()=>ppfTrial?bindPpfOpenAiTrial({trial:ppfTrial,owner:session.user_id,lane:'chat',
   db:resolvePrivateConversationDatabase(session)}):null;
  if(req.query?.scope_review==='PPF-RELEASE-01'){
   if(req.method!=='GET'||Object.keys(req.query).length!==1)fail('CHAT_SCOPE_REVIEW_UNAVAILABLE',404);
   const scope=await readIsolatedPpfReleaseEvidenceScope({session,
    db:resolvePrivateConversationDatabase(session),call:shiftRpc});
   if(!scope)fail('CHAT_SCOPE_REVIEW_UNAVAILABLE',404);
   return res.status(200).json({ok:true,scope});
  }
  if(req.query?.scope_consent==='PPF-RELEASE-01'){
   if(req.method!=='POST'||Object.keys(req.query).length!==1||!req.headers?.origin||
      !/^application\/json(?:;|$)/i.test(req.headers['content-type']??''))
    fail('CHAT_SCOPE_CONSENT_UNAVAILABLE',404);
   const handoff=await handoffIsolatedPpfReleaseEvidence({session,
    db:resolvePrivateConversationDatabase(session),body:req.body,call:shiftRpc});
   if(!handoff)fail('CHAT_SCOPE_CONSENT_UNAVAILABLE',404);
   return res.status(handoff.status==='EXACT_RELEASE_VERIFIER_DELIVERY_UNCONFIRMED'?503:200)
    .json({ok:handoff.status!=='EXACT_RELEASE_VERIFIER_DELIVERY_UNCONFIRMED',handoff});
  }
  // A pinned plan read is independent of conversation and model availability.
  if(req.method==='GET'&&req.query?.scope_review==='RLT-01'){
   const scope=directIsolatedRehearsalScope({session});
   if(!scope)fail('CHAT_SCOPE_REVIEW_UNAVAILABLE',404);
   return res.status(200).json({ok:true,scope});
  }
  if(req.query?.qualification_intake==='RLT-01'){
   if(!directIsolatedRehearsalScope({session}))fail('CHAT_SCOPE_REVIEW_UNAVAILABLE',404);
   if(Object.keys(req.query).length!==1)fail('CHAT_SCOPE_REVIEW_UNAVAILABLE',404);
   const register=req.method==='POST';
   if(register&&(!req.headers?.origin||
      !String(req.headers['content-type']||'').toLowerCase().startsWith('application/json')||
      Object.keys(req.body||{}).sort().join(',')!=='action,scope_fingerprint'||
      req.body?.action!=='REGISTER_FOR_QUALIFICATION'||
      !/^sha256:[a-f0-9]{64}$/.test(req.body?.scope_fingerprint||'')))
    fail('CHAT_EXACT_INTAKE_CONFIRMATION_REQUIRED',400);
   try{
    const qualification_intake=await requestRlt01Intake({session,
      db:resolvePrivateConversationDatabase(session),call:shiftRpc,
      mode:register?'register':'read',fingerprint:register?req.body.scope_fingerprint:null});
    return res.status(200).json({ok:true,qualification_intake});
   }catch{
    return res.status(503).json({ok:false,error:'RLT01_INTAKE_NOT_INDEPENDENTLY_VERIFIED',
     check_saved_status:true,shift_started:false,execution_authorized:false,installation_authorized:false});
   }
  }
  if(req.method==='GET'&&String(req.query?.list||'')==='1')
   return res.status(200).json({ok:true,ordinary_send:ppfTrial?.owner===session.user_id&&process.env.REALITY_ISOLATE_ORDINARY_CHAT_REVIEW==='1',conversations:await listPrivateConversations(session)});
  const conversationId=String((req.method==='GET'?req.query?.conversation_id:req.body?.conversation_id)||'');
  if(!validUuid(conversationId))fail('CHAT_CONVERSATION_ID_INVALID',400);
  stage='AUTHENTICATED_HISTORY';
  const selectedFresh=async(requestId,{selection,revokeOnly=false}={})=>
   bindSelectedDiscoveryFreshScope({session,db:resolvePrivateConversationDatabase(session),conversationId,requestId,selection,revokeOnly});
  const querySelection=()=>{
   const receipt=req.query?.discovery_receipt,nonce=req.query?.discovery_nonce;
   return receipt===undefined&&nonce===undefined?undefined:{receipt_sha256:receipt,nonce};
  };

  // Owner-only, source-rendered status inside Chat. This GET never sends
  // a saved turn, grants authority, starts a shift, or calls a model.
  if(req.method==='GET'&&String(req.query?.maintenance_update||'')==='1'){
   const db=resolvePrivateConversationDatabase(session);
   if(!db)fail('CHAT_OWNER_OPERATIONAL_READBACK_UNAVAILABLE',503);
   const progress=await readMaintenanceChatProgress({session,db,call:shiftRpc});
   return res.status(200).json({ok:true,conversation_id:conversationId,
    maintenance_shift_progress:progress,execution_authorized_by_chat:false,
    installation_authorized:false,production_changed:false});
  }
  // Automatic owner-only operational incident read, no model or write.
  if(req.method==='GET'&&String(req.query?.incident_readback||'')==='1'){
   const db=resolvePrivateConversationDatabase(session);
   const authorizedReadback=req.headers?.['sec-fetch-site']!=='cross-site'&&
    !Object.keys(req.query).some(k=>!['incident_readback','conversation_id'].includes(k));
   const [incident,discovery,held]=await Promise.allSettled([readOwnerOperationalIncidentChatBriefing({session,db}),
    authorizedReadback?readOwnerExternalUniverseAdvisories({session,db}):null,
    authorizedReadback?readOwnerDiscoveryHolds({session,db,call:shiftRpc}):null]);
   const advisories=discovery.status==='fulfilled'?discovery.value:null;
   const holds=held.status==='fulfilled'?held.value:null;
   if(incident.status==='rejected'&&!advisories&&!holds?.length)throw incident.reason;
   const result=incident.status==='fulfilled'?incident.value:null;
   return res.status(200).json({
    ok:true,conversation_id:conversationId,
    operational_incidents_readback:result,
    universe_discovery_readback:advisories,
    universe_discovery_holds:holds,
    execution_authorized_by_chat:false,
    installation_authorized:false,production_changed:false
   });
  }
  // Progress polling is exact-request owner-RLS readback only, with
  // no model, worker, full-history reconstruction or dashboard lookups.
  if(req.method==='GET'&&String(req.query?.reply_readback||'')==='1'){
   const targetRequestId=String(req.query?.request_id||'');
   if(!validUuid(targetRequestId))fail('CHAT_REQUEST_ID_INVALID',400);
   const exact=await readPrivateChatRequest(session,{
    conversationId,requestId:targetRequestId});
   return res.status(200).json({ok:true,conversation_id:conversationId,
    request_id:targetRequestId,messages:exact.messages,
    reply_readback:summarizeSavedChatReplyReadback(exact.messages),
     isolated_rehearsal_review:isolatedRehearsalReview({session,conversationId,messages:exact.messages}),
    continuity:{history_source:'AUTHENTICATED_SUPABASE_RLS',
     recovered_messages:exact.messages.length,coverage:'EXACT_SAVED_REQUEST',
     older_messages_may_be_missing:null},
    readback_scope:exact.status,
    work_execution_authorized:false,installation_authorized:false});
  }
  if(req.method==='GET'&&String(req.query?.universe_verified_experience_choices||'')==='1'){
   const requestId=String(req.query?.request_id||'');
   if(!validUuid(requestId))fail('CHAT_REQUEST_ID_INVALID',400);
   const exact=await readPrivateChatRequest(session,{conversationId,requestId});
   const users=exact.messages.filter(x=>x.role==='user');
   const result=users.length===1?await readChatVerifiedExperienceChoices({
    session,db:resolvePrivateConversationDatabase(session),conversationId,requestId,source:users[0]
   }):null;
   return result?res.status(200).json({ok:true,conversation_id:conversationId,request_id:requestId,...result}):
    res.status(409).json({ok:false,error:'UNIVERSE_VERIFIED_EXPERIENCE_CHOICES_UNAVAILABLE'});
  }
  // A dedicated, explicit owner action. Do not interpret a message or a
  // model response as authority to use an independently verified receipt.
  if(req.method==='POST'&&Object.hasOwn(req.body??{},'universe_verified_experience_approval')){
   if(!req.headers?.origin||req.headers?.['sec-fetch-site']==='cross-site'||
      !String(req.headers?.['content-type']||'').includes('application/json')||
      Object.keys(req.body).some(k=>!['conversation_id','request_id','universe_verified_experience_approval'].includes(k)))
    fail('UNIVERSE_VERIFIED_EXPERIENCE_APPROVAL_NOT_ALLOWED',403);
   const requestId=String(req.body.request_id||'');
   if(!validUuid(requestId))fail('CHAT_REQUEST_ID_INVALID',400);
   const exact=await readPrivateChatRequest(session,{conversationId,requestId});
   const users=exact.messages.filter(x=>x.role==='user');
   const link=users.length===1?await setChatVerifiedExperienceScope({
    session,db:resolvePrivateConversationDatabase(session),conversationId,requestId,source:users[0],
    body:req.body.universe_verified_experience_approval
   }):null;
   return link?res.status(200).json({ok:true,conversation_id:conversationId,request_id:requestId,...link}):
    res.status(409).json({ok:false,error:'EXACT_UNIVERSE_VERIFIED_EXPERIENCE_NOT_CURRENT',
     provider_read_authorized:false,execution_authorized:false});
  }
  if(req.method==='GET'&&String(req.query?.universe_fresh_evidence_choices||'')==='1'){
   const requestId=String(req.query?.request_id||'');
   if(!validUuid(requestId))fail('CHAT_REQUEST_ID_INVALID',400);
   const selection=querySelection(),selected=selection===undefined?null:await selectedFresh(requestId,{selection});
   if((selection||isDiscoveryQuestionRequestId(requestId))&&!selected)fail('EXACT_UNIVERSE_FRESH_EVIDENCE_NOT_CURRENT',409);
   const exact=await readPrivateChatRequest(session,{conversationId,requestId});
   const users=exact.messages.filter(x=>x.role==='user');
   const result=users.length===1?await readChatFreshEvidenceChoices({
    session,db:resolvePrivateConversationDatabase(session),conversationId,requestId,source:users[0],selected
   }):null;
   return result?res.status(200).json({ok:true,conversation_id:conversationId,request_id:requestId,...result}):
    res.status(409).json({ok:false,error:'UNIVERSE_FRESH_EVIDENCE_CHOICES_UNAVAILABLE'});
  }
  if(req.method==='POST'&&Object.hasOwn(req.body??{},'universe_fresh_evidence_approval')){
   if(!req.headers?.origin||req.headers?.['sec-fetch-site']==='cross-site'||
      !String(req.headers?.['content-type']||'').includes('application/json')||
      Object.keys(req.body).some(k=>!['conversation_id','request_id','universe_fresh_evidence_approval','discovery_question'].includes(k)))
    fail('UNIVERSE_FRESH_EVIDENCE_APPROVAL_NOT_ALLOWED',403);
   const requestId=String(req.body.request_id||'');
   if(!validUuid(requestId))fail('CHAT_REQUEST_ID_INVALID',400);
   const exact=await readPrivateChatRequest(session,{conversationId,requestId});
   const users=exact.messages.filter(x=>x.role==='user');
   const selection=req.body.discovery_question;
   const selected=selection===undefined?null:await selectedFresh(requestId,{selection,
    revokeOnly:req.body.universe_fresh_evidence_approval?.action==='revoke'});
   if((selection||isDiscoveryQuestionRequestId(requestId))&&!selected)fail('EXACT_UNIVERSE_FRESH_EVIDENCE_NOT_CURRENT',409);
   const approval=users.length===1?await setChatFreshEvidenceScope({session,
    db:resolvePrivateConversationDatabase(session),conversationId,requestId,source:users[0],selected,
    body:req.body.universe_fresh_evidence_approval}):null;
   return approval?res.status(200).json({ok:true,conversation_id:conversationId,request_id:requestId,...approval}):
    res.status(409).json({ok:false,error:'EXACT_UNIVERSE_FRESH_EVIDENCE_NOT_CURRENT',execution_authorized:false});
  }
  // Exact saved Chat request -> existing governed work inbox readback.
  // This is evidence only: neither a model answer nor a browser poll can
  // authorize execution, claim a job or fabricate a worker completion.
  const savedWorkAdvisory=req.method==='POST'&&req.body?.saved_work_advisory===true;
  if(savedWorkAdvisory&&isDiscoveryQuestionRequestId(req.body?.request_id)){
   if(!req.headers?.origin||req.headers?.['sec-fetch-site']==='cross-site'||
      !String(req.headers?.['content-type']||'').includes('application/json')||
      Object.keys(req.body).some(k=>!['saved_work_advisory','conversation_id','request_id','discovery_question','approved_fresh_read_id'].includes(k))||
      !validUuid(req.body.approved_fresh_read_id))
    fail('EXACT_DISCOVERY_FOLLOW_UP_NOT_AUTHORIZED',403);
   const requestId=req.body.request_id,db=resolvePrivateConversationDatabase(session);
   const bound=await selectedFresh(requestId,{selection:req.body.discovery_question});
   if(!bound)fail('EXACT_DISCOVERY_ADVISORY_NOT_CURRENT',409);
   const exact=await readPrivateChatRequest(session,{conversationId,requestId});
   const users=exact.messages.filter(x=>x.role==='user');
   if(users.length!==1||!exact.messages.some(x=>x.role==='assistant'))fail('EXACT_DISCOVERY_RESPONSE_NOT_SAVED',409);
   const source=users[0],trialModel=selectedModel();
   const apiKey=trialModel?.apiKey??process.env.REALITY_STANDALONE_OPENAI_API_KEY;
   const binding=await bindChatFreshEvidence({session,db,conversationId,requestId,source,apiKey,modelOptions:trialModel,
    selected:bound,approvalId:req.body.approved_fresh_read_id});
   if(!binding)fail('EXACT_DISCOVERY_FOLLOW_UP_NOT_AUTHORIZED',409);
   const followUp=await prepareSavedWorkFollowUp({binding,ownerId:session.user_id,requestId,source,
    rows:[{id:'selected_discovery',observation:JSON.stringify(bound.advisory),detail:{known_at:bound.advisory.known_at}}],
    now:Date.now});
   if(!followUp||!await bound.current())fail('EXACT_DISCOVERY_FOLLOW_UP_NOT_CURRENT',409);
   if(!followUp.row)return res.status(200).json({ok:true,status:'EXACT_DISCOVERY_FOLLOW_UP_NOT_RUN',
    provider_read_performed:false,execution_authorized:false});
   const current=async()=>await bound.current()&&await followUp.stillCurrent();
   if(!await current())fail('EXACT_DISCOVERY_FOLLOW_UP_NOT_CURRENT',409);
   const result=await reasonAboutChat({
    message:source.text,conversationId,requestId,ownerId:session.user_id,sourceRef:source.source_ref,
    worldlineId:'personal:chat:'+createHash('sha256').update(session.user_id+'|'+conversationId).digest('hex'),
    selectedDiscovery:{...bound.advisory,approved_fresh_observation:followUp.row},
    ...(trialModel??{apiKey,model:process.env.REALITY_CHAT_OPENAI_MODEL||'gpt-4.1-mini'})
   });
   if(!await current())fail('EXACT_DISCOVERY_FOLLOW_UP_NOT_CURRENT',409);
   const answer=result.answer+'\n\nThis is a read-only follow-up on the approved source. It does not independently verify an outcome or authorize action.';
   const finalSignal=Universe.inspectConversationReturn({message:source.text,answer,requestId,sourceRef:source.source_ref});
   return res.status(200).json({ok:true,status:'EXACT_DISCOVERY_FOLLOW_UP_EVIDENCE_READ_ONLY',answer,
    selected_discovery_receipt_sha256:bound.advisory.decision_receipt_sha256,
    observation_receipt_sha256:followUp.row.detail.receipt_sha256,provider_read_performed:true,
    independently_verified:false,execution_authorized:false,final_signal_integrity:finalSignal});
  }
  if(savedWorkAdvisory&&(process.env.VERCEL_ENV!=='preview'||!req.headers?.origin||
     req.headers?.['sec-fetch-site']==='cross-site'||
     !String(req.headers?.['content-type']||'').includes('application/json')||
     Object.keys(req.body).some(key=>!['saved_work_advisory','conversation_id','request_id'].includes(key))))
   fail('SAVED_WORK_ADVISORY_REQUEST_NOT_ALLOWED',403);
  if(req.method==='GET'&&String(req.query?.work_readback||'')==='1'||savedWorkAdvisory){
   const targetRequestId=String((savedWorkAdvisory?req.body?.request_id:req.query?.request_id)||'');
   if(isDiscoveryQuestionRequestId(targetRequestId))fail('EXACT_DISCOVERY_DISALLOWS_WORK_RESUME',403);
   if(!validUuid(targetRequestId))fail('CHAT_REQUEST_ID_INVALID',400);
   const exact=await readPrivateChatRequest(session,{
    conversationId,requestId:targetRequestId});
   const source=exact.messages.find(x=>x.role==='user');
   if(!source)return res.status(200).json({
    ok:true,conversation_id:conversationId,request_id:targetRequestId,
    status:'NO_AUTHENTICATED_SAVED_USER_TURN',
    work_handoff:null,execution_authorized_by_chat:false,
    installation_authorized:false,production_changed:false});
   if(savedWorkAdvisory||String(req.query?.universe_readback||'')==='1'){
    const {evidence:readback,memory,timeObservations,deadlineAdvisories,rereadDeadlineAdvisories}=await readSavedWorkUniverse({session,conversationId,source,
     requestId:targetRequestId,advisory:savedWorkAdvisory});
    const apiKey=savedWorkAdvisory?(process.env.REALITY_STANDALONE_OPENAI_API_KEY):null;
    const freshEvidenceBinding=apiKey&&process.env.REALITY_ISOLATE_CALENDAR_EXACT_ACCESS?await bindChatFreshEvidence({session,db:resolvePrivateConversationDatabase(session),
     conversationId,requestId:targetRequestId,source,apiKey}):undefined;
    const advisory=apiKey?await Universe.reasonAboutSavedWork({source,requestId:targetRequestId,readback,memory,timeObservations,deadlineAdvisories,rereadDeadlineAdvisories,ownerId:session.user_id,freshEvidenceBinding,
     review:context=>reviewSavedWorkInquiry({...context,apiKey,model:process.env.REALITY_CHAT_OPENAI_MODEL})}):null;
    return res.status(200).json({ok:true,conversation_id:conversationId,request_id:targetRequestId,
     universe_readback:readback,verified_experience_approval_available:chatVerifiedExperienceAvailable(),
     fresh_evidence_approval_available:chatVerifiedExperienceAvailable()&&!!process.env.REALITY_ISOLATE_CALENDAR_EXACT_ACCESS,
     ...(savedWorkAdvisory?{universe_advisory:advisory,
      universe_memory_status:memory?.status??'SCOPED_MEMORY_UNAVAILABLE_NOT_ABSENCE'}:{}),execution_authorized_by_chat:false,
     installation_authorized:false,production_changed:false});
   }
   const read=await readOwnerChatWorkHandoff({session,conversationId,dbFactory:()=>resolvePrivateConversationDatabase(session)});
   if(!read)return res.status(200).json({
    ok:true,conversation_id:conversationId,request_id:targetRequestId,
    status:'WORK_HANDOFF_READBACK_UNAVAILABLE',
    work_handoff:null,execution_authorized_by_chat:false,
    installation_authorized:false,production_changed:false});
   const matches=read.items.filter(x=>
    x.request_id===targetRequestId&&x.source_ref===source.source_ref);
   if(matches.length>1)fail('CHAT_WORK_INTAKE_IDENTITY_AMBIGUOUS',503);
   const item=matches[0]||null;
   return res.status(200).json({
    ok:true,conversation_id:conversationId,request_id:targetRequestId,
    status:item?'AUTHENTICATED_WORK_INTAKE_RECORD_VERIFIED':
     'NO_MATCHING_WORK_INTAKE_RECORD',
    work_handoff:item?{
     status:item.status,shift_id:item.shift_id,
     source_ref:item.source_ref,request_id:item.request_id,
     diagnosis_status:item.diagnosis_status,
     selected_source_refs:item.selected_source_refs,
     work_chain:item.work_chain,
     // Only source-matched, service-read model development receipts appear
     // in the original conversation. No model wording can mint execution.
     development:item.development&&
      /^work:[a-f0-9]{32}$/.test(item.development.original_work_id||'')&&
      item.development.installation_authorized===false&&
      item.development.production_changed===false?{
       original_work_id:item.development.original_work_id,
       phase:String(item.development.phase||'QUEUED'),
       evidence:item.development.evidence||null,
       installation_authorized:false,production_changed:false
      }:null,
     worker_invocation_claimed:item.worker_invocation_claimed,
     execution_authorized_by_chat:false,
     installation_authorized:false,production_changed:false,
    }:null,
    execution_authorized_by_chat:false,
    installation_authorized:false,production_changed:false});
  }
  const selectedTurn=req.method==='POST'&&(Object.hasOwn(req.body??{},'discovery_question')||
    isDiscoveryQuestionRequestId(req.body?.request_id));
  const history=await (async()=>{
   if(selectedTurn)return readPrivateChatRequest(session,{conversationId,requestId:req.body?.request_id});
   const history=await readPrivateChat(session,conversationId);
   return history;
  })();
  const readDb=req.method==='GET'?resolvePrivateConversationDatabase(session):null;
  if(req.method==='GET'){
   const context=await collectOptionalChatEvidence([
    {id:'operational_incidents',
     read:()=>readOwnerOperationalIncidentChatBriefing({session,db:readDb}),
     validate:v=>v?.status==='OWNER_OPERATIONAL_INCIDENT_CHAT_BRIEFING_READ_ONLY'&&
      v.owner_scope_verified===true&&v.original_job_authorized_by_chat===false,
     fallback:null},
    {id:'work_handoff',read:()=>readOwnerChatWorkHandoff({session,conversationId,dbFactory:()=>readDb}),
     validate:v=>v!==null&&typeof v==='object',fallback:null},
    {id:'owner_originals',read:()=>readOwnerOriginalWorkForChat({session,db:readDb}),
     validate:v=>v?.status==='OWNER_SCOPED_ORIGINAL_WORK_INDEPENDENT_READBACK',fallback:null},
    {id:'weekly_queue',read:()=>readOwnerWeeklyCandidateQueueForChat({session,db:readDb}),
     validate:v=>typeof v?.status==='string'&&
      (v.status.startsWith('CHAT_WEEKLY_QUEUE_')||
       v.status==='CHAT_WEEKLY_SOURCE_CANDIDATES_VERIFIED'),fallback:null}
   ],{timeoutMs:2500});
   return res.status(200).json({ok:true,conversation_id:conversationId,
    messages:history.messages,
    reply_readback:summarizeSavedChatReplyReadback(history.messages),
    ...(ppfTrial?.owner===session.user_id&&process.env.REALITY_ISOLATE_ORDINARY_CHAT_REVIEW==='1'?
      {ordinary_reply_review_ids:history.messages.filter(m=>m.role==='user'&&
       validUuid(m.request_id)&&!isDiscoveryQuestionRequestId(m.request_id)&&
       Date.parse(m.created_at)+1800000>Date.now()&&isProportionalReadOnlyChat({message:m.text}))
       .map(m=>m.request_id)}:{}),
     isolated_rehearsal_review:isolatedRehearsalReview({session,conversationId,messages:history.messages}),
    work_handoff:context.values.work_handoff,
    operational_incidents_readback:context.values.operational_incidents,
    original_work_readback:context.values.owner_originals,
    weekly_queue_readback:context.values.weekly_queue,
    contextual_readback_status:context.status,
    contextual_readbacks_unavailable:context.unavailable,
    continuity:{
     history_source:'AUTHENTICATED_SUPABASE_RLS',
     recovered_messages:history.messages.length,
     coverage:history.history_status,older_messages_may_be_missing:history.older_missing
    }});
  }
  if(!String(req.headers?.['content-type']||'').includes('application/json'))
   fail('CHAT_JSON_REQUIRED',415);
  const requestId=String(req.body?.request_id||''),text=String(req.body?.message||'').trim();
  if(!validUuid(requestId)||!text||text.length>6000)fail('CHAT_MESSAGE_INVALID',400);
  // This field originates only from the signed-in USER's explicit UI action,
  // never from the LLM, conversation text, reviewer or default prompt parser.
  const discoveryQuestion=req.body?.discovery_question;
  let selectedDiscovery=null;
  if(discoveryQuestion!==undefined||isDiscoveryQuestionRequestId(requestId)){
   if(!req.headers?.origin||req.headers?.['sec-fetch-site']==='cross-site'||
      !discoveryQuestion||Object.keys(discoveryQuestion).sort().join(',')!=='nonce,receipt_sha256'||
      Object.keys(req.body).some(k=>!['conversation_id','request_id','message','discovery_question'].includes(k))||
      discoveryQuestionRequestId({conversationId,nonce:discoveryQuestion.nonce,receipt:discoveryQuestion.receipt_sha256})!==requestId)
    fail('EXACT_DISCOVERY_QUESTION_SCOPE_INVALID',409);
   selectedDiscovery=await readExactSelectedDiscovery({session,db:resolvePrivateConversationDatabase(session),
    receipt:discoveryQuestion.receipt_sha256});
   if(!selectedDiscovery||(githubTrialOnly&&selectedDiscovery.source_ref!=='provider:github-work:maloney2323/Reality'))
    fail('EXACT_DISCOVERY_ADVISORY_NOT_CURRENT',409);
  }
  const goalCommand=req.body?.goal_command;
  if(goalCommand!==undefined&&goalCommand!==null&&
     goalCommand!=='SET_ACTIVE'&&goalCommand!=='START_DETOUR')
   fail('CHAT_GOAL_COMMAND_NOT_SUPPORTED',400);
  // Stronger anti-CSRF requirement for durable user-goal changes. Ordinary
  // read-only chat can follow the existing session origin checks.
  if(goalCommand&&(!req.headers?.origin||
     req.headers?.['sec-fetch-site']==='cross-site'))
   fail('CHAT_GOAL_COMMAND_SAME_ORIGIN_REQUIRED',403);
  if(goalCommand&&text.length>700)
   fail('CHAT_GOAL_COMMAND_TEXT_TOO_LONG',400);
  const existing=history.messages.filter(m=>m.request_id===requestId);
  const previouslySavedUser=existing.find(x=>x.role==='user'&&x.text===text);
  if(existing.length&&(!previouslySavedUser||
     existing.some(x=>x.role==='user'&&x.text!==text)))
   fail('CHAT_REQUEST_ID_CONTENT_MISMATCH',409);
  if(existing.length){
   const prior=existing.find(x=>x.role==='assistant');
   if(prior){
    const finalSignal=Universe.inspectConversationReturn({message:text,answer:prior.text,requestId,
     sourceRef:previouslySavedUser.source_ref,replayed:true,
     originSignal:Number.isFinite(Date.parse(previouslySavedUser.created_at||''))?Universe.receiveAuthenticatedOrigin({
      message:text,requestId,sourceRef:previouslySavedUser.source_ref,observedAt:previouslySavedUser.created_at}):null});
    return res.status(200).json({ok:true,conversation_id:conversationId,
     answer:prior.text,replayed:true,final_signal_integrity:finalSignal,
     ...(selectedDiscovery?{read_only_conversation:true,original_request_id:requestId,
      selected_discovery_receipt_sha256:selectedDiscovery.decision_receipt_sha256,
      provider_read_performed:false,independently_verified:false,execution_authorized:false}:{}),continuity:{
      history_source:'AUTHENTICATED_SUPABASE_RLS',
      current_answer_persisted:true,coverage:selectedDiscovery?'EXACT_SAVED_REQUEST':history.history_status,
      recovered_messages:history.messages.length,older_messages_may_be_missing:selectedDiscovery?null:history.older_missing},
     execution:{status:'NOT_EXECUTED',external_actions_authorized:false}});
   }
   // A user turn durably saved by the fast intake can continue through
   // governed cognition with the SAME request ID, without another insert.
  }
  // Inspect the actual immutable scoped ledger before saving another user
  // message. Only a fully hash-verified non-consequential terminal fork may
  // start a new, explicitly linked read-only recovery segment.
  const scope=createHash('sha256').update(session.user_id+'|'+conversationId).digest('hex');
  // Text never selects another intelligence pipeline. The only separate
  // transaction is an explicit authenticated UI command that changes a goal.
  const readOnlyTurn=goalCommand==null;
  const workInstruction=!isProportionalReadOnlyChat({message:text});
  if(exactOrdinary&&(!readOnlyTurn||workInstruction))fail('CHAT_ORDINARY_READ_ONLY_REQUIRED',409);
  // Qualify the existing signed work-intake environment BEFORE saving a
  // consequential instruction. This is a precondition for admission, not a
  // second cognition route or a grant of execution authority.
  // Conversation identity and storage are independent of worker configuration.
  // Explicit goal mutation retains every existing goal/authority gate.
  let isolated=null;
  if(selectedDiscovery){
   isolated=resolvePrivateConversationDatabase(session);
  }else if(readOnlyTurn&&!workInstruction){
   isolated=resolvePrivateConversationDatabase(session);
  }else{
  // The isolated preview has the database's shared goal/user publication
  // lock installed. Never permit the older non-atomic assistant insert path.
  if(process.env.REALITY_ATOMIC_GOAL_PUBLICATION_ENABLED!=='true')
   fail('CHAT_ATOMIC_GOAL_PUBLICATION_REQUIRED',503);
  // Use the SAME canonical Continuity + Reliability pipeline as benchmarks,
  // but only on a configuration independently restricted to this signed-in
  // user's isolated preview project. Never silently fall back to unmonitored chat.
  if(process.env.REALITY_UNIVERSE_PERSISTENCE_ENABLED!=='true'||
     process.env.REALITY_CONTINUOUS_RELIABILITY_ENABLED!=='true'||
     process.env.REALITY_SEMANTIC_REVIEW_ENABLED!=='true')
   fail('CHAT_UNIFIED_RELIABILITY_REQUIRED',503);
  isolated=resolveReliabilityBenchmarkDb();
  if(!isolated||isolated.url!==session.config.url||
     isolated.project!==process.env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF)
    fail('CHAT_PRIVATE_LEDGER_SCOPE_MISMATCH',503);

  }
  stage=readOnlyTurn?'READ_ONLY_OWNER_ATOMIC_EPOCH':
   'CONTINUITY_RECONSTRUCTION';
  // The existing atomic owner-epoch database RPC already protects read-only
  // conversational publication. DO NOT gate ordinary answers on a slow
  // full-chain Universe reconstruction: it timed out after ~50 seconds
  // on a real saved owner instruction. Goal changes and work actions still
  // require the original complete hash-verified reconstruction.
  const continuity=readOnlyTurn?Object.freeze({
   scopedRoot:'personal:chat:'+scope,fork_recovery:null,
   verified_prior_goal_cas:null,
   full_continuity_reconstruction_required_for_external_effects:true
  }):await resolvePrivateChatContinuity({
   scopedRoot:'personal:chat:'+scope,principalId:session.user_id,db:isolated
  });
  const scopedRoot=continuity.scopedRoot;
  // Shared Universe projection. Explicit goal mutations still reconstruct
  // and verify the durable spine at their existing authority boundary.
  const makeOwnerUniverseReadModel=({observations,reconciledOriginals=null,continuityHistory=null}={})=>{
   const spine=createContinuitySpine({
    continuityRootId:scopedRoot,worldlineId:scopedRoot,
    subjectId:session.user_id
   });
   return createUniverseInterface({
    rootId:spine.continuity_root_id,worldlineId:spine.worldline_id,worldId:scopedRoot
   }).observe({continuityHistory,currentObservations:observations,reconciledOriginals});
  };
  // The shared evidence projection accepts the uniquely identified owner shift and
  // the same guarded Final Loop return; absence is not evidence of completion.
  const readExactOwnerShift=employeeShiftObservations=>{
   const ownerShiftFacts=(employeeShiftObservations||[]).filter(x=>
   x?.event_kind==='owner_governed_employee_shift_briefing'&&
   x?.source_kind==='AUTHENTICATED_OWNER_SCOPED_SUPABASE_READBACK'&&
   x?.owner_shift_authorization_recorded===true&&
   x?.shift_start_command_already_satisfied===true&&
   ['QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK'].includes(x.shift_status)&&
   /^reality:employee-shift:[a-f0-9-]{36}$/i.test(x.source_ref||'')&&
   x.active_owner_shift_id===x.source_ref.slice('reality:employee-shift:'.length));
   return ownerShiftFacts.length===1?ownerShiftFacts[0]:null;
  };
  const interfaceSpine=createContinuitySpine({continuityRootId:scopedRoot,worldlineId:scopedRoot,subjectId:session.user_id});
  const universe=createUniverseInterface({rootId:interfaceSpine.continuity_root_id,
   worldlineId:interfaceSpine.worldline_id,worldId:scopedRoot});
  if(continuity.fork_recovery&&goalCommand)
   fail('CHAT_FORK_GOAL_MUTATION_REQUIRES_INDEPENDENT_RECONCILIATION',409);
  if(ppfTrial&&!selectedDiscovery&&!exactOrdinary)fail('PPF_OPENAI_TRIAL_SELECTED_DISCOVERY_ONLY',409);
  const key=String(process.env.REALITY_STANDALONE_OPENAI_API_KEY||process.env.OPENAI_API_KEY||'');
  // Save the human utterance BEFORE any cognition, and do not hallucinate
  // continuity success when source persistence fails.
  const recordedUser=previouslySavedUser?
   {source_ref:previouslySavedUser.source_ref,created_at:previouslySavedUser.created_at}:
   await recordPrivateMessage(session,{
    conversationId,requestId,role:'user',text,
   });
  // The immutable saved row fixes identity across retry and publication.
  const originSignal=Universe.receiveAuthenticatedOrigin({message:text,requestId,
   sourceRef:recordedUser.source_ref,observedAt:recordedUser.created_at});
  const salutation=exactOrdinary&&isRoutineSocialTurn(text)&&localSalutation(text);
  if(salutation){
   stage='LOCAL_GREETING';
   const finalSignal=universe.contribute({message:text,answer:salutation,requestId,sourceRef:recordedUser.source_ref,originSignal});
   const savedGreeting=await publishPrivateConversationReply(session,{conversationId,requestId,
    sourceRef:recordedUser.source_ref,text:salutation,db:isolated});
   if(!savedGreeting)fail('CHAT_GREETING_SAVE_UNCONFIRMED',503);
   return finish(200,{ok:true,conversation_id:conversationId,original_request_id:requestId,
    answer:salutation,read_only_conversation:true,execution_authorized:false,
    provider_read_performed:false,final_signal_integrity:finalSignal,
    continuity:{current_answer_persisted:true},reliability:{chat_lane:'LOCAL_GREETING'}});
  }
  if(exactOrdinary)stage='ORDINARY_CHAT_CONSENT';
  const ordinaryModel=exactOrdinary?await ordinaryChatConsent({session,trial:ppfTrial,db:isolated,call:shiftRpc,
   conversationId,requestId,action:'claim',sourceRef:recordedUser.source_ref}):null;
  if(exactOrdinary&&!ordinaryModel)fail('CHAT_ORDINARY_REASONING_APPROVAL_REQUIRED',409);
  if(selectedDiscovery){
   stage='EXACT_DISCOVERY_READ_ONLY_REASONING';
   const current=()=>readExactSelectedDiscovery({session,db:isolated,receipt:discoveryQuestion.receipt_sha256});
   const same=value=>value&&JSON.stringify(value)===JSON.stringify(selectedDiscovery);
   if(!same(await current()))fail('EXACT_DISCOVERY_ADVISORY_NOT_CURRENT',409);
   const explanation=await reasonAboutChat({
    message:text,conversationId,requestId,ownerId:session.user_id,sourceRef:recordedUser.source_ref,originSignal,
    selectedDiscovery,worldlineId:scopedRoot,
    ...(selectedModel()??{apiKey:key,model:process.env.REALITY_CHAT_OPENAI_MODEL||'gpt-4.1-mini'})
   });
   if(!same(await current()))fail('EXACT_DISCOVERY_ADVISORY_NOT_CURRENT',409);
   const answer=explanation.answer+'\n\nThis explains an unverified discovery. No new source check was performed and no action was authorized.';
   const finalSignal=universe.contribute({message:text,answer,requestId,sourceRef:recordedUser.source_ref,originSignal});
   const publication=await publishPrivateConversationReply(session,{
    conversationId,requestId,sourceRef:recordedUser.source_ref,text:answer,db:isolated});
   if(!publication)fail('EXACT_DISCOVERY_REPLY_NOT_CONFIRMED',503);
   return res.status(200).json({ok:true,conversation_id:conversationId,original_request_id:requestId,answer,
    read_only_conversation:true,selected_discovery_receipt_sha256:selectedDiscovery.decision_receipt_sha256,
    provider_read_performed:false,independently_verified:false,execution_authorized:false,
    final_signal_integrity:finalSignal,continuity:{current_answer_persisted:true,
     history_source:'AUTHENTICATED_SUPABASE_RLS'}});
  }
  if(readOnlyTurn&&String(req.headers?.accept||'').includes('application/x-ndjson')&&
     typeof res.write==='function'&&typeof res.end==='function'){
   live={conversation_id:conversationId,request_id:requestId};
   res.status(200);
   res.setHeader('Content-Type','application/x-ndjson; charset=utf-8');
   res.setHeader('X-Content-Type-Options','nosniff');
   activity('ORIGIN_PRESERVED');
  }
  const reconcileSavedConversation=async({publication,answer,finalSignal,discrepancy=null})=>{
   let lineage={status:'CONVERSATIONAL_LINEAGE_UNAVAILABLE',readback_verified:false};
   if(publication&&isolated?.strictSecrets&&isolated.url===session.config.url&&
      process.env.REALITY_UNIVERSE_PERSISTENCE_ENABLED==='true'&&Date.now()-chatStartedAt<54000){
    try{
     const deadline=AbortSignal.timeout(3000);
     const boundedFetch=(url,options={})=>fetch(url,{...options,signal:options.signal?
       AbortSignal.any([deadline,options.signal]):deadline});
     const exactReadback=await readPrivateChatRequest(session,{conversationId,requestId},{fetchImpl:boundedFetch});
     lineage=await universe.reconcile({scopedRoot,conversationId,requestId,sourceRef:recordedUser.source_ref,
      assistantRef:publication.source_ref,userText:text,answer,exactReadback,finalSignal,originSignal,discrepancy,
      persistence:createUniversePostgresPersistence({...isolated,fetchImpl:boundedFetch})});
    }catch{/* A committed reply is never replayed because lineage readback is unavailable. */}
   }
   return lineage;
  };
  // Explicit goal selection is an authenticated state transaction, not a
  // separate model pathway. No model-generated answer or operational claim
  // is published for this command. The shared Chat consumes the goal later.
  if(goalCommand){
   stage='AUTHENTICATED_GOAL_TRANSACTION';
  // RLS readback is the authentication evidence for a USER goal directive.
  // A supplied model answer, client source_ref or username is never accepted.
  let verifiedUserGoalCommand=null;
  if(goalCommand){
   const verified=await readPrivateChat(session,conversationId);
   const saved=verified.messages.find(x=>x.role==='user'&&
    x.request_id===requestId&&x.source_ref===recordedUser.source_ref&&
    x.text===text);
   if(!saved)fail('CHAT_GOAL_SOURCE_READBACK_REQUIRED',503);
   verifiedUserGoalCommand={command:goalCommand,
    user_message:saved.text,source_ref:saved.source_ref,
    request_id:requestId};
  }
  // Root/world scope cannot be forged by the browser or shared across users.
  let goalCommandReceipt=null;
  if(verifiedUserGoalCommand){
   // Commit an authoritative CONVERSATIONAL GOAL only through existing
   // append-only Continuity, before the LLM sees the next state.
   const observedAt=new Date().toISOString();
   const writer=await startContinuityRuntime({
    continuityRootSource:scopedRoot,worldlineSource:scopedRoot,
    subjectId:conversationId,
    signal:originSignal,observedAt,
   });
   // Recover the same already committed goal command after a lost reply;
   // never append a second transition for the same authenticated request.
   const before=projectAuthoritativeUserGoals({
    continuityHistory:await writer.readback(),
    continuityRootId:writer.spine.continuity_root_id,
    worldId:scopedRoot,principalId:session.user_id
   });
   const priorReceipt=before.recent_transition_receipts.find(x=>x.source_request_id===requestId);
   if(priorReceipt){
    if(priorReceipt.operation!==goalCommand||priorReceipt.source_ref!==recordedUser.source_ref)
     fail('CHAT_GOAL_REQUEST_RECEIPT_MISMATCH',409);
    goalCommandReceipt={event_id:priorReceipt.event_id,state:before};
   }else goalCommandReceipt=await appendAuthenticatedUserGoalCommand({
    continuityRuntime:writer,worldId:scopedRoot,principalId:session.user_id,
    command:verifiedUserGoalCommand.command,
    sourceUserMessage:verifiedUserGoalCommand.user_message,
    sourceUserMessageRef:verifiedUserGoalCommand.source_ref,
    sourceRequestId:verifiedUserGoalCommand.request_id,observedAt,
   });
   if(!goalCommandReceipt?.event_id||
      goalCommandReceipt.state?.active_goal?.source_user_message_ref!==
       verifiedUserGoalCommand.source_ref||
      goalCommandReceipt.state?.active_goal?.last_transition_receipt_id!==goalCommandReceipt.event_id||
      goalCommandReceipt.state?.active_goal?.title!==text)
    fail('CHAT_AUTHORIZED_GOAL_READBACK_FAILED',503);
  }

   const goalAtGeneration=goalCommandReceipt.state;
   const authoritySpine=createContinuitySpine({
    continuityRootId:scopedRoot,worldlineId:scopedRoot,subjectId:session.user_id
   });
   stage='GOAL_SNAPSHOT_RECONCILIATION';
   const goalHistory=await createUniversePostgresPersistence({...isolated}).reconstruct({
    continuityRootId:authoritySpine.continuity_root_id,worldlineId:authoritySpine.worldline_id
   });
   const currentGoal=projectAuthoritativeUserGoals({
    continuityHistory:goalHistory,continuityRootId:authoritySpine.continuity_root_id,
    worldId:scopedRoot,principalId:session.user_id
   });
   const publicationGoal=compareAuthenticatedGoalSnapshots({
    expected:goalAtGeneration,current:currentGoal
   });
   if(publicationGoal.status!=='USER_GOAL_SNAPSHOT_CURRENT')
    fail('CHAT_GOAL_CHANGED_DURING_COGNITION_RETRY_NEW_TURN',409);
   // Only the independently read exact command receipt can render this
   // acknowledgement. It is not an LLM draft or proof of a business outcome.
   const answer=goalCommand==='START_DETOUR'?
    'Your temporary conversational objective is recorded. Your previous objective is preserved. No external action was authorized.':
    'Your ongoing conversational objective is recorded. No external action was authorized.';
   const finalSignal=universe.contribute({message:text,answer,requestId,
    sourceRef:recordedUser.source_ref,originSignal});
   stage='ATOMIC_ASSISTANT_PUBLICATION';
   const publication=await publishPrivateAssistantAtomically(session,{
    conversationId,requestId,text:answer,isolatedDb:isolated,
    expectedRevision:goalAtGeneration.transition_count,
    expectedLastEventId:goalAtGeneration.recent_transition_receipts.at(-1)?.event_id||null
   });
   stage='ASSISTANT_DURABILITY_READBACK';
   const check=await readPrivateChat(session,conversationId);
   if(!check.messages.some(x=>x.role==='assistant'&&x.request_id===requestId&&x.text===answer))
    fail('CHAT_ASSISTANT_DURABILITY_NOT_VERIFIED',503);
   const conversationLineage=await reconcileSavedConversation({publication,answer,finalSignal});
   return res.status(200).json({ok:true,conversation_id:conversationId,answer,replayed:false,
    final_signal_integrity:finalSignal,
    continuity:{history_source:'AUTHENTICATED_SUPABASE_RLS',current_answer_persisted:true,
     recovered_messages:check.messages.length,coverage:check.history_status,
     older_messages_may_be_missing:check.older_missing,conversational_signal_lineage:conversationLineage,
     goal_publication_atomicity:'ATOMIC_DATABASE_GOAL_REVISION_AND_ASSISTANT_INSERT'},
    goal_command_receipt:{status:'COMMITTED_TO_EXISTING_CONTINUITY',event_id:goalCommandReceipt.event_id,
     active_goal_id:currentGoal.active_goal_id,grants_execution_authority:false},
    reliability:{chat_lane:'AUTHENTICATED_GOAL_TRANSACTION',
     authoritative_user_goal_state:currentGoal,
     model_invoked:false,goal_snapshot_reconciled:true,independently_verified_semantic_correctness:false,
     business_outcome_verified:false,external_actions_authorized:false},
    execution:{status:'NOT_EXECUTED',external_actions_authorized:false,installation_authorized:false}
   });
  }
  if(!key&&!ordinaryModel)fail('CHAT_MODEL_KEY_NOT_CONFIGURED',503);
  // One shared evidence window. The explicit goal transaction has already returned.
  stage='READ_ONLY_BOUNDED_CONTEXT';
  const recent=history.messages.filter(x=>x.request_id!==requestId).slice(-18);
  const routineSocial=isRoutineSocialTurn(text);
  const designDiscussion=isArchitectureDesignDiscussion(text,recent);
  const requestsOperatingPlan=requestsEmployeeOperatingPlan(text);
  const wantsContext=!routineSocial&&!designDiscussion&&(requestsOperatingPlan||workInstruction||needsRealityCapabilityInspection(text,recent)||/\b(past|present|future|universe|ceo|reality|work|job|shift|goal|history|yesterday|today|tomorrow|remember|progress|status|done|next|revision|release|receipt|approval|worker|continuity|recovery|blocker|capability|capabilities)\b/i.test(text)||
   (/\b(it|that|this|they|them)\b/i.test(text)&&recent.some(t=>t.role==='user'&&needsRealityCapabilityInspection(t.text,[]))));
  // Keep the operational routing intact. Ordinary substantive turns can
  // receive bounded economic coverage, without a phrase whitelist or raw ledger.
  const considersEconomicEvidence=!routineSocial&&!designDiscussion&&!workInstruction;
  const considersOwnerContext=wantsContext||considersEconomicEvidence;
  const comprehensiveRead=wantsContext&&needsRealityCapabilityInspection(text,recent);
  const evidenceBudgetMs=comprehensiveRead?12000:5000;
  const contextStarted=Date.now();
  const inspectIsolate=!!(ordinaryModel&&wantsContext&&isolated?.strictSecrets&&
   isolated.url===session.config.url&&isolated.project===process.env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF);
  const operationalReaders=[
   ...(inspectIsolate?[{id:'work_qualification',
    read:async()=>workSnapshot(await shiftRpc(isolated,'reality_read_owner_work_qualification_status_v1',
     {p_owner:session.user_id},{timeoutMs:1450}),session.user_id),
    validate:v=>v?.read_only===true,fallback:null}]:[]),
   ...(comprehensiveRead||requiresSourceRenderedOperationalReply(text)||isMaintenanceNextStepFollowUp(text)?[{
    id:'maintenance_progress',timeoutMs:6800,
    read:()=>readMaintenanceChatProgress({session,db:isolated,call:shiftRpc}),
    validate:v=>v===null||v?.status==='OWNER_MAINTENANCE_CHAT_PROGRESS_VERIFIED'&&
     v.owner_id===session.user_id&&v.read_only===true&&v.shift_started===false&&
     v.installation_authorized===false&&v.production_changed===false,fallback:null
   }]:[]),
   {id:'registered_capabilities',read:()=>readOwnerRegisteredCapabilities({session,db:isolated}),
    validate:v=>v?.status==='OWNER_BOUND_CAPABILITY_REGISTRY_READBACK'&&v.execution_authorized===false,fallback:null},
   {id:'durable_universe',timeoutMs:evidenceBudgetMs,
    inScope:process.env.REALITY_UNIVERSE_PERSISTENCE_ENABLED==='true'&&isolated?.strictSecrets===true&&
      isolated.project===process.env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF&&isolated.url===session.config.url,
    read:async()=>{
     const spine=createContinuitySpine({continuityRootId:scopedRoot,worldlineId:scopedRoot,subjectId:session.user_id});
     const deadline=AbortSignal.timeout(evidenceBudgetMs-500);
     const history=await createUniversePostgresPersistence({...isolated,fetchImpl:(url,options={})=>fetch(url,{...options,signal:options.signal?AbortSignal.any([deadline,options.signal]):deadline})}).reconstruct({continuityRootId:spine.continuity_root_id,worldlineId:spine.worldline_id});
     // The existing projector validates every supplied event's lineage.
     makeOwnerUniverseReadModel({observations:[],continuityHistory:history});
     return history;
    },validate:v=>Array.isArray(v)&&v.length<=1000,fallback:null},
   {id:'operational_incidents',
    read:()=>readOwnerOperationalIncidentChatBriefing({session,db:isolated}),
    validate:v=>v?.status==='OWNER_OPERATIONAL_INCIDENT_CHAT_BRIEFING_READ_ONLY'&&
     v.owner_scope_verified===true&&v.original_job_authorized_by_chat===false&&
     v.installation_authorized===false,
    fallback:null},
   {id:'primary_mission',
    read:()=>readFreshPersonalAccountMissionState({session}),
    validate:x=>x?.version==='reality-account-primary-business-mission-v1'&&
     x.principal_id===session.user_id&&
     x.source==='OWNER_ACCOUNT_SCOPED_SIGNED_CONTINUITY'&&
     x.execution_authorized===false&&x.external_actions_authorized===false&&
     x.state?.assistant_can_mutate_goals===false,
    fallback:null},
   {id:'work_handoff',timeoutMs:evidenceBudgetMs,read:()=>readOwnerChatWorkHandoff({
      session,conversationId,dbFactory:()=>isolated}),validate:v=>v?.source==='AUTHENTICATED_OWNER_SCOPED_SERVICE_READBACK'&&v.owner_id===session.user_id&&v.conversation_id===conversationId,
      fallback:null},
   // Existing self-audit + exact pinned GitHub source tree. Fast and
   // independent of the employee-shift dashboard's readback success.
   // A model MUST NOT infer "missing engine" from absent optional evidence.
   {id:'self_visibility',timeoutMs:evidenceBudgetMs,read:()=>readOperationalSelfVisibilityForChat({
      session,message:text,priorTurns:recent,
      db:isolated,readBudgetMs:evidenceBudgetMs-1000}),validate:v=>Array.isArray(v?.observations),fallback:null},
   {id:'market',read:()=>readVerifiedMarketStageForChat({
      session,message:text,db:isolated}),validate:Array.isArray,fallback:[]},
   {id:'upgrade',read:()=>readVerifiedResearchUpgradeForChat({
      session,message:text,db:isolated}),validate:Array.isArray,fallback:[]},
   {id:'employee_shift',timeoutMs:evidenceBudgetMs,read:()=>readVerifiedEmployeeShiftForChat({
      session,message:text,db:isolated,briefOnly:true}),validate:Array.isArray,fallback:[]},
   // Same canonical source-review allocation read model as Home. An optional
   // failure may not prevent Chat from replying or become zero scheduled work.
   ...(requestsOperatingPlan?[{id:'employee_operating_plan',timeoutMs:7000,read:()=>
    readOwnerEmployeeOperatingPlanForChat({session,db:isolated}),
    validate:v=>v?.status==='OWNER_EMPLOYEE_OPERATING_PLAN_READ_ONLY'&&v.owner_id===session.user_id&&v.execution_authorized===false,fallback:null}]:[]),
   {id:'weekly_workload',read:()=>readVerifiedWeeklyWorkloadForChat({
      session,message:text}),validate:Array.isArray,fallback:[]},
   {id:'worker_wake',read:()=>readVerifiedIndependentWorkerForChat({
      session,message:text,db:isolated}),
     validate:Array.isArray,fallback:[]},
   {id:'workforce',read:()=>readVerifiedRealityCompanyWorkforceForChat({
      session,message:text,db:isolated}),validate:Array.isArray,fallback:[]},
   {id:'riley_sources',read:()=>readVerifiedRileySourceWorkForChat({
      session,message:text,db:isolated}),validate:Array.isArray,fallback:[]},
   {id:'native263',read:()=>readVerifiedNative263TemporalForChat({
      session,db:isolated}),validate:Array.isArray,fallback:[]},
   {id:'settlements',read:()=>readVerifiedOwnerCompletedWorkForChat({
      session,db:isolated}),validate:Array.isArray,fallback:[]},
   {id:'originals',read:()=>readOwnerOriginalWorkForChat({session,db:isolated}),
      validate:v=>v?.status==='OWNER_SCOPED_ORIGINAL_WORK_INDEPENDENT_READBACK',
      fallback:null},
   // Bounded optional Universe feedback from SAME owner, signed shift,
   // canonical Continuity and independently verified Final Loop settlement.
   // An unavailable read is UNKNOWN; it never blocks ordinary owner Chat.
   {id:'final_loop_universe',timeoutMs:evidenceBudgetMs,read:()=>readChatOwnerTimeHorizonEvidence({
       ownerId:session.user_id,db:isolated,env:process.env
      }),
    // Each horizon has its own explicit unknown status. Keep the
    // owner-scoped read-only projection even if its optional feedback is
    // unavailable; only verified feedback enters the outcome observations.
    validate:x=>x?.status==='REALITY_OWNER_TIME_HORIZON_READ_ONLY'&&
     x.owner_scope_verified===true&&x.read_only===true&&
     x.approved_new_work_by_read===false&&x.shift_started_by_read===false&&
     x.deployment_changed_by_read===false&&x.new_jobs_created_by_read===0,
    fallback:null},
   {id:'weekly_queue',read:()=>readOwnerWeeklyCandidateQueueForChat({session,db:isolated}),
      validate:v=>typeof v?.status==='string'&&
       (v.status.startsWith('CHAT_WEEKLY_QUEUE_')||
        v.status==='CHAT_WEEKLY_SOURCE_CANDIDATES_VERIFIED'),fallback:null},
  ];
  if(considersOwnerContext&&isolated)activity('SCOPED_UNIVERSE_READ');
  const contextReaders=operationalReaders;
  const [operationalContext,economicContext]=await Promise.all([
   wantsContext&&isolated?collectOptionalChatEvidence(contextReaders,{
    timeoutMs:comprehensiveRead?evidenceBudgetMs:1800
   }):{values:Object.fromEntries(contextReaders.map(e=>[e.id,e.fallback])),
    unavailable:wantsContext?['owner_context']:[],
    status:wantsContext?'OPTIONAL_EVIDENCE_PARTIALLY_UNAVAILABLE':'CONVERSATION_ONLY_CONTEXT'},
   considersEconomicEvidence&&isolated?collectOptionalChatEvidence([{
    id:'owner_economic_coverage',read:async()=>
     projectOwnerEconomicEvidenceForChat(await readOwnerShiftFinalValueReceipts({session,db:isolated})),
    validate:Array.isArray,fallback:[]
   }],{timeoutMs:1800}):null
  ]);
  const ctx=economicContext?{...operationalContext,
   values:{...operationalContext.values,...economicContext.values},
   unavailable:[...operationalContext.unavailable,...economicContext.unavailable],
   status:operationalContext.unavailable.length||economicContext.unavailable.length?
    'OPTIONAL_EVIDENCE_PARTIALLY_UNAVAILABLE':'OPTIONAL_EVIDENCE_READBACKS_VERIFIED'
  }:operationalContext;
  optionalContextWaitMs=Date.now()-contextStarted;
  if(comprehensiveRead)console.info('REALITY_CHAT_UNIVERSE_READBACK',ctx.status,
   'unavailable_sources',ctx.unavailable.join(','),'elapsed_ms',optionalContextWaitMs);
  const optionalContext=ctx;
  const {
   primary_mission:ownerMissionReadback,
   operational_incidents:operationalIncidentsReadback,
   work_handoff:chatWorkReadback,
   market:marketStageObservations,upgrade:verifiedUpgradeObservations,
   employee_shift:employeeShiftObservations,worker_wake:workerWakeObservations,
   weekly_workload:weeklyWorkloadObservations,
   workforce:companyWorkforceObservations,riley_sources:rileySourceWorkObservations,
   native263:native263TemporalObservations,settlements:ownerCompletedWorkObservations,
   self_visibility:selfVisibilityReadback
  }=optionalContext.values;
  const selfVisibilityObservations=selfVisibilityReadback?.observations||[];
  const operationalHorizon=wantsContext?projectChatOperationalHorizon({visibility:selfVisibilityReadback,settlements:ownerCompletedWorkObservations}):null;
  // The same signed-in owner already has a durable shift authorization when
  // the verified owner-bound shift readback reports RUNNING/QUEUED. A chat
  // model must NEVER turn a missing original-repair admission into a demand
  // that the owner re-authorize the EXISTING shift.
  const verifiedOwnerShift=readExactOwnerShift(employeeShiftObservations);
  // Recheck the same server-owned read once, alongside cognition. Neither
  // a skipped context read nor an empty verified list is a failure.
  const check=incidentReadCheck(ctx,contextReaders,comprehensiveRead?evidenceBudgetMs:1800);
  if(check&&verifiedOwnerShift&&isolated?.url===session.config.url)
   evidenceReturn=returnConfirmedEvidenceRead({db:isolated,ownerId:session.user_id,
    shiftId:verifiedOwnerShift.active_owner_shift_id,...check});
  stage='OWNER_ORIGINAL_WORK_READBACK';
  const ownerOriginalWork=scopeOwnerOriginalWorkToShift(
   optionalContext.values.originals,verifiedOwnerShift?.active_owner_shift_id||null);
  const ownerWeeklyQueue=optionalContext.values.weekly_queue;
  const reconciledOriginals=reconcileOwnerOriginalStatesForChat({
   ownerOriginalWork,
   finalObservations:[
    ...native263TemporalObservations,...ownerCompletedWorkObservations
   ]
  });
  const reconciliationObservation=reconciledOriginals&&
   reconciledOriginals.source_projection_disagreements.length?
   [Object.freeze({
    entry_id:'reality:owner-original-ledger-reconciliation',
    event_kind:'owner_exact_original_independent_final_receipt_reconciliation',
    source_kind:'RECONCILED_FROM_EXISTING_AUTHENTICATED_OWNER_LEDGER_READBACKS',
    source_ref:'reality:original-ledger-cross-check',
    assertion_time:new Date().toISOString(),
    epistemic_status:'SAME_ORIGINAL_TERMINAL_RECEIPT_PRECEDENCE',
    summary:'One Reality ledger still projects a source admission for an original '+
     'that has a separately verified terminal settlement receipt. '+
     'For these EXACT original work IDs, completed settlement takes priority; '+
     'do not count them as still open: '+
     reconciledOriginals.source_projection_disagreements.map(x=>
      x.original_work_id+' receipt '+x.verified_final_receipt_ref).join(' | ')+
     '. Source projection may need reconciliation; do not replay or reapprove.',
    contradictions:reconciledOriginals.source_projection_disagreements,
    installation_authorized:false,production_changed:false
   })]:[];
  // ONE authenticated Universe observation window supplies Reality and
  // its underlying model in both response modes. Not a second ledger.
  const primaryMission=ownerMissionReadback?.state?.active_goal||null;
  const activePrimaryMission=primaryMission?.goal_id&&
   ownerMissionReadback.state.active_goal_id===primaryMission.goal_id&&
   primaryMission.user_confirmed===true&&primaryMission.status==='ACTIVE'&&
   typeof primaryMission.title==='string'&&primaryMission.title.length<=700&&
   /^supabase:reality_chat_messages:[a-f0-9-]{36}$/i.test(
    primaryMission.source_user_message_ref||'')?
    primaryMission:null;
  const primaryMissionObservation=activePrimaryMission?Object.freeze({
   entry_id:'reality:owner-primary-business-mission',
   event_kind:'owner_confirmed_account_primary_business_mission',
   source_kind:'OWNER_ACCOUNT_SCOPED_SIGNED_CONTINUITY',
   source_ref:activePrimaryMission.source_user_message_ref,
   epistemic_status:'OWNER_CONFIRMED_OBJECTIVE_NOT_BUSINESS_OUTCOME',
   assertion_time:new Date().toISOString(),
   summary:'Owner-confirmed standing business mission: '+
    activePrimaryMission.title+
    '. This defines long-term intent, NOT approval for external execution, '+
    'employment actions, purchases, production deployment, or completion.',
   execution_authorized:false,installation_authorized:false,
   production_changed:false
  }):null;
  const ownerTime=optionalContext.values.final_loop_universe;
  const finalLoopUniverseObservations=Universe.projectOwnerScopedFinalLoopObservations({
   ownerId:session.user_id,shiftId:verifiedOwnerShift?.active_owner_shift_id,
   time:ownerTime,
   requireSharedGuard:process.env.REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED==='true'
  });
  const ownerCurrentUniverseObservations=considersOwnerContext?[
   ...(ctx.values.owner_economic_coverage??[]),
   ...(wantsContext?[
   ...native263TemporalObservations,...ownerCompletedWorkObservations,
   ...projectOwnerCapabilityRegistry(optionalContext.values.registered_capabilities),
   ...projectUniverseAdmissionObservations(optionalContext.values.final_loop_universe?.universe_admission_inventory,session.user_id),
   ...(primaryMissionObservation?[primaryMissionObservation]:[]),
   ...selfVisibilityObservations,
   ...finalLoopUniverseObservations,
   buildRealityProposedEmployeeRoleDiscussionContext(),
   ...marketStageObservations,...verifiedUpgradeObservations,
   ...employeeShiftObservations,...workerWakeObservations,
   ...companyWorkforceObservations,...rileySourceWorkObservations,
   ...weeklyWorkloadObservations,
   ...incidentChatUniverseObservations(operationalIncidentsReadback),
   ...originalWorkObservation(ownerOriginalWork),
   ...reconciliationObservation,...weeklyQueueObservation(ownerWeeklyQueue)
   ]:[])
  ].slice(0,90):[];
  const ownerUniverse=makeOwnerUniverseReadModel({observations:ownerCurrentUniverseObservations,
   reconciledOriginals,continuityHistory:ctx.values.durable_universe??null});
  const conversationGoal=Universe.projectConversationGoalContext({
   continuityHistory:ctx.values.durable_universe??null,
   continuityRootId:interfaceSpine.continuity_root_id,worldId:scopedRoot,principalId:session.user_id
  });
  const provisionalGoalEvidence=Universe.projectConversationGoalEvidence({
   continuityHistory:ctx.values.durable_universe??null,
   continuityRootId:interfaceSpine.continuity_root_id,worldId:scopedRoot,principalId:session.user_id,
   currentUserMessage:text,currentUserSourceRef:recordedUser.source_ref,
   verifiedConversationTurns:history.messages.filter(x=>x.request_id!==requestId&&x.role==='user')
    .slice(-240).map(x=>({role:x.role,text:x.text,source_ref:x.source_ref})),
   conversationHistoryMayBeIncomplete:history.older_missing===true
  });
  // All conversational model replies use this one route. Explicit goal
  // transactions have already returned their independently checked receipt.
  {
   const t=ownerTime;
   const shift=verifiedOwnerShift;
   const mission=activePrimaryMission;
   const scopedReturn=finalLoopUniverseObservations;
   const currentHandoff=prepareExistingWorkContinuationReply({
    ownerId:session.user_id,conversationId,requestId,sourceRef:recordedUser.source_ref,
    handoff:chatWorkReadback,shift
   }).work_handoff;
   stage='READ_ONLY_MODEL_COGNITION';
   const quickStart=Date.now();
   const advisory=await reasonAboutChat({
    message:text,conversationId,requestId,ownerId:session.user_id,sourceRef:recordedUser.source_ref,originSignal,
    verifiedPriorTurns:recent,provisionalGoalEvidence,worldlineId:scopedRoot,
    ...(ordinaryModel??{apiKey:key,model:process.env.REALITY_CHAT_OPENAI_MODEL||'gpt-4.1-mini'}),
    authenticatedChatMemory:universe.projectAuthenticatedChatMemory({messages:history.messages,requestId}),
    readAuthenticatedChatHistory:ordinaryModel?null:async({terms,signal})=>{
     const timeout=AbortSignal.timeout(3000);
     const observed=await searchPrivateChatHistory(session,{conversationId,requestId,terms},{
      fetchImpl:(url,options={})=>fetch(url,{...options,signal:signal?AbortSignal.any([signal,timeout]):timeout})
     });
     return {status:observed.status,more_matches:observed.more_matches,
      entries:universe.projectAuthenticatedChatMemory({messages:observed.messages,requestId})};
    },
    operationalTimeHorizon:operationalHorizon,maintenanceProgress:optionalContext.values.maintenance_progress??null,
    employeeOperatingPlan:requestsOperatingPlan?optionalContext.values.employee_operating_plan:null,
    currentWorkHandoff:currentHandoff,
    comprehensiveRead,requireClaimAssessment:workInstruction,integratedClaimReview:true,onActivity:activity,
    publicResearchEnabled:!ordinaryModel&&isPublicResearchRequest(text),
    publishedResearchReferences:publishedReferencesForChat(text),
    // Optional hosted public research for general conversation. Owner-scoped
    // operational evidence and private history are never submitted to the
    // hosted search lane; the same cognitive runtime selects its read tool.
    publicResearchAvailable:!ordinaryModel&&process.env.REALITY_CHAT_PUBLIC_RESEARCH_AUTO_ENABLED==='true'&&
      isStandalonePublicResearchCandidate(text),
    ownerContext:considersOwnerContext?Universe.projectOwnerConversationContext({
     projection:ownerUniverse,conversationGoal,shift,handoff:currentHandoff,
     selfVisibilityObservations,ownerTime:t,finalLoopObservations:scopedReturn,
     mission,incidents:operationalIncidentsReadback,
     weeklyWorkload:weeklyWorkloadObservations[0]?.weekly_workload_insight,
     originalWork:ownerOriginalWork,reconciledOriginals,weeklyQueue:ownerWeeklyQueue,
     sourceStatus:ctx.status,unavailableSources:ctx.unavailable
    }):null,
    operationalInspection:inspectIsolate?inspectionContext(operationalContext):null,
    verifiedUniverseObservations:ownerUniverse.observations,
    recordClaimAssessment:async({answer,assessment})=>{
     // Only assessed operational replies use the canonical writer. Ordinary
     // Chat never waits on a history reconstruction. Enforce a shared time
     // budget and exact preview credentials; never fall back to production.
     const ledgerDb=resolveReliabilityBenchmarkDb();
     if(!isolated||!ledgerDb||ledgerDb.url!==isolated.url||
        process.env.REALITY_UNIVERSE_PERSISTENCE_ENABLED!=='true')throw Error('CHAT_READ_ONLY_CLAIM_LEDGER_UNAVAILABLE');
     const deadline=AbortSignal.timeout(5000);
     const observedAt=new Date().toISOString();
     const runtime=await startContinuityRuntime({
      continuityRootSource:scopedRoot,worldlineSource:scopedRoot,subjectId:conversationId,
      signal:originSignal,observedAt,
      fetchImpl:(url,options={})=>fetch(url,{...options,signal:options.signal?
       AbortSignal.any([deadline,options.signal]):deadline})
     });
     return recordReadOnlyOutputClaimAssessment({runtime,requestId,sourceRef:recordedUser.source_ref,answer,assessment,
      readbackGaps:ctx.readback_gaps??[]});
    }
   });
   let replyAnswer=advisory.answer,maintenanceFollowUp=advisory.maintenance_follow_up;
   if(maintenanceFollowUp?.status==='EXACT_MAINTENANCE_DECISION_READ_ONLY'){
    const {inspectMaintenanceFollowUpInController}=await import('./governed-worker-release-control-plane.js');
    // A bounded inspection can verify current controller eligibility. It
    // cannot prepare an approval, stage an artifact or dispatch a worker.
    let timer;
    const deadline=AbortSignal.timeout(5000);
    let checked;
    try{
     checked=await Promise.race([
      inspectMaintenanceFollowUpInController({session,db:isolated,decision:advisory.maintenance_follow_up,
       fetchImpl:(url,options={})=>fetch(url,{...options,signal:options.signal?
        AbortSignal.any([options.signal,deadline]):deadline})}),
      new Promise(resolve=>{timer=setTimeout(()=>resolve({
       status:'EXACT_CONTROLLER_READBACK_UNAVAILABLE',read_only:true,
       release_switch_attempted:false,dispatch_attempted:false,execution_authorized:false}),5000)})
     ]);
    }finally{clearTimeout(timer);}
    const finding={
     PREVIEW_RELEASE_CONTROLLER_SCOPE_NOT_ENABLED:'This Chat preview is not authorized for release-control inspection or activation.',
     MAINTENANCE_DECISION_REQUIRES_RECONCILIATION_OR_EVIDENCE:'The recorded decision still requires reconciliation or evidence before release qualification.',
     EXACT_MAINTENANCE_RELEASE_QUALIFIED_NO_PREPARATION:'The controller independently qualified the exact release for this incident. It did not prepare or activate it.',
     ISOLATED_HISTORICAL_CHECKPOINT_VERIFIED_NO_ACTIVATION:'The controller verified the archived checkpoint. That historical evidence does not authorize an isolated run.',
     ISOLATED_CHECKPOINT_ELIGIBLE_FOR_OWNER_APPROVAL:'The controller verified eligibility for an isolation-only approval. It did not approve or start the run.',
     ISOLATED_HISTORICAL_CHECKPOINT_UNVERIFIED_NO_ACTIVATION:'The controller could not verify the archived checkpoint in this isolated preview. No action was authorized.',
     EXACT_CONTROLLER_RELEASE_NOT_QUALIFIED:'The controller did not independently qualify an exact release for this incident.',
     EXACT_CONTROLLER_INCIDENT_DIRECTION_UNVERIFIED:'The controller could not match its current release direction to this exact incident.'
    }[checked.status]||'The exact release-control readback could not be verified.';
    replyAnswer+='\n\n'+finding;
    maintenanceFollowUp={...maintenanceFollowUp,controller_inspection:checked};
   }
   governedCognitionMs=Date.now()-quickStart;
   stage='READ_ONLY_CONVERSATION_PUBLICATION';
   activity('PRESERVING_RESPONSE');
   // Every exit, including deterministic continuation acknowledgements,
   // has one exact final signal after all reasoning/fallback decisions.
   const finalSignal=universe.contribute({message:text,answer:replyAnswer,requestId,
    sourceRef:recordedUser.source_ref,originSignal,
    expectedAnswerHash:advisory.output_claim_assessment?.durable_continuity_receipt_verified===true?
      advisory.output_claim_assessment.released_answer_hash:null});
   let publication=null;
   try{
    if(isolated)publication=await publishPrivateConversationReply(session,{
     conversationId,requestId,sourceRef:recordedUser.source_ref,text:replyAnswer,db:isolated});
   }catch(e){if(Number(e?.status)!==503)throw e;}
   const conversationLineage=await reconcileSavedConversation({publication,answer:replyAnswer,finalSignal,discrepancy:advisory.signal_discrepancy});
   // The exact committed INSERT receipt is the save acknowledgement.
   // A failed write is not called saved; the current request remains recoverable.
   return finish(200,{ok:true,conversation_id:conversationId,answer:replyAnswer,
    read_only_conversation:true,transient_answer_only:!publication,
    final_signal_integrity:finalSignal,
    ...(maintenanceFollowUp?{maintenance_follow_up:maintenanceFollowUp}:{}),
    ...(currentHandoff&&(workInstruction||requiresSourceRenderedOperationalReply(text))?{work_handoff:currentHandoff}:{}),
    original_request_id:requestId,replayed:false,
    continuity:{history_source:'AUTHENTICATED_SUPABASE_RLS',current_answer_persisted:Boolean(publication),
     coverage:history.history_status,recovered_messages:history.messages.length,
     older_messages_may_be_missing:history.older_missing,
     goal_publication_atomicity:publication?'CONVERSATIONAL_EXACT_REQUEST_ATOMIC_INSERT':'UNAVAILABLE',
     reply_recovery_requires_exact_saved_request:!publication,
     conversational_signal_lineage:conversationLineage},
    reliability:{chat_lane:'PROPORTIONAL_READ_ONLY',transient_answer_not_a_receipt:!publication,
     canonical_epistemic_state:{status:'NOT_ASSERTED_FOR_READ_ONLY_CHAT'},
     output_claim_assessment:advisory.output_claim_assessment,
     signal_integrity:advisory.signal_integrity||null,
     signal_discrepancy:advisory.signal_discrepancy||null,
     universe_handle_access:advisory.universe_handle_access||null,
     universe_history_access:advisory.universe_history_access||null,
     universe_read_session:advisory.universe_read_session||null,
     research_readback:advisory.research_readback||null,
     advisory_repair:advisory.advisory_repair||null,
     independently_verified_semantic_correctness:false,business_outcome_verified:false,external_actions_authorized:false},
    contextual_readback_status:{evidence:ctx.status,unavailable_sources:ctx.unavailable,missing_context_is_not_evidence_of_no_work:true,grants_execution_authority:false},
    execution:{status:'NOT_EXECUTED',external_actions_authorized:false,installation_authorized:false},
    response_timing:{total_ms:Date.now()-chatStartedAt,optional_context_wait_ms:optionalContextWaitMs,governed_cognition_ms:governedCognitionMs}});
  }
 }catch(e){
  const status=Number(e.status)||503;
  const underlying=String(e?.message||'');
  // Never reflect arbitrary provider/database errors or user content.
  // Only fixed categories are exposed; raw provider messages can contain secrets.
  let code=/^[A-Z][A-Z0-9_]{3,119}$/.test(underlying)?underlying:'CHAT_RESPONSE_UNAVAILABLE';
  if(stage==='ORDINARY_CHAT_CONSENT'&&code==='CHAT_RESPONSE_UNAVAILABLE')
   code='CHAT_ORDINARY_REASONING_APPROVAL_UNAVAILABLE';
  if(stage==='READ_ONLY_MODEL_COGNITION' && code==='CHAT_RESPONSE_UNAVAILABLE'){
   const providerCode=String(e?.provider_error||'');
   if(providerCode==='insufficient_quota')code='CHAT_MODEL_INSUFFICIENT_QUOTA';
   else if(providerCode==='model_not_found')code='CHAT_MODEL_NOT_AVAILABLE';
   else if(status===401)code='CHAT_MODEL_AUTHENTICATION_FAILED';
   else if(status===403)code='CHAT_MODEL_PERMISSION_DENIED';
   else if(status===429)code='CHAT_MODEL_RATE_LIMITED';
   else if(status===400||status===422)code='CHAT_MODEL_REQUEST_REJECTED';
   else if(status===404)code='CHAT_MODEL_NOT_AVAILABLE';
   else if(e?.name==='TimeoutError'||e?.name==='AbortError')code='CHAT_MODEL_REQUEST_TIMEOUT';
   else if(Number(e?.status)>=500)code='CHAT_MODEL_PROVIDER_UNAVAILABLE';
   else if(e?.name==='TypeError')code='CHAT_MODEL_TRANSPORT_OR_RUNTIME_FAILURE';
   else if(e?.name==='SyntaxError')code='CHAT_MODEL_RESPONSE_PARSE_FAILED';
   else code='CHAT_MODEL_UNCLASSIFIED_FAILURE';
  }
  console.warn('REALITY_CHAT_STAGE_FAILURE',stage,code,
   'elapsed_ms',Date.now()-chatStartedAt);
  return finish(status,{ok:false,error:code,
   stage,response_timing:{total_ms:Date.now()-chatStartedAt,
    optional_context_wait_ms:optionalContextWaitMs,
    governed_cognition_ms:governedCognitionMs},
   request_saved_state:'CHECK_AUTHENTICATED_HISTORY',
   execution_authorized:false,installation_authorized:false});
 }finally{
  // finish() has sent the reply. Keep the bounded evidence return attached
  // to the handler on both success and error, without delaying publication.
  if(evidenceReturn){
   const observed=await evidenceReturn.catch(()=>null);
   console.info('REALITY_CHAT_EVIDENCE_RETURN',observed?.status??'READ_RETURN_UNCONFIRMED');
  }
 }
};
}

export default createPersonalChatHandler();
