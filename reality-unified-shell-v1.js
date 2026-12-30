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
   ['See verified work','/work'],['Ask Reality about this shift','/chat'],
   ['Verified value & receipts','/value#results']
  ]){const a=n('a','rx-action',text);a.href=url;nav.append(a);}
  view.append(nav);
  const sections=[
   ['realityShiftHomeBrief','LIVE SHIFT · SOURCE READBACK'],
   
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
   ['See verified work','/work']]){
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
  intro.append(n('p','rx-eyebrow','REALITY · VERIFIED WORK'),
   n('h1','','Work'),
   n('p','rx-route-lead','Reality checks what is worth doing before it shows up here. Execution still requires your approval in Reality Chat.'));
  const bar=n('div','rx-quick-actions');
  for(const [label,url] of [['Shifts','/shifts'],['Past work & receipts','/value#results']]){
   const a=n('a','rx-action',label);a.href=url;bar.append(a);
  }
  intro.append(bar);
  const jobs=n('section','rx-shift-card');
  jobs.append(n('h2','','Independently verified jobs'));
  const results=n('div','');
  results.setAttribute('aria-live','polite');
  jobs.append(results);intro.append(jobs);
  // Detach raw catalog presentation without deleting its records or changing its ingestion.
  // Keep the nodes available to the existing inactive dashboard controllers.
  const legacy=get('workCenter');
  if(legacy){legacy.inert=true;legacy.style.setProperty('display','none','important');}
  const continuation=n('section','rx-shift-card');
  continuation.id='realityWorkContinuation';
  continuation.setAttribute('aria-label','Existing shift');
  continuation.append(n('h2','','Existing shift'),
   n('p','rx-route-lead','Checking the status of your existing shift…'));
  intro.append(continuation);
  import('/reality-work-existing-shift-v1.js')
   .then(({mountWorkContinuation})=>mountWorkContinuation(continuation))
   .catch(()=>{continuation.lastElementChild.textContent='Shift status unavailable. No shift was restarted.';});
  if(top)top.insertAdjacentElement('afterend',intro);
  const missing='Sign in to see your independently verified jobs.';
  const ready=get('privateReady');
  let serial=0, timer;
  const refresh=async()=>{
   const current=++serial;
   clearTimeout(timer);
   if(ready?.style.display!=='block'){results.textContent=missing;return;}
   results.textContent='Checking verified work…';
   try{
    const response=await fetch('/api/reality/personal-verified-work',{credentials:'same-origin',cache:'no-store'});
    const data=await response.json();
    if(current!==serial||ready.style.display!=='block')return;
    if(!response.ok||data?.ok!==true||data.execution_authorized!==false||!Array.isArray(data.jobs))
     throw Error('UNVERIFIED_WORK_READBACK');
    if(!data.jobs.length){
     results.textContent='No independently verified jobs are ready for approval yet.';
     return;
    }
    const list=n('div','');
    let firstExpiry=Infinity;
    for(const item of data.jobs){
     const deadline=Date.parse(item?.valid_until);
     if(!(deadline>Date.now())||!/^sha256:[a-f0-9]{64}$/.test(item?.receipt??'')||
        !['reason','source','benefit','success'].every(k=>typeof item[k]==='string'&&item[k].trim()))
      throw Error('UNVERIFIED_WORK_ROW');
     firstExpiry=Math.min(firstExpiry,deadline);
     const card=n('article','rx-shift-card');
     card.append(n('h3','','Independently verified · Not authorized'),
      n('p','',item.reason),
      n('p','','Expected benefit: '+item.benefit),
      n('p','','How success is checked: '+item.success));
     const evidence=n('details','');
     evidence.append(n('summary','','Evidence and verification'),n('p','',item.source),n('p','',item.receipt));
     card.append(evidence);list.append(card);
    }
    results.replaceChildren(list);
    timer=setTimeout(refresh,Math.min(2147483647,Math.max(0,firstExpiry-Date.now())));
   }catch{
    if(current===serial)results.textContent='Verified work is unavailable right now. No jobs were inferred.';
   }
  };
  if(ready&&typeof MutationObserver==='function')
   new MutationObserver(refresh).observe(ready,{attributes:true,attributeFilter:['style']});
  window.addEventListener('pageshow',refresh);
  void refresh();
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
