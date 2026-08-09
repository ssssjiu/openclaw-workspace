#!/usr/bin/env bash
set -u -o pipefail
packet="$(cat)"; run_dir="$(printf '%s' "$packet" | jq -r .runDir)"
bash "$(dirname "${BASH_SOURCE[0]}")/apply-amend.sh" "$run_dir" >/dev/null || exit $?
jq --arg runDir "$run_dir" '. + {runDir:$runDir}' "$run_dir/commit.json" | tee "$run_dir/commit-packet.json"
