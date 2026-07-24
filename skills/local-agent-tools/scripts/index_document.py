#!/usr/bin/env python3
import argparse
import hashlib
import html.parser
import json
import pathlib
import re
import subprocess
import zipfile
import xml.etree.ElementTree as ET

WORKSPACE = pathlib.Path("/home/ssssjiu/.openclaw/workspace").resolve()
MEDIA = pathlib.Path("/home/ssssjiu/.openclaw/media/inbound").resolve()
OUTPUT = WORKSPACE / "knowledge" / "imports"
MAX_BYTES = 25 * 1024 * 1024


class TextHTMLParser(html.parser.HTMLParser):
    def __init__(self):
        super().__init__()
        self.parts = []

    def handle_data(self, data):
        if data.strip():
            self.parts.append(data.strip())


def allowed(path):
    return path == MEDIA or MEDIA in path.parents or path == WORKSPACE or WORKSPACE in path.parents or pathlib.Path("/tmp/openclaw") in path.parents


def extract_docx(path):
    with zipfile.ZipFile(path) as archive:
        info = archive.getinfo("word/document.xml")
        if info.file_size > MAX_BYTES:
            raise ValueError("DOCX XML exceeds extraction limit")
        root = ET.fromstring(archive.read(info))
    ns = "{http://schemas.openxmlformats.org/wordprocessingml/2006/main}"
    paragraphs = []
    for para in root.iter(ns + "p"):
        text = "".join(node.text or "" for node in para.iter(ns + "t")).strip()
        if text:
            paragraphs.append(text)
    return "\n\n".join(paragraphs)


def extract(path):
    suffix = path.suffix.lower()
    if suffix == ".pdf":
        result = subprocess.run(["pdftotext", "-layout", str(path), "-"], check=True, capture_output=True, timeout=120)
        return result.stdout.decode("utf-8", errors="replace")
    if suffix == ".docx":
        return extract_docx(path)
    if suffix in {".txt", ".md", ".csv", ".log", ".yaml", ".yml"}:
        return path.read_text(encoding="utf-8", errors="replace")
    if suffix == ".json":
        return json.dumps(json.loads(path.read_text(encoding="utf-8")), ensure_ascii=False, indent=2)
    if suffix in {".html", ".htm"}:
        parser = TextHTMLParser()
        parser.feed(path.read_text(encoding="utf-8", errors="replace"))
        return "\n\n".join(parser.parts)
    raise ValueError(f"unsupported document type: {suffix or '(none)'}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("source")
    args = parser.parse_args()
    source = pathlib.Path(args.source).expanduser().resolve(strict=True)
    if not source.is_file() or source.is_symlink() or not allowed(source):
        raise SystemExit("source must be a regular file in the workspace, managed inbound media, or /tmp/openclaw")
    size = source.stat().st_size
    if size > MAX_BYTES:
        raise SystemExit(f"source exceeds {MAX_BYTES} bytes")

    digest = hashlib.sha256(source.read_bytes()).hexdigest()
    safe = re.sub(r"[^A-Za-z0-9._-]+", "_", source.stem).strip("._") or "document"
    target = OUTPUT / f"{safe}-{digest[:12]}.md"
    content = extract(source).strip()
    if not content:
        raise SystemExit("no text extracted; use the local vision model for OCR and save its verified text as Markdown")
    OUTPUT.mkdir(parents=True, exist_ok=True)
    target.write_text(
        f"# {source.name}\n\n"
        f"- Imported from: `{source}`\n"
        f"- SHA-256: `{digest}`\n"
        f"- Size: `{size}` bytes\n\n"
        f"## Extracted text\n\n{content}\n",
        encoding="utf-8",
    )
    target.chmod(0o600)
    print(target)


if __name__ == "__main__":
    main()
