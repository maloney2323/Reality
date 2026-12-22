import {createHash,randomUUID} from 'node:crypto';

export const PPF_TRIAL_MODEL='gpt-5.4-2026-03-05';
const URL='https://api.openai.com/v1/responses',COUNT=URL+'/input_tokens';
const branch='reality/isolated-openai-governance-gateway-20261108',project='txqgqqievsttobujcsli';
const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const max=1000000;
const digest=s=>'sha256:'+createHash('sha256').update(s).digest('hex');
const object=x=>!!x&&typeof x==='object'&&!Array.isArray(x);
const only=(obj,keys)=>object(obj)&&Object.keys(obj).every(k=>keys.includes(k));
const role=x=>['system','developer','user','assistant'].includes(x);
const textPart=p=>only(p,['type','text'])&&p.type==='input_text'&&typeof p.text==='string';
const message=m=>only(m,['role','content'])&&role(m.role)&&
 (typeof m.content==='string'||(Array.isArray(m.content)&&m.content.length>0&&m.content.every(textPart)));
const fail=code=>{const error=new Error(code);error.status=503;return error;};
export const ppfTrialConfigured=env=>env.REALITY_ISOLATE_PPF_OPENAI_TRIAL!==undefined||
 env.REALITY_ISOLATE_PPF_OPENAI_TRIAL_KEY!==undefined||env.REALITY_ISOLATE_GITHUB_TRIAL_RELEASE!==undefined;

export function githubTrialSourceExclusive(env=process.env){
 if(env.REALITY_ISOLATE_GITHUB_DISCOVERY===undefined)return false;
 if(env.REALITY_ISOLATE_GITHUB_DISCOVERY!=='1'||[
  'REALITY_ISOLATE_EXTERNAL_UNIVERSE_DELIVERY','REALITY_ISOLATE_CALENDAR_EXACT_ACCESS',
  'REALITY_ISOLATE_CALENDAR_PAGE_ACCESS','REALITY_ISOLATE_EXACT_RELEASE_OBSERVATION',
  'REALITY_ISOLATE_EXACT_BUSINESS_OBSERVATION','REALITY_ISOLATE_INDEPENDENT_OUTCOME_VERIFIER',
  'REALITY_ISOLATE_PPF_RELEASE_CHAT_ATTESTATION','REALITY_ISOLATE_CEO_REVIEW_REHEARSAL'
 ].some(name=>env[name]!==undefined))throw fail('PPF_GITHUB_TRIAL_REQUIRES_EXCLUSIVE_SOURCE');
 return true;
}

export function readPpfOpenAiTrial(env=process.env){
 const github=githubTrialSourceExclusive(env);
 if(github&&!ppfTrialConfigured(env))throw fail('PPF_OPENAI_TRIAL_NOT_CONFIGURED');
 if(!ppfTrialConfigured(env))return null;
 let v;
 try{v=JSON.parse(env.REALITY_ISOLATE_PPF_OPENAI_TRIAL);}catch{throw fail('PPF_OPENAI_TRIAL_NOT_CONFIGURED');}
 const explicitReuse=v?.credential_source==='EXISTING_ISOLATED_PREVIEW';
 // A legacy standalone credential by itself never configures or authorizes this trial.
 // Reuse is a server-declared exception for an independently verified OpenAI test project.
 const selectedKey=explicitReuse?env.REALITY_STANDALONE_OPENAI_API_KEY:env.REALITY_ISOLATE_PPF_OPENAI_TRIAL_KEY;
 const providerProject=explicitReuse?v.provider_project:null;
 if(env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!==branch||
  env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==project||
  !/^dpl_[A-Za-z0-9]{8,96}$/.test(env.VERCEL_DEPLOYMENT_ID??'')||
  env.REALITY_ISOLATE_CEO_REVIEW_REHEARSAL||
  !only(v,['trial','owner','attestation','count_is_free','credential_source','provider_project'])||
  (explicitReuse?(!github||env.REALITY_ISOLATE_PPF_OPENAI_TRIAL_KEY!==undefined||
   !/^proj_[A-Za-z0-9_-]{6,96}$/.test(providerProject??'')):
   (v.credential_source!==undefined||v.provider_project!==undefined))||!uuid.test(v.trial??'')||!uuid.test(v.owner??'')||
  !/^[a-f0-9]{64}$/.test(v.attestation??'')||v.count_is_free!==true||
  typeof selectedKey!=='string'||!/^sk-[A-Za-z0-9_-]{10,350}$/.test(selectedKey))
  throw fail('PPF_OPENAI_TRIAL_NOT_CONFIGURED');
 // A separately staged GitHub release replaces only the trial identity and
 // capability. The existing exact owner and OpenAI project/key remain pinned.
 // A stale or incomplete release fails closed, never falls back to an old trial.
 let binding=v;
 if(env.REALITY_ISOLATE_GITHUB_TRIAL_RELEASE!==undefined){
  let next;
  try{next=JSON.parse(env.REALITY_ISOLATE_GITHUB_TRIAL_RELEASE);}catch{throw fail('PPF_GITHUB_TRIAL_RELEASE_INVALID');}
  if(!github||!only(next,['trial','owner','attestation'])||!uuid.test(next.trial??'')||
   next.trial===v.trial||next.owner!==v.owner||!(/^[a-f0-9]{64}$/).test(next.attestation??'')||
   next.attestation===v.attestation)throw fail('PPF_GITHUB_TRIAL_RELEASE_INVALID');
  binding=next;
 }
 return Object.freeze({trial:binding.trial,owner:binding.owner,attestation:binding.attestation,count_is_free:v.count_is_free,
  deployment:env.VERCEL_DEPLOYMENT_ID,key:selectedKey,providerProject});
}

export function bindPpfOpenAiTrial({trial,db,owner,lane,fetchImpl=fetch,makeId=randomUUID,exactEmployee=false}={}){
 if((exactEmployee&&lane!=='universe')||!trial||trial.owner!==owner||!['universe','chat'].includes(lane)||
  db?.strictSecrets!==true||db?.project!==project||
  db?.url!=='https://'+project+'.supabase.co'||!db?.secretKey)
  throw fail('PPF_OPENAI_TRIAL_SCOPE_NOT_CURRENT');
 const rpc=async (fields, routine='reality_isolate_reserve_ppf_openai_trial_v1')=>{
  try{
   const r=await fetchImpl(db.url+'/rest/v1/rpc/'+routine,{
    method:'POST',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(4000),
    headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
    body:JSON.stringify({p_capability:trial.attestation,p_trial:trial.trial,p_owner:owner,
     p_deployment:trial.deployment,...(routine==='reality_isolate_reserve_ppf_openai_trial_v1'?{p_lane:lane}:{}),...fields})});
   return r.ok?await r.json():null;
  }catch{return null;}
 };
 const provider=async (endpoint,body,signal)=>fetchImpl(endpoint,{
  method:'POST',redirect:'error',cache:'no-store',signal,
  headers:{authorization:'Bearer '+trial.key,'content-type':'application/json',
   ...(trial.providerProject?{'OpenAI-Project':trial.providerProject}:{})},body});
 return {model:PPF_TRIAL_MODEL,apiKey:'ppf-dedicated-trial-transport',fetchImpl:async(input,options={})=>{
  // No passthrough. Any auxiliary tool, redirect, previous response, hosted
  // continuations, retrieval, image or guessed endpoint is rejected first.
  if(input!==URL||options.method!=='POST'||typeof options.body!=='string'||
    Buffer.byteLength(options.body)>96000)
   throw fail('PPF_OPENAI_TRIAL_REQUEST_NOT_SUPPORTED');
  let supplied;
  try{supplied=JSON.parse(options.body);}catch{throw fail('PPF_OPENAI_TRIAL_REQUEST_NOT_SUPPORTED');}
  if(!only(supplied,['model','input','instructions','text','store','max_output_tokens'])||
   supplied.model!==PPF_TRIAL_MODEL||supplied.store!==false||
   !Array.isArray(supplied.input)||supplied.input.length<1||supplied.input.length>16||
   !supplied.input.every(message)||(supplied.instructions!==undefined&&typeof supplied.instructions!=='string')||
   (supplied.text!==undefined&&(!only(supplied.text,['format'])||
     !only(supplied.text.format,['type','name','strict','schema','description'])||
     supplied.text.format.type!=='json_schema'||supplied.text.format.strict!==true||
     !object(supplied.text.format.schema)))||
   !Number.isSafeInteger(supplied.max_output_tokens)||supplied.max_output_tokens<16||supplied.max_output_tokens>4500)
    throw fail('PPF_OPENAI_TRIAL_REQUEST_NOT_SUPPORTED');
  if(exactEmployee&&!['reality_standalone_universe_inquiry','reality_universe_select_evidence','reality_universe_draft_signal_review']
     .includes(supplied.text?.format?.name??''))
   throw fail('EXACT_EMPLOYEE_MODEL_OPERATION_NOT_PERMITTED');
  const {max_output_tokens,store,...samePrompt}=supplied;
  // Count and generation use identical pinned prompt/instructions/schema.
  // The only generation extras affect service/retention/output, not input.
  const generation=JSON.stringify({...samePrompt,max_output_tokens,store:false,service_tier:'default'});
  const fingerprint=digest(generation);
  const fields={p_request_sha256:fingerprint,p_max_output_tokens:max_output_tokens};
  const readback=(action,details={})=>rpc({
   p_phase:action==='read'?'provider_checkpoint_read':'provider_checkpoint_write',
   p_payload:{request_sha256:fingerprint,...details}
  },exactEmployee?'reality_isolate_exact_employee_provider_checkpoint_v1':'reality_isolate_github_evidence_intake_v1');
  if(lane==='universe'){
   const previous=await readback('read');
   if(previous?.state==='COMPLETED')return Response.json(previous.response);
   if(previous?.state==='HELD')return new Response(null,{status:409});
   if(previous?.state!=='NEW')throw fail('PPF_OPENAI_TRIAL_RESPONSE_READBACK_UNCONFIRMED');
  }
  const current=await rpc({...fields,p_attempt:null,p_input_tokens:null});
  if(current?.status!=='TOKEN_COUNT_ONLY'||current.trial_id!==trial.trial||current.request_sha256!==fingerprint)
   throw fail('PPF_OPENAI_TRIAL_CAP_OR_AUTHORITY_UNAVAILABLE');
  const signal=options.signal;
  const counted=await provider(COUNT,JSON.stringify(samePrompt),signal);
  const count=counted.ok?await counted.json():null;
  const inputCount=count?.input_tokens;
  if(count?.object!=='response.input_tokens'||!Number.isSafeInteger(inputCount)||inputCount<1||inputCount>250000)
   throw fail('PPF_OPENAI_TRIAL_COUNT_NOT_ESTABLISHED');
  const attempt=makeId();
  if(!uuid.test(attempt))throw fail('PPF_OPENAI_TRIAL_RESERVATION_NOT_ESTABLISHED');
  const receipt=await rpc({...fields,p_attempt:attempt,p_input_tokens:inputCount});
  const cost=Math.ceil((55*inputCount+248*max_output_tokens)/10);
  if(receipt?.status!=='TRIAL_CALL_RESERVED'||receipt.trial_id!==trial.trial||
    receipt.attempt_id!==attempt||receipt.request_sha256!==fingerprint||receipt.reserved_microusd!==cost||
    !Number.isSafeInteger(receipt.total_reserved_microusd)||receipt.total_reserved_microusd<cost||
    receipt.total_reserved_microusd>max)
   throw fail('PPF_OPENAI_TRIAL_CAP_OR_AUTHORITY_UNAVAILABLE');
  // No refund, reconstruction, provider retry or dispatch after a lost
  // reservation reply. A possible billed generation consumes this ceiling.
  if(lane!=='universe')return provider(URL,generation,signal);
  let state='PROVIDER_OUTCOME_UNKNOWN', completed=null;
  try{
   const response=await provider(URL,generation,signal);
   if(!response.ok)state='PROVIDER_HTTP_FAILURE';
   else{
    const body=await response.json();
    const value=body.output?.filter(item=>item.type==='message').flatMap(item=>item.content??[])
     .filter(item=>item.type==='output_text').map(item=>item.text).join('');
    if(body.status==='completed'&&body.model===PPF_TRIAL_MODEL&&/^resp_[A-Za-z0-9_-]{1,120}$/.test(body.id||'')
      &&typeof value==='string'&&value.length>0&&Buffer.byteLength(value)<=16000){
     JSON.parse(value);
     completed={id:body.id,model:body.model,status:'completed',
      output:[{type:'message',content:[{type:'output_text',text:value}]}]};
     state='COMPLETED';
    }else state='PROVIDER_RESPONSE_NOT_USABLE';
   }
  }catch{ /* No provider replay or raw error/body retention. */ }
  const record={attempt_id:attempt,state,response:completed};
  let saved=await readback('save',record);
  // One idempotent Ledger retry is not a provider retry.
  if(saved?.state!==state)saved=await readback('save',record);
  if(saved?.state!==state)throw fail('PPF_OPENAI_TRIAL_RESPONSE_READBACK_UNCONFIRMED');
  return completed?Response.json(completed):new Response(null,{status:409});
 }};
}
