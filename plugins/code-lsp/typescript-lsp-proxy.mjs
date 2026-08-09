#!/usr/bin/env node
import { spawn } from "node:child_process";
import { dirname, join } from "node:path";

// nvm lays out global packages under <node-root>/lib/node_modules, next to
// the node binary itself -- derive it from process.execPath instead of a
// version-pinned path so this keeps working across nvm upgrades.
const globalNodeModules = join(dirname(dirname(process.execPath)), "lib", "node_modules");

const server = spawn(
  process.execPath,
  [join(globalNodeModules, "typescript-language-server/lib/cli.mjs"), "--stdio"],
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
        join(globalNodeModules, "typescript/lib/tsserver.js");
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
