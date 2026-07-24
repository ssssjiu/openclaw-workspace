#!/usr/bin/env bash
set -u -o pipefail
root="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
contract="$root/contracts/adapter-interface.json"
[[ -f "$contract" ]] || { printf '%s\n' 'ADAPTER_INTERFACE_BLOCKED: contract missing' >&2; exit 2; }
failures=0; runtime='[]'
while IFS=$'\t' read -r adapter pipeline; do
  adapter_dir="$root/loops/$adapter"; pipeline_file="$root/$pipeline"; missing_files='[]'; missing_steps='[]'
  while IFS= read -r file; do
    if [[ ! -f "$adapter_dir/$file" ]]; then missing_files="$(jq -c --arg v "$file" '. + [$v]' <<<"$missing_files")"; fi
  done < <(jq -r --arg a "$adapter" '.requiredRuntimeAdapters[$a].requiredFiles[]' "$contract")
  while IFS= read -r step; do
    if ! rg -q "^[[:space:]]*-[[:space:]]+id:[[:space:]]+$step[[:space:]]*$" "$pipeline_file"; then missing_steps="$(jq -c --arg v "$step" '. + [$v]' <<<"$missing_steps")"; fi
  done < <(jq -r --arg a "$adapter" '.requiredRuntimeAdapters[$a].requiredSteps[]' "$contract")
  status='INTERFACE_PASS'
  if [[ "$missing_files" != '[]' || "$missing_steps" != '[]' ]]; then status='NEEDS_WORK'; failures=$((failures + 1)); fi
  runtime="$(jq -c --arg a "$adapter" --arg s "$status" --argjson f "$missing_files" --argjson t "$missing_steps" '. + [{adapter:$a,status:$s,missingFiles:$f,missingSteps:$t}]' <<<"$runtime")"
done < <(jq -r '.requiredRuntimeAdapters | to_entries[] | [.key, .value.pipeline] | @tsv' "$contract")
status='PASS'; [[ "$failures" -gt 0 ]] && status='NEEDS_WORK'
jq -n --arg status "$status" --argjson runtime "$runtime" --argjson blocked "$(jq -c '.blockedPolicyAdapters' "$contract")" '{schemaVersion:1,status:$status,runtimeAdapters:$runtime,blockedPolicyAdapters:$blocked}'
[[ "$failures" -eq 0 ]]
