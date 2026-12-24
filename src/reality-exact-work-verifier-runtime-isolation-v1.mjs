// Refuse to start Work verification on ordinary Preview or if a shared
// admin/provider secret was linked into the verifier environment by mistake.
export function isIsolatedWorkVerifierRuntime(env,expectedDeploy){
 if(env?.VERCEL_ENV!=='preview'||env?.VERCEL_TARGET_ENV!=='reality-verifier'||
  typeof expectedDeploy!=='string'||!/^dpl_[A-Za-z0-9]{8,96}$/.test(expectedDeploy)||
  env?.VERCEL_DEPLOYMENT_ID!==expectedDeploy)return false;
 for(const [key,value] of Object.entries(env)){
  if(typeof value!=='string'||!value)continue;
  if(/(?:SUPABASE|POSTGRES|DATABASE).*(?:SERVICE_ROLE|SECRET|PASSWORD|ACCESS_TOKEN|(?:DIRECT|POOLER)?_URL)/i.test(key) ||
     /^(?:DATABASE_URL|POSTGRES_URL|OPENAI_API_KEY|REALITY_CHAT_RECEIPT_HMAC_KEY|REALITY_UNIVERSE_PERSISTENCE_KEY)$/i.test(key)){
   if(key!=='REALITY_WORK_VERIFIER_SUPABASE_URL')return false;
  }
 }
 return true;
}
