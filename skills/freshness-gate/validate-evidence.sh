#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <evidence.json>\n' "$0" >&2; exit 2; fi
file="$1"
jq -e 'type=="object" and (.classification|IN("TIME_SENSITIVE","STABLE")) and (.asOf|type=="string" and length>0) and (.sources|type=="array") and (.claims|type=="array") and (.uncertainties|type=="array")' "$file" >/dev/null || { printf 'FRESHNESS_BLOCKED: evidence schema invalid\n' >&2; exit 2; }
if [[ "$(jq -r .classification "$file")" == TIME_SENSITIVE ]]; then
  jq -e '(.sources|length>0) and all(.sources[]; (.url|test("^https?://")) and (.claimIds|type=="array")) and (.claims|length>0) and all(.claims[]; (.id|type=="string") and (.text|type=="string") and (.evidence|type=="string" and length>0)) and (.effectiveDateOrVersion|type=="string" and length>0)' "$file" >/dev/null || { printf 'FRESHNESS_BLOCKED: time-sensitive evidence incomplete\n' >&2; exit 2; }
fi
printf '%s\n' 'FRESHNESS_PASS'
