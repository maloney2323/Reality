// Pass only the result of authenticatedChatSession. Keep tokens out of browser responses.
const base='https://txqgqqievsttobujcsli.supabase.co';
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const digest=/^sha256:[a-f0-9]{64}$/;
const okId=id=>typeof id==='string'&&uuid.test(id);
const deny=(http=404)=>({http,body:{ok:false}});
const states=['AWAITING_OWNER','APPROVED_PENDING_ISSUER','ACTIVE','REVOKED'];
export function decisionStore({session,env=process.env,fetchImpl=fetch}){
 const deployment=env.VERCEL_DEPLOYMENT_ID;
 if(env.VERCEL_ENV!=='preview'||!['preview',undefined].includes(env.VERCEL_TARGET_ENV)||env.VERCEL_PROJECT_ID!=='prj_5A3b0WG9IuvzyEUBw9tD9v8jcha8'||
 !/^dpl_[A-Za-z0-9]{8,96}$/.test(deployment??'')||!okId(session?.user_id)||env.REALITY_CHAT_PROVIDER_OWNER!==session.user_id||
 session.config?.url!==base||!session.config?.key?.startsWith('sb_publishable_')||!session.access_token)throw Error('OWNER_SESSION_REQUIRED');
 return true;
}
