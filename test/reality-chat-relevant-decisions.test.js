import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
const source=file=>readFileSync(new URL('../'+file,import.meta.url),'utf8');
test('only actionable reviews request decisions, failures clear stale approvals',async()=>{
 const ids={};
 function el(){
  return {style:{},set id(id){ids[id]=this;this.key=id},get id(){return this.key},
   append(n){n.parentNode=this},replaceChildren(){},querySelector(){return title},
   setAttribute(){},addEventListener(){}};
 }
 const title=el();
 el().id='privateTranscript';el().id='realityChatPanelProof';
 const document={readyState:'loading',getElementById:id=>ids[id],createElement:el,addEventListener(){}};
 const sha='a'.repeat(40);
 const d={ok:true,status:'GENERALIZED_VERIFIED_ORIGINAL_INSTALL_REVIEW',original_work_id:'work:'+'b'.repeat(32),
  source_ref:'https://github.com/maloney2323/Reality/issues/188',candidate_artifact_sha256:'sha256:'+'b'.repeat(64),
  candidate_commit_sha:sha,expected_preinstall_blob_sha:sha,expected_installed_blob_sha:sha,
  independent_frozen_run_id:12345,integrated_test_run_id:12346,production_changed:false,
  owner_approval_ready:true,installation_authorized:false,original_job_completed:false,
  owner_approval_action_available:true,attempt_id:'11111111-1111-1111-1111-111111111111',
  phase:'READY_FOR_EXACT_OWNER_APPROVAL',isolated_github_write_verified:true,
  preview_auto_deploy_verified:true,same_original_execution_and_settlement_contract_verified:true,
  approval_receipt_id:null,approval_action_endpoint:'/api/reality/generalized-owner-install-approval'};
 let response;
 const refresh=runInNewContext(source('reality-generalized-install-review-ui-v1.js')+';refresh',
  {document,window:{addEventListener(){}},fetch:async()=>{if(!response)throw Error();return response}});
 for(const bad of [null,{ok:false,json:async()=>null},{ok:true,json:async()=>({})},{status:401}]){
  response={ok:true,json:async()=>d};await refresh();
  assert.equal(ids.generalizedOriginalInstallApproveExactButton.hidden,false);
  assert.match(title.textContent,/decision is needed/);
  response=bad;await refresh();
  assert.equal(ids.generalizedOriginalInstallReviewPanel.hidden,true);
  assert.equal(ids.generalizedOriginalInstallApproveExactButton.disabled,true);
  assert.equal(ids.generalizedOriginalRecoveryApproveButton.disabled,true);
  assert.equal(ids.generalizedInstallReadbackNotice.hidden,bad?.status===401);
 }
 response={ok:true,json:async()=>({...d,preview_auto_deploy_verified:false})};
 await refresh();assert.doesNotMatch(title.textContent,/decision is needed/);
 assert.equal(ids.generalizedOriginalInstallApproveExactButton.hidden,true);
});
test('discovery details stay in Work until there is an advisory',()=>{
 const script=source('reality-chat-operational-incident-briefing-v1.js');
 const discovery={},host=()=>({append(n){n.parentNode=this}}),thread=host(),work=host();
 const place=runInNewContext(script.match(/function placeDiscovery[^]*?\n \}/)[0]+';placeDiscovery',
  {discovery,thread,document:{getElementById:()=>work}});
 place(false);assert.equal(discovery.parentNode,work);
 place(true);assert.equal(discovery.parentNode,thread);
});
