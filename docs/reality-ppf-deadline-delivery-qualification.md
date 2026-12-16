# One-time PPF deadline delivery qualification (draft #502)

This draft exercises a Vercel Queues-compatible adapter. Nothing registers a
hosted consumer or publishes a live message. The fixture uses a single local
timer and a simulated Ledger; it does not qualify Vercel delivery or a database
write through the new adapter.

- Only an exact, durable, owner-confirmed business expectation can be armed.
  The existing connector currently records a worker lease checkpoint and does
  not establish a business deadline. Do not reinterpret that checkpoint.
- The queue message holds only the expectation ID and a commitment. A consumer
  validates the exact current expectation and leaves a transient failure
  unacknowledged. The queue provides neither execution authority nor evidence
  that work succeeded or failed.
- The publisher needs an existing durable handoff that survives uncertainty
  between Ledger commit and queue acceptance. The consumer must be bound to an
  evidence-only recorder that validates the exact commitment and due time under
  its write lock, and returns the original receipt on replay. The existing
  shift-scoped recorder requires a real signed lease and canonical claimed wake;
  it is not a direct substitute for that exact evidence-only binding.
- The test configuration reserves one day for delivery recovery and refuses
  expectations more than six days out rather than scheduling an event past the
  provider retention limit. Longer deadlines and outages are not qualified.

Run: `node --test test/reality-ppf-deadline-delivery-adapter-v1.test.js`

Hosted gate: use the existing isolate, a synthetic business expectation with a
durable source, and an authenticated push consumer scoped to the same deployment
and the exact non-executing observation. Require one durable independently
readable receipt from the delayed event with no intervening shift or owner
request. Interrupt before recording, after observation, and after commit;
replay the same delivery against the same expectation. Require an unchanged
receipt, no second decision or action, and no recording for superseded versions.
Do not claim hosted proof from a green fixture or from queue acceptance.

The preview-only binding now calls the exact private Ledger routines in order:
owner confirmation, pending publication, queue acceptance, and due observation.
It can resume the same saved publication by exact owner/shift/expectation, and
uses the SDK callback boundary rather than accepting a raw HTTP message. Its
database connection and owner session must be bound by the existing isolate's
trusted entry points. No API route, queue subscription, credentials, or owner
confirmation have been activated by this draft. The automatic wake after a
process dies before first publication still requires a real retrying handoff
from the isolate; manually invoking the recovery function does not prove that.

## Recovering the first publication without a second event

A preview owner route must use `bindRecoverableDeadlineIngress`: accept the
signed owner intent into the durable confirmation topic first, then do Ledger
confirmation and delayed publication inside that topic's retrying SDK callback.
An accepted owner intent is not yet a saved deadline. The callback only returns
success after pending publication is reconciled (or a supported parked status is
returned). If it dies after Ledger commit but before deadline publication, the
same provider delivery retries the exact confirmation and pending row. A signed
confirmation made before its deadline can be delivered late without inventing
a new owner action. Attestation is scoped to the isolate deployment and expires
after the confirmation topic's one-day retention window.

Configure the two topics only in the existing isolate using authenticated push
consumption. Bind the trusted owner session to the submit method and an
isolate-only Ledger credential to the callback. Neither is configured by this
draft. Keep the isolate signing key stable across retries for that deployment
scope; a new deployment must not silently claim an older deployment's messages.
The crash test kills a real child process after a fixture Ledger commit; it
uses a file-backed queue/Ledger fixture, not Vercel or hosted PostgreSQL.

## Standalone saved-request deadline

The preview-only `saved-request` binding uses the existing recoverable ingress
with a distinct signed intent schema. It binds to one exact saved user message
and its content commitment, not a shift, worker or effect-approval packet.
Only an authenticated owner route can supply the saved-source ID and verified
head. Calculate the head from the exact authenticated request; never treat a
browser-supplied hash as proof. A changed or missing bound message is not a
live expectation. A different message is not automatically a replacement.

The private SQL migration does not require the provider settlement reader.
Without an independently qualified business outcome source, the only new
observation is due/outcome unverified. Never report non-occurrence or settlement.
The migration is a draft candidate, not a hosted binding or an authorization
to install. Retain the separate existing shift-scoped path unchanged in authority.
