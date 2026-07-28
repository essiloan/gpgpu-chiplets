---
title: "Security lifecycle encoding must be verified against the authority module"
stage: rtl
design: gpgpu_chiplets
flow_id: RTL-gpgpu_chiplets-1784122203
date: 2026-07-16
---
# Security lifecycle encoding must be verified against the authority module

## Context
gpgpu_chiplets RTL run 2026-07, review findings REV-F-001 (CRITICAL) and REV-F-002 (CRITICAL).
M17 (dft_scan_mbist_controller) and M18 (multidie_stack_test_wrapper) had
LC_TEST=2'b10 / LC_LOCKED=2'b00, while M04 (security_policy_agent) defines
lifecycle_state as 2'b00=TEST, 2'b01=DEV, 2'b10=LOCKED.
When the chip was in LOCKED state, M17/M18 allowed full scan/MBIST access.

## Rule
Any module that decodes an externally-driven lifecycle/security state signal MUST
copy the encoding from the AUTHORITY module (the one that drives the signal), not
define it independently. Add a comment citing the authority:
  // Encoding MUST match security_policy_agent.sv LC_* localparams
  localparam LC_TEST   = 2'b00;  // = security_policy_agent.sv LC_TEST
  localparam LC_LOCKED = 2'b10;  // = security_policy_agent.sv LC_LOCKED

## Review check
During review, grep for all localparam LC_* definitions and cross-check against
the authority module. This is a mandatory semantic review check (SYS-078).
