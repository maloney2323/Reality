// Test-only external provider, bound to loopback. No Reality imports,
// recovery decisions, model, scheduling, or authority issuance.
import {DatabaseSync} from 'node:sqlite';
import {createServer} from 'node:http';
import {createHash,generateKeyPairSync,randomBytes,sign} from 'node:crypto';
const hash=x=>'sha256:'+createHash('sha256').update(x).digest('hex');
const keys=['provider_id','owner_id','shift_id','original_work_id','reservation_receipt_sha256','effect_id','attempt_nonce','payload_sha256'];
const receiptKeys=['schema',...keys,'challenge','state','sequence','effect_count','committed_attempt_nonce','observed_at'];
const encode=r=>JSON.stringify(receiptKeys.map(k=>r[k]));
const uuid=/^[a-f0-9]{8}-[a-f0-9]{4}-[1-8][a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/;
export async function createTransactionalProviderFixture({databasePath,scopes=[],injectFault=()=>null,keyPair=generateKeyPairSync('ed25519'),roleCredentials=null,port=0}={}){
 const roles=['execute','inspect','fence','register'];
 if(!Number.isInteger(port)||port<0||port>65535||keyPair?.privateKey?.asymmetricKeyType!=='ed25519'||keyPair?.publicKey?.asymmetricKeyType!=='ed25519'||
  (roleCredentials!==null&&(Object.keys(roleCredentials).sort().join(',')!==[...roles].sort().join(',')||
   roles.some(k=>!/^[a-f0-9]{64}$/.test(roleCredentials[k]||''))||
   new Set(roles.map(k=>roleCredentials[k])).size!==roles.length)))throw Error('FIXTURE_STABLE_ROLE_CONFIGURATION_INVALID');
 if(!databasePath||typeof injectFault!=='function')throw Error('FIXTURE_DATABASE_REQUIRED');
 const db=new DatabaseSync(databasePath);
 db.exec(`PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL;
 CREATE TABLE IF NOT EXISTS effects(effect_id TEXT PRIMARY KEY,payload_hash TEXT NOT NULL,attempt_nonce TEXT NOT NULL UNIQUE);
 CREATE TABLE IF NOT EXISTS attempts(nonce TEXT PRIMARY KEY,scope_json TEXT NOT NULL,effect_id TEXT NOT NULL,state TEXT NOT NULL CHECK(state IN ('OPEN','COMMITTED','FENCED_UNCOMMITTED')),sequence INTEGER NOT NULL);
 CREATE TABLE IF NOT EXISTS clock(id INTEGER PRIMARY KEY CHECK(id=1),seq INTEGER NOT NULL);
 INSERT OR IGNORE INTO clock VALUES(1,0);`);
 const tx=fn=>{db.exec('BEGIN IMMEDIATE');try{const v=fn();db.exec('COMMIT');return v}catch(e){db.exec('ROLLBACK');throw e}};
 const row=nonce=>db.prepare('SELECT * FROM attempts WHERE nonce=?').get(nonce);
 const effect=id=>db.prepare('SELECT * FROM effects WHERE effect_id=?').get(id);
 const advance=()=>Number(db.prepare('UPDATE clock SET seq=seq+1 WHERE id=1 RETURNING seq').get().seq);
 for(const scope of scopes){
  if(!uuid.test(scope.attempt_nonce||'')||!uuid.test(scope.effect_id||'')||keys.some(k=>typeof scope[k]!=='string'))throw Error('FIXTURE_SCOPE_INVALID');
  const canonical=JSON.stringify(Object.fromEntries(keys.map(k=>[k,scope[k]])));
  tx(()=>{const existing=row(scope.attempt_nonce);
   if(existing&&existing.scope_json!==canonical)throw Error('FIXTURE_NONCE_SCOPE_CONFLICT');
   const prior=db.prepare('SELECT scope_json FROM attempts WHERE effect_id=? LIMIT 1').get(scope.effect_id);
   if(prior&&keys.filter(k=>k!=='attempt_nonce').some(k=>JSON.parse(prior.scope_json)[k]!==scope[k]))throw Error('FIXTURE_LOGICAL_EFFECT_SCOPE_CONFLICT');
   if(!existing)db.prepare("INSERT INTO attempts VALUES(?,?,?,'OPEN',0)").run(scope.attempt_nonce,canonical,scope.effect_id);
  });
 }
 const credentials=Object.freeze(Object.fromEntries(roles.map(k=>[k,roleCredentials?.[k]??randomBytes(32).toString('hex')])));
 const server=createServer(async(req,res)=>{
  const reply=(status,value)=>{res.writeHead(status,{'content-type':'application/json','cache-control':'no-store'});res.end(JSON.stringify(value))};
  const op=(req.url||'').slice(1);
  if(req.method!=='POST'||!Object.hasOwn(credentials,op)||req.headers.authorization!=='Bearer '+credentials[op])return reply(403,{error:'FIXTURE_ROLE_REQUIRED'});
  try{
   let raw='';for await(const chunk of req){raw+=chunk;if(raw.length>8192)return reply(413,{error:'FIXTURE_BODY_LIMIT'})}
   const body=JSON.parse(raw);
   if(!body||!uuid.test(body.nonce||''))return reply(400,{error:'FIXTURE_NONCE_REQUIRED'});
   const r=row(body.nonce);if(!r)return reply(404,{error:'FIXTURE_NONCE_UNKNOWN'});
   // Registration is an explicit provider operation. The caller chooses the
   // successor nonce. The provider checks its own immutable scope and
   // transactional state only; it never allocates Reality authority.
   if(op==='register'){
    if(Object.keys(body).sort().join(',')!=='nonce,successor_nonce'||!uuid.test(body.successor_nonce||'')||
       body.successor_nonce===body.nonce)return reply(400,{error:'FIXTURE_REGISTRATION_SCOPE_INVALID'});
    const result=tx(()=>{
     const current=row(body.nonce),prior=effect(current.effect_id),next=row(body.successor_nonce);
     const oldScope=JSON.parse(current.scope_json);
     const canonical=JSON.stringify({...oldScope,attempt_nonce:body.successor_nonce});
     if(current.state!=='FENCED_UNCOMMITTED'||prior)
      return {status:409,value:{state:'PRIOR_ATTEMPT_NOT_FENCED_OR_EFFECT_EXISTS'}};
     if(next)return next.scope_json===canonical&&next.state==='OPEN'?
      {status:200,value:{state:'OPEN',attempt_nonce:body.successor_nonce}}:
      {status:409,value:{state:'SUCCESSOR_NONCE_CONFLICT'}};
     db.prepare("INSERT INTO attempts VALUES(?,?,?,'OPEN',0)").run(body.successor_nonce,canonical,current.effect_id);
     return {status:201,value:{state:'OPEN',attempt_nonce:body.successor_nonce}};
    });
    return reply(result.status,result.value);
   }
   if(op==='execute'){
    if(Object.keys(body).sort().join(',')!=='nonce,payload'||typeof body.payload!=='string'||hash(body.payload)!==JSON.parse(r.scope_json).payload_sha256)return reply(409,{error:'FIXTURE_PAYLOAD_SCOPE_MISMATCH'});
    const fault=injectFault(body.nonce);
    if(fault==='PRE_COMMIT_DROP'){req.socket.destroy();return}
    const result=tx(()=>{
     const current=row(body.nonce),prior=effect(current.effect_id);
     if(current.state==='FENCED_UNCOMMITTED')return {status:409,value:{state:'FENCED_UNCOMMITTED'}};
     if(prior)return {status:prior.attempt_nonce===body.nonce?200:409,value:{state:prior.attempt_nonce===body.nonce?'COMMITTED':'LOGICAL_EFFECT_ALREADY_COMMITTED'}};
     if(current.state!=='OPEN')throw Error('FIXTURE_STATE_CORRUPT');
     db.prepare('INSERT INTO effects VALUES(?,?,?)').run(current.effect_id,hash(body.payload),body.nonce);
     db.prepare("UPDATE attempts SET state='COMMITTED',sequence=? WHERE nonce=?").run(advance(),body.nonce);
     return {status:200,value:{state:'COMMITTED'}};
    });
    if(fault==='POST_COMMIT_DROP'&&result.status===200){req.socket.destroy();return}
    return reply(result.status,result.value);
   }
   if(op==='fence'){
    if(Object.keys(body).join(',')!=='nonce')return reply(400,{error:'FIXTURE_FENCE_SCOPE_INVALID'});
    const result=tx(()=>{
     const current=row(body.nonce);
     if(current.state==='COMMITTED')return {status:409,value:{state:'COMMITTED'}};
     if(current.state==='OPEN')db.prepare("UPDATE attempts SET state='FENCED_UNCOMMITTED',sequence=? WHERE nonce=?").run(advance(),body.nonce);
     return {status:200,value:{state:'FENCED_UNCOMMITTED'}};
    });
    return reply(result.status,result.value);
   }
   if(Object.keys(body).sort().join(',')!=='challenge,nonce'||!uuid.test(body.challenge||''))return reply(400,{error:'FIXTURE_CHALLENGE_REQUIRED'});
   const observed=tx(()=>{
    const current=row(body.nonce),committed=effect(current.effect_id);
    return {schema:'reality-provider-attempt-observation-v1',...JSON.parse(current.scope_json),challenge:body.challenge,
     state:current.state==='OPEN'?'IN_FLIGHT_UNCERTAIN':current.state,
     sequence:Number(current.sequence),effect_count:committed?1:0,
     committed_attempt_nonce:committed?.attempt_nonce??null,observed_at:new Date().toISOString()};
   });
   return reply(200,{receipt:observed,signature:sign(null,Buffer.from(encode(observed)),keyPair.privateKey).toString('base64')});
  }catch{return reply(400,{error:'FIXTURE_REQUEST_REJECTED'})}
 });
 await new Promise((resolve,reject)=>{server.once('error',reject);server.listen(port,'127.0.0.1',resolve)});
 return Object.freeze({url:'http://127.0.0.1:'+server.address().port,credentials,
  publicKey:keyPair.publicKey.export({type:'spki',format:'pem'}),
  count:()=>Number(db.prepare('SELECT count(*) AS n FROM effects').get().n),
  close:async()=>{await new Promise(resolve=>{server.close(resolve);server.closeAllConnections()});db.close()}});
}
