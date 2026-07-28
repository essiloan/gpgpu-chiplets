---
title: Cross-package master-gate polarity must be contract-pinned on both ends
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/rtl_artifact.json"
source_quality: internal-derived
last_verified: 2026-07-23
flow_stages: [rtl]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/rtl]
confidence: high
design: gpgpu_chiplets
kind: pitfall
stage: rtl
captured_at: "2026-07-23T17:55:42.245425+00:00"
correlation_id: RTL-C-0030
---

## Context
RTL-C-0030 (gpgpu_chiplets). Two disjoint RTL implementers shared the firewall
master gate across package boundaries:

- M04 (security_policy_agent) drove `firewall_default_deny = 1'b1` HARDWIRED.
- M10 (axi_mem_fabric_2m1s) had its ONLY allow path as
  `fw_allow = (!firewall_default_deny) && aperture_hit`.

## Failure
Post-boot, `firewall_default_deny` stuck at 1 made `fw_allow` always 0, so every
legal DRAM transaction returned SLVERR -> permanent memory-datapath deadlock.

Compile/lint CANNOT catch a logic-value contradiction across two packages — this
is not a syntax error, both modules compile cleanly. Only end-to-end semantic
review that traced the whole allow path caught it.

## Rule
When two disjoint packages share a master-gate / enable signal, pin the polarity
AND the release-condition on BOTH ends in the contract, and require review to
trace the complete allow path (producer default value -> consumer gating
expression -> release transition).

## Fix (RTL-C-0030)
M04 now REGISTERS `firewall_default_deny`: 1 at POR / `!lifecycle_valid` / LOCKED,
0 after `compat_pass`, mirroring the `aperture_r` register lifecycle. The gate is
now released by the same lifecycle event that opens the apertures, so a booted +
compat-passed chip admits legal DRAM traffic.
