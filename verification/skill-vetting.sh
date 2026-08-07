#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 2 || "$1" != inspect ]]; then printf '%s\n' 'usage: skill-vetting.sh inspect <skill-dir>' >&2; exit 2; fi
skill_dir="$(realpath "$2" 2>/dev/null || true)"
[[ -n "$skill_dir" && -d "$skill_dir" ]] || { printf '%s\n' 'SKILL_VETTING_BLOCKED: directory missing' >&2; exit 2; }
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/runtime-paths.sh"
case "$skill_dir" in "$OPENCLAW_WORKSPACE_ROOT"/skills/*|/opt/openclaw-workspace/skills/*) ;; *) printf '%s\n' 'SKILL_VETTING_BLOCKED: skill outside approved roots' >&2; exit 2 ;; esac
[[ -f "$skill_dir/SKILL.md" ]] || { printf '%s\n' 'SKILL_VETTING_BLOCKED: SKILL.md missing' >&2; exit 2; }
[[ ! -L "$skill_dir" ]] || { printf '%s\n' 'SKILL_VETTING_BLOCKED: symlinked skill' >&2; exit 2; }
if find "$skill_dir" -xdev -type f -perm /111 -print -quit | rg -q .; then printf '%s\n' 'SKILL_VETTING_REVIEW: executable skill file present' >&2; exit 2; fi
guard_result="$(bash "$(dirname "${BASH_SOURCE[0]}")/guard-untrusted-content.sh" scan "$skill_dir/SKILL.md" 2>/dev/null || true)"
[[ "$guard_result" == PROMPT_INJECTION_CLEAR ]] || { printf '%s\n' 'SKILL_VETTING_BLOCKED: instruction-injection signals found' >&2; exit 2; }
printf '%s\n' 'SKILL_VETTING_PASS'
