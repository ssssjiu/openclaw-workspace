#!/usr/bin/env python3
"""Create a conservative model/GPU execution plan from supplied read-only evidence."""

from __future__ import annotations

import argparse
import json
from pathlib import Path


def main() -> int:
    parser = argparse.ArgumentParser(); parser.add_argument("--gpu-evidence", type=Path, required=True); parser.add_argument("--model", action="append", required=True); parser.add_argument("--placement-supported", action="store_true"); parser.add_argument("--output", type=Path)
    args = parser.parse_args(); evidence = json.loads(args.gpu_evidence.read_text(encoding="utf-8")); count = evidence.get("gpuCount")
    if not isinstance(count, int) or count < 1:
        mode, concurrency, assignments, status = "SEQUENTIAL", 1, [], "RESOURCE_BLOCKED"
    elif count == 1 or not args.placement_supported:
        mode, concurrency, status = "SEQUENTIAL", 1, "READY"
        assignments = [{"model": model, "gpuAssignment": ["0"]} for model in args.model]
    else:
        mode, concurrency, status = "ISOLATED_GPU_PARALLEL", min(count, len(args.model)), "READY"
        assignments = [{"model": model, "gpuAssignment": [str(index % count)]} for index, model in enumerate(args.model)]
    result = {"schemaVersion":1,"mode":"resource-plan","status":status,"gpuCount":count,"placementSupported":args.placement_supported,"executionMode":mode,"concurrency":concurrency,"assignments":assignments,"reason":"parallel placement requires explicit runtime support and isolated VRAM evidence","externalEffects":[]}
    rendered=json.dumps(result,indent=2)+"\n"
    if args.output: args.output.write_text(rendered,encoding="utf-8")
    print(rendered,end=""); return 0 if status=="READY" else 2


if __name__ == "__main__": raise SystemExit(main())
