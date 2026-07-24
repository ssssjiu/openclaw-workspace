# Orchestrator–Worker–Verifier 구조 검증

검증 대상은 `contracts/orchestrator-graph.schema.json`과
`verification/orchestrator-graph-fixture.json`이다. 그래프는 Orchestrator가
Worker를 의존성 순서로 실행하고, 모든 필수 Worker가 완료된 뒤에만 Verifier가
판정하는 최소 계약을 표현한다.

`validate-orchestrator-graph.sh`와 `validate-orchestrator-events.sh`는 다음을
결정론적으로 확인한다.

- 부분 실패는 성공으로 승격되지 않고 `blocked`가 된다.
- 재시도는 `maxRetries=1` 범위를 넘지 않는다.
- checkpoint 이후 이미 완료된 Worker는 `skipped_checkpoint`로 재실행되지 않는다.
- Verifier는 필수 Worker 실패 상태에서 실행되지 않는다.
- 그래프 계약은 외부 side effect를 허용하지 않는다.
- 실제 event 순서에서 의존성이 완료되기 전 Worker/Verifier가 실행되지 않는다.

실행 결과: `ORCHESTRATOR_GRAPH_PASS`, `ORCHESTRATOR_EVENTS_PASS`.

이 검증은 실제 Worker 프로세스 스케줄러나 외부 adapter의 실행을 대체하지
않는다. 따라서 구조 계약은 통과했지만, 이후 지속 평가 단계에서 실제 실행
로그와 graph event를 연결하는 regression 검증이 필요하다.

실제 `loops/run-log.jsonl`에 대해서는 `validate-live-orchestrator-connection.sh`를
별도로 실행한다. Lobster managed timeout fixture를 실행한 뒤 실제 로그에서
`graphEvents: 2`(`started`, `blocked`)를 확인했고 이 검증은 `PASS`가 되었다.
단, 현재 연결은 Lobster managed-flow 경로에 한정되며, 일반 Agent scheduler의
다중 Worker graph event까지 연결되었다는 뜻은 아니다.

이를 별도로 `validate-agent-orchestrator-runtime.sh`가 검사한다. 동일한
`graphId`에 `orchestrator`, `worker`, `verifier` role이 모두 있어야 PASS이며,
현재는 Lobster 테스트가 orchestrator/worker event만 생성하므로
`BLOCKED_RUNTIME`이 예상 결과다.

`run-agent-orchestrator-smoke.sh`는 실제 `openclaw agent` Gateway 호출로
research Worker와 evaluator Verifier를 실행한다. 첫 실행은 Docker sandbox
image 검사 권한 오류로 `BLOCKED_RUNTIME`이었지만, 권한이 허용된 재실행은
Worker와 fresh Verifier 모두 완료했고 `agent-graph-20260723T074427Z`에서
`PASS`를 기록했다. 같은 graphId의 세 role event에 대해 runtime gate도
`qualifiedGraphs: 1`로 PASS했다.
