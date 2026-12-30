import {productionOwnerChatBinding} from './reality-production-chat-binding.mjs';
// Preview-only server-side Supabase Auth. No provider secrets reach client or LLM.
import crypto from 'node:crypto';
export const CHAT_COOKIE='reality_private_chat';
function fail(code,status=401){const e=new Error(code);e.status=status;throw e}
export function privateChatConfig(env=process.env,{allowProduction=false}={}){
 if(env.VERCEL_ENV!=='preview'&&!(allowProduction&&productionOwnerChatBinding(env)))fail('PRIVATE_CHAT_DEPLOYMENT_NOT_BOUND',404);
 const ref=String(env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF||'');
 let url;try{url=new URL(String(env.REALITY_PERSONAL_CHAT_SUPABASE_URL||''))}catch{fail('CHAT_SUPABASE_URL_REQUIRED',503)}
 if(!/^[a-z0-9]{20}$/.test(ref)||url.origin!=='https://'+ref+'.supabase.co'||
    url.pathname!=='/'||url.search||url.hash)fail('CHAT_DATABASE_PROJECT_MISMATCH',503);
 const key=String(env.REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY||'');
 const seal=String(env.REALITY_CHAT_RECEIPT_HMAC_KEY||'');
 if(!key.startsWith('sb_publishable_')||seal.length<16)fail('CHAT_AUTH_CONFIG_MISSING',503);
 return {url:url.origin,key,seal};
}
function aesKey(secret){return crypto.createHash('sha256').update('reality-private-chat-v1:'+secret).digest()}
function encrypt(state,secret){
 const iv=crypto.randomBytes(12),cipher=crypto.createCipheriv('aes-256-gcm',aesKey(secret),iv);
 const payload=Buffer.concat([cipher.update(JSON.stringify(state),'utf8'),cipher.final()]);
 return Buffer.concat([iv,cipher.getAuthTag(),payload]).toString('base64url');
}
function decrypt(value,secret){
 try{
  const b=Buffer.from(String(value||''),'base64url');
  if(b.length<30||b.length>5500)throw Error('SIZE');
  const d=crypto.createDecipheriv('aes-256-gcm',aesKey(secret),b.subarray(0,12));
  d.setAuthTag(b.subarray(12,28));
  return JSON.parse(Buffer.concat([d.update(b.subarray(28)),d.final()]).toString('utf8'));
 }catch{return null}
}
function tokenCookie(req){
 const item=String(req.headers?.cookie||'').split(';').map(x=>x.trim()).find(x=>x.startsWith(CHAT_COOKIE+'='));
 if(!item)return null;try{return decodeURIComponent(item.slice(CHAT_COOKIE.length+1))}catch{return null}
}
function setCookie(res,state,secret){
 const value=encrypt(state,secret);
 if(value.length>3850)fail('CHAT_SESSION_COOKIE_TOO_LARGE',503);
 res.setHeader('Set-Cookie',CHAT_COOKIE+'='+encodeURIComponent(value)+'; Path=/api/reality; Secure; HttpOnly; SameSite=Lax; Max-Age=2592000');
 res.setHeader('Cache-Control','no-store');
}
export function clearChatCookie(res){
 res.setHeader('Set-Cookie',CHAT_COOKIE+'=; Path=/api/reality; Secure; HttpOnly; SameSite=Lax; Max-Age=0');
 res.setHeader('Cache-Control','no-store');
}
async function provider(config,route,{method='GET',body,token,fetchImpl=fetch}={}){
 let response;
 try{
  // Bound EACH external auth call so a slow Supabase dependency cannot leave
  // Reality's full mobile shell indefinitely stuck on "Checking session".
  response=await fetchImpl(config.url+'/auth/v1/'+route,{
   method,headers:{apikey:config.key,...(token?{authorization:'Bearer '+token}:{}),
    ...(body?{'content-type':'application/json'}:{})},
   ...(body?{body:JSON.stringify(body)}:{}),
   // Supabase Auth has produced provider-side 504s and >11-second user
   // readbacks. Allow a bounded recovery window without trusting a cookie
   // alone. Keep a fail-closed identity
   // read; NEVER infer session validity from a signed cookie alone.
   signal:AbortSignal.timeout(16500),
  });
  return {ok:response.ok,status:response.status,
   body:await response.json().catch(()=>null)};
 }catch{
  // Provider timeouts are retryable connectivity failures. NEVER clear a
  // previously sealed cookie based only on an unavailable provider.
  fail('CHAT_AUTH_PROVIDER_TEMPORARILY_UNAVAILABLE',503);
 }
}
export function assertSameOrigin(req){
 const origin=req.headers?.origin,host=req.headers?.host;
 if(origin){
  let source;try{source=new URL(origin)}catch{fail('CROSS_ORIGIN_CHAT_REQUEST_REJECTED',403)}
  if(typeof host!=='string'||source.host!==host||source.protocol!=='https:')fail('CROSS_ORIGIN_CHAT_REQUEST_REJECTED',403);
 }
}
export async function loginChat(req,res,{fetchImpl=fetch,env=process.env,allowProduction=false}={}){
 assertSameOrigin(req);
 const c=privateChatConfig(env,{allowProduction});
 const email=String(req.body?.email||'').trim(),password=req.body?.password;
 if(!email||email.length>254||typeof password!=='string'||password.length<1||password.length>1024)
  fail('CHAT_EMAIL_PASSWORD_REQUIRED',400);
 const signed=await provider(c,'token?grant_type=password',{method:'POST',body:{email,password},fetchImpl});
 // An overloaded Supabase Auth database can return 500/504 for a perfectly
 // correct password. Never turn a provider outage into "wrong password".
 if(!signed.ok){
  if(signed.status===429)fail('CHAT_AUTH_RATE_LIMITED',429);
  if(signed.status>=500)fail('CHAT_AUTH_PROVIDER_TEMPORARILY_UNAVAILABLE',503);
  if([400,401].includes(signed.status))fail('CHAT_LOGIN_FAILED',401);
  fail('CHAT_AUTH_PROVIDER_RESPONSE_UNVERIFIED',503);
 }
 if(typeof signed.body?.access_token!=='string'||
    typeof signed.body?.refresh_token!=='string')
  fail('CHAT_AUTH_PROVIDER_RESPONSE_UNVERIFIED',503);
 // The password grant is a direct, server-side response from the pinned
 // Auth project. It already returns the authenticated user with the tokens.
 // Avoid a redundant network lookup before issuing the sealed session.
 // Existing session reads and work/approval checks still verify live identity.
 let userId;
 if(Object.hasOwn(signed.body,'user')){
  userId=signed.body.user?.id;
  if(typeof userId!=='string'||!/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(userId))
   fail('CHAT_LOGIN_IDENTITY_UNVERIFIED',503);
 }else{
  // A legacy grant without a user must independently verify identity.
  const user=await provider(c,'user',{token:signed.body.access_token,fetchImpl});
  if(!user.ok){
   if(user.status===429||user.status>=500)
    fail('CHAT_AUTH_PROVIDER_TEMPORARILY_UNAVAILABLE',503);
   fail('CHAT_LOGIN_IDENTITY_UNVERIFIED',503);
  }
  userId=user.body?.id;
  if(typeof userId!=='string'||!userId)fail('CHAT_LOGIN_IDENTITY_UNVERIFIED',503);
 }
 if(env.VERCEL_ENV==='preview'&&userId!==env.REALITY_CHAT_PROVIDER_OWNER)fail('CHAT_OWNER_SCOPE_REQUIRED',403);
 if(env.VERCEL_ENV==='production'&&userId!==productionOwnerChatBinding(env)?.owner)fail('CHAT_OWNER_SCOPE_REQUIRED',403);
 const now=Date.now();
 setCookie(res,{access:signed.body.access_token,refresh:signed.body.refresh_token,
  expires:now+Math.min(86400,Number(signed.body.expires_in)||3600)*1000},c.seal);
 return {authenticated:true,user_id:userId};
}
// Only Supabase Auth's verified passkey assertion may supply these new tokens.
// Never accept credentials or user claims directly from a browser as session proof.
export async function establishVerifiedPasskeySession(res,signed,{fetchImpl=fetch,env=process.env}={}){
 const c=privateChatConfig(env);
 if(typeof signed?.access_token!=='string'||typeof signed?.refresh_token!=='string'||
    signed.access_token.length<20||signed.refresh_token.length<16)
  fail('PASSKEY_SESSION_TOKENS_REQUIRED',503);
 const user=await provider(c,'user',{token:signed.access_token,fetchImpl});
 if(!user.ok||typeof user.body?.id!=='string'||!user.body.id)
  fail('PASSKEY_SESSION_IDENTITY_UNVERIFIED',503);
 const seconds=Number(signed.expires_in);
 if(!Number.isFinite(seconds)||seconds<=0)fail('PASSKEY_SESSION_EXPIRY_INVALID',503);
 setCookie(res,{access:signed.access_token,refresh:signed.refresh_token,
  expires:Date.now()+Math.min(86400,seconds)*1000},c.seal);
 return {user_id:user.body.id};
}

export async function authenticatedChatSession(req,res,{fetchImpl=fetch,env=process.env,allowProduction=false}={}){
 const c=privateChatConfig(env,{allowProduction});
 const state=decrypt(tokenCookie(req),c.seal);
 if(!state||typeof state.access!=='string'||typeof state.refresh!=='string'||
   !Number.isFinite(state.expires))return null;
 let token=state.access,refresh=state.refresh,expires=state.expires;
 const needsRefresh=expires<=Date.now()+60000;
 if(needsRefresh){
  const next=await provider(c,'token?grant_type=refresh_token',
   {method:'POST',body:{refresh_token:refresh},fetchImpl});
  // Retryable provider errors must not destroy an existing signed-in cookie.
   if(!next.ok&&(next.status===429||next.status>=500))
    fail('CHAT_AUTH_PROVIDER_TEMPORARILY_UNAVAILABLE',503);
   if(!next.ok){clearChatCookie(res);return null}
   if(!next.body?.access_token||!next.body?.refresh_token)
    fail('CHAT_AUTH_REFRESH_RESPONSE_UNVERIFIED',503);
  token=next.body.access_token;refresh=next.body.refresh_token;
  expires=Date.now()+Math.min(86400,Number(next.body.expires_in)||3600)*1000;
 }
 const user=await provider(c,'user',{token,fetchImpl});
 if(!user.ok&&(user.status===429||user.status>=500))
   fail('CHAT_AUTH_PROVIDER_TEMPORARILY_UNAVAILABLE',503);
  if(!user.ok){clearChatCookie(res);return null}
  if(!user.body?.id)fail('CHAT_AUTH_USER_READBACK_UNVERIFIED',503);
 if(env.VERCEL_ENV==='preview'&&user.body.id!==env.REALITY_CHAT_PROVIDER_OWNER)fail('CHAT_OWNER_SCOPE_REQUIRED',403);
 if(env.VERCEL_ENV==='production'&&user.body.id!==productionOwnerChatBinding(env)?.owner)fail('CHAT_OWNER_SCOPE_REQUIRED',403);
 // A rotated token is not a persistent Chat identity until live owner readback succeeds.
 if(needsRefresh)setCookie(res,{access:token,refresh,expires},c.seal);
 return {user_id:user.body.id,access_token:token,config:c};
}
export async function logoutChat(req,res,{fetchImpl=fetch,env=process.env,allowProduction=false}={}){
 assertSameOrigin(req);
 let session=null;try{session=await authenticatedChatSession(req,res,{fetchImpl,env,allowProduction})}catch{}
 if(session)await provider(session.config,'logout',{method:'POST',token:session.access_token,fetchImpl}).catch(()=>null);
 clearChatCookie(res);
 return {authenticated:false};
}
