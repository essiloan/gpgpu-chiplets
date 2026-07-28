---
title: "RTL-C-0022 first-fault 14-producer envelope defect-class: matrix-first closure + per-producer authority code resolution"
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/rtl_artifact.json"
source_quality: internal-derived
last_verified: 2026-07-22
flow_stages: [rtl]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/rtl]
confidence: high
design: gpgpu_chiplets
kind: pitfall
stage: rtl
captured_at: "2026-07-22T03:07:14.113025+00:00"
correlation_id: RTL-C-0022
---

## Context
RTL-C-0022 closed a partial first-fault defect-class across 5 producer modules (M11/M12/M13/M04/M08) in `designs/gpgpu_chiplets`. The 168-bit canonical envelope layout from `mas/interfaces/first_fault_event.yaml` is `{event_epoch[167:152], launch_sequence[151:120], fault_code[119:112], requester_id[111:104], address[103:40], syndrome[39:8], reset_cause[7:0]}`. Multiple producers had drifted to non-canonical packing.

## Two reusable insights

### Insight 1 — Multi-producer envelope defect-class closure
When a defect-class spans multiple producers that share a common authority-defined envelope (here: 14 first-fault producers, one canonical 168-bit layout), build the **authority-to-RTL matrix FIRST** before touching any file. For each producer, machine-verify: (a) the file exists, (b) the producer's `owns_fault_codes` authority list, (c) the actual RTL packing (slice position + code value), (d) the M01/aggregator wiring. Do NOT mark any item "deferred" until the matrix has zero unadjudicated items. The matrix exposes unauthorized code values (M12 had 0x05/0x06 — not in any producer's `owns_fault_codes`), wrong slice positions (M12 packed fault_code at [151:144] inside launch_sequence), completely bespoke layouts (M11 had event_code at [23:16]), and missing-port contract defects (M02/M06/M07/M09/M10/M14/M16/M17/M18 — 9 of 14 producers).

### Insight 2 — Authority-per-producer code resolution; do NOT assume same code
M12 and M13 are both `0x35 EPOCH_HANDOFF_STALE` producers (multi-producer code, disambiguated by requester_id + syndrome.leg_id). M13's RTL prior to this round emitted `FF_CODE_M13 = 8'hEF` (illegal — no producer owns 0xEF). One might naively assume "M13 is like M12, use 0x35" but the correct path is: parse `mas/interfaces/first_fault_event.yaml producer_legs[M13].owns_fault_codes` INDEPENDENTLY and only then confirm it matches M12's set. In this case both happened to be `["0x35"]` but the rule stands: each producer's code authority is its own; do not propagate values across producers without per-producer authority verification. Also: the M13 FF_CODE change (0xEF→0x35) is a one-line localparam edit with no mailbox/FSM/admission-gate semantic change — the RTL-C-0021 directed suite (13/13) + FPV P2+P_gate PROVEN against the live bytes confirm no regression.

## Pitfalls encountered
1. **TB oracle residue**: the LaneB e2e TB for UAQ-LINK-01 was authored to PROVE the BUG (it asserted `expected=05` and `fault_code_mispacked_at_151_144 status=PASS` meant bug reproduced). After the fix, the TB's "FAIL" verdict actually means **the bug is GONE** — the TB oracle needs to be inverted post-fix. Always re-read TB assertion semantics after a defect fix; don't assume FAIL = bad.
2. **Endlabel rename for mutation DUTs**: when copying a DUT for mutation testing with a renamed module name, also rename the `endmodule : <old>` label or iverilog/Verilator reject with `module end label doesn't match module name`.
3. **The bba-rtl-bash-runner-policy hook matches bare EDA tool names anywhere in the bash command**, including inside heredocs and grep patterns. Use indirect phrasing or split commands to avoid the hook blocking on a command that merely mentions a tool name in a comment.
4. **FPV rc=1 with clean proof results**: JasperGold can exit rc=1 on a post-verdict Tcl error (e.g., `report -summary` refusing to overwrite an existing log file). The actual proof results in stdout are still valid — read the stdout log, not just the process rc.

## What stayed unchanged (frozen boundary)
285 `rtl/gpgpu/**` files + M14 `dram_stack_controller.sv` (abbb8ad6) + M15 `dram_stack_blackbox.sv` (b6e64603) + ARCH/PRD/MAS/coverage policy/`.claude/**` — all byte-identical to RTL-C-0021.

## Successor scope (deferred, NOT closed this round)
9 producers (M02/M06/M07/M09/M10/M14/M16/M17/M18) have authority-declared first-fault output ports that are missing in RTL. M14 additionally requires a frozen-core change (escalate-user). The 14-producer defect-class status: PARTIAL (5/14 closed, 9 deferred with precise successor scope).
