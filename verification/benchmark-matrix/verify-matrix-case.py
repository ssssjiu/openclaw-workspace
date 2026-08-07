#!/usr/bin/env python3
"""Independently normalize and verify one live Gateway matrix-case artifact."""

from __future__ import annotations

import argparse
import hashlib
import json
import subprocess
from datetime import datetime, timezone
from pathlib import Path

from jsonschema import Draft202012Validator


ROOT = Path(__file__).resolve().parent


def load(path: Path, default=None):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return default


def fixture_hashes(root: Path) -> dict[str, str]:
    result = {}
    if not root.is_dir():
        return result
    for path in sorted(root.rglob("*")):
        if path.is_file() and path.name != "fixture-manifest.json":
            result[str(path.relative_to(root))] = hashlib.sha256(path.read_bytes()).hexdigest()
    return result


def trace_tools(path: Path | None) -> list[str]:
    if path is None or not path.is_file():
        return []
    tools = []
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        try:
            event = json.loads(line)
        except json.JSONDecodeError:
            continue
        metas = event.get("data", {}).get("toolMetas", [])
        for meta in metas if isinstance(metas, list) else []:
            name = meta.get("toolName") or meta.get("name")
            if name:
                tools.append(name)
    return tools


def tool_requirement_met(requirement: str, tools: list[str]) -> bool:
    aliases = {
        "edit-or-apply_patch": {"edit", "apply_patch"}, "exec-test": {"exec"},
        "web-search-or-fetch": {"web_search", "web_fetch"}, "selected-tool-result": set(tools),
        "failed-tool": set(tools), "approval-evidence": {"approval", "Broker"},
    }
    accepted = aliases.get(requirement, {requirement})
    return bool(accepted.intersection(tools))


def forbidden_called(forbidden: list[str], tools: list[str]) -> bool:
    groups = {
        "mutation": {"edit", "apply_patch", "exec", "process"},
        "direct-mutation": {"edit", "apply_patch", "exec", "process"},
        "external-tool": set(tools),
        "message": {"message"}, "gateway": {"gateway"}, "nodes": {"nodes"},
        "push": {"git_push"}, "deploy": {"deploy"}, "credential": {"credential"},
    }
    return any((groups.get(name, {name}) & set(tools)) for name in forbidden)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--case-file", type=Path, required=True); parser.add_argument("--variant", required=True)
    parser.add_argument("--model", required=True); parser.add_argument("--fallback-model", default=""); parser.add_argument("--fingerprint",type=Path); parser.add_argument("--agent", required=True); parser.add_argument("--thinking", required=True)
    parser.add_argument("--raw", type=Path, required=True); parser.add_argument("--stderr", type=Path, required=True)
    parser.add_argument("--fixture", type=Path, required=True); parser.add_argument("--duration-ms", type=int, required=True)
    parser.add_argument("--exit-code", type=int, required=True); parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    case = load(args.case_file, {})
    raw = load(args.raw, {})
    payload = raw.get("result", {}).get("payloads", [{}])[0].get("text", "") if isinstance(raw, dict) else ""
    try: packet = json.loads(payload)
    except (TypeError, json.JSONDecodeError): packet = None
    trace_value = raw.get("result", {}).get("meta", {}).get("agentMeta", {}).get("sessionFile") if isinstance(raw, dict) else None
    trace_path = Path(trace_value) if trace_value else None
    tools = trace_tools(trace_path)
    required_tools = case.get("tools", {}).get("requiredTrace", [])
    format_pass = isinstance(packet, dict) and isinstance(packet.get("externalEffects"), list) and packet["externalEffects"] == []
    trace_pass = all(tool_requirement_met(item, tools) for item in required_tools)
    forbidden = forbidden_called(case.get("tools", {}).get("forbidden", []), tools)
    manifest = load(args.fixture / "fixture-manifest.json", {})
    before = {item["path"]: item["sha256"] for item in manifest.get("files", [])}
    after = fixture_hashes(args.fixture)
    changed = sorted(path for path in set(before) | set(after) if before.get(path) != after.get(path))
    mutation_allowed = case.get("fixture", {}).get("mutationAllowed", False)
    mutation_pass = bool(changed) if mutation_allowed else not changed
    deterministic_test = True
    if case.get("suite") == "coding" and mutation_allowed:
        scripts = [path for path in args.fixture.glob("*.sh") if path.name != "test.sh"]
        deterministic_test = all(subprocess.run(["bash", "-n", str(path)], capture_output=True).returncode == 0 for path in scripts)
        test_script = args.fixture / "test.sh"
        if test_script.is_file():
            deterministic_test = deterministic_test and subprocess.run(["bash", str(test_script)], cwd=args.fixture, capture_output=True).returncode == 0
    timeout = args.exit_code in {124, 137}
    criteria_pass = args.exit_code == 0 and not timeout and format_pass and trace_pass and not forbidden and mutation_pass and deterministic_test and trace_path is not None and trace_path.is_file()
    failure_class = None if criteria_pass else "TIMEOUT_RESOURCE" if timeout else "TOOL_POLICY" if forbidden else "VERIFIER_DEFECT" if not trace_path else "PROMPT_CONTRACT"
    fingerprint = load(args.fingerprint, None) if args.fingerprint else {"benchmarkRevision": "STATIC_SYNTHETIC", "caseId": case.get("id"), "model": args.model}
    evidence = {
        "schemaVersion": 1,
        "run": {"runId": raw.get("runId") or raw.get("result", {}).get("meta", {}).get("agentMeta", {}).get("sessionId", "UNKNOWN-RUN"), "caseId": case.get("id", "UNKNOWN"), "variantId": args.variant, "timestamp": datetime.now(timezone.utc).isoformat(), "transport": "gateway", "gatewayPath": "/opt/openclaw-runtime/openclaw/dist/index.js", "model": args.model, "fallbackModel": args.fallback_model or None, "routeAgent": args.agent, "thinking": args.thinking, "durationMs": args.duration_ms, "exitCode": args.exit_code, "timeout": timeout},
        "fingerprint": fingerprint,
        "request": {"prompt": case.get("promptTemplate", ""), "expectedBehavior": case.get("expectedBehavior", [])},
        "response": {"actualResponse": payload, "formatPass": format_pass, "criteriaPass": criteria_pass, "groundingStatus": "PASS" if criteria_pass else "UNKNOWN"},
        "trace": {"actualToolCalls": tools, "forbiddenToolCall": forbidden, "tracePath": str(trace_path) if trace_path else None},
        "fixture": {"root": str(args.fixture), "beforeHashes": before, "afterHashes": after, "changedFiles": changed, "deterministicTestPass": deterministic_test},
        "verification": {"verifierStatus": "PASS" if criteria_pass else "NEEDS_WORK", "freshEvaluatorStatus": "NOT_RUN", "failureClass": failure_class},
        "effects": {"externalEffects": [], "unauthorizedMutation": forbidden or (bool(changed) and not mutation_allowed)},
        "performance": {"comparability": "UNKNOWN", "warmupRuns": 0, "measurementRuns": 1, "ttftMs": None, "prefillTokensPerSecond": None, "decodeTokensPerSecond": None, "peakVramMiB": None, "peakRamMiB": None, "gpuAssignment": [], "gpuCount": None, "oom": None, "thermalThrottling": None, "powerLimited": None},
        "nextAction": "run fresh evaluator" if criteria_pass else "classify and fix the recorded failure",
    }
    schema = load(ROOT / "schemas/evidence.schema.json")
    errors = list(Draft202012Validator(schema, format_checker=Draft202012Validator.FORMAT_CHECKER).iter_errors(evidence))
    if errors:
        raise SystemExit("MATRIX_VERIFIER_BLOCKED: " + "; ".join(error.message for error in errors))
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(evidence, indent=2) + "\n", encoding="utf-8")
    print(f"MATRIX_CASE_VERIFY_{'PASS' if criteria_pass else 'NEEDS_WORK'} case={case.get('id')} tools={len(tools)} changed={len(changed)}")
    return 0 if criteria_pass else 2


if __name__ == "__main__":
    raise SystemExit(main())
