#!/usr/bin/env node
import { spawn } from "node:child_process";

const server = spawn(
  process.execPath,
  ["/home/ssssjiu/.nvm/versions/node/v24.18.0/lib/node_modules/typescript-language-server/lib/cli.mjs", "--stdio"],
  { stdio: ["pipe", "pipe", "inherit"] },
);

let buffer = Buffer.alloc(0);
process.stdin.on("data", (chunk) => {
  buffer = Buffer.concat([buffer, chunk]);
  while (true) {
    const boundary = buffer.indexOf("\r\n\r\n");
    if (boundary < 0) return;
    const header = buffer.subarray(0, boundary).toString("ascii");
    const match = /Content-Length:\s*(\d+)/i.exec(header);
    if (!match) process.exit(2);
    const length = Number(match[1]);
    const end = boundary + 4 + length;
    if (buffer.length < end) return;
    const body = buffer.subarray(boundary + 4, end).toString("utf8");
    buffer = buffer.subarray(end);
    const message = JSON.parse(body);
    if (message.method === "initialize") {
      message.params ??= {};
      message.params.initializationOptions ??= {};
      message.params.initializationOptions.tsserver ??= {};
      message.params.initializationOptions.tsserver.path =
        "/home/ssssjiu/.nvm/versions/node/v24.18.0/lib/node_modules/typescript/lib/tsserver.js";
    }
    const encoded = Buffer.from(JSON.stringify(message));
    server.stdin.write(`Content-Length: ${encoded.length}\r\n\r\n`);
    server.stdin.write(encoded);
  }
});

server.stdout.pipe(process.stdout);
process.stdin.on("end", () => server.stdin.end());
server.on("exit", (code, signal) => {
  if (signal) process.kill(process.pid, signal);
  process.exit(code ?? 1);
});
