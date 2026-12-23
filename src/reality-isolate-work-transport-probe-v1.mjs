import {createHmac,timingSafeEqual,randomBytes} from 'node:crypto';

export const PROBE_KIND='REALITY_EXACT_PREVIEW_QUEUE_PROBE_V1';
export const PROBE_TOPIC='reality-universe-external-evidence-v1';
const domain='reality-work-queue-roundtrip-v1';
const project='txqgqqievsttobujcsli';
const branch='reality/isolated-openai-governance-gateway-20261108';
const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const dpl=/^dpl_[a-zA-Z0-9]{8,96}$/;
const hex=/^[a-f0-9]{64}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const originRe=/^https:\/\/[a-z0-9][a-z0-9-]{5,90}\.vercel\.app$/;
const keys=['kind','nonce','deployment','origin','expires','mac'];
const rejected=()=>({status:'WORK_TRANSPORT_PROBE_NOT_ADMITTED',execution_authorized:false});
const strict=(x,list)=>x&&typeof x==='object'&&!Array.isArray(x)&&
 Object.keys(x).length===list.length&&list.every(k=>Object.hasOwn(x,k));
const authentic=(a,b)=>hex.test(a??'')&&hex.test(b??'')&&timingSafeEqual(Buffer.from(a,'hex'),Buffer.from(b,'hex'));
const noEffect=x=>x?.execution_authorized===false&&x.approval_activated===false&&x.backlog_read===false&&
 x.model_spend_authorized===false&&x.batch_ready===false;

export function bindIsolateWorkTransportProbe({env=process.env,config,db,queue,fetchImpl=fetch,now=Date.now}={}){
 const deployment=env.VERCEL_DEPLOYMENT_ID,origin=env.VERCEL_URL?'https://'+env.VERCEL_URL:null;
 if(env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!==branch||env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==project||
    !originRe.test(origin??'')||!dpl.test(deployment??'')||env.REALITY_ISOLATE_WORK_QUEUE_PROBE!=='1'||
    env.REALITY_ISOLATE_SIGNED_WORK_BATCH_QUEUE!=='1'||env.REALITY_ISOLATE_EXACT_EMPLOYEE_REVIEW!=='1'||
    env.REALITY_ISOLATE_CEO_REVIEW_REHEARSAL||!uuid.test(config?.owner??'')||!hex.test(config?.delivery_seed??'')||
    Date.parse(config?.expires_at)<=now()||!Number.isFinite(Date.parse(config?.expires_at))||
    db?.strictSecrets!==true||db.project!==project||db.url!=='https://'+project+'.supabase.co'||!db.secretKey||
    typeof queue?.send!=='function')return null;
 const key=createHmac('sha256',Buffer.from(config.delivery_seed,'hex')).update(domain+':probe-key').digest();
 const sign=(phase,nonce,expires)=>createHmac('sha256',key).update(
  [domain,phase,project,deployment,origin,nonce,String(expires)].join('\n')).digest('hex');
 const invoke=async(phase,nonce,expires,mac)=>{
  const response=await fetchImpl(db.url+'/rest/v1/rpc/reality_isolate_work_transport_probe_v1',{
   method:'POST',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(3500),
   headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
   body:JSON.stringify({p_phase:phase,p_owner:config.owner,p_deployment:deployment,p_origin:origin,
    p_nonce:nonce,p_expires:expires,p_mac:mac})
  });
  if(!response?.ok)throw Error('WORK_TRANSPORT_PROBE_LEDGER_UNAVAILABLE');
  return response.json();
 };
 const current=expires=>Number.isSafeInteger(expires)&&expires>Math.floor(now()/1000)&&expires<=Math.floor(now()/1000)+300&&
   expires<=Math.floor(Date.parse(config.expires_at)/1000);
 // Owner session is identity only, not an investigation or work approval.
 const runOwner=async({owner,nonce,expires,action}={})=>{
  if(owner!==config.owner||!uuid.test(nonce??'')||!current(expires)||!['launch','read'].includes(action))return rejected();
  const ledger=await invoke(action,nonce,expires,sign(action,nonce,expires));
  if(!noEffect(ledger))return rejected();
  if(ledger.status==='WORK_TRANSPORT_PROBE_CONFIRMED'&&sha.test(ledger.receipt??''))return ledger;
  if(action==='read'&&ledger.status==='WORK_TRANSPORT_PROBE_PENDING')return ledger;
  if(action!=='launch'||ledger.status!=='WORK_TRANSPORT_PROBE_PENDING')return rejected();
  const delivery={kind:PROBE_KIND,nonce,deployment,origin,expires,mac:sign('confirm',nonce,expires)};
  const sent=await queue.send(PROBE_TOPIC,delivery,{idempotencyKey:domain+':'+deployment+':'+nonce,retentionSeconds:3600});
  if(typeof sent?.messageId!=='string'||!sent.messageId)throw Error('WORK_TRANSPORT_PROBE_SEND_UNCONFIRMED');
  return {...ledger,status:'WORK_TRANSPORT_PROBE_SUBMITTED'};
 };
 const deliverAuthenticated=async(delivery,metadata)=>{
  if(metadata?.topicName!==PROBE_TOPIC||!strict(delivery,keys)||delivery.kind!==PROBE_KIND||
   delivery.deployment!==deployment||delivery.origin!==origin||!uuid.test(delivery.nonce??'')||!current(delivery.expires)||
   !authentic(delivery.mac,sign('confirm',delivery.nonce,delivery.expires)))return rejected();
  const ledger=await invoke('confirm',delivery.nonce,delivery.expires,delivery.mac);
  return noEffect(ledger)&&ledger.status==='WORK_TRANSPORT_PROBE_CONFIRMED'&&sha.test(ledger.receipt??'')?ledger:rejected();
 };
 return {runOwner,deliverAuthenticated};
}

// Operator can use the real protected browser session, without a terminal
// cookie export, ad hoc request injector, or project protection override.
export function renderOwnerWorkProbePage(){
 const cspNonce=randomBytes(18).toString('base64');
 const csp="default-src 'none'; script-src 'nonce-"+cspNonce+"'; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'";
 return {csp,html:`<!doctype html><meta charset="utf-8"><title>Reality queue connection check</title>
<h1>Reality queue connection check</h1>
<p>Sends an empty diagnostic message. It does not approve, investigate, or execute work.</p>
<p><label>Diagnostic challenge <input id="probe-nonce" autocomplete="off"></label></p>
<p><label>Challenge expiration (Unix seconds) <input id="probe-expires" inputmode="numeric" autocomplete="off"></label></p>
<button id="probe-launch" type="button">Send diagnostic</button>
<button id="probe-read" type="button">Read diagnostic receipt</button><p id="probe-result" role="status"></p>
<script nonce="${cspNonce}">
async function probe(action){
 const result=document.getElementById('probe-result');
 result.textContent='Checking the private queue…';
 try {
  const response=await fetch(location.pathname+'?work_transport_probe=1',{
   method:'POST',credentials:'same-origin',cache:'no-store',
   headers:{'content-type':'application/json'},
   body:JSON.stringify({action,nonce:document.getElementById('probe-nonce').value.trim(),
   expires:Number(document.getElementById('probe-expires').value)})});
  const body=await response.json();
  result.textContent=response.ok&&body.ok?
   body.probe.status+(body.probe.receipt?' '+body.probe.receipt:''):'Diagnostic not available for this session or challenge.';
  return response.ok&&body.ok?body.probe.status:null;
 }catch{result.textContent='Diagnostic response unavailable.';return null;}
}
document.getElementById('probe-launch').addEventListener('click',()=>probe('launch'));
document.getElementById('probe-read').addEventListener('click',()=>probe('read'));
(async()=>{
 const values=new URLSearchParams(location.hash.slice(1));
 if(values.size!==2||!values.has('nonce')||!values.has('expires'))return;
 const nonce=values.get('nonce'),expires=values.get('expires');
 if(!/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(nonce)||!/^\\d{10}$/.test(expires)||
  Number(expires)<=Math.floor(Date.now()/1000)||Number(expires)>Math.floor(Date.now()/1000)+300)return;
 history.replaceState(null,'',location.pathname+location.search);
 document.getElementById('probe-nonce').value=nonce;
 document.getElementById('probe-expires').value=expires;
 const status=await probe('launch');
 if(status!=='WORK_TRANSPORT_PROBE_SUBMITTED'&&status!=='WORK_TRANSPORT_PROBE_PENDING')return;
 for(let i=0;i<5;i++){
  await new Promise(done=>setTimeout(done,1800));
  if(Number(expires)<=Math.floor(Date.now()/1000)||await probe('read')!=='WORK_TRANSPORT_PROBE_PENDING')return;
 }
})();

</script>`};
}
