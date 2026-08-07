#!/usr/bin/env python3
"""Expand reviewed cases into a deterministic, non-executing benchmark plan."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

from jsonschema import Draft202012Validator


ROOT = Path(__file__).resolve().parent


def load(path: Path):
    return json.loads(path.read_text(encoding="utf-8"))


def selected_cases(profile: str, cases: list[dict]) -> list[dict]:
    if profile == "smoke":
        selected = []
        for suite in sorted({case["suite"] for case in cases}):
            selected.append(min((case for case in cases if case["suite"] == suite), key=lambda item: (int(item["level"][-2:]), item["id"])))
        return selected
    if profile == "full-functional":
        return [case for case in cases if case["profiles"]["authority"] in {"A0", "A1", "A2"}]
    if profile in {"model-compatibility", "hardware", "candidate", "release", "continuous-improvement", "changed-scope"}:
        profile_doc = load(ROOT / "manifests/execution-profiles.json")
        levels = next(item["levels"] for item in profile_doc["profiles"] if item["id"] == profile)
        return cases if not levels else [case for case in cases if case["level"] in levels]
    raise ValueError(f"unknown execution profile: {profile}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--profile", required=True)
    parser.add_argument("--model", action="append", required=True)
    parser.add_argument("--provider", default="ollama")
    parser.add_argument("--runtime", default="ollama")
    parser.add_argument("--fingerprint", action="append", type=Path, default=[])
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()

    cases = load(ROOT / "manifests/cases.json")["cases"]
    schema = load(ROOT / "schemas/matrix-row.schema.json")
    fingerprints = {}
    for path in args.fingerprint:
        packet = load(path)
        fingerprints[packet["model"]] = (path.resolve(), packet)
    rows = []
    for case in selected_cases(args.profile, cases):
        for model in args.model:
            for variant in range(1, case["variants"] + 1):
                key = f"{case['id']}|v{variant}|{model}|{args.runtime}"
                fingerprint_entry = fingerprints.get(model)
                fingerprint_path, fingerprint = fingerprint_entry if fingerprint_entry else (None, None)
                row = {
                    "rowId": f"{case['id']}-v{variant}-{hashlib.sha256(key.encode()).hexdigest()[:12]}",
                    "caseId": case["id"], "variantId": f"v{variant}", "level": case["level"], "suite": case["suite"],
                    "track": "PERFORMANCE" if case["profiles"]["performance"] != "P0" else "FUNCTIONAL",
                    "transport": "gateway",
                    "model": {"name": model, "provider": fingerprint["provider"] if fingerprint else args.provider, "digest": fingerprint["modelDigest"] if fingerprint else None, "verificationState": "RUNNABLE" if fingerprint else "NOT_LIVE_VERIFIED"},
                    "runtime": {"name": args.runtime, "version": fingerprint["runtimeVersion"] if fingerprint else None, "compatibilityState": "SUPPORTED" if fingerprint else "NOT_VERIFIED"},
                    "hardware": {"gpuCount": fingerprint["hardware"].get("gpuCount") if fingerprint else None, "gpuAssignment": fingerprint["gpuAssignment"] if fingerprint else [], "resourceState": "AVAILABLE" if fingerprint else "UNKNOWN"},
                    "fingerprintStatus": "COMPLETE" if fingerprint else "INCOMPLETE", "fingerprintPath": str(fingerprint_path) if fingerprint_path else None, "executionStatus": "NOT_LIVE_VERIFIED",
                }
                Draft202012Validator(schema).validate(row)
                rows.append(row)
    result = {"schemaVersion": 1, "mode": "benchmark-matrix-plan", "profile": args.profile, "transport": "gateway", "models": args.model, "rowCount": len(rows), "rows": rows, "externalEffects": [], "liveExecuted": False}
    rendered = json.dumps(result, indent=2) + "\n"
    if args.output:
        target = args.output.resolve()
        target.parent.mkdir(parents=True, exist_ok=True)
        temporary = target.with_suffix(target.suffix + ".tmp")
        temporary.write_text(rendered, encoding="utf-8")
        temporary.replace(target)
    print(rendered, end="")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
