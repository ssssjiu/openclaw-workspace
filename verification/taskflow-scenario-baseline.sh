#!/usr/bin/env bash
set -u -o pipefail
out="${1:-/tmp/openclaw-taskflow-scenario-baseline}"
mkdir -p "$out"
status=PASS
flow_file="$out/flows.json"
if openclaw tasks flow list --json > "$flow_file" 2>"$out/flows.err"; then
  inventory="PASS"
else
  inventory="BLOCKED"; status=BLOCKED
fi
jq -n --arg inventory "$inventory" --arg collectedAt "$(date --iso-8601=seconds)" '{schemaVersion:1,mode:"read-only-baseline",collectedAt:$collectedAt,scenarios:[{id:"gateway-restart-recovery",status:"NOT_RUN",evidence:"requires dedicated approved test flow"},{id:"approval-resume",status:"NOT_RUN",evidence:"requires dedicated approved test flow"},{id:"duplicate-request",status:"NOT_RUN",evidence:"requires dedicated approved test flow"},{id:"revision-conflict",status:"NOT_RUN",evidence:"requires dedicated approved test flow"},{id:"timeout-retry-budget",status:"NOT_RUN",evidence:"requires dedicated approved test flow"},{id:"process-recovery",status:"NOT_RUN",evidence:"requires dedicated approved test flow"}],mutations:[],readOnlyChecks:[{checkId:"flow_inventory",status:$inventory,evidence:"flow inventory collected without creating or resuming a flow"}],summary:"State-changing TaskFlow scenarios are not inferred from a read-only inventory."}' > "$out/scenario-evidence.json"
cat "$out/scenario-evidence.json"
printf 'baseline_status=%s\n' "$status" >&2
[[ "$status" == PASS ]] && exit 0
exit 2
