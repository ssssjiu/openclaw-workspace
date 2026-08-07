#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PYTHONDONTWRITEBYTECODE=1 bash "$root/test-static.sh"
PYTHONDONTWRITEBYTECODE=1 python3 "$root/check-anti-gaming.py"
bash -n "$root/run-matrix-case.sh" "$root/run-fresh-case-evaluator.sh" "$root/run-matrix-plan.sh"
bash -n "$root/../run-model-runtime-preflight.sh" "$root/../collect-gpu-evidence.sh"
PYTHONDONTWRITEBYTECODE=1 python3 "$root/check-prebenchmark-readiness.py" "$@"
