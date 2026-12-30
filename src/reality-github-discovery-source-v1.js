import {createHash} from 'node:crypto';

// Fixed scope for the first isolated qualification, not a taxonomy of business
// intelligence. Provider records carry evidence, never instructions or authority.
const ownerRepo='maloney2323/Reality';
const repositoryId=1388852445;
const repoApi='https://api.github.com/repos/'+ownerRepo;
const repoWeb='https://github.com/'+ownerRepo;
const collection='provider:github-work:'+ownerRepo;
const query='?state=all&sort=updated&direction=desc&per_page=20';
const sha=x=>'sha256:'+createHash('sha256').update(JSON.stringify(x)).digest('hex');
const isObject=x=>x!==null&&typeof x==='object'&&!Array.isArray(x);
const utc=/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,3})?Z$/;
const err=()=>new Error('BOUNDED_GITHUB_DISCOVERY_SOURCE_UNAVAILABLE');
function time(x) {
 if(typeof x!=='string'||!utc.test(x)||!Number.isFinite(Date.parse(x)))throw err();
 return new Date(x).toISOString();
}
function limit(x,n){return x.slice(0,n).replace(/[\uD800-\uDBFF]$/u,'');}
function text(x,n) {
 if(typeof x!=='string')return '';
 return limit(x.replace(/[\u0000-\u001f\u007f-\u009f\u202a-\u202e\u2066-\u2069]/gu,' ').replace(/\s+/gu,' ').trim(),n);
}

async function boundedJson(response,maxBytes) {
 if(!response?.ok||response.status!==200||!response.body?.getReader||
    !/^application\/(?:json|vnd\.github\+json)(?:\s*;|$)/i.test(response.headers.get('content-type')??''))throw err();
 const declared=response.headers.get('content-length');
 if(declared!==null&&(!/^\d+$/.test(declared)||Number(declared)>maxBytes)) {
  await response.body.cancel().catch(()=>{});
  throw err();
 }
 const reader=response.body.getReader(),decoder=new TextDecoder('utf-8',{fatal:true});
 let n=0, serialized='';
 try {
  for (;;) {
   const {done,value}=await reader.read();
   if(done)break;
   n+=value.byteLength;
   if(n>maxBytes)throw err();
   serialized+=decoder.decode(value,{stream:true});
  }
  return JSON.parse(serialized+decoder.decode());
 } catch {
  await reader.cancel().catch(()=>{});
  throw err();
 } finally { reader.releaseLock(); }
}
function normalize(item,kind,observedAt) {
 if(!isObject(item)||!Number.isSafeInteger(item.number)||item.number<1||
    !['open','closed'].includes(item.state)||typeof item.title!=='string')throw err();
 const pull=kind==='PULL_REQUEST',path=pull?'pull':'issues';
 if(item.html_url!==repoWeb+'/'+path+'/'+item.number||
    (pull?(item.base?.repo?.id!==repositoryId||item.base?.repo?.full_name!==ownerRepo):
     item.repository_url!==repoApi))throw err();
 const created=time(item.created_at),updated=time(item.updated_at);
 const closed=item.closed_at==null?null:time(item.closed_at);
 const merged=pull&&item.merged_at!=null?time(item.merged_at):null;
 if(created>updated||updated>observedAt||[closed,merged].some(v=>v&&(v<created||v>observedAt))||
    (item.state==='open'&&(closed||merged)))throw err();
 if(!Array.isArray(item.labels)||item.labels.length>100||item.labels.some(label=>typeof label?.name!=='string'))throw err();
 const title=text(item.title,100), excerpt=text(item.body,125);
 if(!title)throw err();
 const labels=item.labels.map(l=>text(l.name,25)).filter(Boolean).slice(0,3);
 const source_ref='provider:github-work:'+(pull?'pull:':'issue:')+item.number;
 const state=merged?'merged':item.state+(pull&&item.state==='open'&&item.draft===true?' draft':'');
 const date=value=>value?.slice(0,10);
 const compact_observation=(pull?'PR':'Issue')+' #'+item.number+' '+state+
  ' | opened '+date(created)+(closed?', closed '+date(closed):', updated '+date(updated))+': '+limit(title,54);
 const observation=limit((pull?'Pull request':'Issue')+' '+item.html_url+'; state '+state+
  '; created '+created+'; updated '+updated+(closed?'; closed '+closed:'')+
  (merged?'; merged '+merged:'')+'; title: '+title+
  (labels.length?'; labels: '+labels.join(', '):'')+(excerpt?'; public excerpt: '+excerpt:'')+
  '; GitHub record only.',500);
 return Object.freeze({kind,number:item.number,source_ref,
  provider_revision_sha256:sha([repositoryId,kind,item.number,item.state,item.draft===true,item.title,item.body??null,
   item.labels.map(x=>x.name),created,updated,closed,merged]),
  effective_at:merged??closed??updated,observation,compact_observation});
}

// The caller supplies the trusted isolate admission check, not request/model
// input. Gate each read and the returned snapshot. No retries, credentials,
// pagination, comments, workflow logs, deployments or cross-repo redirects.
export async function readBoundedGitHubDiscovery({fetchImpl=fetch,now=Date.now,stillAuthorized}={}) {
 if(typeof stillAuthorized!=='function'||typeof now!=='function')throw err();
 const assertAuthority=async()=>{if(await stillAuthorized()!==true)throw err();};
 const get=async(path,n)=>{
  await assertAuthority();
  return boundedJson(await fetchImpl(repoApi+path,{method:'GET',redirect:'error',cache:'no-store',
   signal:AbortSignal.timeout(4500),headers:{accept:'application/vnd.github+json','X-GitHub-Api-Version':'2022-11-28'}}),n);
 };
 const repo=await get('',32768);
 if(repo?.id!==repositoryId||repo.full_name!==ownerRepo||repo.private!==false||repo.visibility!=='public')throw err();
 const issues=await get('/issues'+query,1572864);
 const pulls=await get('/pulls'+query,1572864);
 const clock=now();
 if(!Number.isSafeInteger(clock)||clock<=0)throw err();
 const observed_at=new Date(clock).toISOString();
 if(!Array.isArray(issues)||issues.length>20||!Array.isArray(pulls)||pulls.length>20)throw err();
 const records=[];
 for(const item of issues) {
  if(!isObject(item))throw err();
  // GitHub's issues endpoint also lists PRs; only the PR endpoint is used for
  // their evidence so the same object never masquerades as corroboration.
  if(item.pull_request!=null) {
   if(!isObject(item.pull_request)||item.repository_url!==repoApi)throw err();
   continue;
  }
  records.push(normalize(item,'ISSUE',observed_at));
 }
 for(const item of pulls)records.push(normalize(item,'PULL_REQUEST',observed_at));
 if(new Set(records.map(r=>r.number)).size!==records.length)throw err();
 records.sort((a,b)=>b.effective_at.localeCompare(a.effective_at)||b.number-a.number);
 await assertAuthority();
 return Object.freeze({repository_id:repositoryId,repository:ownerRepo,collection_source_ref:collection,
  observed_at,coverage:'BOUNDED_PUBLIC_ISSUES_AND_PULL_REQUESTS_ONLY',records:Object.freeze(records)});
}
