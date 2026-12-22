// Same-origin, read-only operational survey. Never reads discovery text or issues work.
export const COUNTS=Object.freeze([
 ['qualified_evidence_jobs','Ready evidence jobs'],
 ['qualified_shift_proposals','Verified shift proposals'],
 ['active_shifts','Active shifts'],
 ['saved_chat_review_packets','Saved Chat reviews'],
 ['verified_original_completions','Independently verified completions'],
 ['pending_discoveries','Open discoveries']
]);
export function projectWorkQualification(v){
 const isCount=n=>Number.isSafeInteger(n)&&n>=0;
 if(v?.status!=='OWNER_WORK_QUALIFICATION_STATUS_READ_ONLY'||v.read_only!==true||v.job_started!==false||
    v.installation_authorized!==false||v.execution_authorized!==false||v.production_changed!==false||
    COUNTS.some(([k])=>!isCount(v[k])&&(k!=='qualified_shift_proposals'||v[k]!==null))||
    !isCount(v.discoveries_with_current_evidence_binding)||v.discoveries_with_current_evidence_binding>v.pending_discoveries)
  return null;
 return {counts:COUNTS.map(([k,title])=>({title,value:v[k]})),
  scopeMessage:v.pending_discoveries>v.discoveries_with_current_evidence_binding?
    'Some discoveries still lack a current evidence binding. Entries in the backlog aren’t jobs or approvals.':
    'Evidence access, job readiness, and permission to execute are separate.'};
}
export async function mountWorkQualification(host,{read=fetch}={}){
 const node=(tag,text)=>{const e=document.createElement(tag);e.textContent=text;return e;};
 const status=node('p','Reading your operational status…');status.setAttribute('role','status');
 const link=node('a','Review decisions in Reality Chat');link.href='/chat';
 const newChildren=[node('h2','Work status'),status,link];
 host.replaceChildren(...newChildren);
 try{
  const r=await read('/api/reality/personal-governed-employee-shift?view=work_status',{
   method:'GET',credentials:'same-origin',cache:'no-store',signal:AbortSignal.timeout(8000)});
  const body=r.ok?await r.json():null;
  const p=body?.ok===true?projectWorkQualification(body.work_status):null;
  if(!p)throw Error('WORK_READBACK_UNVERIFIED');
  const list=node('dl','');
  for(const {title,value} of p.counts)list.append(node('dt',title),node('dd',value===null?'Not verified':String(value)));
  status.textContent=p.scopeMessage;
  host.replaceChildren(newChildren[0],list,status,link);
 }catch{status.textContent='Verified Work status unavailable. No counts or approvals were inferred.';}
}
