# OpenClaw safety gate distribution

This package is the public, sanitized distribution surface. It is not the
private development workspace and it never receives Discord tokens, Gateway
secrets, personal paths, or approval identities.

This package contains the generic approval-boundary core. It does not contain
personal workspace paths, Discord identities, credentials, live approval
workflows, or verification-only fixtures. Copy `config/runtime.example.json` to
a local runtime
configuration and replace every placeholder before activation.

The package is fail-closed until a separately managed Gateway issues a one-time
capability through the broker boundary. It does not install, restart, push, or
deploy anything by itself.

## Public installation

The package is portable, but it cannot contain a Discord bot token, Gateway
secret, or a user's Discord ID. A recipient needs a complete official OpenClaw
runtime bundle, an OpenClaw source config produced by their own onboarding, and
their own Discord approver ID.

From the generated package directory, an administrator can install the files
without starting services:

```bash
sudo bash deployment/install-public-package.sh \
  /path/to/openclaw-runtime \
  /path/to/the-user-openclaw.json \
  discord:<THEIR_DISCORD_USER_ID> \
  /path/to/their-gateway-secrets.json
```

The installer asks once for the Discord bot token with hidden input, writes it
to `/etc/openclaw/discord.env` with mode `600`, and installs the supplied
Gateway secret JSON with mode `600`. For non-interactive automation, set
`DISCORD_BOT_TOKEN` only in the protected execution environment; do not put it
in the command line or GitHub repository. Services are deliberately not
enabled or started by the installer.
For a controlled first install or refresh of an existing managed public package, use the activation wrapper. It detects `apply` versus `refresh`, reloads systemd, enables/starts both units, and requires a new Gateway PID on refresh:

```bash
sudo bash deployment/activate-public-package.sh \
  /path/to/openclaw-runtime \
  /path/to/the-user-openclaw.json \
  discord:<THEIR_DISCORD_USER_ID> \
  /path/to/their-gateway-secrets.json
```

The wrapper still requires the administrator to review the target paths and supplied config before execution.

The installer rejects a non-generated package, private repository metadata,
credential-like files, incomplete runtimes, and unsafe ownership/layouts. This
keeps the GitHub artifact reusable without publishing your identity or secrets.

### Required values

- `runtime-source`: a complete official OpenClaw runtime directory containing
  `dist/` and its installed dependencies.
- `source-config`: the recipient's own OpenClaw JSON config from onboarding.
- `approver-id`: the recipient's Discord user ID in the form
  `discord:<digits>`.
- `gateway-secrets.json`: a local JSON secret reference file for Gateway auth.
- `DISCORD_BOT_TOKEN`: entered interactively or supplied only through a
  protected environment for automation.

The default deployment roots are `/opt/openclaw-workspace`, `/opt/openclaw-runtime`, `/etc/openclaw`, `/var/lib/openclaw-gateway`, `/var/lib/openclaw-broker`, and `/run/openclaw-broker`. To install into another host layout, set these variables before running the installer: `OPENCLAW_WORKSPACE_INSTALL_ROOT`, `OPENCLAW_RUNTIME_INSTALL_ROOT`, `OPENCLAW_CONFIG_ROOT`, `OPENCLAW_GATEWAY_STATE_ROOT`, `OPENCLAW_BROKER_STATE_ROOT`, `OPENCLAW_BROKER_SOCKET`, and optionally `OPENCLAW_BROKER_RUN_ROOT`. All values must be absolute non-root paths. The installer renders both runtime.json and systemd units from the supplied paths; no personal home path or private repository path is copied into the deployment.


## QA artifact

Live approval workflows and their verification scripts are built separately with
`distribution/build-qa-package.sh`. The QA artifact is not the operating package
and must not be installed as a runtime bundle. It is intended for disposable
clean-install and approval E2E runs only. Build it outside the installed
workspace, make the temporary parent readable by `openclaw-gateway`, and pass
its path as `OPENCLAW_QA_ROOT` when invoking the QA workflow; the default staging path is `/opt/openclaw-qa-live`. The installed
operational workspace intentionally does not contain the temporary live-approval workflow. After staging the QA bundle at `/opt/openclaw-qa-live`, run `sudo bash /opt/openclaw-qa-live/verification/qa-runner.sh discord:<APPROVER_ID> user:<APPROVER_ID>`; this wrapper owns the token handoff and agent invocation.
