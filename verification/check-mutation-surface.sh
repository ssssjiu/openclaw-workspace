#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
failures=()
require_gate_before() {
  local file="$1" effect="$2" gate_line effect_line
  gate_line="$(rg -n 'mutation-gate\.sh|git-commit-guard\.sh|approval-broker\.sh.*consume|OPENCLAW_APPROVAL_GATE.*GATEWAY_VERIFIED' "$root/$file" | head -1 | cut -d: -f1)"
  effect_line="$(rg -n --fixed-strings "$effect" "$root/$file" | head -1 | cut -d: -f1)"
  [[ -n "$gate_line" && -n "$effect_line" && "$gate_line" -lt "$effect_line" ]] || failures+=("gate-order:$file")
}

require_gate_before loops/git-commit/apply.sh 'git -C "$repo" commit'
require_gate_before loops/git-push/push.sh 'git -C "$repo" push'
require_gate_before loops/pull-request/create.sh 'gh pr create'
require_gate_before loops/m3-demo/apply.sh 'mv -f "$temp_target" "$target"'
require_gate_before loops/repository-file-change/apply.sh 'git -C "$repo" apply --index'
require_gate_before verification/taskflow-explicit-resume.sh 'openclaw gateway call tools.invoke'

if rg -n -- '--no-verify' "$root/loops" --glob '*.sh' --glob '*.lobster' >/dev/null 2>&1; then
  failures+=("bypass:--no-verify remains in mutation surface")
fi
if rg -n -- 'export OPENCLAW_APPROVAL_GATE=GATEWAY_VERIFIED|OPENCLAW_APPROVAL_BROKER_ISSUER=gateway' "$root/loops" --glob '*.sh' --glob '*.lobster' >/dev/null 2>&1; then
  failures+=("bypass:mutation surface self-asserts Gateway approval")
fi

if (( ${#failures[@]} )); then
  printf '%s\n' 'MUTATION_SURFACE_BLOCKED'
  printf ' - %s\n' "${failures[@]}"
  exit 2
fi
printf '%s\n' 'MUTATION_SURFACE_PASS'
