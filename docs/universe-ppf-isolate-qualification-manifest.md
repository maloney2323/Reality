# Standalone PPF isolate qualification manifest

Status: staging only; not a release approval, source grant, installation, or hosted completion receipt.

| Revision | Role |
|---|---|
| `cbb90ec8e9925263aba20dafb2c8083ed29ab650` | last observed installed isolate baseline |
| `4d18ee362a9c4d093ef52c16ee6b1638a58678c7` | preserve this source tree and exact PostgreSQL/89-check behavior as the installation base |
| `a16dd4f16f205bd3b25ad757daffb88b2dd8475d` | prior CI-only snapshot, run 50423847735; excluded from the installation tree |
| `ae04ff306418c5080367a79cdf2312e656603e3a` | independent #502 draft control; use its Ledger behavior gate and its five completion gates, not its wholesale tree |

The isolate candidate descends from the deployed baseline. PR #502 diverged: it is not a qualified merge target and must not be deployed wholesale. This manifest changes documentation only. The validation workflow checks out the resulting manifest commit as the tested source (not the stripped CI branch). The prior CI snapshot is supporting, not installed, evidence.

Keep both native PostgreSQL checks and the 89 targeted tests. Also run the PR's existing broader Ledger behavior gate, preserving its unchanged frozen expected-RED controls and fixture integrity. An absent PR-only assertion or database fixture is not equivalent behavior and is not a pass. Do not update the acceptance contract based on this comparison.

Hosted stage is explicitly separate: apply only dependencies that match the approved release revision and independently read back code and database versions. Verify exact current source approvals, real independent outcome readback, both signal inspections, first-send recovery and continuity, and real-model held-out learning/application plus non-application cases. Then run the unchanged frozen four-configuration benchmark. No production promotion, new engines, shifts or activation of CEO/RLT-01.
