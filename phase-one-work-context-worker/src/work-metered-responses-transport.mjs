import {createHash,randomUUID} from 'node:crypto';
const responses='https://api.openai.com/v1/responses';
const model='gpt-5.4-2026-03-05';
const sha=/^sha256:[0-9a-f]{64}$/;
const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const keys=['model','store','max_output_tokens','text','input'];
const memberStages={
 select:{name:'reality_universe_select_evidence',limit:100,fields:['evidence','options','universe_ppf']},
 revise:{name:'reality_standalone_universe_inquiry',limit:1750,fields:['evidence','universe_ppf','reconsideration']},
 review:{name:'reality_universe_draft_signal_review',limit:760,fields:['evidence','proposal']}
};
const noSend=()=>new Response(JSON.stringify({error:'WORK_BATCH_MODEL_NOT_ADMITTED'}),{status:403});
const response=x=>new Response(JSON.stringify(x),{status:200,headers:{'content-type':'application/json'}});
const exactResponse=x=>x&&/^resp_[A-Za-z0-9_-]+$/.test(x.id??'')&&x.model===model&&x.status==='completed'&&
 Array.isArray(x.output)&&Number.isSafeInteger(x.usage?.input_tokens)&&x.usage.input_tokens>=0&&
 Number.isSafeInteger(x.usage?.output_tokens)&&x.usage.output_tokens>=0;
const hash=x=>'sha256:'+createHash('sha256').update(x).digest('hex');
async function bounded(r,limit){
 if(!r?.ok||!r.body||!/^application\/json(?:;|$)/i.test(r.headers?.get('content-type')??''))return null;
 const d=new TextDecoder('utf-8',{fatal:true}),rd=r.body.getReader();let size=0,s='';
 try{
  while(true){
   const {value,done}=await rd.read();if(done)break;
   if((size+=value.byteLength)>limit)return null;
   s+=d.decode(value,{stream:true});
  }
  return JSON.parse(s+d.decode());
 }finally{await rd.cancel().catch(()=>{});}
}

// Wraps the existing standalone PPF Responses transport. It is not a model
// gateway or a generic fetch proxy, and cannot create an authority or verdict.
export function bindWorkBatchMeteredResponsesTransport({scope,invokePermit,apiKey,providerProject=null,expectedEvidence,memberStage=null,routeBindingProvider=null,fetchImpl=fetch}={}){
 const stage=memberStage===null?null:memberStages[memberStage];
 if((memberStage!==null&&!stage)||(routeBindingProvider!==null&&(stage!==null||typeof routeBindingProvider!=='function')))return null;
 if(providerProject!==null&&!/^proj_[A-Za-z0-9_-]{6,96}$/.test(providerProject))return null;
 if(!scope||typeof invokePermit!=='function'||typeof apiKey!=='string'||!apiKey.trim()||
    !uuid.test(scope.owner_id??'')||!uuid.test(scope.trial_id??'')||
    !/^dpl_[a-zA-Z0-9]{8,96}$/.test(scope.deployment_id??'')||!/^[a-f0-9]{64}$/.test(scope.capability??'')||
    !sha.test(scope.snapshot_sha256??'')||!Array.isArray(expectedEvidence)||
    (stage?(!uuid.test(scope.event_id??'')||scope.event_id===scope.trial_id||!uuid.test(scope.claim_id??'')||
            !sha.test(scope.evidence_receipt_sha256??'')||!sha.test(scope.ppf_context_sha256??'')||expectedEvidence.length<1||expectedEvidence.length>8):
           (!sha.test(scope.archive_receipt_sha256??'')||expectedEvidence.length!==8)))return null;
 const expected=JSON.stringify(expectedEvidence);
 const p={p_capability:scope.capability,p_trial:scope.trial_id,p_owner:scope.owner_id,p_deployment:scope.deployment_id,
  p_event:stage?scope.event_id:null,p_evidence:stage?scope.evidence_receipt_sha256:scope.archive_receipt_sha256,
  p_snapshot:scope.snapshot_sha256,p_claim:stage?scope.claim_id:scope.trial_id,
  ...(stage?{p_ppf_context_sha256:scope.ppf_context_sha256}:{})};
 const call=async (url,b,signal)=>fetchImpl(url,{method:'POST',redirect:'error',cache:'no-store',signal,
  headers:{authorization:'Bearer '+apiKey,'content-type':'application/json',
   ...(providerProject?{'OpenAI-Project':providerProject}:{})},body:JSON.stringify(b)});
 return async (url,options)=>{
  if(url!==responses||options?.method!=='POST'||options?.redirect!=='error'||
     typeof options?.body!=='string'||Buffer.byteLength(options.body,'utf8')>80000||options.signal?.aborted)return noSend();
  let b,data;
  try{b=JSON.parse(options.body);data=JSON.parse(b.input[1].content);}catch{return noSend();}
  if(!b||Object.keys(b).length!==keys.length||!keys.every(x=>Object.hasOwn(b,x))||b.model!==model||b.store!==false||
    !Number.isSafeInteger(b.max_output_tokens)||b.max_output_tokens<16||b.max_output_tokens>(stage?.limit??1750)||
    b.text?.format?.name!==(stage?.name??'reality_standalone_universe_inquiry')||b.text?.format?.strict!==true||
    b.input.length!==2||b.input[0]?.role!=='system'||typeof b.input[0]?.content!=='string'||
    b.input[1]?.role!=='user'||JSON.stringify(data?.evidence)!==expected||
    Object.keys(data??{}).some(k=>!(stage?.fields??['evidence','universe_ppf']).includes(k)))return noSend();
  const requestSha=hash(options.body);
  const sidecar=routeBindingProvider===null?null:routeBindingProvider(options.body);
  if(routeBindingProvider!==null&&(!sidecar||sidecar.request_sha256!==requestSha||sidecar.snapshot_sha256!==scope.snapshot_sha256||
     sidecar.archive_receipt_sha256!==scope.archive_receipt_sha256||sidecar.trial_id!==scope.trial_id||
     sidecar.owner_id!==scope.owner_id||sidecar.deployment_id!==scope.deployment_id))return noSend();
  const base={...p,p_request:requestSha,p_output:b.max_output_tokens,p_attempt:null,p_input:null,p_response:null,
    ...(sidecar===null?{}:{p_sidecar:sidecar})};
  const inspect=await invokePermit({...base,p_phase:'preflight'});
  if(inspect?.status==='WORK_BATCH_MODEL_RESPONSE_RECOVERED'&&inspect.model_call_allowed===false&&exactResponse(inspect.response))
   return response(inspect.response);
  if(inspect?.status!=='WORK_BATCH_TOKEN_COUNT_ONLY'||inspect.model_call_allowed!==false||options.signal?.aborted)return noSend();
  // Both count and generation can expose evidence to the provider. Count only
  // after current exact funded approval (native preflight above).
  const t=await bounded(await call(responses+'/input_tokens',{model:b.model,input:b.input,text:b.text},options.signal),16000);
  if(t?.object!=='response.input_tokens'||!Number.isSafeInteger(t.input_tokens)||
     t.input_tokens<1||t.input_tokens>250000||options.signal?.aborted)return noSend();
  const attempt=randomUUID();
  const reserve={...base,p_attempt:attempt,p_input:t.input_tokens};
  const permit=await invokePermit({...reserve,p_phase:'reserve'});
  if(permit?.status==='WORK_BATCH_MODEL_RESPONSE_RECOVERED'&&permit.model_call_allowed===false&&exactResponse(permit.response))
   return response(permit.response);
  if(permit?.status!=='WORK_BATCH_MODEL_CALL_RESERVED'||permit.model_call_allowed!==true||
     permit.execution_authorized!==false||permit.attempt_id!==attempt||permit.trial_id!==scope.trial_id||
     permit.event_id!==(stage?scope.event_id:scope.trial_id)||permit.request_sha256!==base.p_request||options.signal?.aborted)return noSend();
  // Even a lost HTTP response might have been billed. The outstanding
  // reservation fences any resend and remains charged conservatively.
  const out=await bounded(await call(responses,b,options.signal),262144);
  if(!exactResponse(out)||out.usage.input_tokens>t.input_tokens||out.usage.output_tokens>b.max_output_tokens)return noSend();
  const saved=await invokePermit({...reserve,p_phase:'record',p_response:out});
  if(saved?.status!=='WORK_BATCH_MODEL_RESPONSE_SAVED'||saved.attempt_id!==attempt||saved.model_call_allowed!==false)
   return noSend();
  return response(out);
 };
}

