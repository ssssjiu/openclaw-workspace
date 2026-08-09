import { definePluginEntry } from "openclaw/plugin-sdk/plugin-entry";
import { readFileSync } from "node:fs";
import { join } from "node:path";

const WORKSPACE_ROOT = process.env.OPENCLAW_WORKSPACE_ROOT || "/opt/openclaw-workspace";
const ROUTING_CONFIG_PATH = process.env.OPENCLAW_AGENT_ROUTING_CONFIG || join(WORKSPACE_ROOT, "config/agent-routing.json");

function loadRoutingConfig() {
  try {
    const parsed = JSON.parse(readFileSync(ROUTING_CONFIG_PATH, "utf8"));
    if (parsed?.schemaVersion === 2 && Array.isArray(parsed.routes)) return parsed;
  } catch {
    // Missing/invalid config: router stays inert, default model resolution applies.
  }
  return null;
}

// Only routes that keep agent:"main" can be applied here — before_model_resolve
// can override which model an already-selected agent uses, but it cannot
// redirect the message to a different agent (that would need its own tools
// and skills, e.g. research's web_search/web_fetch, which main doesn't have).
// Routes targeting another agent (research/orchestrator/evaluator) are
// intentionally left unmatched so default main behavior stands.
function selectModelOverride(routing, prompt) {
  if (!routing || typeof prompt !== "string" || prompt.length === 0) return null;
  for (const route of routing.routes) {
    const prefixes = Array.isArray(route.prefixes) ? route.prefixes : [];
    if (prefixes.some((prefix) => typeof prefix === "string" && prompt.startsWith(prefix))) {
      return route.agent === "main" ? route.model : null;
    }
  }
  const lowerPrompt = prompt.toLowerCase();
  for (const route of routing.routes) {
    const whenAny = Array.isArray(route.whenAny) ? route.whenAny : [];
    if (whenAny.some((needle) => typeof needle === "string" && lowerPrompt.includes(needle.toLowerCase()))) {
      return route.agent === "main" ? route.model : null;
    }
  }
  return null;
}

export default definePluginEntry({
  id: "agent-model-router",
  name: "Agent Model Router",
  description: "Overrides main's model per-message using config/agent-routing.json's main-only routes.",
  register(api) {
    api.on("before_model_resolve", async (event, ctx) => {
      if (ctx?.agentId !== "main") return {};
      const routing = loadRoutingConfig();
      const modelOverride = selectModelOverride(routing, event?.prompt);
      return modelOverride ? { modelOverride } : {};
    }, { priority: 100 });
  }
});
