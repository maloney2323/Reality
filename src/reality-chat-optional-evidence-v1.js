// Reality's authenticated Chat must not depend on every read-only
// contextual dashboard provider being available before it can reply.
// Message identity, goal authority, model integrity review and atomic
// assistant publication remain mandatory and are NOT handled here.
export async function collectOptionalChatEvidence(entries,{timeoutMs=12000}={}){
 if(!Array.isArray(entries)||entries.length<1||entries.length>20||
    !Number.isInteger(timeoutMs)||timeoutMs<1||timeoutMs>30000)
  throw Error('CHAT_OPTIONAL_EVIDENCE_CONTRACT_INVALID');
 const ids=new Set();
 for(const entry of entries){
  if(!/^[a-z][a-z0-9_]{2,48}$/.test(entry?.id||'')||
     typeof entry.read!=='function'||
     typeof entry.validate!=='function'||
     (entry.inScope!==undefined&&typeof entry.inScope!=='boolean')||
     !Object.hasOwn(entry,'fallback')||ids.has(entry.id)||
     (entry.timeoutMs!==undefined&&(!Number.isInteger(entry.timeoutMs)||entry.timeoutMs<1||entry.timeoutMs>30000)))
   throw Error('CHAT_OPTIONAL_EVIDENCE_CONTRACT_INVALID');
  ids.add(entry.id);
 }
 const outcomes=await Promise.all(entries.map(async entry=>{
  if(entry.inScope===false)
   return Object.freeze({id:entry.id,verified:false,value:entry.fallback,reason:'READ_NOT_IN_SCOPE'});
  let timer,reason='READ_UNAVAILABLE';
  const timeout=new Promise((_,reject)=>{
   timer=setTimeout(()=>{reason='READ_TIMEOUT';reject(Error('READBACK_TIMEOUT'));},entry.timeoutMs??timeoutMs);
   // Keep the bounded deadline alive until this awaited read settles.
  });
  try{
   const value=await Promise.race([
    Promise.resolve().then(entry.read),timeout
   ]);
   if(!entry.validate(value)){reason='READ_CONTRACT_UNVERIFIED';throw Error('READBACK_SHAPE_UNVERIFIED');}
   return Object.freeze({id:entry.id,verified:true,value});
  }catch{
   // An unverified source is NOT evidence of zero work/zero failures.
   // Never display a provider error (which could contain secrets).
   return Object.freeze({id:entry.id,verified:false,value:entry.fallback,reason});
  }finally{if(timer)clearTimeout(timer)}
 }));
 const values=Object.fromEntries(outcomes.map(o=>[o.id,o.value]));
 const unavailable=outcomes.filter(o=>!o.verified).map(o=>o.id);
 return Object.freeze({
  values:Object.freeze(values),
  unavailable:Object.freeze(unavailable),
  failures:Object.freeze(Object.fromEntries(outcomes.filter(o=>!o.verified&&o.reason!=='READ_NOT_IN_SCOPE').map(o=>[o.id,
   {READ_UNAVAILABLE:'UNAVAILABLE',READ_TIMEOUT:'TIMEOUT',READ_CONTRACT_UNVERIFIED:'INVALID_RESPONSE'}[o.reason]]))),
  readback_gaps:Object.freeze(outcomes.filter(o=>!o.verified&&o.reason!=='READ_NOT_IN_SCOPE').map(o=>Object.freeze({source_id:o.id,
   classification:o.reason,independent_readback_verified:false,execution_authorized:false}))),
  status:unavailable.length?
   'OPTIONAL_EVIDENCE_PARTIALLY_UNAVAILABLE':'OPTIONAL_EVIDENCE_READBACKS_VERIFIED',
  // Never claim a missing source means no work; caller must expose status.
  all_sources_verified:unavailable.length===0,
  grants_execution_authority:false,
  installation_authorized:false,
 });
}

// Keep a missing continuity subread distinct from a failed briefing. Only
// a second observation at the same level can corroborate the first.
export function incidentReadCheck(context,readers,timeoutMs){
 const failure=context?.failures?.operational_incidents;
 const missingContinuity=x=>x?.values?.operational_incidents?.shift_continuity_read_status===
  'OWNER_SHIFT_CONTINUITY_EVIDENCE_UNAVAILABLE';
 const reader=readers.find(entry=>entry.id==='operational_incidents');
 if(!reader||(!failure&&!missingContinuity(context)))return null;
 return Object.freeze({
  source:'CHAT_OPERATIONAL_INCIDENTS',failure:failure??'UNAVAILABLE',
  confirm:async()=>{
   const fresh=await collectOptionalChatEvidence([reader],{timeoutMs});
   if(failure)return fresh.failures.operational_incidents??null;
   return fresh.all_sources_verified&&missingContinuity(fresh)?'UNAVAILABLE':null;
  }
 });
}

// Preserve which window was actually read. An inventory can still be useful
// when current continuity is unavailable. Never turn a skipped read into an incident.
export function composeChatEvidence(operational,economic){
 const skipped=operational.status==='CONVERSATION_ONLY_CONTEXT';
 const unavailable=[...operational.unavailable,...(economic?.unavailable??[])];
 const values={...operational.values,...economic?.values};
 if(!skipped && values.self_visibility && !values.self_visibility.current)
  unavailable.push('current_continuity');
 const verified=!skipped && operational.all_sources_verified===true &&
  (!economic||economic.all_sources_verified===true) && unavailable.length===0;
 return Object.freeze({...operational,values:Object.freeze(values),
  unavailable:Object.freeze(unavailable),all_sources_verified:verified,
  status:skipped?operational.status:verified?'OPTIONAL_EVIDENCE_READBACKS_VERIFIED':
   'OPTIONAL_EVIDENCE_PARTIALLY_UNAVAILABLE',
  grants_execution_authority:false,installation_authorized:false});
}
