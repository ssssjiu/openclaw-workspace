#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
packet="$(jq -n --arg runDir "$root/loops/l3-demo/runs/approval-request-fixture" --arg flowId approval-request-fixture '{runDir:$runDir,flowId:$flowId,target:"loops/l3-demo/target.txt",plannedChange:"fixture"}')"
request="$(printf '%s' "$packet" | bash "$root/verification/build-approval-request.sh" l3-demo discord:334304017289314307)" || { printf 'APPROVAL_REQUEST_TEST_BLOCKED: helper rejected valid packet\n' >&2; exit 2; }
jq -e '(.approvalReady==true and (.flowId|length)>0 and (.revision|type)=="number" and (.targetHash|test("^[a-f0-9]{64}$")) and (.criteriaHash|test("^[a-f0-9]{64}$")) and (.workflowHash|test("^[a-f0-9]{64}$")) and (.evidenceHash|test("^[a-f0-9]{64}$")) and .__openclawCapabilityRequest.targetHash==.targetHash and .__openclawCapabilityRequest.evidenceHash==.evidenceHash)' <<<"$request" >/dev/null || { printf 'APPROVAL_REQUEST_TEST_BLOCKED: hash contract incomplete\n' >&2; exit 2; }
printf 'APPROVAL_REQUEST_CONTRACT_TEST_PASS\n'
