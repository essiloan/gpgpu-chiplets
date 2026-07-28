---
title: "CBB library must be listed first in file_list.f"
stage: rtl
design: gpgpu_chiplets
flow_id: RTL-gpgpu_chiplets-1784122203
date: 2026-07-16
---
# CBB library must be listed first in file_list.f

## Context
gpgpu_chiplets RTL run 2026-07 (RTL-gpgpu_chiplets-1784122203, design iteration 1).
INTEG-F-001: cbb_sync_2ff was unbound during elaboration.

## Rule
The CBB library file (cbb/rtl/<design>_cbb.sv) must appear in file_list.f BEFORE
any module that instantiates a CBB primitive. Place it as the first entry in a
// --- cbb --- section, before the frozen vendor tree section.

## Root cause
The integrator did not auto-detect CBB dependencies. CBB is a shared leaf library
that must be declared explicitly at position 0.

## Prevention
Always add a // --- cbb --- section as the first section in file_list.f with the
full CBB library absolute path. Verify with: slang -f file_list.f --lint-only
(all CBB primitives must resolve with 0 errors).
