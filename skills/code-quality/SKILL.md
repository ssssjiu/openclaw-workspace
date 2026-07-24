---
name: code-quality
description: Search and understand local codebases with ripgrep and installed TypeScript/Python language servers, run browser checks with Playwright, and install or execute Git validation hooks. Use for symbol or reference lookup, codebase navigation, UI/end-to-end testing, pre-commit/pre-push checks, or evidence-based verification after code changes.
---

# Code Quality

## Inspect before changing

1. Identify the repository root and read its `AGENTS.md`, manifest, and existing test configuration.
2. Run `scripts/code-search.sh ROOT QUERY` for bounded, ignored-file-aware search. Use `--files` to inventory source files.
3. Prefer project-local language-server versions when present. Otherwise use `typescript-language-server` for JavaScript/TypeScript and `pyright-langserver` for Python.
4. Do not claim semantic/LSP coverage for languages without an installed server.

## Verify changes

1. Run `scripts/validate-project.sh ROOT fast` after ordinary edits.
2. Run `scripts/validate-project.sh ROOT full` before handoff when UI or integration behavior changed. The script only invokes recognized project scripts and existing test configurations.
3. Use project-local Playwright configuration when present. For a one-page browser smoke check, run `scripts/playwright-smoke.sh URL`.
4. Report every command, exit status, skipped lane, and remaining limitation.

## Install validation hooks

Run `scripts/install-git-hooks.sh ROOT` only when the owner asks for automatic repository validation. It preserves an existing hook by refusing to overwrite it. The generated pre-commit hook runs the fast lane; pre-push runs the full lane. Use `--force` only after inspecting and intentionally replacing existing managed hooks.

Never bypass a failing hook with `--no-verify` unless the owner explicitly authorizes it. Keep generated screenshots and test artifacts inside the target repository or a temporary job directory.
