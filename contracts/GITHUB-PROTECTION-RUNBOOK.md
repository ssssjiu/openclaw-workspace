# GitHub protection and post-merge operations

## Required repository settings

The `master` branch should require pull requests and these checks before merge:

- `safety-regression`
- `build-and-smoke`

Direct pushes, force pushes, and branch deletion should be disabled. The
repository owner should be required to review changes to `.github/`,
`contracts/`, `loops/`, and `verification/`.

## Current limitation

GitHub currently rejects branch-protection and ruleset API changes for this
private repository plan. The setting must therefore be enabled manually after
upgrading the repository plan or making the repository eligible for protection.
Until then, the repository workflows remain the enforceable CI gate and merges
must continue to use an approved pull request.

## Post-merge checks

After merging a PR, verify the merge commit and rerun:

```bash
bash verification/run-structural-regression.sh
bash verification/hallucination-negative-regression.sh
bash verification/run-security-static-regression.sh
bash verification/run-continuous-regression.sh
```

No deployment, deletion, restart, credential change, or external delivery is
part of this runbook.
