import {createHmac,timingSafeEqual} from 'node:crypto';
import {privateChatConfig} from './reality-private-chat-auth-v0.1.js';
import {resolvePrivateConversationDatabase} from './reality-private-chat-store-v0.1.js';
import {bindRecoverableDeadlineIngress,DEADLINE_CONFIRMATION_TOPIC} from './reality-ppf-deadline-recoverable-ingress-v1.js';
import {DEADLINE_TOPIC} from './reality-ppf-deadline-delivery-adapter-v1.js';

const ISOLATE='txqgqqievsttobujcsli';
const BRANCH='reality/isolated-openai-governance-gateway-20261108';
const UUID=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const HASH=/^[a-f0-9]{64}$/;
const commands=new Map([
 ['select reality_internal.confirm_deadline_with_exact_ceo_review_v1($1,$2,$3,$4,$5,$6,$7) as value','confirm'],
 ['select reality_internal.read_exact_ppf_business_deadline_v1($1) as value','read'],
 ['select reality_internal.read_ppf_business_deadline_publication_v1($1,$2,$3) as value','pending'],
 ['select reality_internal.record_ppf_business_deadline_publication_v1($1,$2,$3,$4,$5) as value','ack'],
 ['select reality_internal.observe_ppf_business_deadline_v1($1,$2) as value','observe'],
 ['select reality_internal.read_exact_ceo_deadline_review_event_v1($1,$2,$3,$4) as value','event'],
 ['select reality_internal.claim_exact_ceo_deadline_review_v1($1,$2,$3,$4) as value','claim'],
 ['select reality_internal.record_exact_ceo_deadline_decision_v1($1,$2,$3,$4,$5,$6) as value','record']
]);
const error=(status,code)=>Object.assign(Error(code),{status});

export async function configureIsolatedCeoReview({
 env=process.env,fetchImpl=fetch,now=Date.now,makeQueue,readExecutiveDatabase
}={}){
 if(env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!==BRANCH||
    env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==ISOLATE||!env.VERCEL_DEPLOYMENT_ID)
  throw error(404,'CEO_REHEARSAL_NOT_AVAILABLE');
 const auth=privateChatConfig(env);
 let config;
 try{config=JSON.parse(env.REALITY_ISOLATE_CEO_REVIEW_REHEARSAL||'{}')}catch{throw error(404,'CEO_REHEARSAL_NOT_AVAILABLE')}
 const {owner,capability}=config??{};
 if(!UUID.test(owner??'')||!HASH.test(capability??''))throw error(404,'CEO_REHEARSAL_NOT_AVAILABLE');
 const db=(readExecutiveDatabase??resolvePrivateConversationDatabase)({user_id:owner,config:auth},env);
 if(db?.strictSecrets!==true||db.project!==ISOLATE||db.url!==auth.url||!db.secretKey)
  throw error(404,'CEO_REHEARSAL_NOT_AVAILABLE');
 const provider=makeQueue?await makeQueue():new (await import('@vercel/queue')).QueueClient();
 const queue={
  send(topic,data,opts){
   if(![DEADLINE_TOPIC,DEADLINE_CONFIRMATION_TOPIC].includes(topic))throw Error('CEO_REHEARSAL_TOPIC_NOT_ALLOWED');
   return provider.send(topic,data,opts);
  },
  handleNodeCallback(fn){return provider.handleNodeCallback(fn,{retry:()=>({afterSeconds:10})});}
 };
 const call=async(p_op,p_args)=>{
  const r=await fetchImpl(db.url+'/rest/v1/rpc/reality_isolate_ceo_deadline_rehearsal_v1',{
   method:'POST',headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
   body:JSON.stringify({p_capability:capability,p_op,p_args}),signal:AbortSignal.timeout(6500),cache:'no-store'
  });
  if(!r.ok)throw error(503,'CEO_REHEARSAL_LEDGER_UNAVAILABLE');
  return r.json();
 };
 const ledger={async query(sql,args){
  const op=commands.get(sql);
  if(!op)throw Error('CEO_REHEARSAL_LEDGER_OPERATION_NOT_ALLOWED');
  return {rows:[{value:await call(op,args)}]};
 }};
 const deploymentId=env.VERCEL_DEPLOYMENT_ID;
 const ingress=bindRecoverableDeadlineIngress({environment:'preview',enabled:true,scope:'shift',deploymentId,now,
  attestationKey:createHmac('sha256',capability).update('isolated-ceo-approval-queue-v1').digest(),
  ledger,queue,executiveReviewDb:db});
 function verify(session){
  if(session?.user_id!==owner||session.config?.url!==auth.url)throw error(403,'CEO_REHEARSAL_OWNER_REQUIRED');
 }
 const read=async session=>{
  verify(session);
  const r=await call('card',[owner]);
  if(r?.execution_authorized!==false||!['ONE_REVIEW_READY','APPROVAL_RECORDED','DECISION_RECORDED'].includes(r.status))return null;
  if(r.status!=='ONE_REVIEW_READY')return {status:r.status,execution_authorized:false};
  if(!UUID.test(r.packet_id??'')||!UUID.test(r.expectation_id??'')||
     !/^sha256:[a-f0-9]{64}$/.test(r.continuity_head??'')||
     !/^work:[a-f0-9]{32}$/.test(r.original_work_id??'')||
     typeof r.due_at!=='string'||!(Date.parse(r.due_at)>now()))return null;
  const proof=createHmac('sha256',capability).update(JSON.stringify([
   'isolated-ceo-card-v1',deploymentId,owner,r.packet_id,r.expectation_id,r.due_at,
   r.continuity_head,r.original_work_id,'ONE_ADVISORY_DEADLINE_REVIEW'
  ])).digest('hex');
  return {...r,proof};
 };
 return {
  callback:ingress.queueCallback,
  async card(session){
   const r=await read(session);
   if(r?.status!=='ONE_REVIEW_READY')return r;
   return {status:r.status,proof:r.proof,due_at:r.due_at,original_work_id:r.original_work_id,
    approval_scope:'ONE_ADVISORY_DEADLINE_REVIEW',execution_authorized:false};
  },
  async approve(session,input){
   verify(session);
   if(!input||Object.keys(input).sort().join()!=='choice,proof'||input.choice!=='ONE_ADVISORY_DEADLINE_REVIEW'||
      typeof input.proof!=='string'||!HASH.test(input.proof))throw error(400,'EXPLICIT_CEO_REVIEW_REQUIRED');
   const r=await read(session);
   if(r?.status!=='ONE_REVIEW_READY'||!timingSafeEqual(Buffer.from(input.proof,'hex'),Buffer.from(r.proof,'hex')))
    throw error(409,'CEO_REHEARSAL_APPROVAL_REFRESH_REQUIRED');
   const q=await ingress.acceptOwnerConfirmationWithCeoReview({session,packetId:r.packet_id,
    confirmationId:r.expectation_id,dueAt:r.due_at,expectedContinuityHead:r.continuity_head,
    confirmedCeoReview:'ONE_ADVISORY_DEADLINE_REVIEW'});
   if(q.status!=='DEADLINE_CONFIRMATION_QUEUED_NOT_YET_RECORDED'||q.execution_authorized!==false)
    throw error(503,'CEO_REHEARSAL_QUEUE_UNCONFIRMED');
   return {status:'CEO_APPROVAL_QUEUED_NOT_YET_RECORDED',execution_authorized:false};
  }
 };
}
