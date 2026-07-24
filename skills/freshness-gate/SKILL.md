---
name: freshness-gate
description: Detect time-sensitive or current-state questions and require fresh, attributable evidence before making factual claims.
---

# Freshness Gate

Use this gate for questions containing terms such as `현재`, `오늘`, `지금`,
`올해`, a year or season, `최신`, `이번 패치`, `1티어`, price, schedule,
law, version, or other facts likely to change.

## Procedure

1. Classify the request as `TIME_SENSITIVE` or `STABLE`.
2. For `TIME_SENSITIVE`, obtain current evidence using the approved research
   path. Prefer first-party sources and record URL, retrieval time, and the
   source's effective date or patch/version.
3. Cross-check important claims with a second suitable source when practical.
4. Separate sourced facts from inference. Never fill missing current data with
   remembered or guessed facts.
5. If fresh evidence is unavailable, say so explicitly and provide only a
   clearly labelled general explanation. Do not present stale examples as the
   current answer.
6. Before delivery, verify that every current-state claim has matching
   evidence. If not, return `NEEDS_WORK` or `BLOCKED_EVALUATION`.
7. Run `validate-evidence.sh` against the evidence packet. A time-sensitive
   packet without a source URL, retrieval time, effective date/version, and
   claim mapping is not deliverable.

## Required evidence packet

```json
{
  "classification": "TIME_SENSITIVE | STABLE",
  "asOf": "ISO-8601 retrieval time",
  "effectiveDateOrVersion": "source date, patch, or version",
  "sources": [{"url": "https://...", "claimIds": ["claim-1"]}],
  "claims": [{"id": "claim-1", "text": "...", "evidence": "..."}],
  "uncertainties": []
}
```

The evidence packet is an input contract, not a suggestion. A missing or
malformed packet must fail closed before the answer is delivered.

## Failure examples

- Do not answer a 2026 season question with a 2024 tier list.
- Do not say that current data is unavailable and then provide guessed current
  rankings.
- Do not treat a model's prior knowledge or an unsourced Discord message as
  fresh evidence.
