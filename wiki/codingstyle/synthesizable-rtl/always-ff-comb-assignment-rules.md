---
title: always_ff always_comb and Assignment Rules
type: coding-style
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/codingstyle/synthesizable-rtl/always-ff-comb-assignment-rules.md"
  - "url:https://github.com/lowRISC/style-guides/blob/master/VerilogCodingStyle.md"
  - "url:https://chipsalliance.github.io/verible/verilog_lint.html"
  - "url:https://standards.ieee.org/ieee/1800/7743/"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [rtl, verification, synthesis]
topic_tags: [area/digital-ic-design, area/rtl, concept/synthesizable-rtl, concept/lint]
confidence: high
---

# always_ff always_comb and Assignment Rules

## Purpose

This note defines local procedural-block and assignment rules. These rules are meant to be enforceable by review and lint, and to reduce mismatches between simulation, formal analysis, and synthesis.

## Sequential Logic

Required pattern:

```systemverilog
always_ff @(posedge clk_i or negedge rst_ni) begin
  if (!rst_ni) begin
    state_q <= StateIdle;
  end else begin
    state_q <= state_d;
  end
end
```

Rules:

- Use `always_ff` for flops.
- Use nonblocking assignments (`<=`) in sequential logic.
- Do not assign the same register in more than one procedural block.
- Keep reset behavior visible and deterministic.
- Do not include combinational protocol decisions that are easier to review in `always_comb`.

## Combinational Logic

Required pattern:

```systemverilog
always_comb begin
  state_d = state_q;
  out_valid_o = 1'b0;
  unique case (state_q)
    StateIdle: begin
      if (start_i) state_d = StateBusy;
    end
    default: begin
      state_d = StateIdle;
    end
  endcase
end
```

Rules:

- Use `always_comb` for combinational next-state and decode logic.
- Use blocking assignments (`=`) in combinational logic.
- Assign defaults before conditional branches.
- Cover all outputs on every path.
- Do not write flops inside `always_comb`.

## Latch Policy

`always_latch` is allowed only for explicit latch design, such as a reviewed clock-gate idiom or technology wrapper. Any inferred latch warning in ordinary RTL is treated as a bug until proven otherwise.

## Assignment Matrix

| context | assignment | allowed |
|---|---|---|
| flop update | nonblocking `<=` | required |
| combinational calculation | blocking `=` | required |
| continuous net expression | `assign` | allowed |
| mixed blocking/nonblocking in same block | mixed | forbidden |
| multiple procedural drivers | any | forbidden |

## Common Review Failures

- Missing default assignment in a combinational block.
- Register assigned in reset block and also in a separate block.
- `always @*` used instead of `always_comb` in new generated RTL.
- `unique case` used without a safe default or clear illegal-state policy.
- Nonblocking assignments used in combinational next-state logic.

## GPGPU Chiplet Guidance

Wrappers/adapters should prefer explicit next-state style for protocol FSMs. Small CBBs may use compact logic, but must still pass lint and include assertions for backpressure, reset, and overflow/underflow where relevant.
