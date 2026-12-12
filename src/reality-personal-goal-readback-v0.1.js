// One authenticated user -> one scoped authoritative GoalState readback.
// EXPERIMENTAL preview only. Never accept a goal projection from the browser,
// model or generic reality_principal cookie.
import { createHash } from 'node:crypto';
import { validUuid } from './reality-private-chat-store-v0.1.js';
import { resolveReliabilityBenchmarkDb } from './reality-reliability-db-boundary-v0.1.js';
import { createUniversePostgresPersistence } from './reality-universe-postgres-persistence-v0.1.js';
import { createContinuitySpine } from './reality-continuity-spine-v2.0.js';
import { projectAuthoritativeUserGoals }
 from './reality-authoritative-user-goal-ledger-v0.1.js';

export const PERSONAL_GOAL_READBACK_VERSION='reality-personal-goal-readback-v0.1';

// One verified account-wide primary mission independent of any particular
// Chat conversation. Source is the SAME signed user-goal Continuity events;
// never a model instruction, editable metadata, or an authorization to execute.
export function personalAccountMissionScope({userId}={}){
 if(!validUuid(userId))throw Error('ACCOUNT_MISSION_AUTHENTICATED_OWNER_REQUIRED');
 const root='personal:owner-business-mission:'+
  createHash('sha256').update(
   'reality:owner-primary-business-mission:v1:'+userId).digest('hex');
 return Object.freeze({root,worldline:root,world:root});
}
export async function readFreshPersonalAccountMissionState({
 session,env=process.env,createPersistence=createUniversePostgresPersistence
}={}){
 if(!validUuid(session?.user_id)||!session?.config?.url||
    typeof createPersistence!=='function')
  throw Error('ACCOUNT_MISSION_AUTHENTICATED_SESSION_REQUIRED');
 if(env.VERCEL_ENV!=='preview'||
    env.REALITY_UNIVERSE_PERSISTENCE_ENABLED!=='true')
  throw Error('ACCOUNT_MISSION_PREVIEW_DURABILITY_REQUIRED');
 const db=resolveReliabilityBenchmarkDb(env);
 if(!db||db.url!==session.config.url||
   db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF)
  throw Error('ACCOUNT_MISSION_PRIVATE_PROJECT_MISMATCH');
 return reconstructOwnerAccountMission({ownerId:session.user_id,db,createPersistence});
}

// Reuse the same owner-account Continuity reconstruction from verified server scope.
async function reconstructOwnerAccountMission({ownerId,db,createPersistence}){
 const scope=personalAccountMissionScope({userId:ownerId});
 const spine=createContinuitySpine({
  continuityRootId:scope.root,worldlineId:scope.worldline,
  subjectId:ownerId
 });
 const events=await createPersistence({...db}).reconstruct({
  continuityRootId:spine.continuity_root_id,
  worldlineId:spine.worldline_id
 });
 const state=projectAuthoritativeUserGoals({
  continuityHistory:events,continuityRootId:spine.continuity_root_id,
  worldId:scope.world,principalId:ownerId
 });
 return Object.freeze({
  version:'reality-account-primary-business-mission-v1',
  principal_id:ownerId,scope,state,
  readback_at:new Date().toISOString(),
  source:'OWNER_ACCOUNT_SCOPED_SIGNED_CONTINUITY',
  execution_authorized:false,
  external_actions_authorized:false
 });
}


// Server-only read: caller must already have an authenticated owner or exact signed claim.
export async function readScopedOwnerMissionEvidence({ownerId,db,env=process.env,fetchImpl=fetch}={}){
 if(!validUuid(ownerId)||env.VERCEL_ENV!=='preview'||
    env.REALITY_UNIVERSE_PERSISTENCE_ENABLED!=='true'||
    !db?.strictSecrets||!db.secretKey||typeof fetchImpl!=='function')return null;
 try{
  const expected=resolveReliabilityBenchmarkDb(env);
  if(!expected||expected.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF||
     expected.project!==db.project||expected.url!==db.url)return null;
  const deadline=AbortSignal.timeout(1200);
  return await reconstructOwnerAccountMission({ownerId,db:expected,
   createPersistence:config=>createUniversePostgresPersistence({...config,
    fetchImpl:(url,options={})=>fetchImpl(url,{...options,signal:options.signal?
      AbortSignal.any([deadline,options.signal]):deadline})})});
 }catch{return null;}
}

export function projectScopedOwnerMission({ownerId,readback}={}){
 const absent=status=>Object.freeze({status,owner_id:ownerId||null,mission:null,
  execution_authorized:false,goal_mutation_authorized:false,goal_outcome_verified:false});
 if(!validUuid(ownerId)||readback?.version!=='reality-account-primary-business-mission-v1'||
    readback.principal_id!==ownerId||readback.source!=='OWNER_ACCOUNT_SCOPED_SIGNED_CONTINUITY'||
    readback.scope?.root!==personalAccountMissionScope({userId:ownerId}).root||
    readback.execution_authorized!==false||readback.external_actions_authorized!==false||
    readback.state?.principal_id!==ownerId||readback.state.world_id!==readback.scope.root||
    readback.state.assistant_can_mutate_goals!==false||
    !Number.isSafeInteger(readback.state.transition_count)||readback.state.transition_count<0)
  return absent('CUSTOMER_MISSION_UNAVAILABLE_NOT_ABSENCE');
 const s=readback.state,g=s.active_goal;
 if(g===null&&s.active_goal_id===null)
  return absent(s.transition_count===0?'NO_EXPLICIT_ACCOUNT_MISSION_RECORDED':'NO_ACTIVE_CONFIRMED_ACCOUNT_MISSION');
 if(!g||g.goal_id!==s.active_goal_id||g.user_confirmed!==true||g.status!=='ACTIVE'||
    g.external_execution_authorized!==false||
    typeof g.title!=='string'||!g.title.trim()||g.title.length>700||
    !/^supabase:reality_chat_messages:[0-9a-f-]{36}$/i.test(g.source_user_message_ref||'')||
    !Array.isArray(s.recent_transition_receipts)||!s.recent_transition_receipts.some(r=>r.event_id===g.last_transition_receipt_id&&
      r.goal_id===g.goal_id&&r.principal_id===ownerId&&r.confirmed_by_user===true&&
      r.external_execution_authorized===false))
  return absent('CUSTOMER_MISSION_UNAVAILABLE_NOT_ABSENCE');
 return Object.freeze({status:'OWNER_CONFIRMED_MISSION_EVIDENCE_READ_ONLY',owner_id:ownerId,
  mission:Object.freeze({goal_id:g.goal_id,title:g.title,source_ref:g.source_user_message_ref,
   goal_revision:s.transition_count,goal_transition_receipt_id:g.last_transition_receipt_id,user_confirmed:true}),
  execution_authorized:false,goal_mutation_authorized:false,goal_outcome_verified:false});
}

export function personalGoalScope({userId,conversationId}={}){
 if(!validUuid(userId)||!validUuid(conversationId))
  throw Error('PERSONAL_GOAL_AUTHENTICATED_SCOPE_INVALID');
 const scope='personal:chat:'+createHash('sha256')
   .update(userId+'|'+conversationId).digest('hex');
 return Object.freeze({root:scope,worldline:scope,world:scope});
}

// session must be produced by authenticatedChatSession() after provider /user
// verification. The injection point is reserved for trusted server tests.
export async function readFreshPersonalGoalState({
 session,conversationId,env=process.env,
 createPersistence=createUniversePostgresPersistence,
}={}){
 if(!validUuid(session?.user_id)||!validUuid(conversationId)||
    !session?.config?.url||typeof createPersistence!=='function')
  throw Error('PERSONAL_GOAL_AUTHENTICATED_SCOPE_INVALID');
 if(env.VERCEL_ENV!=='preview'||
    env.REALITY_UNIVERSE_PERSISTENCE_ENABLED!=='true')
  throw Error('PERSONAL_GOAL_PREVIEW_DURABILITY_REQUIRED');
 const isolated=resolveReliabilityBenchmarkDb(env);
 if(!isolated||isolated.url!==session.config.url||
   isolated.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF)
  throw Error('PERSONAL_GOAL_ISOLATED_PROJECT_MISMATCH');
 const scope=personalGoalScope({userId:session.user_id,conversationId});
 const spine=createContinuitySpine({
   continuityRootId:scope.root,worldlineId:scope.worldline,
   subjectId:session.user_id,
 });
 const history=await createPersistence({...isolated}).reconstruct({
  continuityRootId:spine.continuity_root_id,
  worldlineId:spine.worldline_id,
 });
 // projectAuthoritativeUserGoals independently rechecks the entire
 // append-only lineage and user command issuer signatures. No fallback to
 // stored LLM summaries or caller-supplied goal hashes is permitted.
 const state=projectAuthoritativeUserGoals({
  continuityHistory:history,continuityRootId:spine.continuity_root_id,
  worldId:scope.world,principalId:session.user_id,
 });
 return Object.freeze({
  version:PERSONAL_GOAL_READBACK_VERSION,
  principal_id:session.user_id,
  conversation_id:conversationId,
  scope,
  state,
  readback_at:new Date().toISOString(),
  persisted_source:'ISOLATED_CONTINUITY_VERIFIED_READBACK',
  action_authorized_by_readback:false,
 });
}
