from pathlib import Path
p = Path("phase-one-funded-output/native-output-boundary.pg.sql").read_text()
def exact(old, new):
    global p
    assert p.count(old) == 1, old
    p = p.replace(old, new)
exact("\\i /tmp/funded-output-disposable-migration.sql", """\\i /tmp/funded-output-disposable-migration.sql
ALTER TABLE reality_internal.isolate_work_independent_source_policy_v1
 ADD PRIMARY KEY(owner_id,inventory_sha256,deployment_id);
\\i /repo/phase-one-verifier-policy-registration/stage.sql
DO $priv$ BEGIN
 IF has_function_privilege('service_role','reality_internal.stage_preverified_work_source_policy_v1(reality_internal.isolate_work_independent_source_policy_v1,text)','EXECUTE')
 OR has_function_privilege('authenticated','reality_internal.stage_preverified_work_source_policy_v1(reality_internal.isolate_work_independent_source_policy_v1,text)','EXECUTE')
 THEN RAISE EXCEPTION 'registrar exposed to application role'; END IF;
END $priv$;""")
start = p.index(" INSERT INTO reality_internal.isolate_work_independent_source_policy_v1 VALUES")
end = p.index(" signed_review:=", start)
p = p[:start] + """ BEGIN
  PERFORM reality_internal.stage_preverified_work_source_policy_v1(
   ROW(f.owner_id,f.inventory,f.deployment,man,policy_hash,src,k,probe,seen,deadline,repeat('0',64),NULL)
   ::reality_internal.isolate_work_independent_source_policy_v1,ready);
  RAISE EXCEPTION 'bad policy unexpectedly staged';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM <> 'WORK_SOURCE_POLICY_NOT_STAGED' THEN RAISE; END IF;
 END;
 IF EXISTS(SELECT 1 FROM reality_internal.isolate_work_independent_source_policy_v1)
 THEN RAISE EXCEPTION 'rejected policy left a row'; END IF;
 FOR attempt IN 1..2 LOOP
 IF reality_internal.stage_preverified_work_source_policy_v1(
   ROW(f.owner_id,f.inventory,f.deployment,man,policy_hash,src,k,probe,seen,deadline,sig,NULL)
   ::reality_internal.isolate_work_independent_source_policy_v1,ready) IS DISTINCT FROM policy_hash
 THEN RAISE EXCEPTION 'exact policy staging or idempotent readback failed'; END IF;
 END LOOP;
 IF (SELECT count(*) FROM reality_internal.isolate_work_independent_source_policy_v1)<>1
 OR EXISTS(SELECT 1 FROM reality_internal.isolate_work_approved_output_policy_v1)
 THEN RAISE EXCEPTION 'registration duplicated data or created owner authority'; END IF;
""" + p[end:]
print(p)
