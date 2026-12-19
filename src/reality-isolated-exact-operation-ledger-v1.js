const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const phases=new Set(['claim','read','record']);
const recheckPhases=new Set(['recheck_claim','recheck_read','recheck_record','recheck_check_ready']);

// The queue transports identity only. The exact persisted observation and
// current evidence-only grant must be present in the Ledger; the worker has
// no API for writing observations, modifying releases, or extending scope.
export function bindIsolatedExactOperationLedger({config,auth,db,fetchImpl,now=Date.now}={}){
 const {owner,event,source_ref,receipt,scope_revision,attestation,expires_at}=config??{};
 const until=Date.parse(expires_at);
 const system=config?.source_system??'reality-release';
 const prefix='provider:'+system+':';
 if(!uuid.test(owner??'')||!uuid.test(event??'')||!sha.test(receipt??'')||!sha.test(scope_revision??'')||
  !/^[a-f0-9]{64}$/.test(attestation??'')||typeof source_ref!=='string'||
  !/^[a-z][a-z0-9-]{1,63}$/.test(system)||system==='google-calendar'||
  !source_ref.startsWith(prefix)||!/^[a-zA-Z0-9._:/-]{1,160}$/.test(source_ref.slice(prefix.length))||
  !Number.isFinite(until)||db?.strictSecrets!==true||db.url!==auth?.url||
  db.project!=='txqgqqievsttobujcsli'||auth?.url!=='https://'+db.project+'.supabase.co'||
  !db.secretKey||typeof fetchImpl!=='function')return null;
 return async(phase,payload)=>{
  const correction=payload?.kind==='VERIFIED_VERDICT_CORRECTION';
  const recheck=payload?.kind==='VERIFIER_RECHECK_CANDIDATE';
  const ready=phase==='recheck_ready';
  const standing=phase==='standing_recover'||phase==='standing_bind';
  if(until<=now()||
    (recheck || ready ? config.publish_verifier_rechecks!==true ||
     (recheck? !recheckPhases.has(phase):payload?.kind!=='EXTERNAL_BUSINESS_OBSERVATION') :
     standing?(system==='reality-release'||config.standing_capability_inquiry!==true||
      payload?.kind!=='EXTERNAL_BUSINESS_OBSERVATION') :
      !phases.has(phase)||(!correction&&payload?.kind!=='EXTERNAL_BUSINESS_OBSERVATION'))||
    payload.owner_id!==owner||payload.source_ref!==source_ref||
    (correction?(payload.affected_event_id!==event||!uuid.test(payload.event_id??'')||
     !sha.test(payload.evidence_receipt_sha256??'')):(payload.event_id!==event||payload.evidence_receipt_sha256!==receipt)))return null;
  const response=await fetchImpl(auth.url+'/rest/v1/rpc/reality_isolate_exact_release_observation_v1',{
   method:'POST',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(6500),
   headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
   body:JSON.stringify({p_capability:attestation,p_scope_revision:scope_revision,p_phase:phase,p_payload:payload})
  });
  if(!response?.ok)throw Error('ISOLATED_EXTERNAL_UNIVERSE_LEDGER_UNAVAILABLE');
  return response.json();
 };
}
