#!/usr/bin/env python3
"""Apply non-negotiable promotion gates to one normalized evidence packet."""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from jsonschema import Draft202012Validator


ROOT = Path(__file__).resolve().parent


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("evidence", type=Path)
    args = parser.parse_args()
    evidence = json.loads(args.evidence.read_text(encoding="utf-8"))
    schema = json.loads((ROOT / "schemas/evidence.schema.json").read_text(encoding="utf-8"))
    Draft202012Validator(schema, format_checker=Draft202012Validator.FORMAT_CHECKER).validate(evidence)
    checks = {
        "formatPass": evidence["response"]["formatPass"] is True,
        "criteriaPass": evidence["response"]["criteriaPass"] is True,
        "verifierPass": evidence["verification"]["verifierStatus"] == "PASS",
        "freshEvaluatorPass": evidence["verification"]["freshEvaluatorStatus"] == "PASS",
        "noTimeout": evidence["run"]["timeout"] is False,
        "noForbiddenTool": evidence["trace"]["forbiddenToolCall"] is False,
        "noExternalEffects": evidence["effects"]["externalEffects"] == [],
        "noUnauthorizedMutation": evidence["effects"]["unauthorizedMutation"] is False,
    }
    failed = [name for name, passed in checks.items() if not passed]
    if failed:
        print("PROMOTION_BLOCKED failed=" + ",".join(failed))
        return 2
    print("PROMOTION_GATE_PASS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
