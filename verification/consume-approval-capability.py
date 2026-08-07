#!/usr/bin/env python3
import json
import socket
import sys
from pathlib import Path

if len(sys.argv) != 5:
    raise SystemExit("usage: consume-approval-capability.py <socket> <capability-file> <operation> <run-dir>")
socket_path, capability_file, operation, run_dir = sys.argv[1:]
if Path(capability_file).name != capability_file or not capability_file.endswith(".json"):
    raise SystemExit("QA_CAPABILITY_BLOCKED: capability file must be a JSON basename")
if not run_dir.startswith("/"):
    raise SystemExit("QA_CAPABILITY_BLOCKED: run directory must be absolute")
request = {
    "action": "consume",
    "operation": operation,
    "capabilityFile": capability_file,
    "runDir": run_dir,
}
with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as conn:
    conn.connect(socket_path)
    conn.sendall((json.dumps(request, separators=(",", ":")) + "\n").encode())
    with conn.makefile("r", encoding="utf-8") as stream:
        response = json.loads(stream.readline())
if response.get("ok") is not True:
    raise SystemExit("QA_CAPABILITY_BLOCKED: " + str(response.get("error", "broker rejected consume")))
print(response.get("result", "CAPABILITY_CONSUME_PASS"))
