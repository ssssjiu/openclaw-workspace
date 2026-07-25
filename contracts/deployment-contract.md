# Deployment contract

The repository has a staging container build and health-check path.
Production remains fail-closed until a provider-specific target is configured.

Required production inputs:

- immutable image reference
- provider and target environment
- deployment command or API
- health-check URL and expected response
- rollback command/version
- approval identity and evidence binding

The production workflow must stop with `BLOCKED_TARGET` until these inputs exist.
