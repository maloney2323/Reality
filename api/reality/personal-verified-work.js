import {privateChatConfig,authenticatedChatSession} from '../../src/reality-private-chat-auth-v0.1.js';
import {shiftDatabase,shiftRpc} from '../../src/reality-governed-shift-boundary-v1.js';

const project='txqgqqievsttobujcsli';
const branch='reality/isolated-openai-governance-gateway-20261108';
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const text=(s,max)=>typeof s==='string'&&s.trim().length>0&&s.length<=max;
export function verifiedWorkRows(p,owner,now=Date.now()){
 if(p?.owner_id!==owner||p.status!=='OWNER_PRE_SHIFT_QUALIFIED_ACTS_READ_ONLY'||
    p.read_only!==true||p.execution_authorized!==false||p.installation_authorized!==false||
    !Array.isArray(p.items)||p.items.length>20)throw Error('UNVERIFIED_WORK_READBACK');
 const unique=new Set();
 const jobs=[];
 for(const r of p.items){
  if(r?.execution_authorized!==false||!sha.test(r.qualification_receipt_sha256??'')||
     !sha.test(r.decision_receipt_sha256??'')||!sha.test(r.independent_verifier_receipt_sha256??'')||
     r.independent_verifier_receipt_sha256===r.decision_receipt_sha256||
     !text(r.why_it_matters,800)||!text(r.expected_benefit,400)||!text(r.success_test,650)||
     !text(r.source_ref,280)||!(Date.parse(r.valid_until)>now)||unique.has(r.qualification_receipt_sha256))
   throw Error('UNVERIFIED_WORK_ROW');
  unique.add(r.qualification_receipt_sha256);
  jobs.push({source:r.source_ref,reason:r.why_it_matters,benefit:r.expected_benefit,
    success:r.success_test,valid_until:r.valid_until,receipt:r.independent_verifier_receipt_sha256});
 }
 return jobs;
}
export function verifiedRecovery(r){
 if(r?.execution_authorized!==false)throw Error('UNVERIFIED_RECOVERY_READBACK');
 if(r.status==='NO_EXACT_WORK_RECOVERY_HOLD')return null;
 if(r.status!=='EXACT_WORK_RECOVERY_NEEDS_RECONCILIATION'||
    !Number.isSafeInteger(r.matched_count)||r.matched_count<0||r.matched_count>=128||
    !Number.isSafeInteger(r.unmatched_count)||r.matched_count+r.unmatched_count!==128||
    r.finding_count!==128||r.original_approval_recorded!==true||typeof r.original_approval_current!=='boolean'||
    r.can_continue_with_updated_evidence!==false||r.can_split_batch!==false||r.updated_scope_review_ready!==false||
    r.next_action!=='RECONCILE_EXACT_CHANGED_MEMBERS_AND_PREPARE_REVIEW'||
    !Number.isSafeInteger(r.revalidation_scope_draft_count)||r.revalidation_scope_draft_count<0||
    r.revalidation_scope_draft_count>r.unmatched_count||
    typeof r.model_reservation_recorded!=='boolean')throw Error('UNVERIFIED_RECOVERY_READBACK');
 return {status:r.status,matched_count:r.matched_count,unmatched_count:r.unmatched_count,finding_count:r.finding_count,
    original_approval_current:r.original_approval_current,updated_scope_review_ready:false,
    revalidation_scope_draft_count:r.revalidation_scope_draft_count,
    model_reservation_recorded:r.model_reservation_recorded,execution_authorized:false};
}
export default async function handler(req,res){
 res.setHeader('Cache-Control','private, no-store');
 if(req.method!=='GET')return res.status(405).setHeader('Allow','GET').json({ok:false});
 const selectors=Object.keys(req.query??{});
 const recovery=selectors.length===1&&req.query.view==='discovery-recovery';
 if(!recovery&&selectors.length)return res.status(400).json({ok:false});
 const env=process.env;
 if(env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!==branch||
    env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==project)return res.status(403).json({ok:false});
 try{
  privateChatConfig();
  const s=await authenticatedChatSession(req,res);
  if(!uuid.test(s?.user_id??''))return res.status(401).json({ok:false});
  const db=shiftDatabase(env);
  if(db.project!==project||db.url!==s.config?.url||db.url!=='https://'+project+'.supabase.co')
   return res.status(403).json({ok:false});
  if(recovery){
   const r=await shiftRpc(db,'reality_read_owner_exact_work_recovery_v1',{p_owner:s.user_id});
   return res.status(200).json({ok:true,recovery:verifiedRecovery(r),execution_authorized:false});
  }
  const packet=await shiftRpc(db,'reality_read_owner_current_pre_shift_acts_v1',{p_owner:s.user_id});
  return res.status(200).json({ok:true,jobs:verifiedWorkRows(packet,s.user_id),execution_authorized:false});
 }catch{return res.status(503).json({ok:false});}
}
