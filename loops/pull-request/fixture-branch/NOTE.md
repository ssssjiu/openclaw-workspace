# pull-request adapter test fixture

This branch exists only so `loops/pull-request/pull-request.lobster` has a
stable, reusable head branch to open a real GitHub PR against during live
adapter tests.

The adapter's `rollback` step closes the PR without merging after each test
run, so this branch is never absorbed into `master` and stays available for
the next test cycle. Do not merge this branch.
