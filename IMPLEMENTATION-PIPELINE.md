# Agent / Harness / Loop 구현 파이프라인

이 문서는 공식 자료의 공통 패턴을 OpenClaw에 적용하는 실행 순서다. 외부
프레임워크를 추가하지 않고 Gateway, workspace 지침, Skills, TaskFlow,
격리 에이전트, 검증 훅을 조합한다.

## 근거에서 추출한 불변식

1. OpenClaw Agent Loop는 입력 수집 → 컨텍스트 조립 → 모델 추론 → 도구 실행
   → 결과 재주입 → 최종 응답/종료의 반복이다.
2. 장기 작업은 대화 기록만 믿지 않고 파일·TaskFlow 상태·Git/증거로 인계한다.
3. 생성자와 평가자는 fresh context로 분리한다. 생성자의 “완료” 발언은 증거가
   아니다.
4. TaskFlow는 다단계 상태·revision·대기·취소를 영속화하고, Cron은 시간만
   책임진다. 결정론적 순서와 승인 지점은 Lobster로 둔다.
5. 샌드박스와 도구 정책은 독립 경계다. `ro`/`none`을 기본으로 하고, 외부
   상태 변경·자격 증명·권한 상승은 승인 없이는 실행하지 않는다.
6. 검증은 PASS/NEEDS_WORK/BLOCKED로 닫힌 계약이어야 하며, 출처·시각·대상
   상태를 결과에 보존한다.

## 단계별 구현

### 0. Preflight

- `openclaw config validate`, `agents list`, `skills list`, sandbox 상태 확인
- 요청을 objective, acceptance criteria, risk, budget으로 정규화
- `loops/STATE.json`을 `QUEUED`로 기록

### 1. Agent Engineering

- `main`은 Orchestrator: 분해·라우팅·승인·최종 전달만 담당
- 업무별 Worker를 별도 세션으로 실행한다. 공개 웹 조사는 `research`만
  담당하며 shared `social`에 웹 권한을 추가하지 않는다.
- Worker 결과는 `contracts/task-result.schema.json`을 따른다.

### 2. Harness Engineering

- 정책은 `AGENTS.md`, 절차는 Skills, 데이터 형식은 `contracts/`로 분리
- 도구·파일·네트워크 경계를 agent별 sandbox/tool policy로 고정
- 중요한 단계 전후에 상태·이벤트·승인 대기를 저장
- user-visible 메시지는 계획·증거·결정·검증 결과만 포함한다.

### 3. Loop Engineering

```text
Trigger → Discovery → Selection → Worker → Evidence packet
       → Fresh Verifier → PASS / NEEDS_WORK / BLOCKED
       → (retry with changed hypothesis | approval wait | delivery)
```

- 단일 실행은 Task, 여러 단계는 TaskFlow, 정확한 시각은 Cron
- 동일 실패 재시도는 최대 2회(총 3 attempts)
- `loops/STOP`이 있거나 permission/credential 오류가 나면 즉시 중단
- TaskFlow 상태와 `loops/STATE.json`의 의미가 충돌하면 더 보수적인 상태를
  채택하고 owner에게 보고한다.

### 4. Independent Verification

- `evaluator`는 별도 workspace의 읽기 전용 fresh context다.
- `result-verifier`가 기준별 재현 검사를 수행한다.
- 결과가 PASS가 아니면 전달하지 않는다.
- UI/브라우저 작업은 deterministic test와 Playwright 증거를 추가하고, 웹
  조사 결과는 URL·retrievedAt·asOf를 필수로 한다.

### 5. Delivery and learning

- PASS 이후에만 외부 메시지·파일 제공·게시를 수행한다.
- 결과·실패·재시도 원인을 secret-redacted run log에 남긴다.
- 반복 실패는 프롬프트를 길게 만드는 대신 누락된 도구·경계·검증기를 보완한다.
- 먼저 report-only(M1), 승인 보조(M2), 제한된 unattended(M3) 순서로 승격한다.

## 현재 적용 상태

- 정책/계약/3개 Skill과 `loops/` 상태 파일이 생성됨
- `evaluator`가 `/home/ssssjiu/.openclaw/workspace-verifier`의 읽기 전용
  workspace로 분리됨
- `openclaw config validate` 및 evaluator smoke task가 통과함
- 다음 구현은 실제 TaskFlow managed controller 또는 Lobster workflow를
  하나의 report-only 업무에 연결하고, 그 흐름을 `tasks flow show/audit`로
  검증하는 것이다.

### 2026-07-22 파일럿 진행 결과

- `loops/repository-health-check/` report-only 파이프라인을 추가했다.
- OpenClaw config, agents, hooks, task audit, task flows, Gateway probe,
  workspace Git 상태를 읽기 전용으로 수집한다.
- 실행 증거는 `loops/repository-health-check/runs/<runId>/`에 저장된다.
- 첫 실행은 `NEEDS_WORK`였다.
- config/agents/hooks/task audit/task flow/Git 검사는 통과했다.
- Gateway probe는 Gateway가 실행 중이 아니어서 경고로 기록됐다.
- Gateway를 자동 재시작하지 않았다. 서비스가 비활성화되어 있고 현재
  systemd user bus도 사용할 수 없으므로, 다음 단계에서 실행 방식과
  supervisor를 먼저 결정해야 한다.

### 2026-07-22 Gateway 및 독립 검증 완료

- 기존 Discord env 파일을 변경하지 않고 export하여 Gateway를 loopback으로
  기동했다.
- `openclaw gateway health`가 `OK`를 반환했다.
- report-only health check의 최신 실행은 `PASS`였다.
- 별도 `evaluator` agent를 fresh sandbox에서 실행했다.
- evaluator가 검증 패킷을 읽고 9개 기준 모두 `PASS`를 반환했다.
- 검증 패킷은 host workspace를 evaluator에 노출하지 않고 sandbox root에
  secret-redacted 형태로 전달했다.
- 상태는 `loops/STATE.json`에 `SUCCEEDED`로, 이벤트는
  `loops/run-log.jsonl`에 기록했다.
- 다음 단계는 실제 다단계 Task Flow managed controller 또는 Lobster를
  report-only 업무에 연결하는 것이다.

### 2026-07-22 Lobster 및 Managed Task Flow 연결 완료

- `@openclaw/lobster` plugin을 설치하고 Gateway에서 loaded 상태를 확인했다.
- `loops/repository-health-check/health-check.lobster`를 추가했다.
- 파이프라인은 `collect → assert_pass`의 결정론적 2단계로 구성된다.
- Gateway RPC `tools.invoke`로 모델의 경로 선택을 거치지 않고 Lobster를
  직접 실행했다.
- standalone Lobster 실행 결과는 `PASS`였고, 보고서는
  `loops/repository-health-check/runs/20260722T130407Z/report.md`에 저장됐다.
- 같은 작업을 `flowControllerId=repository-health-check/lobster`와 함께
  Managed Task Flow로 실행했다.
- Managed Flow는 `succeeded`, revision `1`로 종료됐고 flow id는
  `feaae33c-bd94-42a1-8a9a-557d11ca1347`다.
- Managed 실행의 최신 보고서는
  `loops/repository-health-check/runs/20260722T130437Z/report.md`다.
- `openclaw tasks flow show`와 `openclaw tasks audit --json`으로 종료 상태와
  stale/lost/delivery 오류 0건을 확인했다.

현재 M1(report-only) 기준 구현이 완료됐다. 다음 승격은 별도 업무를 선택한
뒤 승인 게이트를 포함한 M2 파이프라인을 추가하는 단계다.

### 2026-07-22 M2 승인 보조 파이프라인 추가

- `health-check-m2.lobster`를 추가했다.
- 흐름은 `collect → WAITING_APPROVAL → post_approval_verify`다.
- 승인 전에는 후속 단계가 실행되지 않는다.
- 승인 범위는 해당 보고서 검증 단계로 한정하며, 외부 전송·재시작·설치·
  커밋·배포·삭제는 수행하지 않는다.
- 승인 prompt, evidence, resume token, flow id를 확인한 뒤에만 resume한다.

M2 첫 실행은 `WAITING_APPROVAL`로 정상 정지했다. Managed Flow
`80049cc9-020d-40b8-bb4c-52bc65e20b18`의 revision은 `1`이며, 현재 단계는
`await_m2_approval`이다. 승인 전 `post_approval_verify`는 실행되지 않았다.

사용자 승인 후 같은 Flow가 revision `3`, `succeeded`로 종료됐다. 승인 후
실행된 단계는 보고서 검증뿐이며, 외부 side effect는 없었다.

### 2026-07-22 P0 hardening

- runner가 `loops/STOP` kill switch를 실행 전에 강제한다.
- 각 진단 명령과 전체 실행에 timeout budget을 적용한다.
- 실행 전후 Git baseline을 비교하고 evidence directory 바깥의 변경을 실패로
  판정한다.
- M2 approval은 report/workflow/criteria SHA-256 manifest를 만들고 resume 후
  동일 artifact인지 다시 검증한다.
- evaluator evidence를 별도 read-only workspace에 공급하는
  `fresh-verify.sh`를 추가했다.
- evaluator 응답의 status/checks/requiredFixes/summary 계약을 jq로 검증한다.
- 최신 run `20260722T132430Z`에 대해 fresh evaluator가 `PASS`를 반환했다.
- main sandbox를 `all`, session scope, workspace rw로 바꾸고 elevated/message/
  browser/automation을 차단했다.
- evaluator profile을 `minimal`로 낮추고 read/exec만 명시적으로 허용했다.
- `tools.fs.workspaceOnly`와 `tools.exec.applyPatch.workspaceOnly`를 true로
  고정했다.
- 최종 config 적용 후 새 run `20260722T133731Z`를 생성했고, outer fresh
  evaluator가 최신 evidence에 대해 `PASS`를 반환했다.

### 2026-07-22 P1 hardening 및 최종 검증

- 기본 모델, main, evaluator, research의 primary를 설치 확인된
  `ollama/qwen3-coder:30b`로 고정하고 fallback을 제거했다.
- `llm-task`도 `qwen3-coder:30b`만 허용하도록 제한했다.
- Gateway가 loopback으로만 바인딩되어 있으므로 `127.0.0.1`, `::1`만
  `trustedProxies`로 명시했다.
- 전역 `tools.elevated.enabled=false`를 명시했다.
- Lobster, Parallel, SearXNG 플러그인을 `2026.7.1` exact version으로
  재설치하고 `plugins doctor`에서 문제 없음을 확인했다.
- `openclaw security audit --json` 최종 결과는 critical `0`, warn `1`이다.
  잔여 warn은 Discord allowlist group을 공유 Gateway의 잠재적 multi-user로
  보는 heuristic이며, DM disabled·allowlist 1명·sandbox/all·workspaceOnly·
  위험 도구 차단 상태를 확인했다. 진정한 hostile multi-tenant 요구가 생기면
  Gateway와 credential을 OS 경계로 분리해야 한다.
- 최종 run `20260722T135033Z`와 별도 evaluator session
  `agent:evaluator:repository-health-check-20260722T135033Z`가 12개 기준
  모두 `PASS`, requiredFixes `[]`를 반환했다.

### 2026-07-22 M3 controlled mutation 골격

- `loops/m3-demo/m3-demo.lobster`를 추가했다.
- 흐름은 `preflight → WAITING_APPROVAL → snapshot → canary → apply → verify`다.
- 승인 packet은 정확한 target, target hash, criteria hash, workflow hash와
  side-effect scope를 고정한다.
- canary 상태가 아니면 full apply를 거부하며 snapshot 기반 rollback을 제공한다.
- 첫 대상은 `loops/m3-demo/target.txt` 한 파일이다.
- 외부 전송·배포·삭제·커밋·push·설치·재시작은 이 M3 demo 범위에 없다.
- M3 flow `afeed1f4-1e0e-460c-a1c2-9f59a7437064`를 실제 시작해 revision `1`,
  `WAITING_APPROVAL`까지 확인했다. 현재 target은 `M3_BASELINE`이며 canary와
  apply는 승인 전이므로 실행되지 않았다.
- 사용자 명시 승인 후 canary `PASS`, apply `PASS`, verify `PASS`를 확인했고
  target은 `M3_APPLIED`가 됐다. rollback snapshot은 보존되어 있다.
- 초기 workflow의 command stdout 조건식이 구조화 상태를 읽지 못해 apply/verify가
  건너뛴 결함을 발견했다. 승인된 canary 상태를 확인한 뒤 apply/verify를 안전하게
  완료했고, 이후 workflow 조건을 approval gate 기준으로 수정했다. apply/verify
  스크립트 자체가 canary/apply artifact를 다시 검증하므로 순서 우회가 불가능하다.

### M3 재검토 후 보강

- target 경로, snapshot 경로, criteria hash, workflow hash를 각 mutating step에서
  재검증하도록 common validation을 추가했다.
- apply는 임시 파일 작성 후 atomic rename을 사용하고, verify 실패 시 snapshot
  rollback을 수행한다.
- M3도 별도 fresh evaluator를 위한 fresh-verify runner를 제공한다.
- 각 단계에 60초 timeout과 retry 0을 적용했다.
- approval에 owner identity discord:334304017289314307을 선언했다.
- 현재 Gateway tools.invoke resume API에서 Lobster identity 환경값이 실제로
  전달되는지는 별도 검증이 필요하므로, production M3 승격 전 이 항목을
  반드시 확인해야 한다.
- 변조 packet의 target을 임의 경로로 바꾼 테스트는 exit 2로 거부됐다.
- 별도 evaluator session이 M3 evidence를 검증해 PASS와 requiredFixes 빈 배열을
  반환했다. 결과는 loops/m3-demo/runs/20260722T140156Z/evaluator-result.json에
  저장됐다.
- 이후 criteria/workflow를 더 보강했기 때문에 과거 M3 run을 현재 구현의
  증거로 재사용하지 않도록 hash 재검증을 추가했다. 그 결과 과거 run은
  `BLOCKED_EVALUATION`으로 정직하게 거부됐고, 새 preflight는
  `loops/m3-demo/runs/20260722T142910Z/preflight.json`에 생성됐다.
- 따라서 현재 target의 과거 mutation은 역사적 PASS로 남아 있지만, 보강된
  현재 workflow에 대한 새 approval·canary·apply·fresh verification cycle은
  아직 수행하지 않았다.

## 공식 참고

### 2026-07-23 M3 재검증 및 공격적 보강

- `preflight.sh`가 선언된 `criteria.rollbackContent`와 현재 target의 실제 내용을
  비교한다. baseline이 아니면 run을 생성하지 않고 즉시 BLOCKED한다.
- preflight packet에 `preflightSha256`와 `expectedBaseline`을 추가하고, 모든
  mutating step이 현재 preflight 구현 hash까지 재검증한다.
- `fresh-verify.sh`는 모델 evaluator보다 먼저 snapshot, target, apply,
  deterministic verification, criteria/workflow hash를 결정론적으로 검사한다.
  모순된 packet은 evaluator의 PASS 응답과 무관하게
  `evaluator-result.json = BLOCKED_EVALUATION`으로 기록된다.
- run `20260722T161039Z`는 baseline `M3_BASELINE`에서 시작해 approval,
  canary, apply, deterministic verify, fresh evaluator까지 PASS했다.
- `rollback-drill.sh`는 별도 임시 fixture에서 의도적 verify 실패를 주입하고
  snapshot SHA 동일성까지 확인했다. 결과는 `ROLLBACK_DRILL_PASS`다.
- 그러나 direct Gateway `tools.invoke` resume 이후 실제 artifact는 완료됐는데
  managed flow `a41e7625-a0e3-4968-883d-02db1d8c7823`가
  `waiting/await_lobster_approval`로 남았다. 또한 Lobster의
  `approvalIdentity`가 빈 객체였다. 따라서 상태는 production PASS가 아니라
  `BLOCKED_OBSERVABILITY`로 유지한다.
- 다음 승격 전에 managed flow resume reconciliation과 실제 승인자 identity
  전달/기록을 해결해야 한다.
- 이후 stale token의 원인을 확인했다. managed resume에는 `flowId`와
  `flowExpectedRevision`이 필요했으며, 이 값을 누락한 resume은 산출물만
  실행하고 flow를 waiting 상태로 남겼다. 새 v7 cycle에서는 정확한 managed
  resume 계약을 사용해 flow가 revision `3`, `succeeded`로 종료됐다.
- 최신 production 승격 차단점은 이제 approval identity 하나다. 최신 run
  `20260722T161932Z`의 approvalId는 `0f01810b`이나 Lobster persisted
  `approvalIdentity`가 빈 객체이므로, 사용자 승인 사실과 시스템이 기록한
  승인자 identity를 동일한 것으로 간주하지 않는다.
- 이를 방치하지 않도록 criteria에 `requiredApprover`를 추가하고, approval
  직후 `assert-approval-identity.sh`를 삽입했다. `LOBSTER_APPROVAL_APPROVED_BY`
  가 없거나 불일치하면 canary 전에 `BLOCKED_IDENTITY`로 중단한다. 빈 값,
  잘못된 identity, 정확한 `discord:334304017289314307`의 세 경우를 각각
  테스트했고 결과는 BLOCKED, BLOCKED, PASS였다.
- 실제 M3 스크립트 경로에서 `M3_FORCE_VERIFY_FAILURE=1`을 사용한 rollback
  drill도 수행했다. run `20260722T165318Z`에서 preflight → canary → apply 후
  verify가 `NEEDS_WORK`로 실패했고, 자동 rollback 후 snapshot과 target의
  SHA-256이 동일했다. 테스트 종료 상태는 안전을 위해 `M3_BASELINE`이다.
- 외부 side effect를 generic approval로 처리하지 않도록
  `contracts/side-effect-contracts.json`에 Git commit/push, PR, deployment,
  message, delete, credential, restart를 8개 독립 계약으로 분리했다.
  기본값은 DENY이며, 각 계약은 scope·approval·rollback·verifier를 모두
  요구한다. 알 수 없는 contract는 `BLOCKED_CONTRACT`로 거부한다.
- 첫 실제 업무 adapter로 `loops/repository-file-change`를 추가했다. 승인된
  patch를 workspace 아래의 명시된 Git repository index에만 적용하고,
  `git diff --check`와 changed-file evidence를 검증하며, rollback은 승인된
  patch만 reverse apply한다. commit, push, PR, deploy는 수행하지 않는다.
  workspace 밖 repository를 지정한 negative test는 `BLOCKED_SCOPE`로 거부됐다.
- 별도 workspace 내부 test repository에서 positive path도 실행했다.
  `PREFLIGHT_PASS → APPLY_PASS → VERIFY_PASS → ROLLBACK_PASS`를 확인했고,
  fixture는 `ADAPTER_APPLIED` 후 `ADAPTER_BASELINE`으로 복구됐다. commit과
  push는 수행하지 않았다.
- `collect-observability.sh`를 추가해 run/flow ID, elapsed time, mutation count,
  rollback 여부, retry count, evaluator status, approval identity를
  `observability.json`으로 수집한다. 최신 성공 run과 rollback run에 모두
  적용했으며, identity가 없는 경우 `NOT_RECORDED`로 명시한다.
- promotion checker가 실제 `openclaw security audit --json`를 호출하도록
  강화했다. 최신 판정은 `audit critical=0`, artifacts/evaluator/rollback/
  observability/managed flow 모두 PASS였고, approval identity 하나만
  BLOCKED로 남았다.
- 새 v8 managed flow에서 identity gate의 실제 fail-closed 동작을 검증했다.
  resume 시 Lobster 자체가 `Workflow step approval approval requires approver
  identity; set LOBSTER_APPROVAL_APPROVED_BY`로 실패했고, flow는 failed,
  canary/apply는 실행되지 않았으며 target은 `M3_BASELINE`을 유지했다.
- 설치된 Lobster plugin에 최소 bridge를 패치했다. tool factory의
  Gateway-trusted `requesterSenderId`만 resume 시
  `LOBSTER_APPROVAL_APPROVED_BY`로 전달하고 모델 입력에는 identity 필드를
  노출하지 않는다. plugin doctor, Gateway health, 재시작은 PASS했다. 다만
  설치 패키지 직접 패치이므로 업그레이드 시 소실될 수 있고, 실제 Discord
  origin positive cycle 전까지 production PASS로 올리지 않는다.
- v9 approval delivery를 로그로 재검증했으나 Task Flow의 `waitJson`만 생성되고
  Discord native approval delivery event는 생성되지 않았다. 따라서 identity
  bridge 이전에 Lobster approval을 기존 Discord approval route로 전달하는
  adapter가 필요하다. 외부 메시지는 자동 발송하지 않았고, 이 상태를
  `BLOCKED_DELIVERY`로 기록한다.
- 이후 `approvals.plugin`을 main agent와 정확한 Discord 승인자
  `user:334304017289314307` 대상으로 제한 설정했다. config validate, Gateway
  restart/health, plugin doctor는 PASS했다. 다만 기존 v9 wait는 소급 전달되지
  않으므로 Lobster approval을 plugin approval로 변환하는 adapter가 여전히
  필요하다.
- native Lobster-to-plugin approval adapter의 v10 실제 호출은 Gateway의
  `missing scope: operator.approvals`로 fail-closed했다. flow
  `14b111d7-3afe-4c3e-ad3d-adb3d8bd6888`는 `run_lobster`에서 종료됐고
  mutation은 시작되지 않았다. 다음 수정은 broad operator 권한이 아니라
  plugin에 한정된 approvals RPC capability를 제공하는 것이다.
- 승인자 증거를 단순 문자열로 우회하지 않도록
  `contracts/approval-identity-evidence.schema.json`과 검증기를 추가했다.
  `source=gateway_verified`, requiredApprover/flow binding, assertion payload
  SHA-256이 모두 맞아야 승격 검사에 통과한다. 현재 v8은 이 증거를 생성하지
  못하므로 여전히 BLOCKED이며, 이것은 해결되지 않은 런타임 통합 작업이다.
- promotion checker의 managed flow ID를 과거 실행에 하드코딩하지 않고 해당
  run의 `observability.json.flowId`에서 읽도록 수정했다. 따라서 새 approval
  cycle이 과거 flow의 성공으로 잘못 승격되는 경로를 제거했다.

- OpenClaw Agent Loop: https://docs.openclaw.ai/concepts/agent-loop
- OpenClaw Context: https://docs.openclaw.ai/concepts/context
- OpenClaw Task Flow: https://docs.openclaw.ai/automation/taskflow
- OpenClaw Skills: https://docs.openclaw.ai/skills
- OpenClaw Plugin Hooks: https://docs.openclaw.ai/plugins/hooks
- OpenClaw Sandboxing: https://docs.openclaw.ai/gateway/sandboxing
- OpenAI Codex loop: https://openai.com/index/unrolling-the-codex-agent-loop/
- OpenAI harness engineering: https://openai.com/index/harness-engineering/
- Anthropic long-running harness: https://www.anthropic.com/engineering/harness-design-long-running-apps
- Loop Engineering reference: https://github.com/cobusgreyling/loop-engineering

## 2026-07-23 current control-plane hardening

The current implementation hardens only verification, operations, freshness,
and documentation. Git push, pull request, deployment, and message/email
side-effect contracts remain intentionally out of scope.

- Independent evaluator: evidence-manifest SHA-256 verification, packet hash
  binding, result/check schema validation, fail-closed PASS rules, and tool-call
  rejection are implemented in `verification/evaluator-contract.sh` and wired
  into the M3 fresh verifier.
- Observability: schema v2 records run/flow/thread identity, stage records,
  timing, mutation count, rollback, retries, approval identity, and evaluator
  status. New promotion candidates must validate it with
  `verification/validate-observability.sh`.
- TaskFlow operations: read-only inventory checks are implemented. State-changing
  restart/resume/duplicate/revision/timeout recovery scenarios are documented as
  separately approved operational tests, not silently executed.
- Freshness: time-sensitive evidence is now a validated input contract with
  source URL, retrieval time, effective date/version, and claim mapping.
- Promotion is adapter-specific. See
  `verification/adapter-promotion-matrix.md`; a PASS from one adapter cannot
  authorize another adapter's side effect.

## 2026-07-24 runtime application and verification

- The attached Agent/Harness/Loop design is applied using OpenClaw-native
  workspace policy, Skills, bounded agent graphs, TaskFlow/Lobster, durable
  evidence, and a fresh evaluator. No external agent framework was added.
- The shared `social` agent is now `sandbox=all`, `workspaceAccess=none`,
  `tools.profile=minimal`, and denies filesystem, runtime, and web groups.
  This prevents the 9B public/shared agent from receiving uncontrolled web or
  host-workspace access.
- The native Lobster orchestrator is now sandboxed with no workspace access and
  only the Lobster tool exposed.
- After Gateway restart: `openclaw config validate`, Gateway health,
  structural regression, security static regression, live orchestrator
  connection, and TaskFlow operational checks all returned PASS.
- Current security audit: `critical=0`; the remaining single warning is the
  intentional multi-user heuristic for a Discord allowlist on a personal
  Gateway. Task audit reports zero errors; stale waiting/blocked flows are
  historical operational-test artifacts and are not silently cancelled.
- Direct execution of the report-only health runner without its graph binding
  is rejected as `BLOCKED_GRAPH_REQUIRED`, preserving the orchestrator boundary.

## 2026-07-25 integrated evidence and readiness implementation

- Added `contracts/operation-readiness.md` as the fail-closed gate for
  mutation, approval, delivery, and external side effects.
- Captured `verification/BASELINE-20260725.json` with config, Gateway,
  security, TaskFlow, structural, and live-orchestrator evidence.
- Added claim, tool-execution, and freshness evidence schemas, plus validators
  for claim and tool evidence.
- Strengthened `evaluator-contract.sh`: PASS now requires non-empty evidence
  for every check; empty or unknown checks cannot be promoted.
- Strengthened the task-orchestrator, result-verifier, and workspace policies
  against unsupported completion, stale/hash-mismatched evidence, same-session
  verification, and error-to-success conversion.
- Added `verification/hallucination-negative-regression.sh`; current result is
  `HALLUCINATION_NEGATIVE_REGRESSION_PASS` with five negative/positive cases.
- Added the hallucination regression to security static regression.
- Gateway probe instability was explained as an execution-context boundary:
  five outside-sandbox health probes passed while five sandbox-local probes
  failed. Readiness now accepts only a freshly validated trusted external
  health artifact; it does not reinterpret a sandbox failure as PASS.
- Added `verification/check-approval-bridge.sh` and expanded installed
  hardening checks. The current Lobster bundle statically contains the native
  `plugin.approval.request`/`waitDecision` bridge and binds
  `decision.resolvedBy` to runtime-only `approvalIdentity`.
- Added fake-approver and wrong-flow negative tests; both pass closed.
- Executed the real Discord positive cycle on 2026-07-25:
  flow `2edd0ea0-c4c7-4a7c-acf5-b6d090ef58d4` reached `succeeded`, the
  Gateway-trusted identity matched `discord:334304017289314307`, the bounded
  target mutation and independent evaluator both passed, and rollback restored
  the baseline SHA. The complete summary is
  the retained final receipt for the run. Detailed run artifacts are now
  ephemeral under the evidence-retention policy and are removed after
  verification.
