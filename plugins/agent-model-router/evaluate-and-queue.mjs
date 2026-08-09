#!/usr/bin/env node
// Detached sidecar for agent-model-router's agent_end hook. The hook itself
// has a hard 30s timeout enforced by the plugin runtime; a real evaluator
// call routinely takes longer than that under load, so the hook only spawns
// this script (detached, unawaited) and returns immediately. This process
// is free to take as long as it needs.
import { readFileSync, appendFileSync, mkdirSync } from "node:fs";
import { dirname } from "node:path";
import { execFile } from "node:child_process";
import { promisify } from "node:util";

const execFileAsync = promisify(execFile);

const [, , inputPath] = process.argv;
if (!inputPath) process.exit(2);
const { prompt, answer, verifyAgent, verifyModel, openclawBin, queuePath } = JSON.parse(readFileSync(inputPath, "utf8"));

const verdictPrompt = `User asked: ${prompt}\nAssistant answered: ${answer}\nJudge only whether this answer is confident and correct. Reply with exactly one word: PASS or FAIL.`;

try {
  const { stdout } = await execFileAsync("/usr/bin/node", [
    openclawBin, "agent",
    "--agent", verifyAgent,
    "--model", verifyModel,
    "--thinking", "low",
    "--message", verdictPrompt,
    "--json"
  ], { timeout: 180000 });
  const parsed = JSON.parse(stdout);
  const text = parsed?.result?.payloads?.[0]?.text ?? parsed?.payloads?.[0]?.text ?? "";
  const verdict = text.trim().toUpperCase();
  if (verdict.startsWith("PASS")) process.exit(0);
  mkdirSync(dirname(queuePath), { recursive: true });
  appendFileSync(queuePath, `${JSON.stringify({
    queuedAt: new Date().toISOString(),
    message: prompt,
    mainAnswer: answer,
    evaluatorVerdict: verdict || "FAIL",
    route: { routeId: "default" }
  })}\n`);
} catch {
  // Evaluator unreachable or errored: drop silently, matching the hook's
  // own best-effort behavior — a missed escalation is not worth crashing
  // over, and there is no user-facing reply to correct at this point.
  process.exit(1);
}
