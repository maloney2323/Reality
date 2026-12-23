# Draft exact Work verifier authority handoff

The private issuer reuses the existing verifier and accepts no source or URL
from a notice/model. It requires current signed Work transport, actual exact
archived member, a current saved typed target, and the exact authenticated
owner batch receipt. The separate Work-review profile is pinned to that
receipt through the readiness hash, has its own verifier-key signed actual
probe, and may issue one immutable read-only allowance and attestation.
No grants, credentials, data, or active provider are created on install.
The guarded target-reader splice rechecks the new policy and batch on each
read and record; revocation must not depend on capability expiry alone.

No independently controlled Work-review profile or applicable signer exists
today. The old static pinned GitHub Actions release verifier cannot act as
this provider and generic CI success cannot qualify a job. Readiness UI and
trusted dispatch must not consume this draft without genuine source evidence,
authenticated transport and a separate authorized host. The required runtime
dispatch must derive capability only on that host from its dedicated root,
never send capability/secret in a notice or to Chat.

Native CI on the non-deploying branch uses disposable SQL fixtures only:
wrong actor/receipt, missing consent, tampered probe, exact issue, idempotent
recovery, revoked policy and allowance, no direct role or capability leak.

The existing verifier notice remains owner + exact target ID + exact target
receipt only. The independent host already knows its configured readiness
digest and dedicated key, so it can derive the matching capability locally
without learning the grant identifier first. Use HMAC-SHA-256 over newline
joined [reality-work-verifier-capability-v1, owner, target, target receipt,
readiness], where the key is decoded from its dedicated 64-digit hex seed.
This only probes the exact existing allowance via the existing native RPC.
