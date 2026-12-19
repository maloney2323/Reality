# Exact GitHub-only draft reconsideration (draft, dormant)

No approval, grant, configuration, model input, or live database change is created by this source draft. It is not a Verifier correction, and the hosted reviewer stays off by default. Only the isolated, separately approved trial may opt into the hosted reviewer, with the existing shared meter and a current exact event allowance. Without that allowance the discovery stays on its original path. The new row is private; there is no public/service RPC to create or reset one. Only a later separately authorized trusted operator may stage it for an exact GitHub evidence receipt and source scope. Paid generations, if separately activated later, still pass the existing shared trial cost meter.

The existing exact GitHub wake and native Ledger lease fence `reconsider_claim`, `reconsider_current` and a read-only `reconsider_ready` check before each metered comparison. The lease, a recomputed native snapshot digest, the worker's admitted evidence seal, first-draft and objection digests, source and owner identity, original delegation timestamp, and bounded expiry are pinned at the single durable claim. Republishing, a timed-out claim result, another worker lease, changed source or evidence, revocation, or an expired row cannot recover a second claim. Re-check current evidence and the separate allowance before the extra review and after it. The same SQL transaction that records the amended advisory locks and validates the exact allowance and marks it finalized; a caller cannot downgrade an already-consumed review to an ordinary record. Earlier committed advisories are not rewritten. No live activation, ordinary Calendar/release/standing changes, or new source reads.

## Disposable native test

Apply the exact existing test fixture and migrations in the same order as the GitHub regression workflow, against its dedicated disposable `reality_isolate_discovery_overlay_fixture` database (never live). It must have localhost PGHOST and the existing guarded test credentials. After `sql/reality-isolate-github-trial-owner-consent-v1.sql` and before the native GitHub test, run:

```sh
psql -X -v ON_ERROR_STOP=1 -f sql/reality-isolate-ppf-draft-reconsideration-v1.sql
PPF_DURABLE_DRAFT_FIXTURE=1 node --test test/reality-isolate-github-discovery-runtime-v1.mjs
node --test test/reality-external-universe-inquiry-queue-v1.test.js
```

The exact draft fixture uses the existing authenticated consent path, durable GitHub evidence, the actual hosted reviewer binding with synthetic model responses (no API requests), duplicate claim rejection, false evidence seal rejection, proofless-record rejection, one amendment under the shared meter, and durable decision readback. This is intended to test the boundaries, not establish the semantic quality or hosted availability of a real reviewer.
