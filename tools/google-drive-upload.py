#!/usr/bin/env python3
"""Upload a local file to a private Google Drive folder using OAuth."""

import argparse
import os
from pathlib import Path

from google.auth.transport.requests import Request
from google.oauth2.credentials import Credentials
from google_auth_oauthlib.flow import InstalledAppFlow
from googleapiclient.discovery import build
from googleapiclient.http import MediaFileUpload

SCOPES = ["https://www.googleapis.com/auth/drive.file"]


def auth(credentials_path: Path, token_path: Path) -> Credentials:
    creds = Credentials.from_authorized_user_file(str(token_path), SCOPES) if token_path.exists() else None
    if not creds or not creds.valid:
        if creds and creds.expired and creds.refresh_token:
            creds.refresh(Request())
        else:
            flow = InstalledAppFlow.from_client_secrets_file(str(credentials_path), SCOPES)
            creds = flow.run_local_server(
                port=0,
                open_browser=False,
                authorization_prompt_message="Open this URL in your browser:\n{url}\n",
            )
        token_path.parent.mkdir(parents=True, exist_ok=True)
        token_path.write_text(creds.to_json(), encoding="utf-8")
        os.chmod(token_path, 0o600)
    return creds


def get_or_create_folder(service, name: str) -> str:
    escaped = name.replace("'", "\\'")
    query = (
        "name = '" + escaped + "' and mimeType = 'application/vnd.google-apps.folder' "
        "and 'root' in parents and trashed = false"
    )
    found = service.files().list(q=query, spaces="drive", fields="files(id,name)").execute().get("files", [])
    if found:
        return found[0]["id"]
    metadata = {"name": name, "mimeType": "application/vnd.google-apps.folder", "parents": ["root"]}
    return service.files().create(body=metadata, fields="id").execute()["id"]


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("file", type=Path)
    parser.add_argument("--folder", default="OpenClaw Workspace")
    parser.add_argument("--credentials", type=Path, default=Path("google-drive-credentials/client_secret.json"))
    parser.add_argument("--token", type=Path, default=Path("google-drive-credentials/token.json"))
    args = parser.parse_args()
    if not args.file.is_file():
        parser.error(f"file not found: {args.file}")
    if not args.credentials.is_file():
        parser.error(f"OAuth client file missing: {args.credentials}")

    service = build("drive", "v3", credentials=auth(args.credentials, args.token), cache_discovery=False)
    folder_id = get_or_create_folder(service, args.folder)
    metadata = {"name": args.file.name, "parents": [folder_id]}
    media = MediaFileUpload(str(args.file), resumable=True)
    result = service.files().create(body=metadata, media_body=media, fields="id,name,webViewLink").execute()
    print(result)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
