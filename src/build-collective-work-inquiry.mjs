import {createHash} from 'node:crypto';
const sha=/^sha256:[0-9a-f]{64}$/;
const allowed=new Set(['NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED','SETTLED_NO_REPLAY','SOURCE_NO_LONGER_CURRENT']);
const types={'NEEDS_CURRENT_VALIDATION':'current','HISTORICAL_REVALIDATION_REQUIRED':'revalidate',
 'SETTLED_NO_REPLAY':'settled_no_replay','SOURCE_NO_LONGER_CURRENT':'not_current'};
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

// This changes no model or ordering judgment. Pages are storage boundaries.
// Their short titles are archival hints, not qualified evidence or causal claims.
// A relevant lead must be read against its exact source/receipt before action.
export function buildCollectiveWorkInquiryPacket({
 snapshot,inspect,observedAt
}={}){
 if(snapshot?.status!=='EXACT_AUTHORIZED_WORK_BATCH_SNAPSHOT'||
    snapshot.execution_authorized!==false||snapshot.job_readiness_verified!==false||
    ![snapshot.archive_receipt_sha256,snapshot.manifest_sha256,snapshot.approval_receipt_sha256,snapshot.snapshot_sha256]
      .every(x=>sha.test(x??''))||!Array.isArray(snapshot.members)||snapshot.members.length!==128||
    typeof inspect!=='function'||!Number.isFinite(Date.parse(observedAt)))return null;
 const unique=new Set(), rows=[], citations=[];
 for(const [index,m] of snapshot.members.entries()){
  const title=short(m?.title,56),source=short(m?.source_family,20);
  if(!title||!source||!sha.test(m?.member_sha256??'')||!sha.test(m?.evidence_sha256??'')||
     unique.has(m.member_sha256)||!allowed.has(m.disposition)||!Number.isFinite(Date.parse(m.first_discovered_at))||
     Date.parse(m.first_discovered_at)>Date.parse(observedAt)||
     (m.historical_receipt_sha256!=null&&(m.disposition!=='SETTLED_NO_REPLAY'||!sha.test(m.historical_receipt_sha256))))
   return null;
  unique.add(m.member_sha256);
  const id='w'+String(index+1).padStart(3,'0');
  rows.push([id,title,source,new Date(m.first_discovered_at).toISOString().slice(0,10),types[m.disposition],
   m.historical_receipt_sha256==null?'':'linked historical receipt']);
  citations.push(Object.freeze({member_id:id,member_sha256:m.member_sha256,
   evidence_sha256:m.evidence_sha256,historical_receipt_sha256:m.historical_receipt_sha256??null}));
 }
 const evidence=[],signalReceipts=[];
 for(let i=0;i<8;i++){
  const id='evidence_'+(i+1);
  const raw=JSON.stringify({kind:'ARCHIVED_WORK_INDEX_NOT_A_VERIFICATION',total_originals:128,
   columns:['reference','archived title','source family','first recorded date','previous triage','historical evidence link'],
   observations:rows.slice(i*16,(i+1)*16)});
  const signal=inspect({message:raw,source:'PROVIDER_OBSERVATION',observedAt});
  if(!signal||signal.execution_authorized!==false||signal.semantic_accuracy_verified!==false||
     signal.raw_content_digest!==digest(raw)||!/^rsp:[a-f0-9]{32}$/.test(signal.packet_id??'')||
     !/^tr:[a-f0-9]{32}$/.test(signal.transformation_receipt_id??''))return null;
  evidence.push({id,observation:raw});
  signalReceipts.push({evidence_id:id,receipt:signal.transformation_receipt_id,digest:signal.raw_content_digest});
 }
 // The existing standalone PPF gateway accepts 8 packets and 20k characters.
 // Refuse an input which would silently omit original members.
 if(JSON.stringify(evidence).length>20000)return null;
 return {evidence,signal_receipts:signalReceipts,citations,manifest_sha256:snapshot.manifest_sha256,
  archive_receipt_sha256:snapshot.archive_receipt_sha256,approval_receipt_sha256:snapshot.approval_receipt_sha256,
  snapshot_sha256:snapshot.snapshot_sha256,
  packet_sha256:digest(JSON.stringify([snapshot.snapshot_sha256,snapshot.manifest_sha256,evidence,signalReceipts,citations])),
  evaluation_scope:'COLLECTIVE_INDEX_ONLY',execution_authorized:false,job_readiness_verified:false,
  model_options:{standalone:true,preserveCourses:true,preShiftWorkFormation:false}
 };
}
