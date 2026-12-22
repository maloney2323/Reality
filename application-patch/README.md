# Isolated diagnostic delivery patch — not an installation candidate

Base application files: PR #502 commit ae04ff306418c5080367a79cdf2312e656603e3a.
Apply isolated-diagnostic-delivery.patch to those exact files only; copy
isolate-diagnostic-delivery-route.test.mjs into test/ and run it with Node's
test runner. Locally exercised against these exact patched files and a prior
saved application dependency tree plus the pinned capability and switch modules.
11 route tests passed with injected Vercel/PostgREST responses and no network.

The existing release-control endpoint accepts a bounded, operator-authenticated
reconciliation intent for an already claimed isolated diagnostic test release.
No new owner permission, release switch, provider mutation or external test
dispatch occurs. The restricted isolate observation RPC connects to the native atomic
stage, which rechecks current authority and denies cross-project use. No browser
or model-supplied scope is accepted. Disabled delivery does not reach the RPC.

The CI-only SQL test exercises real existing owner approval and release claim
functions, synthetic independently qualified release/review/provider evidence,
native observation and stage, conflict rollback, same-event recovery, and
lease-fenced worker claim. It does not prove the automatic signed release
producer or trigger transport. The test owner's approval is fixture-only.

Remaining: reconcile the full application source (including Dot's unsaved
changes); derive/prepare the independently qualified distinct release using
existing exact Start Job authority (no additional owner approval or replay);
wire the existing signed trigger and worker to the native isolated preparation
claim and actual frozen-test runner. Verify physical isolate identity,
function ownership/ACL and wake/event compatibility against exact hosted
schema, qualify a consolidated immutable release with application and native
tests, then independently verify passive installation. Do not install this
sparse CI branch, enable workers, use model credits, or change Benchmark.
