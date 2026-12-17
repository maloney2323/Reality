import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';
const page=readFileSync(new URL('../index.html',import.meta.url),'utf8');
const server=readFileSync(new URL('../api/reality/personal-market-research.js',import.meta.url),'utf8');
const migration=readFileSync(new URL('../supabase/migrations/20261103_owner_market_research_latest_readback_v1.sql',import.meta.url),'utf8');
function fixture(){
 const a=page.indexOf('let wcMarketResearchSerial=0;');
 const b=page.indexOf('async function wcDiscoverCatalog()',a);
 assert.ok(a>=0&&b>a,'Research handlers not found');
 return page.slice(a,b);
}
function preview({status='GOVERNED_MARKET_RESEARCH_RECORDED',findings}={}){
 const nodes={wcResearchMarket:{disabled:false},
  wcMarketResearchStatus:{textContent:''},
  wcMarketResearchFindings:{children:[],replaceChildren(...xs){this.children=xs}},
  privateReady:{style:{display:'block'}}};
 let renderCount=0,requests=[];
 const result={ok:true,status,verified_readback:true,review_only:true,
  installation_authorized:false,job_started:false,production_changed:false,
  researched_source_count:51,pinned_commit_sha:'a'.repeat(40),
  receipt_id:'11111111-1111-4111-8111-111111111111',
  findings:findings??Array.from({length:4},(_,i)=>({
   status:'RESEARCH_HYPOTHESIS_NEEDS_INDEPENDENT_TEST',
   title:'Opportunity '+(i+1),
   market_claim:'Documented vendor announcement '+(i+1),
   reality_comparison:'Partial code comparison',
   proposed_improvement:'Propose verification',
   falsification_test:'Independently test exact missing capability',
   evidence_urls:['https://docs.example.org/release-'+i]
  }))};
 const context={
  URL,console,
  document:{
   createElement(tag){return {tag,children:[],className:'',
    textContent:'',href:'',target:'',rel:'',
    append(...items){this.children.push(...items)}}},
   createTextNode(text){return {textContent:String(text)}}
  },
  $(id){return nodes[id]},
  fetch:async(path,options)=>{requests.push({path,options});
   return {ok:true,json:async()=>result}},
  wcRender:()=>{renderCount++},
  // The full customer page defines these before the research adapter.
  // Isolated adapter tests stub the independent customer-facing projection.
  realitySimpleSetStatus:()=>{},realitySimpleNoResearch:()=>{},
  realitySimpleRender:()=>{},
  wcLoadGapFeed:()=>{}
 };
 vm.createContext(context);
 vm.runInContext('let wcMarketReviewFindings=[];'+fixture(),context);
 return {context,nodes,requests,get renderCount(){return renderCount}};
}
test('entire inline browser script parses (research restoration cannot break sign-in UI)',()=>{
 const scripts=[...page.matchAll(/<script>([\s\S]*?)<\/script>/g)];
 assert.equal(scripts.length,1);
 assert.doesNotThrow(()=>new vm.Script(scripts[0][1],{filename:'index.html'}));
});
test('signed-in session restores 4 persisted hypotheses over GET without starting research',async()=>{
 const x=preview();
 await vm.runInContext('wcInvestigateMarket({restore:true})',x.context);
 assert.equal(x.requests.length,1);
 assert.equal(x.requests[0].options.method,'GET');
 assert.equal(x.requests[0].options.credentials,'same-origin');
 assert.equal(x.nodes.wcMarketResearchFindings.children.length,4);
 assert.match(x.nodes.wcMarketResearchStatus.textContent,/Saved research restored/);
 assert.match(x.nodes.wcMarketResearchStatus.textContent,/NOT verified gaps or approved upgrades/);
 assert.equal(vm.runInContext('wcMarketReviewFindings.length',x.context),4);
 assert.equal(x.nodes.wcResearchMarket.disabled,false);
 assert.equal(x.renderCount,1);
});
test('no prior research reports no results and does not manufacture opportunities',async()=>{
 const x=preview({status:'NO_RESEARCH_RECEIPT',findings:[]});
 await vm.runInContext('wcInvestigateMarket({restore:true})',x.context);
 assert.equal(x.requests.length,1);
 assert.equal(x.requests[0].options.method,'GET');
 assert.equal(vm.runInContext('wcMarketReviewFindings.length',x.context),0);
 assert.match(x.nodes.wcMarketResearchStatus.textContent,/No saved market investigation/);
});
test('research and executable work remain separate categories',()=>{
 assert.match(page,/wcMarketReviewFindings=\[\]/);
 assert.match(page,/id==='research'\?wcMarketReviewFindings\.filter/);
 assert.match(page,/Automatically inspected upgrade opportunities/);
 assert.match(page,/wcCurrent==='research'&&wcMarketReviewFindings\.length/);
 assert.match(page,/wcInvestigateMarket\(\{restore:true\}\)/);
 assert.match(page,/No executable jobs|Not executable/);
});
test('owner-only GET uses exact owner ID, strict isolated DB, and no action authority',()=>{
 assert.match(server,/req\.method==='GET'/);
 assert.match(server,/authenticatedChatSession\(req,res\)/);
 assert.match(server,/db\.url!==session\.config\.url/);
 assert.match(server,/p_owner_id:session\.user_id/);
 assert.match(server,/reality_read_latest_owner_market_research_v1/);
 assert.match(server,/data\.installation_authorized!==false/);
 assert.match(migration,/current_user<>'service_role'/);
 assert.match(migration,/where owner_id=p_owner_id/);
 assert.match(migration,/security invoker/);
 assert.match(migration,/revoke all on function public\.reality_read_latest_owner_market_research_v1/);
});



test('saved source research shows Morgan review ownership only with independently matched receipt, not executable work',async()=>{
 const reportId='11111111-1111-4111-8111-111111111111';
 const fingerprint='a'.repeat(64);
 const item={status:'RESEARCH_HYPOTHESIS_NEEDS_INDEPENDENT_TEST',
  fingerprint,title:'Research exact connector approval controls',
  evidence_urls:['https://docs.example.org/approvals'],
  market_claim:'Vendor documentation',reality_comparison:'Existing controls not conclusively assessed',
  proposed_improvement:'Compare current source with independent tests',
  falsification_test:'Revoke access and verify that unapproved effects are prevented.',
  employee_investigation:{
   employee:'Morgan',status:'SOURCE_FRESHNESS_AND_GAP_REVALIDATION_PENDING',
   assignment_id:'research-review:'+reportId+':'+fingerprint,
   assessment_receipt_sha256:'b'.repeat(64),
   next_proof:'Revoke access and verify that unapproved effects are prevented.',
   research_only:true,qualified_original_job:false,execution_authorized:false,
   job_started:false,installation_authorized:false,production_changed:false}};
 const x=preview({findings:[item]});
 await vm.runInContext('wcInvestigateMarket({restore:true})',x.context);
 const card=x.nodes.wcMarketResearchFindings.children[0];
 assert.ok(card.children.some(child=>child.textContent.includes('Morgan · Saved research-source investigation assigned')));
 assert.ok(card.children.some(child=>child.textContent.includes('Morgan’s next evidence requirement')));
 assert.ok(card.children.some(child=>child.href==='/employees'));
 assert.match(x.nodes.wcMarketResearchStatus.textContent,/source-review candidate/);
 assert.equal(x.requests.length,1,'review rendering never starts or approves work');
 for(const patch of [
  {installation_authorized:true},{execution_authorized:true},
  {assessment_receipt_sha256:'unverified'},{assignment_id:'not-a-receipt'}
 ]){
  const without=preview({findings:[{...item,employee_investigation:{...item.employee_investigation,...patch}}]});
  await vm.runInContext('wcInvestigateMarket({restore:true})',without.context);
  const children=without.nodes.wcMarketResearchFindings.children[0].children;
  assert.ok(!children.some(child=>child.textContent.includes('Morgan · Saved research-source investigation assigned')));
  assert.ok(!children.some(child=>child.href==='/employees'));
  assert.deepEqual(without.requests.map(r=>r.options.method),['GET']);
 }
});
test('source assignment changes the existing assessment receipt metadata, not research proof hash or shift authority',()=>{
 const sql=readFileSync(new URL('../supabase/migrations/20261116162000_market_research_to_employee_source_review_v1.sql',import.meta.url),'utf8');
 assert.match(sql,/ALTER TABLE reality_internal\.market_finding_assessments_v1/);
 assert.match(sql,/research_review_employee text NOT NULL DEFAULT 'Morgan'/);
 assert.match(sql,/SOURCE_FRESHNESS_AND_GAP_REVALIDATION_PENDING/);
 assert.match(sql,/a\.assessment_sha256=pg_catalog\.encode/);
 assert.match(sql,/source_commit_sha=v\.source_commit_sha/);
 assert.match(sql,/'qualified_original_job',false/);
 assert.match(sql,/'execution_authorized',false/);
 assert.match(sql,/'production_changed',false/);
 assert.doesNotMatch(sql,/CREATE TABLE|START_SHIFT|INSTALL_APPROVED/);
});

