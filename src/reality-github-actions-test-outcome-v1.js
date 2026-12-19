import {createHash} from 'node:crypto';
import {projectIsolatedPpfReleaseEvidenceScope} from './reality-isolated-rehearsal-review-v1.js';

const repo='maloney2323/Reality';
const prefix='provider:github-actions:'+repo+':';
const origin='https://api.github.com';
const refPattern=/^(?<run>[1-9][0-9]{0,14}):(?<attempt>[1-9][0-9]{0,5}):(?<job>[1-9][0-9]{0,14}):(?<head>[a-f0-9]{40})$/;

const ppf=projectIsolatedPpfReleaseEvidenceScope().verifier;
export const PUBLIC_PPF_RELEASE_JOB_REF=prefix+[ppf.run_id,ppf.attempt,ppf.job_id,ppf.revision].join(':');

// Transport-only check: never creates a receipt, allowance or learning event.
export async function preflightPublicPpfGitHubJob({fetchImpl=fetch,now=Date.now,json}={}){
 const pin=refPattern.exec(PUBLIC_PPF_RELEASE_JOB_REF.slice(prefix.length)).groups;
 const read=bindGitHubActionsTestOutcome({sourceRef:PUBLIC_PPF_RELEASE_JOB_REF,
  expectedConclusion:'success',publicPpf:true,fetchImpl,now,json,transportOnly:true});
 const result=await read({source_system:'github-actions',source_ref:PUBLIC_PPF_RELEASE_JOB_REF});
 return result?{read_ok:true,repository:repo,run_id:pin.run,run_attempt:Number(pin.attempt),
  job_id:pin.job,revision:pin.head,conclusion:result.conclusion,receipt_written:false,approval_activated:false}:null;
}

// One read of one approved run attempt, not a search, dispatch, or log fetch.
// The host checks the same source_ref and grant against the private Ledger
// before this reader is called and the Ledger checks both again before saving.
export function bindGitHubActionsTestOutcome({sourceRef,expectedConclusion,accessToken,fetchImpl,now,json,publicPpf=false,transportOnly=false,historicalExact=false}={}){
 const pin=typeof sourceRef==='string'&&sourceRef.startsWith(prefix)?
  refPattern.exec(sourceRef.slice(prefix.length))?.groups:null;
 if(!pin||(historicalExact&&(publicPpf||transportOnly))||expectedConclusion!=='success'||(publicPpf?
   (sourceRef!==PUBLIC_PPF_RELEASE_JOB_REF||accessToken!=null):
   (transportOnly||!(typeof accessToken==='string'&&/^[!-~]{1,4096}$/.test(accessToken))))||
    typeof fetchImpl!=='function'||typeof now!=='function'||typeof json!=='function')return null;
 const {run,attempt,job,head}=pin;
 const runUrl=origin+'/repos/'+repo+'/actions/runs/'+run;
 const url=historicalExact?origin+'/repos/'+repo+'/actions/jobs/'+job:
  runUrl+'/attempts/'+attempt+'/jobs?per_page='+(publicPpf?'1':'100');
 return async scope=>{
  if(scope?.source_system!=='github-actions'||scope.source_ref!==sourceRef)return null;
  const response=await fetchImpl(url,{method:'GET',cache:'no-store',redirect:'error',
   signal:AbortSignal.timeout(6500),headers:{...(publicPpf?{}:{authorization:'Bearer '+accessToken}),
    accept:'application/vnd.github+json','X-GitHub-Api-Version':'2022-11-28'}});
  if(!response?.ok){
   if([401,403,404,410].includes(response?.status))return null;
   throw Error('INDEPENDENT_OUTCOME_SOURCE_UNAVAILABLE');
  }
  const readback=await json(response,(publicPpf||historicalExact)?32768:262144);
  const list=historicalExact?{jobs:[readback]}:readback;
  if(!Array.isArray(list?.jobs)||list.jobs.length>(publicPpf?1:100)||(publicPpf&&list.total_count!==1))return null;
  const exact=list.jobs.filter(entry=>entry?.id===Number(job));
  if(exact.length!==1)return null;
  const entry=exact[0],at=now();
  const started=Date.parse(entry.started_at), completed=Date.parse(entry.completed_at);
  if(entry.run_id!==Number(run)||entry.run_url!==runUrl||entry.head_sha!==head||
     ((publicPpf||historicalExact)?(entry.run_attempt!==Number(attempt)||entry.name!=='independent-original-acceptance'):
      (entry.run_attempt!=null&&entry.run_attempt!==Number(attempt)))||
     entry.status!=='completed'||!['success','failure'].includes(entry.conclusion)||
     !Number.isFinite(started)||!Number.isFinite(completed)||started>completed||completed>at)return null;
  if(transportOnly)return Object.freeze({conclusion:entry.conclusion});
  // Digest only the authoritative fields establishing the bounded assertion.
  const source_receipt_sha256='sha256:'+createHash('sha256').update(JSON.stringify([
   repo,run,attempt,job,head,entry.status,entry.conclusion,entry.started_at,entry.completed_at
  ])).digest('hex');
  return Object.freeze({schema:'reality-independent-outcome-source-readback-v1',...scope,
   // Preserve the existing retrospective public release receipt contract.
   // Only a separately authorized ordinary forecast outcome carries actual time.
   source_receipt_sha256,...(publicPpf?{}:{actual_event_at:new Date(completed).toISOString()}),
   verified_at:new Date(at).toISOString(),
   outcome_check:entry.conclusion===expectedConclusion?'MATCH':'CONTRADICTS',
   read_only:true,source_read_authorized:true,execution_authorized:false});
 };
}
