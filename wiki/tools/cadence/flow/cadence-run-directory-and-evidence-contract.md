---
title: Cadence Run Directory and Evidence Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness Cadence run evidence and audit trail
source_links:
  - "local:/home/s8/Babel/doc/cadence_harness/cadence-harness-guide.md"
  - "local:/home/s8/Babel/.claude/references/harness_architecture.md"
  - "local:/home/s8/Babel/.claude/schemas/synth_report.schema.json"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [tools, cadence, evidence]
topic_tags: [area/eda-tools, concept/evidence, concept/run-management]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Cadence Run Directory and Evidence Contract

## Decision

A Cadence run is accepted only when its native artifacts and parsed JSON can be audited together. A generated JSON without the corresponding script/log/report is incomplete evidence.

## Minimum Evidence Set

| item | purpose |
|---|---|
| Rendered script | Exact Tcl, shell or do-file submitted to the tool. |
| Tool log | Version, license behavior, command output and exit marker. |
| Native reports | Timing, area, power, equivalence, CDC, DRC, extraction or coverage report. |
| Parsed JSON | Machine-readable contract consumed by gates. |
| Primary artifact | Netlist, SDF, DEF, SPEF, GDS, coverage database or saved design. |
| Input provenance | Paths and hashes where supported. |

## Directory Expectations

| stage | canonical evidence area |
|---|---|
| simulation | `designs/<name>/sim_results/` |
| coverage | `designs/<name>/coverage.json`, `designs/<name>/test_report.json` |
| CDC | `designs/<name>/cdc/` |
| synthesis | `designs/<name>/synth/` |
| LEC | `designs/<name>/lec/` |
| physical design | `designs/<name>/pd/` |
| power and rail | `designs/<name>/pd/power/` |
| physical verify | `designs/<name>/pd/verify/` |
| streamout | `designs/<name>/gdsii/` |
| archived run | `designs/<name>/runs/<run_tag>/` |

## Evidence State Machine

```text
rendered
  -> executed
  -> native reports complete
  -> parsed JSON valid
  -> gate consumed
  -> handoff accepted
```

If a later state exists without earlier evidence, treat the run as incomplete.

## Fail-Closed Examples

| symptom | correct classification |
|---|---|
| `valid=true` but report path missing | parser bug or stale JSON; do not accept. |
| DRC parser cannot find violation count | unknown DRC status; do not claim DRC clean. |
| EM evidence not parsed | `em_evidence_status=unparsed`; do not convert to zero violations. |
| Coverage database exists but IMC missing | simulation generated coverage data; coverage closure not proven. |
| Tempus page says signoff STA, but local `tempus` absent | standalone Tempus upgrade path only. |

## Review Checklist

- Are output paths canonical for `design_name`?
- Does the report mention exact tool engine used?
- Does every gate metric trace to a native report section or log line?
- Does handoff text identify known gaps and non-goals?

