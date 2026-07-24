#!/usr/bin/env bash
set -u -o pipefail
packet="$(cat)"; run_dir="$(printf '%s' "$packet" | jq -r .runDir)"
bash "$(dirname "${BASH_SOURCE[0]}")/verify.sh" "$run_dir" >/dev/null || exit $?
jq --arg runDir "$run_dir" '. + {runDir:$runDir}' "$run_dir/verification.json" | tee "$run_dir/verification-packet.json"
