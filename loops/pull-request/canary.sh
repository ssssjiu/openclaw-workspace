#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 1 ]] || exit 2
jq -e '.status=="PREFLIGHT_PASS" and (.commit|test("^[a-f0-9]{40}$"))' "$(realpath "$1")/preflight.json" >/dev/null || exit 2
jq -n '{status:"CANARY_PASS",networkMutation:false,merge:false,deploy:false}' | tee "$(realpath "$1")/canary.json"
