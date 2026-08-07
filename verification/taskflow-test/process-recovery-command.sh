#!/usr/bin/env bash
set -u -o pipefail
marker="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/taskflow-test-runs/process-recovery-marker"
if [[ ! -e "$marker" ]]; then
  printf '%s\n' first-attempt > "$marker"
  kill -TERM "$$"
fi
printf '%s\n' recovered
