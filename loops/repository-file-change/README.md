# Repository file-change adapter

This is the first non-demo 업무 adapter for controlled Git workspace changes.
It accepts one patch file and one repository under the approved workspace.

Pipeline: `preflight → approval contract → apply to index → verify → commit approval`.

The adapter never commits, pushes, opens a PR, deploys, deletes, restarts, or
changes credentials. Those effects require separate contracts.
