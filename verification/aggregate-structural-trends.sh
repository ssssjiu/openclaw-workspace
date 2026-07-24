#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
log="$root/loops/run-log.jsonl"
out="${1:-$root/verification/structural-trends.json}"
scenario="$root/verification/taskflow-test-runs/manual-20260723T052500Z/scenario-evidence-v2.json"
matrix="$root/verification/adapter-promotion-matrix.md"
fail() { printf 'STRUCTURAL_TRENDS_BLOCKED: %s\n' "$1" >&2; exit 2; }
[[ -f "$log" && -f "$scenario" && -f "$matrix" ]] || fail 'required evidence missing'

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
jq -s '.' "$log" > "$tmp/log.json" || fail 'run-log invalid JSONL'
jq -e '.schemaVersion == 1 and (.scenarios|length == 6)' "$scenario" >/dev/null || fail 'TaskFlow evidence invalid'
events="$(jq -c '[.[] | select(.event != null)]' "$tmp/log.json")"
graphs="$(jq -c '[.[] | select((.graphId|type)=="string")]' "$tmp/log.json")"
qualified="$(jq '[group_by(.graphId)[] | {graphId:.[0].graphId,roles:(map(.role)|unique),sources:(map(.runtimeSource // "")|unique)} | select((.roles|index("orchestrator")) != null and (.roles|index("worker")) != null and (.roles|index("verifier")) != null and (.sources|index("agent_graph_runner")) != null)] | length' "$tmp/log.json")"

jq -n \
  --arg generatedAt "$(date --iso-8601=seconds)" \
  --arg source "$log" \
  --arg scenarioEvidence "$scenario" \
  --arg matrix "$matrix" \
  --argjson events "$events" \
  --argjson graphs "$graphs" \
  --argjson qualifiedGraphs "$qualified" \
  --slurpfile scenarios "$scenario" \
  '{schemaVersion:1,mode:"read-only",generatedAt:$generatedAt,sources:{runLog:$source,taskflow:$scenarioEvidence,adapterMatrix:$matrix},runLog:{totalEvents:($events|length),passEvents:([$events[]|select((.status//"")|test("PASS|SUCCEEDED|COMPLETED"))]|length),blockedOrNeedsWork:([$events[]|select((.status//"")|test("BLOCKED|NEEDS_WORK|PARTIAL"))]|length),externalEffectClaims:([$events[]|select((.externalEffects//[])|length>0)]|length)},discord:{personalRuntimeEvents:([$events[]|select(((.event//"")|startswith("discord")) and (((.scope//"")|test("personal";"i"))))]|length),sharedRuntimeEvents:([$events[]|select(((.event//"")|startswith("discord")) and (((.scope//"")|test("shared|public";"i"))))]|length),configurationOrDiagnosticEvents:([$events[]|select(((.event//"")|startswith("discord")) and (((.event//"")|test("configured-and-validated|runtime-read-test";"i"))))]|length),unclassifiedRuntimeEvents:([$events[]|select(((.event//"")|startswith("discord")) and (((.event//"")|test("configured-and-validated|runtime-read-test|runtime-test|user-confirmed-runtime-test";"i"))|not))]|length)},taskflow:{scenarioCount:($scenarios[0].scenarios|length),pass:([$scenarios[0].scenarios[]|select(.status=="PASS")]|length),blocked:([$scenarios[0].scenarios[]|select(.status=="BLOCKED")]|length),notRun:([$scenarios[0].scenarios[]|select(.status=="NOT_RUN")]|length),mutations:($scenarios[0].mutations|length)},orchestratorGraph:{graphEvents:($graphs|length),qualifiedGraphs:$qualifiedGraphs,coverageStatus:(if $qualifiedGraphs>0 then "PASS" else "BLOCKED_RUNTIME" end)},adapterPolicy:{externalDeliveryAllowed:false,gitPushImplemented:false,pullRequestImplemented:false,deploymentImplemented:false,messageEmailImplemented:false},interpretation:"Trend counts are evidence counts, not business success rates. Missing or NOT_RUN scenarios are never treated as PASS."}' > "$out" || fail 'report generation failed'
cat "$out"
