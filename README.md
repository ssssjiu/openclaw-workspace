# OpenClaw Workspace

OpenClaw가 로컬 컴퓨터에서 만들고 검증한 코드, 자동화 스크립트, 계약,
검증 도구와 운영 문서를 보관하는 workspace입니다.

## 저장 원칙

- 이 저장소는 결과물과 재현 가능한 문서만 보관합니다.
- OpenClaw 세션, 실행 로그, TaskFlow 상태, 개인 설정과 credential은 보관하지 않습니다.
- 배포 목적이 아닌 정리·버전 관리용 저장소입니다.
- 대용량 파일과 문서 백업은 필요할 때 Google Drive에 별도로 보관합니다.

## 기본 사용 흐름

```text
OpenClaw 로컬 작업 → 검증 → git commit → git push
```

현재 GitHub 저장소는 Private이며 기본 branch는 `master`입니다.

## 주요 디렉터리

- `contracts/`: 승인·side effect·graph 계약
- `loops/`: M3 및 업무 adapter 실행 구조
- `plugins/`: 로컬 OpenClaw plugin 코드
- `skills/`: 재사용 가능한 작업 skill
- `verification/`: 구조·TaskFlow·graph·운영 검증 도구

민감한 runtime 설정은 이 저장소가 아닌 로컬 OpenClaw 설치 영역에서 관리합니다.
