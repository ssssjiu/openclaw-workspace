# Privileged runtime installation

The unit is an installation template, not an instruction to restart the current
Gateway. A host administrator must first copy the workspace to the immutable
`/opt/openclaw-workspace` path, add `openclaw-broker` to the
`openclaw-gateway` group, and inspect the service before enabling it.

The existing per-user `openclaw-gateway.service` must remain running until the
replacement has passed a private Discord approval smoke test. Never copy Discord
tokens into this repository or into the broker service.

The broker issues capability files as `0660` with the `openclaw-gateway` group;
the Gateway/mutation child consumes them, while the broker remains the only
issuer. The capability directory must therefore be owned by
`openclaw-broker:openclaw-gateway` and mode `0750`.
