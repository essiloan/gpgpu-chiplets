---
title: obj_dir in /tmp avoids disk-write errors under heavy parallel Verilator builds
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification/runs/run-1784956044/release/release_decision.json"
source_quality: internal-derived
last_verified: 2026-07-25
flow_stages: [verification]
topic_tags: [area/digital-ic-design, kind/tool-recipe, stage/verification]
confidence: medium
design: gpgpu_chiplets
kind: tool-recipe
stage: verification
captured_at: "2026-07-25T06:00:30.550887+00:00"
---

# obj_dir in /tmp avoids disk-write errors under heavy parallel Verilator builds

## Context
Verification round run-1784956044 (RTL-C-0031) ran 6 work-packages in parallel on Verilator 5.050.
When each WP's `obj_dir` was placed under the run's `work/` tree on the project disk, heavy
parallel builds occasionally hit `OSError` / "Disk write error" / partial `.o` files during the
`--binary --timing` link step, surfacing as spurious compile_rc!=0 that looked like TB defects.

## Lesson
Place each parallel Verilator `obj_dir` under `/tmp` (e.g. `mktemp -d /tmp/verilator_<wp>_XXXX`),
not under the project tree. Combined with `source /opt/rh/gcc-toolset-13/enable` + Verilator
`--binary --timing -CFLAGS -fcoroutines` (the gcc-13 coroutine recipe), this eliminates the
disk-write-error false-positives. Keep only the final coverage.dat / sim.log copy-back under the
run tree; the obj_dir is rebuildable and not source evidence.

## Trigger
- bba-guru-verification when running >1 WP in parallel on Verilator
- bb-invoke-verilator under parallel load

## Source
designs/gpgpu_chiplets/verification/runs/run-1784956044/release/release_decision.json (RTL-C-0031)
