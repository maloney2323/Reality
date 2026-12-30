import {createHash} from 'node:crypto';
import {readBoundedGitHubDiscovery} from './reality-github-discovery-source-v1.js';

export const GITHUB_CAPTURE_KIND='GOVERNED_GITHUB_DISCOVERY_CAPTURE';
export const GITHUB_COLLECTION='provider:github-work:maloney2323/Reality';
const topic='reality-universe-external-evidence-v1';
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const digest=x=>'sha256:'+createHash('sha256').update(JSON.stringify(x)).digest('hex');
const hold=status=>({status,execution_authorized:false});

export function bindIsolateGitHubDiscoveryIntake({trial,db,queue,fetchImpl=fetch,now=Date.now}={}){
 if(!trial||db?.project!=='txqgqqievsttobujcsli'||db?.url!=='https://txqgqqievsttobujcsli.supabase.co'||
  db?.strictSecrets!==true||!db.secretKey||typeof queue?.send!=='function')return null;
 const invoke=async(phase,payload)=>{
  const r=await fetchImpl(db.url+'/rest/v1/rpc/reality_isolate_github_evidence_intake_v1',{
   method:'POST',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(4500),
   headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
   body:JSON.stringify({p_capability:trial.attestation,p_trial:trial.trial,p_owner:trial.owner,
    p_deployment:trial.deployment,p_phase:phase,p_payload:payload})});
  if(!r?.ok)throw Error('GITHUB_DISCOVERY_LEDGER_UNAVAILABLE');
  return r.json();
 };
 const send=async(notice,idempotencyKey)=>{
  const r=await queue.send(topic,notice,{idempotencyKey,retentionSeconds:86400});
  if(typeof r?.messageId!=='string'||!r.messageId)throw Error('GITHUB_DISCOVERY_PUBLICATION_UNCONFIRMED');
 };
 const projectSnapshot=snapshot=>{
  if(snapshot?.collection_source_ref!==GITHUB_COLLECTION||snapshot.repository_id!==1388852445||
    snapshot.repository!=='maloney2323/Reality'||snapshot.coverage!=='BOUNDED_PUBLIC_ISSUES_AND_PULL_REQUESTS_ONLY'||
    !Array.isArray(snapshot.records)||snapshot.records.length>40||
    !Number.isFinite(Date.parse(snapshot.observed_at))||!snapshot.records.every(r=>sha.test(r?.provider_revision_sha256??'')&&
     ['ISSUE','PULL_REQUEST'].includes(r.kind)&&Number.isFinite(Date.parse(r.effective_at))&&
     typeof r.compact_observation==='string'&&r.compact_observation.length>0&&r.compact_observation.length<=150))
   throw Error('GITHUB_DISCOVERY_SOURCE_BASIS_INVALID');
  const rows=snapshot.records;
  // Dates/order and statuses are reported facts, never inferred relevance.
  // Round-robin across issue/PR records avoids an all-PR or all-issue digest
  // swallowing every compact slot. Only this explicitly labelled window
  // is admitted to the model, not the raw provider response.
  const issues=rows.filter(r=>r.kind==='ISSUE'),pulls=rows.filter(r=>r.kind==='PULL_REQUEST');
  const lead='GitHub maloney2323/Reality, partial public window ('+rows.length+
   ' records in bounded sample; not full repository; no absence claim). ';
  let observation=lead;
  for(let i=0;i<Math.max(issues.length,pulls.length);i++){
   for(const row of [issues[i],pulls[i]]){
    if(!row)continue;
    const next=observation+row.compact_observation+'; ';
    if(next.length>499)continue;
    observation=next;
   }
  }
  return {checked_at:snapshot.observed_at,effective_at:rows[0]?.effective_at??null,
   source_revision_sha256:digest(rows.map(r=>[r.source_ref,r.provider_revision_sha256])),
   observation:observation.trim(),record_count:rows.length};
 };
 const validDelivery=w=>w?.kind==='EXTERNAL_BUSINESS_OBSERVATION'&&w.owner_id===trial.owner&&
  w.source_ref===GITHUB_COLLECTION&&uuid.test(w.event_id??'')&&sha.test(w.evidence_receipt_sha256??'')&&
  Object.keys(w).length===5;
 return Object.freeze({
  async enqueueCapture(captureId){
   if(!uuid.test(captureId??''))return hold('EXACT_GITHUB_CAPTURE_NOT_ADMITTED');
   const raid=await invoke('ready',{capture_id:captureId});
   if(raid?.status!=='EXACT_GITHUB_CAPTURE_READY'||raid.capture_id!==captureId)
    return hold('EXACT_GITHUB_CAPTURE_NOT_ADMITTED');
   await send({kind:GITHUB_CAPTURE_KIND,owner_id:trial.owner,capture_id:captureId},'github-evidence-capture:'+captureId);
   return hold('EXACT_GITHUB_CAPTURE_ENQUEUED');
  },
  async capture(notice){
   if(notice?.kind!==GITHUB_CAPTURE_KIND||notice.owner_id!==trial.owner||
     !uuid.test(notice.capture_id??'')||Object.keys(notice).length!==3)
    return hold('EXACT_GITHUB_CAPTURE_NOT_ADMITTED');
   const capture_id=notice.capture_id;
   const reserved=await invoke('reserve',{capture_id});
   if(reserved?.status==='GITHUB_CAPTURE_LEASE_BUSY')throw Error(reserved.status);
   if(reserved?.status==='GITHUB_CAPTURE_NO_CHANGE'||reserved?.status==='GITHUB_CAPTURE_ALREADY_PUBLISHED')
    return hold(reserved.status);
   if(reserved?.status==='GITHUB_CAPTURE_LEASED'&&uuid.test(reserved.lease_id??'')){
    const lease_id=reserved.lease_id;
    const stillAuthorized=async()=>((await invoke('access',{capture_id,lease_id}))?.status==='GITHUB_CAPTURE_READ_CURRENT');
    const snapshot=await readBoundedGitHubDiscovery({fetchImpl,now,stillAuthorized});
    const saved=await invoke('commit',{capture_id,lease_id,...projectSnapshot(snapshot)});
    if(saved?.status==='GITHUB_CAPTURE_NO_CHANGE')return hold(saved.status);
    if(saved?.status!=='GITHUB_CAPTURE_COMMITTED')return hold('EXACT_GITHUB_CAPTURE_NOT_ADMITTED');
   }else if(reserved?.status!=='GITHUB_CAPTURE_PENDING_PUBLICATION')
    return hold('EXACT_GITHUB_CAPTURE_NOT_ADMITTED');
   // Recover and check exact current authority immediately before publish.
   const pending=await invoke('publish',{capture_id});
   if(pending?.status==='GITHUB_CAPTURE_ALREADY_PUBLISHED')return hold(pending.status);
   if(pending?.status!=='GITHUB_CAPTURE_PENDING_PUBLICATION'||!validDelivery(pending.delivery))
    return hold('EXACT_GITHUB_CAPTURE_NOT_ADMITTED');
   const w=pending.delivery;
   await send(w,'external-universe-evidence:'+w.event_id);
   const ack=await invoke('ack',{capture_id,receipt:w.evidence_receipt_sha256});
   if(ack?.status!=='GITHUB_CAPTURE_PUBLISHED')throw Error('GITHUB_DISCOVERY_PUBLICATION_ACK_UNCONFIRMED');
   return hold(ack.status);
  },
  invokeLedger:(phase,scope)=>scope?.source_ref===GITHUB_COLLECTION&&
    ['claim','read','record','reconsider_claim','reconsider_current','reconsider_ready'].includes(phase)?invoke(phase,scope):null
 });
}
