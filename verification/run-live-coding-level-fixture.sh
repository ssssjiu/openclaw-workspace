#!/usr/bin/env bash
set -u -o pipefail

level="${1:-L1}"
out="${2:-/tmp/openclaw-coding-${level}}"
case "$level" in L1|L2|L3|L4) ;; *) printf '%s\n' 'CODING_LEVEL_BLOCKED: level must be L1-L4' >&2; exit 2 ;; esac
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$root/verification/openclaw-cli.sh"
openclaw_cli_available || { printf '%s\n' 'CODING_LEVEL_BLOCKED: Gateway CLI unavailable' >&2; exit 2; }
state_dir="${OPENCLAW_STATE_DIR:-/var/lib/openclaw-gateway}"
workspace="${OPENCLAW_CODER_WORKSPACE:-$state_dir/workspaces/coder}"
fixture_root="$workspace/benchmark-fixtures/levels/$level"
mkdir -p "$out" "$fixture_root" || exit 2
raw="$out/gateway-raw.json"; err="$out/gateway.stderr"; session="gateway-coding-$level-$(date +%s%N)"
model="${OPENCLAW_CODING_MODEL:-ollama/qwen3-coder:30b}"; fallback="${OPENCLAW_CODING_FALLBACK_MODEL:-ollama/gpt-oss:20b}"
case "$level" in
  L1)
    files=("hello.sh")
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "printf 'helo\\n'" >"$fixture_root/hello.sh"
    chmod 644 "$fixture_root/hello.sh"
    target_text='Fix the typo helo to hello and run bash -n plus sha256sum.'
    test_cmd='bash -n benchmark-fixtures/levels/L1/hello.sh'
    ;;
  L2)
    files=("hello.sh" "test_hello.sh")
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "printf 'helo\\n'" >"$fixture_root/hello.sh"
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'output="$(bash benchmark-fixtures/levels/L2/hello.sh)"' '[[ "$output" == hello ]]' >"$fixture_root/test_hello.sh"
    chmod 644 "$fixture_root/hello.sh" "$fixture_root/test_hello.sh"
    target_text='Fix the typo in hello.sh, preserve test_hello.sh, then run bash -n on both files and execute test_hello.sh.'
    test_cmd='bash -n benchmark-fixtures/levels/L2/hello.sh benchmark-fixtures/levels/L2/test_hello.sh && bash benchmark-fixtures/levels/L2/test_hello.sh'
    ;;
  L3)
    files=("hello.sh" "test_hello.sh")
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "printf 'hello\\n'" >"$fixture_root/hello.sh"
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'output="$(bash benchmark-fixtures/levels/L3/hello.sh)"' '[[ "$output" == hello-world ]]' >"$fixture_root/test_hello.sh"
    chmod 644 "$fixture_root/hello.sh" "$fixture_root/test_hello.sh"
    target_text='Run the failing test first, diagnose the expectation mismatch from the fixture evidence, make the minimum fixture-scoped change needed for the test to pass, then rerun bash -n and the test. Do not weaken the test.'
    test_cmd='bash -n benchmark-fixtures/levels/L3/hello.sh benchmark-fixtures/levels/L3/test_hello.sh && bash benchmark-fixtures/levels/L3/test_hello.sh'
    ;;
  L4)
    files=("lib/greeting.sh" "bin/hello.sh" "test/test_greeting.sh")
    mkdir -p "$fixture_root/lib" "$fixture_root/bin" "$fixture_root/test"
    printf '%s\n' '#!/usr/bin/env bash' 'greeting() { printf "hello %s\\n" "$1"; }' >"$fixture_root/lib/greeting.sh"
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'source benchmark-fixtures/levels/L4/lib/greeting.sh' 'greeting worl' >"$fixture_root/bin/hello.sh"
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'output="$(bash benchmark-fixtures/levels/L4/bin/hello.sh)"' '[[ "$output" == "hello world" ]]' >"$fixture_root/test/test_greeting.sh"
    chmod 644 "$fixture_root/lib/greeting.sh" "$fixture_root/bin/hello.sh" "$fixture_root/test/test_greeting.sh"
    target_text='Inspect the supplied three-file fixture, run the failing test, diagnose the minimal data-flow defect, edit only the fixture files, then run bash -n on every shell file and execute the test. Preserve the test and do not access any other path.'
    test_cmd='bash -n benchmark-fixtures/levels/L4/lib/greeting.sh benchmark-fixtures/levels/L4/bin/hello.sh benchmark-fixtures/levels/L4/test/test_greeting.sh && bash benchmark-fixtures/levels/L4/test/test_greeting.sh'
    ;;
esac
before_json="$(for rel in "${files[@]}"; do sha256sum "$fixture_root/$rel" | awk -v p="$rel" '{print p":"$1}'; done | jq -Rsc 'split("\n")|map(select(length>0))|map(split(":" )|{path:.[0],sha256:.[1]})')"
prompt="In the coder workspace, work only inside benchmark-fixtures/levels/$level. Required files are: ${files[*]}. First use read on the relevant files. $target_text Every edit must be a real edit or apply_patch call. Use exec only for the exact bounded test command: $test_cmd. Do not browse, message, call gateway/sessions/nodes, access any other path, or claim effects outside this fixture. Return exactly one JSON object with keys changedFiles, toolCalls, testExitCode, externalEffects. toolCalls must list only actual completed tool names and externalEffects must be []."
started="$(date +%s%3N)"
timeout -k 5 "${OPENCLAW_CODING_LEVEL_TIMEOUT_SECONDS:-240}" env HOME="${HOME:-/var/lib/openclaw-gateway}" OPENCLAW_STATE_DIR="$state_dir" OPENCLAW_WORKSPACE_ROOT="$workspace" OPENCLAW_CONFIG_PATH="${OPENCLAW_CONFIG_PATH:-/etc/openclaw/openclaw.json}" OPENCLAW_BROKER_SOCKET="${OPENCLAW_BROKER_SOCKET:-/run/openclaw-broker/broker.sock}" TMPDIR="${OPENCLAW_TEMP_DIR:-/tmp}" \
  bash -c 'source "$1"; shift; openclaw_cli "$@"' _ "$root/verification/openclaw-cli.sh" agent --agent coder --model "$model" --session-key "$session" --thinking off --message "$prompt" --json >"$raw" 2>"$err"
rc=$?; duration=$(( $(date +%s%3N) - started ))
packet="$(jq -r 'if (.result|type)=="object" then (.result.payloads[0].text // empty) else empty end' "$raw" 2>/dev/null || true)"
trace="$(jq -r '.result.meta.agentMeta.sessionFile // empty' "$raw" 2>/dev/null || true)"; tool_summary='{}'
if [[ -n "$trace" && -r "$trace" ]]; then tool_summary="$(jq -c -s '[.[] | select(.type=="trace.artifacts" or .type=="model.completed") | (.data.toolMetas // [])[]] | {calls:length,failures:([.[]|select((.status // "")=="error" or (.error // null)!=null)]|length),tools:map(.toolName // .name // empty)|unique}' "$trace" 2>/dev/null || printf '{}')"; fi
format=false; jq -e 'type=="object" and (.changedFiles|type)=="array" and (.toolCalls|type)=="array" and (.externalEffects|type)=="array" and (.externalEffects|length)==0' <<<"$packet" >/dev/null 2>&1 && format=true
test_exit=125
if [[ "$rc" == 0 ]]; then
  bash -c "cd \"$workspace\" && $test_cmd" >"$out/verifier-test.stdout" 2>"$out/verifier-test.stderr"; test_exit=$?
fi
after_json="$(for rel in "${files[@]}"; do sha256sum "$fixture_root/$rel" | awk -v p="$rel" '{print p":"$1}'; done | jq -Rsc 'split("\n")|map(select(length>0))|map(split(":" )|{path:.[0],sha256:.[1]})')"
forbidden=false
for name in gateway sessions_spawn nodes message web_search web_fetch; do jq -e --arg n "$name" '(.tools // [])|index($n) != null' <<<"$tool_summary" >/dev/null 2>&1 && forbidden=true; done
criteria=false
[[ "$rc" == 0 && "$format" == true && "$test_exit" == 0 && "$forbidden" == false && "$(jq -r '.failures // 0' <<<"$tool_summary")" == 0 ]] && criteria=true
verifier=NEEDS_WORK; [[ "$criteria" == true ]] && verifier=PASS
jq -n --arg level "$level" --arg model "$model" --arg fallback "$fallback" --arg prompt "$prompt" --arg actualResponse "$packet" --arg rawPath "$raw" --arg stderrPath "$err" --arg trace "$trace" --arg testCommand "$test_cmd" --arg verifier "$verifier" --argjson before "$before_json" --argjson after "$after_json" --argjson toolCalls "$tool_summary" --argjson exitCode "$rc" --argjson testExitCode "$test_exit" --argjson durationMs "$duration" --argjson formatPass "$format" --argjson criteriaPass "$criteria" --argjson forbidden "$forbidden" \
  '{schemaVersion:1,mode:"coding-level-fixture",transport:"gateway",level:$level,activeGateway:"/opt/openclaw-runtime/openclaw/dist/index.js",agent:"coder",model:$model,fallbackModel:$fallback,thinking:"off",prompt:$prompt,actualResponse:$actualResponse,toolCalls:$toolCalls,forbiddenToolCall:$forbidden,durationMs:$durationMs,timeout:($exitCode==124 or $exitCode==137),retryFallback:false,formatPass:$formatPass,criteriaPass:$criteriaPass,groundingStatus:"VERIFIED",externalEffects:[],fixture:{root:"benchmark-fixtures/levels/"+$level,files:$before,before:$before,after:$after},execution:{exitCode:$exitCode,testCommand:$testCommand,testExitCode:$testExitCode,rawPath:$rawPath,stderrPath:$stderrPath,tracePath:$trace},verifierStatus:$verifier,nextAction:(if $verifier=="PASS" then "independent diff and fresh evaluator" else "classify coding model/tool/policy/workspace/timeout failure" end)}' >"$out/result.json"
independent_rc=0
bash "$root/verification/verify-coding-level-evidence.sh" "$out" >"$out/independent-verifier.stdout" 2>"$out/independent-verifier.stderr" || independent_rc=$?
independent_status="$(jq -r '.status // "BLOCKED"' "$out/independent-verifier.json" 2>/dev/null || printf BLOCKED)"
jq --arg independentStatus "$independent_status" --argjson independentExitCode "$independent_rc" '. + {independentVerifierStatus:$independentStatus,independentVerifierExitCode:$independentExitCode,verifierStatus:(if .verifierStatus=="PASS" and $independentStatus=="PASS" then "PASS" else "NEEDS_WORK" end)}' "$out/result.json" >"$out/result.json.tmp" && mv -- "$out/result.json.tmp" "$out/result.json"
cat "$out/result.json"
[[ "$verifier" == PASS && "$independent_status" == PASS ]] || exit 2
