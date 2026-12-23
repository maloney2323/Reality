// One-off, data-free smoke check on the exact registered protected Preview.
// This calls only the existing diagnostic ledger + its exact synthetic queue topic.
// The pre-staged native nonce, deployment, project and origin are still mandatory.
import {pathToFileURL} from 'node:url';
import {privateChatConfig} from '../src/reality-private-chat-auth-v0.1.js';
import {resolvePrivateConversationDatabase} from '../src/reality-private-chat-store-v0.1.js';
import {bindIsolateWorkTransportProbe,PROBE_KIND,PROBE_TOPIC} from '../src/reality-isolate-work-transport-probe-v1.mjs';

export async function checkBuild({env=process.env,args=process.argv.slice(2),now=Date.now,fetchImpl=fetch,makeQueue}={}){
 const [nonce, expiry]=args;
 const expires=Number(expiry),delta=expires-Math.floor(now()/1000);
 if(args.length!==2||!(/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/).test(nonce??'')||
    !/^\d{10}$/.test(expiry??'')||delta<100||delta>300||
    env.VERCEL!=='1'||env.VERCEL_ENV!=='preview'||env.VERCEL_PROJECT_ID!=='prj_5A3b0WG9IuvzyEUBw9tD9v8jcha8'||
    env.VERCEL_GIT_COMMIT_REF!=='reality/isolated-openai-governance-gateway-20261108'||
    env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!=='txqgqqievsttobujcsli'||
    !env.VERCEL_OIDC_TOKEN) return 'SKIPPED_UNREGISTERED_BUILD_CONTEXT';
 const config=JSON.parse(env.REALITY_ISOLATE_EXACT_EMPLOYEE_DELIVERY??'null');
 const auth=privateChatConfig(env);
 const db=resolvePrivateConversationDatabase({user_id:config?.owner,config:auth},env);
 const queue=makeQueue?await makeQueue():new (await import('@vercel/queue')).QueueClient({region:'iad1'});
 const probe=bindIsolateWorkTransportProbe({env,config,db,now,fetchImpl,queue:{
  send(topic,message,options){
   if(topic!==PROBE_TOPIC||message.kind!==PROBE_KIND||message.nonce!==nonce||
      message.expires!==expires||message.deployment!==env.VERCEL_DEPLOYMENT_ID||
      message.origin!=='https://'+env.VERCEL_URL)throw Error('NON_DIAGNOSTIC_SEND_BLOCKED');
   return queue.send(topic,message,{...options,delaySeconds:55,retentionSeconds:300});
  }
 }});
 if(!probe)return 'HOST_BINDING_UNAVAILABLE';
 // owner is solely the configured namespace; no owner session or consent is asserted.
 const r=await probe.runOwner({owner:config.owner,nonce,expires,action:'launch'});
 return ['WORK_TRANSPORT_PROBE_SUBMITTED','WORK_TRANSPORT_PROBE_CONFIRMED'].includes(r?.status)?r.status:'NATIVE_PROBE_NOT_ADMITTED';
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href){
 try { console.log('Reality Work queue check: '+await checkBuild()); }
 catch(error){
  const known=new Set(['WORK_TRANSPORT_PROBE_LEDGER_UNAVAILABLE','WORK_TRANSPORT_PROBE_SEND_UNCONFIRMED','NON_DIAGNOSTIC_SEND_BLOCKED']);
  console.log('Reality Work queue check: '+(known.has(error?.message)?error.message:'HOST_CHECK_UNAVAILABLE'));
 }
}
