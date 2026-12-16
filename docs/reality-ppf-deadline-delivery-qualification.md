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

The native PostgreSQL fixture also tests pending versus accepted publication
on the existing exact-work row. No provider ID is required to keep an obligation
pending; the first confirmed ID is immutable. Recovery still needs a governed
event that invokes an authorized publisher for that pending row. SQL results are
not proof that such an event was delivered, that the owner approved a deadline
in Reality Chat, or that a queue callback can record the eventual observation.
