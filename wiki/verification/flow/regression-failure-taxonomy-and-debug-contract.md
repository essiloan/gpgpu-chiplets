---
title: Regression Failure Taxonomy and Debug Contract
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness regression failure taxonomy
source_links:
  - "local:.claude/agents/bba-guru-verification.md"
  - "local:.claude/skills/bb-invoke-xcelium/SKILL.md"
  - "local:.claude/skills/bb-invoke-verilator/SKILL.md"
  - "local:.claude/skills/bb-check-cdc/SKILL.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [verification, formal, cdc]
topic_tags: [area/verification, concept/debug, concept/regression]
confidence: high
---

# Regression Failure Taxonomy and Debug Contract

## Failure Classes

| class | examples | routing |
|---|---|---|
| compile/elaboration | missing module, syntax error, unsupported construct. | RTL or TB owner depending on file. |
| simulator/tool | license failure, timeout, version mismatch. | escalate or adjust harness. |
| assertion failure | named property fails. | RTL owner with property and trace. |
| scoreboard mismatch | expected vs observed data/response differs. | RTL owner after TB model review. |
| coverage gap | missing FTP or code bin. | verification owner adds tests or opens architecture issue. |
| CDC/RDC violation | unwaived crossing. | RTL/architecture owner adds approved crossing. |

## Minimal Debug Packet

```yaml
debug_packet:
  failing_test:
  engine:
  command:
  log_path:
  seed_or_test_id:
  first_failure_time:
  assertion_or_scoreboard:
  expected:
  observed:
  waveform_path:
  owner_route:
```

## Iteration Rules

- Same failure after three TB-only fixes requires owner escalation.
- A failing assertion with a stable counterexample should not be masked by changing stimulus.
- A coverage gap on a P0 requirement is a blocking issue, not a warning.
- Tool/license failures do not count as design passes.

## Debug Hygiene

Keep failing cases small. Preserve the first failing seed and avoid overwriting the log used to open `rtl-needs-fix`.

