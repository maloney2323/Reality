// The same signed-in handler, not a grant for the legacy visitor session.
// No production use unless the private Chat and the app point at the same
// explicitly selected, non-test Supabase project and owner.
const testProjects=new Set(['txqgqqievsttobujcsli','hvkfreoagbrphwghjajw']);
const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
const canonical=value=>String(value??'').trim().replace(/\/$/,'');
export function productionOwnerChatBinding(env=process.env){
 const project=env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF,owner=env.REALITY_CHAT_PROVIDER_OWNER;
 const url='https://'+project+'.supabase.co';
 if(env.VERCEL_ENV!=='production'||!/^[a-z0-9]{20}$/.test(project??'')||
    testProjects.has(project)||!uuid.test(owner??'')||
    canonical(env.SUPABASE_URL)!==url||canonical(env.REALITY_PERSONAL_CHAT_SUPABASE_URL)!==url||
    !String(env.REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY??'').startsWith('sb_publishable_')||
    !String(env.SUPABASE_SECRET_KEY??'').startsWith('sb_secret_'))return null;
 return Object.freeze({owner,project,url,production:true});
}
export function permitsProductionChatRequest({method,query={},body,isDiscovery=false}={}){
 const keys=Object.keys(query??{});
 if(method==='GET'){
  if(keys.length===1&&query.list==='1')return true;
  if(keys.length===1&&uuid.test(query.conversation_id??''))return true;
  return keys.length===3&&query.reply_readback==='1'&&
   uuid.test(query.conversation_id??'')&&uuid.test(query.request_id??'');
 }
 return method==='POST'&&isDiscovery===false&&keys.length===0&&body&&
  Object.keys(body).sort().join(',')==='conversation_id,message,request_id'&&
  uuid.test(body.conversation_id??'')&&uuid.test(body.request_id??'')&&typeof body.message==='string';
}
