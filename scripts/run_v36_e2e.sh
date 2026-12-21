#!/bin/bash
# CachyWin E2E runner (name kept as run_v36_e2e for continuity).
# Canonical E2E now lives in scripts/e2e-test.sh (ISO-vs-manifest check, convergence,
# maintenance, self-heal wait-before-reboot, --verify as SYSTEM via QGA AND as DevUser
# via SSH, persistence check, readable PASS/FAIL summary + coherent exit code).
# This wrapper just delegates so both entry points stay in sync. NEVER touches VM 9001.
exec bash "$(cd "$(dirname "$0")" && pwd)/e2e-test.sh" "$@"
