---
title: Lint Synthesizable Subset and Verilator Readiness Gate
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness lint and Verilator readiness
source_links:
  - "local:.claude/skills/bb-check-lint/SKILL.md"
  - "local:.claude/skills/bb-generate-tb/SKILL.md"
  - "url:https://sv-lang.com/"
  - "url:https://chipsalliance.github.io/verible/verilog_lint.html"
  - "url:https://verilator.org/guide/latest/"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [verification, rtl]
topic_tags: [area/verification, area/rtl, concept/lint, concept/verilator]
confidence: high
---

# Lint Synthesizable Subset and Verilator Readiness Gate

## Purpose

Before `engine=verilator` is used as the IMC-free coverage path, the RTL and generated C++ TB must be checked for basic readiness. This prevents wasting cycles on predictable build failures.

## Gate Layers

| layer | tool | role |
|---|---|---|
| syntax/type advisory | slang `--lint-only` | fast license-free SystemVerilog front-end. |
| primary lint | JasperGold checklint or Xcelium lint | stricter project lint gate when license is available. |
| C++ TB structural | `parse_tb_lint.py --tb-type cpp` | verifies includes, `dut->final`, coverage write and functional hook. |
| Verilator build | `bb-invoke-verilator` | final executable readiness check. |

## Blocking Issues

- missing top module or file list;
- unsupported non-synthesizable RTL in the Verilator path;
- missing `verilated_cov.h`;
- missing `VerilatedCov::write`;
- no functional coverage hook;
- C++ TB does not instantiate `V<top>`;
- generated TB drives unknown or stale port names.

## Advisory vs Gate

slang advisory errors should be reviewed because they often predict Verilator failure. However, the authoritative Verilator readiness result is the actual build and run. Do not mark signoff until `bb-invoke-verilator` has produced a valid report.

## Review Output

```yaml
verilator_readiness:
  slang_ran:
  slang_errors:
  cpp_structural_clean:
  build_result:
  unsupported_constructs:
  action:
```

