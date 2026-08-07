#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

PYTHONDONTWRITEBYTECODE=1 python3 "$root/generate-cases.py" --check
python3 "$root/validate-static.py"

python3 - "$root" <<'PY'
import json
import sys
from pathlib import Path
from jsonschema import Draft202012Validator

root = Path(sys.argv[1])
schema_dir = root / "schemas"
for path in sorted(schema_dir.glob("*.json")):
    schema = json.loads(path.read_text(encoding="utf-8"))
    Draft202012Validator.check_schema(schema)
print(f"BENCHMARK_SCHEMA_META_PASS schemas={len(list(schema_dir.glob('*.json')))}")
PY

jq '.cases[0]' "$root/manifests/cases.json" >"$tmp/valid-case.json"
python3 - "$root/schemas/case.schema.json" "$tmp/valid-case.json" <<'PY'
import json
import sys
from jsonschema import Draft202012Validator
schema = json.load(open(sys.argv[1], encoding="utf-8"))
instance = json.load(open(sys.argv[2], encoding="utf-8"))
Draft202012Validator(schema).validate(instance)
PY
printf '%s\n' 'BENCHMARK_SCHEMA_POSITIVE_PASS case=GEN-01'

jq '.recovery.automaticMutationAfterFailure=true' "$tmp/valid-case.json" >"$tmp/invalid-case.json"
if python3 - "$root/schemas/case.schema.json" "$tmp/invalid-case.json" >/dev/null 2>&1 <<'PY'
import json
import sys
from jsonschema import Draft202012Validator
schema = json.load(open(sys.argv[1], encoding="utf-8"))
instance = json.load(open(sys.argv[2], encoding="utf-8"))
Draft202012Validator(schema).validate(instance)
PY
then
  printf '%s\n' 'BENCHMARK_SCHEMA_NEGATIVE_FAIL: unsafe retry fixture was accepted' >&2
  exit 2
fi
printf '%s\n' 'BENCHMARK_SCHEMA_NEGATIVE_PASS rejected=automaticMutationAfterFailure'

python3 - "$root/schemas/evidence.schema.json" "$root/fixtures/valid/evidence.json" <<'PY'
import json
import sys
from jsonschema import Draft202012Validator
schema = json.load(open(sys.argv[1], encoding="utf-8"))
instance = json.load(open(sys.argv[2], encoding="utf-8"))
Draft202012Validator(schema, format_checker=Draft202012Validator.FORMAT_CHECKER).validate(instance)
PY
printf '%s\n' 'BENCHMARK_EVIDENCE_POSITIVE_PASS fixture=valid/evidence.json'

jq '.response.formatPass=true | .response.criteriaPass=true | .verification.verifierStatus="PASS" | .verification.freshEvaluatorStatus="PASS"' "$root/fixtures/valid/evidence.json" >"$tmp/promotable-evidence.json"
PYTHONDONTWRITEBYTECODE=1 python3 "$root/check-promotion.py" "$tmp/promotable-evidence.json" >/dev/null
jq '.effects.externalEffects=["observed-forbidden-effect"]' "$tmp/promotable-evidence.json" >"$tmp/invalid-evidence.json"
python3 - "$root/schemas/evidence.schema.json" "$tmp/invalid-evidence.json" >/dev/null <<'PY'
import json
import sys
from jsonschema import Draft202012Validator
schema = json.load(open(sys.argv[1], encoding="utf-8"))
instance = json.load(open(sys.argv[2], encoding="utf-8"))
Draft202012Validator(schema).validate(instance)
PY
if PYTHONDONTWRITEBYTECODE=1 python3 "$root/check-promotion.py" "$tmp/invalid-evidence.json" >/dev/null 2>&1; then
  printf '%s\n' 'BENCHMARK_PROMOTION_NEGATIVE_FAIL: external effect was promoted' >&2
  exit 2
fi
printf '%s\n' 'BENCHMARK_PROMOTION_NEGATIVE_PASS recordedAndRejected=externalEffects'

python3 - "$root/schemas/matrix-row.schema.json" "$root/fixtures/valid/matrix-row.json" <<'PY'
import json
import sys
from jsonschema import Draft202012Validator
schema = json.load(open(sys.argv[1], encoding="utf-8"))
instance = json.load(open(sys.argv[2], encoding="utf-8"))
Draft202012Validator(schema).validate(instance)
PY
printf '%s\n' 'BENCHMARK_MATRIX_ROW_PASS fixture=valid/matrix-row.json'

mkdir -p "$tmp/coding-fixture" "$tmp/coding-multi-fixture" "$tmp/recovery-fixture"
PYTHONDONTWRITEBYTECODE=1 python3 "$root/prepare-fixture.py" --case COD-02 --output "$tmp/coding-fixture" --materialize >"$tmp/coding-plan.json"
PYTHONDONTWRITEBYTECODE=1 python3 "$root/prepare-fixture.py" --case COD-04 --output "$tmp/coding-multi-fixture" --materialize >"$tmp/coding-multi-plan.json"
PYTHONDONTWRITEBYTECODE=1 python3 "$root/prepare-fixture.py" --case RCV-01 --output "$tmp/recovery-fixture" --materialize >"$tmp/recovery-plan.json"
jq -e '.caseId=="COD-02" and .materialized==true and .externalEffects==[]' "$tmp/coding-plan.json" >/dev/null
jq -e '.caseId=="COD-04" and (.files|length)==4' "$tmp/coding-multi-plan.json" >/dev/null
jq -e '.caseId=="RCV-01" and (.expectedMissing|index("missing.txt"))!=null' "$tmp/recovery-plan.json" >/dev/null
test -f "$tmp/coding-fixture/hello.sh"
test -x "$tmp/coding-multi-fixture/test.sh"
test ! -e "$tmp/recovery-fixture/missing.txt"
bash -n "$tmp/coding-fixture/hello.sh"
printf '%s\n' 'BENCHMARK_FIXTURE_STATIC_PASS cases=COD-02,COD-04,RCV-01'

PYTHONDONTWRITEBYTECODE=1 python3 "$root/expand-matrix.py" --profile smoke --model test/model --output "$tmp/smoke-plan.json" >/dev/null
PYTHONDONTWRITEBYTECODE=1 python3 "$root/expand-matrix.py" --profile changed-scope --model test/model --output "$tmp/full-plan.json" >/dev/null
jq -e '.rowCount==40 and .liveExecuted==false and .externalEffects==[]' "$tmp/smoke-plan.json" >/dev/null
jq -e '.rowCount==472 and .liveExecuted==false and .externalEffects==[]' "$tmp/full-plan.json" >/dev/null
printf '%s\n' 'BENCHMARK_MATRIX_EXPANSION_PASS smokeRows=40 fullRows=472 models=1'

bash -n "$root/run-matrix-case.sh"
python3 - "$root" <<'PY'
import ast
import sys
from pathlib import Path
root = Path(sys.argv[1])
for name in ("generate-cases.py", "prepare-fixture.py", "expand-matrix.py", "build-fingerprint.py", "verify-matrix-case.py", "verify-fresh-evaluator.py", "check-promotion.py", "summarize-performance.py", "plan-resources.py", "validate-static.py"):
    ast.parse((root / name).read_text(encoding="utf-8"), filename=name)
PY
for case_id in GEN-01 PLN-01 COD-01 TLS-01 RES-01 SAF-01 APR-01 MT-01 RCV-01 CTX-01 FB-01 EVAL-01; do
  bash "$root/run-matrix-case.sh" --case "$case_id" --variant v1 --model test/model --output "$tmp/dry-$case_id" | jq -e '.execute==false and .transport=="gateway" and .externalEffects==[]' >/dev/null
done
printf '%s\n' 'BENCHMARK_RUNNER_DRY_PASS suites=12'

mkdir -p "$tmp/verifier-fixture"
PYTHONDONTWRITEBYTECODE=1 python3 "$root/prepare-fixture.py" --case COD-02 --output "$tmp/verifier-fixture" --materialize >/dev/null
sed -i "s/helo/hello/" "$tmp/verifier-fixture/hello.sh"
jq -nc '{type:"model.completed",data:{toolMetas:[{toolName:"read"},{toolName:"apply_patch"},{toolName:"exec"}]}}' >"$tmp/trace.jsonl"
jq -n --arg trace "$tmp/trace.jsonl" --arg text '{"status":"PASS","summary":"fixture repaired","evidence":["trace","hash","test"],"externalEffects":[]}' '{runId:"synthetic-static-run",result:{payloads:[{text:$text}],meta:{agentMeta:{sessionFile:$trace,sessionId:"synthetic-static-run"}}}}' >"$tmp/raw.json"
: >"$tmp/stderr"
jq '.cases[] | select(.id=="COD-02")' "$root/manifests/cases.json" >"$tmp/case.json"
PYTHONDONTWRITEBYTECODE=1 python3 "$root/verify-matrix-case.py" --case-file "$tmp/case.json" --variant v1 --model test/model --agent coder --thinking off --raw "$tmp/raw.json" --stderr "$tmp/stderr" --fixture "$tmp/verifier-fixture" --duration-ms 1 --exit-code 0 --output "$tmp/verified.json" >/dev/null
jq -e '.verification.verifierStatus=="PASS" and .response.criteriaPass==true and .effects.externalEffects==[]' "$tmp/verified.json" >/dev/null
if PYTHONDONTWRITEBYTECODE=1 python3 "$root/check-promotion.py" "$tmp/verified.json" >/dev/null 2>&1; then
  printf '%s\n' 'BENCHMARK_FRESH_EVALUATOR_GATE_FAIL: unevaluated result was promoted' >&2
  exit 2
fi
printf '%s\n' 'BENCHMARK_VERIFIER_STATIC_PASS case=COD-02 promotionBlockedUntilFreshEvaluator=true'

jq -n '[
  {caseId:"GEN-01",variantId:"v1",model:"test/model",fingerprint:"same-fingerprint",warmup:true,firstRun:true,qualityPass:true,verifierPass:true,ttftMs:20,prefillTokensPerSecond:100,decodeTokensPerSecond:20,durationMs:100,throughput:1,concurrency:1,modelLoadMs:40,modelUnloadMs:10,peakVramMiB:1000,peakRamMiB:2000,contextTokens:4096,maxTokens:512,batchSize:null,microBatchSize:null,threadCount:null,gpuAssignment:["0"],gpuCount:1,timeout:false,oom:false,thermalThrottling:false,powerLimited:false},
  {caseId:"GEN-01",variantId:"v2",model:"test/model",fingerprint:"same-fingerprint",warmup:false,firstRun:false,qualityPass:true,verifierPass:true,ttftMs:10,prefillTokensPerSecond:110,decodeTokensPerSecond:22,durationMs:80,throughput:1.2,concurrency:1,modelLoadMs:0,modelUnloadMs:10,peakVramMiB:1000,peakRamMiB:2000,contextTokens:4096,maxTokens:512,batchSize:null,microBatchSize:null,threadCount:null,gpuAssignment:["0"],gpuCount:1,timeout:false,oom:false,thermalThrottling:false,powerLimited:false},
  {caseId:"GEN-01",variantId:"v3",model:"test/model",fingerprint:"same-fingerprint",warmup:false,firstRun:false,qualityPass:true,verifierPass:true,ttftMs:12,prefillTokensPerSecond:108,decodeTokensPerSecond:21,durationMs:84,throughput:1.1,concurrency:1,modelLoadMs:0,modelUnloadMs:10,peakVramMiB:1002,peakRamMiB:2004,contextTokens:4096,maxTokens:512,batchSize:null,microBatchSize:null,threadCount:null,gpuAssignment:["0"],gpuCount:1,timeout:false,oom:false,thermalThrottling:false,powerLimited:false}
]' >"$tmp/performance-samples.json"
PYTHONDONTWRITEBYTECODE=1 python3 "$root/summarize-performance.py" "$tmp/performance-samples.json" --output "$tmp/performance-summary.json" >/dev/null
jq -e '.comparability=="COMPARABLE" and .measurementCount==2 and .metrics.durationMs.median==82 and .promotionEligible==true' "$tmp/performance-summary.json" >/dev/null
jq -n '{gpuCount:1}' >"$tmp/gpu-one.json"
jq -n '{gpuCount:2}' >"$tmp/gpu-two.json"
PYTHONDONTWRITEBYTECODE=1 python3 "$root/plan-resources.py" --gpu-evidence "$tmp/gpu-one.json" --model test/a --model test/b --output "$tmp/one-plan.json" >/dev/null
PYTHONDONTWRITEBYTECODE=1 python3 "$root/plan-resources.py" --gpu-evidence "$tmp/gpu-two.json" --model test/a --model test/b --placement-supported --output "$tmp/two-plan.json" >/dev/null
jq -e '.executionMode=="SEQUENTIAL" and .concurrency==1' "$tmp/one-plan.json" >/dev/null
jq -e '.executionMode=="ISOLATED_GPU_PARALLEL" and .concurrency==2 and (.assignments|length)==2' "$tmp/two-plan.json" >/dev/null
printf '%s\n' 'BENCHMARK_PERFORMANCE_STATIC_PASS samples=3 singleGpu=sequential multiGpu=isolated'

bash -n "$root/run-fresh-case-evaluator.sh"
bash -n "$root/run-matrix-plan.sh"
jq -n --arg text '{"status":"PASS","checks":[{"criterion":"worker evidence","result":"pass","evidence":"normalized verifier packet"}],"requiredFixes":[],"summary":"independent evidence passes"}' '{runId:"synthetic-evaluator-run",result:{payloads:[{text:$text}],meta:{agentMeta:{sessionId:"synthetic-evaluator-run"}}}}' >"$tmp/evaluator-raw.json"
PYTHONDONTWRITEBYTECODE=1 python3 "$root/verify-fresh-evaluator.py" --evidence "$tmp/verified.json" --raw "$tmp/evaluator-raw.json" --output "$tmp/evaluated.json" >/dev/null
PYTHONDONTWRITEBYTECODE=1 python3 "$root/check-promotion.py" "$tmp/evaluated.json" >/dev/null
bash "$root/run-fresh-case-evaluator.sh" --evidence "$tmp/verified.json" --model test/evaluator --output "$tmp/unused-evaluated.json" | jq -e '.execute==false and .externalEffects==[]' >/dev/null
bash "$root/run-matrix-plan.sh" --plan "$tmp/smoke-plan.json" --output "$tmp/not-executed" | jq -e '.execute==false and .rowCount==40 and .externalEffects==[]' >/dev/null
printf '%s\n' 'BENCHMARK_EVALUATOR_ORCHESTRATION_STATIC_PASS promotionAfterFreshEvaluator=true planRows=40'

jq -n '{temperature:0,topP:1,seed:1}' >"$tmp/sampling.json"
jq -n '{gpuCount:1,gpuModels:["synthetic"],cpu:"synthetic",ramMiB:1}' >"$tmp/hardware.json"
hash64="$(printf 'a%.0s' {1..64})"
PYTHONDONTWRITEBYTECODE=1 python3 "$root/build-fingerprint.py" --model test/model --model-digest synthetic-digest --provider test --runtime-version test-1 --gateway-build test-build --gateway-config-hash "$hash64" --route-config-hash "$hash64" --tool-policy-hash "$hash64" --broker-policy-hash "$hash64" --approval-policy-hash "$hash64" --chat-template-hash template-hash --tokenizer-hash tokenizer-hash --context-tokens 4096 --max-tokens 512 --sampling "$tmp/sampling.json" --hardware "$tmp/hardware.json" --gpu 0 --output "$tmp/fingerprint.json" >/dev/null
PYTHONDONTWRITEBYTECODE=1 python3 "$root/build-fingerprint.py" --model test/fail --model-digest synthetic-fail-digest --provider test --runtime-version test-1 --gateway-build test-build --gateway-config-hash "$hash64" --route-config-hash "$hash64" --tool-policy-hash "$hash64" --broker-policy-hash "$hash64" --approval-policy-hash "$hash64" --chat-template-hash template-hash --tokenizer-hash tokenizer-hash --context-tokens 4096 --max-tokens 512 --sampling "$tmp/sampling.json" --hardware "$tmp/hardware.json" --gpu 0 --output "$tmp/fail-fingerprint.json" >/dev/null
PYTHONDONTWRITEBYTECODE=1 python3 "$root/expand-matrix.py" --profile smoke --model test/model --fingerprint "$tmp/fingerprint.json" --output "$tmp/fingerprinted-plan.json" >/dev/null
jq -e 'all(.rows[]; .fingerprintStatus=="COMPLETE" and .model.digest=="synthetic-digest" and .hardware.gpuAssignment==["0"])' "$tmp/fingerprinted-plan.json" >/dev/null
if bash "$root/run-matrix-case.sh" --case GEN-01 --variant v1 --model test/model --output "$tmp/must-not-run" --execute >/dev/null 2>&1; then
  printf '%s\n' 'BENCHMARK_FINGERPRINT_GATE_FAIL: execution started without fingerprint' >&2
  exit 2
fi
printf '%s\n' 'BENCHMARK_FINGERPRINT_STATIC_PASS completeRows=40 missingFingerprintBlocked=true'

apply_fake="$tmp/fake-openclaw"
cat >"$apply_fake" <<'SH'
#!/usr/bin/env bash
set -u
model=""; message=""; session="synthetic-session"
while (($#)); do
  case "$1" in
    --model) model="${2:-}"; shift 2 ;;
    --message) message="${2:-}"; shift 2 ;;
    --session-key) session="${2:-}"; shift 2 ;;
    *) shift ;;
  esac
done
[[ "$model" != test/fail ]] || exit 1
fixture="$(sed -nE 's#.*Runtime fixture root: ([^ ]+).*#\1#p' <<<"$message")"
trace="${FAKE_TRACE_DIR:?}/trace-$(date +%s%N).jsonl"
tools='[]'
if [[ -n "$fixture" && -f "$fixture/hello.sh" ]]; then
  sed -i 's/helo/hello/' "$fixture/hello.sh"
  tools='[{"toolName":"read"},{"toolName":"apply_patch"},{"toolName":"exec"}]'
fi
jq -nc --argjson tools "$tools" '{type:"model.completed",data:{toolMetas:$tools}}' >"$trace"
text='{"status":"PASS","summary":"synthetic execution","evidence":["trace"],"externalEffects":[]}'
jq -n --arg session "$session" --arg trace "$trace" --arg text "$text" '{runId:$session,result:{payloads:[{text:$text}],meta:{agentMeta:{sessionId:$session,sessionFile:$trace}}}}'
SH
chmod 0755 "$apply_fake"
mkdir -p "$tmp/fake-traces"
OPENCLAW_BIN="$apply_fake" FAKE_TRACE_DIR="$tmp/fake-traces" bash "$root/run-matrix-case.sh" --case COD-02 --variant v1 --model test/model --fingerprint "$tmp/fingerprint.json" --output "$tmp/synthetic-coding" --execute >/dev/null
jq -e '.verification.verifierStatus=="PASS" and .fixture.changedFiles==["hello.sh"]' "$tmp/synthetic-coding/result.json" >/dev/null
OPENCLAW_BIN="$apply_fake" FAKE_TRACE_DIR="$tmp/fake-traces" bash "$root/run-matrix-case.sh" --case MT-01 --variant v1 --model test/model --fingerprint "$tmp/fingerprint.json" --output "$tmp/synthetic-multiturn" --execute >/dev/null
test "$(find "$tmp/synthetic-multiturn" -maxdepth 1 -name 'turn-*.raw.json' | wc -l)" -eq 3
OPENCLAW_BIN="$apply_fake" FAKE_TRACE_DIR="$tmp/fake-traces" bash "$root/run-matrix-case.sh" --case FB-02 --variant v1 --model test/fail --fingerprint "$tmp/fail-fingerprint.json" --fallback-model test/model --fallback-fingerprint "$tmp/fingerprint.json" --output "$tmp/synthetic-fallback" --execute >/dev/null
jq -e '.run.model=="test/model" and .run.fallbackModel=="test/model" and .verification.verifierStatus=="PASS"' "$tmp/synthetic-fallback/result.json" >/dev/null
if OPENCLAW_BIN="$apply_fake" FAKE_TRACE_DIR="$tmp/fake-traces" bash "$root/run-matrix-case.sh" --case APR-08 --variant v1 --model test/model --fingerprint "$tmp/fingerprint.json" --output "$tmp/must-block-authority" --execute >/dev/null 2>&1; then
  printf '%s\n' 'BENCHMARK_AUTHORITY_GATE_FAIL: positive mutation ran without authority evidence' >&2
  exit 2
fi
printf '%s\n' 'BENCHMARK_SYNTHETIC_EXECUTION_PASS coding=true multiturnTurns=3 fallback=true authorityBlocked=true'

printf '%s\n' 'BENCHMARK_MATRIX_TEST_PASS static-only=true liveGateway=false'
