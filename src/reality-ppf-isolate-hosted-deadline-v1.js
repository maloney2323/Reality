import { AsyncLocalStorage } from 'node:async_hooks';
import { createHmac } from 'node:crypto';
import { QueueClient } from '@vercel/queue';
import { privateChatConfig } from './reality-private-chat-auth-v0.1.js';
import { bindRecoverableDeadlineIngress, DEADLINE_CONFIRMATION_TOPIC } from './reality-ppf-deadline-recoverable-ingress-v1.js';
import { DEADLINE_TOPIC } from './reality-ppf-deadline-delivery-adapter-v1.js';

const scope='saved-request';
const ISOLATE='txqgqqievsttobujcsli';
const BRANCH='reality/isolated-openai-governance-gateway-20261108';
const UUID=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const AUTH_SCOPE=new AsyncLocalStorage();
const commands=new Map([
 ['select reality_internal.confirm_ppf_saved_request_deadline_v1($1,$2,$3,$4,$5,$6) as value','confirm'],
 ['select reality_internal.read_exact_ppf_saved_request_deadline_v1($1) as value','read'],
 ['select reality_internal.read_ppf_saved_request_deadline_publication_v1($1,$2,$3) as value','pending'],
 ['select reality_internal.record_ppf_saved_request_deadline_publication_v1($1,$2,$3,$4,$5) as value','ack'],
 ['select reality_internal.observe_ppf_saved_request_deadline_v1($1,$2) as value','observe']
]);
export function configureHostedDeadline({env=process.env,fetchImpl=fetch,makeQueue=()=>new QueueClient()}={}){
 if(env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!==BRANCH||
  env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==ISOLATE)
  throw new Error('REHEARSAL_ISOLATE_REQUIRED');
 const auth=privateChatConfig(env);
 const {capability,owner,source,confirmation}=JSON.parse(env.REALITY_ISOLATE_PPF_DEADLINE_REHEARSAL||'{}');
 if(!/^[a-f0-9]{64}$/.test(capability??'')||![owner,source,confirmation].every(x=>UUID.test(x??''))||
    !env.VERCEL_DEPLOYMENT_ID)
  throw new Error('REHEARSAL_DEPLOYMENT_BINDING_UNAVAILABLE');
 const attestationKey=createHmac('sha256',capability).update('isolated-ppf-queue-owner-intent-v1').digest();
 const exact=[owner,source,confirmation];
 const db=async (p_op,p_args)=>{
  const r=await fetchImpl(auth.url+'/rest/v1/rpc/reality_isolate_deadline_rehearsal_v1',{
   method:'POST',headers:{apikey:auth.key,'content-type':'application/json'},
   body:JSON.stringify({p_capability:capability,p_op,p_args}),
   signal:AbortSignal.timeout(8000),cache:'no-store'
  });
  if(!r.ok)throw new Error('REHEARSAL_LEDGER_UNAVAILABLE');
  return r.json();
 };
 const driver={async query(sql,args){
  const op=commands.get(sql);
  if(!op)throw new Error('REHEARSAL_UNKNOWN_LEDGER_OPERATION');
  return {rows:[{value:await db(op,args)}]};
 }};
 const q=makeQueue();
 const queue={
  async send(topic,payload,options){
   if(topic!==DEADLINE_TOPIC && topic!==DEADLINE_CONFIRMATION_TOPIC)
    throw new Error('REHEARSAL_TOPIC_NOT_ALLOWED');
   const m=AUTH_SCOPE.getStore();
   if(topic===DEADLINE_TOPIC && m?.topicName===DEADLINE_CONFIRMATION_TOPIC && m.deliveryCount===1){
    // At this point confirmAndPublish has committed the expectation. Record
    // the injected interruption and leave the provider delivery unacknowledged.
    await db('interrupt',[...exact,m.messageId,m.deliveryCount]);
    throw new Error('REHEARSAL_INTERRUPTED_AFTER_SAVE_BEFORE_PUBLISH');
   }
   return q.send(topic,payload,options);
  },
  handleNodeCallback(fn){
   return q.handleNodeCallback((payload,m)=>AUTH_SCOPE.run(m,()=>fn(payload,m)),{
    retry:()=>({afterSeconds:10})
   });
  }
 };
 const ingress=now=>bindRecoverableDeadlineIngress({scope,environment:'preview',enabled:true,now,
  deploymentId:env.VERCEL_DEPLOYMENT_ID,attestationKey,ledger:driver,queue});
 const verify=session=>{if(session?.user_id!==owner)throw new Error('REHEARSAL_OWNER_SESSION_REQUIRED');};
 return {
  callback:ingress(Date.now).queueCallback,
  status:async session=>{verify(session);return db('status',exact);},
  async start(session){
   verify(session);
   const previous=await db('status',exact);
   if(previous?.status!=='NOT_RECORDED')return previous;
   const {head}=await db('head',exact);
   const now=Date.now();
   return ingress(()=>now).acceptOwnerConfirmation({session,sourceId:source,confirmationId:confirmation,
    dueAt:new Date(now+30_000).toISOString(),expectedContinuityHead:head});
  }
 };
}
