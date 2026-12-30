// Read-only bridge from published evidence already displayed by Reality's homepage
// to authenticated Chat. These are published source references, not verified
// customer outcomes or permissions for external execution.
export const REALITY_CHAT_RESEARCH_BRIDGE_VERSION='reality-chat-research-bridge-v1';

export const PUBLISHED_REPAIR_EVIDENCE=Object.freeze({
  kind:'PUBLISHED_EXTERNAL_RESEARCH_REFERENCE',
  title:'Analyzing and predicting effort associated with finding & fixing software faults',
  authors:'Hamill & Goseva-Popstojanova',
  journal_year:'Information and Software Technology (2017)',
  source_url:'https://ntrs.nasa.gov/api/citations/20160008693/downloads/20160008693.pdf',
  reference_location:'REALITY_HOMEPAGE_PUBLISHED_HUMAN_REPAIR_BENCHMARK',
  study_scope:'One NASA mission, historical software failures; university research hosted by NASA, not a NASA endorsement of Reality.',
  sample_scope:'1,257 reported failures analyzed; implementation-effort field recorded for 1,153 of them.',
  investigation_effort_median_hours:2,
  fix_implementation_effort_median_hours:3,
  combined_reference_hours:5,
  combined_reference_qualification:'Sum of two separately reported medians, not a measured median for total repairs.',
  confidence:'PUBLISHED_SOURCE_REFERENCE_NOT_INDEPENDENT_PROOF_OF_REALITY_SAVINGS',
  limitations:'These values do not establish time saved by Reality, human employee equivalents, or typical effort for every kind of software work.',
});
export const BLS_WAGE_SOURCE=Object.freeze({
  kind:'PUBLISHED_EXTERNAL_REFERENCE_LINK',
  title:'Bureau of Labor Statistics occupational employment and wages',
  source_url:'https://www.bls.gov/news.release/ocwage.t01.htm',
  reference_location:'REALITY_HOMEPAGE_PUBLISHED_HUMAN_REPAIR_BENCHMARK',
  limitations:'Wage rates are date and occupation specific. Verify the current value before using it; never imply measured customer savings.',
});

export function isPublicResearchRequest(message){
 const q=String(message||'').trim();
 if(!q||q.length>12000)return false;
 const research= /\b(search|searching|find|lookup|look up|research|browse|verify|check|cite|source|sources|retrieve|locate)\b/i.test(q);
 const publicScope=/\b(nasa|bls|bureau of labor statistics|public|web|online|internet|published|study|studies|scientific|government|labor statistics|labor data|wage statistics|industry research|market research|competitor research)\b/i.test(q);
 return Boolean((research&&publicScope)||/\b(search the (?:web|internet)|web search|browse online)\b/i.test(q));
}

export function publishedReferencesForChat(message){
 const q=String(message||'');
 if(!/\b(nasa|labor (?:statistics|statistic|research|effort|benchmark)|software (?:defect|fault|failure|repair)|human repair effort|bls|wages|economic value|roi|return on investment)\b/i.test(q))return [];
 return [PUBLISHED_REPAIR_EVIDENCE,BLS_WAGE_SOURCE];
}

// Eligibility for optional hosted search, not a decision that search is needed.
// Keep private follow-ups in the normal Universe lane. The model decides
// whether current public information is required once this option is exposed.
export function isStandalonePublicResearchCandidate(message){
 const q=String(message||'').trim();
 if(!q||q.length>1200||containsPrivateResearchCue(q))return false;
 return /\b(?:latest|current|recent|today|news|research|studies|published|statistics|market trends|industry|weather|population|public|regulation|law|science|technology)\b/i.test(q)&&
  /\b(?:what|why|how|which|when|where|compare|explain|tell|find|research|look up|search)\b/i.test(q);
}
// Conservative direct-input screening only; not a complete PII detector.
// Never use prior history, owner data or dynamic Universe handles to build
// a hosted search request. For a private/mixed request, retain local cognition.
export function containsPrivateResearchCue(message){
 const q=String(message||'');
 return /\b(?:my|our|ours|private|confidential|password|secret|api[ _-]?key|access[ _-]?token|credential|customer record|employee record|account number|internal repository|continuity ledger|work:[a-f0-9]+)\b/i.test(q)||
 /[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}|[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}|https?:\/\/[^\s]*(?:supabase\.co|github\.com\/maloney2323\/Reality)|\b(?:sk|sb_secret|ghp)_[A-Za-z0-9_-]{8,}/i.test(q);
}
