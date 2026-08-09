import { definePluginEntry } from "openclaw/plugin-sdk/plugin-entry";
import { readFileSync, appendFileSync, mkdirSync } from "node:fs";
import { join, dirname } from "node:path";
import { execFile } from "node:child_process";
import { promisify } from "node:util";

const execFileAsync = promisify(execFile);

const WORKSPACE_ROOT = process.env.OPENCLAW_WORKSPACE_ROOT || "/opt/openclaw-workspace";
const ROUTING_CONFIG_PATH = process.env.OPENCLAW_AGENT_ROUTING_CONFIG || join(WORKSPACE_ROOT, "config/agent-routing.json");
const OPENCLAW_BIN = process.env.OPENCLAW_BIN || "/opt/openclaw-runtime/openclaw/dist/index.js";
const ESCALATION_QUEUE_PATH = join(WORKSPACE_ROOT, "verification/escalation/runs/queue.jsonl");

function loadRoutingConfig() {
  try {
    const parsed = JSON.parse(readFileSync(ROUTING_CONFIG_PATH, "utf8"));
    if (parsed?.schemaVersion === 2 && Array.isArray(parsed.routes)) return parsed;
  } catch {
    // Missing/invalid config: router stays inert, default model resolution applies.
  }
  return null;
}

// Returns the matched route, or null if the prompt fell through to default
// (i.e. low routing confidence — same meaning as select-agent-route.sh).
function matchRoute(routing, prompt) {
  if (!routing || typeof prompt !== "string" || prompt.length === 0) return null;
  for (const route of routing.routes) {
    const prefixes = Array.isArray(route.prefixes) ? route.prefixes : [];
    if (prefixes.some((prefix) => typeof prefix === "string" && prompt.startsWith(prefix))) return route;
  }
  const lowerPrompt = prompt.toLowerCase();
  for (const route of routing.routes) {
    const whenAny = Array.isArray(route.whenAny) ? route.whenAny : [];
    if (whenAny.some((needle) => typeof needle === "string" && lowerPrompt.includes(needle.toLowerCase()))) return route;
  }
  return null;
}

// Only routes that keep agent:"main" can be applied via before_model_resolve
// — it can override which model an already-selected agent uses, but it
// cannot redirect the message to a different agent (that would need its own
// tools and skills, e.g. research's web_search/web_fetch, which main
// doesn't have). Routes targeting another agent are intentionally left
// unmatched so default main behavior stands.
function selectModelOverride(route) {
  return route && route.agent === "main" ? route.model : null;
}

function extractText(content) {
  if (typeof content === "string") return content;
  if (Array.isArray(content)) return content.filter((b) => b?.type === "text").map((b) => b.text ?? "").join("\n");
  return "";
}

function lastMessageText(messages, role) {
  if (!Array.isArray(messages)) return "";
  for (let i = messages.length - 1; i >= 0; i -= 1) {
    const msg = messages[i];
    if (msg?.role === role) return extractText(msg.content);
  }
  return "";
}

function appendToEscalationQueue(entry) {
  mkdirSync(dirname(ESCALATION_QUEUE_PATH), { recursive: true });
  appendFileSync(ESCALATION_QUEUE_PATH, `${JSON.stringify(entry)}\n`);
}

// Mirrors verification/run-routed-agent.sh's escalation check, but driven by
// a real completed message instead of a manual CLI invocation: on a
// low-confidence default-route reply from main, ask evaluator for a cheap
// PASS/FAIL double-check, and queue for verification/run-escalation-batch.sh
// (cron-driven, off-hours) on FAIL. Never calls the heavy escalation model
// directly — see agent-routing.json's escalation.usageNote.
async function maybeQueueEscalation({ routing, prompt, answer, log }) {
  const verifyRoute = routing.routes.find((route) => route.id === "verify");
  if (!verifyRoute) return;
  const verdictPrompt = `User asked: ${prompt}\nAssistant answered: ${answer}\nJudge only whether this answer is confident and correct. Reply with exactly one word: PASS or FAIL.`;
  let verdict = "FAIL";
  try {
    const { stdout } = await execFileAsync("/usr/bin/node", [
      OPENCLAW_BIN, "agent",
      "--agent", verifyRoute.agent,
      "--model", verifyRoute.model,
      "--thinking", "low",
      "--message", verdictPrompt,
      "--json"
    ], { timeout: 60000 });
    const parsed = JSON.parse(stdout);
    const text = parsed?.result?.payloads?.[0]?.text ?? parsed?.payloads?.[0]?.text ?? "";
    verdict = text.trim().toUpperCase();
  } catch (error) {
    log?.warn?.(`agent-model-router: evaluator double-check failed: ${String(error)}`);
    return;
  }
  if (verdict.startsWith("PASS")) return;
  appendToEscalationQueue({
    queuedAt: new Date().toISOString(),
    message: prompt,
    mainAnswer: answer,
    evaluatorVerdict: verdict,
    route: { routeId: "default" }
  });
}

export default definePluginEntry({
  id: "agent-model-router",
  name: "Agent Model Router",
  description: "Overrides main's model per-message using config/agent-routing.json's main-only routes, and queues low-confidence replies for off-hours escalation review.",
  register(api) {
    api.on("before_model_resolve", async (event, ctx) => {
      if (ctx?.agentId !== "main") return {};
      const routing = loadRoutingConfig();
      const modelOverride = selectModelOverride(matchRoute(routing, event?.prompt));
      return modelOverride ? { modelOverride } : {};
    }, { priority: 100 });

    api.on("agent_end", async (event, ctx) => {
      if (ctx?.agentId !== "main" || event?.success !== true) return;
      const routing = loadRoutingConfig();
      if (!routing) return;
      const prompt = lastMessageText(event.messages, "user");
      if (!prompt || matchRoute(routing, prompt)) return; // matched route = not low-confidence
      const answer = lastMessageText(event.messages, "assistant");
      if (!answer) return;
      await maybeQueueEscalation({ routing, prompt, answer, log: api.logger }).catch(() => {});
    }, { priority: 100 });
  }
});
