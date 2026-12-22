/* One Reality interface across Home, Employees, Work, Shifts, Chat and Value.
 * Reuses the ORIGINAL DOM nodes, session, authorization handlers, receipts and
 * backend endpoints. Never duplicates an employee, job, shift or receipt.
 */
(()=>{
 'use strict';
 const path=window.location.pathname;
 const routes={'/':'home','/overview':'home','/employees':'employees','/work':'work',
  '/shifts':'shifts','/chat':'chat','/value':'value',
  '/connections':'connections'};
 const route=routes[path];if(!route||document.getElementById('realityUnifiedRail'))return;
 const get=id=>document.getElementById(id);
 const n=(tag,cls,text)=>{
  const el=document.createElement(tag);
  if(cls)el.className=cls;
  if(text!==undefined)el.textContent=text;return el;
 };
 const entries=[
  {key:'home',label:'Overview',url:'/overview',symbol:'⌂'},
  {key:'employees',label:'Employees',url:'/employees',symbol:'♧'},
  {key:'work',label:'Work',url:'/work',symbol:'▣'},
  {key:'shifts',label:'Shifts',url:'/shifts',symbol:'▦'},
  {key:'chat',label:'Home · Chat',url:'/chat',symbol:'▤'},
  {key:'value',label:'ROI & receipts',url:'/value',symbol:'▥'},
  {key:'connections',label:'Connections',url:'/connections',symbol:'⌁'}
 ];
 function navLink(entry,kind){
  const a=n('a','rx-nav-link',undefined);a.href=entry.url;
  if(entry.key===route)a.setAttribute('aria-current','page');
  a.append(n('span','rx-nav-icon',entry.symbol),n('span','rx-nav-label',entry.label));
  if(kind==='mobile'&&entry.key==='value')a.querySelector('.rx-nav-label').textContent='Value';
  if(kind==='mobile'&&entry.key==='connections')a.querySelector('.rx-nav-label').textContent='Connect';
  if(kind==='mobile'&&entry.key==='chat')a.querySelector('.rx-nav-label').textContent='Home';
  return a;
 }
 const rail=n('nav','rx-nav-rail');rail.id='realityUnifiedRail';
 rail.setAttribute('aria-label','Reality main navigation');
 const identity=n('div','rx-brand');
 identity.append(n('strong','','REALITY'),n('small','','PERSONAL OPERATIONAL INTELLIGENCE'));
 rail.append(identity);
 for(const e of entries)rail.append(navLink(e,'desktop'));
 const foot=n('div','rx-nav-foot',
  'Discover · Review · Authorize · Verify');
 rail.append(foot);
 document.body.append(rail);
 const bottom=n('nav','rx-nav-mobile');bottom.id='realityUnifiedMobileNav';
 bottom.setAttribute('aria-label','Reality mobile navigation');
 for(const e of entries.filter(x=>x.key!=='shifts'))bottom.append(navLink(e,'mobile'));
 document.body.append(bottom);
 document.body.classList.add('reality-unified-ui');
 // Only reusable, existing source-owned nodes are moved. No cloneNode:
 // controls retain their original event handlers and unique IDs.
 const main=document.querySelector('main');
 const top=main?.querySelector('.top');
 const hub=route==='employees'?'Your AI workforce':route==='work'?'Work Center':
  route==='shifts'?'Shifts & approvals':route==='value'?'Verified value':
  route==='connections'?'Business connections':
  route==='chat'?'Reality Chat':'Command Center';
 if(top){
  const eyebrow=n('span','rx-top-section',hub);
  top.insertBefore(eyebrow,top.querySelector('#accountShortcut'));
 }
 // The full Past/Present/Future Matrix is the HOME command perspective.
 // Other pages may read the SAME evidence through their own role-specific UI,
 // but do not render an identical full-size timeline on every destination.
 // This changes presentation only: owner ledgers, worker discovery and
 // governance remain shared and unchanged.
 if(route==='home'&&top&&main){
  const timeline=n('section','rx-time-horizon');
  timeline.id='realityTimeHorizon';
  timeline.setAttribute('aria-label','Reality Past Present Future');
  timeline.hidden=true; // Visible only after the timeline controller mounts.
  top.insertAdjacentElement('afterend',timeline);
 }
 if(route==='employees'){
  const team=get('realityHomeEmployees');
  const directory=team?.closest('.rc-role-directory');
  if(directory)directory.open=true;
  const title=get('realityCommandHeadline');
  if(title)title.textContent='Your AI Workforce';
 }else if(route==='shifts'){
  const view=n('section','rx-route-view rx-shift-view');
  view.id='realityUnifiedView';
  view.append(n('p','rx-eyebrow','REALITY · GOVERNED EXECUTION'),
   n('h1','','One shift. One verified work cycle.'),
   n('p','rx-route-lead',
    'Review source-backed work and the current authorization state. A draft is not an active shift; no button on this page starts duplicate work.'));
  const nav=n('div','rx-quick-actions');
  for(const [text,url] of [
   ['Review work sources','/work'],['Ask Reality about this shift','/chat'],
   ['Verified value & receipts','/value#results']
  ]){const a=n('a','rx-action',text);a.href=url;nav.append(a);}
  view.append(nav);
  const sections=[
   ['realityShiftHomeBrief','LIVE SHIFT · SOURCE READBACK'],
   ['realityEmployeeShiftPlanner','EXISTING GOVERNED SHIFT PLAN'],
   ['realityHomeWorkday','DISCOVERED WORK · REQUIRES QUALIFICATION']
  ];
  let mounted=0;
  for(const [id,label] of sections){
   const existing=get(id);
   if(!existing)continue;
   const card=n('section','rx-shift-card');
   card.append(n('div','rx-eyebrow',label),existing);
   view.append(card);mounted++;
  }
  if(!mounted)view.append(n('p','rx-empty',
   'Original shift readback is unavailable. No active work or completed shift inferred.'));
  if(top)(get('realityTimeHorizon')||top).insertAdjacentElement('afterend',view);
 }else if(route==='connections'){
  const view=n('section','rx-route-view rx-connections-view');
  view.id='realityUnifiedView';
  view.append(n('p','rx-eyebrow','REALITY · BUSINESS CONNECTIONS'),
   n('h1','','Connect your business. Give your employees real work.'),
   n('p','rx-route-lead',
    'Reality should discover work from the systems your business actually uses. Existing source observations and provider authentication are distinct. Every service needs its own verified owner permissions before use.'));
  const links=n('div','rx-quick-actions');
  for(const [label,url] of [['Your AI workforce','/employees'],
   ['See discovered work','/work']]){
   const link=n('a','rx-action',label);link.href=url;links.append(link);
  }
  view.append(links);
  const board=n('div','');board.id='realityOwnerConnections';
  view.append(board);
  const caution=n('p','rx-route-lead',
   'Connections shown here are Reality-owned. ChatGPT plugins do not transfer their tokens. Stripe, Gmail and other providers must have a secure Reality-owned setup before their data can be used; no money movement or external message sends are authorized from this screen.');
  view.append(caution);
  if(top)(get('realityTimeHorizon')||top).insertAdjacentElement('afterend',view);
 }else if(route==='work'){
  const intro=n('section','rx-route-view rx-work-intro');
  intro.id='realityUnifiedView';
  intro.append(n('p','rx-eyebrow','REALITY · SOURCE-BACKED WORK'),
   n('h1','','Work'),
   n('p','rx-route-lead','Review eligible work, active shifts, and independent receipts. Discoveries stay separate from work that can be authorized.'));
  const bar=n('div','rx-quick-actions');
  for(const [text,url] of [
   ['Review decisions in Chat','/chat'],
   ['See past receipts','/value#results']
  ]){const a=n('a','rx-action',text);a.href=url;bar.append(a);}
  intro.append(bar);
  if(top)(get('realityTimeHorizon')||top).insertAdjacentElement('afterend',intro);
  const center=get('workCenter');
  const categories=get('wcCategories');
  const layout=center?.querySelector('.wc-layout');
  if(center&&categories&&layout){
   const operational=n('section','rx-shift-card');
   operational.id='realityWorkQualificationStatus';
   operational.append(n('h2','','Work status'),n('p','rx-route-lead','Checking verified work status…'));
   center.prepend(operational);
   import('/reality-work-qualification-status-v1.js')
    .then(({mountWorkQualification})=>mountWorkQualification(operational))
    .catch(()=>{operational.lastElementChild.textContent='Verified Work status unavailable.';});
   layout.style.gridTemplateColumns='minmax(0,1fr)';
   const continuation=n('section','rx-shift-card');
   continuation.id='realityWorkContinuation';
   continuation.setAttribute('aria-label','Continue your shift');
   continuation.append(n('h2','','Continue your shift'),
    n('p','rx-route-lead','Checking for unfinished work on your existing shift…'));
   operational.insertAdjacentElement('afterend',continuation);
   const unfinished=get('wcUnfinishedCenter');
   if(unfinished){
    const history=n('details','rx-shift-card');
    history.append(n('summary','','See unfinished jobs'),unfinished);
    continuation.insertAdjacentElement('afterend',history);
   }
   import('/reality-work-existing-shift-v1.js')
    .then(({mountWorkContinuation})=>mountWorkContinuation(continuation))
    .catch(()=>{continuation.lastElementChild.textContent='Shift status unavailable. No shift was restarted.';});
   const technical=n('details','rx-shift-card');
   technical.append(n('summary','','Research and technical controls'));
   for(const id of ['wcRepairQuickStart','wcCapabilityShelf']){
    const node=get(id);if(node)technical.append(node);
   }
   const diagnostic=center.querySelector('.wc-diagnostic');
   if(diagnostic)technical.append(diagnostic);
   const tabs=center.querySelector('.wc-tabs');
   const batch=get('wcPlanTitle')?.closest('.wc-panel');
   if(tabs)technical.append(tabs);
   if(batch)technical.append(batch);
   const receipt=get('wcCompletionCenter');
   if(receipt)technical.append(receipt);
   const heading=center.querySelector('.wc-head h2');
   if(heading)heading.textContent='Work by category';
   const caption=center.querySelector('.wc-head h2 + p');
   if(caption)caption.textContent='Open a category to see the findings. Findings shown here are diagnostics, not qualified jobs.';
   const planner=n('section','rx-shift-card');
   planner.id='realityWorkShiftPlanner';
   planner.setAttribute('aria-labelledby','realityWorkShiftTitle');
   const plannerTitle=n('h2','','Plan employee shifts');plannerTitle.id='realityWorkShiftTitle';
   const plannerNote=n('p','rx-route-lead','Draft a shift from the Work backlog. Planning doesn’t start, restart, or approve a shift.');
   const buttons=n('div','rx-quick-actions');
   for(const [label,mode] of [['Review next backlog shift','backlog-review'],['Draft full employee shift','full-workforce']]){
    const button=n('button','rx-action',label);button.type='button';
    button.dataset.realityWorkPlan=mode;button.setAttribute('aria-controls','realityWorkShiftHome');
    button.addEventListener('click',()=>window.dispatchEvent(new CustomEvent('reality:work-plan-shift',{detail:{mode}})));
    buttons.append(button);
   }
   const card=n('div','');card.id='realityWorkShiftHome';
   planner.append(plannerTitle,plannerNote,buttons,card);
   const discovery=n('details','rx-shift-card');
   discovery.append(n('summary','','Inspect discovery backlog (diagnostics only)'));
   const discoveryHeading=categories.previousElementSibling;
   const discoveryHead=center.querySelector('.wc-head');
   layout.insertAdjacentElement('afterend',discovery);
   if(discoveryHead)discovery.append(discoveryHead);
   if(discoveryHeading?.matches('.wc-section-title'))discovery.append(discoveryHeading);
   discovery.append(categories,layout);
   const drafts=n('details','rx-shift-card');
   drafts.append(n('summary','','Optional planning previews'),planner);
   discovery.insertAdjacentElement('beforebegin',drafts);
   discovery.insertAdjacentElement('afterend',technical);
   window.dispatchEvent(new CustomEvent('reality:work-shift-host-ready'));
  }
 }
 // A single app-wide account state label. Only a verified server response
 // may mark the existing signed-in session as authenticated.
 const ready=get('privateReady');
 const status=get('accountShortcut');
 if(status&&ready&&typeof MutationObserver==='function'){
  const update=()=>{
   document.body.classList.toggle('rx-owner-authenticated',
    ready.style.display==='block');
  };
  new MutationObserver(update).observe(ready,
   {attributes:true,attributeFilter:['style']});
  update();
 }
})();
