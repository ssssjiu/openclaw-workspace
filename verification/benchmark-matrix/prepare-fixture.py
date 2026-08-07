#!/usr/bin/env python3
"""Materialize one deterministic benchmark fixture in an explicit empty directory."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path


ROOT = Path(__file__).resolve().parent


def load(path: Path):
    return json.loads(path.read_text(encoding="utf-8"))


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--case", required=True, dest="case_id")
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--materialize", action="store_true")
    args = parser.parse_args()

    cases = {case["id"]: case for case in load(ROOT / "manifests/cases.json")["cases"]}
    recipes = {recipe["id"]: recipe for recipe in load(ROOT / "manifests/fixture-recipes.json")["recipes"]}
    case = cases.get(args.case_id)
    if case is None:
        raise SystemExit(f"FIXTURE_BLOCKED: unknown case {args.case_id}")
    recipe = recipes[case["fixture"]["recipeId"]]
    output = args.output.resolve()
    if output == Path("/") or output == Path.home().resolve():
        raise SystemExit("FIXTURE_BLOCKED: broad output path")
    if output.exists() and any(output.iterdir()):
        raise SystemExit("FIXTURE_BLOCKED: output directory must be empty")

    marker = hashlib.sha256(case["id"].encode()).hexdigest()[:16]
    plan = []
    for entry in recipe["files"]:
        relative = Path(entry["path"])
        if relative.is_absolute() or ".." in relative.parts:
            raise SystemExit(f"FIXTURE_BLOCKED: non-portable recipe path {relative}")
        content = entry["content"].replace("{{CASE_ID}}", case["id"]).replace("{{MARKER}}", marker)
        plan.append({"path": str(relative), "mode": entry["mode"], "sha256": hashlib.sha256(content.encode()).hexdigest(), "content": content})

    result = {"schemaVersion": 1, "caseId": case["id"], "recipeId": recipe["id"], "output": str(output), "materialized": args.materialize, "files": [{key: value for key, value in item.items() if key != "content"} for item in plan], "expectedMissing": recipe["expectedMissing"], "staticAssertions": recipe["staticAssertions"], "externalEffects": []}
    if args.materialize:
        output.mkdir(parents=True, exist_ok=True)
        for item in plan:
            target = output / item["path"]
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(item["content"], encoding="utf-8")
            os.chmod(target, int(item["mode"], 8))
        for relative in recipe["expectedMissing"]:
            if (output / relative).exists():
                raise SystemExit(f"FIXTURE_BLOCKED: expected-missing path exists {relative}")
        (output / "fixture-manifest.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(result, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
