# Exact source archive preparation, before signed Work dispatch

## Hosted read-only findings

The original source and the isolate's frozen manifest still match across all 128 tuples and separately across all 65 actionable tuples. Comparison included the hashed source identity, original evidence digest, source family, disposition and microsecond first-discovered instant. The isolate has its index, not the corresponding original metadata for the authorized worker. The later, simultaneously retained #188 capture must not be used in place of the original. No finding payload was transferred.

The original source has only `reality_read_owner_employee_discovery_v1(uuid)` plus refresh. Its existing owner-visible response is not a transport: it reads an owner list and omits original source identity and exact first-discovered instant. Do not feed it into the isolate to imitate a scoped source export, widen Preview to that project's service key, or rescan GitHub to manufacture originals.

## Smallest integration with the existing operational path

1. Qualify a donor metadata-only reader for the exact frozen member descriptors and the verified source-owner/isolate-owner mapping. Existing owner authorization can cover this only if the single Reality Chat consent is explicit about this private archive transfer. The donor must validate current/revocable exact scope and sign the canonical narrow output for the destination. Never use a full repository, whole source DB credential in Preview, arbitrary caller URL, or raw provider evidence here.
2. After actual consent, commit the exact approval and a private durable **archive-preparation intent**, not the current immediate dispatch trigger. The existing signed `APPROVED_EXACT_WORK_BATCH_WAKE` can carry the same owner, deployment, inventory, and approval receipt. Hook archive preparation into that wake before any member evidence is published. There is no additional timer, engine, developer link, or per-item approval.
3. Stage all 128 exact original descriptors matched to the frozen manifest, with only the 65 current/historical validation candidates eligible for Work publication. The 60 stale and three settled records stay archive-only; their original labels are not independently verified decisions. The isolated native writer must verify donor attestation, transactionally recheck consent and insert the immutable approved archive receipt. Store these separately from refreshed observation rows by exact owner/manifest/member identity. Repeated wake reuses the receipt; mismatched originals fail closed. Neither ordinary evidence nor source grants are changed during this step. Archive descriptors do not replace underlying evidence or authorize a provider fetch.
4. The same private archive intent may call the existing approved per-member signed dispatch once the exact immutable archive receipt and current source permissions are present. Make archived-only native read/projection paths read the frozen copy; non-archive Work continues to read its existing observations. Preserve the original receipt and PPF history; do not mark any pending child delivered by writing published status. Keep stale and settled dispositions separate; never replay them.
5. For a lost initial Vercel wake after commit, reuse the existing durable pending-wake/reconciliation path with the same approval identity. If that path is not available, a successful Chat response cannot be counted as automatic delivery; do not substitute a scheduler or misleading proof.

Plan readiness is evidence that the signed donor path and destination gate are configured, not an excuse to transfer metadata prior to consent. Model spend, independent verification grants and execution remain separate under their own scope.

## Qualification

`node --test test/exact-approved-work-archive.test.mjs` passed eight provider-free tests. The adapter validates the exact receipt and source expected outputs. It does **not** assert the actual donor port generates valid provenance or the destination port verifies it (both are test doubles here). Neither native port nor durable wake is wired/deployed by this artifact, and no live transfer, grants, hosted mutation or investigation occurred.

A native and hosted integration test must begin with actual exact Chat consent, confirm archive staging precedes signed dispatch without additional manual work, prove wrong source/missing member/revocation fail closed (with no work publication), and prove a retry uses the original receipt even after an interrupted first wake.

### Draft integration artifacts

- `sql/split-approved-work-archive-intent.draft.sql`: isolate-only native receipt/dispatch split. Existing owner transaction commits only an exact, revocable archive intent; it no longer prematurely runs per-member native dispatch. The new internal reader is not a source grant and returns nothing without current exact batch binding, transport proof and owner receipt. Do **not** install this SQL until the exact donor/native ports and queue recovery are tested; native fixture not run.
- `src/exact-approved-work-archive.mjs`: metadata validator and native-receipt-first sequencing on the existing signed batch wake. Archive retry can use the durable stage receipt rather than reread the donor. A lost dispatch response recovers the existing native dispatch receipt.
- `overlay/require-archive-before-work-publication.patch`: fail closed in the existing Work queue before reading pending notices or publishing any child until receipt-bound native dispatch preparation succeeded. Caller must bind the real ports; the demonstrated overlay alone intentionally disables that queue path without them.

These tests prove sequence, archive coverage and retry behavior against port fixtures, not live source authority or native persistence. No hosted mutation or data copy.
