# gpgpu_chiplets Verification Policy — project-specific work packages

Status: reference (proposed target architecture)
Last updated: 2026-07-12
Authority: `doc/cadence_harness/bba-guru-verification-audit-and-optimization-development-plan.md` §16;
project ADRs in `designs/gpgpu_chiplets/arch_spec/design_notes.md`

> This is the project-specific verification policy for `gpgpu_chiplets`. The contract worker
> must preserve every fact below; if any conflicts with an actual input digest, it returns a
> conflict rather than hardcoding an override from this reference.

## 1. Frozen project constraints (enter the contract verbatim)

- **Frozen GPGPU core** (ADR-008, SYS-021/031): reuse `rtl/gpgpu` — **287 modules**, 40
  port-decl lines on `GPU.sv`. No redesign / no parameter override / no hand-edit of
  generated modules. Only wrapper/adapter/CSR/top-level connection may change; frozen
  boundary wrapped via `gpgpu_cmd_csr_adapter` (M08). Core internals are excluded from the
  coverage denominator; their internal coverage is closed only by Ventus-side tests.
- **Editable DRAM** (ADR-004): `MEM1G_4H` — 1 base/interface die + **4 × 256 MiB data die
  = 1 GiB**, 64 banks, 1024-bit wide-TSV. RTL is a project-owned behavioral blackbox that
  may be reworked in full, but must keep the 3D stack + TSV and the frozen capacity/geometry.
  No JEDEC HBM / Wide I/O compliance claim.
- **Four asynchronous 500 MHz functional clock domains** (ADR-003, CLKPLAN_F0_500 sole
  authority): `clk_sys / clk_gpgpu / clk_mem / clk_hipi`, each 2.0 ns. Same frequency is not
  synchronous — full protocol CDC required. A single-clock TB template is invalid.
- **DFT/JTAG functional-only** (ADR-007): RTL verifies TAP/test-mode semantics only. Scan
  insertion, ATPG coverage, MBIST patterns and manufacturing test signoff are NOT produced
  at this stage; they belong to synthesis/DFT evidence owners and must not be faked.
- **Interconnect** (ADR-006): 1024-bit AXI4 (2M×1S) + 32-bit AXI-Lite (1M×2S) + HIPI-only
  D2D (ADR-002). HIPI follows project-local protocol source of truth.
- **no-UVM** (ADR-009, frozen): directed tests + scoreboard + SVA + JasperGold formal +
  Verilator coverage. Reintroducing UVM is a banned-feature-list change requiring ADR revision.
- **Six E2E scenarios** (`arch_spec/SYS/system_operational_scenarios.md`): cold boot, model
  provisioning, kernel launch, decode execution, completion readback, drain/cancel/reset
  recovery. Contract preserves their stable IDs and oracles, not just prose.
- **75 SYS requirements** (`arch_spec/SYS/requirement_traceability.yaml`): 75 mapped, **0
  verified, 0 closed**. `verification_status = not-started` for all 75. Mapping is not
  closure; verification evidence begins here.

## 2. Six work packages

| WP | Scope | Author may edit | Must NOT touch |
|----|-------|-----------------|----------------|
| **WP-CLK** | 4×500 MHz roots, reset ordering/partial/warm reset, async FIFO/handshake stress, CDC observable behavior, top-level CDC assumptions | TB/checkers/models for clock-reset-cdc | frozen core; static CDC structural signoff (owned by synthesis/static CDC) |
| **WP-CTRL** | boot/config/error/status registers, legal/illegal control sequences, privilege/security boundary, JTAG TAP reset/state/IDCODE/halt/resume/readback, DFT test-mode entry/exit/isolation/mux, fault reporting | control/security/test TB + checkers | scan insertion/ATPG/chain integrity (DFT evidence owner) |
| **WP-COMPUTE** | frozen GPGPU wrapper contracts, enqueue/dequeue/dispatch/completion/exception, source data movement + result ordering, representative kernel subset, backpressure/saturation, reference model/scoreboard | wrapper/monitor/model/checker/top integration | frozen core RTL/params (file issue, do not edit) |
| **WP-DRAM** | `MEM1G_4H` 4×256 MiB / 1 GiB boundary, channel/rank/bank/row/column map, TSV lane/layer select, repair/error injection, scheduling/ordering/burst/alignment, refresh/self-refresh/power-state, ECC/parity (if architected), capacity edge, sustained BW/latency, init/reset retention | DRAM behavioral blackbox model + checkers | frozen memory contract (geometry/capacity/bank/model-only) |
| **WP-LINK** | AXI channel independence/ordering/IDs/burst/backpressure/response, HIPI packet/flit/header/credit/retry/error, AXI↔HIPI bridge map/fragment/reassembly, malformed packet, credit starvation/recovery, link reset/retrain, protocol assertions + transaction scoreboard | AXI/HIPI TB + checkers | (confirm Formal VIP app/license before adopting — capability probe, not product page) |
| **WP-SYS** | the six E2E scenarios as the initial expected set, each with precondition/stimulus/observable checkpoints/scoreboard oracle/timeout/perf counters/requirement ids/pass-fail contract | system E2E TB + oracles | (starting a workload / nonzero activity is not an E2E PASS) |

The `bba-verif-test-author` is re-instanced once per work package; each instance writes only
its own package directory and shares no write set with other authors.

## 3. Formal partitions

Formal jobs are organized as partitions, cross-cutting the dynamic packages:

```text
F-RESET-PROGRESS
F-AXI-HIPI-PROTOCOL
F-DRAM-CONTROLLER
F-CONTROL-JTAG-DFT
F-COMPUTE-WRAPPER
F-DEADLOCK-BOUNDEDNESS
```

Each partition has a property manifest, assumptions, clock/reset, must-prove/cover goals
and a resource limit. Large full-system liveness that exceeds capacity is decomposed into
compositional proofs or explicitly reported `undetermined` — long runtime never converts to
`proven`. Must-prove properties satisfy the gate only at status `proven` (see jasper-fpv-policy.md).

## 4. Must-prove SVA set (formal-backed)

SOURCE: `mas/verif_plan_seed.md` §7.3. Proven by JasperGold formal, not just simulated:
- **R-AXI-CHANNEL** (SYS-051): AW/W owner lock until WLAST, no cross-master W interleave, BID/RID via live context, orphan-W single DECERR;
- **R-CTRL-INGRESS** (SYS-052): exactly-one active owner, switch only at AXIL-quiescent, LOCKED safe-status-only;
- **R-CMD-ATOMIC** (SYS-048): torn-descriptor reject, busy-write reject, duplicate-doorbell no second side-effect, stale-completion reject;
- **R-HIPI-REPLAY** (SYS-053): duplicate transport no second DRAM/CSR/launch, completion correlated to one launch;
- **R-SRC-ID-REMAP** (SYS-046): 16-bit raw source preserved, no ID reuse before terminal;
- **R-EXACTLY-ONCE** (SYS-048/053): scoreboard-driven side-effect monitor.

## 5. Status discipline

- Requirement status may only advance on real execution/proof evidence. The current
  `verified=0 / closed=0` cannot be pre-set to verified.
- PPA/PKG/KPI/DFT-manufacturing requirements are NOT closed by an RTL simulation report;
  each domain lands its evidence via `evidence_path_by_domain` in the traceability file.
- Seed §7.3 phrases like "the following invariants are proven" are must-prove obligations;
  while `verified_count=0` and no proof report exists, they read as
  "must be proven / target-not-demonstrated", never as a closure claim.
