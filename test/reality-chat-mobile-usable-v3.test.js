import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Script} from 'node:vm';
const read=p=>readFileSync(new URL('../'+p,import.meta.url),'utf8');
const html=read('index.html');
const css=read('reality-chat-mobile-usable-v3.css');
const workspace=read('reality-chat-workspace-v1.js');
const incident=read('reality-chat-operational-incident-briefing-v1.js');
const handoff=read('reality-chat-direct-work-handoff-v1.js');
test('a last-loaded mobile UX override wins after the unified shell and connection themes',()=>{
 const v=html.indexOf('/reality-chat-mobile-usable-v3.css');
 assert.ok(v>html.indexOf('/reality-unified-shell-v1.css'));
 assert.ok(v>html.indexOf('/reality-connections-workspace-v1.css'));
 assert.match(html,/<meta name="viewport" content="width=device-width,initial-scale=1">/);
 assert.ok(css.includes('@media(max-width:900px)'));
 assert.match(css,/\.reality-chat-signed-in main/);
 assert.match(css,/--rc-mobile-nav-reserve/);
 assert.match(css,/height:calc\(var\(--reality-chat-visible-height,100dvh\) - var\(--rc-mobile-nav-reserve\)\)!important/);
 assert.match(css,/\.reality-chat-signed-in #realityChatWorkspace/);
 assert.match(css,/grid-template-columns:minmax\(0,1fr\)!important/);
 assert.match(css,/\.reality-chat-signed-in[^\n]*#privateReady/);
 assert.match(css,/\.reality-chat-signed-in[^\n]*#privateChat/);
});
test('the top mission banner moves into account settings, retaining the original saved mission controls',()=>{
 assert.match(html,/id="privateAccountMissionBanner"/);
 assert.match(html,/id="privateMissionEditShortcut"/);
 assert.match(html,/id="privateMissionText"/);
 assert.match(html,/id="privateMissionConfirm"/);
 assert.match(workspace,/missionBanner=get\('privateAccountMissionBanner'\)/);
 assert.match(workspace,/settings\.insertBefore\(missionBanner,settings\.children\[1\]\|\|null\)/);
 assert.match(workspace,/sidebar\.append\(settings\)/);
 assert.doesNotMatch(workspace,/missionBanner\.remove\(/);
});
test('operational briefing is collapsed inside Work not mounted before transcript',()=>{
 const listeners=new Map(), nodes=new Map();
 const make=tag=>({tag,children:[],style:{},open:false,
  setAttribute(){},addEventListener(){},replaceChildren(...children){this.children=children},
  append(...children){this.children.push(...children);for(const c of children)c.parentNode=this},
  prepend(child){assert.ok(!this.children.includes(child));this.children.unshift(child);child.parentNode=this},
  insertBefore(child,before){this.children.splice(this.children.indexOf(before),0,child);child.parentNode=this}
 });
 const signed=make('section'), transcript=make('div'), work=make('section');
 signed.append(transcript);
 nodes.set('privateTranscript',transcript);
 nodes.set('privateReady',signed);
 const doc={body:{dataset:{}},visibilityState:'hidden',
  getElementById:id=>nodes.get(id),createElement:make,addEventListener(){}};
 const verify=()=>new Script(incident).runInNewContext({document:doc,
  window:{location:{pathname:'/chat'},addEventListener:(event,fn)=>listeners.set(event,fn),
   setInterval(){assert.fail('briefing must refresh from events, not polling')}},
  MutationObserver:class {observe(){}}
 });
 verify();
 assert.equal(signed.children.some(x=>x.id==='realityOwnerIncidentChat'),false);
 nodes.set('realityChatPanelWork',work);
 assert.equal(typeof listeners.get('reality:chat-work-opened'),'function');
 listeners.get('reality:chat-work-opened')();
 listeners.get('reality:chat-work-opened')();
 assert.equal(work.children.length,1);
 const [briefing]=work.children;
 assert.equal(briefing.id,'realityOwnerIncidentChat');
 assert.equal(briefing.tag,'details');
 assert.equal(briefing.open,false);
 assert.equal(briefing.children[0].tag,'summary');
 for(const cls of ['rx-owner-incidents-refresh','rx-owner-incidents-status','rx-owner-worker-receipt'])
  assert.ok(briefing.children.some(x=>x.className===cls),cls);
 assert.equal(signed.children.some(x=>x.id==='realityOwnerIncidentChat'),false);
 assert.match(css,/#realityOwnerIncidentChat/);
});
test('the saved-work handoff cannot crowd out Send on real mobile Work layout',()=>{
 assert.match(handoff,/ready\.contains\(composer\)/);
 assert.match(handoff,/getElementById\('realityChatPanelWork'\)/);
 assert.match(handoff,/if\(workPanel\)workPanel\.append\(panel\)/);
 assert.match(handoff,/else container\.insertBefore\(panel,composer\)/);
 assert.match(handoff,/reality:chat-intake-saved/);
 assert.match(handoff,/reality:chat-request-started/);
});
test('the ORIGINAL send control is mounted inside the bordered message field and bottom-aligned',()=>{
 for(const id of ['privatePrompt','privateSend','privateGoalCommand'])
  assert.equal((html.match(new RegExp('id="'+id+'"','g'))||[]).length,1,id);
 assert.match(workspace,/inputRow=node\('div','reality-chat-input-row'\)/);
 assert.match(workspace,/inputRow\.append\(get\('privatePrompt'\),get\('privateSend'\)\)/);
 assert.match(workspace,/composer\.append\(inputRow\)/);
 assert.match(workspace,/if\(!composer\.contains\(statusBar\)\) composer\.prepend\(statusBar\)/);
 assert.doesNotMatch(workspace,/transcript\.append\(statusBar\)/);
 assert.match(workspace,/statusBar\.setAttribute\('role','status'\)/);
 assert.doesNotMatch(workspace,/conversation\.insertBefore\(statusBar,composer\)/);
 assert.doesNotMatch(workspace,/statusExpand\.textContent/);
 assert.match(workspace,/send\.textContent='Send'/);
 assert.match(workspace,/send\.setAttribute\('aria-label','Send message to Reality'\)/);
 assert.match(css,/\.reality-chat-input-row\{/);
 assert.match(css,/#realityChatComposer \.reality-chat-input-row #privateSend\{/);
 assert.match(css,/max-height:128px!important/);
 assert.match(html,/el\('privateSend'\)\.onclick/);
});
test('Chat never minimizes on mobile; header action and inspector remain available',()=>{
 assert.match(css,/\.reality-chat-signed-in \.top\{\s*display:none!important/);
 assert.match(css,/#realityChatFocusToggle/);
 assert.match(css,/display:none!important/);
 assert.match(workspace,/if\(smallScreen\(\)\)return;/);
 assert.doesNotMatch(workspace,/classList\.toggle\('reality-chat-compact'\)/);
 assert.match(workspace,/historyToggle\.addEventListener\('click'/);
 assert.match(workspace,/inspectorToggle\.addEventListener\('click'/);
 assert.match(workspace,/newChatHeader\.addEventListener\('click'/);
});
test('Android keyboard keeps composer visible without duplicating Send or hiding signed-out auth',()=>{
 assert.match(workspace,/window\.visualViewport/);
 assert.match(workspace,/viewport\.addEventListener\('resize',syncKeyboardViewport/);
 assert.match(workspace,/get\('privatePrompt'\)\?\.addEventListener\('focus',syncKeyboardViewport\)/);
 assert.match(workspace,/get\('privatePrompt'\)\?\.addEventListener\('blur'/);
 assert.match(css,/\.reality-chat-keyboard-open\{/);
 assert.match(css,/\.reality-chat-keyboard-open\s+\.rx-nav-mobile\{/);
 assert.match(css,/\.reality-chat-signed-in/);
 assert.doesNotMatch(css,/\bfetch\(/);
});
test('all implementation scripts parse without a new execution or owner-approval mechanism',()=>{
 assert.doesNotThrow(()=>new Script(workspace));
 assert.doesNotThrow(()=>new Script(incident));
 assert.doesNotThrow(()=>new Script(handoff));
 assert.match(incident,/getElementById\('privateReady'\)/);
 assert.match(handoff,/window\.realityChatDirectWorkEnabled=true/);
 assert.match(html,/id="realityChatApprovalInbox"/);
 assert.match(html,/id="realityChatComposer"/);
 assert.ok((css.match(/\{/g)||[]).length>25);
 assert.equal((css.match(/\{/g)||[]).length,(css.match(/\}/g)||[]).length);
});

test('Chat status stays with its composer; Work opens only in the requested panel',()=>{
 assert.match(workspace,/const inlinePanels=node\('article','bubble reality-chat-inline-panels'\)/);
 assert.match(workspace,/transcript\.append\(inlinePanels\)/);
 assert.match(workspace,/const inlineScreen=\(\)=>false;/);
 assert.match(workspace,/inspectorToggle\.addEventListener\('click',\(\)=>\{selectTab\('work'\);openPanel\('work'\);\}\);/);
 assert.match(workspace,/opened\.querySelector\('\.reality-chat-panel-close'\)\?\.focus\(\{preventScroll:true\}\)/);
 assert.match(workspace,/inlinePanels\.replaceChildren\(next==='history'\?sidebar:inspector\)/);
 assert.match(workspace,/function restorePanelNodes\(\)/);
 assert.match(workspace,/inlinePanels\.hidden=true/);
 assert.match(workspace,/statusBar\.hidden=!valid/);
 assert.match(workspace,/\(\?:null\\s\*\)\+/);
 assert.doesNotMatch(workspace,/statusExpand|statusBar\.dataset\.expanded|conversation\.insertBefore\(statusBar,composer\)/);
 const frame=read('reality-chat-workspace-v1.css');
 assert.match(frame,/\.reality-chat-inline-panels \.(?:reality-chat-sidebar|reality-chat-inspector)/);
 assert.match(frame,/\.reality-chat-panel-scrim\{display:none\}/);
 assert.match(frame,/\[data-reality-chat-panel="work"\] \.reality-chat-panel-scrim\{display:block!important/);
 assert.match(workspace,/document\.body\.dataset\.realityChatPanel='';/);
 assert.match(frame,/\.reality-chat-status-bar\[hidden\]/);
 assert.doesNotMatch(workspace,/\bfetch\s*\(/);
});

test('existing release and review controls stay in Approvals and check only after explicit request',()=>{
 const release=read('reality-chat-governed-release-v1.js');
 assert.match(workspace,/const decisions=node\('div','reality-chat-inline-decisions'\)/);
 assert.match(workspace,/decisions\.append\(releaseDecision,reviewDecision\)/);
 assert.match(workspace,/new CustomEvent\('reality:chat-release-requested',\{detail:\{check:true\}\}\)/);
 const last=css.lastIndexOf('@media(max-width:900px)');
 assert.ok(last>css.indexOf('.reality-chat-composer-controls,'));
 assert.match(css.slice(last),/\.reality-chat-composer-controls\{\s*display:flex!important/);
 assert.match(css.slice(last),/#realityChatInlineDecisions\{display:flex!important/);
 assert.match(workspace,/panels\.approvals\.append\(decisions\)/);
 assert.doesNotMatch(workspace,/composer(?:Controls)?\.append\(decisions\)/);
 const button=release.slice(release.indexOf("window.addEventListener('reality:chat-release-requested'"),
  release.indexOf("window.addEventListener('reality:maintenance-release-check-blocked'"));
 assert.match(button,/if\(!signed\(\)\)return;/);
 assert.match(button,/if\(event\.detail\?\.check===true&&!busy&&!packet&&!uncertain\)void prepareRelease\(\)/);
 assert.doesNotMatch(button,/\b(?:approve|delegate|activate)\s*\(/i,
  'the request listener may prepare evidence but cannot approve or activate');
 assert.doesNotThrow(()=>new Script(release));
});
