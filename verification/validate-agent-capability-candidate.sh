#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 1 ]] || { printf 'usage: %s <candidate.json>\n' "$0" >&2; exit 2; }
file="$1"
jq -e '
  type=="object" and .schemaVersion==1 and .status=="CANDIDATE_NOT_ACTIVE" and
  (.routingMode|type=="string") and (.prefixes|type=="object") and
  ([.agents|keys[]]|sort)==["coder","evaluator","main","orchestrator","research"] and
  all(.agents[];
    (.model|type=="string") and (.fallbackModels|type=="array") and
    (.role|type=="string" and length>0) and
    (.allowedCapabilities|type=="array") and (.deniedCapabilities|type=="array") and
    ((.allowedCapabilities|any(.=="external-message"))|not)
  ) and
  (.approvalRules.alwaysRequire|index("delete") and index("push") and index("deploy") and index("credential-change")) and
  .approvalRules.unknownRoute=="ask-or-main-review" and
  .approvalRules.lowConfidence=="do-not-mutate"
' "$file" >/dev/null || { printf '%s\n' 'AGENT_CAPABILITY_CANDIDATE_BLOCKED: contract invalid' >&2; exit 2; }
printf '%s\n' 'AGENT_CAPABILITY_CANDIDATE_PASS'
