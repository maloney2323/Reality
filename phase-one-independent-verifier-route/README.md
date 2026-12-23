# Exact independent verifier route (qualification only)

The staged funded worker previously used its normal queue client for the
independent verifier notice. Preview push queues default to the publisher's
deployment, while the verifier profile requires a different deployment from
Universe. The candidate pins just the exact Work verifier notice to the
independent deployment via the existing Vercel queue API. An enqueue receipt is
not a callback, verification, learning, work qualification, or permission to
execute.

- Reuse the native issuer; include its already signed probe receipt in its
  existing private response. The Work server config and queue destination must
  agree with the separately authenticated, signed probe for the exact owner,
  original batch, manifest, and deployment pair. Keep the source profile off
  until the real transport proof is available. No caller controls a URL,
  deployment or credential.
- The actual source reader is unchanged. It may return an independently
  established outcome or an inconclusive assessment, not a manufactured
  finding. For an inconclusive result the existing readback path writes no
  verified outcome and grants no execution. The separate independent proof
  source and runtime callback are not configured/qualified here.
- Request and credentials stay server-side; the only queue body is the
  owner and exact target observation/receipt tuple. The approval-bound
  policy is still checked in PostgreSQL; an enqueue cannot satisfy work
  readiness. Dispatch retry uses the same target dedupe key.
- Deployment preconditions still include an independently authenticated source
  with a typed means to establish the proposed claim, independently configured
  verifier Preview on the queue region, no-data callback receipt to that
  deployment, and the existing approval and readback checks. Public GitHub
  repository state and CI results establish only their scoped facts, not
  full Work readiness. Older post-installation verifiers cannot certify a
  proposed repair they have not independently reviewed.
