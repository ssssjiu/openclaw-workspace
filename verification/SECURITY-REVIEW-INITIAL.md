# Initial Security Review — 2026-07-23

## Scope

Reviewed the current Discord routing, agent/workspace separation, repository-file-change
adapter, approval identity contract, evidence contract, and promotion checks.

## Findings

### Resolved — high priority

1. `repository-file-change/apply.sh` could leave a staged mutation behind if the
   post-apply changed-file allowlist check failed. It now attempts an automatic
   reverse apply before returning `BLOCKED_SCOPE`.
2. `repository-file-change/preflight.sh` only rejected pre-existing staged changes.
   It now requires a clean repository status, preventing unstaged or untracked
   state from being mixed with an approved patch.
3. `repository-file-change/rollback.sh` now verifies that the repository is clean
   and that the preflight diff baseline was restored.

## Verified after hardening

- Bash syntax validation: PASS.
- Positive fixture: `PREFLIGHT_PASS → APPLY_PASS → VERIFY_PASS → ROLLBACK_PASS`.
- Fixture repository status after rollback: clean.
- Implementation manifest binding: PASS for new fixture preflight/apply.
- Stale pre-hardening promotion evidence: correctly `BLOCKED`.
- L3 implementation manifest binding: implemented; historical L3 evidence is now
  correctly blocked until regenerated with the current adapter manifest.
- Observability shell validator now independently enforces non-empty approval
  identity and a valid implementation manifest hash; JSON schema presence alone
  is not trusted.
- No commit, push, PR, deployment, deletion, restart, or credential change performed.

## Confirmed boundary design

- Personal Discord guild routes to `main` and the personal workspace.
- Public Discord guild routes to `social` and `/home/ssssjiu/.openclaw/workspace-social`.
- Public channel requires mention and denies automation, browser, messaging,
  gateway, node, session, and sub-agent tools.
- Discord DMs are disabled.

## Remaining attack-test targets

- Promotion checks did not bind the adapter implementation hash to the evidence
  packet. This is now hardened for both `repository-file-change` and `l3-demo`;
  stale pre-hardening evidence is correctly rejected.
- Symlink and canonical-path bypasses.
- Patch path parsing and rename/delete headers.
- Approval replay and stale packet reuse.
- Duplicate TaskFlow execution and crash recovery.
- Public Discord prompt injection and data-boundary leakage.
- Evidence and observability tampering.
- Native plugin supply-chain and Gateway privilege exposure.
