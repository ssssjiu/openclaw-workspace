#!/usr/bin/env bash
set -euo pipefail

fail() { echo "TASKFLOW_CLASSIFICATION_BLOCKED: $*" >&2; exit 1; }
command -v jq >/dev/null || fail 'jq is required'

if [[ $# -gt 1 ]]; then fail 'usage: classify-taskflows.sh [inventory.json]'; fi
tmp_input=$(mktemp /tmp/openclaw-taskflow-inventory.XXXXXX)
trap 'rm -f "$tmp_input"' EXIT
if [[ $# -eq 1 ]]; then
  [[ -f "$1" ]] || fail "inventory not found: $1"
  inventory_source="$1"
  cp -- "$1" "$tmp_input"
else
  inventory_source='stdin'
  cat > "$tmp_input"
fi

jq -e '(.flows // .) | type == "array"' "$tmp_input" >/dev/null \
  || fail 'inventory must be a flow array or an object with .flows array'

collected_at=$(date --iso-8601=seconds)

jq -n \
  --arg collectedAt "$collected_at" \
  --arg source "$inventory_source" \
  --slurpfile inventory "$tmp_input" '
  def rows: ($inventory[0].flows // $inventory[0]);
  def text: (. // "") | tostring | ascii_downcase;
  def verification_marker:
    ((.controllerId|text) + " " + (.goal|text))
    | test("test|diagnostic|verification|fixture|live|l3-demo|recovery|timeout|checkpoint|approval-transport|orchestrator-graph");
  def namespace:
    if verification_marker then "verification/*"
    else "production/*"
    end;
  def action:
    if (.status|text) == "waiting" or (.status|text) == "blocked"
    then "needs_owner_action"
    else "preserve_evidence"
    end;
  {
    schemaVersion: 1,
    mode: "read-only-classification",
    collectedAt: $collectedAt,
    source: $source,
    policy: {
      stateChanges: [],
      automaticDeletion: false,
      note: "Classification does not cancel, resume, delete, or mutate a flow."
    },
    flows: [rows[] | {
      flowId: (.flowId // "UNKNOWN"),
      controllerId: (.controllerId // "UNKNOWN"),
      status: (.status // "UNKNOWN"),
      revision: (.revision // null),
      currentStep: (.currentStep // null),
      updatedAt: (.updatedAt // null),
      namespace: namespace,
      classification: (if namespace == "production/*" then "production_candidate" else "verification_or_fixture" end),
      recommendedAction: action,
      ownerActionRequired: (action == "needs_owner_action")
    }],
    summary: {
      total: ([rows[]] | length),
      byNamespace: {
        production: ([rows[] | select(namespace == "production/*")] | length),
        verification: ([rows[] | select(namespace == "verification/*")] | length)
      },
      ownerActionRequired: ([rows[] | select(action == "needs_owner_action")] | length),
      productionOwnerActionRequired: ([rows[] | select(namespace == "production/*" and action == "needs_owner_action")] | length),
      verificationOwnerActionRequired: ([rows[] | select(namespace == "verification/*" and action == "needs_owner_action")] | length)
    }
  }'
