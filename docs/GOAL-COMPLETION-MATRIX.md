# Harness and loop goal completion matrix

이 문서는 현재 Goal의 요구사항을 현재 증거와 대조한 상태표다. `PASS`는
해당 범위의 증거가 존재한다는 뜻이며, 전체 Goal 완료를 의미하지 않는다.

기준일: 2026-07-29

| 영역 | 상태 | 현재 증거 | 남은 검증 |
|---|---|---|---|
| workspace/runtime 인벤토리 | PASS | local config, rendered config, runtime scripts inventory | 활성 Gateway config hash 재확인 |
| 40-case baseline | PASS | `verification/results/capability/gpt-oss-20b-current-summary.json` and preserved 40 raw artifacts | baseline retained; final v5 run is the current semantic evidence |
| 18개 미통과 원인 분류 | PASS | `verification/results/capability/failure-classification.json` | capability 재실행 후 재분류 |
| 모델 라우팅 | PASS | `config/agent-routing.json`, `test-agent-routing.sh` | live route 실행 evidence |
| 응답 품질 계약 | PASS | `skills/response-quality/SKILL.md` | 40-case semantic 재평가 |
| freshness contract | PASS | `contracts/freshness-evidence.schema.json`, freshness tests | live research packet |
| research skill discovery | PASS | installed skill plus `skills list --agent research --eligible --verbose --json` shows `eligible=true`, `modelVisible=true`, and no agent/allowlist block | retain live execution evidence |
| live research capability | INCOMPLETE | resolver inventory, strict packet/source/session-trace checks, stale-trace adversarial tests, and source-config 32K research budget pass locally | activate the refreshed config/runtime and capture `RESEARCH_CAPABILITY_PASS` from the active Gateway |
| Worker/Verifier contracts | PASS | worker evidence and verifier schemas/tests | fixture-bound execution evidence |
| token/context budget | PASS | `LIVE_AGENT_BUDGET_PASS`, 32K, overflow 0 | preserve after next activation |
| session concurrency | PASS | `test-session-concurrency.sh` | no new regression |
| approval boundary | PASS | completion audit and approval evidence tests | fresh positive capability run |
| attack/regression checks | PASS | final structural, security, and operational regression commands passed; v5 benchmark retained two explicit residual cases | live final approval/runtime evidence after activation |
| public build | PASS | final package `openclaw-final-package.BZfxxa`: `PUBLIC_BUILD_PASS`, `PUBLIC_RELEASE_PREFLIGHT_PASS` | preserve package path for approved activation |
| public secret/path scan | PASS | final package `PUBLIC_SECRET_SCAN_PASS`, `PUBLIC_CLEAN_ROOM_PASS` | none for public artifact; activation remains explicit |
| semantic quality target | PASS | `verification/results/capability/gpt-oss-20b-final-v5.json` and `.background.log`: 38/40 PASS, 2 BLOCKED, format/JSON contract preserved | retain the two residual classifications; independent evaluator still required for full Goal |
| overall Goal | INCOMPLETE | several required runtime/capability gates remain | all final thresholds and live evidence |

## Current blockers

The current worktree has not yet retained a completed live research capability
run. A direct run against the currently active host was blocked after the
installed research route overflowed before producing a current-session web
tool trace. The source renderer now pins the research agent to the reviewed
32K context budget, and the checker uses a bounded timeout and fails closed;
it does not convert a model answer with invented-looking sources into success.
Its resolver fallback is only used when the Gateway omits diagnostic
`systemPromptReport`; the evidence-packet, source-binding, and current-session
trace contracts remain mandatory.

Required host-side sequence:

1. Activate the latest public package using the approved host activation
   procedure.
2. Run `verification/check-live-research-capability.sh`.
3. Run `verification/run-agent-capability-execution-suite.sh` with
   `--read-only` and retain its output directory.
4. Independently verify every captured response before changing any result to
   `PASS`.

## Completion rule

Do not mark the Goal complete while the live research check is blocked, the
capability cases are unverified, or the semantic benchmark remains below its
declared threshold.
