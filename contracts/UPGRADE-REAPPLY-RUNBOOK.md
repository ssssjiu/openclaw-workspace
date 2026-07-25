# OpenClaw/Lobster 업그레이드 후 hardening 재적용 런북

이 문서는 설치된 npm dist에 적용된 로컬 hardening이 OpenClaw 또는 Lobster
업그레이드로 사라지지 않도록 하는 운영 절차다. 이 문서 자체는 증거 파일이
아니며, 명령을 실행해도 새 promotion/evidence packet을 만들지 않는다.

## 원칙

- 업그레이드 전에 Gateway를 중지하고 외부 delivery는 계속 비활성 상태로 둔다.
- 설치 패키지 변경 후 `HARDENING_INTACT`가 나오기 전에는 Gateway를 시작하지 않는다.
- 드리프트가 하나라도 있으면 자동으로 우회하거나 부분적으로 실행하지 않고
  `HARDENING_DRIFT` 상태에서 중단한다.
- 현재 로컬 패치는 upstream 릴리스에 포함됐다는 확인이 없으므로, upstream
  버전이 바뀌었다고 해서 자동으로 안전하다고 간주하지 않는다.
- 원본 패치 diff가 별도 파일로 보존되어 있지 않으므로, 드리프트 발생 시
  설치 dist를 임의로 문자열 치환하지 말고 먼저 해당 버전의 upstream source,
  변경된 함수 문맥, package lock 무결성을 검토한다.

## 업그레이드 전

1. 현재 상태를 읽기 전용으로 확인한다.

   ```bash
   openclaw config validate
   openclaw plugins doctor
   bash .openclaw/workspace/verification/check-installed-hardening.sh
   bash .openclaw/workspace/verification/check-plugin-supply-chain.sh
   ```

2. `HARDENING_INTACT`, `SUPPLY_CHAIN_INTACT`, config valid, plugins doctor
   정상일 때만 업그레이드를 진행한다. 어느 하나라도 실패하면 업그레이드를
   보류한다.

3. 업그레이드 대상의 정확한 버전과 package-lock 변경을 먼저 검토한다.
   floating dependency, integrity 누락, 예상하지 않은 package origin이 있으면
   설치하지 않는다.

## 업그레이드 직후

1. Gateway를 시작하지 않은 상태에서 설치 패키지의 drift를 확인한다.

   ```bash
   bash .openclaw/workspace/verification/check-installed-hardening.sh
   ```

2. `HARDENING_DRIFT`이면 즉시 중단한다. 이 상태에서는 resume, recover,
   approval, 외부 delivery를 호출하지 않는다.

3. upstream 변경이 로컬 패치와 충돌하지 않는지 다음 계약과 대조한다.

   - `.openclaw/workspace/contracts/UPSTREAM-LOBSTER-IDENTITY-BRIDGE.md`
   - `.openclaw/workspace/verification/check-installed-hardening.sh`
   - 설치된 Lobster의 resume/recover owner·identity binding
   - embedded environment allowlist 및 `NODE_PATH` 차단
   - approval created/expiry timestamps가 resume environment로 전달되는지
   - 만료·미래·120초 초과 approval이 `BLOCKED_FRESHNESS`로 차단되는지
   - realpath/symlink/`O_NOFOLLOW` 경로 보호
   - OpenClaw core flow JSON의 resume token redaction

4. 패치가 필요한 경우, 해당 버전에 맞는 검토된 source-level patch를 적용한
   뒤 아래의 전체 정적 회귀를 다시 실행한다. 검토되지 않은 blind replacement는
   허용하지 않는다.

   ```bash
   bash .openclaw/workspace/verification/run-security-static-regression.sh
   bash .openclaw/workspace/verification/check-installed-hardening.sh
   bash .openclaw/workspace/verification/check-plugin-supply-chain.sh
   bash .openclaw/workspace/verification/test-stale-approval.sh
   ```

5. 모든 검사 통과 후에만 Gateway를 시작하고, 다음 read-only 상태 점검을 한다.

   ```bash
   openclaw config validate
   openclaw plugins doctor
   openclaw gateway health
   ```

## 실패 처리

- `HARDENING_DRIFT`: Gateway를 시작하지 않고 버전을 고정하거나 이전 설치로
  복구한 뒤 원인 분석한다.
- `SUPPLY_CHAIN_DRIFT`: package-lock과 registry origin/integrity를 검토하고
  플러그인 재설치·자동 수정은 승인 없이 하지 않는다.
- Gateway health 실패: approval resume/recover와 외부 delivery를 실행하지
  않고 Gateway 로그와 설치 상태만 조사한다.
- 실제 runtime 재검증이 필요해도 사용자가 별도로 허용하기 전에는 새 증거
  packet이나 PASS 주장용 fixture를 생성하지 않는다.

## 현재 상태

현재 설치 상태는 이 런북을 작성한 시점에 `HARDENING_INTACT`,
`SUPPLY_CHAIN_INTACT`, config valid, plugins doctor 정상, Gateway health OK다.
이는 현재 설치 상태의 정적 점검 결과이며, 미래 업그레이드의 성공을 의미하지
않는다.
