---
title: Verilator --timing needs gcc-toolset-13 + -CFLAGS -fcoroutines on RHEL8
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification_release_report.json"
source_quality: internal-derived
last_verified: 2026-07-16
flow_stages: [verification]
topic_tags: [area/digital-ic-design, kind/tool-recipe, stage/verification]
confidence: medium
design: gpgpu_chiplets
kind: tool-recipe
stage: verification
captured_at: "2026-07-16T07:58:43.177619+00:00"
---

# Tool Recipe: Verilator --timing needs gcc-toolset-13 + -CFLAGS -fcoroutines

## Summary
Delay-based SystemVerilog testbenches (using `#delay` or `@(posedge clk)` constructs
compiled under Verilator's C++ simulation mode) fail to build under the default system
GCC 8.5 on this box (RHEL 8 baseline). The required coroutine support for `--timing`
mode was added in GCC 11+.

## Recipe
```bash
# 1. Enable GCC 13 toolset (provides coroutine support)
source /opt/rh/gcc-toolset-13/enable

# 2. Compile with --timing and coroutine flag
verilator --binary --timing --trace \
  -CFLAGS "-fcoroutines" \
  -f designs/<name>/rtl/file_list.f \
  testbench/<tb>.sv \
  --top-module <top> \
  -o obj_dir/sim_<top>
```

## Notes
- `--timing` enables delta-cycle and delay-based simulation (SV semantics)
- `-fcoroutines` is required for GCC 11-13 to compile Verilator's coroutine-based
  suspension/resumption (removed in GCC 14 where it is default)
- Without this flag: `error: 'coroutines' not supported` or silent build failure
- Verified working: verilator 5.050, gcc-toolset-13 (13.2), RHEL 8 / CentOS 8

## Also needed for coverage
When coverage capture is required alongside --timing, add:
```bash
  --coverage-line --coverage-toggle --coverage-expr
```
And merge databases after simulation:
```bash
verilator_coverage --write coverage_merged.dat coverage*.dat
```

## Evidence
- designs/gpgpu_chiplets/verification/runs/run-1784175968/env/verif_env_report.json
- verif_candidate_id: VER-C-7B25057F1306 / run-1784175968
