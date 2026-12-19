import {createHash} from 'node:crypto';
import {shiftRpc} from './reality-governed-shift-boundary-v1.js';
import {validateStandaloneUniverseDecision} from './reality-dynamic-employee-inquiry-worker-v1.js';

const coverage='CURRENT_AUTHORIZED_RECORDED_ADVISORIES_ONLY';
const digest=/^sha256:[0-9a-f]{64}$/;
const packet=/^rsp:[a-f0-9]{32}$/;
const transformation=/^tr:[a-f0-9]{32}$/;
const id=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const provider=/^provider:[a-z][a-z0-9-]{1,63}:[a-zA-Z0-9._:/-]{1,160}$/;
const flags={advisory_only:true,independently_verified:false,absence_established:false,
 execution_authorized:false,installation_authorized:false,external_actions_authorized:false};
export async function readOwnerExternalUniverseAdvisories({session,db,call=shiftRpc}={}){
 const owner=session?.user_id;
 // Do not fall back to the Continuity Benchmark or another project's key.
 if(!id.test(owner??'')||db?.strictSecrets!==true||db.project!=='txqgqqievsttobujcsli'||
    db.url!=='https://'+db.project+'.supabase.co'||!db.secretKey)return null;
 try{
  const result=await call(db,'reality_read_owner_external_universe_advisories_v1',{p_owner_id:owner},{timeoutMs:2000});
  if(result?.owner_id!==owner||result.coverage!==coverage||!Array.isArray(result.items)||result.items.length>5)return null;
  const items=result.items.map(row=>{
   const d=validateStandaloneUniverseDecision(row?.decision,key=>/^evidence_[1-8]$/.test(key));
   const s=row?.advisory_signal;
   if(!d||(d.mode==='defer'&&!d.findings?.length)||!d.evidence_ids.includes('evidence_1')||!provider.test(row.source_ref??'')||
      !Number.isFinite(Date.parse(row.known_at))||!digest.test(row.evidence_receipt_sha256??'')||
      !digest.test(row.decision_receipt_sha256??'')||!packet.test(s?.intake_packet??'')||
      !packet.test(s?.output_packet??'')||!transformation.test(s?.intake_transformation??'')||
      !transformation.test(s?.output_transformation??'')||
      s.output_sha256!=='sha256:'+createHash('sha256').update(JSON.stringify(JSON.stringify(d))).digest('hex'))return null;
   return {source_ref:row.source_ref,known_at:row.known_at,evidence_receipt_sha256:row.evidence_receipt_sha256,
    decision_receipt_sha256:row.decision_receipt_sha256,reason:d.reason,question_or_suggestion:d.next_step||null,
    findings:d.findings??[],signal:{intake_packet:s.intake_packet,output_packet:s.output_packet,
     intake_transformation:s.intake_transformation,output_transformation:s.output_transformation},...flags};
  });
  if(items.some(v=>!v))return null;
  return {status:'OWNER_EXTERNAL_UNIVERSE_ADVISORIES_READ_ONLY',coverage,items,...flags};
 }catch{return null;}
}
