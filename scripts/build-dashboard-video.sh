#!/usr/bin/env bash
set -euo pipefail
# Keep the existing deployment entry point; its historical filename only selects the output directory.
output="${1:-public/media/dashboard-coach-v1.mp4}"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
python3 scripts/build-dashboard-montages.py "$(dirname "$output")"
