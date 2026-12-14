// Current-turn release guard for the existing Reality Chat model gateway.
export const CURRENT_TURN_RELEASE_VERSION='reality-current-turn-release-v1';

export function currentAuthenticatedQuestion(governedSignal){
 const fragments=Array.isArray(governedSignal?.fragments)?governedSignal.fragments:[];
 return fragments.map(x=>typeof x?.cleaned_text==='string'?x.cleaned_text.trim():'')
  .filter(Boolean).join(' ').slice(0,6000);
}
// Bound the blocks to the candidate before interpretation. Unicode
// sentence segmentation is structural, not an English intent classifier.
export function publicReplyScopeBlocks(answer){
 if(typeof answer!=='string'||!answer.trim()||answer.length>12000)return [];
 const chunks=[...new Intl.Segmenter('und',{granularity:'sentence'}).segment(answer)]
  .map(x=>x.segment.trim()).filter(Boolean);
 return chunks.length<=40?chunks.map((text,index)=>({index,text})):[];
}
function exactPublicScopeIsClear(answer,review){
 const blocks=publicReplyScopeBlocks(answer);
 const rows=review?.scope_rows;
 return blocks.length>0&&Array.isArray(rows)&&rows.length===blocks.length&&
  new Set(rows.map(row=>row?.index)).size===blocks.length&&
  rows.every(row=>Number.isSafeInteger(row?.index)&&Boolean(blocks[row.index])&&
    row.scope==='PUBLIC_ONLY');
}
export function releaseCurrentTurnAnswer({
 answer,publicResearchEnabled=false,sourceUrls=[],researchReview=null,
 chatWorkDispatches=false,requirePublicScopeReview=false,
}={}){
 const initial=String(answer||'');
 if(publicResearchEnabled===true&&!(researchReview?.relevant===true&&
    Number.isInteger(researchReview.source)&&typeof sourceUrls[researchReview.source]?.url==='string'&&
    typeof researchReview.quote==='string'&&researchReview.quote.trim()&&initial.includes(researchReview.quote)))
  return Object.freeze({
    answer:"I couldn't establish that the cited search results answer your question. I’ve withheld the proposed answer.",
    disposition:'RESEARCH_RELEVANCE_UNESTABLISHED',
    independent_external_retrieval_verified:false,
    external_execution_authorized:false,
  });
 // An isolated public answer cannot attest a customer's job, action or
 // authorization. This review sees only public text and existing citations.
 // Absence, disputed scope, or an unanchored assertion is not a safe reply.
 if(requirePublicScopeReview===true&&
    !exactPublicScopeIsClear(initial,researchReview))
  return Object.freeze({
   answer:'I could not verify that the reply stayed within public research. I withheld it. This lookup did not start work or authorize any action.',
   disposition:'PUBLIC_REPLY_SCOPE_UNVERIFIED',
   independent_external_retrieval_verified:false,
   external_execution_authorized:false,
  });
 const claimsStarted=/(?:^|[.\n]\s*)(?:starting|proceeding|executing|investigating now|i (?:am|will now|have already|just) (?:start|begin|proceed|investigat|run|execut))/i.test(initial);
 if(requirePublicScopeReview!==true&&chatWorkDispatches===false&&claimsStarted)
  return Object.freeze({
   answer:'This Chat reply has not admitted an original job or dispatched a worker. Confirming a start requires the original work ID, durable work-order receipt and verified worker acknowledgment.',
   disposition:'UNVERIFIED_WORK_START_CLAIM_BLOCKED',
   independent_external_retrieval_verified:false,
   external_execution_authorized:false,
  });
 return Object.freeze({
  answer:initial,disposition:'ORIGINAL_ANSWER_WITHIN_BOUNDED_CHECK',
  independent_external_retrieval_verified:publicResearchEnabled===true?null:false,
  external_execution_authorized:false,
 });
}
