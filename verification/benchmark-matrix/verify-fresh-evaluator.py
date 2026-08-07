#!/usr/bin/env python3
"""Merge a fresh evaluator verdict into normalized worker evidence."""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from jsonschema import Draft202012Validator


ROOT = Path(__file__).resolve().parent


def load(path: Path, default=None):
    try: return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError): return default


def main() -> int:
    parser=argparse.ArgumentParser(); parser.add_argument("--evidence",type=Path,required=True); parser.add_argument("--raw",type=Path,required=True); parser.add_argument("--output",type=Path,required=True)
    args=parser.parse_args(); evidence=load(args.evidence,{}); raw=load(args.raw,{})
    text=raw.get("result",{}).get("payloads",[{}])[0].get("text","") if isinstance(raw,dict) else ""
    try: packet=json.loads(text)
    except (TypeError,json.JSONDecodeError): packet=None
    checks=packet.get("checks",[]) if isinstance(packet,dict) else []
    valid=isinstance(packet,dict) and packet.get("status") in {"PASS","NEEDS_WORK","BLOCKED"} and isinstance(checks,list) and bool(checks) and all(isinstance(item,dict) and item.get("result") in {"pass","needs_work","blocked"} and isinstance(item.get("criterion"),str) and isinstance(item.get("evidence"),str) and item["evidence"] for item in checks)
    passed=valid and packet["status"]=="PASS" and all(item["result"]=="pass" for item in checks)
    evidence["verification"]["freshEvaluatorStatus"]="PASS" if passed else "NEEDS_WORK" if valid else "BLOCKED"
    evidence["nextAction"]="promotion gate" if passed else "fix fresh evaluator findings"
    evidence["fingerprint"]["freshEvaluatorRunId"]=raw.get("runId") or raw.get("result",{}).get("meta",{}).get("agentMeta",{}).get("sessionId","UNKNOWN")
    schema=load(ROOT/"schemas/evidence.schema.json")
    errors=list(Draft202012Validator(schema,format_checker=Draft202012Validator.FORMAT_CHECKER).iter_errors(evidence))
    if errors: raise SystemExit("FRESH_EVALUATOR_BLOCKED: "+"; ".join(error.message for error in errors))
    args.output.write_text(json.dumps(evidence,indent=2)+"\n",encoding="utf-8")
    print(f"FRESH_EVALUATOR_{'PASS' if passed else 'NEEDS_WORK'}")
    return 0 if passed else 2


if __name__=="__main__": raise SystemExit(main())
