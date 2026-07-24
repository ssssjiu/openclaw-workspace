# Google Drive API 백업

이 도구는 OpenClaw 결과물을 개인 Google Drive에 보관하기 위한 선택적 백업 경로입니다.
GitHub 저장소와 배포를 대체하지 않습니다.

## 1회 설정

1. [Google Cloud Console](https://console.cloud.google.com/)에서 프로젝트를 만듭니다.
2. Google Drive API를 활성화합니다.
3. OAuth consent screen을 설정합니다.
4. OAuth client ID를 `Desktop app` 유형으로 만들고 JSON을 내려받습니다.
5. 파일을 다음 위치에 저장합니다.

```text
google-drive-credentials/client_secret.json
```

인증파일과 생성되는 `token.json`은 `.gitignore`로 저장소에서 제외됩니다.

## 설치 및 실행

```bash
python3 -m pip install -r tools/requirements-google-drive.txt
python3 tools/google-drive-upload.py README.md
```

첫 실행 때 브라우저 OAuth 인증을 한 번 수행합니다. 이후에는 로컬 token을 사용합니다.
도구는 root에 `OpenClaw Workspace` 폴더를 만들거나 기존 폴더를 재사용합니다.

권한은 생성·업로드한 파일에 한정된 `drive.file` scope를 사용합니다.

## 전체 작업공간 백업

```bash
bash tools/backup-workspace-to-drive.sh
```

추적 중인 Git 파일만 백업 허용 목록으로 사용합니다. 따라서 인증정보, 토큰,
개인 메모리, 실행 상태 등 `.gitignore` 대상은 포함되지 않습니다. 임시 압축파일은
업로드가 끝나면 컴퓨터에서 자동 삭제되고, Drive의 `OpenClaw Workspace Backups`
폴더에만 남습니다.

## 자동 백업

사용자 크론에 매일 03:00(KST) 자동 백업이 등록되어 있습니다. 기존 시스템의
다른 크론 작업은 변경하지 않습니다.
