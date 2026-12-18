import assert from 'node:assert/strict';
import {test} from 'node:test';
import handler from '../api/reality/personal-session.js';

const id='2f65f5d3-85c6-410c-8232-62cc7e67ac41';
const root='https://abcdefghijklmnopqrst.supabase.co';
const valid={access_token:'server-issued-test-access-token',refresh_token:'server-issued-test-refresh-token',expires_in:3600};
const host='reality-preview.example';
const payload={email:'owner@example.test',password:'test-password',user:{id:'browser-provided-identity'}};
const setup={VERCEL_ENV:'preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'abcdefghijklmnopqrst',REALITY_PERSONAL_CHAT_SUPABASE_URL:root,REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_test',REALITY_CHAT_RECEIPT_HMAC_KEY:'fixture-not-a-real-secret-invalid-outside-test'};

function response(){
 const headers=new Map();
 return {headers,code:null,body:null,setHeader(k,v){headers.set(k,v);return this},status(code){this.code=code;return this},json(body){this.body=body;return this}};
}
async function run(fn){
 const oldEnv=Object.fromEntries(Object.keys(setup).map(key=>[key,process.env[key]])), oldFetch=globalThis.fetch;
 const calls=[];
 Object.assign(process.env,setup);
 try{
  await fn({calls,setFetch(fn){globalThis.fetch=async(url,opts)=>{calls.push([url,opts.method]);return fn(url,opts)}},post:()=>handler({method:'POST',headers:{host,origin:'https://'+host,'content-type':'application/json'},body:payload},response()),get:(cookie)=>handler({method:'GET',headers:{host,cookie}},response())});
 }finally{
  globalThis.fetch=oldFetch;
  for(const [k,v] of Object.entries(oldEnv))if(v===undefined)delete process.env[k];else process.env[k]=v;
 }
}
const reply=(obj,status=200)=>Response.json(obj,{status});

test('password sign-in sets a secure session after one verified provider call',()=>run(async ({setFetch,post,calls})=>{
 setFetch((url)=>{assert.equal(url,root+'/auth/v1/token?grant_type=password');return reply({...valid,user:{id}})});
 const r=await post();
 assert.equal(r.code,200);
 assert.deepEqual(r.body,{authenticated:true,user_id:id});
 assert.equal(r.headers.get('Cache-Control'),'no-store');
 assert.match(r.headers.get('Set-Cookie'),/^reality_private_chat=[^;]+; Path=\/api\/reality; Secure; HttpOnly; SameSite=Lax;/);
 assert.equal(calls.length,1);
}));
test('provider 504 does not establish a session or send a second password request',()=>run(async ({setFetch,post,calls})=>{
 setFetch(()=>reply({},504));
 const r=await post();
 assert.equal(r.code,503);
 assert.equal(r.body.error,'CHAT_AUTH_PROVIDER_TEMPORARILY_UNAVAILABLE');
 assert.equal(r.headers.has('Set-Cookie'),false);
 assert.equal(calls.length,1);
}));
test('malformed provider identity does not authenticate the request',()=>run(async ({setFetch,post,calls})=>{
 setFetch(()=>reply({...valid,user:{id:'malformed'}}));
 const r=await post();
 assert.equal(r.code,503);
 assert.equal(r.body.error,'CHAT_LOGIN_IDENTITY_UNVERIFIED');
 assert.equal(r.headers.has('Set-Cookie'),false);
 assert.equal(calls.length,1);
}));
test('legacy grant without user verifies independently before setting a cookie',()=>run(async ({setFetch,post,calls})=>{
 setFetch(url=>url.endsWith('grant_type=password')?reply(valid):reply({id}));
 const r=await post();
 assert.equal(r.code,200);
 assert.equal(r.body.user_id,id);
 assert.deepEqual(calls.map(x=>x[0]),[root+'/auth/v1/token?grant_type=password',root+'/auth/v1/user']);
}));
test('existing sessions still require live identity, even after successful fresh login',()=>run(async ({setFetch,post,get,calls})=>{
 setFetch(url=>url.endsWith('grant_type=password')?reply({...valid,user:{id}}):reply({},401));
 const r=await post();
 const s=await get(r.headers.get('Set-Cookie').split(';')[0]);
 assert.equal(s.code,200);
 assert.deepEqual(s.body,{authenticated:false});
 assert.match(s.headers.get('Set-Cookie'),/Max-Age=0/);
 assert.equal(calls.at(-1)[0],root+'/auth/v1/user');
}));
