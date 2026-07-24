# 구조 지속 평가 보고서

`aggregate-structural-trends.sh`는 외부 상태를 변경하지 않고 실제 누적
`run-log.jsonl`, TaskFlow 통합 evidence, adapter promotion matrix를 집계한다.

집계 규칙:

- PASS 성공률을 임의로 추정하지 않고 event/evidence 개수를 별도 표시한다.
- `BLOCKED`, `NEEDS_WORK`, `PARTIAL`, `NOT_RUN`은 PASS로 합산하지 않는다.
- graph coverage는 동일 graphId의 Orchestrator·Worker·Verifier와
  `agent_graph_runner` source가 모두 있을 때만 PASS다.
- 외부 delivery adapter가 구현되지 않았다는 정책을 계속 명시한다.

최신 결과는 `structural-trends.json`에 기록되며, 이후 변경 후 regression의
비교 기준으로 사용한다.

현재 기준 보고서에는 run-log 76개 event, PASS 계열 39개, BLOCKED/NEEDS_WORK/
PARTIAL 23개, TaskFlow 6개 PASS, qualified Agent graph 1개가 기록되어 있다.

연속 회귀 snapshot `regression-runs/20260723T083245Z`도 PASS했다. Discord
event는 개인용 runtime 1건, 공공용 runtime 1건, 설정·진단 2건으로
분류되었다. 설정·진단 event는 품질률 분모에서 제외하고, scope가 없는 새로운
runtime event가 생기면 `unclassifiedRuntimeEvents`로 별도 경고한다.
