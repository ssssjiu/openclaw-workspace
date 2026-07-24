# Repository Health Check

OpenClaw의 첫 report-only 파일럿 파이프라인이다.

## 목적

현재 OpenClaw 런타임과 workspace의 상태를 읽기 전용으로 점검하고, 수정·전송·배포 없이 증거 보고서를 만든다.

## 실행

```bash
./run.sh
```

또는 workspace 기준으로:

```bash
bash loops/repository-health-check/run.sh
```

## 점검 항목

- OpenClaw 설정 검증
- agent 목록
- hook 상태
- background task audit
- Task Flow 목록
- workspace Git 상태
- Gateway probe 상태

## 안전 경계

- 파일 수정 없음
- Git 변경 없음
- 외부 메시지 전송 없음
- plugin 설치·활성화 없음
- Gateway 재시작 없음
- 결과는 `loops/repository-health-check/runs/`에 저장

## 판정

- `PASS`: 필수 점검이 통과하고 audit 오류가 없음
- `NEEDS_WORK`: 보고서는 생성됐지만 Gateway 또는 일부 런타임 점검이 비정상
- `BLOCKED`: OpenClaw CLI 또는 workspace를 확인할 수 없음

