// Bind one lane inside that lane's own server process. connect is the
// existing operator-configured TLS Postgres client for the isolated project,
// not a provider selected by a request. No tokens are accepted here.
export const OSC_PROJECT='txqgqqievsttobujcsli';
const spec=(name,...args)=>Object.freeze({name,args});
const rules=Object.freeze({
 trigger:{
  login:'reality_osc_trigger_runtime',
  calls:[
   spec('reality_osc_ingest_verified_wake_v1',['grant_id','uuid'],['s','jsonb'],['projection_argument','jsonb']),
   spec('reality_osc_read_exact_approval_observation_v1',['p','jsonb'])
  ]
 },
 worker:{
  login:'reality_osc_worker_runtime',
  calls:[
   spec('reality_osc_exact_advisory_ledger_v1',['p_phase','text'],['p','jsonb']),
   spec('reality_osc_publish_exact_chat_pointer_v1',['p','jsonb']),
   spec('reality_osc_issuer_bind_exact_quote_v1',['p','jsonb'])
  ]
 },
 issuer:{
  login:'reality_osc_issuer_runtime',
  calls:[
   spec('reality_osc_chat_exact_card_v1',['owner_id','uuid'],['channel_id','uuid'],['request_id','uuid']),
   spec('reality_osc_chat_confirm_exact_cap_v1',['p','jsonb']),
   spec('reality_osc_list_exact_chat_pointers_v1',['p_owner','uuid'],['p_channel','uuid']),
   spec('reality_osc_list_current_conversation_v1',['p_owner','uuid'],['p_channel','uuid']),
   spec('reality_osc_issuer_register_read_grant_v1',['p','jsonb']),
   spec('reality_osc_issuer_revoke_exact_v1',['p_kind','text'],['p_id','text'])
  ]
 },
 releaseVerifier:{
  login:'reality_osc_verifier_runtime',
  calls:[
   spec('reality_prepare_standalone_osc_install_v1',['p','jsonb']),
   spec('reality_verify_standalone_osc_install_v1',['p_request','uuid'],['p_claim','uuid'],['p_proof','jsonb'])
  ]
 }
});
const phases=new Set(['scope','projection','read_advisory','append_advisory','prepare_reasoning','read_permit','reserve','record_response','check_invocation']);
const findRule=lane=>Object.hasOwn(rules,lane)?rules[lane]:null;

export function bindOscRuntimePrincipal({lane,project,connect}={}){
 const cfg=findRule(lane);
 if(project!==OSC_PROJECT||!cfg||typeof connect!=='function')throw Error('OSC_EXACT_RUNTIME_BINDING_REQUIRED');
 return async (operation,input)=>{
  const rpc=cfg.calls.find(x=>x.name===operation);
  if(!rpc||!input||Object.keys(input).length!==rpc.args.length||rpc.args.some(([k])=>!Object.hasOwn(input,k)))
   throw Error('OSC_RUNTIME_OPERATION_NOT_ADMITTED');
  if(operation==='reality_osc_exact_advisory_ledger_v1'&&!phases.has(input.p_phase))
   throw Error('OSC_RUNTIME_OPERATION_NOT_ADMITTED');
  const values=rpc.args.map(([k,type])=>type==='jsonb'?JSON.stringify(input[k]):input[k]);
  if(values.some(v=>typeof v!=='string'))throw Error('OSC_RUNTIME_ARGUMENT_INVALID');
  const client=await connect();
  try{
   // Probe and invoke on one checked-out connection. Both identities
   // must match; a superuser that only SET ROLEs still fails the check.
   const proof=await client.query('select session_user::text login, current_user::text effective');
   const row=proof?.rows?.length===1?proof.rows[0]:null;
   if(row?.login!==cfg.login||row?.effective!==cfg.login)throw Error('OSC_RUNTIME_DATABASE_IDENTITY_MISMATCH');
   const args=rpc.args.map(([,type],i)=>'$'+(i+1)+'::'+type).join(',');
   const result=await client.query('select public.'+rpc.name+'('+args+') as result',values);
   if(result?.rows?.length!==1)throw Error('OSC_RUNTIME_OUTCOME_UNCERTAIN_NO_REPLAY');
   return result.rows[0].result;
  }finally{await client.release();}
 };
}
