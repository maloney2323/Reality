from pathlib import Path
import sys
d=Path(sys.argv[1])
f=d/'scoped-ledger.mjs'
s=f.read_text()
a='acquireExactVerifierSession({url,env,fetchImpl=fetch}={})'
assert s.count(a)==1
s=s.replace(a,'acquireExactVerifierSession({url,env,expectedMachineId,fetchImpl=fetch}={})')
a="typeof email!=='string'||typeof password!=='string'"
assert s.count(a)==1
s=s.replace(a,"!/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(expectedMachineId??'')||"+a)
a="data?.user?.app_metadata?.reality_principal==='exact_work_verifier_v1'"
assert s.count(a)==1
s=s.replace(a,"data?.user?.id===expectedMachineId&&data?.user?.role==='authenticated'")
f.write_text(s)
f=d/'host.candidate.mjs'
s=f.read_text()
a='acquireExactVerifierSession({url:auth.url,env,fetchImpl})'
assert s.count(a)==1
f.write_text(s.replace(a,'acquireExactVerifierSession({url:auth.url,env,expectedMachineId:workProfile.machine_id,fetchImpl})'))
