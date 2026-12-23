from pathlib import Path
p=Path('phase-one-verifier-scoped-ledger/native.sql').read_text()
old='CREATE SCHEMA auth;CREATE SCHEMA reality_internal;'
assert p.count(old)==1
p=p.replace(old,old+'\nCREATE TABLE auth.users(id uuid PRIMARY KEY,email_confirmed_at timestamptz,banned_until timestamptz);')
where='\\i /repo/phase-one-verifier-scoped-ledger/ledger.sql'
assert p.count(where)==1
p=p.replace(where,where+'\n\\i /repo/phase-one-verifier-designation/designation.sql\n\\i /repo/phase-one-verifier-designation/use-designation.sql')
where=" EXECUTE 'SET LOCAL ROLE authenticated';"
assert p.count(where)==1
p=p.replace(where,""" INSERT INTO auth.users VALUES(machine,now(),NULL),(grant_id,now(),NULL);
 IF public.reality_exact_work_verifier_ledger_v1(cap,owner_id,target_id,r,'target','{}') IS NOT NULL
 THEN RAISE EXCEPTION 'JWT metadata replaced designation'; END IF;
 INSERT INTO reality_internal.isolate_work_verifier_principal_v1(machine_id,hosted_auth_proof_ref) VALUES(machine,'dpl_FixtureAuthProof');
 PERFORM set_config('test.jwt','{}',true);
"""+where)
where=" UPDATE reality_internal.isolate_work_backlog_batch_consent_v1 SET revoked_at=now();"
assert p.count(where)==1
p=p.replace(where,""" UPDATE reality_internal.isolate_work_verifier_principal_v1 SET revoked_at=now();
 IF public.reality_exact_work_verifier_ledger_v1(cap,owner_id,target_id,r,'target','{}') IS NOT NULL
 THEN RAISE EXCEPTION 'revoked verifier designation admitted'; END IF;
 UPDATE reality_internal.isolate_work_verifier_principal_v1 SET revoked_at=NULL;
"""+where)
print(p)
