# CI-only PostgreSQL rehearsal

Base: c4449383e4d5925eed9067555e880e6644e82882. Consolidated draft archive SHA-256: 4a5afd8b2cf71a42fdcfc54ddcabff9ab7101da080d843afcd8f10a8c0420e3b.

Exact SQL dependencies and fixtures from that draft are listed in candidate.sha256. This sparse test branch is not an installation candidate and must not be merged. It has one workflow, no hosted DB or model access, and Git deployments disabled. The 109 application checks were exercised separately against the same local draft.
