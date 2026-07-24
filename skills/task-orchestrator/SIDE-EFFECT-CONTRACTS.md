# Side-effect contract policy

External side effects are never covered by a generic L3 approval. Each effect
has its own exact scope, approval packet, rollback plan, and independent
verifier in `contracts/side-effect-contracts.json`.

Default behavior is DENY. A workflow may select one contract only after its
packet names the exact resource and the verifier and rollback artifacts exist.
Combining `git_push`, `pull_request`, `deployment`, or `message_send` in one
approval is forbidden.
