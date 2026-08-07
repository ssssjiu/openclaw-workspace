# Release candidate procedure

Run the release builder outside the repository:

```text
distribution/build-release-candidate.sh /tmp/openclaw-safety-gate-rc.tar.gz
```

The builder creates a sanitized core package, runs the public secret scan, and
writes a SHA-256 sidecar. It never publishes, installs, restarts, or changes a
Gateway. Publication requires a separately reviewed tag and release approval.
