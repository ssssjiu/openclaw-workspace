#!/usr/bin/env bash
set -u -o pipefail
out="${1:-}"
[[ -n "$out" && -r "$out/result.json" ]] || { printf '%s\n' 'CODING_EVIDENCE_BLOCKED: result.json unavailable' >&2; exit 2; }
result="$out/result.json"
checks='[]'; status=PASS
check() { name="$1" ok="$2"; checks="$(jq -c --arg name "$name" --argjson ok "$ok" '. + [{check:$name,pass:$ok}]' <<<"$checks")"; [[ "$ok" == true ]] || status=NEEDS_WORK; }
transport=false; jq -e '.transport=="gateway" and (.activeGateway|type)=="string" and (.activeGateway|length)>0' "$result" >/dev/null 2>&1 && transport=true; check gatewayTransport "$transport"
effects=false; jq -e '(.externalEffects|type)=="array" and (.externalEffects|length)==0' "$result" >/dev/null 2>&1 && effects=true; check noExternalEffects "$effects"
exec_ok=false; jq -e '.execution.exitCode==0 and .execution.testExitCode==0' "$result" >/dev/null 2>&1 && exec_ok=true; check testExitCodes "$exec_ok"
trace_ok=false; trace="$(jq -r '.execution.tracePath // empty' "$result")"; [[ -n "$trace" && -r "$trace" ]] && trace_ok=true; check readableTrace "$trace_ok"
tools_ok=false
if [[ "$trace_ok" == true ]]; then
  tool_names="$(jq -s '[.[] | select(.type=="trace.artifacts" or .type=="model.completed") | (.data.toolMetas // [])[] | .toolName // .name // empty] | unique | .[]' "$trace" 2>/dev/null || true)"
  grep -qx read <<<"$tool_names" && grep -Eq '^(edit|apply_patch)$' <<<"$tool_names" && grep -qx exec <<<"$tool_names" && tools_ok=true
fi
check requiredToolTrace "$tools_ok"
forbidden=false
if [[ "$trace_ok" == true ]]; then
  for name in gateway sessions_spawn nodes message web_search web_fetch; do grep -qx "$name" <<<"$tool_names" && forbidden=true; done
fi
check noForbiddenTrace "$([[ "$forbidden" == false ]] && printf true || printf false)"
changed_scope=false
if jq -e '.fixture.after|type=="array"' "$result" >/dev/null 2>&1; then
  changed_scope="$(jq -r '.fixture.after[]?.path // empty' "$result" | awk 'BEGIN{ok=1} $0 !~ /^([^/]+\/)*benchmark-fixtures\/levels\//{ok=0} END{if(ok)print "true";else print "false"}')"
else changed_scope=false; fi
check changedFilesWithinFixture "$changed_scope"
jq -n --arg status "$status" --argjson checks "$checks" '{schemaVersion:1,mode:"independent-coding-verifier",status:$status,checks:$checks,externalEffects:[],nextAction:(if $status=="PASS" then "fresh evaluator may consume this evidence" else "inspect the failed independent checks; do not promote" end)}' >"$out/independent-verifier.json"
cat "$out/independent-verifier.json"
[[ "$status" == PASS ]] || exit 2
