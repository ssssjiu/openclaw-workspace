#!/usr/bin/env python3
"""Validate repeated samples and report comparable performance statistics."""

from __future__ import annotations

import argparse
import json
import statistics
from pathlib import Path

from jsonschema import Draft202012Validator


ROOT = Path(__file__).resolve().parent
METRICS = ("ttftMs", "prefillTokensPerSecond", "decodeTokensPerSecond", "durationMs", "throughput", "modelLoadMs", "modelUnloadMs", "peakVramMiB", "peakRamMiB")


def stats(values: list[float]) -> dict:
    if not values:
        return {"count": 0, "mean": None, "median": None, "min": None, "max": None, "stdev": None}
    return {"count": len(values), "mean": statistics.fmean(values), "median": statistics.median(values), "min": min(values), "max": max(values), "stdev": statistics.stdev(values) if len(values) > 1 else 0.0}


def main() -> int:
    parser = argparse.ArgumentParser(); parser.add_argument("samples", type=Path); parser.add_argument("--output", type=Path)
    args = parser.parse_args(); samples = json.loads(args.samples.read_text(encoding="utf-8"))
    schema = json.loads((ROOT / "schemas/performance-sample.schema.json").read_text(encoding="utf-8")); validator = Draft202012Validator(schema)
    for index, sample in enumerate(samples):
        errors = list(validator.iter_errors(sample))
        if errors: raise SystemExit(f"PERFORMANCE_BLOCKED: sample={index} " + "; ".join(error.message for error in errors))
    fingerprints = {sample["fingerprint"] for sample in samples}; comparable = len(fingerprints) == 1
    measured = [sample for sample in samples if not sample["warmup"]]
    result = {
        "schemaVersion": 1, "mode": "performance-summary", "sampleCount": len(samples), "warmupCount": sum(sample["warmup"] for sample in samples),
        "measurementCount": len(measured), "comparability": "COMPARABLE" if comparable else "NOT_COMPARABLE",
        "qualityPassCount": sum(sample["qualityPass"] for sample in measured), "verifierPassCount": sum(sample["verifierPass"] for sample in measured),
        "failureCount": sum(not sample["verifierPass"] for sample in measured), "timeoutCount": sum(sample["timeout"] for sample in measured),
        "oomCount": sum(sample["oom"] is True for sample in measured),
        "metrics": {metric: stats([sample[metric] for sample in measured if sample[metric] is not None]) for metric in METRICS},
        "promotionEligible": comparable and bool(measured) and all(sample["qualityPass"] and sample["verifierPass"] and not sample["timeout"] and sample["oom"] is not True for sample in measured),
        "externalEffects": [],
    }
    rendered = json.dumps(result, indent=2) + "\n"
    if args.output: args.output.write_text(rendered, encoding="utf-8")
    print(rendered, end=""); return 0 if comparable else 2


if __name__ == "__main__": raise SystemExit(main())
