---
title: "Use vendor's full topological file list, not the integration stub"
stage: rtl
design: gpgpu_chiplets
flow_id: RTL-gpgpu_chiplets-1784122203
date: 2026-07-16
---
# Use vendor's full topological file list, not the integration stub

## Context
gpgpu_chiplets RTL run 2026-07. Static MODMISSING errors on CTA2warp, pipe, etc.
The integrator sourced gpgpu/manifests/filelists/top.f (7 files) instead of
gpgpu/filelist.f (285 files in topological order).

## Rule
When a vendor/frozen IP provides a full topological file list (filelist.f, *.f),
always use that file for the integration file_list.f expansion.
Never use a partial stub or "top-level only" list for elaboration.

## How to find the correct file list
Look for filelist.f, compile_order.f, or vendor_files.f at the IP root.
The correct list has leaves first, top module last.
Verify: wc -l gpgpu/filelist.f should match the number of .sv files in the tree.

## Consequence of using a stub
Elaboration will MODMISSING on every sub-module of the vendor IP, making
evidence_grade ceiling = syntax-style (compile-elaborated never achievable).
