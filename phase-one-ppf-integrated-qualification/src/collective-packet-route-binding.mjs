// Candidate transport-side validation. No storage, grants, provider call or
// job admission. Aliases and page names stay local to the one metered packet.
import {createHash} from 'node:crypto';

const sha=/^sha256:[a-f0-9]{64}$/;
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[0-9a-f]{12}$/;
const dpl=/^dpl_[a-zA-Z0-9]{8,96}$/;
const active=new Set(['NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED']);
const known=new Set([...active,'SETTLED_NO_REPLAY','SOURCE_NO_LONGER_CURRENT']);
const kind='COLLECTIVE_ARCHIVE_ROUTE_SIDECAR_V1';
const isRecord=x=>x!=null&&typeof x==='object'&&!Array.isArray(x);
const hash=x=>'sha256:'+createHash('sha256').update(x).digest('hex');
const digest=x=>hash(JSON.stringify(x));
const hashOf=(x)=>typeof x==='string'&&sha.test(x);
const ids=x=>[x.owner_id,x.trial_id,x.deployment_id,x.approval_receipt_sha256,x.snapshot_sha256,
 x.archive_receipt_sha256,x.manifest_sha256,x.packet_sha256,x.request_sha256];
const routeDigest=(x,rows)=>digest([kind,...ids(x),rows]);

// Invoke in the existing transport, after the exact existing body/role/model
// checks but before native preflight/reserve. Persist the sidecar and request
// digest transactionally with that existing reservation (not implemented here).
export function projectCollectivePacketRouteSidecar({scope,snapshot,packet,requestBody}={}){
 if(!isRecord(scope)||!isRecord(snapshot)||!isRecord(packet)||
    !uuid.test(scope.owner_id??'')||!uuid.test(scope.trial_id??'')||!dpl.test(scope.deployment_id??'')||
    ![scope.approval_receipt_sha256,scope.snapshot_sha256,scope.archive_receipt_sha256,
      snapshot.manifest_sha256,packet.packet_sha256].every(hashOf)||
    !['approval_receipt_sha256','snapshot_sha256','archive_receipt_sha256'].every(k=>scope[k]===snapshot[k]&&packet[k]===snapshot[k])||
    snapshot.manifest_sha256!==packet.manifest_sha256||
    snapshot.status!=='EXACT_AUTHORIZED_WORK_BATCH_SNAPSHOT'||snapshot.execution_authorized!==false||
    snapshot.job_readiness_verified!==false||packet.execution_authorized!==false||packet.job_readiness_verified!==false||
    packet.evaluation_scope!=='COLLECTIVE_INDEX_ONLY'||!Array.isArray(snapshot.members)||snapshot.members.length!==128||
    !Array.isArray(packet.evidence)||packet.evidence.length!==8||!Array.isArray(packet.signal_receipts)||packet.signal_receipts.length!==8||
    !Array.isArray(packet.citations)||typeof requestBody!=='string'||Buffer.byteLength(requestBody)>80000) return null;
 let body, visible;
 try{ body=JSON.parse(requestBody); visible=JSON.parse(body.input[1].content); }catch{return null;}
 if(!isRecord(body)||body.store!==false||body.model!=='gpt-5.4-2026-03-05'||!Array.isArray(body.input)||
    body.input.length!==2||body.input[0]?.role!=='system'||body.input[1]?.role!=='user'||!isRecord(visible)||
    JSON.stringify(visible.evidence)!==JSON.stringify(packet.evidence)||
    digest([snapshot.snapshot_sha256,snapshot.manifest_sha256,packet.evidence,packet.signal_receipts,packet.citations])!==packet.packet_sha256) return null;
 const seen=new Set(), eligible=[];
 for(const [index,m] of snapshot.members.entries()){
  if(!isRecord(m)||!hashOf(m.member_sha256)||!hashOf(m.evidence_sha256)||seen.has(m.member_sha256)||!known.has(m.disposition))return null;
  seen.add(m.member_sha256);
  if(active.has(m.disposition))eligible.push([m,'w'+String(index+1).padStart(3,'0')]);
 }
 if(!eligible.length||packet.citations.length!==eligible.length||packet.routed_count!==eligible.length)return null;
 const routeRows=[];
 for(let i=0;i<8;i++){
  const evidence=packet.evidence[i],signal=packet.signal_receipts[i],page='evidence_'+(i+1);
  if(evidence?.id!==page||signal?.evidence_id!==page||typeof evidence.observation!=='string'||
     signal.digest!==hash(evidence.observation)||!/^tr:[a-f0-9]{32}$/.test(signal.receipt??''))return null;
  let parsed;
  try{parsed=JSON.parse(evidence.observation);}catch{return null;}
  const start=Math.floor(i*eligible.length/8),end=Math.floor((i+1)*eligible.length/8);
  if(parsed?.kind!=='ARCHIVED_WORK_INDEX_NOT_A_VERIFICATION'||!Array.isArray(parsed.observations)||
     parsed.observations.length!==end-start)return null;
  for(let n=start;n<end;n++){
   const [member,alias]=eligible[n],cite=packet.citations[n],row=parsed.observations[n-start];
   if(cite?.member_id!==alias||cite?.member_sha256!==member.member_sha256||cite?.evidence_sha256!==member.evidence_sha256||
      !Array.isArray(row)||row[0]!==alias)return null;
   routeRows.push(Object.freeze([page,member.member_sha256,member.evidence_sha256]));
  }
 }
 const binding={
  kind,owner_id:scope.owner_id,trial_id:scope.trial_id,deployment_id:scope.deployment_id,
  approval_receipt_sha256:scope.approval_receipt_sha256,snapshot_sha256:scope.snapshot_sha256,
  archive_receipt_sha256:scope.archive_receipt_sha256,manifest_sha256:snapshot.manifest_sha256,
  packet_sha256:packet.packet_sha256,request_sha256:hash(requestBody),routes:Object.freeze(routeRows),
  execution_authorized:false,job_readiness_verified:false
 };
 return Object.freeze({...binding,route_sha256:routeDigest(binding,routeRows)});
}

// Only a native-authenticated, previously recorded binding may enter this
// helper. 'recorded' fields are from the metered request + durable advisory
// row, not the incoming queue message or suggested target.
export function resolveRecordedCollectiveRoute({binding,recorded,member}={}){
 if(binding?.kind!==kind||binding.execution_authorized!==false||binding.job_readiness_verified!==false||
    !Array.isArray(binding.routes)||!binding.routes.length||binding.routes.length>128||
    !isRecord(recorded)||!hashOf(recorded.route_sha256)||
    binding.route_sha256!==recorded.route_sha256||
    !ids(binding).every((v,i)=>v===ids(recorded)[i])||
    !uuid.test(recorded.owner_id??'')||!uuid.test(recorded.trial_id??'')||!dpl.test(recorded.deployment_id??'')||
    !ids(recorded).slice(3).every(hashOf)||!hashOf(member?.member_sha256)||!hashOf(member?.evidence_sha256)||
    !active.has(member?.disposition)||routeDigest(binding,binding.routes)!==recorded.route_sha256)return null;
 const seen=new Set();
 let page=null;
 for(const row of binding.routes){
  if(!Array.isArray(row)||row.length!==3||!/^evidence_[1-8]$/.test(row[0]??'')||
     !hashOf(row[1])||!hashOf(row[2])||seen.has(row[1]))return null;
  seen.add(row[1]);
  if(row[1]===member.member_sha256&&row[2]===member.evidence_sha256)page=row[0];
 }
 return page===null?null:Object.freeze({page_id:page,route_sha256:recorded.route_sha256,
  member_sha256:member.member_sha256,evidence_sha256:member.evidence_sha256,execution_authorized:false});
}
