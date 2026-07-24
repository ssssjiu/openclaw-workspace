# OpenClaw 운영 Runbook

## 기본 원칙

- PASS는 같은 run의 결정론적 검증, fresh evaluator, observability evidence가 모두 있을 때만 사용한다.
- 외부 side effect contract는 adapter별로 분리하며 승인·rollback·검증을 공유하지 않는다.
- 읽기 전용 점검은 상태 변경 시나리오의 성공을 증명하지 않는다.
- 최신성 질문은 출처·조회 시각·유효 버전·claim mapping이 없으면 BLOCKED한다.

## 일상 점검

```bash
verification/taskflow-operational-check.sh /tmp/openclaw-taskflow-check
verification/aggregate-observability.sh loops/run-log.jsonl /tmp/openclaw-observability.json
skills/freshness-gate/run-cases.sh
```

## TaskFlow 장애 대응

1. `loops/STOP` 존재 여부를 확인한다.
2. flow inventory와 event log를 읽기 전용으로 수집한다.
3. 마지막 durable state, revision, approval wait를 확인한다.
4. 동일 requestId의 중복 flow가 없는지 확인한다.
5. 원인이 권한·credential·외부 상태이면 재시도하지 않고 BLOCKED한다.
6. 상태 변경 테스트는 별도 test flow와 별도 승인 후 실행한다.

## 승격 체크

adapter별 matrix의 모든 필수 gate가 PASS인지 확인한다. 다른 adapter의 PASS,
approval, evidence를 재사용하지 않는다.

## 현재 금지 범위

Git push, PR 생성, 배포, 메시지·이메일 전송 contract는 현재 구현하지 않는다.
