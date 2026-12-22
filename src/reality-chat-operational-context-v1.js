// Only authenticated server readbacks may populate this model context.
const fields=['pending_discoveries','discoveries_with_current_evidence_binding',
 'qualified_evidence_jobs','active_shifts','saved_chat_review_packets',
 'verified_original_completions','qualified_shift_proposals'];
export function workSnapshot(row,owner){
 if(!owner||row?.owner_id!==owner||row.status!=='OWNER_WORK_QUALIFICATION_STATUS_READ_ONLY'||
  row.read_only!==true||row.job_started!==false||row.execution_authorized!==false||
  row.installation_authorized!==false||row.production_changed!==false)return null;
 const counts={};
 for(const k of fields){
  const n=row[k];
  if(!(k==='qualified_shift_proposals'&&n===null)&&(!Number.isSafeInteger(n)||n<0))return null;
  counts[k]=n;
 }
 return {source:'reality_read_owner_work_qualification_status_v1',scope:'current owner, isolated Work ledger only',
  observed_at:new Date().toISOString(),counts,read_only:true,execution_authorized:false,installation_authorized:false};
}
export function inspectionContext(ctx){
 const visibility=ctx.values.self_visibility;
 const kinds=new Set((visibility?.observations||[]).map(x=>x.event_kind));
 return {work:ctx.values.work_qualification??null,
  continuity_readback_available:!!visibility?.current,
  owner_audit_available:kinds.has('reality_owner_scoped_existing_capability_audit'),
  pinned_source_inventory_available:kinds.has('reality_pinned_provider_source_capability_inventory'),
  read_failures:(ctx.readback_gaps||[]).filter(g=>ctx.unavailable.includes(g.source_id)&&
   ['READ_TIMEOUT','READ_UNAVAILABLE','READ_CONTRACT_UNVERIFIED'].includes(g.classification))
   .map(g=>({reader:g.source_id,reason:g.classification})),
  unavailable_readers:ctx.unavailable.filter(k=>typeof k==='string'&&/^[a-z_]{1,60}$/.test(k)),
  interpretation:'Use counts only within their stated scope. Null is unknown. Qualified evidence jobs are scoped to active shifts. An unavailable reader cannot establish absence, disconnection or cause. Source inventory alone cannot establish runtime operation. Identify the earliest evidenced gap and separate it from hypotheses.'};
}

// Account for the serialized outer request, including escaped inner JSON.
// Never shorten the authenticated question, evidence references, controls or answer schema.
export function fitOrdinaryRequest(payload,input){
 const size=()=>Buffer.byteLength(JSON.stringify(payload));
 if(size()<=96000)return;
 const context=input.system_context;
 const encode=()=>{
  payload.input[1].content[0].text=JSON.stringify(input);
  return size()<=96000;
 };
 context.partial_context='Optional history or evidence was omitted for size. Never infer absence from omissions.';
 const recent=context.conversation_continuity?.recent_exchanges;
 if(Array.isArray(recent)){
  while(recent.length>2){recent.shift();if(encode())return;}
 }
 const entries=context.universe_context_entries;
 if(Array.isArray(entries)){
  // Prefer current self-inspection records over general reference material.
  const priority=x=>/self_visibility|self_audit|source_capability_inventory|independent_final_receipt/.test(x?.event_kind||'');
  for(let i=entries.length-1;i>=0;i--){
   if(priority(entries[i]))continue;
   entries.splice(i,1);context.universe_context_count=entries.length;
   context.universe_context_available=entries.length>0;
   if(encode())return;
  }
 }
 // Retain the validated snapshot, horizon, source failures, current signal
 // and full claim-review contract even in the smallest request.
 for(const key of ['owner_business_context','provisional_customer_goal_evidence']){
  if(context[key]!=null){context[key]=null;if(encode())return;}
 }
 if(Array.isArray(entries)){
  while(entries.length){
   entries.pop();context.universe_context_count=entries.length;
   context.universe_context_available=entries.length>0;
   if(encode())return;
  }
 }
 if(!encode())throw Error('CHAT_REQUIRED_CONTEXT_TOO_LARGE');
}
