import { definePluginEntry } from "openclaw/plugin-sdk/plugin-entry";
import { readFileSync, writeFileSync, mkdtempSync } from "node:fs";
import { join } from "node:path";
import { tmpdir } from "node:os";
import { spawn } from "node:child_process";

const WORKSPACE_ROOT = process.env.OPENCLAW_WORKSPACE_ROOT || "/opt/openclaw-workspace";
const ROUTING_CONFIG_PATH = process.env.OPENCLAW_AGENT_ROUTING_CONFIG || join(WORKSPACE_ROOT, "config/agent-routing.json");
const OPENCLAW_BIN = process.env.OPENCLAW_BIN || "/opt/openclaw-runtime/openclaw/dist/index.js";
// The production Gateway service mounts WORKSPACE_ROOT read-only
// (ProtectSystem=strict + ReadOnlyPaths); the queue must live somewhere the
// Gateway process can actually write, so it defaults under OPENCLAW_STATE_DIR
// (already read-write for the service) and only falls back to the workspace
// tree for candidate/dev setups where that's writable too.
const ESCALATION_STATE_DIR = process.env.OPENCLAW_ESCALATION_STATE_DIR
  || (process.env.OPENCLAW_STATE_DIR ? join(process.env.OPENCLAW_STATE_DIR, "escalation") : join(WORKSPACE_ROOT, "verification/escalation/runs"));
const ESCALATION_QUEUE_PATH = join(ESCALATION_STATE_DIR, "queue.jsonl");
const EVALUATE_SIDECAR_PATH = join(WORKSPACE_ROOT, "plugins/agent-model-router/evaluate-and-queue.mjs");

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

// The agent_end hook itself has a hard ~30s timeout enforced by the plugin
// runtime, but a real evaluator double-check routinely takes longer than
// that. Spawn the check as a fully detached, unawaited process instead of
// doing it inline, so the hook returns immediately and the evaluator call
// is free to take as long as it needs.
function spawnEscalationCheck({ routing, prompt, answer }) {
  const verifyRoute = routing.routes.find((route) => route.id === "verify");
  if (!verifyRoute) return;
  const inputDir = mkdtempSync(join(tmpdir(), "openclaw-escalation-"));
  const inputPath = join(inputDir, "input.json");
  writeFileSync(inputPath, JSON.stringify({
    prompt,
    answer,
    verifyAgent: verifyRoute.agent,
    verifyModel: verifyRoute.model,
    openclawBin: OPENCLAW_BIN,
    queuePath: ESCALATION_QUEUE_PATH
  }));
  const child = spawn("/usr/bin/node", [EVALUATE_SIDECAR_PATH, inputPath], {
    detached: true,
    stdio: "ignore"
  });
  child.unref();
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

    // Mirrors verification/run-routed-agent.sh's escalation check, but
    // driven by a real completed message instead of a manual CLI
    // invocation: on a low-confidence default-route reply from main, queue
    // it for a detached evaluator double-check (see spawnEscalationCheck).
    // Never calls the heavy escalation model directly — see
    // agent-routing.json's escalation.usageNote.
    api.on("agent_end", (event, ctx) => {
      if (ctx?.agentId !== "main" || event?.success !== true) return;
      const routing = loadRoutingConfig();
      if (!routing) return;
      const prompt = lastMessageText(event.messages, "user");
      if (!prompt || matchRoute(routing, prompt)) return; // matched route = not low-confidence
      const answer = lastMessageText(event.messages, "assistant");
      if (!answer) return;
      try {
        spawnEscalationCheck({ routing, prompt, answer });
      } catch {
        // Best-effort: a failed spawn should never affect the user-facing reply.
      }
    }, { priority: 100 });
  }
});
