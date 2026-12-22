import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import test from 'node:test';
import vm from 'node:vm';

const code=await readFile(new URL('../reality-chat-operational-incident-briefing-v1.js',import.meta.url),'utf8');
const conversation='aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
const scope='PPF-GITHUB-OWNER-TRIAL-01';
const response=(data,ok=true)=>({ok,json:async()=>data});
const flush=()=>new Promise(resolve=>setImmediate(resolve));
const proof = () => ({
 kind:scope, repository_id:'1388852445', repository:'maloney2323/Reality',
 model:'gpt-5.4-2026-03-05', maximum_usd:'1.00', scope_fingerprint:'sha256:'+'a'.repeat(64),
 advisory_review_scope:'REVIEW_EXACT_CAPTURE_V1',
 expires_at:new Date(Date.now()+60000).toISOString(),
 state:'PENDING', provider_called:false, trial_started:false, installation_authorized:false,
});
class Element {
 constructor(tag='div'){this.tag=tag;this.children=[];this.style={};this.events={};this.hidden=false;this.textContent='';}
 append(...nodes){for(const n of nodes){n.parentNode?.removeChild(n);n.parentNode=this;this.children.push(n);}}
 prepend(...nodes){for(const n of nodes){n.parentNode?.removeChild(n);n.parentNode=this;this.children.unshift(n);}}
 insertBefore(node){this.prepend(node);}
 removeChild(node){this.children=this.children.filter(n=>n!==node);node.parentNode=null;}
 replaceChildren(...nodes){for(const n of [...this.children])this.removeChild(n);this.append(...nodes);}
 addEventListener(event,handler){this.events[event]=handler;}
 setAttribute(key,value){this[key]=value;}
 all(){return [this,...this.children.flatMap(x=>x.all())];}
}
function setup({pending=proof(), read, loadIncident=false,signedIn=true,incident={ok:true},employee=null}={}){
 const wrap=new Element(),thread=new Element(),auth=new Element(), events={},requests=[],observers=[],timers=[];
 const messages=[new Element('article'),new Element('article')];
 messages[0].textContent='My chat message';messages[1].textContent='Existing Reality reply';
 thread.append(...messages);wrap.append(thread);auth.style.display=signedIn?'block':'none';
 thread.scrollTop=541;
 let active=conversation,currentReview=pending,expiresNow=false;
 class Clock extends Date {static now(){return Date.now()+(expiresNow?180000:0);}}
 const context={document:{getElementById:id=>({privateTranscript:thread,privateReady:auth}[id]??null),
  createElement:tag=>new Element(tag),body:{dataset:{realityRoute:'chat'}},visibilityState:'visible',
  addEventListener:(id,fn)=>{events[id]=fn;}},
  window:{location:{pathname:'/chat'},realityActiveConversationId:()=>active,
   addEventListener:(id,fn)=>{events[id]=fn;}},
  AbortSignal,Date:Clock,setTimeout:fn=>{timers.push(fn);return timers.length;},clearTimeout:()=>{},
  MutationObserver:class{constructor(fn){this.fn=fn;}observe(target){observers.push({target,fn:this.fn});}},
  fetch:async(url,opts)=>{
   requests.push([url,opts.method,opts.body]);
   if(url.includes('employee_evidence_consent')){
    if(!employee)return response({},false);
    if(opts.method==='POST'){
     assert.deepEqual(JSON.parse(opts.body),{action:'approve',scope_fingerprint:employee.fingerprint});
     return response({employee_evidence_consent:{...employee,status:'APPROVED_EXACT_SOURCE_PENDING_PUBLICATION'}});
    }
    return response({employee_evidence_consent:employee});
   }
   if(url.includes('maintenance_update'))return response({ok:false},false);
   if(url.includes('github_trial_review'))return read??response({github_trial_review:currentReview});
   if(url.includes('github_trial_consent')){
    assert.equal(opts.method,'POST');const input=JSON.parse(opts.body);
    assert.equal(input.action,'approve');assert.equal(input.scope_fingerprint,pending.scope_fingerprint);
    currentReview={...pending,state:'APPROVED'};
    return response({github_trial_review:currentReview});
   }
   if(url.includes('incident_readback')){
    if(!loadIncident)throw new Error('incident reader unavailable');
    return response(incident);
   }
   throw new Error('Unexpected action: '+url);
  }};
 vm.runInNewContext(code,context);
 const observe=target=>observers.filter(x=>x.target===target).forEach(x=>x.fn());
 return {thread,wrap,auth,requests,messages,events,
  review:()=>thread.children.find(x=>x.id==='realityGithubDiscoveryReviewMessage'),
  find:text=>thread.all().find(x=>x.textContent===text&&!x.hidden),
  rerender:()=>{thread.replaceChildren(...messages);observe(thread);},
  change:id=>{active=id;observe(thread);},
  logout:()=>{auth.style.display='none';observe(auth);},
  expire:()=>{expiresNow=true;timers.at(-1)?.();},
 };
}

test('pending review arrives as one Reality message, without opening a panel or moving chat',async()=>{
 const page=setup();await flush();
 const card=page.review();
 assert.ok(card);
 assert.equal(card.parentNode,page.thread);
 assert.match(card.className,/\bbubble bot\b/);
 assert.ok(page.find('Reality · Approval request'));
 assert.ok(page.find('Approve this exact scope'));
 assert.equal(page.find('Start one GitHub discovery run'),undefined);
 assert.equal(page.thread.scrollTop,541);
 assert.equal(page.thread.all().filter(x=>x.tag==='dialog').length,0);
 assert.equal(page.thread.all().find(x=>x.id==='realityOwnerUniverseDiscovery')?.open,undefined);
 assert(page.messages.every(x=>x.parentNode===page.thread));
 assert(page.requests.every(([,method])=>method==='GET'));
 page.rerender();page.rerender();await flush();
 assert.equal(page.review(),card);
 assert.equal(page.thread.children.filter(x=>x===card).length,1);
});

test('consent is opt-in and approving cannot start the trial',async()=>{
 const page=setup();await flush();
 const button=page.find('Approve this exact scope');
 assert.ok(button);assert.equal(page.requests.filter(([,m])=>m==='POST').length,0);
 await button.events.click();await flush();
 assert.equal(page.requests.filter(([,m])=>m==='POST').length,1);
 assert.ok(page.find('Consent recorded. This did not start the trial.'));
 assert.equal(page.requests.some(([u])=>u.includes('github_trial_capture')),false);
});

test('nothing appears for unauthorized, malformed, old or expired review evidence',async()=>{
 for(const p of [
  {signedIn:false},
  {read:response({},false)},
  {pending:{...proof(),repository_id:'other'}},
  {pending:{...proof(),expires_at:'2026-01-01T00:00:00Z'}},
 ]){
  const page=setup(p);await flush();
  assert.equal(page.review(),undefined);
  assert.equal(page.find('Approve this exact scope'),undefined);
 }
 const legacy=setup({pending:{...proof(),advisory_review_scope:null}});await flush();
 assert.ok(legacy.review());assert.equal(legacy.find('Approve this exact scope'),undefined);
});

test('signed-out state, elapsed review and a changed conversation remove the controls',async()=>{
 for(const change of [x=>x.logout(),x=>x.expire(),x=>x.change('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb')]){
  const page=setup();await flush();
  const stale=page.find('Approve this exact scope');assert.ok(stale);
  change(page);await stale.events.click();await flush();
  assert.equal(page.review(),undefined);
  assert.equal(page.requests.some(([,m])=>m==='POST'),false);
 }
});

test('a stale response cannot show the owner card in a different conversation',async()=>{
 let done;
 const page=setup({read:new Promise(resolve=>{done=resolve;})});
 await flush();page.change('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb');
 done(response({github_trial_review:proof()}));await flush();
 assert.equal(page.review(),undefined);
});

const exactHold=()=>({disposition:'NO_SUPPORTED_FINDING',review_status:'UNCERTAIN',source_ref:'provider:github-work:maloney2323/Reality',
 evidence_receipt_sha256:'sha256:'+'b'.repeat(64),reviewed_at:new Date(Date.now()-1000).toISOString(),
 additional_evidence:'NO_AUTHORIZED_READ_OPTION',execution_authorized:false,independently_verified:false,learning_recorded:false});

test('held discovery is one inline read-only message even if the separate incident and advisory feeds are empty',async()=>{
 const p=setup({loadIncident:true,incident:{ok:true,conversation_id:conversation,universe_discovery_holds:[exactHold()]}});
 await flush();
 const hold=p.thread.children.find(x=>x.id==='realityGithubDiscoveryHoldMessage');
 assert.ok(hold);assert.match(hold.className,/bubble bot/);
 assert.ok(p.find('Reality · Discovery held'));
 assert.ok(p.find('The final review remained uncertain. This run had no authorized follow-up read.'));
 assert.equal(p.thread.scrollTop,541);
 assert(p.requests.every(([,method])=>method==='GET'));
 p.rerender();await flush();assert.equal(p.thread.children.filter(x=>x===hold).length,1);
 p.logout();await flush();assert.equal(p.thread.children.includes(hold),false);
});

test('hold does not surface for stale active conversation or an unverified authorization flag',async()=>{
 for(const [id,h] of [['bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',exactHold()],[conversation,{...exactHold(),learning_recorded:true}]]){
  const p=setup({loadIncident:true,incident:{ok:true,conversation_id:id,universe_discovery_holds:[h]}});
  await flush();
  assert.equal(p.thread.children.some(x=>x.id==='realityGithubDiscoveryHoldMessage'),false);
 }
});

const exactEmployee=()=>({status:'PENDING',checkpoint_id:'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
 fingerprint:'sha256:'+'e'.repeat(64),source_ref:'https://github.com/maloney2323/Reality/issues/188',
 expires_at:new Date(Date.now()+60000).toISOString(),evidence_only:true,model_authorized:false,
 execution_authorized:false,installation_authorized:false});
test('exact employee consent is an inline owner message, not a Start action',async()=>{
 const p=setup({employee:exactEmployee(),read:response({},false)});await flush();
 const card=p.thread.children.find(x=>x.id==='realityEmployeeEvidenceReviewMessage');
 assert.ok(card);assert.match(card.className,/bubble bot/);
 assert.equal(p.requests.filter(([,m])=>m==='POST').length,0);
 await p.find('Approve this evidence only').events.click();await flush();
 assert.equal(p.requests.filter(([,m])=>m==='POST').length,1);
 assert.ok(p.find('Approved for this evidence only. Publication is pending.'));
 assert.equal(p.requests.some(([u])=>u.includes('github_trial_capture')),false);
 p.logout();await flush();assert.equal(p.thread.children.includes(card),false);
});
test('stale or transport-unready employee evidence cannot be approved',async()=>{
 for(const patch of [{status:'STALE_EVIDENCE'},{status:'TRANSPORT_NOT_READY'},{model_authorized:true},
  {expires_at:new Date(Date.now()-1000).toISOString()}]){
  const p=setup({employee:{...exactEmployee(),...patch}});await flush();assert.equal(p.find('Approve this evidence only'),undefined);
 }
});
