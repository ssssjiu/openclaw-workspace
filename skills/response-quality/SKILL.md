---
name: response-quality
description: Validate instruction coverage, factual grounding, and requested output structure before delivery.
---

# Response Quality

Use this skill for multi-part questions, reports, research summaries, and
generated documents.

## Procedure

1. Extract each requested deliverable into a numbered criterion.
2. Classify every material statement as `VERIFIED`, `INFERRED`,
   `RECOMMENDED`, or `UNKNOWN`.
3. Check each factual statement against a local artifact, tool result, or
   attributable source. Paths and commands require direct evidence.
4. Validate the requested output shape: headings, sentence limits, table rows,
  JSON schema, code fences, citations, or other explicit constraints.
   When JSON is requested, emit exactly one syntactically valid JSON value;
   do not wrap it in Markdown, concatenate prose before or after it, or escape
   the JSON as a quoted string. If prose and JSON are both requested, preserve
   the explicitly requested order and make the JSON section independently
   parseable.
5. Check that no extra action, claim, or external effect was introduced.
6. If any criterion is unsupported or incomplete, return `NEEDS_WORK` rather
   than silently repairing it with guesses.

## Delivery checklist

```text
[ ] every requested criterion is present
[ ] requested order and format are preserved
[ ] no invented path, URL, command, date, or feature
[ ] current claims have freshness evidence
[ ] recommendations are labelled as recommendations
[ ] unknowns are explicit
[ ] no unrequested side effect occurred
[ ] requested JSON parses independently and is not a quoted JSON string
```

## Failure policy

Do not treat polished formatting as evidence of correctness. A visually good
answer with an unsupported claim is `NEEDS_WORK`.
