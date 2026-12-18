import {createHash} from 'node:crypto';

const repo='maloney2323/Reality';
const prefix='provider:github-actions:'+repo+':';
const origin='https://api.github.com';
const refPattern=/^(?<run>[1-9][0-9]{0,14}):(?<attempt>[1-9][0-9]{0,5}):(?<job>[1-9][0-9]{0,14}):(?<head>[a-f0-9]{40})$/;

// One read of one approved run attempt, not a search, dispatch, or log fetch.
// The host checks the same source_ref and grant against the private Ledger
// before this reader is called and the Ledger checks both again before saving.
export function bindGitHubActionsTestOutcome({sourceRef,expectedConclusion,accessToken,fetchImpl,now,json}={}){
 const pin=typeof sourceRef==='string'&&sourceRef.startsWith(prefix)?
  refPattern.exec(sourceRef.slice(prefix.length))?.groups:null;
 if(!pin||expectedConclusion!=='success'||!(typeof accessToken==='string'&&/^[!-~]{1,4096}$/.test(accessToken))||
    typeof fetchImpl!=='function'||typeof now!=='function'||typeof json!=='function')return null;
 const {run,attempt,job,head}=pin;
 const runUrl=origin+'/repos/'+repo+'/actions/runs/'+run;
 const url=runUrl+'/attempts/'+attempt+'/jobs?per_page=100';
 return async scope=>{
  if(scope?.source_system!=='github-actions'||scope.source_ref!==sourceRef)return null;
  const response=await fetchImpl(url,{method:'GET',cache:'no-store',redirect:'error',
   signal:AbortSignal.timeout(6500),headers:{authorization:'Bearer '+accessToken,
    accept:'application/vnd.github+json','X-GitHub-Api-Version':'2022-11-28'}});
  if(!response?.ok){
   if([401,403,404,410].includes(response?.status))return null;
   throw Error('INDEPENDENT_OUTCOME_SOURCE_UNAVAILABLE');
  }
  const list=await json(response,262144);
  if(!Array.isArray(list?.jobs)||list.jobs.length>100)return null;
  const exact=list.jobs.filter(entry=>entry?.id===Number(job));
  const at=now();
  const assess=reason=>Object.freeze({
   schema:'reality-independent-source-assessment-v1',...scope,
   reason,assessed_at:new Date(at).toISOString(),read_only:true,execution_authorized:false
  });
  if(exact.length===0)return null; // A missing row is not verified non-occurrence.
  if(exact.length!==1)return assess('SOURCE_RECORD_AMBIGUOUS');
  const entry=exact[0];
  if(entry.run_id!==Number(run)||entry.run_url!==runUrl||entry.head_sha!==head||
     (entry.run_attempt!=null&&entry.run_attempt!==Number(attempt)))return null;
  if(['queued','in_progress','waiting','pending','requested'].includes(entry.status))
   return assess('SOURCE_PENDING');
  if(entry.status!=='completed')return null;
  const started=Date.parse(entry.started_at), completed=Date.parse(entry.completed_at);
  if(!Number.isFinite(started)||!Number.isFinite(completed)||started>completed||completed>at)return null;
  if(!['success','failure'].includes(entry.conclusion))return assess('SOURCE_INCONCLUSIVE');
  // Digest only the authoritative fields establishing the bounded assertion.
  const source_receipt_sha256='sha256:'+createHash('sha256').update(JSON.stringify([
   repo,run,attempt,job,head,entry.status,entry.conclusion,entry.started_at,entry.completed_at
  ])).digest('hex');
  return Object.freeze({schema:'reality-independent-outcome-source-readback-v1',...scope,
   source_receipt_sha256,actual_event_at:new Date(completed).toISOString(),verified_at:new Date(at).toISOString(),
   outcome_check:entry.conclusion===expectedConclusion?'MATCH':'CONTRADICTS',
   read_only:true,source_read_authorized:true,execution_authorized:false});
 };
}
