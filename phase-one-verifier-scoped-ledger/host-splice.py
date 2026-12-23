from pathlib import Path
import sys
p=Path(sys.argv[1])
s=p.read_text()
def exact(old,new):
 global s
 assert s.count(old)==1,old
 s=s.replace(old,new)
s="import {bindExactWorkLedger} from './scoped-ledger.mjs';\n"+s
exact(' let resolveWork;', ' let resolveWork, workLedger;')
exact(' const auth=privateChatConfig(env);\n let resolveWork, workLedger;', ''' const auth=workProfile?{url:'https://'+isolate+'.supabase.co'}:privateChatConfig(env);
 if(workProfile&&env.REALITY_WORK_VERIFIER_SUPABASE_URL!==auth.url)throw unavailable();
 let resolveWork, workLedger;''')
i=s.index('  const db=readDatabase({user_id:workProfile.owner')
j=s.index('\n  if(!resolveWork)',i)
s=s[:i]+"""  workLedger=bindExactWorkLedger({url:auth.url,publishableKey:env.REALITY_WORK_VERIFIER_PUBLIC_KEY,
   getVerifierAccessToken:()=>acquireExactVerifierSession({url:auth.url,env,fetchImpl}),
   fetchImpl,readJson:json});
  if(!workLedger)throw unavailable();
  resolveWork=bindWorkVerifierExactScope({profile:workProfile,now,
   invokeAllowance:(exact,capability)=>workLedger(exact,capability,'allowance')});"""+s[j:]
exact("bindExactTarget({...exact,exact_work_review:true},{auth,env,fetchImpl,now,readDatabase,unavailable})",
      "bindExactTarget({...exact,exact_work_review:true},{auth,env,fetchImpl,now,readDatabase,unavailable,workLedger})")
exact('function bindExactTarget(cfg,{auth,env,fetchImpl,now,readDatabase,unavailable}){',
      'function bindExactTarget(cfg,{auth,env,fetchImpl,now,readDatabase,unavailable,workLedger}){')
exact(" const db=readDatabase({user_id:owner,config:auth},env);\n if(db?.strictSecrets!==true||db.project!==isolate||db.url!==auth.url||!db.secretKey||\n    (!github&&url.origin===new URL(auth.url).origin))throw unavailable();\n const call=async(phase,p_payload)=>{",
""" if(!github&&url.origin===new URL(auth.url).origin)throw unavailable();
 const db=work?null:readDatabase({user_id:owner,config:auth},env);
 if(work?typeof workLedger!=='function':
    db?.strictSecrets!==true||db.project!==isolate||db.url!==auth.url||!db.secretKey)throw unavailable();
 const call=async(phase,p_payload)=>{
  if(work)return workLedger({owner_id:owner,target_observation_id:target,target_receipt_sha256:receipt},
    attestation,phase,p_payload);""")
s=s.replace("import {bindExactWorkLedger}", "import {bindExactWorkLedger,acquireExactVerifierSession}",1)
s="import {isIsolatedWorkVerifierRuntime} from './runtime-isolation.mjs';\n"+s
exact(" if(workProfile&&configured)throw unavailable();"," if(workProfile&&(configured||!isIsolatedWorkVerifierRuntime(env,workProfile.verifier_deployment_id)))throw unavailable();")
p.write_text(s)
