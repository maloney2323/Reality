import {createHash} from 'node:crypto';

export const REPOSITORY_BASELINE_KIND='GOVERNED_REPOSITORY_BASELINE_CAPTURE';
const topic='reality-universe-external-evidence-v1';
const repo='maloney2323/Reality', repoId=1388852445;
const api='https://api.github.com/repos/'+repo;
const source='provider:github-work:maloney2323/Reality:baseline';
const guid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const git=/^[0-9a-f]{40}$/;
const sha=/^sha256:[0-9a-f]{64}$/;
const pathShape=/^[A-Za-z0-9_.@+ -]+(?:\/[A-Za-z0-9_.@+ -]+)*$/;
const pathOK=p=>typeof p==='string'&&p.length<=240&&pathShape.test(p)&&p.split('/').every(s=>s!=='.'&&s!=='..'&&s!=='.git');
const hash=x=>'sha256:'+createHash('sha256').update(JSON.stringify(x)).digest('hex');
const denied=status=>({status,execution_authorized:false,model_authorized:false,
 installation_authorized:false,external_actions_authorized:false});
const flags=r=>r?.read_only===true&&r.execution_authorized===false&&r.model_authorized===false&&
 r.installation_authorized===false&&r.external_actions_authorized===false;
const exact=(o,keys)=>o&&typeof o==='object'&&!Array.isArray(o)&&
 Object.keys(o).length===keys.length&&keys.every(k=>Object.hasOwn(o,k));

async function bounded(response,limit){
 if(!response?.ok||response.status!==200||!response.body?.getReader||
 !/^application\/(?:json|vnd\.github\+json)(?:\s*;|$)/i.test(response.headers.get('content-type')??''))
  throw Error('REPOSITORY_BASELINE_PROVIDER_READ_FAILED');
 const length=response.headers.get('content-length');
 if(length!==null&&(!/^\d+$/.test(length)||Number(length)>limit)){
  await response.body.cancel().catch(()=>{});throw Error('REPOSITORY_BASELINE_RESPONSE_TOO_LARGE');
 }
 const reader=response.body.getReader(),decoder=new TextDecoder('utf-8',{fatal:true});
 let n=0,raw='';
 try{
  for(;;){const next=await reader.read();
   if(next.done)break;
   n+=next.value.byteLength;if(n>limit)throw Error('REPOSITORY_BASELINE_RESPONSE_TOO_LARGE');
   raw+=decoder.decode(next.value,{stream:true});
  }
  return JSON.parse(raw+decoder.decode());
 }catch(e){await reader.cancel().catch(()=>{});throw e;}
 finally{reader.releaseLock();}
}

// The initial grant activation and later material-change events use the same
// signed queue and native Ledger. A wake is not a grant, objective or shift.
export function bindRepositoryBaselineIntake({owner,invokeLedger,queue,fetchImpl=fetch,now=Date.now}={}){
 if(!guid.test(owner??'')||typeof invokeLedger!=='function'||typeof queue?.send!=='function')return null;
 return Object.freeze({async capture(notice){
  if(!exact(notice,['kind','owner_id','capture_id'])||notice.kind!==REPOSITORY_BASELINE_KIND||
     notice.owner_id!==owner||!guid.test(notice.capture_id??''))
   return denied('REPOSITORY_BASELINE_NOT_ADMITTED');
  const id=notice.capture_id;
  const claim=await invokeLedger('reserve',{capture_id:id,owner_id:owner});
  const bound=r=>flags(r)&&r.owner_id===owner&&r.capture_id===id&&r.repository_id===repoId;
  if(!bound(claim))return denied('REPOSITORY_BASELINE_NOT_ADMITTED');
  if(claim.status==='REPOSITORY_BASELINE_BUSY')throw Error(claim.status);
  if(['REPOSITORY_BASELINE_NO_CHANGE','REPOSITORY_BASELINE_PUBLISHED'].includes(claim.status))return denied(claim.status);
  if(claim.status==='REPOSITORY_BASELINE_LEASED'){
   const lease=claim.lease_id,ref=claim.commit_sha,grant=claim.grant_revision;
   if(!guid.test(lease??'')||!git.test(ref??'')||!sha.test(grant??'')||
      !['INITIAL_SCOPE_ACTIVATED','AUTHORIZED_REPOSITORY_CHANGE'].includes(claim.cause))
    return denied('REPOSITORY_BASELINE_NOT_ADMITTED');
   const loc={capture_id:id,owner_id:owner,lease_id:lease,commit_sha:ref,grant_revision:grant};
   const current=async(operation)=>{
    const reply=await invokeLedger('access',{...loc,operation});
    if(!bound(reply)||reply.status!=='REPOSITORY_BASELINE_READ_CURRENT'||
      reply.lease_id!==lease||reply.commit_sha!==ref||reply.grant_revision!==grant||reply.operation!==operation)
     throw Error('REPOSITORY_BASELINE_SCOPE_NOT_CURRENT');
   };
   const get=async(suffix,limit,operation)=>{
    await current(operation);
    return bounded(await fetchImpl(api+suffix,{method:'GET',redirect:'error',cache:'no-store',
     signal:AbortSignal.timeout(4500),headers:{accept:'application/vnd.github+json','X-GitHub-Api-Version':'2022-11-28'}}),limit);
   };
   const repoRow=await get('',32000,'REPOSITORY_IDENTITY');
   if(repoRow?.id!==repoId||repoRow.full_name!==repo||repoRow.private!==false||repoRow.visibility!=='public')
    throw Error('REPOSITORY_BASELINE_IDENTITY_MISMATCH');
   const commit=await get('/git/commits/'+ref,64000,'PINNED_COMMIT');
   if(commit?.sha!==ref||!git.test(commit.tree?.sha??''))
    throw Error('REPOSITORY_BASELINE_REVISION_MISMATCH');
   const tree=await get('/git/trees/'+commit.tree.sha,280000,'PINNED_TREE');
   if(tree?.sha!==commit.tree.sha||tree.truncated!==false||!Array.isArray(tree.tree)||tree.tree.length>450)
    throw Error('REPOSITORY_BASELINE_TREE_INCOMPLETE');
   const listed=tree.tree.map(o=>{
    if(!pathOK(o?.path)||!git.test(o.sha??'')||
       !((o.type==='blob'&&['100644','100755','120000'].includes(o.mode))||
       (o.type==='tree'&&o.mode==='040000')||(o.type==='commit'&&o.mode==='160000')))
     throw Error('REPOSITORY_BASELINE_TREE_ENTRY_INVALID');
    return {path:o.path,oid:o.sha,kind:o.type,mode:o.mode};
   }).sort((a,b)=>a.path<b.path?-1:a.path>b.path?1:0);
   if(new Set(listed.map(o=>o.path)).size!==listed.length)throw Error('REPOSITORY_BASELINE_DUPLICATE_ENTRY');
   // History and operational references are selected by the private owner-
   // scoped Ledger, not by repo text or a model. Read current references only.
   await current('OWNER_HISTORY_AND_OPERATIONS');
   const history=await invokeLedger('read_context',loc);
   if(!bound(history)||history.status!=='REPOSITORY_BASELINE_CONTEXT_CURRENT'||
     history.lease_id!==lease||history.commit_sha!==ref||history.grant_revision!==grant||
     !['AVAILABLE','UNAVAILABLE'].includes(history.context_coverage)||!Array.isArray(history.references)||history.references.length>32||
     (history.context_coverage==='UNAVAILABLE'&&history.references.length>0)||
     !history.references.every(r=>exact(r,['kind','receipt_sha256','observed_at'])&&
       ['HISTORICAL_WORK','OPERATIONAL_OBSERVATION','UNRESOLVED_BLOCKER','CAPABILITY_OBSERVATION','VERIFIED_OUTCOME'].includes(r.kind)&&
       sha.test(r.receipt_sha256??'')&&Number.isFinite(Date.parse(r.observed_at))))
    throw Error('REPOSITORY_BASELINE_CONTEXT_UNVERIFIED');
   const references=history.references.slice().sort((a,b)=>a.receipt_sha256<b.receipt_sha256?-1:a.receipt_sha256>b.receipt_sha256?1:0);
   if(new Set(references.map(x=>x.receipt_sha256)).size!==references.length)
    throw Error('REPOSITORY_BASELINE_CONTEXT_DUPLICATE');
   const cutoff=now(), observed=new Date(cutoff).toISOString();
   if(!Number.isSafeInteger(cutoff)||references.some(r=>Date.parse(r.observed_at)>cutoff))
    throw Error('REPOSITORY_BASELINE_OBSERVATION_TIME_INVALID');
   const material={repository_id:repoId,commit_sha:ref,tree_sha:tree.sha,tree_coverage:'PINNED_ROOT_TREE_ONLY',
    ordered_entries:listed,history_coverage:history.context_coverage,references};
   // Nonrecursive inventory is bounded. It is not a claim of full-code or
   // historical coverage. Content reads must be chosen by Universe & scoped.
   await current('COMMIT_BASELINE');
   const saved=await invokeLedger('commit',{...loc,observed_at:observed,material,
    material_sha256:hash(material)});
   if(!bound(saved))return denied('REPOSITORY_BASELINE_NOT_ADMITTED');
   if(saved.status==='REPOSITORY_BASELINE_NO_CHANGE')return denied(saved.status);
   if(saved.status!=='REPOSITORY_BASELINE_COMMITTED')throw Error('REPOSITORY_BASELINE_COMMIT_UNCONFIRMED');
  }else if(claim.status!=='REPOSITORY_BASELINE_PENDING_PUBLICATION')return denied('REPOSITORY_BASELINE_NOT_ADMITTED');
  // After a committed capture, recovery only rereads the exact outbox. The
  // same event ID and idempotency key survive a dropped queue notification.
  const pending=await invokeLedger('publish',{capture_id:id,owner_id:owner});
  if(bound(pending)&&pending.status==='REPOSITORY_BASELINE_PUBLISHED')return denied(pending.status);
  const w=pending?.delivery;
  if(!bound(pending)||pending.status!=='REPOSITORY_BASELINE_PENDING_PUBLICATION'||
     !exact(w,['kind','owner_id','event_id','source_ref','evidence_receipt_sha256'])||
     w.kind!=='EXTERNAL_BUSINESS_OBSERVATION'||w.owner_id!==owner||w.source_ref!==source||
     !guid.test(w.event_id??'')||!sha.test(w.evidence_receipt_sha256??''))
   return denied('REPOSITORY_BASELINE_NOT_ADMITTED');
  const result=await queue.send(topic,w,{idempotencyKey:'external-universe-evidence:'+w.event_id,retentionSeconds:86400});
  if(typeof result?.messageId!=='string'||!result.messageId)throw Error('REPOSITORY_BASELINE_QUEUE_REPLY_UNCONFIRMED');
  const ack=await invokeLedger('ack',{capture_id:id,owner_id:owner,evidence_receipt_sha256:w.evidence_receipt_sha256});
  if(!bound(ack)||ack.status!=='REPOSITORY_BASELINE_PUBLISHED')throw Error('REPOSITORY_BASELINE_ACK_UNCONFIRMED');
  return denied(ack.status);
 }});
}
