# Adapter별 Production 승격 기준

공통 기준을 통과했다고 다른 adapter가 자동 승격되지는 않는다. 각 adapter는
자신의 side effect 범위에 대해 별도 evidence packet과 별도 approval scope를
가져야 한다.

| Adapter | 현재 상태 | 허용 범위 | 필수 승격 증거 | 외부 작업 |
|---|---|---|---|---|
| `l3-demo` | PASS | 지정 target 한 파일 | approval identity, canary, apply, deterministic verify, rollback drill, fresh evaluator, observability v2, audit critical=0 | 없음 |
| `repository-file-change` | PASS | 승인된 tracked file allowlist | patch hash, exact changed files, approval identity, canary/apply/verify, rollback, fresh evaluator, observability v2, audit critical=0 | commit/push/PR/deploy 없음 |
| `git-commit` | PASS (local only) | 승인된 staged diff의 local commit 1개 | repository/branch/staged diff/message binding, approval identity, commit verify, revert rollback, fresh evaluator, observability v2 | push/PR/deploy 없음 |
| `git-push` | 승인 대기 | 고정된 personal remote의 단일 branch ref | remote/branch/commit binding, 별도 approval, canary, push 후 `ls-remote`, fresh evaluator, observability v2 | 승인된 personal remote push만 |
| `pull-request` | 미구현 | 해당 없음 | 별도 contract 필요 | 구현 금지 |
| `deployment` | 미구현 | 해당 없음 | 별도 contract 필요 | 구현 금지 |
| `message/email` | 미구현 | 해당 없음 | 별도 contract 필요 | 구현 금지 |

## 공통 Gate

다음 모두가 해당 adapter의 동일한 run에 대해 PASS여야 한다.

```text
contract validation
+ exact scope binding
+ approval identity
+ canary
+ deterministic verification
+ rollback drill (side effect가 되돌릴 수 있는 경우)
+ fresh evaluator
+ observability v2
+ TaskFlow 운영 검증
+ security audit critical = 0
```

`PASS`가 아닌 adapter는 production 업무에 연결하지 않는다. 특히 한 adapter의
승인이나 evaluator 결과를 다른 adapter의 승인으로 재사용하지 않는다.
