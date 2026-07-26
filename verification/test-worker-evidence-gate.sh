#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"; tmp="$(mktemp -d /tmp/openclaw-worker.XXXXXX)"; trap 'rm -rf "$tmp"' EXIT
printf 'worker output\n' > "$tmp/output.txt"; sha="$(sha256sum "$tmp/output.txt"|awk '{print $1}')"; now="$(date --iso-8601=seconds)"
jq -n --arg now "$now" --arg sha "$sha" '{runId:"worker-run",tool:"shell",command:"printf",target:"fixture",startedAt:$now,finishedAt:$now,exitCode:0,artifact:{path:"output.txt",sha256:$sha}}' > "$tmp/execution.json"
jq -n '{runId:"worker-run",worker:"worker-test",executions:["execution.json"]}' > "$tmp/manifest.json"
bash "$root/verification/validate-worker-evidence.sh" "$tmp/manifest.json" >/dev/null || exit 1
printf '%s\n' 'WORKER_EVIDENCE_REGRESSION_PASS'
