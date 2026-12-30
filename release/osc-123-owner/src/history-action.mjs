import {decisionStore} from './action.mjs';
const digest=x=>typeof x==='string'&&/^sha256:[a-f0-9]{64}$/.test(x);
const uuid=x=>typeof x==='string'&&/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(x);
const fail=http=>({http,body:{ok:false}});
const ok=decision=>({http:200,body:{ok:true,decision}});
const fields=['receipt','review_status','confidence_label','disposition_scope'];
export async function historyAction({req,session,env=process.env,fetchImpl=fetch}){
 try{
  decisionStore({session,env}); // Same deployment, project, authenticated owner and publishable key checks.
  const h=req.headers,b=req.body;
  if(h.host!==env.VERCEL_URL||!/^reality-[a-z0-9-]+-maloney2323-5310s-projects\.vercel\.app$/.test(h.host)||
     h['sec-fetch-site']!=='same-origin'||h.origin!=='https://'+h.host||!/^application\/json(;|$)/i.test(h['content-type'])||
     req.method!=='POST'||req.query?.osc_history!=='1'||Object.keys(req.query).length!==1||
     !['inspect','approve','revoke'].includes(b?.action))return fail(403);
  const {action,id,fingerprint,seconds}=b;
  if(Object.keys(b).sort().join()!==({inspect:'action,seconds',approve:'action,fingerprint,id,seconds',revoke:'action,id'})[action]||
     (action!=='inspect'&&!uuid(id))||(action==='approve'&&!digest(fingerprint))||
     (action!=='revoke'&&(!Number.isSafeInteger(seconds)||seconds<1||seconds>7200)))return fail(400);
  async function rpc(name,args){
   const r=await fetchImpl(session.config.url+'/rest/v1/rpc/'+name,{method:'POST',cache:'no-store',redirect:'error',
    signal:AbortSignal.timeout(5000),headers:{authorization:'Bearer '+session.access_token,apikey:session.config.key,
    'content-type':'application/json'},body:JSON.stringify(args)});
   if(!r.ok)throw Error('RPC_HELD');
   return r.json();
  }
  const call=(p_request,p_action,p_fingerprint=null)=>rpc('reality_history_decision120',
   {p_action,p_request,p_fingerprint,p_seconds:seconds??null});
  if(action==='revoke'){
   const r=await call(id,'revoke');
   return r?.revoked===true?ok({id,state:'REVOKED'}):fail(409);
  }
  const row=await rpc('reality_history_status121',{});
  if(!row)return action==='inspect'?ok(null):fail(409);
  const {state,deadline,checked,receipts,worker,purpose,permit_until}=row;
  if(!uuid(row.id)||!Number.isFinite(Date.parse(checked))||!Number.isFinite(Date.parse(deadline))||
    worker!=='reality_osc_history_worker'||purpose!=='HISTORICAL_PPF_METADATA_ONCE'||
    !Array.isArray(receipts)||receipts.length<2||!receipts.every(digest)||new Set(receipts).size!==receipts.length)return fail(409);
  const meta={id:row.id,state,deadline,checked,receipts,worker,permit_until};
  if(state!=='PENDING')return action==='inspect'&&['APPROVED','ACTIVE','REVOKED','EXPIRED'].includes(state)?ok(meta):fail(409);
  const x=await call(row.id,'inspect'),s=x?.scope;
  if(!digest(x?.fingerprint)||s?.owner!==session.user_id||s.request!==row.id||!uuid(s.session)||
    s.worker!==worker||s.purpose!==purpose||s.seconds!==seconds||
    JSON.stringify(s.fields)!==JSON.stringify(fields)||JSON.stringify(s.receipts)!==JSON.stringify(receipts)||
    !['provider_calls','dispatch','publication','learning'].every(k=>s[k]===false)||
    !(Date.parse(deadline)>Date.parse(checked))||!Number.isFinite(s.request_until_epoch)||
    Math.abs(s.request_until_epoch*1000-Date.parse(deadline))>=1)return fail(409);
  if(action==='inspect')return ok({...meta,seconds,fields,fingerprint:x.fingerprint});
  if(row.id!==id||x.fingerprint!==fingerprint)return fail(409);
  const r=await call(id,'approve',fingerprint);
  if(r?.approved!==id||r.login_enabled!==false||!(Date.parse(r.expires)>Date.parse(checked)&&Date.parse(r.expires)<=Date.parse(deadline)))return fail(409);
  return ok({...meta,state:'APPROVED',permit_until:r.expires});
 }catch{return fail(503)}
}
