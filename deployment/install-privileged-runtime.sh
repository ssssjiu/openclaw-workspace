#!/usr/bin/env bash
set -euo pipefail

usage() { printf 'usage: %s --preflight | --apply <workspace> <runtime-source> | --refresh <workspace> <runtime-source>\n' "$0" >&2; exit 2; }
mode="${1:-}"
[[ "$mode" == --preflight || "$mode" == --apply || "$mode" == --refresh ]] || usage
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

require_identity() {
  local user="$1"
  id "$user" >/dev/null 2>&1 || { printf 'INSTALL_BLOCKED: missing user %s\n' "$user" >&2; exit 2; }
  [[ "$(getent passwd "$user" | cut -d: -f7)" == /usr/sbin/nologin ]] || { printf 'INSTALL_BLOCKED: %s must be nologin\n' "$user" >&2; exit 2; }
}

require_identity openclaw-gateway
require_identity openclaw-broker

if [[ "$mode" == --preflight ]]; then
  [[ -f "$root/deployment/render-systemd-units.sh" ]] || exit 2
  [[ -f "$root/deployment/systemd/openclaw-broker.service.example" ]] || exit 2
  [[ -f "$root/deployment/systemd/openclaw-gateway.service.example" ]] || exit 2
  [[ -f "$root/deployment/systemd/openclaw-escalation-batch.service.example" ]] || exit 2
  [[ -f "$root/deployment/systemd/openclaw-escalation-batch.timer.example" ]] || exit 2
  printf '%s\n' 'PRIVILEGED_INSTALL_PREFLIGHT_PASS'
  exit 0
fi

[[ "$(id -u)" == 0 ]] || { printf '%s\n' 'INSTALL_BLOCKED: root is required for privileged runtime installation' >&2; exit 2; }

[[ $# -eq 3 ]] || usage
workspace_source="$(realpath "$2")"
runtime_source="$(realpath "$3")"
[[ -d "$workspace_source" && -d "$runtime_source" ]] || { printf '%s\n' 'INSTALL_BLOCKED: source directory missing' >&2; exit 2; }
workspace_install_root="${OPENCLAW_WORKSPACE_INSTALL_ROOT:-/opt/openclaw-workspace}"
runtime_install_root="${OPENCLAW_RUNTIME_INSTALL_ROOT:-/opt/openclaw-runtime}"
config_root="${OPENCLAW_CONFIG_ROOT:-/etc/openclaw}"
gateway_state_root="${OPENCLAW_GATEWAY_STATE_ROOT:-/var/lib/openclaw-gateway}"
broker_state_root="${OPENCLAW_BROKER_STATE_ROOT:-/var/lib/openclaw-broker}"
broker_socket="${OPENCLAW_BROKER_SOCKET:-/run/openclaw-broker/broker.sock}"
broker_run_root="${OPENCLAW_BROKER_RUN_ROOT:-${broker_socket%/*}}"
for path_value in "$workspace_install_root" "$runtime_install_root" "$config_root" "$gateway_state_root" "$broker_state_root" "$broker_socket" "$broker_run_root"; do
  [[ "$path_value" == /* && "$path_value" != / && "$path_value" != *$'\n'* ]] || { printf '%s\n' 'INSTALL_BLOCKED: install paths must be absolute, non-root paths' >&2; exit 2; }
done
if [[ -e "$runtime_source/lobster-plugin" ]]; then
  [[ -f "$runtime_source/lobster-plugin/index.js" && -f "$runtime_source/lobster-plugin/openclaw.plugin.json" ]] || {
    printf '%s\n' 'INSTALL_BLOCKED: standalone Lobster package is incomplete' >&2
    exit 2
  }
fi
[[ "$workspace_source" != "$workspace_install_root" ]] || { printf '%s\n' 'INSTALL_BLOCKED: source and destination must differ' >&2; exit 2; }
if [[ "$mode" == --apply ]]; then
  [[ ! -e "$workspace_install_root" ]] || { printf '%s\n' 'INSTALL_BLOCKED: destination already exists; use --refresh after review' >&2; exit 2; }
else
  [[ -f "$workspace_install_root/PUBLIC_PACKAGE_MANIFEST.json" ]] || { printf '%s\n' 'INSTALL_BLOCKED: existing destination is not a managed public package' >&2; exit 2; }
fi
[[ -f "$workspace_source/PUBLIC_PACKAGE_MANIFEST.json" ]] || { printf '%s\n' 'INSTALL_BLOCKED: workspace source is not a sanitized public package' >&2; exit 2; }
[[ ! -e "$workspace_source/.git" && ! -e "$workspace_source/config/runtime.json" ]] || { printf '%s\n' 'INSTALL_BLOCKED: private repository state/config in workspace source' >&2; exit 2; }
if find "$workspace_source" -type f \( -name '*.env' -o -name '*.pem' -o -name '*credential*.json' -o -name '*secret*.json' \) -print -quit | grep -q .; then
  printf '%s\n' 'INSTALL_BLOCKED: credential-like file in workspace source' >&2
  exit 2
fi
bash "$root/verification/public-secret-scan.sh" "$workspace_source" >/dev/null || exit $?

# Accept either a bundle containing an `openclaw/` directory or an OpenClaw
# package root itself. Normalize both into the immutable
# /opt/openclaw-runtime/openclaw layout expected by the system unit.
runtime_payload="$runtime_source"
if [[ -f "$runtime_source/openclaw/package.json" && -f "$runtime_source/openclaw/dist/index.js" ]]; then
  runtime_payload="$runtime_source/openclaw"
elif [[ -f "$runtime_source/package.json" && -f "$runtime_source/dist/index.js" ]]; then
  runtime_payload="$runtime_source"
else
  printf '%s\n' 'INSTALL_BLOCKED: runtime source must contain package.json and dist/index.js' >&2
  exit 2
fi
bash "$root/verification/check-runtime-integrity.sh" "$runtime_payload" >/dev/null || {
  printf '%s\n' 'INSTALL_BLOCKED: runtime integrity check failed' >&2
  exit 2
}

install -d -o root -g root -m 755 "$config_root"
install -d -o openclaw-broker -g openclaw-gateway -m 750 "$broker_state_root" "$broker_state_root/capabilities" "$broker_state_root/capabilities/consumed"
install -d -o openclaw-gateway -g openclaw-gateway -m 750 "$gateway_state_root/approval-evidence"

# Refresh must replace the complete immutable trees. Copying over an existing
# tree leaves hashed JS chunks from older builds behind and can create a
# runtime that starts successfully but crosses incompatible approval modules.
stage_root="$(mktemp -d "${runtime_install_root%/*}/.openclaw-refresh.XXXXXX")"
cleanup_stage() { rm -rf -- "$stage_root"; }
trap cleanup_stage EXIT
install -d -o root -g root -m 755 "$stage_root/workspace" "$stage_root/runtime/openclaw"
cp -a -- "$workspace_source/." "$stage_root/workspace/"
cp -a -- "$runtime_payload/." "$stage_root/runtime/openclaw/"
chown -R root:root "$stage_root/workspace" "$stage_root/runtime"
chmod 755 "$stage_root/runtime"

# Discord's native approval client may identify the verified owner as
# "Discord approval (default)" instead of including the Discord user ID.
# Normalize only that fixed native label from protected runtime config before
# Lobster binds the approval to the mutation capability.
lobster_entry="$stage_root/runtime/openclaw/dist/extensions/lobster/index.js"
if [[ -f "$lobster_entry" ]]; then
  node - "$lobster_entry" <<'NODE'
const fs = require("node:fs");
const path = require("node:path");
const entry = path.resolve(process.argv[2]);
let source = fs.readFileSync(entry, "utf8");
const safeStart = source.indexOf("const SAFE_OPERATIONS");
const safeEnd = source.indexOf("]);", safeStart);
if (safeStart < 0 || safeEnd < 0) throw new Error("LOBSTER_PATCH_BLOCKED: SAFE_OPERATIONS marker missing");
source = source.slice(0, safeStart) + "const SAFE_OPERATIONS = /* @__PURE__ */ new Set([\"git-commit\",\"git-push\",\"pull-request\",\"repository-file-change\",\"taskflow-resume\",\"workflow-run\"]);" + source.slice(safeEnd + 3);
const marker = 'function normalizeApprovalIdentity(value) {';
const insertion = `function configuredApprovalIdentity() {
\tconst candidates = [process.env.OPENCLAW_APPROVER_ID, process.env.OPENCLAW_RUNTIME_CONFIG || "/etc/openclaw/runtime.json", "/etc/openclaw/openclaw.json"];
\tfor (const candidate of candidates) {
\t\tif (!candidate) continue;
\t\tif (/^discord:\\d+$/.test(candidate)) return candidate;
\t\ttry {
\t\t\tconst config = JSON.parse(fs.readFileSync(candidate, "utf8"));
\t\t\tconst configured = candidate.endsWith("openclaw.json") ? config.channels?.discord?.execApprovals?.approvers?.[0] : config.approver;
\t\t\tconst approver = String(configured ?? "").trim();
\t\t\tif (/^discord:\\d+$/.test(approver)) return approver;
\t\t\tif (/^\\d+$/.test(approver)) return "discord:" + approver;
\t\t} catch {}
\t}
\treturn "";
}
function normalizeApprovalIdentity(value) {`;
if (!source.includes(marker)) throw new Error("LOBSTER_PATCH_BLOCKED: identity marker missing");
const identityFunction = /function configuredApprovalIdentity\(\) \{[\s\S]*?\n\}\nfunction normalizeApprovalIdentity\(value\) \{/;
if (identityFunction.test(source)) {
  source = source.replace(identityFunction, insertion);
} else {
  source = source.replace(marker, insertion);
}
const identityStart = source.indexOf("\tconst identity = raw.match");
const identityEnd = source.indexOf("\n", identityStart);
const replacement = "	const identity = raw.match(/^Chat approval [(](discord:[0-9]+)[)]$/i)?.[1] ?? (/^Discord approval [(]default[)]$/i.test(raw) ? configuredApprovalIdentity() : raw);";
if (identityStart < 0 || identityEnd < 0) throw new Error("LOBSTER_PATCH_BLOCKED: identity assignment marker missing");
source = source.slice(0, identityStart) + replacement + source.slice(identityEnd);
const bindingLine = "\t\tif (capabilityRequest.approver !== identity) throw new Error(\"BLOCKED_PLUGIN_APPROVAL: approver binding mismatch\");";
const bindingReplacement = "\t\tconst expectedApprover = normalizeApprovalIdentity(capabilityRequest.approver);\n\t\tif (expectedApprover !== identity) throw new Error(\"BLOCKED_PLUGIN_APPROVAL: approver binding mismatch\");";
if (source.includes(bindingLine)) source = source.replace(bindingLine, bindingReplacement);
fs.writeFileSync(entry, source);
NODE
fi


# Discord native approval routing suppresses its fallback delivery when the
# native surface is enabled. Lobster plugin approvals still require the
# explicit target delivery path because that path records the Discord message
# ID used by the live-approval evidence contract. Keep native suppression for
# exec approvals and other channels unchanged.
node - "$stage_root/runtime/openclaw/dist" <<'NODE'
const fs = require("node:fs");
const path = require("node:path");
const dist = path.resolve(process.argv[2]);
const files = fs.readdirSync(dist).filter((name) => /^approval-delivery-helpers-.*\.js$/.test(name));
if (files.length === 0) throw new Error("APPROVAL_DELIVERY_PATCH_BLOCKED: helper bundle missing");
let patched = 0;
for (const name of files) {
  const entry = path.join(dist, name);
  let source = fs.readFileSync(entry, "utf8");
  const indent = String.fromCharCode(9).repeat(2);
  const marker = indent + "if ((normalizeMessageChannel(input.target.channel) ?? input.target.channel) !== params.channel) return false;";
  const replacement = indent + 'if (params.approvalKind === "plugin" && params.channel === "discord") return false;\n' + marker;
  if (source.includes(replacement)) {
    patched += 1;
    continue;
  }
  if (!source.includes(marker)) continue;
  source = source.replace(marker, replacement);
  fs.writeFileSync(entry, source);
  patched += 1;
}
if (patched === 0) throw new Error("APPROVAL_DELIVERY_PATCH_BLOCKED: suppression marker missing");
NODE


# The native Discord approval layer suppresses fallback forwarding before the
# channel adapter is reached. Lobster plugin approvals must retain the explicit
# Discord target so the delivery evidence file receives a message ID.
node - "$stage_root/runtime/openclaw/dist" <<'NODE'
const fs = require("node:fs");
const path = require("node:path");
const dist = path.resolve(process.argv[2]);
const files = fs.readdirSync(dist).filter((name) => /^server-aux-handlers-.*\.js$/.test(name));
if (files.length === 0) throw new Error("APPROVAL_ROUTE_PATCH_BLOCKED: handler bundle missing");
let patched = 0;
for (const name of files) {
  const entry = path.join(dist, name);
  let source = fs.readFileSync(entry, "utf8");
  const indent = String.fromCharCode(9);
  const marker = indent + "if (!channel) return false;";
  const replacement = marker + "\n" + indent + 'if (params.approvalKind === "plugin" && channel === "discord") return false;';
  if (source.includes(replacement)) { patched += 1; continue; }
  if (!source.includes(marker)) continue;
  source = source.replace(marker, replacement);
  fs.writeFileSync(entry, source);
  patched += 1;
}
if (patched === 0) throw new Error("APPROVAL_ROUTE_PATCH_BLOCKED: skip marker missing");
NODE

if [[ -e "$workspace_install_root" ]]; then
  mv -- "$workspace_install_root" "$workspace_install_root.previous.$(date +%s)"
fi
if [[ -e "$runtime_install_root" ]]; then
  mv -- "$runtime_install_root" "$runtime_install_root.previous.$(date +%s)"
fi
mv -- "$stage_root/workspace" "$workspace_install_root"
mv -- "$stage_root/runtime" "$runtime_install_root"
# Agent workspaces are derived from the rendered deployment root.  Create the
# directories explicitly because sanitized packages do not need to carry empty
# directories, and the service runs with the deployment tree read-only.
for agent_id in social evaluator research approval-runner; do
  install -d -o root -g root -m 755 "$workspace_install_root/agents/$agent_id"
done


# The runtime loader rejects user-owned plugin trees as an unsafe supply-chain
# source. Public package and runtime files are immutable service inputs and
# must be root-owned after installation.
chown -R root:root "$workspace_install_root" "$runtime_install_root"
# `runtime_source` is commonly a mktemp directory (0700).  Do not let that
# staging-directory mode become the service's working-directory mode when
# cp -a copies `.` into the destination.
chown root:root "$runtime_install_root"
chmod 755 "$runtime_install_root"
unit_tmp="$(mktemp -d /tmp/openclaw-public-units.XXXXXX)"
bash "$root/deployment/render-systemd-units.sh" \
  "$root/deployment/systemd" "$unit_tmp" \
  "$workspace_install_root" "$runtime_install_root" "$config_root" \
  "$gateway_state_root" "$broker_state_root" "$broker_socket" "$broker_run_root"
install -o root -g root -m 644 "$unit_tmp/openclaw-broker.service" /etc/systemd/system/openclaw-broker.service
install -o root -g root -m 644 "$unit_tmp/openclaw-gateway.service" /etc/systemd/system/openclaw-gateway.service
install -o root -g root -m 644 "$unit_tmp/openclaw-escalation-batch.service" /etc/systemd/system/openclaw-escalation-batch.service
install -o root -g root -m 644 "$unit_tmp/openclaw-escalation-batch.timer" /etc/systemd/system/openclaw-escalation-batch.timer
install -d -o openclaw-gateway -g openclaw-gateway -m 700 "$gateway_state_root/escalation"
rm -rf -- "$unit_tmp"
if [[ "$mode" == --refresh ]]; then
  printf '%s\n' 'PRIVILEGED_REFRESH_PASS: files and units refreshed but not enabled, started, or restarted'
else
  printf '%s\n' 'PRIVILEGED_INSTALL_PASS: units installed but not enabled, started, or restarted'
fi
