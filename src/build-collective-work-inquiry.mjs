import {createHash} from 'node:crypto';
import {createRawSignalPacket} from './reality-governed-fragmented-signal-cleaner-v0.1.js';
const sha=/^sha256:[0-9a-f]{64}$/;
const allowed=new Set(['NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED','SETTLED_NO_REPLAY','SOURCE_NO_LONGER_CURRENT']);
const types={'NEEDS_CURRENT_VALIDATION':'current','HISTORICAL_REVALIDATION_REQUIRED':'revalidate'};
const digest=msg=>'sha256:'+createHash('sha256').update(msg).digest('hex');
const short=(v,n)=>{
 if(typeof v!=='string')return null;
 const normalized=v.replace(/\s+/gu,' ').replace(/"/g,'”').replace(/\\/g,'∖').trim();
 if(!normalized||/[\u0000-\u001f\u007f]/u.test(normalized))return null;
 const chars=[];
 let bytes=0;
 for(const c of normalized){const added=Buffer.byteLength(c);if(bytes+added>n)break;chars.push(c);bytes+=added;}
 return chars.join('');
};

// Native readback must authorize the exact batch and separately admit each
// historical record. This code validates transport bindings, never grants reads.
export function readCollectiveWorkContext(snapshot,scope,observedAt){
 const c=snapshot?.ppf_context;
 const inventory=scope?.inventory_sha256;
 const time=Date.parse(observedAt);
 if(c?.status!=='EXACT_FUNDED_COLLECTIVE_PPF_CONTEXT_CURRENT'||
    !Number.isFinite(time)||Date.parse(c.as_known_at)!==time||
    c.read_only!==true||c.execution_authorized!==false||c.new_source_access_authorized!==false||
    !sha.test(c.context_sha256??'')||!sha.test(inventory??'')||
    c.owner_id!==scope?.owner_id||c.inventory_sha256!==inventory||
    c.deployment_id!==scope?.deployment_id||c.trial_id!==scope?.trial_id||
    c.approval_receipt_sha256!==scope?.approval_receipt_sha256||
    c.approval_receipt_sha256!==snapshot.approval_receipt_sha256||
    c.manifest_sha256!==snapshot.manifest_sha256||
    c.archive_receipt_sha256!==snapshot.archive_receipt_sha256||
    c.snapshot_sha256!==snapshot.snapshot_sha256||
    !Array.isArray(c.entries)||c.entries.length>4) return null;
 const seen=new Set(), entries=[];
 for(const e of c.entries){
  const known=Date.parse(e?.known_at);
  if(!e||!['HISTORICAL_JUDGMENT','VERIFIED_EXPERIENCE'].includes(e.kind)||
     !sha.test(e.record_receipt_sha256??'')||seen.has(e.record_receipt_sha256)||
     !(e.member_sha256===null||sha.test(e.member_sha256??''))||
     !Number.isFinite(known)||known>time||typeof e.statement!=='string'||!e.statement.trim()||
     Buffer.byteLength(e.statement,'utf8')>480||/[\u0000-\u001f\u007f]/u.test(e.statement))return null;
  seen.add(e.record_receipt_sha256);
  entries.push(Object.freeze({kind:e.kind,member_sha256:e.member_sha256,
   record_receipt_sha256:e.record_receipt_sha256,known_at:new Date(known).toISOString(),statement:e.statement}));
 }
 return Object.freeze({digest:c.context_sha256,entries:Object.freeze(entries)});
}

// This changes no model or ordering judgment. Pages are storage boundaries.
// Their short titles are archival hints, not qualified evidence or causal claims.
// A relevant lead must be read against its exact source/receipt before action.
export function buildCollectiveWorkInquiryPacket({
 snapshot,inspect,observedAt,scope=null
}={}){
 if(snapshot?.status!=='EXACT_AUTHORIZED_WORK_BATCH_SNAPSHOT'||
    snapshot.execution_authorized!==false||snapshot.job_readiness_verified!==false||
    ![snapshot.archive_receipt_sha256,snapshot.manifest_sha256,snapshot.approval_receipt_sha256,snapshot.snapshot_sha256]
      .every(x=>sha.test(x??''))||!Array.isArray(snapshot.members)||snapshot.members.length!==128||
    typeof inspect!=='function'||!Number.isFinite(Date.parse(observedAt)))return null;
 const history=scope===null?(snapshot.ppf_context==null?{digest:null,entries:[]}:null):
  readCollectiveWorkContext(snapshot,scope,observedAt);
 if(history===null)return null;
 const recovery=snapshot.recovery;
 if(recovery!=null&&(
    recovery.status!=='EXACT_RECOVERY_PARENT'||recovery.execution_authorized!==false||recovery.materiality_assessed!==false||
    !sha.test(recovery.parent_manifest_sha256??'')||!sha.test(recovery.parent_approval_sha256??'')||
    recovery.parent_manifest_sha256===snapshot.manifest_sha256||
    !Number.isSafeInteger(recovery.changed_revision_count)||recovery.changed_revision_count<1||
    recovery.changed_revision_count>snapshot.members.length))return null;
 const unique=new Set(), rows=[], citations=[], counts={unresolved:0,settled:0,not_current:0};
 let verifiedDifferent=0;
 for(const [index,m] of snapshot.members.entries()){
  const title=short(m?.title,56),source=short(m?.source_family,20);
  if(!title||!source||!sha.test(m?.member_sha256??'')||!sha.test(m?.evidence_sha256??'')||
     unique.has(m.member_sha256)||!allowed.has(m.disposition)||!Number.isFinite(Date.parse(m.first_discovered_at))||
     Date.parse(m.first_discovered_at)>Date.parse(observedAt)||
     (m.historical_receipt_sha256!=null&&(m.disposition!=='SETTLED_NO_REPLAY'||!sha.test(m.historical_receipt_sha256))))
   return null;
  const relation=m.revision_relation??null;
  if(recovery==null?relation!==null:!['SAME_PINNED_REVISION','DIFFERENT_REVISION_MATERIALITY_UNKNOWN'].includes(relation))return null;
  if(relation==='DIFFERENT_REVISION_MATERIALITY_UNKNOWN')verifiedDifferent++;
  unique.add(m.member_sha256);
  if(m.disposition==='SETTLED_NO_REPLAY'){counts.settled++;continue;}
  if(m.disposition==='SOURCE_NO_LONGER_CURRENT'){counts.not_current++;continue;}
  counts.unresolved++;
  const id='w'+String(index+1).padStart(3,'0');
  rows.push([id,title,source,new Date(m.first_discovered_at).toISOString().slice(0,10),types[m.disposition],
   ...(recovery==null?[]:[relation])]);
  citations.push(Object.freeze({member_id:id,member_sha256:m.member_sha256,
   evidence_sha256:m.evidence_sha256,historical_receipt_sha256:m.historical_receipt_sha256??null}));
 }
 if(!rows.length||(recovery!=null&&verifiedDifferent!==recovery.changed_revision_count))return null;
 const refs=new Map(citations.map(x=>[x.member_sha256,x.member_id]));
 if(history.entries.some(e=>e.member_sha256!==null&&!refs.has(e.member_sha256)))return null;
 const evidence=[],signalReceipts=[];
 for(let i=0;i<8;i++){
  const id='evidence_'+(i+1);
  const pageRows=rows.slice(Math.floor(i*rows.length/8),Math.floor((i+1)*rows.length/8));
  const pageHistory=history.entries.flatMap((e,j)=>{
   const ref=e.member_sha256===null?null:refs.get(e.member_sha256);
   if(ref===null?i!==j:!pageRows.some(row=>row[0]===ref))return [];
   return [{applies_to_reference:ref,kind:e.kind,known_at:e.known_at,statement:e.statement}];
  });
  const raw=JSON.stringify({kind:'ARCHIVED_WORK_INDEX_NOT_A_VERIFICATION',total_originals:snapshot.members.length,
   routing_counts:counts,
   ...(recovery==null?{}:{recovery_context:{
    past:'The prior investigation retained exact original evidence pins. A pin match does not mean the lead was investigated or verified.',
    present:'Different revisions do not by themselves establish a material change. The reason for the change may be unknown until authorized source evidence is inspected.',
    future:'Determine what additional authorized evidence would change the next action, and what depends on that answer. Do not replay settled work.'
   }}),
   columns:['reference','archived title','source family','first recorded date','previous triage',
    ...(recovery==null?[]:['relationship to the preserved original evidence'])],
   observations:pageRows,
   ...(pageHistory.length?{authorized_historical_context:pageHistory}:{})});
  const input={message:raw,source:'PROVIDER_OBSERVATION',observedAt};
  const original=createRawSignalPacket(input);
  const signal=inspect(input);
  if(!signal||signal.execution_authorized!==false||signal.semantic_accuracy_verified!==false||
     signal.raw_content_digest!==original.raw_content_digest||signal.packet_id!==original.packet_id||
     !/^tr:[a-f0-9]{32}$/.test(signal.transformation_receipt_id??''))return null;
  evidence.push({id,observation:raw});
  signalReceipts.push({evidence_id:id,receipt:signal.transformation_receipt_id,digest:signal.raw_content_digest});
 }
 // The existing standalone PPF gateway accepts 8 packets and 20k characters.
 // The complete signed archive is validated above. Only unresolved members are sent to the model.
 if(JSON.stringify(evidence).length>20000)return null;
 return {evidence,signal_receipts:signalReceipts,citations,manifest_sha256:snapshot.manifest_sha256,
  archive_receipt_sha256:snapshot.archive_receipt_sha256,approval_receipt_sha256:snapshot.approval_receipt_sha256,
  snapshot_sha256:snapshot.snapshot_sha256,ppf_context_sha256:history.digest,
  packet_sha256:digest(JSON.stringify([snapshot.snapshot_sha256,snapshot.manifest_sha256,evidence,signalReceipts,citations,...(history.digest===null?[]:[history.digest])])),
  routed_count:counts.unresolved,excluded_settled_count:counts.settled,excluded_not_current_count:counts.not_current,
  evaluation_scope:history.digest===null?'COLLECTIVE_INDEX_ONLY':'COLLECTIVE_WITH_AUTHORIZED_PPF_CONTEXT',execution_authorized:false,job_readiness_verified:false,
  model_options:{standalone:true,preserveCourses:true,preShiftWorkFormation:false}
 };
}
