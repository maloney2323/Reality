import {createHash} from 'node:crypto';
import {shiftRpc} from './reality-governed-shift-boundary-v1.js';
import {validateRecordedUniverseDecision,validateAdvisoryChecks,inventoryRecordCheck} from './reality-dynamic-employee-inquiry-worker-v1.js';

const coverage='CURRENT_AUTHORIZED_RECORDED_ADVISORIES_ONLY';
const digest=/^sha256:[0-9a-f]{64}$/;
const packet=/^rsp:[a-f0-9]{32}$/;
const transformation=/^tr:[a-f0-9]{32}$/;
const id=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const provider=/^provider:[a-z][a-z0-9-]{1,63}:[a-zA-Z0-9._:/-]{1,160}$/;
const flags={advisory_only:true,independently_verified:false,absence_established:false,
 execution_authorized:false,installation_authorized:false,external_actions_authorized:false};
const priorReviewedBrief=(prior,{source,receipt,now,revisionAt})=>{
 if(prior?.source_ref!==source||prior.decision_receipt_sha256!==receipt||
    !digest.test(prior.evidence_receipt_sha256??'')||
    !Number.isFinite(Date.parse(prior.known_at))||Date.parse(prior.known_at)>revisionAt)return null;
 const d=validateRecordedUniverseDecision(prior.decision,key=>/^evidence_[1-8]$/.test(key));
 const signal=prior.advisory_signal;
 // The original source is current, but this readback cannot revalidate every
 // separately admitted historical input. Keep multi-source history receipt-only.
 if(!d||d.evidence_ids.length!==1||d.evidence_ids[0]!=='evidence_1'||!packet.test(signal?.intake_packet??'')||
    !packet.test(signal?.output_packet??'')||!transformation.test(signal?.intake_transformation??'')||
    !transformation.test(signal?.output_transformation??'')||
    signal.output_sha256!=='sha256:'+createHash('sha256').update(JSON.stringify(JSON.stringify(d))).digest('hex'))return null;
 // Historical display is not a second authorization; never revive an expired review.
 const b=validateAdvisoryChecks(d.advisory_review,d,now)?.customer_brief;
 return b?.evidence_ids.length===1&&b.evidence_ids[0]==='evidence_1'?{finding:b.finding,uncertainty:b.uncertainty,known_at:prior.known_at,
   evidence_receipt_sha256:prior.evidence_receipt_sha256}:null;
};
export function readOwnerExternalUniverseAdvisories(options={}){
 return readAdvisories(options);
}
async function readAdvisories({session,db,call=shiftRpc,now=Date.now}={},selectedReceipt=null){
 const owner=session?.user_id;
 // Do not fall back to the Continuity Benchmark or another project's key.
 if(!id.test(owner??'')||db?.strictSecrets!==true||db.project!=='txqgqqievsttobujcsli'||
    db.url!=='https://'+db.project+'.supabase.co'||!db.secretKey)return null;
 try{
  const result=await call(db,'reality_read_owner_external_universe_advisories_v1',{p_owner_id:owner},{timeoutMs:2000});
  if(result?.owner_id!==owner||result.coverage!==coverage||!Array.isArray(result.items)||result.items.length>5)return null;
  const clock=now();
  if(!Number.isFinite(clock))return null;
  const items=result.items.map(row=>{
   const d=validateRecordedUniverseDecision(row?.decision,key=>/^evidence_[1-8]$/.test(key));
   const s=row?.advisory_signal;
   if(!d||(d.mode==='defer'&&!d.findings?.length)||!d.evidence_ids.includes('evidence_1')||!provider.test(row.source_ref??'')||
      !Number.isFinite(Date.parse(row.known_at))||!digest.test(row.evidence_receipt_sha256??'')||
      !digest.test(row.decision_receipt_sha256??'')||!packet.test(s?.intake_packet??'')||
      !packet.test(s?.output_packet??'')||!transformation.test(s?.intake_transformation??'')||
      !transformation.test(s?.output_transformation??'')||
      s.output_sha256!=='sha256:'+createHash('sha256').update(JSON.stringify(JSON.stringify(d))).digest('hex'))return null;
   if((row.owner_id!==undefined&&row.owner_id!==owner)||Date.parse(row.known_at)>clock)return false;
   // No free-form model field is an owner instruction. Retain the original
   // decision privately, even when a permissive reviewer misclassifies it.
   let presentation;
   if(d.record_check){
    const current=inventoryRecordCheck(row.current_inventory_comparison,row.known_at,d.record_check.valid_until,clock,
     {owner_id:owner,source_ref:row.source_ref,evidence_receipt_sha256:row.evidence_receipt_sha256});
    if(!current||JSON.stringify(current)!==JSON.stringify(d))return false;
    presentation={record_check_only:true,valid_until:current.record_check.valid_until,
     reason:current.reason,question_or_suggestion:null,
     findings:current.findings};
   }else{
    const reviewed=validateAdvisoryChecks(d.advisory_review,d,clock);
    const prior=row.superseded_decision_receipt_sha256;
    if(prior!==undefined&&(!digest.test(prior)||prior===row.decision_receipt_sha256))return null;
    // The applied correction link comes only from the authenticated,
    // independently verified Ledger join, not from any model output field.
    if(row.prior_advisory!==undefined&&prior===undefined)return null;
    const corrected=prior?{status:'INDEPENDENT_CORRECTION_RECORDED',
     before:priorReviewedBrief(row.prior_advisory,{source:row.source_ref,receipt:prior,now:clock,revisionAt:Date.parse(row.known_at)}),
     previous_decision_receipt_sha256:prior,correction_receipt_sha256:row.evidence_receipt_sha256,
     revised_decision_receipt_sha256:row.decision_receipt_sha256}:null;
    if(!reviewed&&prior===undefined)return false;
    if(!reviewed) return {correction_notice_only:true,summary_only:true,
     superseded_decision_receipt_sha256:prior,correction_history:corrected,source_ref:row.source_ref,known_at:row.known_at,
     evidence_receipt_sha256:row.evidence_receipt_sha256,decision_receipt_sha256:row.decision_receipt_sha256,
     reason:'An independent outcome corrected the basis of an earlier advisory. Revised reasoning is not available in this notice.',
     question_or_suggestion:null,findings:[],...flags};
    const labels={RELATIONSHIP_HYPOTHESIS:'Possible relationship',CONDITIONAL_POSSIBILITY:'Conditional possibility',
     MATERIAL_UNCERTAINTY:'Unresolved uncertainty'};
    // Source admission is proved by the Ledger; a valid retained review is portable.
    const brief=reviewed.customer_brief;
    const context=brief?.context;
    presentation={summary_only:true,valid_until:reviewed.valid_until,
     ...(brief?{reviewed_brief:{status:'REVIEWED_NOT_INDEPENDENTLY_VERIFIED',
      finding:brief.finding,implication:brief.implication,uncertainty:brief.uncertainty,
      cited_evidence_count:brief.evidence_ids.length,
      ...(context?{questions:context.questions.map(q=>q.question),
       ...(context.futures?{conditional_futures:context.futures}:{})}:{})}}:{}),
     ...(prior?{superseded_decision_receipt_sha256:prior,correction_history:corrected}:{}),
     ...(selectedReceipt===row.decision_receipt_sha256&&reviewed.comparisons.length?{reviewed_basis:{
      status:'RECORDED_ADVISORY_COMPARISON_NOT_INDEPENDENTLY_VERIFIED',
      comparisons:reviewed.comparisons.map(({required,available})=>({required,available}))
     }}:{}),
     ...(d.inquiry_questions?{question_count:d.inquiry_questions.length}:{}),
     reason:d.conditional_courses?'Two possible answers were recorded. Their implications need independent review.':
      'A finding was recorded. Its interpretation needs independent review.',
     question_or_suggestion:null,findings:(d.findings??[]).map((f,fi)=>({
      kind:f.kind,finding:labels[f.kind]+' · '+f.evidence_ids.length+(f.evidence_ids.length===1?' evidence reference':' evidence references'),
      evidence_ids:f.evidence_ids,reconsider_if:'The source record changes.',
      temporal_links:(f.temporal_links??[]).map((l,li)=>({from:l.from,to:l.to,evidence_ids:l.evidence_ids,
       assessment:context?.relationships.find(x=>x.finding_index===fi&&x.link_index===li)?.assessment??
        'A connection was proposed. Its details are withheld.'}))}))};
   }
   return {...presentation,source_ref:row.source_ref,known_at:row.known_at,evidence_receipt_sha256:row.evidence_receipt_sha256,
    decision_receipt_sha256:row.decision_receipt_sha256,signal:{intake_packet:s.intake_packet,output_packet:s.output_packet,
     intake_transformation:s.intake_transformation,output_transformation:s.output_transformation},...flags};
  });
  if(items.some(v=>v===null))return null;
  // Repeated rows for a single receipt are delivery duplicates. Conflicting
  // values under the same identity cannot be reconciled by the presenter.
  const unique=new Map();
  for(const [i,item] of items.entries()){
   const key=result.items[i].decision_receipt_sha256;
   if(unique.has(key)&&JSON.stringify(unique.get(key))!==JSON.stringify(item))return null;
   unique.set(key,item);
  }
  const available=[...unique.values()].filter(Boolean);
  return {status:'OWNER_EXTERNAL_UNIVERSE_ADVISORIES_READ_ONLY',coverage,items:available,
   withheld_count:items.filter(v=>v===false).length,...flags};
 }catch{return null;}
}

const nonceUuid=/^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/;
export const isDiscoveryQuestionRequestId=value=>/^[a-f0-9]{8}-[a-f0-9]{4}-8[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/.test(value??'');
// A public deterministic request identity binds a retry to its original
// selection. It is emphatically not evidence, permission or a secret token.
export function discoveryQuestionRequestId({conversationId,nonce,receipt}={}){
 if(!id.test(conversationId??'')||!nonceUuid.test(nonce??'')||!digest.test(receipt??''))return null;
 const h=createHash('sha256').update('discovery-question-v1|'+conversationId+'|'+nonce+'|'+receipt).digest('hex');
 return h.slice(0,8)+'-'+h.slice(8,12)+'-8'+h.slice(13,16)+'-8'+h.slice(17,20)+'-'+h.slice(20,32);
}
export async function readExactSelectedDiscovery({session,db,receipt,call,now}={}){
 if(!digest.test(receipt??''))return null;
 const feed=await readAdvisories({session,db,call,now},receipt);
 const matches=feed?.items.filter(x=>x.decision_receipt_sha256===receipt)??[];
 return matches.length===1&&!matches[0].record_check_only&&!matches[0].correction_notice_only?matches[0]:null;
}
