#!/usr/bin/env python3
"""Report whether implementation is statically ready for the first live benchmark."""

from __future__ import annotations

import argparse
import ast
import json
from pathlib import Path


ROOT=Path(__file__).resolve().parent; WORKSPACE=ROOT.parent.parent


def load(path: Path): return json.loads(path.read_text(encoding="utf-8"))
def require(value: bool,message: str) -> None:
    if not value: raise ValueError(message)


def main() -> int:
    parser=argparse.ArgumentParser(); parser.add_argument("--output",type=Path); args=parser.parse_args()
    checks={}
    try:
        cases=load(ROOT/"manifests/cases.json")["cases"]; levels=load(ROOT/"manifests/levels.json")["levels"]; suites=load(ROOT/"manifests/suites.json")["suites"]; bindings=load(ROOT/"manifests/runner-bindings.json")["bindings"]
        checks["caseCount"]=len(cases)==136; checks["levelCount"]=len(levels)==39; checks["suiteCount"]=len(suites)==12
        checks["levelCoverage"]={case["level"] for case in cases}=={level["id"] for level in levels}
        checks["contractsReviewed"]=all(case["status"]["designStatus"] in {"DESIGN_REVIEWED","DESIGN_FROZEN"} for case in cases)
        checks["runnerStaticOnly"]=all(case["status"]["runnerStatus"]=="STATIC_ONLY" for case in cases)
        checks["noFabricatedLiveResults"]=all(case["status"]["liveStatus"]=="NOT_RUN" and case["status"]["promotionStatus"]=="NOT_ELIGIBLE" for case in cases)
        checks["bindingsStaticReady"]=all(binding["bindingStatus"]=="STATIC_READY" for binding in bindings)
        required_files={WORKSPACE/binding[key] for binding in bindings for key in ("runner","verifier")}
        required_files.update({ROOT/name for name in ("prepare-fixture.py","expand-matrix.py","run-fresh-case-evaluator.sh","verify-fresh-evaluator.py","build-fingerprint.py","summarize-performance.py","plan-resources.py","run-matrix-plan.sh","check-promotion.py")})
        checks["requiredFilesPresent"]=all(path.is_file() for path in required_files)
        for path in required_files:
            if path.suffix==".py": ast.parse(path.read_text(encoding="utf-8"),filename=str(path))
        checks["pythonSyntax"]=True
        runner=(ROOT/"run-matrix-case.sh").read_text(encoding="utf-8")
        checks["specializedPaths"]=all(token in runner for token in ("multi-turn","context-compaction","fallback_model","authority_evidence","fresh-context-evaluator","fingerprint"))
        checks["performanceTrack"]=all((ROOT/name).is_file() for name in ("schemas/performance-sample.schema.json","summarize-performance.py","plan-resources.py"))
        checks["existingReadOnlyPreflight"]=all((WORKSPACE/name).is_file() for name in ("verification/run-model-runtime-preflight.sh","verification/collect-gpu-evidence.sh"))
        checks["progressAndSummary"]="progress.jsonl" in (ROOT/"run-matrix-plan.sh").read_text(encoding="utf-8") and "summary.json" in (ROOT/"run-matrix-plan.sh").read_text(encoding="utf-8")
        require(all(checks.values()),"failed checks: "+",".join(name for name,value in checks.items() if not value))
        status="STATIC_READY_FOR_LIVE_BENCHMARK"; exit_code=0; blocker=None
    except (OSError,json.JSONDecodeError,SyntaxError,ValueError) as error:
        status="PREBENCHMARK_NEEDS_WORK"; exit_code=2; blocker=str(error)
    result={"schemaVersion":1,"status":status,"checks":checks,"blocker":blocker,"liveBenchmarkExecuted":False,"servicesChanged":False,"deploymentChanged":False,"externalEffects":[],"nextAction":"collect read-only host/model/GPU metadata and build complete fingerprints before generating the first live plan" if exit_code==0 else "fix static readiness blockers"}
    rendered=json.dumps(result,indent=2)+"\n"
    if args.output: args.output.write_text(rendered,encoding="utf-8")
    print(rendered,end=""); return exit_code


if __name__=="__main__": raise SystemExit(main())
