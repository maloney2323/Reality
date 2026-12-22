from pathlib import Path
import re
root=Path('.')
m=root/'migration'
fixture=(root/'test/isolate-diagnostic-test-produced-release.pg.sql').read_text()
for path in (
 'start-job-authority-reference.sql','isolate-diagnostic-test-qualification.sql',
 'isolate-diagnostic-test-stage.sql','isolate-diagnostic-test-delivery.sql',
 'isolate-notifier-with-diagnostic-test.sql','isolate-diagnostic-test-worker-receive.sql',
 'isolate-diagnostic-test-release-producer.sql','isolate-diagnostic-test-handoff.sql',
 'isolate-reviewed-maintenance.sql','isolate-review-closeout.sql'
):
 line='\\ir ../sql/'+path+'\n'
 assert fixture.count(line)==1,path
 fixture=fixture.replace(line,'')
fixture=fixture.replace('\\ir ../sql/signed-release-claim-reference.sql','\\ir ../migration/hosted-release-claim.sql')
fixture=fixture.replace('\\ir frozen-test-native-reference.sql','\\ir ../migration/hosted-builder-baseline.sql')
fixture=fixture.replace('DO $test$', '''\\ir ../migration/isolate-passive.sql
DO $passive_assert$ BEGIN
 IF current_setting('reality.runtime.isolated_diagnostic_test_delivery_enabled',true)='true'
 OR NOT has_function_privilege('service_role','public.reality_receive_isolate_diagnostic_test_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text,text)','execute')
 OR has_function_privilege('authenticated','public.reality_receive_isolate_diagnostic_test_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text,text)','execute')
 OR has_function_privilege('anon','public.reality_produce_isolate_diagnostic_test_release_v1(uuid,uuid,text,text,jsonb)','execute')
 OR EXISTS(SELECT FROM net.fixture_transport) THEN
  RAISE EXCEPTION 'INSTALL_NOT_PASSIVE_OR_SERVICE_SCOPE_CHANGED';
 END IF;
 RAISE NOTICE 'PASS migration passive and signed endpoints restricted';
END $passive_assert$;
DO $test$''',1)
fixture=fixture.replace('read_qualified_diagnostic_test_scope_v1','read_isolate_exact_diagnostic_test_scope_v1')
# Preserve the exact hosted roles of the builder rather than grant anything new.
(root/'test/isolate-diagnostic-passive-install.pg.sql').write_text(fixture)
