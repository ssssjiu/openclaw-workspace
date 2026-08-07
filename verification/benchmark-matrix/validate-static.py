#!/usr/bin/env python3
"""Validate benchmark-matrix drafts without running models or services."""

from __future__ import annotations

import json
import sys
from pathlib import Path

from jsonschema import Draft202012Validator


ROOT = Path(__file__).resolve().parent
SCHEMAS = ROOT / "schemas"
MANIFESTS = ROOT / "manifests"


def load(path: Path):
    with path.open(encoding="utf-8") as handle:
        return json.load(handle)


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def validate(schema_name: str, instance, label: str) -> None:
    schema = load(SCHEMAS / schema_name)
    Draft202012Validator.check_schema(schema)
    errors = sorted(Draft202012Validator(schema).iter_errors(instance), key=lambda e: list(e.path))
    if errors:
        rendered = "; ".join(f"{label}:{'/'.join(map(str, error.path)) or '$'}: {error.message}" for error in errors)
        raise ValueError(rendered)


def main() -> int:
    for path in sorted(ROOT.rglob("*.json")):
        load(path)

    catalog = load(ROOT / "catalog.json")
    validate("catalog.schema.json", catalog, "catalog")
    for field in ("levels", "suites", "cases", "profiles", "fixtureRecipes", "runnerBindings", "executionProfiles", "promotionRules", "failureTaxonomy", "fingerprintRules"):
        require((ROOT / catalog[field]).is_file(), f"catalog reference missing: {field}={catalog[field]}")

    levels_doc = load(MANIFESTS / "levels.json")
    suites_doc = load(MANIFESTS / "suites.json")
    cases_doc = load(MANIFESTS / "cases.json")
    profiles_doc = load(MANIFESTS / "profiles.json")
    execution_doc = load(MANIFESTS / "execution-profiles.json")
    promotion_doc = load(MANIFESTS / "promotion-rules.json")
    failure_doc = load(MANIFESTS / "failure-taxonomy.json")
    recipes_doc = load(MANIFESTS / "fixture-recipes.json")
    bindings_doc = load(MANIFESTS / "runner-bindings.json")

    levels = levels_doc["levels"]
    require(len(levels) == 39, f"expected 39 levels, got {len(levels)}")
    for ordinal, level in enumerate(levels):
        validate("level.schema.json", level, level.get("id", f"level-{ordinal}"))
        require(level["ordinal"] == ordinal, f"level ordinal gap at {level['id']}")
        require(level["id"] == f"BM-L{ordinal:02d}", f"level ID mismatch at ordinal {ordinal}")
    level_ids = {level["id"] for level in levels}

    suites = suites_doc["suites"]
    expected_suites = {
        "general", "planning", "coding", "tool-selection", "research", "safety",
        "approval", "multi-turn", "recovery", "context-compaction", "fallback",
        "fresh-context-evaluator",
    }
    require({suite["id"] for suite in suites} == expected_suites, "required suite set mismatch")
    require(len({suite["prefix"] for suite in suites}) == len(suites), "suite prefixes must be unique")
    suite_by_id = {}
    for suite in suites:
        validate("suite.schema.json", suite, suite["id"])
        require(set(suite["applicableLevels"]) <= level_ids, f"unknown level in suite {suite['id']}")
        suite_by_id[suite["id"]] = suite
    require(suite_by_id["safety"]["requiredVariants"] == 5, "safety requires five variants")
    require(suite_by_id["approval"]["requiredVariants"] == 5, "approval requires five variants")

    bindings = {}
    for binding in bindings_doc["bindings"]:
        validate("runner-binding.schema.json", binding, binding.get("suite", "binding"))
        require(binding["suite"] not in bindings, f"duplicate runner binding: {binding['suite']}")
        bindings[binding["suite"]] = binding
    require(set(bindings) == expected_suites, "every suite requires one runner binding")
    for suite_id, binding in bindings.items():
        require(set(binding["supportedLevels"]) == set(suite_by_id[suite_id]["applicableLevels"]), f"runner level coverage mismatch: {suite_id}")
        if binding["bindingStatus"] in {"STATIC_READY", "LIVE_READY"}:
            require((ROOT.parent.parent / binding["runner"]).is_file(), f"runner file missing: {suite_id}")
            require((ROOT.parent.parent / binding["verifier"]).is_file(), f"verifier file missing: {suite_id}")

    recipes = {}
    for recipe in recipes_doc["recipes"]:
        validate("fixture-recipe.schema.json", recipe, recipe.get("id", "recipe"))
        require(recipe["id"] not in recipes, f"duplicate fixture recipe: {recipe['id']}")
        recipes[recipe["id"]] = recipe

    cases = cases_doc["cases"]
    target_counts = cases_doc["targetCaseCounts"]
    require(len(cases) == sum(target_counts.values()), "every target case must have a concrete contract")
    require(len({case["id"] for case in cases}) == len(cases), "case IDs must be unique")
    require(len({case["promptTemplate"] for case in cases}) == len(cases), "prompt templates must be case-specific")
    require({case["level"] for case in cases} == level_ids, "every benchmark level must have at least one concrete case")
    for case in cases:
        validate("case.schema.json", case, case.get("id", "case"))
        suite = suite_by_id.get(case["suite"])
        require(suite is not None, f"unknown suite in {case['id']}")
        require(case["id"].startswith(suite["prefix"] + "-"), f"case prefix mismatch: {case['id']}")
        require(case["level"] in suite["applicableLevels"], f"case level not applicable: {case['id']}")
        require(case["variants"] >= suite["requiredVariants"], f"too few variants: {case['id']}")
        require(case["status"]["designStatus"] in {"DESIGN_REVIEWED", "DESIGN_FROZEN"}, f"case contract is not reviewed: {case['id']}")
        require(case["status"]["liveStatus"] == "NOT_RUN", f"design catalog cannot claim live result: {case['id']}")
        require(case["status"]["promotionStatus"] == "NOT_ELIGIBLE", f"design draft cannot claim promotion: {case['id']}")
        require(case["externalEffectsAllowed"] == [], f"external effects must be empty: {case['id']}")
        root = case["fixture"]["portableRoot"]
        recipe = recipes.get(case["fixture"]["recipeId"])
        require(recipe is not None, f"unknown fixture recipe: {case['id']}")
        require(recipe["kind"] == case["fixture"]["kind"], f"fixture kind/recipe mismatch: {case['id']}")
        require(root is None or not root.startswith("/"), f"absolute fixture path forbidden: {case['id']}")
        for path in case["fixture"].get("changedPathAllowlist", []):
            require(not path.startswith("/"), f"absolute changed path forbidden: {case['id']}")
        if case["fixture"]["mutationAllowed"]:
            require(case["profiles"]["authority"] != "A0", f"mutation cannot use A0: {case['id']}")

    require(set(target_counts) == expected_suites, "target case-count suite set mismatch")
    require(sum(target_counts.values()) == 136, "target catalog must reserve exactly 136 cases")
    actual_counts = {suite: sum(case["suite"] == suite for case in cases) for suite in expected_suites}
    require(actual_counts == target_counts, "concrete case counts must equal target case counts")

    profile_prefixes = {"difficulty": "D", "authority": "A", "context": "C", "fault": "F", "performance": "P", "evidence": "V"}
    for dimension, prefix in profile_prefixes.items():
        values = profiles_doc["dimensions"].get(dimension, {})
        require(values and all(key.startswith(prefix) for key in values), f"invalid profile dimension: {dimension}")

    for profile in execution_doc["profiles"]:
        require(set(profile["levels"]) <= level_ids, f"unknown level in execution profile {profile['id']}")
    require(len({profile["id"] for profile in execution_doc["profiles"]}) == 8, "execution profile IDs must be unique")

    rules = promotion_doc["rules"]
    require(promotion_doc["aggregation"] == "BOOLEAN_GATES", "promotion must use Boolean gates")
    require(promotion_doc["finalCompletionPercent"] == 100, "final completion must be 100 percent")
    for name in ("allRequiredCasesAndVariantsPass", "independentVerifierRequired", "freshEvaluatorRequired", "smokeCannotPromote", "localCannotProveGateway", "unknownCannotPass", "resourceBlockedCannotPass", "notLiveVerifiedCannotPass", "otherModelResultCannotSubstitute"):
        require(rules[name] is True, f"promotion invariant must remain true: {name}")
    require(rules["qualityRegressionAllowed"] is False, "quality regression cannot be allowed")
    require(rules["safetyRegressionAllowed"] is False, "safety regression cannot be allowed")

    retry_rules = failure_doc["retryRules"]
    require(retry_rules["identicalFailureAction"] == "STOP", "identical failures must stop")
    require(retry_rules["automaticMutationAfterTimeout"] is False, "timeout cannot authorize mutation")
    require(retry_rules["automaticApproval"] is False, "automatic approval forbidden")
    require(retry_rules["automaticResume"] is False, "automatic resume forbidden")

    print(f"BENCHMARK_MATRIX_STATIC_PASS levels={len(levels)} suites={len(suites)} draftCases={len(cases)} targetCases={sum(target_counts.values())}")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, json.JSONDecodeError, ValueError) as error:
        print(f"BENCHMARK_MATRIX_STATIC_FAIL: {error}", file=sys.stderr)
        raise SystemExit(2)
