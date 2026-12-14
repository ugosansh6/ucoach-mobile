#!/usr/bin/env bash
set -euo pipefail
# Keep the existing deployment entry point; its historical filename only selects the output directory.
output="${1:-public/media/dashboard-coach-v1.mp4}"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
outdir="$(dirname "$output")"
python3 scripts/build-dashboard-montages.py "$outdir"
# Both theme assets must exist before Pages can publish the new app.
test -s "$outdir/dashboard-white-v3.mp4"
test -s "$outdir/dashboard-dark-v4.mp4"
