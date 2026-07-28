---
title: Combinational Defaults and Latch Avoidance
type: coding-style
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/codingstyle/synthesizable-rtl/combinational-defaults-latch-avoidance.md"
  - "url:https://github.com/lowRISC/style-guides/blob/master/VerilogCodingStyle.md"
  - "url:https://chipsalliance.github.io/verible/verilog_lint.html"
  - "local:wiki/cbb/clock-reset/clock-gate.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [rtl, verification, synthesis]
topic_tags: [area/digital-ic-design, area/rtl, concept/latch-avoidance, concept/combinational-logic]
confidence: high
---

# Combinational Defaults and Latch Avoidance

## Purpose

This note gives a local pattern for writing combinational logic that does not infer unintended latches. In generated wrappers, inferred latches are almost always design errors because they create timing, CDC/RDC, scan, and formal-analysis ambiguity.

## Default-First Pattern

```systemverilog
always_comb begin
  req_ready_o = 1'b0;
  next_valid_d = next_valid_q;
  err_d = err_q;

  unique case (state_q)
    StateIdle: begin
      req_ready_o = 1'b1;
      if (req_valid_i) begin
        next_valid_d = 1'b1;
      end
    end
    StateBusy: begin
      if (done_i) begin
        next_valid_d = 1'b0;
      end
    end
    default: begin
      err_d = 1'b1;
      next_valid_d = 1'b0;
    end
  endcase
end
```

## Rules

- Assign every combinational output a default at the top of the block.
- Use explicit default branch for case statements unless a formal proof and lint rule justify otherwise.
- Avoid partial vector assignment unless the unassigned lanes have a visible default.
- Do not rely on previous value in combinational logic; previous value implies storage.
- Do not silence latch lint warnings without a named design reason.

## Intentional Latches

Intentional latches are allowed only in a reviewed CBB or technology wrapper. Required evidence:

- module name indicates latch/clock-gate behavior;
- note links to `wiki/cbb/clock-reset/clock-gate.md` or another latch CBB;
- DFT/test enable behavior is explicit;
- synthesis mapping strategy is explicit;
- lint waiver is local and named.

## Lint Gate

Latch-related lint findings are treated as high severity for generated RTL. A waiver must state:

- instance/module path;
- reason latch is intentional;
- source contract;
- DFT and timing implications;
- reviewer/date.

## GPGPU Chiplet Guidance

The CBB starter library and top-level wrappers must not infer latches except approved clock-gate wrappers. Frozen GPGPU RTL should not be mechanically rewritten to eliminate style warnings unless the bug affects integration correctness.
