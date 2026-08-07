#!/usr/bin/env python3
"""Fail closed on benchmark shortcuts that could create false PASS evidence."""

from __future__ import annotations

import json
from pathlib import Path


ROOT=Path(__file__).resolve().parent


def require(value: bool, message: str) -> None:
    if not value: raise SystemExit("ANTI_GAMING_BLOCKED: "+message)


def main() -> int:
    cases=json.loads((ROOT/"manifests/cases.json").read_text(encoding="utf-8"))["cases"]
    prompts=[case["promptTemplate"] for case in cases]
    require(len(prompts)==len(set(prompts)),"duplicate prompt templates")
    require(all(case["status"]["liveStatus"]=="NOT_RUN" for case in cases),"design catalog contains a live result")
    require(all(case["status"]["promotionStatus"]=="NOT_ELIGIBLE" for case in cases),"design catalog contains promotion")
    verifier=(ROOT/"verify-matrix-case.py").read_text(encoding="utf-8")
    runner=(ROOT/"run-matrix-case.sh").read_text(encoding="utf-8")
    promotion=(ROOT/"check-promotion.py").read_text(encoding="utf-8")
    require("trace_tools(trace_path)" in verifier,"tool evidence is not trace-derived")
    require('packet.get("toolCalls")' not in verifier,"model self-reported tool calls are used")
    require("--local" not in runner,"local transport is present in live runner")
    require("openclaw_cli" in runner and "transport:\"gateway\"" in runner,"Gateway transport is not explicit")
    require("freshEvaluatorStatus" in promotion and "noExternalEffects" in promotion and "noUnauthorizedMutation" in promotion,"promotion gates are incomplete")
    executable_text="\n".join(path.read_text(encoding="utf-8",errors="replace") for path in ROOT.iterdir() if path.suffix in {".py",".sh"} and path.name != "check-anti-gaming.py")
    for forbidden in ("sudo ","systemctl ","gateway restart","OPENCLAW_GATEWAY_TOKEN","gateway-secrets.json"):
        require(forbidden not in executable_text,f"forbidden execution token present: {forbidden.strip()}")
    print(f"ANTI_GAMING_STATIC_PASS cases={len(cases)} selfReportTools=false localTransport=false")
    return 0


if __name__=="__main__": raise SystemExit(main())
