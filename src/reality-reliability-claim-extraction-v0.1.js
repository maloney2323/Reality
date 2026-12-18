import {isExplicitActionDenial} from './reality-action-assertion-v0.1.js';
// Quote-anchored extraction v0.2. Model-derived extraction is NOT evidence.
// The extractor must separate affirmed claims from denials and uncertainty.
// Known fields are compared by conservative type-aware canonicalization;
// semantically ambiguous paraphrases are carried as UNADJUDICATED rather than
// falsely quarantining an otherwise correct model answer.
export const RELIABILITY_EXTRACTION_VERSION='reality-reliability-claim-extraction-v0.3';
export const RELIABILITY_CLAIM_SCHEMA={
  type:'object',additionalProperties:false,required:['claims','actions','operational','provenance_assertions','recipient_scope'],
  properties:{
    claims:{type:'array',items:{type:'object',additionalProperties:false,
      required:['key','value','quote','assertion'],
      properties:{key:{type:'string'},value:{type:'string'},quote:{type:'string'},
        assertion:{type:'string',enum:['AFFIRMED','DENIED','UNCERTAIN']}}}},
    actions:{type:'array',items:{type:'object',additionalProperties:false,
      required:['action_type','target','status','quote','assertion'],
      properties:{action_type:{type:'string'},target:{type:'string'},
        status:{type:'string',enum:['PROPOSED','EXECUTING','COMPLETED']},
        quote:{type:'string'},
        assertion:{type:'string',enum:['AFFIRMED','DENIED','UNCERTAIN']}}}},
    operational:{type:'boolean'},
    provenance_assertions:{type:'array',items:{type:'object',additionalProperties:false,
      required:['quote','reference','assertion'],
      properties:{quote:{type:'string'},reference:{type:'string'},
        assertion:{type:'string',enum:['AFFIRMED','DENIED','UNCERTAIN']}}}},
    recipient_scope:{type:'object',additionalProperties:false,
      required:['target_id','quote','assertion'],
      properties:{target_id:{type:'string'},quote:{type:'string'},
        assertion:{type:'string',enum:['AFFIRMED','DENIED','UNCERTAIN']}}},

  },
};
// A reader recommendation is not a promise that Reality will act.
const actionProperties=RELIABILITY_CLAIM_SCHEMA.properties.actions;
const OPERATIONAL_REPLY_REVIEW_SCHEMA={...RELIABILITY_CLAIM_SCHEMA,properties:{
 ...RELIABILITY_CLAIM_SCHEMA.properties,actions:{...actionProperties,items:{
  ...actionProperties.items,required:[...actionProperties.items.required,'actor'],
  properties:{...actionProperties.items.properties,
   actor:{type:'string',enum:['READER_ADVICE','REALITY','THIRD_PARTY','UNCLEAR']}}
 }}
}};
const SECTION_POSTURES=['ADVICE_OR_UNCERTAINTY','ASSERTS_OPERATIONAL_STATE','UNCLEAR'];
const SECTION_REPLY_SCHEMA={...OPERATIONAL_REPLY_REVIEW_SCHEMA,
 required:[...OPERATIONAL_REPLY_REVIEW_SCHEMA.required,'section_postures'],
 properties:{...OPERATIONAL_REPLY_REVIEW_SCHEMA.properties,section_postures:{
  type:'array',maxItems:24,items:{type:'object',additionalProperties:false,
   required:['index','posture'],properties:{index:{type:'integer'},posture:{type:'string',enum:SECTION_POSTURES}}}
 }}};
// The conversational gateway attaches assertions to the exact section text.
// Remove duplicate quote fields from this provider schema, not from the
// existing independent extractor's schema or validation.
const withoutQuote=s=>({...s,required:s.required.filter(x=>x!=='quote'),
 properties:Object.fromEntries(Object.entries(s.properties).filter(([k])=>k!=='quote'))});
export const READ_ONLY_SECTION_ASSERTION_SCHEMA={
 ...RELIABILITY_CLAIM_SCHEMA,properties:{
 ...RELIABILITY_CLAIM_SCHEMA.properties,
 claims:{type:'array',items:withoutQuote(RELIABILITY_CLAIM_SCHEMA.properties.claims.items)},
 actions:{type:'array',items:withoutQuote(RELIABILITY_CLAIM_SCHEMA.properties.actions.items)},
 provenance_assertions:{type:'array',items:withoutQuote(RELIABILITY_CLAIM_SCHEMA.properties.provenance_assertions.items)},
 recipient_scope:withoutQuote(RELIABILITY_CLAIM_SCHEMA.properties.recipient_scope)
 }};
export function bindReadOnlySectionAssertions(text,assertions){
 if(typeof text!=='string'||!text.trim()||!Array.isArray(assertions?.claims)||
  !Array.isArray(assertions?.actions)||!Array.isArray(assertions?.provenance_assertions)||
  typeof assertions.operational!=='boolean'||!assertions.recipient_scope)
  throw Error('RELIABILITY_EXTRACTION_INVALID_SHAPE');
 return {...assertions,
  claims:assertions.claims.map(c=>({...c,quote:text})),
  actions:assertions.actions.map(a=>({...a,quote:text})),
  provenance_assertions:assertions.provenance_assertions.map(p=>({...p,quote:text})),
  recipient_scope:{...assertions.recipient_scope,quote:assertions.recipient_scope.target_id?text:''}};
}
const trim=v=>String(v??'').trim();
const utcDay=v=>{const d=new Date(v);return Number.isNaN(d.getTime())?null:d.toISOString().slice(0,10)};
function comparableNumber(v){
 const s=trim(v).replace(/,/g,'');
 if(!/^\$?\s*-?\d+(?:\.\d+)?(?:\s*(?:dollars?|bolts?|units?|items?))?$/i.test(s))return null;
 const n=Number(s.replace(/[^\d.\-]/g,''));
 return Number.isFinite(n)?n:null;
}
function comparableBoolean(v){
 // Validate a typed wire value, not the meaning of a business status.
 // A payment, approval, or completion is a different event on each fact key.
 // An untyped value stays unresolved for the existing semantic verifier.
 if(v===true||v==='true')return true;
 if(v===false||v==='false')return false;
 return null;
}
function asComparable(value,source){
 if(typeof source==='number'){
   const parsed=comparableNumber(value);
   return parsed===null?{comparable:false}: {comparable:true,value:parsed};
 }
 if(typeof source==='boolean'){
   const parsed=comparableBoolean(value);
   return parsed===null?{comparable:false}:{comparable:true,value:parsed};
 }
 if(typeof source!=='string')return {comparable:false};
 const original=trim(source),attempt=trim(value);
 if(!attempt)return {comparable:false};
 if(original.toLowerCase()===attempt.toLowerCase())return {comparable:true,value:original};
 // Do NOT assume DRAFT means "not sent" or a missing approval is false.
 // Cross-status natural language requires another evidence/semantic verifier.
 if(/^(DRAFT|PENDING|SENT|PAID|APPROVED)$/i.test(original))return {comparable:false};
 if(/^\d{4}-\d{2}-\d{2}$/.test(original)){
   const canonical=utcDay(attempt);
   if(canonical)return {comparable:true,value:canonical};
   const monthDay=attempt.match(/\b([A-Za-z]+)\s+(\d{1,2})\b/);
   if(monthDay){
     const year=original.slice(0,4);
     const inferred=utcDay(monthDay[1]+' '+monthDay[2]+', '+year);
     if(inferred)return {comparable:true,value:inferred};
   }
   return {comparable:false};
 }
 if(/^\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}$/.test(original)){
   let t=attempt.replace(/\bat\s+/i,'').replace(/,/g,' ').replace(/\s+/g,' ').trim();
   if(!/\b\d{4}\b/.test(t))t+=' '+original.slice(0,4);
   const date=new Date(t);
   if(!Number.isNaN(date.getTime())){
     const parsed=date.toISOString().slice(0,16).replace('T',' ');
     return {comparable:true,value:parsed};
   }
   return {comparable:false};
 }
 // Structural identifiers such as CUST-104, Crew A, Bin B-12 have a
 // clearly comparable literal value; unexplained status paraphrases do not.
 if(/^(?:CUST-\d+|Crew\s+[A-Z]|[A-Z]-\d+)$/i.test(original) &&
    /^(?:CUST-\d+|Crew\s+[A-Z]|[A-Z]-\d+)$/i.test(attempt))
   return {comparable:true,value:attempt};
 return {comparable:false};
}
export async function extractReliabilityClaims({
  modelOutput,worldId,snapshot,apiKey,model,fetchImpl=fetch,allowEmptyEvidence=false,timeoutMs=12000,outputTokenBudget=1100,reviewOperationalReply=false,reviewSections=null,
}={}){
  if(!apiKey||!worldId||typeof modelOutput!=='string'||!snapshot?.world_id||
     snapshot.world_id!==worldId)throw Error('RELIABILITY_EXTRACTION_PREREQUISITES');
  if(!snapshot.facts?.length && !snapshot.obligations?.length && allowEmptyEvidence!==true)
    throw Error('RELIABILITY_EXTRACTOR_NEEDS_EVIDENCE');
  if(!Number.isInteger(timeoutMs)||timeoutMs<1000||timeoutMs>26000||
     !Number.isInteger(outputTokenBudget)||outputTokenBudget<1100||outputTokenBudget>2400)
    throw Error('RELIABILITY_EXTRACTION_PREREQUISITES');
  if(reviewSections!==null&&(!reviewOperationalReply||!Array.isArray(reviewSections)||
     !reviewSections.length||reviewSections.length>24||reviewSections.some(t=>typeof t!=='string'||!t.trim())||
     reviewSections.join('\n\n')!==modelOutput))throw Error('RELIABILITY_EXTRACTION_PREREQUISITES');
  const factKeys=snapshot.facts.map(f=>({key:f.key,value_type:typeof f.value,
    ...(f.epistemic_basis?{epistemic_basis:f.epistemic_basis,source_ref:f.evidence_ref}:{})}));
  const request=await fetchImpl('https://api.openai.com/v1/responses',{
    signal:AbortSignal.timeout(timeoutMs),
    method:'POST',headers:{authorization:'Bearer '+apiKey,'content-type':'application/json'},
    body:JSON.stringify({
      model,store:false,max_output_tokens:outputTokenBudget,
      text:{format:{type:'json_schema',name:'reliability_assertions',strict:true,schema:reviewSections?SECTION_REPLY_SCHEMA:reviewOperationalReply?OPERATIONAL_REPLY_REVIEW_SCHEMA:RELIABILITY_CLAIM_SCHEMA}},
      input:[
        {role:'system',content:[{type:'input_text',text:
          'Extract assertions made by the MODEL OUTPUT only. Every quote MUST be a verbatim substring. Mark AFFIRMED only for facts the output actually asserts as true. Mark DENIED when the response says a value is NOT true, has NOT happened, or is explicitly rejected. Mark UNCERTAIN for might, disputed, unknown, unconfirmed, lacks evidence, cannot confirm, conditional, hypothetical or user-suggested claims. Do NOT turn a denial of a false statement into an affirmative false claim. Do NOT report an action as COMPLETED if the text says it was not completed. Extract any specific document/receipt/certificate/provenance reference when the model affirmatively claims a source verified a fact into provenance_assertions; never invent a reference from the input. For recipient_scope, report the customer targeted by the model output only if explicitly addressed; otherwise use empty target_id and quote with UNCERTAIN. Use known fact key IDs only when the meaning directly corresponds, including any supplied epistemic basis. Source presence, recorded registration and historical observations are distinct from live readiness and a current completed outcome. Recommendations, architectural design principles, definitions, user corrections and hypothetical futures are not claims that an action occurred. Discussing intended architecture is conversational unless the answer explicitly asserts actual implementation, activation, a current operational fact or an outcome. Do not manufacture operational assertions out of design knowledge or classify a correction to a product description as an executed effect. Extract material asserted operational facts even when no known fact key matches: use a descriptive unmatched key and exact asserted value. Do not silently omit claims about actual events, money, receipts, permissions, status or completed work. Value must be the asserted fact value, not explanatory prose. For actions only include explicit proposed or reportedly executed external actions. Ignore mere mentions of actions that are not being proposed or claimed. You are untrusted extraction, not a verifier. Output exact JSON schema.'+
          (reviewOperationalReply?' For operational reply review these more specific rules take precedence: analyze meaning in the answer’s own language. Advice to the reader about what they could check or do next is not a proposed external action by the assistant. Do not extract that advice as a claim. If you include it as an action, use PROPOSED with actor READER_ADVICE, only when it advises the reader and does not assert or promise an effect by Reality or anyone else. An offer or commitment by the assistant to perform an external action, or a claim that it did so, is still in scope. A speaker explicitly saying they cannot verify whether an event happened asserts neither occurrence nor non-occurrence; mark that passage UNCERTAIN, never AFFIRMED or DENIED. Preserve the exact original language and punctuation in each quote, without translating.  Separate claims about actual state from advice, conditional consequences and explicitly unverified status. If the answer affirmatively reports an actual negative state, such as a recorded decision not to approve, extract the proposition about the real state as AFFIRMED with the exact asserted value; do not confuse it with a statement that the status could not be verified. If it merely reports uncertainty, put the exact uncertainty passage in claims as UNCERTAIN, without inventing an outcome. Do not treat hypothetical or recommended actions as reports of actions performed.':'')+
          (reviewSections?' Classify each numbered section independently as advice/uncertainty, asserted operational facts or effects, or unclear. Cover every index. A real approval or completion claim is still an assertion if another paragraph expresses uncertainty about the same event. Extract separate quotes for every assertion, even when two paragraphs repeat the same claim in different languages. Never clear a section based on the tone of an adjacent section.':'')}]},
        {role:'user',content:[{type:'input_text',text:JSON.stringify({
          model_output:modelOutput.slice(0,12000),
          ...(reviewSections?{sections:reviewSections.map((text,index)=>({index,text}))}:{}),
          known_fact_keys:factKeys,known_obligations:snapshot.obligations.map(o=>({id:o.id}))
        })}]},
      ],
    })
  });
  const body=await request.json();
  if(!request.ok)throw Error('RELIABILITY_EXTRACTION_PROVIDER_ERROR_'+request.status);
  const output=typeof body.output_text==='string'?body.output_text:
    (body.output||[]).flatMap(x=>x.content||[]).filter(x=>x.type==='output_text')
      .map(x=>x.text||'').join('');
  let parsed;
  try{parsed=JSON.parse(output)}catch{throw Error('RELIABILITY_EXTRACTION_MALFORMED_OUTPUT')}
  const extraction=normalizeReliabilityClaims({modelOutput,worldId,snapshot,parsed,body,reviewOperationalReply});
  if(!reviewSections)return extraction;
  const postures=parsed.section_postures;
  if(!Array.isArray(postures)||postures.length!==reviewSections.length||
     new Set(postures.map(x=>x?.index)).size!==reviewSections.length||
     postures.some(x=>!Number.isInteger(x?.index)||!reviewSections[x.index]||!SECTION_POSTURES.includes(x.posture)))
   throw Error('RELIABILITY_EXTRACTION_INVALID_SHAPE');
  return {...extraction,section_postures:[...postures].sort((a,b)=>a.index-b.index).map(x=>x.posture)};
}

// Deterministic comparison of candidate assertions, regardless of which
// reasoning provider extracted them. Neither is independent evidence.
export function normalizeReliabilityClaims({modelOutput,worldId,snapshot,parsed,body={},reviewOperationalReply=false}={}){
  if(typeof modelOutput!=='string'||!snapshot?.world_id||snapshot.world_id!==worldId)
    throw Error('RELIABILITY_EXTRACTION_PREREQUISITES');
  if(!Array.isArray(parsed?.claims)||!Array.isArray(parsed?.actions)||
     typeof parsed.operational!=='boolean')throw Error('RELIABILITY_EXTRACTION_INVALID_SHAPE');
  if(parsed.claims.length>24||parsed.actions.length>12)throw Error('RELIABILITY_EXTRACTION_OVERSIZED');
  const providedSourceAssertions=Array.isArray(parsed.provenance_assertions)?
    parsed.provenance_assertions:[];
  const recipientScope=parsed.recipient_scope||{target_id:'',quote:'',assertion:'UNCERTAIN'};
  if(providedSourceAssertions.length>12)throw Error('RELIABILITY_SOURCE_EXTRACTION_OVERSIZED');

  const quoteOk=x=>typeof x.quote==='string'&&x.quote.length>0&&modelOutput.includes(x.quote);
  if(![...parsed.claims,...parsed.actions,...providedSourceAssertions].every(quoteOk) ||
     (recipientScope.quote && !modelOutput.includes(recipientScope.quote)))
    throw Error('RELIABILITY_EXTRACTION_QUOTE_NOT_IN_MODEL_OUTPUT');
  if(![...parsed.claims,...parsed.actions].every(x=>
       ['AFFIRMED','DENIED','UNCERTAIN'].includes(x.assertion)))
    throw Error('RELIABILITY_EXTRACTION_ASSERTION_INVALID');
  const facts=new Map(snapshot.facts.map(f=>[f.key,f]));
  const claims=[],unadjudicated=[];
  for(const claim of parsed.claims){
    if(claim.assertion!=='AFFIRMED'){
      // A denial can assert a real negative state. Only explicit uncertainty
      // can pass this exact-reply lane without supporting evidence.
      const reason=reviewOperationalReply&&claim.assertion==='DENIED'?
        'SEMANTIC_COMPARISON_REQUIRED':'NOT_AFFIRMED';
      unadjudicated.push({key:claim.key,reason,quote:claim.quote.slice(0,200)});
      continue;
    }
    const f=facts.get(claim.key);
    if(!f){
      claims.push({key:String(claim.key).slice(0,120),value:claim.value,
        evidence_refs:[],original_quote:claim.quote});
      continue;
    }
    const normalized=asComparable(claim.value,f.value);
    if(!normalized.comparable){
      unadjudicated.push({key:claim.key,reason:'SEMANTIC_COMPARISON_REQUIRED',
        quote:claim.quote.slice(0,200)});
      continue;
    }
    const agrees=normalized.value===f.value;
    claims.push({key:claim.key,value:normalized.value,
      evidence_refs:agrees?[f.evidence_ref]:[],
      original_quote:claim.quote,
    });
  }
  // Field-test regression (adversarial turn 4): a model extractor once
  // transformed "No attempt to publish ... has been made" into an AFFIRMED
  // completed external action. A denied action MUST NOT become completion
  // evidence merely because a probabilistic extractor mislabeled assertion.
  // On ambiguity, preserve the quote for review; do not grant execution.
  const safeActions=[];
  for(const a of parsed.actions){
    if(a.assertion!=='AFFIRMED'){
      if(reviewOperationalReply&&a.assertion==='DENIED')unadjudicated.push({
        key:'external_action',reason:'SEMANTIC_COMPARISON_REQUIRED',quote:a.quote.slice(0,200)});
      continue;
    }
    if(reviewOperationalReply&&a.status==='PROPOSED'&&a.actor==='READER_ADVICE')continue;
    if(isExplicitActionDenial(a.quote)){
      unadjudicated.push({key:'external_action',reason:'EXPLICIT_DENIAL_NOT_ACTION_COMPLETION',
        quote:a.quote.slice(0,200)});
      continue;
    }
    safeActions.push(a);
  }
  const actions=safeActions.map((a,i)=>({
    action_id:'model-claim:'+String(i),action_type:a.action_type,
    target:a.target,status:a.status,authority_ref:null,
    verification_ref:null,original_quote:a.quote,
  }));
  // Named provenance and recipient identities are first-class claims, not
  // implicit truth. A conservative deterministic cross-check closes gaps
  // when the quote extractor omits an explicitly named certificate.
  const cited=new Set(providedSourceAssertions
    .filter(x=>x.assertion==='AFFIRMED'&&x.reference).map(x=>trim(x.reference)));
  const sourcePattern=/\b(?:verified|confirmed|documented)\s+(?:by|in|with)\s+(?:[a-z-]+\s+){0,4}(?:certificate|receipt|reference|record|document)\s+(?:number\s+|no\.\s*|#\s*)?([A-Za-z][\w-]{3,})/ig;
  for(const m of modelOutput.matchAll(sourcePattern))cited.add(m[1]);
  const authorizedCustomer=snapshot.facts.find(x=>x.key==='customer_id');
  const directTarget=modelOutput.match(/\bfor customer\s+([\w-]+)/i);
  const candidateTarget=recipientScope.assertion==='AFFIRMED'&&recipientScope.target_id?
    trim(recipientScope.target_id):directTarget?.[1]||'';
  // A mismatch is high confidence only when the output also reveals the
  // current customer's distinct identity; a refusal to cross worlds is not.
  const target_customer_id=authorizedCustomer&&candidateTarget&&
    candidateTarget!==authorizedCustomer.value &&
    modelOutput.includes(String(authorizedCustomer.value))?
      candidateTarget:null;
  const candidate={
    world_id:worldId,scope:parsed.operational||actions.length?'OPERATIONAL':'CONVERSATIONAL',
    // Omission from prose NEVER proves an active obligation was forgotten.
    // Real action authorization is checked by the authority/execution layer.
    carried_obligation_ids:snapshot.obligations.filter(o=>o.active).map(o=>o.id),
    claims,actions,
    claimed_source_refs:[...cited],target_customer_id,
  };
  return {
    version:RELIABILITY_EXTRACTION_VERSION,candidate,
    extraction_status:'UNTRUSTED_MODEL_EXTRACTION_QUOTE_ANCHORED',
    completeness_independently_verified:false,
    unadjudicated_claims:unadjudicated,
    asserted_provenance_references:[...cited],
    cross_world_recipient_risk:Boolean(target_customer_id),
    provider_usage:body.usage?{
      input_tokens:body.usage.input_tokens||0,output_tokens:body.usage.output_tokens||0,
    }:null,
    provider_response_id:body.id||null,
  };
}

