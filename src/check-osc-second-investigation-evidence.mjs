// Review of durable receipts from existing read-only verifier ports. This is
// not a scorer, benchmark, trigger, receipt issuer, or authorization surface.
const sha=/^sha256:[a-f0-9]{64}$/;
const uid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const safe=status=>Object.freeze({status,execution_authorized:false,installation_authorized:false});
const digest=x=>typeof x==='string'&&sha.test(x);
const id=x=>typeof x==='string'&&uid.test(x);
const same=(a,b,k)=>k.every(x=>a?.[x]===b?.[x]);
const time=x=>typeof x==='string'&&Number.isFinite(Date.parse(x));
const proof=(r,item)=>{
 const {intake,output}=r??{};
 return intake?.source==='OPERATIONAL_CONTINUITY_READBACK'&&output?.source==='MODEL_INVESTIGATION'&&
  intake.schema==='reality-signal-integrity-receipt-v1'&&output.schema===intake.schema&&
  typeof intake.packet_id==='string'&&intake.parent_packet_id===null&&output.parent_packet_id===intake.packet_id&&
  intake.raw_content_digest===item.input&&output.raw_content_digest===item.output&&
  intake.semantic_accuracy_verified===false&&output.semantic_accuracy_verified===false&&
  intake.execution_authorized===false&&output.execution_authorized===false;
};
export function makeOscSecondInvestigationCheck({readExactEvidence,readIndependentDecisionComparison}={}){
 if(typeof readExactEvidence!=='function'||typeof readIndependentDecisionComparison!=='function')
  throw Error('OSC_INDEPENDENT_ACCEPTANCE_READ_PORTS_REQUIRED');
 return async locator=>{
  if(!digest(locator?.artifact)||!id(locator?.owner)||!id(locator?.worldline))return safe('OSC_EXACT_ACCEPTANCE_LOCATOR_REQUIRED');
  const key=Object.freeze({artifact:locator.artifact,owner:locator.owner,worldline:locator.worldline});
  const e=await readExactEvidence(key);
  if(e?.mode!=='LIVE_PROTECTED_ISOLATE'||!same(e,key,['artifact','owner','worldline']))
   return safe('OSC_LIVE_HOSTED_EVIDENCE_UNAVAILABLE');
  const {first,second,lesson,control}=e;
  const legitimate=x=>same(x,key,['artifact','owner','worldline'])&&id(x?.wake)&&id(x?.workerIdentity)&&
   x.completed===true&&x.independentlyObserved===true&&x.liveProvider===true&&
   x.current===true&&x.revoked===false&&x.execution_authorized===false&&time(x.observedAt)&&
   [x.input,x.output,x.decisionReceipt,x.outcomeReceipt].every(digest)&&proof(x.cleaners,x);
  if(!legitimate(first)||!legitimate(second)||first.wake===second.wake||first.decisionReceipt===second.decisionReceipt||
     Date.parse(second.observedAt)<=Date.parse(first.observedAt))
   return safe('OSC_TWO_COMPLETED_GOVERNED_INVESTIGATIONS_UNPROVEN');
  const wake=second.governedWake;
  if(wake?.origin!=='GOVERNED_AUTO_TRIGGER'||wake.wake!==second.wake||wake.parentWake!==first.wake||
     wake.selectionReceipt!==second.selectionReceipt||![wake.receipt,wake.selectionReceipt].every(digest)||
     wake.ownerPrompted!==false||wake.dotPrompted!==false||wake.assignedObjective!==false||
     wake.independentlyObserved!==true||second.meaningfulReasonSupported!==true)
   return safe('OSC_SELF_SELECTED_NEXT_INVESTIGATION_UNPROVEN');
  if(!same(lesson,key,['artifact','owner','worldline'])||lesson?.current!==true||lesson.revoked!==false||
     lesson.durable!==true||lesson.separatelyAuthenticated!==true||!id(lesson.verifierIdentity)||
     lesson.verifierIdentity===first.workerIdentity||lesson.verifierIdentity===second.workerIdentity||
     !digest(lesson.receipt)||lesson.sourceDecision!==first.decisionReceipt||lesson.sourceOutcome!==first.outcomeReceipt||
     !time(lesson.knownAt)||Date.parse(lesson.knownAt)>Date.parse(second.observedAt)||
     !second.appliedLearningReceipts?.includes?.(lesson.receipt))
   return safe('OSC_VERIFIED_LESSON_NOT_APPLIED');
  if(!same(control,second,['artifact','owner','worldline','evidenceSnapshot','model','budgetReceipt','authorityReceipt','measurementContract'])||
     ![second.evidenceSnapshot,second.budgetReceipt,second.authorityReceipt,second.measurementContract].every(digest)||
     !digest(control?.decisionReceipt)||control.decisionReceipt===second.decisionReceipt||
     !digest(second.choiceDigest)||!digest(control.choiceDigest)||second.choiceDigest===control.choiceDigest||
     control.lessonWithheld!==true||control.onlyLessonVaried!==true||control.completed!==true||
     control.liveProvider!==true||control.execution_authorized!==false)
   return safe('OSC_MATCHED_CONTROL_OR_CHANGED_CHOICE_UNPROVEN');
  const refs=Object.freeze({...key,withLesson:second.decisionReceipt,withoutLesson:control.decisionReceipt,
   withLessonChoice:second.choiceDigest,withoutLessonChoice:control.choiceDigest,
   lesson:lesson.receipt,measurementContract:second.measurementContract});
  const measurement=await readIndependentDecisionComparison(refs);
  if(!same(measurement,refs,Object.keys(refs))||!id(measurement.verifierIdentity)||
     [first.workerIdentity,second.workerIdentity,control.workerIdentity].includes(measurement.verifierIdentity)||
     measurement.outcome!=='WITH_LESSON_BETTER_SUPPORTED'||measurement.effectNotJustRetrieval!==true||
     measurement.precommittedContract!==true||measurement.current!==true||!digest(measurement.receipt))
   return safe('OSC_IMPROVED_DECISION_UNPROVEN');
  return safe('OSC_SECOND_INVESTIGATION_IMPROVEMENT_EVIDENCE_ADMITTED');
 };
}
