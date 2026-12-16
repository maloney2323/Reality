const SHA=/^sha256:[a-f0-9]{64}$/;
const unresolvedStatus=new Set(['DEADLINE_DUE_OUTCOME_UNVERIFIED','INDEPENDENT_VERIFIER_UNAVAILABLE']);
const UUID=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;

const OWNER_GOAL=/^user-goal:[a-f0-9]{32}$/;

function confirmedMission(data,owner){
 const m=data?.mission;
 if(data?.status!=='OWNER_CONFIRMED_MISSION_EVIDENCE_READ_ONLY'||data.owner_id!==owner||
    data.execution_authorized!==false||data.goal_mutation_authorized!==false||data.goal_outcome_verified!==false||
    m?.user_confirmed!==true||!OWNER_GOAL.test(m.goal_id??'')||!UUID.test(m.goal_transition_receipt_id??'')||
    !Number.isSafeInteger(m.goal_revision)||m.goal_revision<1||typeof m.source_ref!=='string'||!m.source_ref||
    typeof m.title!=='string'||!m.title.trim()||m.title.length>700)return null;
 return [m.goal_id,m.goal_transition_receipt_id,m.goal_revision,m.source_ref,m.title];
}

function decisionUsesMission(result,mission){
 return result?.decision?.mission_revision===mission[2]&&
  result.decision.mission_receipt_id===mission[1];
}

export function bindExecutiveDeadlineDecision({ledger,readMission,review}={}){
 if(typeof ledger?.query!=='function'||typeof readMission!=='function'||typeof review!=='function')
  throw Error('CEO_DEADLINE_REVIEW_BINDINGS_REQUIRED');
 const query=async(q,args)=>(await ledger.query(q,args))?.rows?.[0]?.value??null;
 return async function exactExecutiveDeadlineDecision(event){
  if(event?.status!=='CEO_DEADLINE_REVIEW_EVIDENCE_READY'||event.read_only!==true||
     event.execution_authorized!==false||event.model_inquiry_authorized!==false||
     ![event.owner_id,event.shift_id,event.expectation_id].every(x=>UUID.test(x??''))||
     !SHA.test(event.observation_sha256??'')) return null;
  const scope=[event.owner_id,event.shift_id,event.expectation_id,event.observation_sha256];
  const mission=confirmedMission(await readMission(event.owner_id),event.owner_id);
  if(!mission)return null;
  const claim=await query('select reality_internal.claim_exact_ceo_deadline_review_v1($1,$2,$3,$4) as value',scope);
  if(claim?.status==='CEO_DECISION_ALREADY_RECORDED'&&claim.observation_sha256===scope[3]&&
     claim.model_inquiry_authorized===false&&claim.execution_authorized===false){
   // A receipt is historical, not permission to repeat stale advice.
   if(!decisionUsesMission(claim,mission))return null;
   const fresh=confirmedMission(await readMission(event.owner_id),event.owner_id);
   return JSON.stringify(fresh)===JSON.stringify(mission)?claim:null;
  }
  const basis=claim?.basis, evidence=basis?.evidence;
  if(claim?.status!=='EXACT_CEO_DEADLINE_REVIEW_CLAIMED'||claim.observation_sha256!==scope[3]||
     !UUID.test(claim.claim_id??'')||claim.model_inquiry_authorized!==true||claim.execution_authorized!==false||
     basis?.status!=='CEO_DEADLINE_REVIEW_EVIDENCE_READY'||basis.observation_sha256!==scope[3]||
     basis.owner_id!==scope[0]||basis.shift_id!==scope[1]||basis.expectation_id!==scope[2]||
     basis.read_only!==true||basis.execution_authorized!==false||basis.model_inquiry_authorized!==false||
     evidence?.checkpoint_kind!=='OWNER_CONFIRMED_BUSINESS_DEADLINE'||evidence.checkpoint_due!==true||
     evidence.non_occurrence_verified!==false||evidence.execution_authorized!==false||
     evidence.retry_authorized!==false||evidence.receipt_sha256!==scope[3]||
     !unresolvedStatus.has(evidence.status)||!unresolvedStatus.has(evidence.recorded_observation_status)||
     typeof evidence.due_at!=='string'||!Number.isFinite(Date.parse(evidence.due_at))||
     typeof evidence.checkpoint_observed_at!=='string'||
     !Number.isFinite(Date.parse(evidence.checkpoint_observed_at))||
     Date.parse(evidence.checkpoint_observed_at)<Date.parse(evidence.due_at)) return null;
  // The exact Ledger claim binds both the original observation and the
  // current independent reread. A verifier outage can clear without the
  // outcome becoming known. Do not overwrite the original observation,
  // infer a missed outcome, or forward internal receipts to the model.
  const decision=await review({objective:mission[4],
   past:{at_checkpoint:{observed_at:evidence.checkpoint_observed_at,
    observed_status:evidence.recorded_observation_status,non_occurrence_verified:false}},
   present:{choices:[{id:'w1',
   current_state:evidence.status,expected_business_completion_at:evidence.due_at,
   non_occurrence_verified:false,required_evidence_action:'CHECK_INDEPENDENT_OUTCOME_EVIDENCE'}]},
   future:{independent_outcome_required:true,projections_are_not_outcomes:true}});
  if(!['w1','defer'].includes(decision?.choice)||Object.keys(decision).sort().join()!=='choice,reason'||
     typeof decision.reason!=='string'||!decision.reason.trim()||decision.reason.trim().length>=280) return null;
  const fresh=confirmedMission(await readMission(event.owner_id),event.owner_id);
  if(JSON.stringify(fresh)!==JSON.stringify(mission)) return null;
  const persisted=await query('select reality_internal.record_exact_ceo_deadline_decision_v1($1,$2,$3,$4,$5,$6) as value',
   [...scope,claim.claim_id,JSON.stringify({disposition:decision.choice==='w1'?'REVIEW_EXPECTATION':'DEFER',reason:decision.reason.trim(),
    mission_revision:mission[2],mission_receipt_id:mission[1]})]);
  return decisionUsesMission(persisted,mission)&&persisted.observation_sha256===scope[3]&&persisted.execution_authorized===false&&
   persisted.model_inquiry_authorized===false&&['CEO_DECISION_RECORDED','CEO_DECISION_ALREADY_RECORDED'].includes(persisted.status)?
   persisted:null;
 };
}
