# TaskFlow 운영 검증 계약

목적: TaskFlow의 장기 실행 신뢰성을 확인하되, 검증 자체가 flow 생성·재개·취소·Gateway 재시작을 수행하지 않도록 한다.

## 읽기 전용 기본 검증

`taskflow-operational-check.sh`는 다음만 검사한다.

- 현재 flow inventory 조회 가능 여부
- `loops/CONTRACT.md`와 event log 존재 여부
- `STOP` kill switch가 활성화되어 있지 않은지
- 실행 결과에 mutation 목록이 비어 있는지

실행 결과가 `BLOCKED`이면 운영 승격을 중단한다.

`taskflow-scenario-baseline.sh`는 현재 Gateway의 읽기 전용 baseline을 만들며,
상태 변경 시나리오를 `NOT_RUN`으로 명시한다. `validate-taskflow-scenarios.sh`는
`NOT_RUN`이 하나라도 있으면 `PARTIAL`(exit 1)로 종료한다. 따라서 baseline
PASS를 실제 복구 테스트 PASS로 오인할 수 없다.

## 별도 승인으로 수행할 운영 시나리오

### 중복 요청 방지 상태

OpenClaw/Lobster native managed-flow entrypoint의 `tools.invoke` 레벨
`idempotencyKey`는 TaskFlow 생성 idempotency와 별개이므로, 호출자는 안정적인
`requestId`를 Lobster 인자로 제공해야 한다. 현재 entrypoint는 이 `requestId`를
작업 디렉터리의 durable registry에 원자적으로 예약한 뒤에만 managed flow를
생성하며, 중복이면 `BLOCKED_DUPLICATE`로 즉시 종료한다.

`taskflow-request-registry.sh`는 같은 계약을 독립 fixture에서도 검증한다.
native integration 검증에서는 첫 요청이 flow
`509a501f-3af6-4659-8b41-876c68966526` 하나만 생성했고, 두 번째 동일
`requestId` 요청은 `BLOCKED_DUPLICATE`가 되었으며 추가 flow나 mutation은
확인되지 않았다. 단, 첫 요청 자체는 비대화형 승인 브리지의 decision unavailable로
실패했으므로 approval 성공을 의미하지 않는다.

다음 시나리오는 실제 상태를 바꾸므로 읽기 전용 점검과 분리한다.

1. Gateway 재시작 중 flow 복구 — PASS (durable checkpoint + explicit resume)
   `taskflow-recovery-scan.sh`는 재시작 후 후보를 `RECOVERY_REQUIRED`로
   fail-closed 감지하고, `taskflow-explicit-resume.sh`는 registry flowId,
   ownerKey, 현재 revision, resume token, approval identity를 대조한 뒤에만
   resume RPC를 허용한다. 자동 replay는 승인·owner context 우회 위험 때문에
   계속 비활성화한다. 전용 flow `75c73afe-62f6-40d5-a2ac-bdc6067b6f6d`는
   Gateway 재시작 후 명시적 resume으로 succeeded/revision 3에 도달했다.
2. approval 대기 중 resume
3. 같은 request 재수신 시 중복 실행 방지 — PASS (native integration)
4. revision 충돌 및 stale resume 차단 — PASS (native integration)
5. 단계 timeout 후 retry budget 소진 — PASS
6. process 종료 후 마지막 durable state 복구 — PASS (process_recovery checkpoint + explicit recover)

각 시나리오는 별도 run ID, flow ID, 시작·종료 시각, 기대 상태, 실제 상태,
mutation 여부를 기록해야 한다. 하나라도 기대 상태와 다르면 `BLOCKED`이며,
성공으로 추정하지 않는다.

최신 통합 판정은 `taskflow-test-runs/manual-20260723T052500Z/scenario-evidence-v2.json`에
기록했다. 기존 `scenario-evidence.json`은 첫 baseline 실행 당시의 역사적 기록으로
그대로 보존하며, 당시 5개가 `NOT_RUN`이었던 사실을 덮어쓰지 않는다.
