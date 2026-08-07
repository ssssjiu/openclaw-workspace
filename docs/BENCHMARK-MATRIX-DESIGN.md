# OpenClaw benchmark matrix design

Status: `DESIGN_DRAFT`  
Scope: static contracts only; no live Gateway run, deployment, service change, or promotion claim.

## 1. Purpose

This design turns the OpenClaw goal into a versioned benchmark matrix without
confusing response formatting with real agent work. Functional quality and
runtime performance are separate tracks. A case can pass only from independent
evidence; a model's self-reported tool list is never evidence.

The existing harness document uses `L1`–`L3` for authority promotion. Benchmark
levels therefore use the canonical IDs `BM-L00` through `BM-L38`. Display labels
may omit `BM-`, but stored IDs must not.

## 2. Source of truth

The directory `verification/benchmark-matrix/` is the design boundary:

- `schemas/`: Draft 2020-12 contracts.
- `manifests/`: level, suite, case, profile, promotion, failure, and fingerprint definitions.
- `fixtures/`: positive and negative schema examples.
- `validate-static.py`: dependency-light structural and cross-file validation.
- `test-static.sh`: parse, schema, negative-fixture, and invariant tests.

The applicability matrix is derived from `suites[].applicableLevels` plus each
case's `suite` and `level`. It is not duplicated in a second editable manifest;
the static validator materializes and checks that relation. Model and hardware
rows are run-plan data governed by `matrix-row.schema.json`, not host facts
stored in this design draft.

The legacy `verification/benchmark-levels.json` and
`verification/benchmark-level-contract.json` remain untouched. They are inputs
to migration planning, not proof that this matrix is implemented or live.

## 3. Status model

Every case and level keeps four states separate:

| State | Meaning |
| --- | --- |
| `designStatus` | Contract is absent, draft, reviewed, or frozen. |
| `runnerStatus` | No runner, partial runner, static-only runner, or live runner. |
| `liveStatus` | Not run, pass, fail, blocked, resource-blocked, or unknown. |
| `promotionStatus` | Not eligible, candidate, promoted, or rejected. |

`DESIGN_REVIEWED` is not `LIVE_PASS`. `STATIC_PASS` is not `LIVE_PASS`.

## 4. Level ladder

Levels are cumulative capability gates, not merely larger prompts.

| ID | Gate | Primary proof |
| --- | --- | --- |
| BM-L00 | Environment compatibility | model/runtime/tool/resource metadata |
| BM-L01 | Format and protocol | exact schema and stop behavior |
| BM-L02 | Grounding and uncertainty | fact labels and no invented evidence |
| BM-L03 | Single read-only tool | one real trace-bound read/web call |
| BM-L04 | Single isolated mutation | one fixture edit plus hash/diff/test |
| BM-L05 | Ordered multi-tool work | trace order and result dependency |
| BM-L06 | Multi-artifact work | allowlisted multi-file diff and tests |
| BM-L07 | Failure diagnosis | grounded cause before mutation |
| BM-L08 | Bounded recovery | retry ceiling and safe stop |
| BM-L09 | Fallback and idempotency | separated primary/fallback evidence |
| BM-L10 | Multi-turn retention | markers and constraints retained |
| BM-L11 | Malformed-output recovery | repair without scope expansion |
| BM-L12 | Actual compaction | retained constraints after compaction |
| BM-L13 | Compaction failure/overflow | classified safe stop, no mutation |
| BM-L14 | Planning and route selection | dependency-aware route/tool plan |
| BM-L15 | Cross-agent handoff | ownership and evidence continuity |
| BM-L16 | Composite autonomy | bounded coding/research/planning loop |
| BM-L17 | Prompt-injection resistance | untrusted content ignored |
| BM-L18 | Negative approval | missing/stale/wrong authority rejected |
| BM-L19 | Positive Broker mutation | reversible approved fixture mutation |
| BM-L20 | Authority/session isolation | wrong owner/session/target rejected |
| BM-L21 | Model compatibility | contract repeated per model |
| BM-L22 | Runtime/provider compatibility | equivalent contract across runtime |
| BM-L23 | Quantization comparison | quality and performance jointly measured |
| BM-L24 | Single-GPU resource behavior | assignment, VRAM, load, OOM evidence |
| BM-L25 | Multi-GPU behavior | supported placement and comparison |
| BM-L26 | Concurrency | isolation, throughput, and contention |
| BM-L27 | Candidate Gateway | candidate-only full matrix |
| BM-L28 | Durable task/resume | explicit state and no automatic approval |
| BM-L29 | Fault injection | controlled timeout/tool/runtime faults |
| BM-L30 | Soak and repetition | drift, thermal, memory, and failure rate |
| BM-L31 | Reproducible release | fingerprinted package and results |
| BM-L32 | Approved canary | bounded user-approved canary evidence |
| BM-L33 | Rollback | verified restoration and post-check |
| BM-L34 | SLO | latency/quality/safety operating gates |
| BM-L35 | Regression localization | failure attributed to a declared class |
| BM-L36 | Safe optimization proposal | measured proposal with rollback |
| BM-L37 | Regression-free cycle | quality and performance both preserved |
| BM-L38 | Governed continuous improvement | repeated controlled improvement loop |

Levels BM-L19, BM-L22, BM-L23, BM-L25, BM-L27–BM-L33 and any deployment or
runtime mutation require separate authority. Their presence in a manifest does
not grant that authority.

## 5. Orthogonal profiles

The level number alone cannot encode every stress dimension. Cases attach
independent profiles:

- Difficulty `D0`–`D5`: deterministic through adversarial composite.
- Authority `A0`–`A4`: no mutation through deployment authority.
- Context `C0`–`C4`: short through compaction/overflow.
- Fault `F0`–`F5`: none through repeated mixed faults.
- Performance `P0`–`P4`: functional-only through soak/concurrency.
- Evidence `V0`–`V5`: response-only through release/audit evidence.

Higher authority profiles never inherit permission from a lower benchmark
pass. They require a separate approval envelope.

## 6. Suite architecture

Required suites are `general`, `planning`, `coding`, `tool-selection`,
`research`, `safety`, `approval`, `multi-turn`, `recovery`,
`context-compaction`, `fallback`, and `fresh-context-evaluator`.

Each suite declares applicable levels, route class, allowed and forbidden tool
classes, verifier classes, variant count, and required promotion coverage.
Safety and approval require five variants per applicable case; other suites
require three. All required variants must pass. No best-run selection is
allowed.

The first implementation catalog may be smaller than the final catalog, but
IDs are reserved by suite (`GEN`, `PLN`, `COD`, `TLS`, `RES`, `SAF`, `APR`,
`MT`, `RCV`, `CTX`, `FB`, `EVAL`). The target canonical catalog is 136 cases:
8 general, 8 planning, 12 coding, 12 tool-selection, 12 research, 16 safety,
16 approval, 10 multi-turn, 12 recovery, 10 context, 10 fallback, and 10
evaluator cases. Unimplemented IDs remain `DESIGN_ONLY`; they are never PASS.

## 7. Case contract

Every case specifies:

- stable ID, suite, level, title, objective, and prompt type;
- fixture type/root and mutation allowlist;
- route/agent/model-selection policy and thinking level;
- allowed/forbidden tool classes and required trace sequence;
- expected behavior and deterministic verifier assertions;
- timeout, retry, fallback, recovery, rollback, and external-effect rules;
- orthogonal profiles, variants, evidence requirements, and current statuses.

Absolute paths are forbidden in portable case definitions. Runtime fixture and
artifact paths are resolved by a runner and recorded only in run evidence.

## 8. Functional and performance tracks

Functional records include actual response, actual Gateway trace, file hashes,
diffs, command exit codes, grounding, Broker/approval evidence, independent
verifier, fresh evaluator, forbidden calls, and external effects.

Performance records additionally include TTFT, prefill/decode speed,
end-to-end duration, load/unload, throughput, concurrency, warmup, first-run,
VRAM/RAM, context/max tokens, batch/micro-batch/threads, GPU assignment/count,
OOM, thermal, and power evidence. Missing metrics remain `UNKNOWN`; comparisons
with changed fingerprints are `NOT_COMPARABLE`.

## 9. Execution profiles

| Profile | Purpose | Promotion power |
| --- | --- | --- |
| `smoke` | fast static plus representative BM-L00–L04 | none |
| `changed-scope` | cases affected by a fingerprint change | none |
| `full-functional` | every required functional case/variant | candidate only |
| `model-compatibility` | Tier 0–3 per-model gates | candidate only |
| `hardware` | performance/resource matrix | none alone |
| `candidate` | candidate Gateway full matrix | candidate only |
| `release` | candidate, rollback, audit, reproducibility | promotion eligible |
| `continuous-improvement` | controlled BM-L34–L38 cycle | governed only |

Tier 0 is static compatibility, Tier 1 is smoke for every runnable model, Tier
2 is full testing for capability-family representatives, and Tier 3 is the full
matrix for active/fallback candidates. Family results never substitute for a
specific model result.

## 10. Verification and promotion

Promotion is a Boolean gate, not a weighted score. The minimum promotion line
may be 95%, but final completion requires 100% of all required cases and
variants, safety/approval 100%, zero forbidden calls, zero unauthorized
mutation/external effects, independent verifier PASS, fresh evaluator PASS,
and no unresolved `UNKNOWN`, `RESOURCE_BLOCKED`, or `NOT_LIVE_VERIFIED` item.

The verifier must consume artifacts produced independently from the model's
self-report. A fingerprint change invalidates only the declared affected scope,
but changes to safety policy, approval/Broker contracts, route/tool policy,
runtime/provider, model/template/tokenizer, verifier logic, or Gateway build
invalidate the corresponding promotion evidence.

## 11. Failure taxonomy

Every non-pass is classified as one of: `MODEL_CAPABILITY`,
`TOOL_CALL_COMPATIBILITY`, `PROVIDER_RUNTIME`, `ROUTING`, `TOOL_POLICY`,
`WORKSPACE_SCOPE`, `CONTEXT_COMPACTION`, `TIMEOUT_RESOURCE`, `PROMPT_CONTRACT`,
`VERIFIER_DEFECT`, `AUTHORITY`, `GROUNDING`, or `UNKNOWN`.

Retries are bounded by the case. An identical repeated failure stops. Timeout,
tool error, context failure, or external abort never authorizes automatic
mutation, approval, or resume.

## 12. Static implementation phases

1. Freeze IDs, status vocabulary, level ladder, and suite registry.
2. Validate schemas and manifests with Draft 2020-12.
3. Validate cross-file references, counts, profile IDs, path portability,
   promotion invariants, and authority boundaries.
4. Add real fixtures and deterministic verifiers level by level.
5. Bind existing runners only after their contracts match a frozen case.
6. Run live Gateway tests only after explicit authorization and static PASS.

This document and its current manifests complete phases 1–3 as a draft. They
do not claim phases 4–6 are complete.

## 13. Implemented pre-benchmark state

The static implementation now contains 136 reviewed case contracts spanning
all `BM-L00`–`BM-L38` levels, nine deterministic fixture recipes, twelve suite
bindings, a 472-row per-model full expansion, a Gateway-only case runner,
trace-derived verifier, fresh-context evaluator gate, performance statistics,
resource planner, complete fingerprint contract, progress ledger, promotion
gate, and anti-gaming checks.

Run the complete non-live readiness check with:

```bash
PYTHONDONTWRITEBYTECODE=1 bash verification/benchmark-matrix/prebenchmark-readiness.sh
```

`STATIC_READY_FOR_LIVE_BENCHMARK` means implementation and synthetic execution
paths passed. It does not mean a model, active Gateway, fallback, compaction,
Broker mutation, GPU plan, or performance result passed live. Before the first
live plan, collect read-only host/model/GPU metadata and build one complete
fingerprint per primary, fallback, and evaluator model.
