# Isolate discovery Pending Review release handoff
1. Qualify inline owner UI against the final exact app commit and test staging against the existing consent reader.
2. Verify the protected Preview is READY, its health provenance matches the exact commit and deployment, and the authorized isolated Preview alias resolves to that deployment. Confirm physically separate Supabase isolate and no active older trial/capture/review.
3. With delivery and spend off, run ops/isolate-discovery/stage-pending-review.sql for the verified deployment ID through the isolate admin connection. Read back exactly one unapproved, unrevoked review with the expected scope and no capture. Never copy approval, API allowance, source grant or meter.
4. Verify the owner-only endpoint can read the exact pending review, and check the inline owner transcript from a signed-in session if available. Do not claim the card was seen otherwise. The pending offer expires within 30 minutes and cannot be reused or extended within a deployment.
5. Approval and explicit Start are separate. This procedure only stages the offer; provider, metering and running it remain separate and explicit.
