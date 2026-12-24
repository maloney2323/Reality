// No credentials here. All provider records and attestation must be obtained by
// the independent release verifier; never accept these fields from a workflow input.
const repo='maloney2323/Reality';
const refPattern='refs/heads/osc-bootstrap-lock/*';
const hash=/^sha256:[0-9a-f]{64}$/;
const exact=(o,k)=>o&&typeof o==='object'&&!Array.isArray(o)&&
 Object.keys(o).sort().join('|')===[...k].sort().join('|');
const positive=x=>Number.isSafeInteger(x)&&x>0;
const ruleOK=(r,types)=>r?.source===repo&&r.source_type==='Repository'&&r.target==='branch'&&
 r.enforcement==='active'&&r.conditions?.ref_name?.include?.length===1&&
 r.conditions.ref_name.include[0]===refPattern&&Array.isArray(r.conditions.ref_name.exclude)&&
 r.conditions.ref_name.exclude.length===0&&Array.isArray(r.rules)&&r.rules.length===types.length&&
 types.every(type=>r.rules.some(x=>x.type===type))&&Array.isArray(r.bypass_actors);
const reject=status=>Object.freeze({status,eligible:false,installation_authorized:false});
export function verifyOscWriterBeforeBypass({registration,installation,repositories,creationRule,immutabilityRule,
 isolationEvidence,now=Date.now()}={}){
 if(!positive(registration?.id)||!positive(installation?.id)||installation?.app_id!==registration.id||
    registration?.owner?.login!=='maloney2323'||registration?.public!==false||
    installation?.account?.login!=='maloney2323'||installation?.repository_selection!=='selected'||
    installation?.suspended_at!==null||!Array.isArray(repositories)||repositories.length!==1||
    repositories[0]?.full_name!==repo||
    ![registration.permissions,installation.permissions].every(p=>
      exact(p,['contents','metadata'])&&p.contents==='write'&&p.metadata==='read'))
  return reject('OSC_DEDICATED_APP_REGISTRATION_OR_SCOPE_UNVERIFIED');
 if(!ruleOK(creationRule,['creation'])||!ruleOK(immutabilityRule,['update','deletion'])||
    creationRule.id===immutabilityRule.id||immutabilityRule.bypass_actors.length!==0)
  return reject('OSC_IMMUTABILITY_OR_CREATION_RULE_UNVERIFIED');
 // Before adding the app, the actual production creation rule remains closed.
 if(creationRule.bypass_actors.length!==0)return reject('OSC_CREATION_BYPASS_NOT_EMPTY');
 const e=isolationEvidence;
 if(e?.verdict!=='INDEPENDENTLY_VERIFIED_CREATION_ONLY_IN_DRY_RUN'||e.appId!==registration.id||
    e.installationId!==installation.id||e.repository!==repo||!hash.test(e.receipt??'')||
    !Number.isSafeInteger(e.expiresAt)||e.expiresAt<=now||
    !positive(e.verifierId)||e.verifierId===e.writerServiceId||!positive(e.writerServiceId)||
    e.tokenExposedToRunner!==false||e.tokenExposedToDot!==false||
    e.dryRunCreatesOnlyExactRef!==true||e.noUpdatesOrDeletes!==true||
    e.offScopeWritesDenied!==true||e.noOperationalCredentials!==true)
  return reject('OSC_EVIDENCED_WRITER_CONFINEMENT_REQUIRED');
 return Object.freeze({status:'OSC_ELIGIBLE_TO_REQUEST_SEPARATE_CREATION_BYPASS_REVIEW',
  eligible:true,appId:registration.id,installationId:installation.id,ruleId:creationRule.id,
  independentReceipt:e.receipt,installation_authorized:false});
}
