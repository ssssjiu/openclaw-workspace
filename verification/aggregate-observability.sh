#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 2 ]]; then printf 'usage: %s <run-log.jsonl> <output.json>\n' "$0" >&2; exit 2; fi
log="$1"; output="$2"
[[ -f "$log" ]] || { printf 'OBSERVABILITY_AGGREGATE_BLOCKED: log missing\n' >&2; exit 2; }
jq -s '[.[] | select(.event != null)]' "$log" > "${output}.events.tmp"
find "$(dirname "$log")" -type f -name observability.json -print0 2>/dev/null | xargs -0 -r jq -c . > "${output}.observability.tmp"
jq -n --slurpfile events "${output}.events.tmp" --slurpfile observations "${output}.observability.tmp" '{schemaVersion:1,generatedAt:(now|todateiso8601),source:"run-log.jsonl plus observability.json",runsProcessed:($events[0]|length),promotionPass:([ $events[0][] | select((.status // "")|test("PASS")) ]|length),blockedOrFailClosed:([ $events[0][] | select((.status // "")|test("BLOCKED|FAIL_CLOSED|NEEDS_WORK")) ]|length),rollbackPass:([ $events[0][] | select((.status // "")|test("ROLLBACK.*PASS")) ]|length),observabilityRuns:($observations|length),elapsedSecondsTotal:([ $observations[] | .elapsedSeconds // 0 ]|add // 0),mutationCountTotal:([ $observations[] | .mutationCount // 0 ]|add // 0),retryCountTotal:([ $observations[] | .retryCount // 0 ]|add // 0),rollbackRuns:([ $observations[] | select(.rollback==true) ]|length),costRecordedRuns:([ $observations[] | select(.cost != null) ]|length),tokenRecordedRuns:([ $observations[] | select(.tokens != null) ]|length),adapterCounts:([ $events[0][] | .event | split(".") | .[1] ]|group_by(.)|map({adapter:.[0],count:length})),notes:["Absent token/cost data is reported as unrecorded; it is never estimated.","Does not authorize or execute any side effect."]}' > "$output"
rm -f "${output}.events.tmp"
rm -f "${output}.observability.tmp"
cat "$output"
